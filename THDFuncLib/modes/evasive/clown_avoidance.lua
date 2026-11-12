-- 仅处理克劳恩皮丝R：只读风险建议、原生路径输入，以及现有team_roam的一次短出口。
local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local Effects=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_effects')
local G=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local C={}
local PUBLISHER_TEAM=GetTeam()
local ID='ability_thdots_clown04'
local PROFILE=Effects.Get(ID)
local INTERVAL,LEASE,HORIZON=0.25,0.60,2.0
local STOP_RISK,RESUME_RISK=0.18,0.12
local function State(bot)
	if not bot.THD_ClownAdvice or bot.THD_ClownAdvice.publisherTeam~=PUBLISHER_TEAM then
		bot.THD_ClownAdvice={publisherTeam=PUBLISHER_TEAM,sequence=0,nextAt=-90,untilAt=-90,zones={},attempted={}}
	end
	return bot.THD_ClownAdvice
end
local function Finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function Copy(p) return G.MakeVector(p.x,p.y,p.z) end
function C.Ready(bot)
	if bot then Zones.ObserveTeam(bot) end
	local s=bot and bot.THD_ClownAdvice
	return s~=nil and s.publisherTeam==PUBLISHER_TEAM and bot:GetTeam()==PUBLISHER_TEAM and DotaTime()<s.untilAt
end
function C.GetZones(bot)
	if not C.Ready(bot) then return {} end
	local result,now={},DotaTime()
	for _,z in ipairs(State(bot).zones) do if z.expiresAt>now then result[#result+1]=z end end
	return result
end
function C.HasKnownSource(bot)
	if not C.Ready(bot) then return false end
	local now=DotaTime()
	for _,z in ipairs(State(bot).zones) do if z.expiresAt>now then return true end end
	return false
end

local function Publish(bot,s,now,bridge)
	local selected,keys={},{}
	for _,z in ipairs(Zones.Get(bot)) do
		if z.abilityId==ID and z.expiresAt>now then selected[#selected+1]=z;keys[#keys+1]=z.key end
	end
	if #selected>16 then return end -- 不截断后冒充完整输入。
	local health,speed,hull,range=bot:GetHealth(),bot:GetCurrentMovementSpeed(),bot:GetBoundingRadius(),bot:GetAttackRange()
	local damage=bot:GetActualIncomingDamage(PROFILE.rawDps,DAMAGE_TYPE_MAGICAL)
	if not Finite(health) or not Finite(speed) or not Finite(hull) or not Finite(range) or not Finite(damage)
	or health<1 or health>1000000 or speed<1 or speed>3000 or hull<0 or hull>256 or range<0 or range>3000 or damage<0 or damage>10000 then return end
	s.sequence=s.sequence+1
	local fields={string.format('2 %.0f %.6f %.3f %.3f %.3f %.3f %.3f %d',s.sequence,now,health,speed,hull,damage,range,#selected)}
	for _,z in ipairs(selected) do
		local id=tonumber(string.match(z.key,'^clown04:(%d+)$'))
		if not id or id<1 or id>2147483647 or not Finite(z.radius) or z.radius<=0 or z.radius>2000
		or not Finite(z.center.x) or not Finite(z.center.y) or math.abs(z.center.x)>30000 or math.abs(z.center.y)>30000
		or z.expiresAt-now>10 then return end
		fields[#fields+1]=string.format('%.0f %.6f %.6f %.6f %.6f',id,z.center.x,z.center.y,z.radius,z.expiresAt-now)
	end
	fields[#fields+1]=tostring(PUBLISHER_TEAM)
	-- 独立R2入口不会覆盖运行目录既有J1.3早苗发布器；旧DLL缺少此入口时保留旧处理。
	if bridge(table.concat(fields,' '))~=3 then return end
	s.zones,s.signature,s.damage,s.hull=selected,table.concat(keys,'|'),damage,hull
	s.untilAt=now+LEASE
end
function C.Pump(bot)
	if not bot or bot~=GetBot() then return end
	Zones.ObserveTeam(bot)
	if not bot:IsAlive() or bot:GetTeam()~=PUBLISHER_TEAM then return end
	local s,now=State(bot),DotaTime()
	if s.lastAt and now<s.lastAt then s.nextAt=-90;s.untilAt=-90;s.zones={};s.attempted={};s.attack=nil end
	s.lastAt=now
	if now<s.nextAt then return end
	-- 单次无效数值不提前撤销既有0.6秒租约，仍由原截止时间自然失效。
	s.nextAt=now+INTERVAL
	for key,expires in pairs(s.attempted) do if now>=expires then s.attempted[key]=nil end end
	local bridge=_G.__THDSkillPathPublishR2
	if type(bridge)~='function' then return end
	local ok,err=pcall(Publish,bot,s,now,bridge)
	if not ok and now>=(s.logAt or -90) then
		s.logAt=now+5
		Zones.Log(bot,'clown_publish_failed',tostring(err))
	end
end

-- 普攻只估计必须接近的终点；目标在圈内而Bot能在圈外射击时，风险自然为零。
local function AttackPosition(bot,target)
	local a,b=bot:GetLocation(),target:GetLocation()
	local distance=G.Distance(a,b)
	local travel=math.max(0,distance-math.max(0,bot:GetAttackRange()-32))
	if travel<1 then return Copy(a) end
	return G.MakeVector(a.x+(b.x-a.x)*travel/distance,a.y+(b.y-a.y)*travel/distance,a.z)
end
local function Risk(bot,goal,includeTravel)
	local s,now=State(bot),DotaTime()
	local a,speed,damage=bot:GetLocation(),math.max(1,bot:GetCurrentMovementSpeed()),0
	local length=G.Distance(a,goal)
	for _,z in ipairs(C.GetZones(bot)) do
		local radius=z.radius+(s.hull or 0)+16
		local endInside=G.Distance(goal,z.center)<=radius
		if endInside or includeTravel then
			local lo,hi=0,0
			if length>0.001 then
				local x,y=a.x-z.center.x,a.y-z.center.y
				local projection=(x*(goal.x-a.x)+y*(goal.y-a.y))/length
				local disc=projection*projection-(x*x+y*y-radius*radius)
				if disc>0 then
					local root=math.sqrt(disc)
					lo,hi=math.max(0,-projection-root),math.min(length,-projection+root)
				end
			end
			local life=z.expiresAt-now
			local exposure=math.max(0,math.min(hi/speed,life)-lo/speed)
			if endInside then exposure=exposure+math.max(0,math.min(HORIZON,life-length/speed)) end
			damage=damage+(s.damage or 0)*exposure
		end
	end
	return damage/math.max(1,bot:GetHealth())
end
-- 普通Lua移动按本次实际目的地计接近暴露；拒绝时复用安全当前位置，不留下旧向内订单。
function C.MoveGoal(bot,goal,owner)
	if bot~=GetBot() or not C.HasKnownSource(bot) or owner=='clown_exit' then return goal,false end
	local mode=bot:GetActiveMode()
	if mode==BOT_MODE_RETREAT or mode==BOT_MODE_ATTACK then return goal,false end
	local origin=bot:GetLocation()
	for _,z in ipairs(C.GetZones(bot)) do
		if G.PointInCircle(origin,z,(State(bot).hull or 0)+16) then return goal,false end
	end
	if Risk(bot,goal,true)<=STOP_RISK then return goal,false end
	return Copy(origin),true
end
function C.AttackAllowed(bot,target)
	if bot~=GetBot() or not C.HasKnownSource(bot) or not target or target:IsNull() or not target:CanBeSeen() or not target:IsAlive() then return true end
	local s=State(bot)
	local previous=s.attack
	local same=previous and previous.target==tostring(target) and previous.signature==s.signature
	local threshold=same and previous.blocked and RESUME_RISK or STOP_RISK
	local risk=Risk(bot,AttackPosition(bot,target))
	s.attack={target=tostring(target),signature=s.signature,blocked=risk>threshold}
	return not s.attack.blocked
end
function C.CastAllowed(bot,ability,purpose)
	-- 英雄已判断的救命、逃生、击杀和打断保留优先级；只建议延后普通昂贵施法。
	if purpose=='kill' or purpose=='emergency' or purpose=='interrupt' or purpose=='retreat' or purpose=='save' then return true end
	if not C.HasKnownSource(bot) or not ability or ability:IsNull() or ability:IsInAbilityPhase() or ability:IsChanneling() then return true end
	local penalty,now=0,DotaTime()
	for _,z in ipairs(C.GetZones(bot)) do
		if G.PointInCircle(bot:GetLocation(),z,0) and z.expiresAt-now>ability:GetCastPoint() then
			penalty=penalty+bot:GetActualIncomingDamage(ability:GetManaCost()*PROFILE.manaMultiplier,DAMAGE_TYPE_MAGICAL)
		end
	end
	return penalty/math.max(1,bot:GetHealth())<=STOP_RISK
end

function C.ExitValid(bot,task)
	if not task or task.kind~='clown_exit' or not C.Ready(bot) or DotaTime()>=task.deadline then return false end
	local zones=C.GetZones(bot)
	local current=bot:GetLocation()
	local inside=false
	for _,z in ipairs(zones) do
		if task.sources[z.key] and G.PointInCircle(current,z,task.exitMargin) then inside=true end
	end
	-- 净空才是交接条件；接近锚点不等于已完整离圈。
	if not inside then return false end
	-- 固定出口的地形/塔校验与已有来源扫描同频，避免每次欲望/Think重复采样整段。
	local now=DotaTime()
	if now<(task.safetyAt or -90)+INTERVAL then return task.safe end
	task.safetyAt=now
	local Path=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_avoidance_geometry')
	local Tower=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
	local observation=Tower.Observe(bot,'clown_exit')
	local constraints=Zones.Get(bot)
	task.safe=observation.available and #Path.Inside(task.location,constraints,task.exitMargin)==0
		and Path.SafeSegment(current,task.location,constraints,observation.towers,task.exitMargin)
	return task.safe
end
function C.BeginExit(bot,task)
	if not task or task.kind~='clown_exit' or task.clownStarted then return end
	task.clownStarted=true
	State(bot).plan=nil
	-- 真正取得现有任务所有权后才消耗尝试；失败不反复新建同一来源的逃离任务。
	for key,expires in pairs(task.sources) do State(bot).attempted[key]=expires end
end
function C.PlanExit(bot,active)
	if active and active.kind=='clown_exit' then return C.ExitValid(bot,active) and active or nil end
	if not C.HasKnownSource(bot) or bot:GetActiveMode()==BOT_MODE_RETREAT then return nil end
	local s,now=State(bot),DotaTime()
	if now<(s.planAt or -90)+INTERVAL then return s.plan end
	s.planAt=now;s.plan=nil
	local zones=C.GetZones(bot)
	local current=bot:GetLocation()
	local inside,sources={},{}
	for _,z in ipairs(zones) do
		if G.PointInCircle(current,z,(s.hull or 0)+16) then
			if s.attempted[z.key] then return nil end
			inside[#inside+1]=z;sources[z.key]=z.expiresAt
		end
	end
	if #inside==0 or Risk(bot,current)<=STOP_RISK then return nil end
	local target=bot:GetAttackTarget()
	if bot:GetActiveMode()==BOT_MODE_ATTACK and bot:GetCurrentActionType()==BOT_ACTION_TYPE_ATTACK
	and target and not target:IsNull() and target:CanBeSeen() and target:IsAlive()
	and Risk(bot,AttackPosition(bot,target))<=STOP_RISK then return nil end -- 已有接近动作会自然离圈。
	local Path=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_avoidance_geometry')
	local Tower=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
	local Threat=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_threat')
	local observation=Tower.Observe(bot,'clown_exit')
	if not observation.available then return nil end
	local margin=Path.Margin(bot)+64
	-- 复用八方向/地形/塔/追兵评估；只接受四秒内完整可达的出口，不接入逃离后的桥接阶段。
	local point,_,partial=Path.FindExit(bot,Zones.Get(bot),observation.towers,4,nil,margin,Threat.Context(bot))
	if not point or partial then return nil end
	s.plan={kind='clown_exit',key=s.signature,reason='clown04_exposure',location=Copy(point),sources=sources,
		exitMargin=margin,-- 使用完整四秒预算，给转身/短暂减速留出时间；不增加重试阶段。
		deadline=now+4,arrivalRadius=0,stallSeconds=2}
	return s.plan
end
return C
