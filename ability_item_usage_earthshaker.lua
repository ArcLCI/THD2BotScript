local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local RoamInitiation = require(GetScriptDirectory() .. "/THDFuncLib/modes/roam/roam_initiation")

----------------------------------------------------------------------------------------------------

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_stand = IsItemAvailable( "item_dummy_doll1" )

	if ( item_stand~=nil and item_stand:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStand") end; castItemStandDesire = ConsiderItemStand( item_stand ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earthshaker.lua:MyItemUsageThink:castItemStandDesire", "ConsiderItemStand") end
		if ( castItemStandDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_stand ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stand, "ability_item_usage_earthshaker.lua:MyItemUsageThink:25", "Action_UseAbility", nil, "ability_item_usage_earthshaker.lua:MyItemUsageThink:castItemStandDesire", nil) end) end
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
	ability01 = npcBot:GetAbilityByName( "earthshaker_fissure" )
	ability04 = npcBot:GetAbilityByName( "zuus_thundergods_wrath" )

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	-- gank 先手优先于通用物品；未进入先手窗口时保留原有物品和技能顺序。
	local initiation = RoamInitiation.GetIntent(npcBot)
	if initiation ~= nil then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityTenshi01") end; cast01Desire, cast01Location = ConsiderAbilityTenshi01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earthshaker.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityTenshi01") end
		if ( cast01Desire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( ability01, cast01Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_earthshaker.lua:AbilityUsageThink:55", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_earthshaker.lua:AbilityUsageThink:cast01Desire", nil) end) end
			RoamInitiation.MarkIssued(npcBot, ability01:GetName(), initiation.target)
			return
		end
		if RoamInitiation.ShouldHoldGenericAction(npcBot) then return end
	end

	MyItemUsageThink()
	if ConsiderNeutralItems() then return end

	-- 物品逻辑可能在本帧提交动作；不要覆盖它。
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityTenshi01") end; cast01Desire, cast01Location = ConsiderAbilityTenshi01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earthshaker.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityTenshi01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability01, cast01Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_earthshaker.lua:AbilityUsageThink:72", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_earthshaker.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityTenshi04") end; cast04Desire = ConsiderAbilityTenshi04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earthshaker.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityTenshi04") end
	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbility( ability04 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_earthshaker.lua:AbilityUsageThink:79", "Action_UseAbility", nil, "ability_item_usage_earthshaker.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastTenshi01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastTenshi04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityTenshi01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi01", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi01:103") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nCastRange = ability01:GetCastRange()
	local nDamage = 30*ability01:GetLevel()+30

	-- 先手窗口只允许把 roam 目标作为 Fissure 目标，不能被附近其他低血量单位抢走。
	local initiation = RoamInitiation.GetIntent(npcBot)
	if initiation ~= nil then
		local target = initiation.target
		if initiation.status == 'pending'
			and target ~= nil
			and CanCastTenshi01OnTarget(target)
			and GetUnitToUnitDistance(npcBot, target) <= (initiation.castRange or nCastRange)
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi01", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi01:119") end; return BOT_ACTION_DESIRE_VERYHIGH, target:GetLocation()
		end
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi01", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi01:121") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	if ability04:IsFullyCastable() then  -- ulti ready
		nDamage = nDamage + 100*ability04:GetLevel()+50 - 30  --( one tick hp+ < 30 )
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( CanCastTenshi01OnTarget(npcEnemy) and not IsPossibleIllusion( npcEnemy ))
		then
			if ( npcEnemy:GetHealth() < nDamage )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi01", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi01:135") end; return BOT_ACTION_DESIRE_VERYHIGH, npcEnemy:GetLocation()
			end


		end
	end

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if IsRetreating(npcBot, 'earthshaker_fissure', { legacyModeDesire = BOT_MODE_DESIRE_VERYHIGH })
	then
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) )
			then
				if ( CanCastTenshi01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi01", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi01:151") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
				end
			end
		end
	end

	-- If we're seriously attacking
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH )
	then
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy )
			then
				if ( CanCastTenshi01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )
				and (npcEnemy:IsChanneling() or Control.Evaluate(npcEnemy, { impactDelay = ability01:GetCastPoint() }).decision == 'ALLOW'))
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi01", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi01:167") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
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
			if ( CanCastTenshi01OnTarget( npcTarget )
			and (npcTarget:IsChanneling() or Control.Evaluate(npcTarget, { impactDelay = ability01:GetCastPoint() }).decision == 'ALLOW') )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi01", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi01:186") end; return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation()
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi01", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi01:191") end; return BOT_ACTION_DESIRE_NONE, 0
end

function ConsiderAbilityTenshi04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi04", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi04:201") end; return BOT_ACTION_DESIRE_NONE
	end

	local nDamage = 100*ability04:GetLevel()+50

	for _,Enemy in pairs (UnitScan.Units(UNIT_LIST_ENEMY_HEROES))
	do
		-- 二次伤害估算也只能以真身候选为收割目标，保留原有伤害模型。
		if ( IsEnemyHeroCandidate(Enemy, npcBot) and CanCastTenshi04OnTarget(Enemy) )
		then
			if ( Enemy:IsAlive() and CanCastTenshi04OnTarget(Enemy) and not IsPossibleIllusion( Enemy ))
			then
				if ( Enemy:GetHealth() < nDamage )
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi04", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi04:214") end; return BOT_ACTION_DESIRE_VERYHIGH
				end
			end

			local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( Enemy, 600, true, BOT_MODE_NONE )
			local eps_damage = nDamage
			if tableNearbyEnemyHeroes ~= nil then
				eps_damage = eps_damage + #tableNearbyEnemyHeroes * nDamage
			end
			if ( eps_damage > Enemy:GetHealth() ) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi04", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi04:224") end; return BOT_ACTION_DESIRE_VERYHIGH
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTenshi04", "ability_item_usage_earthshaker.lua:ConsiderAbilityTenshi04:229") end; return BOT_ACTION_DESIRE_NONE

end

