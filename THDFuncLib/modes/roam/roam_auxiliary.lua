local CandidateDebug = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_candidate_debug')
require(GetScriptDirectory() .. "/thd2_item_function")

local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Utils = require(GetScriptDirectory()..'/THDFuncLib/utils')
local Timer = require(GetScriptDirectory()..'/thd2_timer')
local FlandreUltimate = require(GetScriptDirectory()..'/THDFuncLib/heroes/flandre/flandre_ultimate')
local SunnyUltimate = require(GetScriptDirectory()..'/THDFuncLib/heroes/sunny/sunny_ultimate')
local YuukaCombo = require(GetScriptDirectory()..'/THDFuncLib/heroes/yuuka/yuuka_combo')
local Yuyuko = require(GetScriptDirectory()..'/THDFuncLib/heroes/yuyuko/yuyuko_state')
local NitoriPoke = require(GetScriptDirectory()..'/THDFuncLib/heroes/nitori/nitori_poke')
local Consumables = require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local ExecutionConfig=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')

-- 每个Bot持有独立闭包：英雄句柄、任务、拾取与技能缓存不能跨英雄共享。
local function CreateAuxiliary(bot)
local Auxiliary = {}
local pendingTask,activeTask=nil,nil
local pickupRetryAt=-90
local itemScanInterval=1.0

local ROAM_DESIRE_INTERVAL = 1.0
local ROAM_DESIRE_LATE_INTERVAL = 5.0
local ROAM_DESIRE_STAGGER = 0.09
local ROAM_LATE_GAME_TIME = 25 * 60

local KUSANAGI_ITEM_NAME = "item_kusanagi"
local PICKUP_ITEM_NAMES = { item_kusanagi = true, item_gem = true }
local KUSANAGI_DROP_RETRY_INTERVAL = 1.0
local KUSANAGI_DROP_TIMEOUT = 3.0
local KUSANAGI_RETRY_COOLDOWN = 10.0
local KUSANAGI_RECOVERY_GRACE = 2.0
local KUSANAGI_RECOVERY_PICKUP_RADIUS = 500
local KUSANAGI_DISPLACEMENT_PROTECTED_ITEMS = {
	item_ward_observer = true,
	item_ward_sentry = true,
	item_jiduzhixinyan = true,
}

local botName = bot:GetUnitName()
local cAbility = nil
local ConsiderHeroSpecificRoaming = {}
local HeroSpecificProvider = {}

ConsiderHeroSpecificRoaming['npc_dota_hero_necrolyte'] = function() return Yuyuko.GetDesire(bot) end
HeroSpecificProvider['npc_dota_hero_necrolyte'] = 'yuyuko_entry'
local cachedProvider = 'none'

local droppedCheck = -90
local pickedItem = nil
local debugPrinted = false
local edibleCheck = 900
local edibleItem = nil
local edibleItemSlot = -1
local itemEdibleNames = {
	"item_mushroom_kebab_immediate",
	"item_mushroom_pie_immediate",
	"item_mushroom_soup_immediate",
}

local displacedItem = nil
local displacedItemDropTime = -90
local displacedItemStartTime = -90
local blockedKusanagiItem = nil
local blockedKusanagiUntil = -90

local function IsItemInBotInventory(item)
	if item == nil then return false end
	for slot = 0, 8 do
		if bot:GetItemInSlot(slot) == item then return true end
	end
	return false
end

local function HasPendingPickupConversion()
	-- 两种掉落物都会由游戏侧兑换，等待腾出的格子后再回收原装备。
	return bot:FindItemSlot(KUSANAGI_ITEM_NAME) >= 0 or bot:FindItemSlot("item_gem") >= 0
end

local function FindDroppedItemByHandle(item)
	if item == nil then return nil end
	for _, drop in pairs(GetDroppedItemList()) do
		if drop ~= nil and drop.item == item then return drop end
	end
	return nil
end

local function ClearDisplacedItem()
	displacedItem = nil
	displacedItemDropTime = -90
	displacedItemStartTime = -90
end

local function GetLeastValuableRecoverableItemSlot()
	local minPrice = math.huge
	local minSlot = -1
	for slot = 0, 8 do
		local item = bot:GetItemInSlot(slot)
		if item ~= nil
			and not IsCanNotSwitchItem(item:GetName())
			and not KUSANAGI_DISPLACEMENT_PROTECTED_ITEMS[item:GetName()]
		then
			local cost = GetItemCost(item:GetName())
			if cost < minPrice then
				minPrice = cost
				minSlot = slot
			end
		end
	end
	return minSlot
end

local function GetPickupMainSlot(unit)
	unit = unit or bot
	local minPrice = math.huge
	local minSlot = -1
	for slot = 0, 5 do
		local item = unit:GetItemInSlot(slot)
		if item == nil then return slot end
		if not IsCanNotSwitchItem(item:GetName())
			and not KUSANAGI_DISPLACEMENT_PROTECTED_ITEMS[item:GetName()]
		then
			local cost = GetItemCost(item:GetName())
			if cost < minPrice then
				minPrice = cost
				minSlot = slot
			end
		end
	end
	return minSlot
end

local function CanMakePickupMainSlot(unit)
	return unit:FindItemSlot(KUSANAGI_ITEM_NAME) < 0
		and unit:FindItemSlot("item_gem") < 0
		and GetPickupMainSlot(unit) ~= -1
end

local function GetPickupDesire()
	-- 安全拾取需要高于普通攻击欲望；有可见敌人时不强抢战斗控制权。
	if #bot:GetNearbyHeroes(1600, true, BOT_MODE_NONE) == 0 then
		return BOT_MODE_DESIRE_ABSOLUTE * 0.98
	end
	return BOT_MODE_DESIRE_VERYHIGH
end

local function GetPlayerID(unit)
	if unit == nil or unit.GetPlayerID == nil then return -1 end
	local ok, playerID = pcall(function() return unit:GetPlayerID() end)
	return ok and playerID or -1
end

local function GetPickupClaimant(location)
	local candidates = {}
	local seen = {}
	local teamPlayers = nil
	if GetTeamPlayers ~= nil then
		local team = bot.GetTeam ~= nil and bot:GetTeam() or nil
		local ok, result = pcall(function() return GetTeamPlayers(team) end)
		if ok and type(result) == 'table' then teamPlayers = result end
	end
	local teamSize = teamPlayers ~= nil and #teamPlayers or 0
	if teamSize <= 0 then teamSize = 5 end
	if GetTeamMember ~= nil then
		for index = 1, teamSize do
			local ok, member = pcall(function() return GetTeamMember(index) end)
			if ok and member ~= nil then table.insert(candidates, member) end
		end
	end
	table.insert(candidates, bot)

	local claimant = nil
	local claimantDistance = math.huge
	local claimantID = math.huge
	for _, member in ipairs(candidates) do
		local memberID = GetPlayerID(member)
		local key = memberID >= 0 and ('player:' .. tostring(memberID)) or tostring(member)
		if not seen[key] then
			seen[key] = true
			local alive = member.IsAlive == nil or member:IsAlive()
			local isBot = member.IsBot == nil or member:IsBot()
			local distance = GetUnitToLocationDistance(member, location)
			if alive and isBot and distance <= 900 and CanMakePickupMainSlot(member)
				and (distance < claimantDistance
					or (distance == claimantDistance and memberID < claimantID))
			then
				claimant = member
				claimantDistance = distance
				claimantID = memberID
			end
		end
	end
	return claimant
end

local function CheckHighPriorityChannelAbility(abilityName)
	if cAbility == nil then cAbility = bot:GetAbilityByName(abilityName) end
	if J.IsAbilityInChannelPhase(cAbility) then
		return BOT_MODE_DESIRE_ABSOLUTE
	end
	return BOT_MODE_DESIRE_NONE
end

ConsiderHeroSpecificRoaming['npc_dota_hero_mirana'] = function()
	return CheckHighPriorityChannelAbility("ability_thdots_reisenOld03")
end
HeroSpecificProvider['npc_dota_hero_mirana'] = 'channel_reisen'

ConsiderHeroSpecificRoaming['npc_dota_hero_naga_siren'] = function()
	return FlandreUltimate.GetModeDesire(bot)
end
HeroSpecificProvider['npc_dota_hero_naga_siren'] = 'flandre_ultimate'

ConsiderHeroSpecificRoaming['npc_dota_hero_rattletrap'] = function()
	return SunnyUltimate.GetModeDesire(bot)
end
HeroSpecificProvider['npc_dota_hero_rattletrap'] = 'sunny_ultimate'

ConsiderHeroSpecificRoaming['npc_dota_hero_venomancer'] = function()
	return YuukaCombo.GetModeDesire(bot)
end
HeroSpecificProvider['npc_dota_hero_venomancer'] = 'yuuka_combo'

ConsiderHeroSpecificRoaming['npc_dota_hero_spectre'] = function()
	return NitoriPoke.GetModeDesire(bot)
end
HeroSpecificProvider['npc_dota_hero_spectre'] = 'nitori_poke'

local function OwnsTask(task)
	if type(task)~='table' or task.auxiliaryOwner~=bot then return false end
	-- 英雄专用任务还必须匹配英雄类型，不能仅凭相同任务名字获得保护。
	return (task.source~=nil and task.source==HeroSpecificProvider[bot:GetUnitName()])
		or task.source=='kusanagi_pickup' or task.source=='kusanagi_recovery' or task.source=='edible_swap'
end

local function ScanEdibleItem()
	if DotaTime() < edibleCheck + 2.0 then return end
	local item = nil
	local breakLoop = false
	for slot = 6, 8 do
		item = bot:GetItemInSlot(slot)
		if item ~= nil then
			for _, itemName in pairs(itemEdibleNames) do
				if item:GetName() == itemName then
					edibleItemSlot = slot
					breakLoop = true
					break
				end
			end
			if breakLoop then break end
		end
	end
	edibleItem = breakLoop and item or nil
	edibleCheck = DotaTime()
end

local function ScanDroppedPickupItems()
	if DotaTime() < droppedCheck + 2.0 then return BOT_MODE_DESIRE_NONE end
	if blockedKusanagiItem ~= nil and DotaTime() >= blockedKusanagiUntil then
		blockedKusanagiItem = nil
		blockedKusanagiUntil = -90
	end

	for _, drop in pairs(GetDroppedItemList()) do
		if drop.item ~= nil
			and drop.item ~= blockedKusanagiItem
			and PICKUP_ITEM_NAMES[drop.item:GetName()]
			and GetPickupClaimant(drop.location) == bot
		then
			pickedItem = drop
			return GetPickupDesire()
		end
	end
	droppedCheck = DotaTime()
	return BOT_MODE_DESIRE_NONE
end

local function ComputeDesire()
	cachedProvider = 'none'
	if not Utils.AllowModeDesire(bot, 'roam') then CandidateDebug.Note('mode_switch_lock'); return BOT_MODE_DESIRE_NONE end
	botName = bot:GetUnitName()

	if not debugPrinted then
		-- 常规运行不输出游走辅助入口与 Lua 版本探针。
		-- native 适配证据由独立插件记录。
		debugPrinted = true
	end

	if not bot:IsAlive() or bot:GetCurrentActionType() == BOT_ACTION_TYPE_DELAY then
		CandidateDebug.Note('dead_or_delay_action')
		return BOT_MODE_DESIRE_NONE
	end

	local roamDesireInterval = ROAM_DESIRE_INTERVAL
	if DotaTime() > ROAM_LATE_GAME_TIME then roamDesireInterval = ROAM_DESIRE_LATE_INTERVAL end
	if DotaTime() > 30 * 60
		and not J.IsRoshanCommitmentActive(bot)
		and not J.Utils.IsTeamPushingSecondTierOrHighGround(bot)
		and #bot:GetNearbyHeroes(1600, true, BOT_MODE_NONE) == 0
	then
		roamDesireInterval = 7.0
	end

	itemScanInterval=roamDesireInterval
	ScanEdibleItem()
	if edibleItem ~= nil and bot:HasModifier("modifier_fountain_aura_buff") then
		cachedProvider = 'edible_swap'
		CandidateDebug.Note('edible_swap')
		return BOT_MODE_DESIRE_VERYHIGH + 0.1
	end
	local desire = ScanDroppedPickupItems()
	if desire > BOT_MODE_DESIRE_NONE then cachedProvider = 'kusanagi_pickup' end
	CandidateDebug.Note('no_item_task_or_kusanagi')
	return desire
end

local function EvaluateDesire()
	local specialRoaming = ConsiderHeroSpecificRoaming[bot:GetUnitName()]
	if specialRoaming ~= nil then
		local desire = specialRoaming()
		if desire ~= nil and desire > 0 then
			CandidateDebug.Note('hero_auxiliary')
			return desire, HeroSpecificProvider[bot:GetUnitName()] or 'hero_specific'
		end
	end

	if activeTask~=nil and activeTask.source=='kusanagi_pickup' then
		-- 已取得所有权后复核同一掉落物，扫描节流不能被解释成任务失效。
		local checked=activeTask
		if ExecutionConfig.RoamEnabled() then checked={};for k,v in pairs(activeTask) do checked[k]=v end end
		checked.at=DotaTime()
		pendingTask=nil
		local held=Auxiliary.Recheck(checked,ExecutionConfig.RoamEnabled())
		if held>0 then
			pendingTask={};for k,v in pairs(checked) do pendingTask[k]=v end
			pickedItem=activeTask.item
			return held,activeTask.source
		end
		activeTask=nil
		pickedItem=nil
	end

	if pickedItem ~= nil and HasPendingPickupConversion() then pickedItem = nil end
	local shouldYieldToRetreat = J.Retreat.ShouldYield(bot, J.Retreat.HIGH)
	if displacedItem ~= nil and pickedItem == nil then
		if IsItemInBotInventory(displacedItem) then
			if DotaTime() >= displacedItemStartTime + KUSANAGI_DROP_TIMEOUT then ClearDisplacedItem() end
		elseif not HasPendingPickupConversion() then
			local droppedItem = FindDroppedItemByHandle(displacedItem)
			if droppedItem ~= nil
				and GetUnitToLocationDistance(bot, droppedItem.location) <= KUSANAGI_RECOVERY_PICKUP_RADIUS
			then
				CandidateDebug.Note('item_recovery_near')
				return BOT_MODE_DESIRE_ABSOLUTE * 0.98, 'kusanagi_recovery'
			end
			if droppedItem ~= nil and not shouldYieldToRetreat then CandidateDebug.Note('item_recovery'); return BOT_MODE_DESIRE_VERYHIGH, 'kusanagi_recovery' end
			if droppedItem == nil and DotaTime() <= displacedItemDropTime + KUSANAGI_RECOVERY_GRACE then
				CandidateDebug.Note('item_recovery_grace')
				return BOT_MODE_DESIRE_VERYHIGH, 'kusanagi_recovery'
			end
			if droppedItem ~= nil then CandidateDebug.Note('item_recovery_retreat'); return BOT_MODE_DESIRE_NONE end
			ClearDisplacedItem()
		end
	end

	if shouldYieldToRetreat then
		pickedItem = nil
		CandidateDebug.Note('high_retreat')
		return BOT_MODE_DESIRE_NONE
	end
	local desire = Utils.GetCachedModeDesire(bot, 'roam_auxiliary', ComputeDesire,itemScanInterval)
	if desire == nil or desire <= BOT_MODE_DESIRE_NONE then return BOT_MODE_DESIRE_NONE, 'none' end
	return desire, cachedProvider
end

function Auxiliary.GetDesire()
	local score,source=EvaluateDesire()
	if score~=nil and score>0 then
		pendingTask={auxiliaryOwner=bot,source=source,reason=source,score=score,at=DotaTime(),item=pickedItem,edible=edibleItem,slot=edibleItemSlot}
	else pendingTask=nil end
	if pendingTask~=nil and source~=HeroSpecificProvider[bot:GetUnitName()] then
		local checked=Auxiliary.Recheck(nil,ExecutionConfig.RoamEnabled())
		if checked<=0 then pendingTask=nil;return 0,'none' end
		-- 使用即时复核的欲望，避免缓存的安全状态继续压过新出现的战斗。
		score=checked
		pendingTask.score=checked
	end
	return score,source
end

function Auxiliary.Recheck(candidate,readOnly)
	-- 旧路由会传入 bot（原接口忽略该参数）；仅接收带 source 的新任务快照。
	if type(candidate)~='table' or candidate.source==nil then candidate=nil end
	local task=candidate or pendingTask or activeTask
	if not OwnsTask(task) or DotaTime()-task.at>2 then return 0,'none' end
	local source=task.source
	local provider=ConsiderHeroSpecificRoaming[bot:GetUnitName()]
	if provider~=nil and source==HeroSpecificProvider[bot:GetUnitName()] then
		-- 英雄模块已有各自缓存、前摇/引导/超时检查，不重扫普通物品候选。
		return provider(),source
	end
	if J.Retreat.ShouldYield(bot,J.Retreat.HIGH) then return 0,'none' end
	if source=='kusanagi_recovery' then return displacedItem~=nil and task.score or 0,source end
	if source=='edible_swap' then
		return task.edible~=nil and bot:GetItemInSlot(task.slot)==task.edible
			and bot:HasModifier('modifier_fountain_aura_buff') and task.score or 0,source
	end
	if source=='kusanagi_pickup' then
		local drop=task.item~=nil and FindDroppedItemByHandle(task.item.item) or nil
		if drop==nil or HasPendingPickupConversion() or DotaTime()<pickupRetryAt then return 0,source end
		if not CanMakePickupMainSlot(bot) then return 0,source end
		local distance=GetUnitToLocationDistance(bot,drop.location)
		if distance>1100 then return 0,source end
		local progress=activeTask~=nil and activeTask.source==source and activeTask or task
		if readOnly then local copy={};for k,v in pairs(progress) do copy[k]=v end;progress=copy end
		if progress.bestDistance==nil or distance<progress.bestDistance-48 then
			progress.bestDistance,progress.progressAt=distance,DotaTime()
		end
		if DotaTime()-(progress.progressAt or DotaTime())>6 then
			if not readOnly then pickupRetryAt=DotaTime()+3 end
			return 0,source
		end
		return GetPickupDesire(),source
	end
	return 0,'none'
end

local function TryHandleDisplacedItem()
	if displacedItem == nil then return false end
	if HasPendingPickupConversion() then
		pickedItem = nil
		return false
	end

	local shouldYieldToRetreat = J.Retreat.ShouldYield(bot, J.Retreat.HIGH)
	if shouldYieldToRetreat then pickedItem = nil end
	if J.CanNotUseAction(bot) then return true end

	if pickedItem ~= nil then
		local currentDroppedItem = FindDroppedItemByHandle(pickedItem.item)
		if currentDroppedItem == nil then
			pickedItem = nil
		elseif IsItemInBotInventory(displacedItem) then
			if DotaTime() >= displacedItemStartTime + KUSANAGI_DROP_TIMEOUT then
				blockedKusanagiItem = pickedItem.item
				blockedKusanagiUntil = DotaTime() + KUSANAGI_RETRY_COOLDOWN
				pickedItem = nil
				ClearDisplacedItem()
				return false
			end
			if DotaTime() >= displacedItemDropTime + KUSANAGI_DROP_RETRY_INTERVAL then
				displacedItemDropTime = DotaTime()
				bot:Action_DropItem(displacedItem, bot:GetLocation())
				Actions.NoteIssued(bot,'inventory')
			end
			return true
		else
			pickedItem = currentDroppedItem
			if GetUnitToLocationDistance(bot, pickedItem.location) > KUSANAGI_RECOVERY_PICKUP_RADIUS then
				J.ActionMoveToLocation(bot, "roam_pick_item", pickedItem.location, 0.5)
				return true
			end

			local emptyBackpackSlot = GetEmptyBackpackSlot(bot)
			local lessValItem = GetPickupMainSlot()
			if lessValItem == -1 then
				pickedItem = nil
				return true
			end
			local lessValItemHandle = bot:GetItemInSlot(lessValItem)
			if lessValItemHandle ~= nil and emptyBackpackSlot == -1 then
				pickedItem = nil
				return true
			end
			if emptyBackpackSlot ~= -1 and lessValItemHandle ~= nil then
				bot:ActionImmediate_SwapItems(lessValItem, emptyBackpackSlot)
				Actions.NoteIssued(bot,'inventory')
			end
			bot:Action_PickUpItem(pickedItem.item)
			Actions.NoteIssued(bot,'inventory')
			return true
		end
	end

	if IsItemInBotInventory(displacedItem) then
		if DotaTime() >= displacedItemStartTime + KUSANAGI_DROP_TIMEOUT then
			ClearDisplacedItem()
			return false
		end
		return true
	end

	local droppedItem = FindDroppedItemByHandle(displacedItem)
	if droppedItem == nil then
		if DotaTime() > displacedItemDropTime + KUSANAGI_RECOVERY_GRACE then
			ClearDisplacedItem()
			return false
		end
		return true
	end

	local distance = GetUnitToLocationDistance(bot, droppedItem.location)
	if distance > KUSANAGI_RECOVERY_PICKUP_RADIUS then
		if not shouldYieldToRetreat then
			J.ActionMoveToLocation(bot, "roam_recover_kusanagi_item", droppedItem.location, 0.5)
		end
	elseif GetEmptyInventoryAmount(bot) > 0 then
		bot:Action_PickUpItem(droppedItem.item)
		Actions.NoteIssued(bot,'inventory')
	end
	return true
end

function Auxiliary.Think()
	-- 必须先于消耗品、拾取和库存恢复；保护R时Think自身也不发替换动作。
	if Yuyuko.IsHero(bot) and Yuyuko.GetDesire(bot)>0 then Yuyuko.Think(bot);return end
	-- 华扇的施法和短库存换位窗口先于拾取/消耗品租约，防止覆盖已提交命令。
	if J.IsKasenActionProtected(bot) or DotaTime() < (bot.THD_KasenInventoryUntil or -90) then return end
	if activeTask~=nil and activeTask.source=='kusanagi_pickup' then pickedItem=activeTask.item end
	-- 消耗品租约活跃时，草薙剑回收与食用物交换必须让行，避免双方争抢同一主背包格。
	if Consumables.GetState(bot) ~= nil then
		if Consumables.Think(bot) then return end
	end
	-- 临时腾格恢复必须优先，避免英雄专用 Think 覆盖拾取或回收动作。
	if TryHandleDisplacedItem() then return end
	if NitoriPoke.Think(bot) then return end
	if YuukaCombo.Think(bot) then return end
	if FlandreUltimate.Think(bot) then return end
	if SunnyUltimate.Think(bot) then return end
	if CheckHighPriorityChannelAbility("ability_thdots_reisenOld03") > 0 then return end
	if not Timer.ShouldRunBotTask(bot, 'roam_auxiliary_think', 0.25, 0.04) then return end
	if J.CanNotUseAction(bot) then return end
	if J.Retreat.ShouldYield(bot, J.Retreat.HIGH) then
		pickedItem = nil
		return
	end

	if edibleItem ~= nil then
		local lessValItem = GetMainInvLessValItemSlot(bot)
		if lessValItem ~= -1 and edibleItemSlot ~= -1 and bot:HasModifier("modifier_fountain_aura_buff") then
			bot:ActionImmediate_SwapItems(lessValItem, edibleItemSlot)
			Actions.NoteIssued(bot,'inventory')
		end
	end

	if pickedItem == nil then return end
	local currentDroppedItem = FindDroppedItemByHandle(pickedItem.item)
	if currentDroppedItem == nil then
		pickedItem = nil
		return
	end
	pickedItem = currentDroppedItem

	if GetUnitToLocationDistance(bot, pickedItem.location) > 500 then
		J.ActionMoveToLocation(bot, "roam_pick_item", pickedItem.location, 0.5)
		return
	end
	if GetUnitToLocationDistance(bot, pickedItem.location) <= 150 then
		local emptyBackpackSlot = GetEmptyBackpackSlot(bot)
		local lessValItem = GetPickupMainSlot()
		if lessValItem == -1 then
			pickedItem = nil
			return
		end

		local lessValItemHandle = bot:GetItemInSlot(lessValItem)
		if lessValItemHandle ~= nil and emptyBackpackSlot == -1 then
			if displacedItem == nil then
				local displacedSlot = GetLeastValuableRecoverableItemSlot()
				if displacedSlot == -1 then
					pickedItem = nil
					return
				end

				-- 九格全满时先临时丢下最低价值物品，兑换后再自动捡回。
				displacedItem = bot:GetItemInSlot(displacedSlot)
				displacedItemDropTime = DotaTime()
				displacedItemStartTime = displacedItemDropTime
				bot:Action_DropItem(displacedItem, bot:GetLocation())
				Actions.NoteIssued(bot,'inventory')
			elseif IsItemInBotInventory(displacedItem)
				and DotaTime() >= displacedItemDropTime + KUSANAGI_DROP_RETRY_INTERVAL
			then
				displacedItemDropTime = DotaTime()
				bot:Action_DropItem(displacedItem, bot:GetLocation())
				Actions.NoteIssued(bot,'inventory')
			end
			return
		end
		if emptyBackpackSlot ~= -1 and lessValItemHandle ~= nil then
			bot:ActionImmediate_SwapItems(lessValItem, emptyBackpackSlot)
			Actions.NoteIssued(bot,'inventory')
		end
	end
	bot:Action_PickUpItem(pickedItem.item)
	Actions.NoteIssued(bot,'inventory')
end

function Auxiliary.NeedsHandoff()
	return pendingTask~=nil and (activeTask==nil or pendingTask.source~=activeTask.source
		or (pendingTask.item and pendingTask.item.item)~=(activeTask.item and activeTask.item.item)
		or pendingTask.edible~=activeTask.edible)
end

function Auxiliary.OnStart(snapshot)
	-- 旧调用传入 bot；新契约传入已评分快照，不能提交其他 GetDesire 改写的 pending。
	if type(snapshot)=='table' and snapshot.source~=nil then
		if not OwnsTask(snapshot) then return false end
		pendingTask=snapshot
	end
	if pendingTask and not OwnsTask(pendingTask) then return false end
	activeTask=nil
	if pendingTask~=nil then activeTask={};for k,v in pairs(pendingTask) do activeTask[k]=v end end
	if activeTask~=nil then
		pickedItem,edibleItem,edibleItemSlot=activeTask.item,activeTask.edible,activeTask.slot
		activeTask.progressAt=DotaTime()
	end
	return activeTask~=nil
end

function Auxiliary.OnEnd()
	activeTask,pendingTask=nil,nil
	if bot.THD_ModeDesireCache then bot.THD_ModeDesireCache.roam_auxiliary=nil end
	pickedItem = nil
	NitoriPoke.OnEnd(bot)
end

function Auxiliary.PrepareExecutable(score,source)
	local task=pendingTask
	if not OwnsTask(task) or task.source~=source or score<=0 then return nil end
	local snapshot={};for key,value in pairs(task) do snapshot[key]=value end
	local item=snapshot.item and snapshot.item.item or snapshot.edible
	local location=snapshot.item and snapshot.item.location or bot:GetLocation()
	if source=='kusanagi_recovery' and displacedItem then
		item=displacedItem
		local dropped=FindDroppedItemByHandle(displacedItem)
		if dropped then location=dropped.location end
	end
	return {auxiliaryOwner=bot,executionVersion=2,key='auxiliary:'..tostring(source)..':'..tostring(item),provider='auxiliary',
		intent='provider',source=source,auxiliary=snapshot,location=location,reason=source,
		preparedAt=DotaTime(),validUntil=DotaTime()+ExecutionConfig.CANDIDATE_TTL,
		progressPolicy='provider_lifecycle',externalProgress=source~='kusanagi_pickup' and source~='kusanagi_recovery',stallSeconds=6}
end

function Auxiliary.PendingConfirmation()
	local lease=Consumables.GetState(bot)
	if lease and Consumables.IsCastConfirmationPending(bot) then return lease.deadline,'consumable_confirmation' end
	if displacedItem and HasPendingPickupConversion() then return displacedItemStartTime+KUSANAGI_DROP_TIMEOUT,'pickup_conversion' end
	if DotaTime()<(bot.THD_KasenInventoryUntil or -90) then return bot.THD_KasenInventoryUntil,'kasen_inventory' end
	return nil
end

function Auxiliary.ExecutePlan(plan)
	-- 先验证任务归属，再读取保护；其他英雄的保护不能替当前Bot占用模式。
	if not OwnsTask(plan) or not OwnsTask(plan.auxiliary)
		or plan.source~=plan.auxiliary.source then return {status='INVALID',reason='auxiliary_owner_mismatch'} end
	if Actions.Protected(bot) then return {status='PROTECTED',reason='protected_lifecycle'} end
	local confirmation,why=Auxiliary.PendingConfirmation()
	local score=Auxiliary.Recheck(plan.auxiliary)
	if score<=0 and not confirmation then return {status='COMPLETE',reason='auxiliary_ended'} end
	local before=Tasks.Capture(bot)
	Auxiliary.Think()
	confirmation,why=Auxiliary.PendingConfirmation()
	if displacedItem and not confirmation then
		-- 丢装/掉落出现的确认窗口使用既有绝对期限，不能每次 Think 延长。
		confirmation=IsItemInBotInventory(displacedItem) and displacedItemStartTime+KUSANAGI_DROP_TIMEOUT
			or displacedItemDropTime+KUSANAGI_RECOVERY_GRACE
		why='displaced_item_confirmation'
	end
	return Tasks.ResultAfter(bot,plan,before,confirmation,why)
end
return Auxiliary
end

local M={}
local function Current(unit)
	local bot=GetBot()
	-- 显式调用者必须是当前原生动作主体；拒绝旧脚本句柄，不替其他Bot执行。
	if not bot or (unit and unit~=bot) then return nil end
	if not bot.THD_RoamAuxiliaryR1 then bot.THD_RoamAuxiliaryR1=CreateAuxiliary(bot) end
	return bot.THD_RoamAuxiliaryR1
end
function M.GetDesire(unit)
	local api=Current(unit);if not api then return 0,'none' end
	return api.GetDesire()
end
function M.Recheck(candidate,readOnly,unit)
	-- 兼容旧路由Recheck(bot)；快照必须携带本模块生成的归属。
	if candidate~=nil and not (type(candidate)=='table' and candidate.source~=nil) then
		unit=candidate;candidate=nil
	end
	local api=Current(unit);if not api then return 0,'none' end
	return api.Recheck(candidate,readOnly)
end
function M.Think(unit)
	local api=Current(unit);if api then return api.Think() end
end
function M.NeedsHandoff(unit)
	local api=Current(unit);return api and api.NeedsHandoff() or false
end
function M.OnStart(snapshot,unit)
	if snapshot~=nil and not (type(snapshot)=='table' and snapshot.source~=nil) then
		unit=snapshot;snapshot=nil
	end
	local api=Current(unit);return api and api.OnStart(snapshot) or false
end
function M.OnEnd(unit)
	local api=Current(unit);if api then return api.OnEnd() end
end
function M.PrepareExecutable(score,source,unit)
	local api=Current(unit);if api then return api.PrepareExecutable(score,source) end
end
function M.PendingConfirmation(unit)
	local api=Current(unit);if api then return api.PendingConfirmation() end
end
function M.ExecutePlan(plan,unit)
	local api=Current(unit)
	if not api then return {status='INVALID',reason='auxiliary_actor_mismatch'} end
	return api.ExecutePlan(plan)
end
return M
