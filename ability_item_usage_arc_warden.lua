local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast03endDesire = 0
cast04Desire = 0
cast05Desire = 0


function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_doupeng = IsItemAvailable( "item_zun_glasses" )
	local item_slow = IsItemAvailable( "item_zaiezhizhurenxing" ) or
						IsItemAvailable( "item_jiao_shou" )
	local item_ghost = IsItemAvailable( "item_ghost_balloon" )
	local item_pomo = IsItemAvailable( "item_pomojinlingli" )
	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_green = IsItemAvailable( "item_horse_green" )
	local item_horse_king = IsItemAvailable( "item_horse_king")

	if ( item_doupeng~=nil and item_doupeng:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemDouPeng") end; castItemDouPengDesire = ConsiderItemDouPeng( item_doupeng ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemDouPengDesire", "ConsiderItemDouPeng") end
		if ( castItemDouPengDesire > 0 )
		then
			npcBot:Action_UseAbility( item_doupeng ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_doupeng, "ability_item_usage_arc_warden.lua:MyItemUsageThink:35", "Action_UseAbility", nil, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemDouPengDesire", nil) end) end
			return
		end
	end
	if ( item_slow~=nil and item_slow:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSlow") end; castItemSlowDesire, castItemSlowTarget = ConsiderItemSlow( item_slow ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemSlowDesire", "ConsiderItemSlow") end
		if ( castItemSlowDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_slow, castItemSlowTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_slow, "ability_item_usage_arc_warden.lua:MyItemUsageThink:44", "Action_UseAbilityOnLocation", castItemSlowTarget, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemSlowDesire", nil) end) end
			return
		end
	end

	if ( item_ghost~=nil and item_ghost:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemGhost") end; castItemGhostDesire, castItemGhostTarget = ConsiderItemGhost(item_ghost); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemGhostDesire", "ConsiderItemGhost") end
		if ( castItemGhostDesire > 0 )
		then
			--print("stun luanch")
			if not UseRescueItem(npcBot,item_ghost,castItemGhostTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_ghost, "ability_item_usage_arc_warden.lua:MyItemUsageThink:56", "Action_UseAbilityOnEntity", castItemGhostTarget, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemGhostDesire", nil) end) end
			return true
		end
	end

	if ( item_pomo~=nil and item_pomo:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; castItemStunDesire, castItemStunTarget = ConsiderItemStun( item_pomo ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_pomo, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_pomo, "ability_item_usage_arc_warden.lua:MyItemUsageThink:66", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end

	if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; local castItemHorseRedDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemHorseRedDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseRedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_red ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_arc_warden.lua:MyItemUsageThink:76", "Action_UseAbility", nil, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemHorseRedDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; local castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_arc_warden.lua:MyItemUsageThink:86", "Action_UseAbility", nil, "ability_item_usage_arc_warden.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
			return
		end
	end


end

----------------------------------------------------------------------------------------------------

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end


	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdots_ellen01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_ellen02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_ellen03" )
	ability03end = npcBot:GetAbilityByName( "ability_thdots_ellen03_end" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_ellen04" )
	ability05 = npcBot:GetAbilityInSlot(3)


	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityEllen01") end; cast01Desire, cast01Location = ConsiderAbilityEllen01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityEllen01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability01, cast01Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_arc_warden.lua:AbilityUsageThink:121", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityEllen02") end; cast02Desire = ConsiderAbilityEllen02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityEllen02") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbility( ability02 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_arc_warden.lua:AbilityUsageThink:128", "Action_UseAbility", nil, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityEllen03") end; cast03Desire, cast03Location = ConsiderAbilityEllen03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityEllen03") end
	if ( cast03Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability03, cast03Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_arc_warden.lua:AbilityUsageThink:135", "Action_UseAbilityOnLocation", cast03Location, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityEllen03end") end; cast03endDesire = ConsiderAbilityEllen03end(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast03endDesire", "ConsiderAbilityEllen03end") end
	if ( cast03endDesire > 0 )
	then
		npcBot:Action_UseAbility( ability03end ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03end, "ability_item_usage_arc_warden.lua:AbilityUsageThink:142", "Action_UseAbility", nil, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast03endDesire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityEllen04") end; cast04Desire, cast04Location = ConsiderAbilityEllen04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityEllen04") end
	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability04, cast04Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_arc_warden.lua:AbilityUsageThink:149", "Action_UseAbilityOnLocation", cast04Location, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityEllen05") end; cast05Desire, cast05Location = ConsiderAbilityEllen05(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast05Desire", "ConsiderAbilityEllen05") end
	if ( cast05Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability05, cast05Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability05, "ability_item_usage_arc_warden.lua:AbilityUsageThink:156", "Action_UseAbilityOnLocation", cast05Location, "ability_item_usage_arc_warden.lua:AbilityUsageThink:cast05Desire", nil) end) end
		return
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastEllen01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, true, { requireVisible = false })
end


function CanCastEllen02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end


function CanCastEllen03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false, { requireVisible = false })
end

function CanCastEllen04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, true)
end

function CanCastEllen05OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false, { requireVisible = false })
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityEllen01()

	local npcBot = GetBot()
	local nCastPoint = ability01:GetCastPoint()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen01", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen01:194") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = ability01:GetCastRange()

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1600, true, BOT_MODE_NONE )
	--[[
		if #tableNearbyEnemyHeroes == 0
		then
			return BOT_ACTION_DESIRE_MODERATE, npcBot:GetLocation()
		end
	--]]
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastEllen01OnTarget( npcEnemy ) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen01", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen01:210") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetExtrapolatedLocation(nCastPoint)
			end
		end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen01", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen01:214") end; return BOT_ACTION_DESIRE_NONE, 0

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityEllen02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen02", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen02:227") end; return BOT_ACTION_DESIRE_NONE
	end

	-- Fighting or Retreating with hero
	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK or IsRetreating(npcBot, 'ability_thdots_ellen02'))
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 450, true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_ellen02') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen02", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen02:238") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen02", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen02:242") end; return BOT_ACTION_DESIRE_NONE
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityEllen03()

	local npcBot = GetBot()
	local nMP = npcBot:GetMana()/npcBot:GetMaxMana()
	local nCastPoint = 0.2
    local nSpeed = 650

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen03", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen03:258") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	-- Get some of its values
	local nCastRange = ability03:GetCastRange()
	local nRadius = 275
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1600, true, BOT_MODE_NONE )
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK or IsRetreating(npcBot, 'ability_thdots_ellen03') then
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy and (not IsPossibleIllusion(npcEnemy) or IsRetreating(npcBot, 'ability_thdots_ellen03')) ) then
				if npcEnemy:GetMovementDirectionStability() >= 0.75 then
					local eta = (GetUnitToUnitDistance(npcBot, npcEnemy) / nSpeed) + nCastPoint
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen03", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen03:270") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetExtrapolatedLocation(eta)
				else
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen03", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen03:272") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
				end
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
            if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen03", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen03:288") end; return BOT_ACTION_DESIRE_HIGH, GetCenterOfUnits(tableNearbylanecreeps)
        end
	end

	if nMP > 0.58 and #tableNearbyEnemyHeroes > 0 then
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy and (not IsPossibleIllusion(npcEnemy) or IsRetreating(npcBot, 'ability_thdots_ellen03')) ) then
				if npcEnemy:GetMovementDirectionStability() >= 0.75 then
					local eta = (GetUnitToUnitDistance(npcBot, npcEnemy) / nSpeed) + nCastPoint
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen03", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen03:298") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetExtrapolatedLocation(eta)
				else
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen03", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen03:300") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
				end
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen03", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen03:306") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityEllen04()

	local npcBot = GetBot()
	local nMP = npcBot:GetMana()/npcBot:GetMaxMana()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen04", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen04:319") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	-- Get some of its values
	local nCastRange = ability04:GetCastRange()
	local nRadius = 225
	local nCastPoint = 0.3
    local nSpeed = 1200
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange*1.1, true, BOT_MODE_NONE )
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK or IsRetreating(npcBot, 'ability_thdots_ellen04') then
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy and CanCastEllen04OnTarget(npcEnemy)) then
				if npcEnemy:GetMovementDirectionStability() >= 0.75 then
					local eta = (GetUnitToUnitDistance(npcBot, npcEnemy) / nSpeed) + nCastPoint
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen04", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen04:333") end; return BOT_ACTION_DESIRE_VERYHIGH, npcEnemy:GetExtrapolatedLocation(eta)
				else
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen04", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen04:335") end; return BOT_ACTION_DESIRE_VERYHIGH, npcEnemy:GetLocation()
				end
			end
		end
	end

	if nMP > 0.32 and #tableNearbyEnemyHeroes > 0 then
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if CanCastEllen04OnTarget(npcEnemy) then
				if npcEnemy:GetMovementDirectionStability() >= 0.75 then
					local eta = (GetUnitToUnitDistance(npcBot, npcEnemy) / nSpeed) + nCastPoint
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen04", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen04:347") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetExtrapolatedLocation(eta)
				else
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen04", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen04:349") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
				end
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen04", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen04:355") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityEllen03end()

	local npcBot = GetBot()

	if ability03end ~= npcBot:GetAbilityInSlot(2)
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen03end", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen03end:366") end; return BOT_ACTION_DESIRE_NONE
	end

	-- Make sure it's castable
	if ( not ability03end:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen03end", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen03end:372") end; return BOT_ACTION_DESIRE_NONE
	end
	-- as bot has mana buff and could multi controll perfectly
	-- bot should just use this as much as possible
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen03end", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen03end:376") end; return BOT_ACTION_DESIRE_VERYHIGH

end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityEllen05()

	local npcBot = GetBot()
	local nActivationDelay = ability05:GetSpecialValueFloat('activation_delay')

	-- Make sure it's castable
	if ( not ability05:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen05", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen05:389") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = ability05:GetCastRange()

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange-50, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastEllen05OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
			then
				if npcEnemy:IsChanneling()
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen05", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen05:401") end; return BOT_ACTION_DESIRE_HIGH, ConsiderPointVectorAbilityLocation(npcEnemy:GetLocation())
				end
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen05", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen05:403") end; return BOT_ACTION_DESIRE_HIGH, ConsiderPointVectorAbilityLocation(npcEnemy:GetExtrapolatedLocation(nActivationDelay))
			end
		end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityEllen05", "ability_item_usage_arc_warden.lua:ConsiderAbilityEllen05:406") end; return BOT_ACTION_DESIRE_NONE, 0
end

function ConsiderPointVectorAbilityLocation(nLocation)
	local centerPoint = Vector(0,0)
	local nLength = 275

	local dist = math.sqrt(nLocation.x * nLocation.x + nLocation.y * nLocation.y + nLocation.z * nLocation.z)
	local unitVector = nLocation/dist

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderPointVectorAbilityLocation", "ability_item_usage_arc_warden.lua:ConsiderPointVectorAbilityLocation:416") end; return nLocation + (unitVector*nLength)
end
