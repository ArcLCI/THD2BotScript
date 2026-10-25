local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0


function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_rocket = IsItemAvailable( "item_rocket" ) or
					IsItemAvailable( "item_rocket_2" ) or
					IsItemAvailable( "item_rocket_3" ) or
					IsItemAvailable( "item_rocket_4" ) or
					IsItemAvailable( "item_rocket_5" )

	local item_moon_bow  = IsItemAvailable( "item_moon_bow" )
	local item_root = IsItemAvailable( "item_tentacle" )
	local item_morenjingjuan = IsItemAvailable( "item_morenjingjuan" )

	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_king = IsItemAvailable( "item_horse_king")

	local item_yukkuri_stick = IsItemAvailable( "item_yukkuri_stick" )

	if ( item_rocket~=nil and item_rocket:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; local castItemStunDesire, castItemStunTarget = ConsiderItemStun( item_rocket ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_rocket, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_rocket, "ability_item_usage_dazzle.lua:MyItemUsageThink:41", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end
	if ( item_root~=nil and item_root:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemRoot") end; local castItemRootDesire, castItemRootTarget = ConsiderItemRoot( item_root ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemRootDesire", "ConsiderItemRoot") end
		if ( castItemRootDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_root, castItemRootTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_root, "ability_item_usage_dazzle.lua:MyItemUsageThink:50", "Action_UseAbilityOnEntity", castItemRootTarget, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemRootDesire", nil) end) end
			return
		end
	end
	if ( item_morenjingjuan~=nil and item_morenjingjuan:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemRoot") end; local castItemMoRenDesire, castItemMoRenTarget = ConsiderItemRoot( item_morenjingjuan ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemMoRenDesire", "ConsiderItemRoot") end
		if ( castItemMoRenDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_morenjingjuan, castItemMoRenTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_morenjingjuan, "ability_item_usage_dazzle.lua:MyItemUsageThink:59", "Action_UseAbilityOnEntity", castItemMoRenTarget, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemMoRenDesire", nil) end) end
			return
		end
	end
	if ( item_moon_bow~=nil and item_moon_bow:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemMoonBow") end; local castItemMoonBowDesire, castItemMoonBowTarget = ConsiderItemMoonBow( item_moon_bow ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemMoonBowDesire", "ConsiderItemMoonBow") end
		if ( castItemMoonBowDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_moon_bow, castItemMoonBowTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_moon_bow, "ability_item_usage_dazzle.lua:MyItemUsageThink:68", "Action_UseAbilityOnLocation", castItemMoonBowTarget, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemMoonBowDesire", nil) end) end
			return
		end
	end
	if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; local castItemHorseRedDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemHorseRedDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseRedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_red ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_dazzle.lua:MyItemUsageThink:77", "Action_UseAbility", nil, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemHorseRedDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; local castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_dazzle.lua:MyItemUsageThink:87", "Action_UseAbility", nil, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
			return
		end
	end
	
	if ( item_yukkuri_stick~=nil and item_yukkuri_stick:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemYukkuriStick") end; local castItemYukkuriStickDesire, castItemYukkuriStickTarget = ConsiderItemYukkuriStick( item_yukkuri_stick ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemYukkuriStickDesire", "ConsiderItemYukkuriStick") end
		if ( castItemYukkuriStickDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_yukkuri_stick, castItemYukkuriStickTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_yukkuri_stick, "ability_item_usage_dazzle.lua:MyItemUsageThink:97", "Action_UseAbilityOnEntity", castItemYukkuriStickTarget, "ability_item_usage_dazzle.lua:MyItemUsageThink:castItemYukkuriStickDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_lunasa01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_lunasa02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_lunasa03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_lunasa04" )
	abilityWbc = npcBot:GetAbilityByName("ability_thdots_lunasa_wanbaochui")

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLunasa01") end; cast01Desire, cast01Location = ConsiderAbilityLunasa01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dazzle.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityLunasa01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability01 , cast01Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_dazzle.lua:AbilityUsageThink:128", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_dazzle.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLunasa04") end; cast04Desire, cast04Target = ConsiderAbilityLunasa04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dazzle.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityLunasa04") end
	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbilityOnEntity( ability04, cast04Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_dazzle.lua:AbilityUsageThink:135", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_dazzle.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLunasaWbc") end; castWbcDesire = ConsiderAbilityLunasaWbc(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dazzle.lua:AbilityUsageThink:castWbcDesire", "ConsiderAbilityLunasaWbc") end
	if ( castWbcDesire > 0 )
	then
		npcBot:Action_UseAbility( abilityWbc ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityWbc, "ability_item_usage_dazzle.lua:AbilityUsageThink:141", "Action_UseAbility", nil, "ability_item_usage_dazzle.lua:AbilityUsageThink:castWbcDesire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastLunasa01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastLunasa04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityLunasa01()

	local npcBot = GetBot()
	local nCastRange = ability01:GetCastRange()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasa01", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasa01:166") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	if ( npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_BOT or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_BOT )
	then
		local tableNearbylanecreeps = npcBot:GetNearbyLaneCreeps(900,true)
		if tableNearbylanecreeps ~= nil and #tableNearbylanecreeps >= 2
        then
            if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasa01", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasa01:179") end; return BOT_ACTION_DESIRE_HIGH, GetCenterOfUnits(tableNearbylanecreeps)
        end
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( CanCastLunasa01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasa01", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasa01:188") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasa01", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasa01:192") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityLunasa04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasa04", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasa04:204") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local nCastRange = ability04:GetCastRange()
	-- 只用首次命中的伤害判断击杀，不把沉默结束后的第二次伤害当成立即斩杀。
	local damage = (ability04:GetAbilityDamage()
		+ npcBot:GetAttributeValue(ATTRIBUTE_INTELLECT) * ability04:GetSpecialValueFloat('int_bonus'))
		* (1 + npcBot:GetSpellAmp())

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastLunasa04OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )
			and (J.IsRetreating(npcBot) or npcEnemy:IsChanneling() or IsTeleporting(npcEnemy)
				or J.CanKillTarget(npcEnemy, damage, DAMAGE_TYPE_MAGICAL)
				or Control.Evaluate(npcEnemy, {
					ability = ability04, dimension = 'casting', impactDelay = ability04:GetCastPoint(),
				}).decision == 'ALLOW'))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasa04", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasa04:223") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
			end
		end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasa04", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasa04:227") end; return BOT_ACTION_DESIRE_NONE, nil
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityLunasaWbc()
	local npcBot = GetBot()

	if ( (not abilityWbc:IsFullyCastable()) or abilityWbc:IsHidden())
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasaWbc", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasaWbc:236") end; return BOT_ACTION_DESIRE_NONE
	end

	if npcBot:GetHealth()/npcBot:GetMaxHealth() > 0.4 and
		npcBot:GetActiveMode() == BOT_MODE_ATTACK and
	 	not npcBot:HasModifier("modifier_fountain_aura_buff") then
		if npcBot:HasModifier("modifier_ability_thdots_lunasa_wanbaochui") then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasaWbc", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasaWbc:243") end; return BOT_ACTION_DESIRE_NONE
		end
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasaWbc", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasaWbc:245") end; return BOT_ACTION_DESIRE_MODERATE
	end
	if npcBot:HasModifier("modifier_ability_thdots_lunasa_wanbaochui") then
		if npcBot:GetHealth()/npcBot:GetMaxHealth() <= 0.25 or
		not npcBot:GetActiveMode() == BOT_MODE_ATTACK or
		npcBot:HasModifier("modifier_fountain_aura_buff") then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasaWbc", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasaWbc:251") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLunasaWbc", "ability_item_usage_dazzle.lua:ConsiderAbilityLunasaWbc:255") end; return BOT_ACTION_DESIRE_NONE
end
