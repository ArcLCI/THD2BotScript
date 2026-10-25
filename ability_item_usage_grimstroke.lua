local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

local cast01Desire,cast02Desire,cast03Desire,cast04Desire,castExDesire = 0,0,0,0,0
local ability01,ability02,ability03,ability04,abilityEx,cast01Target,cast02Target,cast03Target,cast04Target,castExLocation


function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_king = IsItemAvailable( "item_horse_king")

	if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; local castItemHorseRedDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_grimstroke.lua:MyItemUsageThink:castItemHorseRedDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseRedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_red ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_grimstroke.lua:MyItemUsageThink:25", "Action_UseAbility", nil, "ability_item_usage_grimstroke.lua:MyItemUsageThink:castItemHorseRedDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; local castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_grimstroke.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_grimstroke.lua:MyItemUsageThink:35", "Action_UseAbility", nil, "ability_item_usage_grimstroke.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
			return
		end
	end

	local item_stand = IsItemAvailable( "item_dummy_doll1" )
	if ( item_stand~=nil and item_stand:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStand") end; local castItemStandDesire = ConsiderItemStand( item_stand ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_grimstroke.lua:MyItemUsageThink:castItemStandDesire", "ConsiderItemStand") end
		if ( castItemStandDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_stand ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stand, "ability_item_usage_grimstroke.lua:MyItemUsageThink:48", "Action_UseAbility", nil, "ability_item_usage_grimstroke.lua:MyItemUsageThink:castItemStandDesire", nil) end) end
			return
		end
	end
end

----------------------------------------------------------------------------------------------------

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	MyItemUsageThink()
	if ConsiderNeutralItems() then return end


	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdots_seiga01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_seiga02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_seiga03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_seiga04" )
	abilityEx = npcBot:GetAbilityByName( "ability_thdots_seigaEx" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySeiga01") end; cast01Desire, cast01Target = ConsiderAbilitySeiga01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_grimstroke.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilitySeiga01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbilityOnEntity( ability01 , cast01Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_grimstroke.lua:AbilityUsageThink:79", "Action_UseAbilityOnEntity", cast01Target, "ability_item_usage_grimstroke.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySeiga02") end; cast02Desire, cast02Target = ConsiderAbilitySeiga02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_grimstroke.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilitySeiga02") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbilityOnEntity( ability02 , cast02Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_grimstroke.lua:AbilityUsageThink:86", "Action_UseAbilityOnEntity", cast02Target, "ability_item_usage_grimstroke.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySeiga03") end; cast03Desire, cast03Target = ConsiderAbilitySeiga03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_grimstroke.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilitySeiga03") end
	if ( cast03Desire > 0 )
	then
		npcBot:Action_UseAbilityOnEntity( ability03, cast03Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_grimstroke.lua:AbilityUsageThink:93", "Action_UseAbilityOnEntity", cast03Target, "ability_item_usage_grimstroke.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySeiga04") end; cast04Desire, cast04Target = ConsiderAbilitySeiga04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_grimstroke.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilitySeiga04") end
	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbilityOnEntity( ability04 , cast04Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_grimstroke.lua:AbilityUsageThink:100", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_grimstroke.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySeigaEx") end; castExDesire, castExLocation = ConsiderAbilitySeigaEx(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_grimstroke.lua:AbilityUsageThink:castExDesire", "ConsiderAbilitySeigaEx") end
	if ( castExDesire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( abilityEx , castExLocation); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityEx, "ability_item_usage_grimstroke.lua:AbilityUsageThink:107", "Action_UseAbilityOnLocation", castExLocation, "ability_item_usage_grimstroke.lua:AbilityUsageThink:castExDesire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastSeiga01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastSeiga02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastSeiga03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastSeiga04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastSeigaExOnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilitySeiga01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga01", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga01:143") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local nCastRange = 800
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
	do
		if ( CanCastSeiga01OnTarget( npcFriend ) and
			( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 or
			npcFriend:WasRecentlyDamagedByAnyHero( 1.0 ) or
			IsUnderAttack( npcFriend )))
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga01", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga01:155") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga01", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga01:158") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySeiga02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga02", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga02:170") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local nCastRange = 800
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
	do
		if ( CanCastSeiga02OnTarget( npcFriend ) and
			( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 or
			npcFriend:WasRecentlyDamagedByAnyHero( 1.0 ) or
			IsUnderAttack( npcFriend )))
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga02", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga02:182") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga02", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga02:185") end; return BOT_ACTION_DESIRE_NONE, nil
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilitySeiga03()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga03", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga03:198") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local nCastRange = 800

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy and CanCastSeiga03OnTarget( npcEnemy ) and not IsPossibleIllusion(npcEnemy) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga03", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga03:208") end; return BOT_ACTION_DESIRE_VERYHIGH, npcEnemy
			end
		end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga03", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga03:212") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySeiga04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga04", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga04:224") end; return BOT_ACTION_DESIRE_NONE, nil
	end



	for _,npcFriend in pairs(GetUnitList(UNIT_LIST_ALLIED_HEROES))
	do
		if ( npcFriend~=nil )
		then
			if ( npcFriend:IsAlive() and not IsPossibleIllusion(npcFriend) )
			then
				if ( CanCastSeiga04OnTarget( npcFriend ) and npcFriend:GetHealth() < npcFriend:GetMaxHealth()*0.3 and
					( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 or
					npcFriend:WasRecentlyDamagedByAnyHero( 1.0 ) or
					IsUnderAttack( npcFriend )))
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga04", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga04:240") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
				end
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeiga04", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeiga04:246") end; return BOT_ACTION_DESIRE_NONE, nil

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySeigaEx()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not abilityEx:IsFullyCastable() or IsYugi04NoDisplacementActive(npcBot) )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeigaEx", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeigaEx:259") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nCastRange = 1000

	--[[
	--------------------------------------
	-- Mode based usage
	--------------------------------------

	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK or
		 npcBot:GetActiveMode() == BOT_MODE_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_TEAM_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_GANK or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_ALLY ) 
	then
		local npcTarget = npcBot:GetTarget()
		
		if npcTarget ~= nil and not IsPossibleIllusion(npcTarget) then
			local disT = GetUnitToUnitDistance( npcBot, npcBot:GetTarget())
			local dimin = 500
			local dimax = 500 + nCastRange
			if disT > dimin and disT < dimax then
				print('seiga 5 2')
				return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation()
			end
		end
	end
	--]]

	if (IsRetreating(npcBot, 'ability_thdots_seigaEx') and npcBot:GetHealth() < npcBot:GetMaxHealth()*0.3) then
		local v_shop = GetShopLocation(npcBot:GetTeam(),SHOP_HOME)
		local v_target = - npcBot:GetLocation() + v_shop
		local dis = GetUnitToLocationDistance( npcBot,v_shop)
		local v_final = v_target/dis * nCastRange + npcBot:GetLocation()
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeigaEx", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeigaEx:295") end; return BOT_ACTION_DESIRE_HIGH, v_final
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeigaEx", "ability_item_usage_grimstroke.lua:ConsiderAbilitySeigaEx:297") end; return BOT_ACTION_DESIRE_NONE, 0
end

