-- 只整理已到齐的一层配方。购买/运输等待不持有模式或原生背包租约。
local Guard=require(GetScriptDirectory()..'/THDFuncLib/backpack_guard')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Consumables=require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local I={}
local tasks=setmetatable({}, {__mode='k'})
local history=setmetatable({}, {__mode='k'})
local LIMIT,CONFIRM,STALL,BACKOFF=8,1,2,8
local protected={item_aegis=true,item_gem=true,item_kusanagi=true,item_tpscroll=true}

local function History(bot)
	if not history[bot] then history[bot]={nextStart=-90,failures=0,nextWait=-90} end
	return history[bot]
end
local function Log(bot,event,task,reason,extra)
	print(string.format('[BOT][YuyukoInventory] revision=R3 pid=%d time=%.3f event=%s stage=%s result=%s reason=%s %s',
		bot:GetPlayerID(),DotaTime(),event,tostring(task and task.stage or '-'),
		tostring(task and task.result or '-'),reason or '-',extra or ''))
end
local function Items(bot)
	local list,counts={},{}
	for slot=0,8 do
		local handle=bot:GetItemInSlot(slot)
		if handle and not handle:IsNull() then
			local name=handle:GetName()
			list[#list+1]={handle=handle,name=name,slot=slot}
			counts[name]=(counts[name] or 0)+1
		end
	end
	return list,counts
end
local function Signature(counts)
	local names={};for name,count in pairs(counts) do names[#names+1]=name..':'..count end
	table.sort(names);return table.concat(names,'|')
end
local function Find(list,handle)
	for _,entry in ipairs(list) do if entry.handle==handle then return entry end end
end
local function EmptyMain(bot)
	for slot=0,5 do if bot:GetItemInSlot(slot)==nil then return slot end end
	return -1
end
local function Unsafe(bot)
	if not bot:IsAlive() then return 'dead' end
	-- 仅忽略自己的库存锁，其他施法、队列、物品和英雄保护照常优先。
	if Actions.Protected(bot,'yuyuko_inventory') then return 'action_protected' end
	if Consumables.GetState(bot)~=nil then return 'consumable_owner' end
	if bot:WasRecentlyDamagedByAnyHero(5) or bot:WasRecentlyDamagedByTower(5)
	or #bot:GetNearbyHeroes(1600,true,BOT_MODE_NONE)>0 then return 'danger' end
	return nil
end
local function Finish(bot,task,reason,failed)
	Guard.Release(bot,task)
	tasks[bot]=nil;bot.THD_YuyukoInventoryUntil=nil
	local h=History(bot)
	h.nextStart=RealTime()+(failed and BACKOFF or 1)
	if failed then
		if h.failedSignature~=task.signature then h.failures=0 end
		h.failedSignature=task.signature;h.failures=h.failures+1
		-- 同一批材料两次失败后等待内容变化，不被原生换槽反复重新唤醒。
		if h.failures>=2 then h.blockedSignature=task.signature end
	else h.failures=0;h.failedSignature=nil;h.blockedSignature=nil end
	Log(bot,'finish',task,reason,'failed='..tostring(failed)..' swaps='..task.swaps)
end
local function Parts(name,spec)
	if name==spec.result and spec.components then return spec.components end
	return GetComponents(name) or {}
end
local function Plan(name,spec,list,path,visiting)
	if visiting[name] then return nil end
	visiting[name]=true
	local parts=Parts(name,spec)
	if #parts==0 or #parts>6 then visiting[name]=nil;return nil end
	local used,chosen,missing={},{},{}
	for _,part in ipairs(parts) do
		local selected
		for _,entry in ipairs(list) do
			if entry.name==part and not used[entry.handle] then selected=entry;break end
		end
		if selected then used[selected.handle]=true;chosen[#chosen+1]=selected
		else missing[#missing+1]=part end
	end
	local ancestors={name};for _,ancestor in ipairs(path) do ancestors[#ancestors+1]=ancestor end
	if #missing==0 then visiting[name]=nil;return {result=name,parts=chosen,ancestors=ancestors} end
	-- 优先完成已齐的子配方；不能要求所有未合成的基础零件同时塞进九格。
	for _,part in ipairs(missing) do
		local child=Plan(part,spec,list,ancestors,visiting)
		if child then visiting[name]=nil;return child end
	end
	visiting[name]=nil;return nil
end
function I.Active(bot) return tasks[bot]~=nil end

-- 模式评分可以调用：只续租/取消/到期，不发换槽命令。
function I.Update(bot)
	local task=tasks[bot]
	if not task then return false end
	local wall=RealTime()
	if wall>=task.deadline then Finish(bot,task,'deadline',true);return false end
	if task.updatedAt==DotaTime() then return true end
	task.updatedAt=DotaTime()
	local unsafe=Unsafe(bot)
	if unsafe then Finish(bot,task,unsafe,true);return false end
	if wall>=task.leaseAt then
		local ok,reason=Guard.Touch(bot,task)
		if not ok then Finish(bot,task,'lease_'..tostring(reason),true);return false end
		task.leaseAt=wall+0.35
	end
	bot.THD_YuyukoInventoryUntil=DotaTime()+math.min(0.4,task.deadline-wall)
	return true
end
local function ObservedResult(task,counts)
	if task.spec.permanent and task.spec.confirm() then return 'permanent_modifier' end
	if task.promote then return nil end
	for _,name in ipairs(task.ancestors) do
		if (counts[name] or 0)>(task.before[name] or 0) then return name end
	end
end
local function Swap(bot,task,entry,destination)
	local ok,reason=Guard.Touch(bot,task)
	if not ok then Finish(bot,task,'lease_'..tostring(reason),true);return false end
	if task.swaps>=10 then Finish(bot,task,'swap_budget',true);return false end
	local outgoing=bot:GetItemInSlot(destination)
	if task.phase~='restore' and outgoing then
		local known=false;for _,handle in ipairs(task.displaced) do if handle==outgoing then known=true end end
		if not known then task.displaced[#task.displaced+1]=outgoing end
	end
	task.pending={handle=entry.handle,to=destination,untilAt=RealTime()+CONFIRM}
	task.swaps=task.swaps+1;task.leaseAt=RealTime()+0.35
	Log(bot,'swap',task,task.phase,string.format('from=%d to=%d item=%s displaced=%s',
		entry.slot,destination,entry.name,outgoing and outgoing:GetName() or 'none'))
	bot:ActionImmediate_SwapItems(entry.slot,destination)
	Actions.NoteIssued(bot,'inventory')
	if entry.slot>=6 and destination<=5 and task.spec.onPromote then task.spec.onPromote(bot,entry.handle) end
	return true
end
function I.Think(bot)
	if not I.Update(bot) then return false end
	local task=tasks[bot];local now=RealTime()
	if now<task.nextStep then return true end
	task.nextStep=now+0.1
	local list,counts=Items(bot)
	local result=ObservedResult(task,counts)
	if result and task.phase~='restore' then
		task.phase='restore';task.pending=nil;task.progressAt=now
		Log(bot,'assembled',task,result)
	end
	if task.pending then
		local entry=Find(list,task.pending.handle)
		if entry and entry.slot==task.pending.to then
			Log(bot,'swap_confirmed',task,entry.name,'slot='..entry.slot)
			task.pending=nil;task.progressAt=now
		elseif now>=task.pending.untilAt then Finish(bot,task,'swap_not_confirmed',true);return false
		else return true end
	end
	if task.promote and task.phase~='restore' then
		local entry=Find(list,task.parts[1].handle)
		if entry and entry.slot<=5 then
			-- 永久槌从副包进入主包后可能还在六秒冷却，不能按普通配方两秒判失败。
			task.passiveUntil=task.passiveUntil or math.min(task.deadline,now+6.5)
			if now<task.passiveUntil then return true end
		end
	end
	if now-task.progressAt>STALL then Finish(bot,task,'no_progress',true);return false end
	if task.phase=='restore' then
		for _,handle in ipairs(task.displaced) do
			local entry=Find(list,handle)
			if entry and entry.slot>=6 then
				local empty=EmptyMain(bot)
				if empty>=0 then Swap(bot,task,entry,empty);return true end
				-- 主包确实装不下时交回原生排序，不把新成品与旧成装来回互换。
				Log(bot,'restore_deferred',task,'main_full','item='..entry.name)
			end
		end
		Finish(bot,task,'confirmed_and_released',false);return false
	end
	local required={}
	for _,part in ipairs(task.parts) do
		local entry=Find(list,part.handle)
		if not entry then Finish(bot,task,'component_changed',true);return false end
		required[entry.handle]=true
	end
	for _,part in ipairs(task.parts) do
		local entry=Find(list,part.handle)
		if entry.slot>=6 then
			local destination=EmptyMain(bot)
			if destination<0 then
				local cost=math.huge
				for _,candidate in ipairs(list) do
					if candidate.slot<=5 and not required[candidate.handle] and not protected[candidate.name]
					and GetItemCost(candidate.name)<cost then destination=candidate.slot;cost=GetItemCost(candidate.name) end
				end
			end
			if destination<0 then Finish(bot,task,'no_safe_slot',true);return false end
			Swap(bot,task,entry,destination);return true
		end
	end
	-- 全部材料在主包后只等结果，不重复发相同换槽。
	return true
end
function I.TryStart(bot,spec)
	if tasks[bot] then return I.Think(bot) end
	local h=History(bot);local now=RealTime()
	-- 未持有任务时半秒检查一次材料；已提交任务的续租/确认不受此节流影响。
	if now<h.nextStart or now<(h.nextPlan or -90) then return false end
	h.nextPlan=now+0.5
	if Unsafe(bot) or Guard.Owner(bot)~=nil then return false end
	local list,counts=Items(bot);local signature=Signature(counts)
	if signature==h.blockedSignature then return false end
	if h.failedSignature~=signature then h.failures=0;h.blockedSignature=nil end
	local plan
	if spec.permanent and not spec.confirm() then
		for _,entry in ipairs(list) do
			if entry.name==spec.result then plan={result=spec.result,parts={entry},ancestors={},promote=true};break end
		end
	end
	if not plan then
		if (counts[spec.result] or 0)>0 or (spec.permanent and spec.confirm()) then return false end
		plan=Plan(spec.result,spec,list,{}, {})
	end
	if not plan then
		if now>=h.nextWait then h.nextWait=now+15;Log(bot,'waiting',spec,'materials_or_delivery') end
		return false
	end
	local task={requester='yuyuko_inventory',stage=spec.stage,result=plan.result,spec=spec,
		parts=plan.parts,ancestors=plan.ancestors,promote=plan.promote,before=counts,signature=signature,
		phase='assemble',deadline=now+LIMIT,progressAt=now,nextStep=now,leaseAt=now+0.35,swaps=0,displaced={}}
	local ok,reason=Guard.Touch(bot,task)
	if not ok then
		tasks[bot]=task;Finish(bot,task,'lease_'..tostring(reason),true);return false
	end
	tasks[bot]=task
	Log(bot,'start',task,'complete_recipe','wall_budget='..LIMIT)
	return I.Think(bot)
end
return I
