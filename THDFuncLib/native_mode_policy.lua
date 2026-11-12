-- NMP1通用门面：只发布数值策略，ReadLast读取缓存回执，不调用/重声明GetDesire。
local M = {VERSION='NMP1',REVISION='NMP1-AGE-R1-20261101'}
-- 原生时间文本舍入可产生同帧的极小负年龄，只归零一微秒内的误差，不扩展年龄上限或租约。
local AGE_ROUNDING_EPSILON = 0.000001
local states = {}
local lastOwner,lastGroup
local directions = {replace=0, raise=1, lower=2}
local function Finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function Word(s,limit) return type(s)=='string' and #s>0 and #s<=limit and string.match(s,'^[%w_%-]+$')~=nil end
local function State(owner,group)
	local key=owner..'|'..group
	if states[key]==nil then states[key]={sequence=0,targets={},order={}} end
	return states[key]
end
local function Failed(reason) return {status='unavailable',reason=reason,mode=0,managed=false} end

function M.Release(owner,group)
	group=group or 'combat'
	if not Word(owner,64) or not Word(group,32) then return false end
	local state=State(owner,group);state.accepted=nil
	local bridge=_G.__THDModePolicyReleaseR1
	if type(bridge)~='function' then return false end
	local ok,status=pcall(bridge,owner,group)
	return ok and status==1
end

function M.Publish(options)
	options=options or {}
	local owner,group=options.owner,options.group or 'combat'
	if not Word(owner,64) or not Word(group,32) then return Failed('invalid_owner') end
	local state=State(owner,group)
	lastOwner,lastGroup=owner,group
	local function Reject(reason) M.Release(owner,group);return Failed(reason) end
	local requested=options.mode or 1
	if requested==0 then return Reject('disabled') end
	if requested~=1 and requested~=2 then return Reject('invalid_mode') end
	local ttl=options.ttl or 0.35
	if not Finite(ttl) or ttl<=0 or ttl>0.6 or not Word(options.phase,32) then return Reject('invalid_header') end
	local target=options.target or GetBot()
	if target==nil or target:IsNull() then return Reject('invalid_target') end
	local rows={}
	for id,rule in pairs(options.modes or {}) do
		if (id~=BOT_MODE_ATTACK and id~=BOT_MODE_RETREAT) or type(rule)~='table' then return Reject('unsupported_mode') end
	end
	for _,id in ipairs({BOT_MODE_ATTACK,BOT_MODE_RETREAT}) do
		local rule=options.modes and options.modes[id]
		if rule~=nil then
			local direction=directions[rule.direction or 'replace']
			local mul,add=rule.mul or 1,rule.add or 0
			local floor,ceiling=rule.floor,rule.ceiling
			if floor==nil then floor=-1 end
			if ceiling==nil then ceiling=-1 end
			if direction==nil or not Finite(mul) or mul<0 or mul>4 or not Finite(add) or math.abs(add)>4
			or not Finite(floor) or floor< -1 or floor>4 or (floor<0 and floor~=-1)
			or not Finite(ceiling) or ceiling< -1 or ceiling>4 or (ceiling<0 and ceiling~=-1)
			or (floor>=0 and ceiling>=0 and floor>ceiling) then return Reject('invalid_rule') end
			rows[#rows+1]=string.format('%d %d %.9g %.9g %.9g %.9g',id,direction,mul,add,floor,ceiling)
		end
	end
	if #rows==0 then return Reject('empty_policy') end
	local sequence=options.sequence or state.sequence+1
	if not Finite(sequence) or sequence%1~=0 or sequence<=state.sequence or sequence>9007199254740991 then return Reject('invalid_sequence') end
	state.sequence=sequence
	local bridge=_G.__THDModePolicyPublishR1
	if type(bridge)~='function' then return Reject('bridge_missing') end
	local payload=string.format('NMP1 %s %s %.0f %.6f %.6f %d %s %d %d ',owner,group,sequence,DotaTime(),ttl,requested,
		options.phase,options.requireExecutableAttack==false and 0 or 1,#rows)..table.concat(rows,' ')
	local ok,status=pcall(bridge,payload,target)
	if not ok or (status~=1 and status~=2) then return Reject(ok and (status==0 and 'native_disabled' or 'native_rejected') or 'native_call_error') end
	state.accepted={status='accepted',mode=status,requestedMode=requested,sequence=sequence,at=DotaTime(),untilAt=DotaTime()+ttl,managed=status==2}
	state.targets[sequence]=target;state.order[#state.order+1]=sequence
	if #state.order>64 then state.targets[table.remove(state.order,1)]=nil end
	return state.accepted
end

function M.ReadLast(owner,group)
	owner,group=owner or lastOwner,group or lastGroup or 'combat'
	if not Word(owner,64) or not Word(group,32) then return Failed('invalid_owner') end
	local bridge=_G.__THDModePolicyInfoR1
	if type(bridge)~='function' then return Failed('bridge_missing') end
	local ok,report=pcall(bridge,owner,group)
	if not ok or type(report)~='string' or report=='' then return Failed('native_report_unavailable') end
	local f={};for field in string.gmatch(report..'|','(.-)|') do f[#f+1]=field end
	if #f~=20 or f[1]~=M.VERSION or f[3]~=owner or f[4]~=group then return Failed('report_contract') end
	for _,i in ipairs({2,6,7,8,9,10,11,12,13,14,15,16,18,19,20}) do f[i]=tonumber(f[i]);if not Finite(f[i]) then return Failed('report_number') end end
	local now=DotaTime();local rawAge=now-f[8]
	local ageAdjusted=rawAge<0 and rawAge>=-AGE_ROUNDING_EPSILON
	local age=ageAdjusted and 0 or rawAge
	local recent=f[7]>0 and age>=0 and age<=0.60
	local fresh=f[7]>0 and age>=0 and age<=0.35 and now<f[9]
	return {status='ok',mode=f[2],owner=owner,group=group,phase=f[5],sequence=f[6],cycle=f[7],at=f[8],untilAt=f[9],age=age,
		rawAge=rawAge,ageAdjusted=ageAdjusted,
		nativeAttack=f[10],candidateAttack=f[11],returnedAttack=f[12],nativeRetreat=f[13],candidateRetreat=f[14],returnedRetreat=f[15],
		targetHandle=f[16],publishedTarget=State(owner,group).targets[f[6]],reason=f[17],eligible=f[18]==1,applied=f[19]==1,requestedMode=f[20],fresh=fresh,recent=recent,
		managed=fresh and f[2]==2 and f[20]==2 and f[18]==1 and f[19]==1}
end

return M
