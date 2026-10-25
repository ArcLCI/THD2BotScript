local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0
castExDesire = 0


local function ShouldChainMystia01(bot, ability, target)
	-- 只筛普通接控候选；紧急用途、击杀和英雄自己的组合入口不等待。
	if IsRetreating(bot, ability:GetName()) or target:IsChanneling() or IsTeleporting(target) then return true end
	local damage = ability:GetSpecialValueInt('damage') + bot:GetAttributeValue(ATTRIBUTE_AGILITY) * ability:GetSpecialValueFloat('agility_bonus')
	if damage > 0 and J.CanKillTarget(target, damage * (1 + bot:GetSpellAmp()), DAMAGE_TYPE_MAGICAL) then return true end
	return Control.Evaluate(target, { dimension = 'casting',
		impactDelay = ability:GetCastPoint(),
	}).decision == 'ALLOW'
end

function MyItemUsageThink()
	
	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end
	
	local item_frock = IsItemAvailable( "item_frock" )
	local item_root = IsItemAvailable( "item_tentacle" ) or IsItemAvailable( "item_morenjingjuan" )
	local item_feixiangjian = IsItemAvailable( "item_feixiangjian" )
	local item_speed = IsItemAvailable( "item_mystia_wings" ) or
					IsItemAvailable( "item_brother_sharp" ) or
					IsItemAvailable( "item_bone_flute" )
	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_green = IsItemAvailable( "item_horse_green" )
	local item_horse_blue = IsItemAvailable( "item_horse_blue" )
	local item_horse_king = IsItemAvailable( "item_horse_king")
	if ( item_root~=nil and item_root:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemRoot") end; castItemRootDesire, castItemRootTarget = ConsiderItemRoot( item_root ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemRootDesire", "ConsiderItemRoot") end
		if ( castItemRootDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnEntity( item_root, castItemRootTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_root, "ability_item_usage_night_stalker.lua:MyItemUsageThink:48", "Action_UseAbilityOnEntity", castItemRootTarget, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemRootDesire", nil) end) end
			return
		end
	end
	
	if ( item_feixiangjian~=nil and item_feixiangjian:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemFeiXiangJian") end; castItemFeiXiangJianDesire, castItemFeiXiangJianTarget = ConsiderItemFeiXiangJian( item_feixiangjian ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemFeiXiangJianDesire", "ConsiderItemFeiXiangJian") end
		if ( castItemFeiXiangJianDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnEntity( item_feixiangjian, castItemFeiXiangJianTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_feixiangjian, "ability_item_usage_night_stalker.lua:MyItemUsageThink:58", "Action_UseAbilityOnEntity", castItemFeiXiangJianTarget, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemFeiXiangJianDesire", nil) end) end
			return
		end
	end
	if ( item_frock~=nil and item_frock:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemDuQun") end; castItemDuQunDesire = ConsiderItemDuQun(item_frock); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemDuQunDesire", "ConsiderItemDuQun") end
		if ( castItemDuQunDesire > 0 ) 
		then
			npcBot:Action_UseAbility(item_frock); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_frock, "ability_item_usage_night_stalker.lua:MyItemUsageThink:67", "Action_UseAbility", nil, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemDuQunDesire", nil) end) end
			return
		end
	end
	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_night_stalker.lua:MyItemUsageThink:76", "Action_UseAbility", nil, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
			return
		end
	end
	if ( item_horse_green~=nil and item_horse_green:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseGreen") end; castItemHorseGreenDesire = ConsiderItemHorseGreen(item_horse_green); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemHorseGreenDesire", "ConsiderItemHorseGreen") end
		if ( castItemHorseGreenDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_green ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_green, "ability_item_usage_night_stalker.lua:MyItemUsageThink:85", "Action_UseAbility", nil, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemHorseGreenDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_night_stalker.lua:MyItemUsageThink:95", "Action_UseAbility", nil, "ability_item_usage_night_stalker.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_mystia01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_mystia02" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_mystia04" )
	abilityEx = npcBot:GetAbilityByName( "ability_thdots_mystiaex" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMystia01") end; cast01Desire = ConsiderAbilityMystia01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_night_stalker.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityMystia01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_night_stalker.lua:AbilityUsageThink:125", "Action_UseAbility", nil, "ability_item_usage_night_stalker.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMystia02") end; cast02Desire = ConsiderAbilityMystia02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_night_stalker.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityMystia02") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_night_stalker.lua:AbilityUsageThink:132", "Action_UseAbility", nil, "ability_item_usage_night_stalker.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMystia04") end; cast04Desire = ConsiderAbilityMystia04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_night_stalker.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityMystia04") end
	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability04); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_night_stalker.lua:AbilityUsageThink:139", "Action_UseAbility", nil, "ability_item_usage_night_stalker.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMystiaEx") end; castExDesire = ConsiderAbilityMystiaEx(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_night_stalker.lua:AbilityUsageThink:castExDesire", "ConsiderAbilityMystiaEx") end
	
	if ( castExDesire > 0 ) 
	then
		npcBot:Action_UseAbility( abilityEx); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityEx, "ability_item_usage_night_stalker.lua:AbilityUsageThink:147", "Action_UseAbility", nil, "ability_item_usage_night_stalker.lua:AbilityUsageThink:castExDesire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastMystia01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastMystia02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false, { allowMagicImmune = true })
end

function CanCastMystia04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastMystiaExOnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityMystia01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystia01", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystia01:179") end; return BOT_ACTION_DESIRE_NONE
	end
	
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 550, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastMystia01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )
			and ShouldChainMystia01(npcBot, ability01, npcEnemy))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystia01", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystia01:188") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
		
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystia01", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystia01:192") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityMystia02()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystia02", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystia02:204") end; return BOT_ACTION_DESIRE_NONE
	end
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1000, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastMystia02OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystia02", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystia02:211") end; return BOT_ACTION_DESIRE_HIGH
			end
		end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystia02", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystia02:215") end; return BOT_ACTION_DESIRE_NONE
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityMystia04()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystia04", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystia04:228") end; return BOT_ACTION_DESIRE_NONE
	end
	
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 750, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastMystia04OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ) and
				(IsRetreating(npcBot, 'ability_thdots_mystia04') or
				(npcBot:GetActiveMode() == BOT_MODE_ATTACK and #tableNearbyEnemyHeroes>1))) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystia04", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystia04:238") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
		
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystia04", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystia04:242") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityMystiaEx()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not abilityEx:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystiaEx", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystiaEx:254") end; return BOT_ACTION_DESIRE_NONE
	end
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 800, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_thdots_mystiaex') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( IsRetreating(npcBot, 'ability_thdots_mystiaex') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystiaEx", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystiaEx:261") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMystiaEx", "ability_item_usage_night_stalker.lua:ConsiderAbilityMystiaEx:264") end; return BOT_ACTION_DESIRE_NONE
end

