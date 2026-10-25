local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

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

	-- Check if we're already using an ability
	if ( npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdots_marisa01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_marisa02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_marisa03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_marisa04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMarisa01") end; cast01Desire, cast01Location = ConsiderAbilityMarisa01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityMarisa01") end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMarisa02") end; cast02Desire, cast02Location = ConsiderAbilityMarisa02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityMarisa02") end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMarisa03") end; cast03Desire = ConsiderAbilityMarisa03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityMarisa03") end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMarisa04") end; cast04Desire, cast04Location = ConsiderAbilityMarisa04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityMarisa04") end

	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability01, cast01Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:33", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability02, cast02Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:39", "Action_UseAbilityOnLocation", cast02Location, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ( cast03Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability03 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:45", "Action_UseAbility", nil, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability04, cast04Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:51", "Action_UseAbilityOnLocation", cast04Location, "ability_item_usage_crystal_maiden.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	if ConsiderNeutralItems() then return end
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastMarisa01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end


function CanCastMarisa02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end


function CanCastMarisa03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastMarisa04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityMarisa01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa01", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa01:85") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nCastRange = ability01:GetCastRange()

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if IsRetreating(npcBot, 'ability_thdots_marisa01', { legacyModeDesire = BOT_MODE_DESIRE_VERYHIGH })
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) ) 
			then
				if ( CanCastMarisa01OnTarget( npcEnemy ) ) 
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa01", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa01:101") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
				end
			end
		end
	end

	-- If we're going after someone
	if ( npcBot:GetActiveMode() == BOT_MODE_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_TEAM_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_GANK or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_ALLY ) 
	then
		local npcTarget = npcBot:GetTarget()

		if ( npcTarget ~= nil ) 
		then
			if ( CanCastMarisa01OnTarget( npcTarget ) and not IsPossibleIllusion(npcTarget) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa01", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa01:119") end; return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation()
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa01", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa01:124") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityMarisa02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa02", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa02:136") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nRadius = ability02:GetSpecialValueInt( "damage_radius" )
	local nCastRange = ability02:GetCastRange()
	local nDamage = ability02:GetAbilityDamage()

	-- If we're farming and can kill 3+ creeps with LSA
	if ( npcBot:GetActiveMode() == BOT_MODE_FARM ) then
		local locationAoE = CachedFindAoELocation( npcBot, 1, true, false, npcBot:GetLocation(), nCastRange, nRadius, 0, nDamage )

		if ( locationAoE.count >= 3 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa02", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa02:149") end; return BOT_ACTION_DESIRE_LOW, locationAoE.targetloc
		end
	end

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if IsRetreating(npcBot, 'ability_thdots_marisa02', { legacyModeDesire = BOT_MODE_DESIRE_VERYHIGH })
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) ) 
			then
				if ( CanCastMarisa02OnTarget( npcEnemy ) ) 
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa02", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa02:163") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
				end
			end
		end
	end

	-- If we're going after someone
	if ( npcBot:GetActiveMode() == BOT_MODE_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_TEAM_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_GANK or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_ALLY ) 
	then
		local npcTarget = npcBot:GetTarget()

		if ( npcTarget ~= nil ) 
		then
			if ( CanCastMarisa02OnTarget( npcTarget ) and not IsPossibleIllusion(npcTarget) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa02", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa02:181") end; return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation()
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa02", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa02:186") end; return BOT_ACTION_DESIRE_NONE, 0

end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityMarisa03()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa03", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa03:200") end; return BOT_ACTION_DESIRE_NONE
	end

	-- Get some of its values
	local nRadius = 400
	local nCastRange = 0
	local nDamage = ability03:GetAbilityDamage()*4

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if IsRetreating(npcBot, 'ability_thdots_marisa03', { legacyModeDesire = BOT_MODE_DESIRE_VERYHIGH })
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + nRadius + 200, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) ) 
			then
				if ( CanCastMarisa03OnTarget( npcEnemy ) ) 
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa03", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa03:218") end; return BOT_ACTION_DESIRE_MODERATE
				end
			end
		end
	end

	-- If we're going after someone
	if ( npcBot:GetActiveMode() == BOT_MODE_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_TEAM_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_GANK or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_ALLY ) 
	then
		local npcTarget = npcBot:GetTarget()

		if ( npcTarget ~= nil ) 
		then
			if ( CanCastMarisa03OnTarget( npcTarget ) and not IsPossibleIllusion(npcTarget) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa03", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa03:236") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa03", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa03:241") end; return BOT_ACTION_DESIRE_NONE, 0

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityMarisa04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa04", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa04:254") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nRadius = ability04:GetSpecialValueInt( "damage_radius" )
	local nCastRange = ability04:GetCastRange()
	local nDamage = ability04:GetAbilityDamage()

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if IsRetreating(npcBot, 'ability_thdots_marisa04', { legacyModeDesire = BOT_MODE_DESIRE_VERYHIGH })
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) ) 
			then
				if ( CanCastMarisa04OnTarget( npcEnemy ) ) 
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa04", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa04:272") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
				end
			end
		end
	end

	-- If we're going after someone
	if ( npcBot:GetActiveMode() == BOT_MODE_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_TEAM_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_GANK or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_ALLY ) 
	then
		local npcTarget = npcBot:GetTarget()

		if ( npcTarget ~= nil ) 
		then
			if ( CanCastMarisa04OnTarget( npcTarget ) and not IsPossibleIllusion(npcTarget) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa04", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa04:290") end; return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation()
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMarisa04", "ability_item_usage_crystal_maiden.lua:ConsiderAbilityMarisa04:295") end; return BOT_ACTION_DESIRE_NONE, 0

end

