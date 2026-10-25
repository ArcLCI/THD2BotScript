local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
castExDesire = 0
cast04Desire = 0


function MyItemUsageThink()
	
	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end
	local item_speed = IsItemAvailable( "item_mystia_wings" ) or
					IsItemAvailable( "item_brother_sharp" )
	local item_stun = IsItemAvailable( "item_yuetufensuijvren" )
	if item_stun == nil then
		item_stun = IsItemAvailable( "item_pocket_watch" )
	end
	
	if ( item_stun~=nil and item_stun:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; castItemStunDesire, castItemStunTarget = ConsiderItemStun(item_stun); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dragon_knight.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_stun, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stun, "ability_item_usage_dragon_knight.lua:MyItemUsageThink:32", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_dragon_knight.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end
	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dragon_knight.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_dragon_knight.lua:MyItemUsageThink:41", "Action_UseAbility", nil, "ability_item_usage_dragon_knight.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_meirin01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_meirin02" )
	abilityEx = npcBot:GetAbilityByName( "ability_thdots_meirinex" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_meirin04_fix" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMeirin01") end; cast01Desire, cast01Location = ConsiderAbilityMeirin01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityMeirin01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability01 , cast01Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:71", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMeirin02") end; cast02Desire = ConsiderAbilityMeirin02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityMeirin02") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:78", "Action_UseAbility", nil, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMeirinEx") end; castExDesire = ConsiderAbilityMeirinEx(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:castExDesire", "ConsiderAbilityMeirinEx") end
	if ( castExDesire > 0 ) 
	then
		npcBot:Action_UseAbility( abilityEx); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityEx, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:85", "Action_UseAbility", nil, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:castExDesire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMeirin04") end; cast04Desire, cast04Location = ConsiderAbilityMeirin04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityMeirin04") end
	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability04, cast04Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:92", "Action_UseAbilityOnLocation", cast04Location, "ability_item_usage_dragon_knight.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastMeirin01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastMeirin02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastMeirinExOnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastMeirin04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityMeirin01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() or IsYugi04NoDisplacementActive(npcBot) )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin01", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin01:124") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	-- Get some of its values
	local nRadius = 125
	local nCastRange = 800
	local nDamage = ability01:GetLevel() * 70
	--attack mode
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH ) 
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy and CanCastMeirin01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin01", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin01:138") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
			end
		end
	end
	-- Can kill enemy hero
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( CanCastMeirin01OnTarget( npcEnemy ) and nDamage > npcEnemy:GetHealth() and not IsPossibleIllusion( npcEnemy ))
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin01", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin01:148") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
		end
		if ((npcBot:GetActiveMode() == BOT_MODE_ATTACK and 
		GetUnitToLocationDistance(npcBot:GetTarget(),GetShopLocation(npcBot:GetTeam(),SHOP_HOME))<
		GetUnitToLocationDistance(npcBot,GetShopLocation(npcBot:GetTeam(),SHOP_HOME))) or
			SafeHasModifier(npcEnemy, "modifier_imba_puck_dream_coil"))
		then 
			local v = npcBot:GetLocation() + 10*(npcEnemy:GetLocation()-npcBot:GetLocation())
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin01", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin01:156") end; return BOT_ACTION_DESIRE_HIGH, v
		end
	end
	if ( npcBot:GetActiveMode() == BOT_MODE_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_TEAM_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_GANK or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_ALLY ) 
	then
		local npcTarget = npcBot:GetTarget()
		if ( npcTarget ~= nil ) 
		then
			if (CanCastMeirin01OnTarget(npcTarget) and not IsPossibleIllusion(npcTarget) and GetUnitToUnitDistance(npcBot,npcTarget)>800)
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin01", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin01:169") end; return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation()
			end
		end
	end
	if (IsSeriouslyRetreating(npcBot, 'ability_thdots_meirin01') and
	npcBot:GetHealth() < npcBot:GetMaxHealth()*0.3) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin01", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin01:175") end; return BOT_ACTION_DESIRE_HIGH, GetShopLocation(npcBot:GetTeam(),SHOP_HOME)
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin01", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin01:177") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityMeirin02()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin02", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin02:189") end; return BOT_ACTION_DESIRE_NONE
	end
	
	-- Fighting or Retreating with hero
	if ( IsRetreating(npcBot, 'ability_thdots_meirin02') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1500, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil and not IsPossibleIllusion( npcEnemy )) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin02", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin02:200") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin02", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin02:204") end; return BOT_ACTION_DESIRE_NONE
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityMeirinEx()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not abilityEx:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirinEx", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirinEx:217") end; return BOT_ACTION_DESIRE_NONE
	end
	
	-- Fighting or Retreating with hero
	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK ) 
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 180, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil and not IsPossibleIllusion( npcEnemy )) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirinEx", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirinEx:228") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirinEx", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirinEx:233") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityMeirin04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin04", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin04:245") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	
	local nCastRange = ability04:GetCastRange()
	local nRadius = 500
	-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius-100, 0, 0 , {filter = CanCastMeirin04OnTarget, allowIllusions = IsRetreating(npcBot, 'ability_thdots_meirin04_fix')})
		if ( locationAoE.count >= 2 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin04", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin04:252") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end
		--[[
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 200, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastMeirin04OnTarget( npcEnemy ) ) 
			then
				return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end
		--]]
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMeirin04", "ability_item_usage_dragon_knight.lua:ConsiderAbilityMeirin04:264") end; return BOT_ACTION_DESIRE_NONE, 0
end

