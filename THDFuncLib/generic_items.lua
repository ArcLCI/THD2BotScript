local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
require(GetScriptDirectory() ..  "/thd2_item_usage")
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Scheduler = require(GetScriptDirectory()..'/thd2_scheduler')
local Consumables = require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local LotusItems = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/map_resource_items')
local CombatPower = require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local Acceptance = require(GetScriptDirectory()..'/THDFuncLib/acceptance_observer')
local CounterplayTrace = require(GetScriptDirectory()..'/THDFuncLib/item_counterplay_trace')
local RetreatTP = require(GetScriptDirectory()..'/THDFuncLib/modes/retreat/retreat_tp')
local Teleport = require(GetScriptDirectory()..'/THDFuncLib/teleport')

-- 物品决策只接收本次回调的英雄；模块可在队伍 VM 内共享。
local X = {ConsiderItemDesire = {}}

-- 原参考的 Stash 命名实际用于背包 6~8 槽，防止移回主栏后过早使用。
function X.SetStashItemTimeUpdate(bot)
    local now = DotaTime()
    local backpackSeen = bot.THD_GenericBackpackSeen
    if backpackSeen == nil then
        backpackSeen = {}
        bot.THD_GenericBackpackSeen = backpackSeen
    end
    for slot = 6, 8 do
        local item = bot:GetItemInSlot(slot)
        if item ~= nil then backpackSeen[item:GetName()] = now end
    end
    if now - (bot.THD_GenericBackpackPurgeAt or -90) >= 7.0 then
        bot.THD_GenericBackpackPurgeAt = now
        for name, seenAt in pairs(backpackSeen) do
            if now - seenAt > 7.0 then backpackSeen[name] = nil end
        end
    end
end

function X.IsItemInStash(bot, name)
    local seenAt = bot.THD_GenericBackpackSeen[name]
    return seenAt ~= nil and DotaTime() < seenAt + 6.05
end

-- 通用入口兼容 TP 的地面目标，以及新增对策装备的单位目标。
function X.SetUseItem(bot, item, target, castType, motive)
    if item == nil or target == nil then return false end
    if castType == 'tp' then return Teleport.Issue(bot,item,target) ~= nil end
    if bot:IsChanneling() or bot:IsUsingAbility() or bot:IsCastingAbility() then return false end
    if castType == 'entity' then
        if Actions.Protected(bot) then return false end
        bot:Action_UseAbilityOnEntity(item,target)
        Actions.Protect(bot,item,0.15)
        bot.THD_CounterplayItemUntil=DotaTime()+0.15
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.FinalSite,bot,item,
            'ability_item_usage_generic.lua:X.SetUseItem:counterplay','Action_UseAbilityOnEntity',target,nil,motive) end
    elseif castType == 'ground' then
        if Actions.Protected(bot) then return false end
        bot:Action_UseAbilityOnLocation(item, target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, item, "ability_item_usage_generic.lua:X.SetUseItem:55", "Action_UseAbilityOnLocation", target, nil, motive) end) end
        -- 保护 TP 发单到前摇/持续施法建立的短窗口，后续由已有动作保护识别真实读条。
        Actions.Protect(bot, item, 0.4)
    else error('Unsupported generic item cast type: ' .. tostring(castType)) end
    return true
end

local TERRAIN_STUCK_SAMPLE_INTERVAL = 0.6
local TERRAIN_STUCK_MIN_TIME = 4.0
local TERRAIN_STUCK_MOVE_DISTANCE = 90
local TERRAIN_STUCK_ESCAPE_COOLDOWN = 3.0
local TERRAIN_STUCK_TP_COOLDOWN = 8.0
local TERRAIN_STUCK_FOUNTAIN_RESET_DISTANCE = 1200
local TERRAIN_STUCK_NO_COMBAT_TIME = 6.0
local TERRAIN_STUCK_ENEMY_NEARBY_RANGE = 1200

local TerrainEscapePointItems = {
	item_wanmeitiaoyuezhuangzhi = 499,
	item_nb9ball = 999,
	item_blink = 1200,
	item_arcane_blink = 1200,
	item_swift_blink = 1200,
	item_overwhelming_blink = 1200,
	item_fallen_sky = 1200,
}

local function GetTerrainStuckState(bot)
	if bot.THD_TerrainStuckState == nil then
		bot.THD_TerrainStuckState = {
			lastLocation = nil,
			lastSampleTime = -90,
			stuckStartTime = nil,
			isStuck = false,
			lastEscapeTime = -90,
			lastTpTime = -90,
		}
	end
	return bot.THD_TerrainStuckState
end

local function ResetTerrainStuckState(bot)
	local state = GetTerrainStuckState(bot)
	state.lastLocation = nil
	state.lastSampleTime = DotaTime()
	state.stuckStartTime = nil
	state.isStuck = false
end

local function IsBotBusyForTerrainCheck(bot)
	return bot:IsStunned()
		or bot:IsRooted()
		or bot:IsHexed()
		or bot:IsChanneling()
		or bot:IsInvulnerable()
		or bot:HasModifier('modifier_teleporting')
		or bot:HasModifier('modifier_fountain_aura_buff')
end

local function IsCurrentAttackUseful(bot)
	local ok, attackTarget = pcall(function() return bot:GetAttackTarget() end)
	if not ok or attackTarget == nil then return false end
	if attackTarget.IsNull ~= nil and attackTarget:IsNull() then return false end
	if attackTarget.IsAlive ~= nil and not attackTarget:IsAlive() then return false end
	return GetUnitToUnitDistance(bot, attackTarget) <= bot:GetAttackRange() + 180
end

local function HasRecentEnemyHeroNearBot(bot, nRange, nTime)
	for _, playerId in pairs(GetTeamPlayers(GetOpposingTeam())) do
		if IsHeroAlive(playerId) then
			local info = GetHeroLastSeenInfo(playerId)
			if info ~= nil then
				local dInfo = info[1]
				if dInfo ~= nil
					and dInfo.time_since_seen <= nTime
					and GetUnitToLocationDistance(bot, dInfo.location) <= nRange
				then
					return true
				end
			end
		end
	end
	return false
end

local function HasRecentCombatForTerrainCheck(bot)
	return bot:GetActiveMode() == BOT_MODE_ATTACK
		or IsCurrentAttackUseful(bot)
		or bot:WasRecentlyDamagedByAnyHero(TERRAIN_STUCK_NO_COMBAT_TIME)
		or bot:WasRecentlyDamagedByTower(TERRAIN_STUCK_NO_COMBAT_TIME)
		or bot:WasRecentlyDamagedByCreep(TERRAIN_STUCK_NO_COMBAT_TIME)
		or HasRecentEnemyHeroNearBot(bot, TERRAIN_STUCK_ENEMY_NEARBY_RANGE, TERRAIN_STUCK_NO_COMBAT_TIME)
end

local function HasMovementIntent(bot)
	local mode = bot:GetActiveMode()
	local desire = bot:GetActiveModeDesire()
	local ok, actionType = pcall(function() return bot:GetCurrentActionType() end)
	if ok and (actionType == BOT_ACTION_TYPE_IDLE or actionType == BOT_ACTION_TYPE_DELAY) then
		return false
	end

	if mode == BOT_MODE_ATTACK and IsCurrentAttackUseful(bot) then
		return false
	end

	return desire >= BOT_MODE_DESIRE_MODERATE
		or mode == BOT_MODE_RETREAT
		or mode == BOT_MODE_RUNE
		or J.IsPushing(bot)
		or J.IsDefending(bot)
end

local function IsPassableLocation(vLoc)
	if vLoc == nil then return false end
	local ok, result = pcall(function() return IsLocationPassable(vLoc) end)
	return ok and result == true
end

local function IsTerrainConstrained(vLoc)
	if not IsPassableLocation(vLoc) then return true end

	local passableCount = 0
	for i = 0, 7 do
		local angle = i * math.pi / 4
		local sample = vLoc + Vector(math.cos(angle), math.sin(angle), 0) * 180
		if IsPassableLocation(sample) then
			passableCount = passableCount + 1
		end
	end

	return passableCount <= 1
end

local function GetSafeCurrentMovementSpeed(bot)
	local ok, speed = pcall(function() return bot:GetCurrentMovementSpeed() end)
	if ok and speed ~= nil then return speed end
	return 0
end

function X.UpdateTerrainStuckState(bot)
	if not bot:IsAlive()
		or bot:DistanceFromFountain() < TERRAIN_STUCK_FOUNTAIN_RESET_DISTANCE
		or IsBotBusyForTerrainCheck(bot)
		or HasRecentCombatForTerrainCheck(bot)
		or not HasMovementIntent(bot)
	then
		ResetTerrainStuckState(bot)
		return false
	end

	local state = GetTerrainStuckState(bot)
	local now = DotaTime()
	if now - state.lastSampleTime < TERRAIN_STUCK_SAMPLE_INTERVAL then
		return state.isStuck == true
	end

	local currentLocation = bot:GetLocation()
	if state.lastLocation == nil then
		state.lastLocation = currentLocation
		state.lastSampleTime = now
		return false
	end

	local movedDistance = J.GetLocationToLocationDistance(currentLocation, state.lastLocation)
	state.lastLocation = currentLocation
	state.lastSampleTime = now

	if movedDistance >= TERRAIN_STUCK_MOVE_DISTANCE then
		state.stuckStartTime = nil
		state.isStuck = false
		return false
	end

	if state.stuckStartTime == nil then
		state.stuckStartTime = now
		return false
	end

	if now - state.stuckStartTime >= TERRAIN_STUCK_MIN_TIME
		and (GetSafeCurrentMovementSpeed(bot) > 200 or IsTerrainConstrained(currentLocation))
	then
		state.isStuck = true
		return true
	end

	return false
end

function X.IsTerrainStuck(bot)
	local state = GetTerrainStuckState(bot)
	return state.isStuck == true
end

local function GetTerrainEscapeLocation(bot, nCastRange)
	local botLocation = bot:GetLocation()
	local fountainLocation = J.GetTeamFountain()
	local direction = fountainLocation - botLocation
	local distance = J.GetLocationToLocationDistance(botLocation, fountainLocation)
	if distance <= 1 then
		direction = RandomVector(1)
	else
		direction = direction / distance
	end

	local angleOffsets = { 0, math.rad(30), -math.rad(30), math.rad(60), -math.rad(60), math.rad(90), -math.rad(90), math.pi }
	local rangeSteps = { nCastRange, nCastRange * 0.75, nCastRange * 0.5, nCastRange * 0.25 }
	for _, range in pairs(rangeSteps) do
		for _, angle in pairs(angleOffsets) do
			local rotated = Vector(
				direction.x * math.cos(angle) - direction.y * math.sin(angle),
				direction.x * math.sin(angle) + direction.y * math.cos(angle),
				0
			)
			local candidate = botLocation + rotated * range
			if IsPassableLocation(candidate) then
				return candidate
			end
		end
	end

	return fountainLocation
end

function X.TryTerrainEscapeItem(bot)
	if not X.IsTerrainStuck(bot) or IsYugi04NoDisplacementActive(bot) then return false end

	local state = GetTerrainStuckState(bot)
	local now = DotaTime()
	if now - state.lastEscapeTime < TERRAIN_STUCK_ESCAPE_COOLDOWN then return false end

	local nItemSlot = { 16, 5, 4, 3, 2, 1, 0, 15 }
	for _, nSlot in pairs(nItemSlot) do
		local item = bot:GetItemInSlot(nSlot)
		if J.CanCastAbility(item) then
			local itemName = item:GetName()
			local castRange = TerrainEscapePointItems[itemName]
			if castRange ~= nil then
				local escapeLocation = GetTerrainEscapeLocation(bot, castRange)
				if escapeLocation ~= nil then
					state.lastEscapeTime = now
					bot:Action_ClearActions(false)
					bot:Action_UseAbilityOnLocation(item, escapeLocation); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, item, "ability_item_usage_generic.lua:X.TryTerrainEscapeItem:298", "Action_UseAbilityOnLocation", escapeLocation, nil, nil) end) end
					return true
				end
			end
		end
	end

	return false
end
local function ItemUsageComplement(bot)
	-- 探女的短确认窗口先于物品交换，避免瞬发道具覆盖技能前摇。
	if bot.THD_SagumeActionUntil ~= nil and DotaTime() < bot.THD_SagumeActionUntil then return BOT_ACTION_DESIRE_NONE end

	X.SetStashItemTimeUpdate(bot)
	if LotusItems.Think(bot) then return BOT_ACTION_DESIRE_ABSOLUTE end
	-- 副包消耗品租约优先持有物品生命周期，避免通用道具动作覆盖交换与恢复。
	local ownsInventoryLifecycle = Consumables.Think(bot)
	if ownsInventoryLifecycle == true then return BOT_ACTION_DESIRE_ABSOLUTE end

	if not bot:IsAlive()
		or bot:IsMuted()
		or bot:IsHexed()
		or bot:IsStunned()
		or bot:IsChanneling()
		or bot:IsInvulnerable()
		or bot:IsUsingAbility()
		or bot:IsCastingAbility()
		or bot:HasModifier( 'modifier_teleporting' )
	then return	BOT_ACTION_DESIRE_NONE end

	local bTerrainStuck = X.UpdateTerrainStuckState(bot)
	if bot:NumQueuedActions() > 0 and not bTerrainStuck then return BOT_ACTION_DESIRE_NONE end
	if bTerrainStuck and X.TryTerrainEscapeItem(bot) then return BOT_ACTION_DESIRE_ABSOLUTE end

	local nItemSlot = { 5, 4, 3, 2, 1, 0, 15, 16 }

	for _, nSlot in pairs( nItemSlot )
	do
		local hItem = bot:GetItemInSlot( nSlot )
		if J.CanCastAbility(hItem)
		then
			local sItemName = hItem:GetName()
			if	X.ConsiderItemDesire[sItemName] ~= nil
				and not X.IsItemInStash(bot, sItemName )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemDesire[sItemName]") end; local nItemDesire, hItemTarget, sCastType, sMotive = X.ConsiderItemDesire[sItemName](bot, hItem); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_generic.lua:ItemUsageComplement:nItemDesire", "ConsiderItemDesire[sItemName]") end

				if nItemDesire > 0
				then
					if X.SetUseItem(bot, hItem, hItemTarget, sCastType, sMotive ) then return nSlot + 1 end
				end
			end
		end
	end

	if ConsiderNeutralItems() then return BOT_ACTION_DESIRE_ABSOLUTE end
	return BOT_ACTION_DESIRE_NONE

end

-- 已有英雄入口继续拥有相对优先级；通用入口只补无人管理的持有装备。
local CounterplayEntry = require(GetScriptDirectory()..'/THDFuncLib/item_counterplay_entry')
for itemName in pairs(CounterplayEntry.Owners) do
	X.ConsiderItemDesire[itemName]=function(bot, item)
		local desire,target,reason=CounterplayEntry.Consider(bot,item,ConsiderItemCounterplay)
		return desire,target,'entity',reason
	end
end

--TP

local function OfferTP(bot,item,goal,context,desire,motive)
	local plan=Teleport.Plan(bot,item,goal,context)
	if plan then return desire,plan,'tp',motive end
	return BOT_ACTION_DESIRE_NONE
end

X.ConsiderItemDesire["item_tpscroll"] = function(bot, hItem)

	if bot:GetActiveMode() == BOT_MODE_RUNE
		or ( bot:IsRooted() )
		or ( bot:HasModifier( "modifier_teleporting" ) )
		or Actions.Protected(bot)
		or (J.IsRoshanCommitmentActive(bot) and GetUnitToLocationDistance(bot, J.GetCurrentRoshanLocation()) <= 2800)
	then
		RetreatTP.Reset(bot)
		return BOT_ACTION_DESIRE_NONE
	end

	if bot:GetHealth() < 240
	then
		local nProDamage = J.GetAttackProjectileDamageByRange( bot, 1600 ) * 2
		local incomingDamage = CombatPower.EstimateIncomingDamage(
			bot,
			nProDamage,
			DAMAGE_TYPE_PHYSICAL,
			math.huge
		)
		if bot:GetHealth() < incomingDamage
		then
			RetreatTP.Reset(bot)
			return BOT_ACTION_DESIRE_NONE
		end
	end

	if bot.healInBase then
		RetreatTP.Reset(bot)
		return BOT_ACTION_DESIRE_NONE
	end

	local nNearbyEnemyTowers = bot:GetNearbyTowers( 888, true )
	if #nNearbyEnemyTowers > 0 then
		RetreatTP.Reset(bot)
		return BOT_ACTION_DESIRE_NONE
	end

	local tpLoc = nil
	local hEffectTarget = nil
	local sCastMotive = nil
	local botTarget = nil
	local team = GetTeam()

	local nMinTPDistance = 5500
	local nMode = bot:GetActiveMode()
	local nModeDesire = bot:GetActiveModeDesire()
	local botLocation = bot:GetLocation()
	local nEnemyCount = X.GetNumHeroWithinRange(bot, 1600 )

	if bot:GetLevel() > 12 and bot:DistanceFromFountain() < 600 then nMinTPDistance = nMinTPDistance + 600 end

	local isRetreating = J.IsRetreating(bot)
		and (nMode ~= BOT_MODE_RETREAT or nModeDesire >= BOT_MODE_DESIRE_MODERATE or J.IsSeriouslyRetreating(bot))
		and bot:GetLevel() >= 3
	local retreatMotive = RetreatTP.Consider(bot, hItem, isRetreating, nMinTPDistance)

	if X.IsTerrainStuck(bot)
		and bot:DistanceFromFountain() > TERRAIN_STUCK_FOUNTAIN_RESET_DISTANCE
	then
		local state = GetTerrainStuckState(bot)
		local now = DotaTime()
		if now - state.lastTpTime > TERRAIN_STUCK_TP_COOLDOWN then
			state.lastTpTime = now
			sCastMotive = 'terrain_stuck_tp'
			return OfferTP(bot,hItem,J.GetTeamFountain(),Teleport.Context(bot,'unstuck'),BOT_ACTION_DESIRE_ABSOLUTE,sCastMotive)
		end
	end

	if nMode == BOT_MODE_LANING
	then
		local shouldTp
		hEffectTarget, shouldTp = X.GetLaningTPLocation(bot, nMinTPDistance, botLocation)
		sCastMotive = '出去发育'
		if shouldTp then return OfferTP(bot,hItem,hEffectTarget,Teleport.Context(bot,'farm'),BOT_ACTION_DESIRE_HIGH,sCastMotive)
		end
	end

	--守塔
	if J.IsDefending( bot )
		and nModeDesire > BOT_MODE_DESIRE_MODERATE
		and nEnemyCount == 0
	then
		local nDefendLane, sLane = LANE_MID, 'tower_mid'
		if nMode == BOT_MODE_DEFEND_TOWER_TOP then nDefendLane, sLane = LANE_TOP, 'tower_top' end
		if nMode == BOT_MODE_DEFEND_TOWER_BOT then nDefendLane, sLane = LANE_BOT, 'tower_bot' end

		local botAmount = GetAmountAlongLane( nDefendLane, botLocation )
		local laneFront = GetLaneFrontAmount( team, nDefendLane, false )
		if botAmount.distance > nMinTPDistance
			or botAmount.amount < laneFront / 5
		then
			tpLoc = X.GetDefendTPLocation( nDefendLane )
		end

		if tpLoc ~= nil
			and GetUnitToLocationDistance( bot, tpLoc ) > nMinTPDistance - 500
		then
			hEffectTarget = tpLoc
			sCastMotive = '前往守塔:'..sLane
			return OfferTP(bot,hItem,hEffectTarget,Teleport.Context(bot,'defend',nDefendLane),BOT_ACTION_DESIRE_ABSOLUTE,sCastMotive)
		end
	end


	--推塔
	if J.IsPushing( bot )
		and nModeDesire >= BOT_MODE_DESIRE_MODERATE
		and nEnemyCount == 0
	then
		local nPushLane, sLane = LANE_MID, 'tower_mid'
		if nMode == BOT_MODE_PUSH_TOWER_TOP then nPushLane, sLane = LANE_TOP, 'tower_top' end
		if nMode == BOT_MODE_PUSH_TOWER_BOT then nPushLane, sLane = LANE_BOT, 'tower_bot' end

		local botAmount = GetAmountAlongLane( nPushLane, botLocation )
		local laneFront = GetLaneFrontAmount( team, nPushLane, false )
		if botAmount.distance > nMinTPDistance
			or botAmount.amount < laneFront / 5
		then
			-- 战略目的地交给共享选点；不能先按建筑过滤掉隙间的小兵路线。
			tpLoc = GetLaneFrontLocation(team,nPushLane,0)
		end

		if tpLoc ~= nil
			and GetUnitToLocationDistance( bot, tpLoc ) > nMinTPDistance - 600
		then
			hEffectTarget = tpLoc
			sCastMotive = '前往推塔:'..sLane

			return OfferTP(bot,hItem,hEffectTarget,Teleport.Context(bot,'push',nPushLane),BOT_ACTION_DESIRE_HIGH,sCastMotive)
		end
	end

	-- 回泉场景与读条位置分别判断；不满足时继续由当前撤退/保命动作处理。
	if isRetreating then
		if retreatMotive ~= nil then
			return OfferTP(bot,hItem,J.GetTeamFountain(),Teleport.Context(bot,'home'),BOT_ACTION_DESIRE_HIGH,retreatMotive)
		end
		-- 撤退没有通过安全门时，不再落入后面的支援 TP 分支。
		return BOT_ACTION_DESIRE_NONE
	end

	--支援团战和守家
	if bot:GetLevel() > 10
		and not J.IsRoshanCommitmentActive(bot)
		and nMode ~= BOT_MODE_ATTACK
		and ( botTarget == nil or not botTarget:IsHero() )
	then
		local nNearEnemyList = J.GetNearbyHeroes(bot, 1400, true, BOT_MODE_NONE )
		local nTeamFightLocation = J.GetTeamFightLocation( bot )

		if #nNearEnemyList == 0
			and nTeamFightLocation ~= nil
			and GetUnitToLocationDistance( bot, nTeamFightLocation ) > nMinTPDistance - 1200
		then

			local context=Teleport.Context(bot,'support')
			context.maxLandingDistance=1800
			sCastMotive = '支援团战:'..GetUnitToLocationDistance(bot,nTeamFightLocation)
			return OfferTP(bot,hItem,nTeamFightLocation,context,BOT_ACTION_DESIRE_HIGH,sCastMotive)
		end

		--守护遗迹
		local nAncient = GetAncient( team )
		if bot:GetLevel() >= 15
			and #nNearEnemyList == 0
			and bot:DistanceFromFountain() > 2000
			and GetUnitToUnitDistance( bot, nAncient ) > nMinTPDistance - 200
			and J.GetAroundTargetAllyHeroCount( nAncient, 1400 ) == 0
		then
			local nEnemyLaneFront = J.GetNearestLaneFrontLocation( nAncient:GetLocation(), true, 400 )
			if nEnemyLaneFront ~= nil
				and GetUnitToLocationDistance( nAncient, nEnemyLaneFront ) <= 1600
			then sCastMotive = '守护遗迹'
				local context=Teleport.Context(bot,'defend');context.objective=nAncient
				return OfferTP(bot,hItem,nAncient:GetLocation(),context,BOT_ACTION_DESIRE_HIGH,sCastMotive)
			end

			local ancientTower1 = GetTower(team, 9)
			local ancientTower2 = GetTower(team, 10)
			if ancientTower1 == nil and ancientTower2 == nil
--				and nAncient:WasRecentlyDamagedByCreep( 5.0 )
			then
				local nAllEnemyCreeps = GetUnitList( UNIT_LIST_ENEMY_CREEPS )
				for _, creep in pairs( nAllEnemyCreeps )
				do
					if J.IsValid(creep)
					and GetUnitToUnitDistance( nAncient, creep ) <= 800
					and ( creep:GetAttackTarget() == nAncient or bot:GetLevel() >= 15 )
					then sCastMotive = '保护遗迹'
						local context=Teleport.Context(bot,'defend');context.objective=nAncient
						return OfferTP(bot,hItem,nAncient:GetLocation(),context,BOT_ACTION_DESIRE_HIGH,sCastMotive)
					end
				end
			end
		end
	end


	return BOT_ACTION_DESIRE_NONE

end

function X.GetNumHeroWithinRange(bot, nRange )

	local enemyPids = GetTeamPlayers( GetOpposingTeam() )

	local cHeroes = 0
	for i = 1, #enemyPids
	do
		local info = GetHeroLastSeenInfo( enemyPids[i] )
		if info ~= nil then
			local dInfo = info[1]
			if dInfo ~= nil and dInfo.time_since_seen < 2.0
				and GetUnitToLocationDistance( bot, dInfo.location ) < nRange
			then
				cHeroes = cHeroes + 1
			end
		end
	end

	return cHeroes

end

function X.GetLaningTPLocation( bot, nMinTPDistance, botLocation )

	-- THD 分路由分路模块分配，直接读取本英雄的结果。
	local laneToTP = bot:GetAssignedLane()
	if laneToTP ~= LANE_TOP and laneToTP ~= LANE_MID and laneToTP ~= LANE_BOT then return nil, false end
	local team = GetTeam()
	local tp = false
	local botAmount = GetAmountAlongLane(laneToTP, botLocation)
	local laneFront = GetLaneFrontAmount(team, laneToTP, false)
	if botAmount.distance > nMinTPDistance
	or botAmount.amount < laneFront / 5
	then
		tp = true
	end

	return GetLaneFrontLocation(team, laneToTP, 100), tp
end

function X.GetDefendTPLocation( nLane )
	local team = GetTeam()
	return GetLaneFrontLocation( team, nLane, -950 )

end

local function NoteItemUsageSkip(unit,reason)
	LotusItems.Observe(unit,reason,'entry')
end

function X.Think(bot)
	if bot == nil or bot:IsNull() then return end
	if Teleport.Pump(bot) then return end
	if Actions.YasakaProtected(bot) then return end
	-- 紧急中立先检查，公共入口会让出已有施法/物品保护窗口。
	if ConsiderNeutralEmergencyItems(bot,nil,false) then return end
	pcall(CounterplayTrace.Pump,bot,'generic_item')
	if DotaTime()<(bot.THD_CounterplayItemUntil or -90) then return end
	Acceptance.Pump(bot) -- 每秒只读一次，保护窗口内也保留观测。
	-- 妹红从候选交接到冲锋/变蛋结束统一拥有动作，通用物品不能插单。
	if Actions.MokouProtected(bot) or (bot.THD_MokouAction ~= nil and DotaTime() <= bot.THD_MokouAction.expires) then return end
	if Actions.RunePickupProtected(bot) then NoteItemUsageSkip(bot,'rune_pickup_protected');return end
	-- 华扇候选等待模式接管时也不让通用物品抢先下单。
	if J.IsKasenActionProtected(bot) or (bot.THD_KasenAction ~= nil and DotaTime() <= bot.THD_KasenAction.expires) then NoteItemUsageSkip(bot,'kasen_action');return end
	if DotaTime() < (bot.THD_KasenInventoryUntil or -90) then NoteItemUsageSkip(bot,'kasen_inventory');return end
	if J.IsTeiActionProtected(bot) then NoteItemUsageSkip(bot,'tei_action');return end
	if bot.THD_SagumeActionUntil ~= nil and DotaTime() < bot.THD_SagumeActionUntil then NoteItemUsageSkip(bot,'sagume_action');return end
	if bot:IsInvulnerable() or not bot:IsHero() or not bot:IsAlive() or not string.find(bot:GetUnitName(), "hero") or bot:IsIllusion() then NoteItemUsageSkip(bot,'unit_unavailable');return end
	if J.IsTowerEscapeActive(bot) then NoteItemUsageSkip(bot,'tower_escape');return end
	if bot.lastItemFrameProcessTime == nil then bot.lastItemFrameProcessTime = DotaTime() end

	local itemThinkInterval = Scheduler.GetLowPowerThinkInterval(bot, bot.frameProcessTime or 0.1, 1.25, 'item_usage_generic')
	if DotaTime() > 30 and (DotaTime() - bot.lastItemFrameProcessTime < itemThinkInterval) then NoteItemUsageSkip(bot,'scheduler_throttled');return end

	bot.lastItemFrameProcessTime = DotaTime()
	Scheduler.ObserveTaskRun(bot, 'item_usage_generic', itemThinkInterval)
	-- 上面的单位检查已排除幻象；继续本英雄的物品调度。
	LotusItems.Observe(bot,'item_complement_entered','dispatch')
	ItemUsageComplement(bot)
end

-- 形态英雄可先读取共享TP候选，结束自身形态后仍由Think重新规划和发单。
return {Think = X.Think, ConsiderTeleport = X.ConsiderItemDesire.item_tpscroll}
