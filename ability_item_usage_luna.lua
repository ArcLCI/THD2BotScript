local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

local cast01Desire,cast02Desire,cast04Desire = 0,0,0
local ability01,ability02,ability04,cast01Target,cast02Location,cast04Location


function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end


	local item_feixiangjian = IsItemAvailable( "item_feixiangjian" )
	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_king = IsItemAvailable( "item_horse_king")
	local item_speed = IsItemAvailable( "item_mystia_wings" ) or
	IsItemAvailable( "item_brother_sharp" )

	if ( item_feixiangjian~=nil and item_feixiangjian:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemFeiXiangJian") end; local castItemFeiXiangJianDesire, castItemFeiXiangJianTarget = ConsiderItemFeiXiangJian( item_feixiangjian ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_luna.lua:MyItemUsageThink:castItemFeiXiangJianDesire", "ConsiderItemFeiXiangJian") end
		if ( castItemFeiXiangJianDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_feixiangjian, castItemFeiXiangJianTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_feixiangjian, "ability_item_usage_luna.lua:MyItemUsageThink:29", "Action_UseAbilityOnEntity", castItemFeiXiangJianTarget, "ability_item_usage_luna.lua:MyItemUsageThink:castItemFeiXiangJianDesire", nil) end) end
			return
		end
	end

	if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; local castItemHorseRedDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_luna.lua:MyItemUsageThink:castItemHorseRedDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseRedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_red ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_luna.lua:MyItemUsageThink:39", "Action_UseAbility", nil, "ability_item_usage_luna.lua:MyItemUsageThink:castItemHorseRedDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; local castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_luna.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_luna.lua:MyItemUsageThink:49", "Action_UseAbility", nil, "ability_item_usage_luna.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
			return
		end
	end
	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; local castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_luna.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_luna.lua:MyItemUsageThink:58", "Action_UseAbility", nil, "ability_item_usage_luna.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_child01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_child02" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_child04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLuna01") end; cast01Desire, cast01Target = ConsiderAbilityLuna01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_luna.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityLuna01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbilityOnEntity( ability01 , cast01Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_luna.lua:AbilityUsageThink:87", "Action_UseAbilityOnEntity", cast01Target, "ability_item_usage_luna.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLuna02") end; cast02Desire, cast02Location = ConsiderAbilityLuna02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_luna.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityLuna02") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability02, cast02Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_luna.lua:AbilityUsageThink:94", "Action_UseAbilityOnLocation", cast02Location, "ability_item_usage_luna.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLuna04") end; cast04Desire, cast04Location = ConsiderAbilityLuna04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_luna.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityLuna04") end

	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability04, cast04Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_luna.lua:AbilityUsageThink:102", "Action_UseAbilityOnLocation", cast04Location, "ability_item_usage_luna.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastLuna01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastLuna02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastLuna04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityLuna01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLuna01", "ability_item_usage_luna.lua:ConsiderAbilityLuna01:130") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	--local nCastRange = ability01:GetCastRange()
	local nCastRange = npcBot:GetAttackRange()

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy and CanCastLuna01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLuna01", "ability_item_usage_luna.lua:ConsiderAbilityLuna01:141") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
			end
		end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLuna01", "ability_item_usage_luna.lua:ConsiderAbilityLuna01:145") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityLuna02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLuna02", "ability_item_usage_luna.lua:ConsiderAbilityLuna02:157") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = ability02:GetCastRange()
	local nRadius = ability02:GetSpecialValueInt( "radius" )
	-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius, 0, 0 , {filter = CanCastLuna02OnTarget, allowIllusions = IsRetreating(npcBot, 'ability_thdots_child02')})
		if ( locationAoE.count >= 2 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLuna02", "ability_item_usage_luna.lua:ConsiderAbilityLuna02:164") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastLuna04OnTarget( npcEnemy ) and not IsPossibleIllusion(npcEnemy) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLuna02", "ability_item_usage_luna.lua:ConsiderAbilityLuna02:172") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLuna02", "ability_item_usage_luna.lua:ConsiderAbilityLuna02:176") end; return BOT_ACTION_DESIRE_NONE, 0
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityLuna04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLuna04", "ability_item_usage_luna.lua:ConsiderAbilityLuna04:189") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRangeNear =  npcBot:GetAttackRange()
	--local nCastRange = 1500 + 300 * ability04:GetLevel()
	local nCastRange = 1799
	local nRadius = 200
	local nDamage = 100 + 100 * ability04:GetLevel()
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 2, npcBot:GetLocation(), nCastRangeNear, nRadius, 0, 0 , {filter = CanCastLuna04OnTarget, allowIllusions = IsRetreating(npcBot, 'ability_thdots_child04')})
		if ( locationAoE.count >= 3 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLuna04", "ability_item_usage_luna.lua:ConsiderAbilityLuna04:199") end; return BOT_ACTION_DESIRE_MODERATE, locationAoE.targetloc
		end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( CanCastLuna04OnTarget( npcEnemy ) and nDamage > npcEnemy:GetHealth() and not IsPossibleIllusion( npcEnemy ))
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLuna04", "ability_item_usage_luna.lua:ConsiderAbilityLuna04:207") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLuna04", "ability_item_usage_luna.lua:ConsiderAbilityLuna04:211") end; return BOT_ACTION_DESIRE_NONE, 0
end

