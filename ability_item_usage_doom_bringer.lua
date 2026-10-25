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
	

	local item_ghost = IsItemAvailable( "item_ghost_balloon" )
	local item_weijin = IsItemAvailable( "item_xuenvdeweijin" )
	
	local item_slow = IsItemAvailable( "item_zaiezhizhurenxing" ) or
					IsItemAvailable( "item_jiao_shou" )
	
	if ( item_ghost~=nil and item_ghost:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemGhost") end; castItemGhostDesire, castItemGhostTarget = ConsiderItemGhost(item_ghost); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_doom_bringer.lua:MyItemUsageThink:castItemGhostDesire", "ConsiderItemGhost") end
		if ( castItemGhostDesire > 0 ) 
		then
			--print("stun luanch")
			if not UseRescueItem(npcBot,item_ghost,castItemGhostTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_ghost, "ability_item_usage_doom_bringer.lua:MyItemUsageThink:33", "Action_UseAbilityOnEntity", castItemGhostTarget, "ability_item_usage_doom_bringer.lua:MyItemUsageThink:castItemGhostDesire", nil) end) end
			return true
		end
	end

	if ( item_weijin~=nil and item_weijin:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemWeiJin") end; castItemWeijinDesire = ConsiderItemWeiJin(item_weijin); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_doom_bringer.lua:MyItemUsageThink:castItemWeijinDesire", "ConsiderItemWeiJin") end
		if ( castItemWeijinDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_weijin ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_weijin, "ability_item_usage_doom_bringer.lua:MyItemUsageThink:45", "Action_UseAbility", nil, "ability_item_usage_doom_bringer.lua:MyItemUsageThink:castItemWeijinDesire", nil) end) end
			return
		end
	end
	
	if ( item_slow~=nil and item_slow:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSlow") end; castItemSlowDesire, castItemSlowTarget = ConsiderItemSlow( item_slow ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_doom_bringer.lua:MyItemUsageThink:castItemSlowDesire", "ConsiderItemSlow") end
		if ( castItemSlowDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnLocation( item_slow, castItemSlowTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_slow, "ability_item_usage_doom_bringer.lua:MyItemUsageThink:55", "Action_UseAbilityOnLocation", castItemSlowTarget, "ability_item_usage_doom_bringer.lua:MyItemUsageThink:castItemSlowDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_clown01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_clown02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_clown03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_clown04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityClown01") end; cast01Desire, cast01Location = ConsiderAbilityClown01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityClown01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability01 , cast01Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:85", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityClown02") end; cast02Desire, cast02Target = ConsiderAbilityClown02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityClown02") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability02, cast02Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:92", "Action_UseAbilityOnEntity", cast02Target, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityClown03") end; cast03Desire = ConsiderAbilityClown03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityClown03") end
	if ( cast03Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability03); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:99", "Action_UseAbility", nil, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityClown04") end; cast04Desire, cast04Location = ConsiderAbilityClown04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityClown04") end
	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability04, cast04Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:106", "Action_UseAbilityOnLocation", cast04Location, "ability_item_usage_doom_bringer.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastClown01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastClown02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastClown03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastClown04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityClown01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown01", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown01:138") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	
	local nCastRange = ability01:GetCastRange()
	local nRadius = ability01:GetSpecialValueInt( "radius" )
	local nSpeed = ability01:GetSpecialValueInt( "speed" )
	local nTime = nCastRange/nSpeed * 0.75
	-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius, nTime, 0 , {filter = CanCastClown01OnTarget, allowIllusions = IsRetreating(npcBot, 'ability_thdots_clown01')})
		if ( locationAoE.count >= 2 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown01", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown01:147") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastClown01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown01", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown01:155") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end
		
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown01", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown01:159") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityClown02()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown02", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown02:171") end; return BOT_ACTION_DESIRE_NONE, nil
	end
	
	--------------------------------------
	-- Mode based usage
	--------------------------------------
	local nCastRange = ability02:GetCastRange()
	local tableNearbyLanecreeps = npcBot:GetNearbyLaneCreeps(nCastRange, true)

	if ( #tableNearbyLanecreeps >= 2 ) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown02", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown02:181") end; return BOT_ACTION_DESIRE_HIGH, npcBot
	end
	-- Fighting or Retreating with hero
	if ( IsRetreating(npcBot, 'ability_thdots_clown02') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastClown02OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown02", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown02:191") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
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
			if ( CanCastClown02OnTarget( npcTarget ) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown02", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown02:207") end; return BOT_ACTION_DESIRE_HIGH, npcTarget
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown02", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown02:212") end; return BOT_ACTION_DESIRE_NONE, nil
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityClown03()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown03", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown03:225") end; return BOT_ACTION_DESIRE_NONE
	end
	
	-- Fighting or Retreating with hero
	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK ) 
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 300, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil and not IsPossibleIllusion( npcEnemy )) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown03", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown03:236") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown03", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown03:241") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityClown04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown04", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown04:253") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	
	local nCastRange = ability04:GetCastRange()
	local nRadius = 500
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 2, npcBot:GetLocation(), nCastRange, nRadius-100, 0, 0 , {filter = CanCastClown04OnTarget, allowIllusions = IsRetreating(npcBot, 'ability_thdots_clown04')})
		if ( locationAoE.count >= 2 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown04", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown04:260") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end
		--[[
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 200, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastClown04OnTarget( npcEnemy ) ) 
			then
				return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end
		--]]
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityClown04", "ability_item_usage_doom_bringer.lua:ConsiderAbilityClown04:272") end; return BOT_ACTION_DESIRE_NONE, 0
end

