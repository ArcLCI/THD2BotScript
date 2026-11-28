local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local CombatPower = require(GetScriptDirectory()..'/THDFuncLib/combat_power')

----------------------------------------------------------------------------------------------------

local cast01Desire,cast03Desire,cast04Desire = 0,0,0
local ability01,ability03,ability04,cast04Target

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_morenjingjuan = IsItemAvailable( "item_morenjingjuan" )
	local item_speed = IsItemAvailable( "item_mystia_wings" ) or
					IsItemAvailable( "item_brother_sharp" ) or
					IsItemAvailable( "item_bone_flute" )
	local item_kafziel = IsItemAvailable( "item_kafziel" )
	local item_feixiangjian = IsItemAvailable( "item_feixiangjian" )
	local item_shield = IsItemAvailable( "item_esdw" ) or IsItemAvailable( "item_trinity" )
	if ( item_morenjingjuan~=nil and item_morenjingjuan:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemRoot") end; local castItemMoRenDesire, castItemMoRenTarget = ConsiderItemRoot( item_morenjingjuan ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_elder_titan.lua:MyItemUsageThink:castItemMoRenDesire", "ConsiderItemRoot") end
		if ( castItemMoRenDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_morenjingjuan, castItemMoRenTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_morenjingjuan, "ability_item_usage_elder_titan.lua:MyItemUsageThink:31", "Action_UseAbilityOnEntity", castItemMoRenTarget, "ability_item_usage_elder_titan.lua:MyItemUsageThink:castItemMoRenDesire", nil) end) end
			return
		end
	end
	if ( item_shield~=nil and item_shield:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemShield") end; local castItemShieldDesire = ConsiderItemShield(item_shield); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_elder_titan.lua:MyItemUsageThink:castItemShieldDesire", "ConsiderItemShield") end
		if ( castItemShieldDesire > 0 )
		then
			npcBot:Action_UseAbility( item_shield ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_shield, "ability_item_usage_elder_titan.lua:MyItemUsageThink:40", "Action_UseAbility", nil, "ability_item_usage_elder_titan.lua:MyItemUsageThink:castItemShieldDesire", nil) end) end
			return
		end
	end
	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; local castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_elder_titan.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_elder_titan.lua:MyItemUsageThink:49", "Action_UseAbility", nil, "ability_item_usage_elder_titan.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
			return
		end
	end
	if ( item_feixiangjian~=nil and item_feixiangjian:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemFeiXiangJian") end; local castItemFeiXiangJianDesire, castItemFeiXiangJianTarget = ConsiderItemFeiXiangJian( item_feixiangjian ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_elder_titan.lua:MyItemUsageThink:castItemFeiXiangJianDesire", "ConsiderItemFeiXiangJian") end
		if ( castItemFeiXiangJianDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_feixiangjian, castItemFeiXiangJianTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_feixiangjian, "ability_item_usage_elder_titan.lua:MyItemUsageThink:58", "Action_UseAbilityOnEntity", castItemFeiXiangJianTarget, "ability_item_usage_elder_titan.lua:MyItemUsageThink:castItemFeiXiangJianDesire", nil) end) end
			return
		end
	end
	if ( item_kafziel~=nil and item_kafziel:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemKafziel") end; local castItemKafzielDesire, castItemKafzielTarget = ConsiderItemKafziel( item_kafziel ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_elder_titan.lua:MyItemUsageThink:castItemKafzielDesire", "ConsiderItemKafziel") end
		if ( castItemKafzielDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_kafziel, castItemKafzielTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_kafziel, "ability_item_usage_elder_titan.lua:MyItemUsageThink:67", "Action_UseAbilityOnEntity", castItemKafzielTarget, "ability_item_usage_elder_titan.lua:MyItemUsageThink:castItemKafzielDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_komachi01" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_komachi03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_komachi04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityKomachi01") end; cast01Desire = ConsiderAbilityKomachi01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_elder_titan.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityKomachi01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbility( ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_elder_titan.lua:AbilityUsageThink:96", "Action_UseAbility", nil, "ability_item_usage_elder_titan.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityKomachi03") end; cast03Desire = ConsiderAbilityKomachi03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_elder_titan.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityKomachi03") end
	if ( cast03Desire > 0 )
	then
		npcBot:Action_UseAbility( ability03); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_elder_titan.lua:AbilityUsageThink:103", "Action_UseAbility", nil, "ability_item_usage_elder_titan.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityKomachi04") end; cast04Desire, cast04Target = ConsiderAbilityKomachi04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_elder_titan.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityKomachi04") end
	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbilityOnEntity( ability04, cast04Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_elder_titan.lua:AbilityUsageThink:110", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_elder_titan.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastKomachi01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastKomachi03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastKomachi04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityKomachi01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi01", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi01:137") end; return BOT_ACTION_DESIRE_NONE
	end

	local nCastRange = 300
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if (npcBot:HasModifier("modifier_item_morenjingjuan_buff") and
				npcEnemy:HasModifier("modifier_item_morenjingjuan_antiblink") and
				GetUnitToUnitDistance( npcBot, npcEnemy ) < npcBot:GetAttackRange())
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi01", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi01:150") end; return BOT_ACTION_DESIRE_NONE
			end
			if (npcBot:IsFacingLocation( npcEnemy:GetLocation(), 90 ) and CanCastKomachi01OnTarget(npcEnemy) and not IsPossibleIllusion( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi01", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi01:154") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end
	--撤退
	if ( IsRetreating(npcBot, 'ability_thdots_komachi01') and
		npcBot:GetHealth() < npcBot:GetMaxHealth() * 0.3 and
		npcBot:IsFacingLocation(GetShopLocation(npcBot:GetTeam(),SHOP_HOME), 90))
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi01", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi01:163") end; return BOT_ACTION_DESIRE_HIGH
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi01", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi01:165") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityKomachi03()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi03", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi03:177") end; return BOT_ACTION_DESIRE_NONE
	end

	--local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1600, true, BOT_MODE_NONE )
	for _,npcEnemy in pairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES))
	do
		if ( npcEnemy~=nil )
		then
		local defense = CombatPower.GetDefenseSnapshot(npcEnemy)
		if ( defense ~= nil and CanCastKomachi03OnTarget(npcEnemy) and not IsPossibleIllusion( npcEnemy ))
		then
		local soul_index = npcEnemy:GetModifierByName("modifier_thdots_komachi_03_soul")
		if (soul_index ~= nil)
		then
			local soul_num = npcEnemy:GetModifierStackCount(soul_index)
			local soul_time = npcEnemy:GetModifierRemainingDuration(soul_index)
			local damage = (10 + defense.maxHealth*0.01)*(ability03:GetLevel()+1)*soul_num
			local kill_coef = 0
			-- 斩杀
			if (npcEnemy:HasModifier("modifier_thdots_komachi_04_debuff"))
			then
				if (npcBot:GetLevel() >= 25) then
				kill_coef = 0.4
				else
				kill_coef = 0.25
				end
			end
			local incomingDamage = CombatPower.EstimateIncomingDamageFromSnapshot(
				defense,
				damage,
				DAMAGE_TYPE_MAGICAL
			)
			if (incomingDamage ~= nil and incomingDamage > defense.health-defense.maxHealth*kill_coef)
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi03", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi03:211") end; return BOT_ACTION_DESIRE_HIGH
			end
			-- 打伤害
			if ( soul_time > 0.1 and soul_time <= 1.0 )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi03", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi03:216") end; return BOT_ACTION_DESIRE_MODERATE
			end
			if ( soul_num == 12 )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi03", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi03:220") end; return BOT_ACTION_DESIRE_MODERATE
			end
			if (IsRetreating(npcBot, 'ability_thdots_komachi03') and
				npcBot:GetHealth() < npcBot:GetMaxHealth()*0.3) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi03", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi03:224") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
		end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi03", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi03:230") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityKomachi04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi04", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi04:242") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local nCastRange = ability04:GetCastRange()
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
		local max_hr = 0
		local target_cache = nil
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if (CanCastKomachi04OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
			then
				if (npcEnemy:GetHealthRegen() >= max_hr) then target_cache = npcEnemy end
				if (npcEnemy:GetUnitName() == "npc_dota_hero_drow_ranger" or
					npcEnemy:GetUnitName() == "npc_dota_hero_warlock" or
					npcEnemy:GetUnitName() == "npc_dota_hero_dark_seer" or
					npcEnemy:GetUnitName() == "npc_dota_hero_naga_siren" )
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi04", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi04:261") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
				end
			end
		end
		if (target_cache ~= nil)
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi04", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi04:267") end; return BOT_ACTION_DESIRE_HIGH, target_cache
		end
	end
	local kill_coef = 0.25
	if (npcBot:GetLevel() >= 25) then kill_coef = 0.4 end
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if (CanCastKomachi04OnTarget( npcEnemy ) and npcEnemy:GetHealth() < npcEnemy:GetMaxHealth()*kill_coef and not IsPossibleIllusion( npcEnemy ))
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi04", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi04:277") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKomachi04", "ability_item_usage_elder_titan.lua:ConsiderAbilityKomachi04:280") end; return BOT_ACTION_DESIRE_NONE, nil
end

