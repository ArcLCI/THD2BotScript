local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')

----------------------------------------------------------------------------------------------------

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_green = IsItemAvailable( "item_horse_green" )
	local item_horse_king = IsItemAvailable( "item_horse_king")

	if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; local castItemHorseRedDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mirana.lua:MyItemUsageThink:castItemHorseRedDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseRedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_red ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_mirana.lua:MyItemUsageThink:23", "Action_UseAbility", nil, "ability_item_usage_mirana.lua:MyItemUsageThink:castItemHorseRedDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; local castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mirana.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_mirana.lua:MyItemUsageThink:33", "Action_UseAbility", nil, "ability_item_usage_mirana.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
			return
		end
	end

end

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end
	local npcBot = GetBot()
	ability03 = npcBot:GetAbilityByName( "ability_thdots_reisenOld03" )
	if J.IsAbilityInChannelPhase(ability03) then return end

	MyItemUsageThink()
	if ConsiderNeutralItems() then return end

	
	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	--ability01 = npcBot:GetAbilityByName( "ability_thdots_reisenOld01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_reisenOld02" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_reisenOld04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityReisen02") end; cast02Desire = ConsiderAbilityReisen02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mirana.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityReisen02") end
	if ( cast02Desire > 0 )
	then
		J.ClearActionsThrottled(npcBot, 'reisen_cast', false, 0.6)
		J.QueueUseAbilityThrottled(npcBot, 'reisen_queue_cast02', ability02, 0.6)
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityReisen03") end; cast03Desire, cast03Location = ConsiderAbilityReisen03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mirana.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityReisen03") end
	if ( cast03Desire > 0 )
	then
		J.ClearActionsThrottled(npcBot, 'reisen_cast_location', true, 0.6)
		J.QueueUseAbilityOnLocationThrottled(npcBot, 'reisen_queue_cast03', ability03, cast03Location, 0.6, 180)
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityReisen04") end; cast04Desire = ConsiderAbilityReisen04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mirana.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityReisen04") end

	if ( cast04Desire > 0 )
	then
		J.ClearActionsThrottled(npcBot, 'reisen_cast', false, 0.6)
		J.QueueUseAbilityThrottled(npcBot, 'reisen_queue_cast04', ability04, 0.6)
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastReisen03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityReisen02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen02", "ability_item_usage_mirana.lua:ConsiderAbilityReisen02:108") end; return BOT_ACTION_DESIRE_NONE
	end
	-- as bot has mana buff and could multi controll perfectly
	-- bot should just use this as much as possible
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen02", "ability_item_usage_mirana.lua:ConsiderAbilityReisen02:112") end; return BOT_ACTION_DESIRE_HIGH
end

function ConsiderAbilityReisen03()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen03", "ability_item_usage_mirana.lua:ConsiderAbilityReisen03:122") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = ability03:GetCastRange()
	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastReisen03OnTarget( npcEnemy ) and not IsPossibleIllusion(npcEnemy) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen03", "ability_item_usage_mirana.lua:ConsiderAbilityReisen03:133") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetExtrapolatedLocation(1)
			end
		end
	end

	if ( npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_BOT or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_BOT )
	then
		local tableNearbylanecreeps = npcBot:GetNearbyLaneCreeps(750,true)
		if tableNearbylanecreeps ~= nil and #tableNearbylanecreeps >= 3
        then
            if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen03", "ability_item_usage_mirana.lua:ConsiderAbilityReisen03:148") end; return BOT_ACTION_DESIRE_HIGH, GetCenterOfUnits(tableNearbylanecreeps)
        end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen03", "ability_item_usage_mirana.lua:ConsiderAbilityReisen03:152") end; return BOT_ACTION_DESIRE_NONE, 0
end

function ConsiderAbilityReisen04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen04", "ability_item_usage_mirana.lua:ConsiderAbilityReisen04:162") end; return BOT_ACTION_DESIRE_NONE
	end

	-- Fighting or Retreating with hero
	if ( J.IsRetreating(npcBot, 'ability_thdots_reisenOld04') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 800, true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_reisenOld04') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end -- attack range is better, wait for api :p
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen04", "ability_item_usage_mirana.lua:ConsiderAbilityReisen04:173") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen04", "ability_item_usage_mirana.lua:ConsiderAbilityReisen04:178") end; return BOT_ACTION_DESIRE_NONE

end

