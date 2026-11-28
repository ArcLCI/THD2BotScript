local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local HeroAoE = require(GetScriptDirectory()..'/THDFuncLib/hero_aoe')
local MotionCastTrace = require(GetScriptDirectory()..'/THDFuncLib/motion_cast_trace')
local cast02Solution

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0
castExDesire = 0

----------------------------------------------------------------------------------------------------

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdots_hatate01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_hatate02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_hatate03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_hatate04" )
	abilityEx = npcBot:GetAbilityByName( "ability_thdots_hatateEx" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityHatate01") end; cast01Desire, cast01Location = ConsiderAbilityHatate01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityHatate01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability01, cast01Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:33", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityHatate02") end; cast02Desire, cast02Location, cast02Solution = ConsiderAbilityHatate02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityHatate02") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability02, cast02Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:40", "Action_UseAbilityOnLocation", cast02Location, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:cast02Desire", nil) end) end
		pcall(MotionCastTrace.Order, npcBot, ability02, cast02Location, cast02Solution, 'hatate02', 0)
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityHatate03") end; cast03Desire = ConsiderAbilityHatate03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityHatate03") end
	if ( cast03Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability03 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:47", "Action_UseAbility", nil, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityHatate04") end; cast04Desire = ConsiderAbilityHatate04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityHatate04") end
	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability04 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:54", "Action_UseAbility", nil, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityHatateEx") end; castExDesire = ConsiderAbilityHatateEx(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:castExDesire", "ConsiderAbilityHatateEx") end
	if ( castExDesire > 0 ) 
	then
		npcBot:Action_UseAbility( abilityEx ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityEx, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:61", "Action_UseAbility", nil, "ability_item_usage_vengefulspirit.lua:AbilityUsageThink:castExDesire", nil) end) end
		return
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	if ConsiderNeutralItems() then return end
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastHatate02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityHatate01()


	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate01", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate01:82") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nRadius = ability01:GetSpecialValueInt( "radius" )
	local nCastRange = ability01:GetLevel()*100 + 300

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
		
		if npcBot:GetTarget() ~= nil then
			local disT = GetUnitToUnitDistance( npcBot, npcBot:GetTarget())
			local dimin = 500
			local dimax = 500 + nCastRange
			if disT > dimin and disT < dimax then
				print('hatate 1 2')
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate01", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate01:107") end; return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation()
			end
		end
	end
	
	if (IsSeriouslyRetreating(npcBot, 'ability_thdots_hatate01') and
	npcBot:GetHealth() < npcBot:GetMaxHealth()*0.3) then
	print('hatate 1 3')
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate01", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate01:115") end; return BOT_ACTION_DESIRE_HIGH, GetShopLocation(npcBot:GetTeam(),SHOP_HOME)
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate01", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate01:117") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityHatate02()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate02", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate02:129") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	
	local nCastRange = ability02:GetCastRange()
	local nRadius = 300
	-- W 在 OnSpellStart 立即搜人并造成伤害；选人提前量只含剩余前摇，不再固定外推1秒。
	local nTime = ability02:GetCastPoint()
	-- 最终落点限制在当前射程内，避免额外走近时间破坏仅前摇的预测时刻。
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius, nTime, 0 , {filter = CanCastHatate02OnTarget, allowIllusions = IsRetreating(npcBot, 'ability_thdots_hatate02')})
		if ( locationAoE.count >= 2 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate02", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate02:136") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc, locationAoE
		end

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 50, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastHatate02OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )) 
			then
				local selected = HeroAoE.Target(npcBot, npcEnemy, nTime, nRadius, 'hatate02_single', nCastRange)
				if selected then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate02", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate02:144") end; return BOT_ACTION_DESIRE_HIGH, selected.targetloc, selected
				end
			end
		end
		
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate02", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate02:148") end; return BOT_ACTION_DESIRE_NONE, 0
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityHatate03()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate03", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate03:161") end; return BOT_ACTION_DESIRE_NONE
	end
	
	-- local attackT = npcBot:GetAttackTarget()
	
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK ) 
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, npcBot:GetAttackRange()+200, true, BOT_MODE_NONE )
		if ( #tableNearbyEnemyHeroes > 0 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate03", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate03:170") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate03", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate03:174") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityHatate04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate04", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate04:186") end; return BOT_ACTION_DESIRE_NONE
	end
	
	-- Fighting with hero
	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK or npcBot:GetActiveMode() == BOT_MODE_GANK ) 
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1600, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil ) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate04", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate04:197") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end
	
	for _,npcFriend in pairs(UnitScan.Units(UNIT_LIST_ALLIED_HEROES))
		do
			if ( npcFriend~=nil )
			then
			if ( npcFriend:IsAlive())
			then
			if ( ( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 or
				npcFriend:WasRecentlyDamagedByAnyHero( 1.0 ) or
				IsUnderAttack( npcFriend )
				)
			) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate04", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate04:213") end; return BOT_ACTION_DESIRE_HIGH
			end
			end
			end
		end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatate04", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatate04:219") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityHatateEx()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not abilityEx:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatateEx", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatateEx:231") end; return BOT_ACTION_DESIRE_NONE
	end
	
	-- Fighting or Retreating with hero
	if (IsSeriouslyRetreating(npcBot, 'ability_thdots_hatateEx') and npcBot:GetHealth() < npcBot:GetMaxHealth()*0.2 )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatateEx", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatateEx:237") end; return BOT_ACTION_DESIRE_HIGH
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityHatateEx", "ability_item_usage_vengefulspirit.lua:ConsiderAbilityHatateEx:240") end; return BOT_ACTION_DESIRE_NONE
end
