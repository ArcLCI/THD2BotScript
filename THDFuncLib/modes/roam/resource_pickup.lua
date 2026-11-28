-- 只拾取战旗和本图神奇芒果；不丢现有装备腾格，不承担购买/合成事务。
local Config=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Consumables=require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local Towers=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Geometry=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Strategy=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/base_threat')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local NativeProgress=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/native_push_progress')
local UnitScan=require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local P={}
local allowed={item_roshans_banner=true,item_magic_mushroom=true}
local states=setmetatable({}, {__mode='k'})
local function State(bot)
	states[bot]=states[bot] or {nextSearch=-90,serial=0}
	return states[bot]
end
local function Count(bot,name)
	local n=0
	for slot=0,8 do local item=bot:GetItemInSlot(slot);if item and item:GetName()==name then n=n+math.max(1,item:GetCurrentCharges()) end end
	return n
end
local function CanPickUp(bot,name)
	if name~='item_magic_mushroom' then return true end
	-- 背包6-8格已有一格满堆叠芒果时，不再拾取新的芒果。
	for slot=6,8 do
		local item=bot:GetItemInSlot(slot)
		if item and item:GetName()==name and item:GetCurrentCharges()>=3 then return false end
	end
	return true
end
local function Room(bot)
	for slot=0,8 do if not bot:GetItemInSlot(slot) then return true end end
	return false
end
local function Safe(bot,point)
	local tower=Towers.Observe(bot,'resource_pickup')
	if not tower.available then return false end
	return Geometry.ValidateMovementSegment(bot:GetLocation(),point,tower.towers,96)
		and Geometry.ValidateLocalTerrainSegment(bot:GetLocation(),point,true)
end
local function Eligible(bot)
	if not Config.MAP_RESOURCES_ENABLED or not bot:IsAlive() or Actions.Protected(bot) or J.CanNotUseAction(bot) or Consumables.GetState(bot) then return false end
	if J.Retreat.ShouldYield(bot,J.Retreat.HIGH) or J.IsRoshanCommitmentActive(bot) or bot:WasRecentlyDamagedByAnyHero(2) then return false end
	local base=Strategy.GetBaseThreatSnapshot(nil,bot)
	return not (base and base.hardEmergency) and #(J.GetNearbyHeroes(bot,1200,true,BOT_MODE_NONE) or {})==0
end
local function Log(bot,task,event,reason,origin)
	if Config.DEBUG then print(string.format('[BOT][ResourcePickup] run=%s time=%.3f pid=%s event=%s item=%s key=%s reason=%s deadline=%.3f schema=2 team=%s origin=%s task_generation=%s',
		Config.RUN_ID,DotaTime(),bot:GetPlayerID(),event,task.itemName,task.key,reason,task.deadline,
		bot:GetTeam(),origin or 'provider',tostring(task.generation))) end
end
function P.Prepare(bot)
	local state,now=State(bot),DotaTime()
	if not Eligible(bot) or Tasks.HasOtherExecution(bot,'roam') then return nil end
	-- 推进小组仍在取得实际进展时不为普通掉落离队，已发拾取只完成短确认。
	if NativeProgress.ShouldPreserve(bot) and not (state.task and state.task.pickupAt) then return nil end
	if state.task and now<state.task.deadline and (state.task.pickupAt or CanPickUp(bot,state.task.itemName)) then
		local task={};for k,v in pairs(state.task) do task[k]=v end
		task.preparedAt,task.validUntil=now,math.min(now+Config.CANDIDATE_TTL,task.deadline)
		return task,task.pickupAt and 0.96 or 0.5
	end
	if now<state.nextSearch or not Room(bot) then return nil end
	state.nextSearch=now+1
	local best,range
	for _,drop in pairs(UnitScan.Drops(bot).list) do
		local item=drop.item
		if item and not item:IsNull() and allowed[item:GetName()] and drop.location and IsLocationVisible(drop.location)
			and (not drop.owner or drop.owner==bot) and CanPickUp(bot,item:GetName()) then
			local distance=GetUnitToLocationDistance(bot,drop.location)
			if distance<=1000 and (not range or distance<range) and Safe(bot,drop.location) then best,range=drop,distance end
		end
	end
	if not best then return nil end
	state.serial=state.serial+1
	local task={executionVersion=2,key='resource_pickup:'..state.serial,provider='resource_pickup',intent='move',
		item=best.item,itemName=best.item:GetName(),location=best.location,before=Count(bot,best.item:GetName()),
		preparedAt=now,validUntil=now+Config.CANDIDATE_TTL,deadline=now+8,stallSeconds=3,tolerance=48,reason='resource_pickup',mode=BOT_MODE_ROAM}
	state.task=task;Log(bot,task,'prepared','visible_safe_drop');return task,0.5
end
-- 仅收集本机库存终态；模式退出时可复用，不发动作或刷新确认期限。
function P.ObserveCompletion(bot,task,origin)
	if Count(bot,task.itemName)>task.before then Log(bot,task,'confirmed','inventory_increased',origin or 'unknown');return {status='COMPLETE',reason='resource_inventory_increased'} end
end
-- 仅在已发拾取的退出窗口记录原身份；不调用会清理保护状态的Actions.Protected。
function P.LogEndCheck(bot,task,active,state,now,canObserve)
	if not Config.DEBUG or not ((task and task.provider=='resource_pickup' and task.pickupAt~=nil)
	or (active and active.provider=='resource_pickup' and active.pickupAt~=nil)) then return end
	local ability=bot:GetCurrentActiveAbility()
	local phase,abilityChannel=false,false
	if ability and not ability:IsNull() then phase,abilityChannel=ability:IsInAbilityPhase(),ability:IsChanneling() end
	print(string.format('[BOT][ResourcePickup] schema=2 run=%s time=%.3f pid=%s team=%s event=end_check origin=on_end can_observe=%s state_provider=%s task_provider=%s active_provider=%s execution_owner=%s task_owner=%s state_key=%s key=%s active_key=%s task_generation=%s active_generation=%s same_task=%s same_key=%s same_generation=%s pickup_at=%s intent=%s deadline=%s deadline_ok=%s alive=%s ability_phase=%s ability_channeling=%s channeling=%s',
		Config.RUN_ID,now,bot:GetPlayerID(),bot:GetTeam(),tostring(canObserve==true),tostring(state.provider),
		tostring(task and task.provider),tostring(active and active.provider),tostring(bot.THD_ExecutionOwner),tostring(task and task.owner),
		tostring(state.key),tostring(task and task.key),tostring(active and active.key),tostring(task and task.generation),tostring(active and active.generation),
		tostring(task~=nil and active==task),tostring(task~=nil and task.key~=nil and state.key==task.key),
		tostring(task~=nil and task.generation~=nil and active~=nil and active.generation==task.generation),
		tostring(task and task.pickupAt),tostring(task and task.intent),tostring(task and task.deadline),
		tostring(task~=nil and task.deadline~=nil and now<task.deadline),tostring(bot:IsAlive()),tostring(phase),tostring(abilityChannel),tostring(bot:IsChanneling())))
end
function P.Execute(bot,task)
	State(bot).task=task
	local completion=P.ObserveCompletion(bot,task,'think')
	if completion then return completion end
	if Actions.Protected(bot) then return {status='PROTECTED',reason='protected_lifecycle'} end
	if not Eligible(bot) then return {status='INVALID',reason='resource_pickup_unsafe'} end
	local drop=task.item and not task.item:IsNull() and UnitScan.Drops(bot).byItem[task.item]
	if not drop then return {status='COMPLETE',reason='resource_drop_gone_unattributed'} end
	if not Room(bot) then return {status='INVALID',reason='resource_inventory_full'} end
	if task.pickupAt then
		if DotaTime()>=task.deadline then return {status='INVALID',reason='resource_pickup_unconfirmed'} end
		return {status='WAITING',reason='resource_pickup_confirmation',deadline=task.deadline}
	end
	if not CanPickUp(bot,task.itemName) then return {status='INVALID',reason='resource_mango_backpack_full'} end
	if NativeProgress.ShouldPreserve(bot) then return {status='INVALID',reason='productive_push_assignment'} end
	if not Safe(bot,drop.location) then return {status='BLOCKED',reason='resource_pickup_path'} end
	if GetUnitToLocationDistance(bot,drop.location)>150 then
		task.location=drop.location;local before=Tasks.Capture(bot)
		J.ActionMoveToLocation(bot,'resource_pickup',task.location,0.4,48,function(point) return Safe(bot,point) end)
		return Tasks.ResultAfter(bot,task,before)
	end
	bot:Action_PickUpItem(task.item);Actions.NoteIssued(bot,'inventory',task.item)
	task.pickupAt=DotaTime();task.intent='wait';task.deadline=math.min(task.deadline,task.pickupAt+1.5)
	Log(bot,task,'issued','await_inventory');return {status='WAITING',reason='resource_pickup_confirmation',deadline=task.deadline}
end
function P.End(bot,task,reason)
	if task then Log(bot,task,'released',reason or 'mode_end') end
	local state=State(bot);state.task=nil;state.nextSearch=DotaTime()+3
end
return P
