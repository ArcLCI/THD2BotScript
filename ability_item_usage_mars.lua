local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0


function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end
	local item_fan = IsItemAvailable( "item_fan" )
	local item_ghost = IsItemAvailable( "item_ghost_balloon" )
	local item_weijin = IsItemAvailable( "item_xuenvdeweijin" )
	local item_shield = IsItemAvailable( "item_esdw" ) or IsItemAvailable( "item_trinity" )

	if ( item_fan~=nil and item_fan:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemFan") end; local castItemFanDesire, castItemFanTarget = ConsiderItemFan( item_fan ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mars.lua:MyItemUsageThink:castItemFanDesire", "ConsiderItemFan") end
		if ( castItemFanDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_fan, castItemFanTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_fan, "ability_item_usage_mars.lua:MyItemUsageThink:28", "Action_UseAbilityOnLocation", castItemFanTarget, "ability_item_usage_mars.lua:MyItemUsageThink:castItemFanDesire", nil) end) end
			return
		end
	end

	if ( item_ghost~=nil and item_ghost:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemGhost") end; local castItemGhostDesire, castItemGhostTarget = ConsiderItemGhost(item_ghost); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mars.lua:MyItemUsageThink:castItemGhostDesire", "ConsiderItemGhost") end
		if ( castItemGhostDesire > 0 )
		then
			--print("stun luanch")
			if not UseRescueItem(npcBot,item_ghost,castItemGhostTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_ghost, "ability_item_usage_mars.lua:MyItemUsageThink:39", "Action_UseAbilityOnEntity", castItemGhostTarget, "ability_item_usage_mars.lua:MyItemUsageThink:castItemGhostDesire", nil) end) end
			return true
		end
	end

	if ( item_shield~=nil and item_shield:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemShield") end; local castItemShieldDesire = ConsiderItemShield(item_shield); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mars.lua:MyItemUsageThink:castItemShieldDesire", "ConsiderItemShield") end
		if ( castItemShieldDesire > 0 )
		then
			npcBot:Action_UseAbility( item_shield ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_shield, "ability_item_usage_mars.lua:MyItemUsageThink:49", "Action_UseAbility", nil, "ability_item_usage_mars.lua:MyItemUsageThink:castItemShieldDesire", nil) end) end
			return
		end
	end

	if ( item_weijin~=nil and item_weijin:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemWeiJin") end; local castItemWeijinDesire = ConsiderItemWeiJin(item_weijin); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mars.lua:MyItemUsageThink:castItemWeijinDesire", "ConsiderItemWeiJin") end
		if ( castItemWeijinDesire > 0 )
		then
			npcBot:Action_UseAbility( item_weijin ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_weijin, "ability_item_usage_mars.lua:MyItemUsageThink:59", "Action_UseAbility", nil, "ability_item_usage_mars.lua:MyItemUsageThink:castItemWeijinDesire", nil) end) end
			return
		end
	end
end

----------------------------------------------------------------------------------------------------

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	-- 原自晕大招改为原生前摇，避免物品入口先发出替换动作。
	local phaseAbility = GetBot():GetAbilityByName("ability_thdots_shou04")
	if phaseAbility ~= nil and phaseAbility:IsInAbilityPhase() then return end
	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end


	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdots_shou01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_shou02" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_shou04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityShou01") end; cast01Desire = ConsiderAbilityShou01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mars.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityShou01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbility(ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_mars.lua:AbilityUsageThink:91", "Action_UseAbility", nil, "ability_item_usage_mars.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityShou02") end; cast02Desire, cast02Location = ConsiderAbilityShou02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mars.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityShou02") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation(ability02, cast02Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_mars.lua:AbilityUsageThink:98", "Action_UseAbilityOnLocation", cast02Location, "ability_item_usage_mars.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityShou04") end; cast04Desire, cast04Location = ConsiderAbilityShou04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_mars.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityShou04") end

	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation(ability04, cast04Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_mars.lua:AbilityUsageThink:106", "Action_UseAbilityOnLocation", cast04Location, "ability_item_usage_mars.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastShou01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end


function CanCastShou02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end


function CanCastShou04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityShou01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShou01", "ability_item_usage_mars.lua:ConsiderAbilityShou01:136") end; return BOT_ACTION_DESIRE_NONE
	end

	-- Fighting or Retreating with hero
	if ( IsRetreating(npcBot, 'ability_thdots_shou01') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 800, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil and not IsPossibleIllusion( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShou01", "ability_item_usage_mars.lua:ConsiderAbilityShou01:147") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShou01", "ability_item_usage_mars.lua:ConsiderAbilityShou01:152") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityShou02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShou02", "ability_item_usage_mars.lua:ConsiderAbilityShou02:165") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = ability02:GetCastRange()

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastShou02OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShou02", "ability_item_usage_mars.lua:ConsiderAbilityShou02:175") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShou02", "ability_item_usage_mars.lua:ConsiderAbilityShou02:179") end; return BOT_ACTION_DESIRE_NONE, 0
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityShou04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShou04", "ability_item_usage_mars.lua:ConsiderAbilityShou04:192") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = ability04:GetCastRange()
	local nRadius = 550
	-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius, 1, 0 , {filter = CanCastShou04OnTarget, allowIllusions = IsRetreating(npcBot, 'ability_thdots_shou04')})
		if ( locationAoE.count >= 3 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShou04", "ability_item_usage_mars.lua:ConsiderAbilityShou04:199") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastShou04OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShou04", "ability_item_usage_mars.lua:ConsiderAbilityShou04:207") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShou04", "ability_item_usage_mars.lua:ConsiderAbilityShou04:211") end; return BOT_ACTION_DESIRE_NONE, 0
end

