-- 协议1只解码自身观察标记；不访问游戏侧全局表，也不把过期观察当作当前状态。
local Config=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local M={}
local cache=setmetatable({}, {__mode='k'})
local retries=setmetatable({}, {__mode='k'})
local wisdomHistory=setmetatable({}, {__mode='k'})
-- 与现有7/14/21分钟刷新日历一致；批次只开放侦察资格，不证明符仍存在。
function M.WisdomBatch(at)
	return math.max(0,math.floor((at or DotaTime())/(7*60)))*7
end
local function RememberWisdom(bot,observation,count,fresh,now)
	if observation.kind~='wisdom' then return end
	local current=M.WisdomBatch(now)
	if current<7 then return end
	local history=wisdomHistory[bot] or {};wisdomHistory[bot]=history
	local point=history[observation.index]
	if not point or point.identity~=observation.identity then
		point={identity=observation.identity,batches={}};history[observation.index]=point
	end
	if point.batch~=current then
		point.batch=current
		-- 每个符点仅保留本轮及前两轮；不在每帧清理，也不借用其他Bot的任务状态。
		for batch in pairs(point.batches) do if batch<current-14 then point.batches[batch]=nil end end
	end
	local at=observation.observedAt
	if not at or now-at< -0.5 or not count or count<0 or count>31 then return end
	local batch=M.WisdomBatch(at)
	if batch<7 or batch>current or batch<current-14 or (count>0 and not fresh) then return end
	local record=point.batches[batch] or {emptyAt=-90,readyAt=-90};point.batches[batch]=record
	-- 空点即使已过实时TTL，仍是当时可见的历史证据；不能归到新的刷新批次。
	if count==0 then record.emptyAt=math.max(record.emptyAt,at)
	elseif fresh then record.readyAt=math.max(record.readyAt,at) end
end
local function Stack(bot,field,slot)
	local index=bot:GetModifierByName('modifier_thd2_map_resource_'..field..'_'..slot)
	if type(index)~='number' or index<0 then return 0,index end
	return bot:GetModifierStackCount(index),index
end
function M.Read(bot)
	if not Config.MAP_RESOURCES_ENABLED or not bot or not bot:IsAlive() then return {} end
	local now=DotaTime();local saved=cache[bot]
	if saved and now-saved.at<0.5 then return saved.nodes end
	local nodes={}
	local diagnostics=saved and saved.diagnostics or {}
	for slot=1,4 do
		local location,locationIndex=Stack(bot,'location',slot)
		local meta,metaIndex=Stack(bot,'meta',slot)
		local packet,stateIndex=Stack(bot,'state',slot)
		if location>0 and math.floor(meta/16777216)==1 then
			local encoded=location-1;local details=meta%16777216
			local radius=details%1024
			local countdown=math.floor(details/1024)%256/10
			local at=packet>0 and (math.floor(packet/64)-1)/2-120 or nil
			local count=packet>0 and packet%64-1 or nil
			local fresh=at and count and count>=0 and count<=31 and now-at>=-0.5 and now-at<=Config.MAP_RESOURCE_OBSERVATION_TTL
			local known=radius>0 and countdown>0
			if known then
				nodes[slot]={slot=slot,kind=slot<=2 and 'wisdom' or 'lotus',index=slot<=2 and slot or slot-2,
					location=Vector(encoded%32768-16384,math.floor(encoded/32768)-16384,math.floor(details/262144)*32-1024),
					radius=radius,countdown=countdown,observedAt=at,count=fresh and count or nil,
					state=fresh and count and (count>0 and 'ready' or 'empty') or 'unknown',identity=location}
				RememberWisdom(bot,nodes[slot],count,fresh,now)
			end
		end
		-- 原始索引/值和解码状态一起记录，区分缺标记、协议不符、过期及正常空资源。
		local function Missing(index) return type(index)~='number' or index<0 end
		local reason=Missing(locationIndex) and 'missing_location'
			or (Missing(metaIndex) and 'missing_meta') or (Missing(stateIndex) and 'missing_state')
			or (location<=0 and 'location_unavailable') or (math.floor(meta/16777216)~=1 and 'meta_protocol_invalid')
			or (not nodes[slot] and 'metadata_invalid') or (packet<=0 and 'never_observed')
			or (nodes[slot].state=='unknown' and 'stale_or_invalid_state') or 'decoded'
		local diagnostic=diagnostics[slot]
		if Config.DEBUG and (not diagnostic or now-diagnostic.at>=60 or diagnostic.reason~=reason) then
			diagnostics[slot]={at=now,reason=reason}
			print(string.format('[BOT][MapResourceRead] run=MAP-RESOURCES-20261002-R2 time=%.2f pid=%s slot=%d reason=%s location_index=%s meta_index=%s state_index=%s location=%s meta=%s packet=%s decoded_state=%s count=%s',
				now,bot:GetPlayerID(),slot,reason,tostring(locationIndex),tostring(metaIndex),tostring(stateIndex),tostring(location),tostring(meta),tostring(packet),tostring(nodes[slot] and nodes[slot].state),tostring(nodes[slot] and nodes[slot].count)))
		end
	end
	cache[bot]={at=now,nodes=nodes,logs=saved and saved.logs or {},diagnostics=diagnostics}
	return nodes
end
function M.Get(bot,kind,index)
	local slot=(kind=='wisdom' and 0 or 2)+(index or 1)
	return M.Read(bot)[slot]
end
function M.WisdomConsumed(bot,index,observation,batch)
	observation=observation or M.Get(bot,'wisdom',index)
	local history=wisdomHistory[bot];local point=history and history[index]
	local record=point and observation and point.identity==observation.identity
		and point.batches[batch or M.WisdomBatch()] or nil
	-- 后来实际可见的ready才可推翻同批空点；旧ready快照不能重新开放。
	return record~=nil and record.emptyAt>=record.readyAt,record
end
function M.Defer(bot,kind,index,reason,seconds,context)
	local state=retries[bot] or {};retries[bot]=state
	local record={untilAt=DotaTime()+(seconds or 8),reason=reason}
	if kind=='wisdom' then
		local observation=M.Get(bot,kind,index)
		record.batch=context and context.resourceBatch or M.WisdomBatch()
		record.identity=context and context.resourceIdentity or (observation and observation.identity)
	end
	state[kind..':'..index]=record
end
function M.CanTry(bot,kind,index,observation)
	local state=retries[bot];local old=state and state[kind..':'..index]
	if kind=='wisdom' then
		observation=observation or M.Get(bot,kind,index)
		if M.WisdomBatch()<7 then return false,'wisdom_before_first_spawn' end
		if M.WisdomConsumed(bot,index,observation) then return false,'wisdom_batch_consumed' end
		-- 失败退避只属于提交时的符点和批次，不封住下一次刷新或另一个点。
		if old and (old.batch~=M.WisdomBatch() or not observation or old.identity~=observation.identity) then old=nil end
		-- 推线只打断未知点的探查；队伍新近看见同一泉可领时，按正常领取条件重新评估。
		if old and old.reason=='wisdom_scout_yielded_to_push' and observation.state=='ready' then old=nil end
	end
	if old and DotaTime()<old.untilAt then return false,'resource_retry_deferred' end
	return true
end
function M.Log(bot,observation,phase,reason)
	if not Config.DEBUG then return end
	local state=cache[bot] or {at=-90,nodes={}};cache[bot]=state
	state.logs=state.logs or {}
	local key=tostring(observation and observation.slot)..':'..phase..':'..reason
	if DotaTime()-(state.logs[key] or -90)<(reason=='wisdom_batch_consumed' and 10 or 2) then return end
	state.logs[key]=DotaTime()
	local memory=''
	if observation and observation.kind=='wisdom' then
		local consumed,record=M.WisdomConsumed(bot,observation.index,observation)
		memory=string.format(' revision=WISDOM-CONSUMPTION-20261019-R1 batch=%d next_spawn=%.0f observed_batch=%s consumed=%s memory_empty_at=%s memory_ready_at=%s',
			M.WisdomBatch(),(M.WisdomBatch()+7)*60,tostring(observation.observedAt and M.WisdomBatch(observation.observedAt)),
			tostring(consumed),tostring(record and record.emptyAt),tostring(record and record.readyAt))
	end
	print(string.format('[BOT][MapResource] run=%s time=%.3f pid=%s kind=%s slot=%s phase=%s reason=%s state=%s count=%s observed_at=%s radius=%s',
		Config.RUN_ID,DotaTime(),bot:GetPlayerID(),tostring(observation and observation.kind),tostring(observation and observation.slot),phase,reason,
		tostring(observation and observation.state),tostring(observation and observation.count),tostring(observation and observation.observedAt),tostring(observation and observation.radius))..memory)
end
function M.RuneReceipt(bot)
	if bot~=GetBot() then return nil end
	local function Value(field)
		local index=bot:GetModifierByName('modifier_thd2_rune_receipt_'..field)
		if type(index)~='number' or index<0 then return 0 end
		return bot:GetModifierStackCount(index)
	end
	local sequence=Value('sequence')
	if sequence<=0 then return nil end
	local time,location,kind=Value('time'),Value('location'),Value('type')
	if time<=0 or location<=0 or kind<=0 or sequence~=Value('sequence') then return nil end
	local packed=location-1
	return {sequence=sequence,time=(time-1)/10-120,runeType=kind-2,
		location=Vector(packed%32768-16384,math.floor(packed/32768)-16384,0)}
end
return M
