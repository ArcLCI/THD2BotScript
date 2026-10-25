local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast04Desire = 0
cast05Desire = 0

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_ghost = IsItemAvailable( "item_ghost_balloon" )
	local item_weijin = IsItemAvailable( "item_xuenvdeweijin" )
	local item_kafziel = IsItemAvailable( "item_kafziel" )
	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_king = IsItemAvailable( "item_horse_king")

	if ( item_ghost~=nil and item_ghost:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemGhost") end; castItemGhostDesire, castItemGhostTarget = ConsiderItemGhost(item_ghost); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_undying.lua:MyItemUsageThink:castItemGhostDesire", "ConsiderItemGhost") end
		if ( castItemGhostDesire > 0 )
		then
			--print("stun luanch")
			if not UseRescueItem(npcBot,item_ghost,castItemGhostTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_ghost, "ability_item_usage_undying.lua:MyItemUsageThink:30", "Action_UseAbilityOnEntity", castItemGhostTarget, "ability_item_usage_undying.lua:MyItemUsageThink:castItemGhostDesire", nil) end) end
			return true
		end
	end

	if ( item_weijin~=nil and item_weijin:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemWeiJin") end; castItemWeijinDesire = ConsiderItemWeiJin(item_weijin); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_undying.lua:MyItemUsageThink:castItemWeijinDesire", "ConsiderItemWeiJin") end
		if ( castItemWeijinDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_weijin ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_weijin, "ability_item_usage_undying.lua:MyItemUsageThink:42", "Action_UseAbility", nil, "ability_item_usage_undying.lua:MyItemUsageThink:castItemWeijinDesire", nil) end) end
			return
		end
	end
	if ( item_kafziel~=nil and item_kafziel:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemKafziel") end; local castItemKafzielDesire, castItemKafzielTarget = ConsiderItemKafziel( item_kafziel ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_undying.lua:MyItemUsageThink:castItemKafzielDesire", "ConsiderItemKafziel") end
		if ( castItemKafzielDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_kafziel, castItemKafzielTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_kafziel, "ability_item_usage_undying.lua:MyItemUsageThink:51", "Action_UseAbilityOnEntity", castItemKafzielTarget, "ability_item_usage_undying.lua:MyItemUsageThink:castItemKafzielDesire", nil) end) end
			return
		end
	end
	local item_stand = IsItemAvailable( "item_dummy_doll1" )

	if ( item_stand~=nil and item_stand:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStand") end; castItemStandDesire = ConsiderItemStand( item_stand ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_undying.lua:MyItemUsageThink:castItemStandDesire", "ConsiderItemStand") end
		if ( castItemStandDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_stand ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stand, "ability_item_usage_undying.lua:MyItemUsageThink:64", "Action_UseAbility", nil, "ability_item_usage_undying.lua:MyItemUsageThink:castItemStandDesire", nil) end) end
			return
		end
	end

	local item_speed = IsItemAvailable( "item_mystia_wings" ) or
					IsItemAvailable( "item_brother_sharp" ) or
					IsItemAvailable( "item_bone_flute" )

	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_undying.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_undying.lua:MyItemUsageThink:78", "Action_UseAbility", nil, "ability_item_usage_undying.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
			return
		end
	end
	if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; castItemHorseRedDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_undying.lua:MyItemUsageThink:castItemHorseRedDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseRedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_red ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_undying.lua:MyItemUsageThink:87", "Action_UseAbility", nil, "ability_item_usage_undying.lua:MyItemUsageThink:castItemHorseRedDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_undying.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_undying.lua:MyItemUsageThink:97", "Action_UseAbility", nil, "ability_item_usage_undying.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_miyako01" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_miyako04" )
	ability05 = npcBot:GetAbilityByName( "ability_thdots_miyako05" )

	-- Consider using each ability

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMiyako01") end; cast01Desire = ConsiderAbilityMiyako01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_undying.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityMiyako01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbility( ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_undying.lua:AbilityUsageThink:127", "Action_UseAbility", nil, "ability_item_usage_undying.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMiyako04") end; cast04Desire = ConsiderAbilityMiyako04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_undying.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityMiyako04") end
	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbility( ability04); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_undying.lua:AbilityUsageThink:134", "Action_UseAbility", nil, "ability_item_usage_undying.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end
	if npcBot:HasModifier("modifier_item_wanbaochui") then
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMiyako05") end; cast05Desire = ConsiderAbilityMiyako05(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_undying.lua:AbilityUsageThink:cast05Desire", "ConsiderAbilityMiyako05") end
		if ( cast05Desire > 0 )
		then
			npcBot:Action_UseAbility( ability05); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability05, "ability_item_usage_undying.lua:AbilityUsageThink:141", "Action_UseAbility", nil, "ability_item_usage_undying.lua:AbilityUsageThink:cast05Desire", nil) end) end
		end
		return
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastMiyako01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end


function CanCastMiyako04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityMiyako01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiyako01", "ability_item_usage_undying.lua:ConsiderAbilityMiyako01:166") end; return BOT_ACTION_DESIRE_NONE
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 600, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_thdots_miyako01') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
	--[[
	--open
	if #tableNearbyEnemyHeroes >= 1 and not ability01:GetToggleState()
	then
		return BOT_ACTION_DESIRE_HIGH
	end
	--close
	if not #tableNearbyEnemyHeroes > 0 and ability01:GetToggleState()
	then
		return BOT_ACTION_DESIRE_HIGH
	end
	--]]
	--[[
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if #tableNearbyEnemyHeroes > 0
			then --周围有人
				--open
				if not ability01:GetToggleState() then
					return BOT_ACTION_DESIRE_HIGH
				end
			else --周围没人
				--close
				if ability01:GetToggleState() then
					return BOT_ACTION_DESIRE_HIGH
				end
			end
		end
	--]]
	--GetToggleState是什么几把，我直接用HasModifier
	if #tableNearbyEnemyHeroes > 0 then --周围有人
		--open
		if not npcBot:HasModifier("modifier_ability_thdots_miyako01_caster") then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiyako01", "ability_item_usage_undying.lua:ConsiderAbilityMiyako01:203") end; return BOT_ACTION_DESIRE_HIGH
		end
	else
		--close
		if npcBot:HasModifier("modifier_ability_thdots_miyako01_caster") then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiyako01", "ability_item_usage_undying.lua:ConsiderAbilityMiyako01:208") end; return BOT_ACTION_DESIRE_HIGH
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiyako01", "ability_item_usage_undying.lua:ConsiderAbilityMiyako01:211") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------


----------------------------------------------------------------------------------------------------

function ConsiderAbilityMiyako04()


	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiyako04", "ability_item_usage_undying.lua:ConsiderAbilityMiyako04:227") end; return BOT_ACTION_DESIRE_NONE
	end


--[[
	-- Get some of its values
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 600, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_thdots_miyako04') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, 900, false, BOT_MODE_NONE )

	if #tableNearbyEnemyHeroes > 1 and #tableNearbyEnemyHeroes < 3 and #tableNearbyFriendlyHeroes > 1 then
		return BOT_ACTION_DESIRE_MODERATE
	elseif #tableNearbyEnemyHeroes > 2 and #tableNearbyEnemyHeroes < 5 then
		return BOT_ACTION_DESIRE_HIGH
	elseif #tableNearbyEnemyHeroes > 4 then
		return BOT_ACTION_DESIRE_VERYHIGH
	end
	
	if ( npcBot:GetHealth() < npcBot:GetMaxHealth()*0.3 and
		( GetModifiersTimeLeft(npcBot, ModifierNamesHighDebuff) > 0.5 
		or npcBot:WasRecentlyDamagedByAnyHero( 1.0 )
		or IsUnderAttack( npcBot )))
	then
		return BOT_ACTION_DESIRE_HIGH
	end
--]]

	if ( npcBot:GetHealth() < npcBot:GetMaxHealth()*0.5 )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiyako04", "ability_item_usage_undying.lua:ConsiderAbilityMiyako04:255") end; return BOT_ACTION_DESIRE_HIGH
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiyako04", "ability_item_usage_undying.lua:ConsiderAbilityMiyako04:257") end; return BOT_ACTION_DESIRE_NONE

end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityMiyako05()


	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability05:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiyako05", "ability_item_usage_undying.lua:ConsiderAbilityMiyako05:272") end; return BOT_ACTION_DESIRE_NONE
	end


	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1500, true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_miyako05') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiyako05", "ability_item_usage_undying.lua:ConsiderAbilityMiyako05:283") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiyako05", "ability_item_usage_undying.lua:ConsiderAbilityMiyako05:288") end; return BOT_ACTION_DESIRE_NONE
end
