local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local RoamInitiation = require(GetScriptDirectory() .. "/THDFuncLib/modes/roam/roam_initiation")

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0

local function ShouldChainByakuren01(bot, ability, target)
	-- 只筛普通接控候选；紧急用途、击杀和英雄自己的组合入口不等待。
	if IsRetreating(bot, ability:GetName()) or target:IsChanneling() or IsTeleporting(target)
	or bot:HasModifier('modifier_byakuren03_byakuren01_cast_range_bonus') then return true end
	local damage = ability:GetSpecialValueInt('damage')
	if damage > 0 and J.CanKillTarget(target, damage * (1 + bot:GetSpellAmp()), DAMAGE_TYPE_MAGICAL) then return true end
	return Control.Evaluate(target, { dimension = 'hard',
		impactDelay = ability:GetCastPoint(),
	}).decision == 'ALLOW'
end

function MyItemUsageThink()
	
	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	item_morenjingjuan = IsItemAvailable( "item_morenjingjuan" )
	item_ghost = IsItemAvailable( "item_ghost_balloon" )
	item_weijin = IsItemAvailable( "item_xuenvdeweijin" )
	item_shield = IsItemAvailable( "item_esdw" ) or IsItemAvailable( "item_trinity" )
	
	if ( item_morenjingjuan~=nil and item_morenjingjuan:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemRoot") end; castItemMoRenDesire, castItemMoRenTarget = ConsiderItemRoot( item_morenjingjuan ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dark_seer.lua:MyItemUsageThink:castItemMoRenDesire", "ConsiderItemRoot") end
		if ( castItemMoRenDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_morenjingjuan, castItemMoRenTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_morenjingjuan, "ability_item_usage_dark_seer.lua:MyItemUsageThink:45", "Action_UseAbilityOnEntity", castItemMoRenTarget, "ability_item_usage_dark_seer.lua:MyItemUsageThink:castItemMoRenDesire", nil) end) end
			return
		end
	end

	if ( item_ghost~=nil and item_ghost:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemGhost") end; castItemGhostDesire, castItemGhostTarget = ConsiderItemGhost(item_ghost); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dark_seer.lua:MyItemUsageThink:castItemGhostDesire", "ConsiderItemGhost") end
		if ( castItemGhostDesire > 0 )
		then
			--print("stun luanch")
			if not UseRescueItem(npcBot,item_ghost,castItemGhostTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_ghost, "ability_item_usage_dark_seer.lua:MyItemUsageThink:57", "Action_UseAbilityOnEntity", castItemGhostTarget, "ability_item_usage_dark_seer.lua:MyItemUsageThink:castItemGhostDesire", nil) end) end
			return true
		end
	end

	if ( item_shield~=nil and item_shield:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemShield") end; castItemShieldDesire = ConsiderItemShield(item_shield); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dark_seer.lua:MyItemUsageThink:castItemShieldDesire", "ConsiderItemShield") end
		if ( castItemShieldDesire > 0 )
		then
			npcBot:Action_UseAbility( item_shield ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_shield, "ability_item_usage_dark_seer.lua:MyItemUsageThink:67", "Action_UseAbility", nil, "ability_item_usage_dark_seer.lua:MyItemUsageThink:castItemShieldDesire", nil) end) end
			return
		end
	end

	if ( item_weijin~=nil and item_weijin:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemWeiJin") end; castItemWeijinDesire = ConsiderItemWeiJin(item_weijin); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dark_seer.lua:MyItemUsageThink:castItemWeijinDesire", "ConsiderItemWeiJin") end
		if ( castItemWeijinDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_weijin ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_weijin, "ability_item_usage_dark_seer.lua:MyItemUsageThink:79", "Action_UseAbility", nil, "ability_item_usage_dark_seer.lua:MyItemUsageThink:castItemWeijinDesire", nil) end) end
			return
		end
	end

end

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	local npcBot = GetBot()
	ability01 = npcBot:GetAbilityByName( "ability_thdots_byakuren01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_byakuren02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_byakuren03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_byakuren05" )

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	-- gank 先手锁定任务目标，避免物品或三技能分支抢先消耗控制技能。
	local initiation = RoamInitiation.GetIntent(npcBot)
	if initiation ~= nil then
		local target = initiation.target
		local castRange = initiation.castRange or (ability01 ~= nil and ability01:GetCastRange() or 0)
		if initiation.abilityName == "ability_thdots_byakuren01"
			and initiation.castMode == 'entity'
			and initiation.status == 'pending'
			and ability01 ~= nil
			and ability01:IsFullyCastable()
			and target ~= nil
			and CanCastAbilityOnTarget(target)
			and GetUnitToUnitDistance(npcBot, target) <= castRange
		then
			npcBot:Action_UseAbilityOnEntity(ability01, target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_dark_seer.lua:AbilityUsageThink:113", "Action_UseAbilityOnEntity", target, nil, nil) end) end
			RoamInitiation.MarkIssued(npcBot, ability01:GetName(), target)
			return
		end
		if RoamInitiation.ShouldHoldGenericAction(npcBot) then return end
	end

	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityByakuren03") end; cast03Desire, cast03Target = ConsiderAbilityByakuren03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dark_seer.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityByakuren03") end
	if ( cast03Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability03 , cast03Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_dark_seer.lua:AbilityUsageThink:126", "Action_UseAbilityOnEntity", cast03Target, "ability_item_usage_dark_seer.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityByakuren04") end; cast04Desire, cast04Target = ConsiderAbilityByakuren04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dark_seer.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityByakuren04") end

	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability04 , cast04Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_dark_seer.lua:AbilityUsageThink:137", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_dark_seer.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityByakuren01") end; cast01Desire, cast01Target = ConsiderAbilityByakuren01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dark_seer.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityByakuren01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability01 , cast01Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_dark_seer.lua:AbilityUsageThink:144", "Action_UseAbilityOnEntity", cast01Target, "ability_item_usage_dark_seer.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityByakuren02") end; cast02Desire, cast02Target = ConsiderAbilityByakuren02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dark_seer.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityByakuren02") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability02 , cast02Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_dark_seer.lua:AbilityUsageThink:151", "Action_UseAbilityOnEntity", cast02Target, "ability_item_usage_dark_seer.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastAbilityOnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityByakuren01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren01", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren01:172") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- Get some of its values
	local nCastRange = ability01:GetCastRange()

	-- Fighting or Retreating 
	if ( IsRetreating(npcBot, 'ability_thdots_byakuren01') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		-- Use ability before being catched ( Near By has enemy heros )
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastAbilityOnTarget(npcEnemy) and not IsPossibleIllusion(npcEnemy)
			and (#tableNearbyEnemyHeroes > 1 or ShouldChainByakuren01(npcBot, ability01, npcEnemy)) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren01", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren01:188") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren01", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren01:193") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityByakuren02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( npcBot:GetMana() < npcBot:GetMaxMana()*0.5 or not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren02", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren02:205") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- Get some of its values
	local nCastRange = ability02:GetCastRange()

	-- Fighting or Retreating 
	if ( IsRetreating(npcBot, 'ability_thdots_byakuren02') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		-- Use ability before being catched ( Near By has enemy heros )
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil and not IsPossibleIllusion(npcEnemy) ) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren02", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren02:220") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren02", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren02:225") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityByakuren03()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren03", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren03:237") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- Get some of its values
	local nCastRange = ability03:GetCastRange()
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 500, true, BOT_MODE_NONE )
	if #tableNearbyEnemyHeroes > 0 then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren03", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren03:243") end; return BOT_ACTION_DESIRE_NONE, nil end
		
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, false, BOT_MODE_NONE )
	for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
	do
		if ( npcFriend ~= nil and 
			IsRetreating(npcFriend, 'ability_thdots_byakuren03') and
			GetUnitToUnitDistanceSqr(npcBot, npcFriend) > 400*400 and
			not npcFriend:WasRecentlyDamagedByAnyHero( 5.0 ) ) 
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren03", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren03:253") end; return BOT_ACTION_DESIRE_MODERATE, npcFriend
		end
	end
	
	local tableNearbyEnemyHeroes2 = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( IsTeleporting(npcEnemy) or IsMagicBlocking(npcEnemy) ) 
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren03", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren03:262") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
		end
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren03", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren03:266") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityByakuren04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren04", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren04:278") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- Get some of its values
	local nCastRange = ability04:GetCastRange()

	-- Fighting or Retreating 
	if ( IsRetreating(npcBot, 'ability_thdots_byakuren05') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		-- Use ability before being catched ( Near By has enemy heros )
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil and not IsPossibleIllusion(npcEnemy) ) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren04", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren04:293") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityByakuren04", "ability_item_usage_dark_seer.lua:ConsiderAbilityByakuren04:298") end; return BOT_ACTION_DESIRE_NONE, nil
end
