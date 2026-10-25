local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

local cast01Desire = 0
local cast02Desire = 0
local cast03Desire = 0
local cast04Desire = 0

local ability01,ability02,ability04,cast01Target

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_king = IsItemAvailable( "item_horse_king")
	local item_dragon_star = IsItemAvailable( "item_dragon_star" )
	local item_speed = IsItemAvailable( "item_mystia_wings" ) or IsItemAvailable( "item_brother_sharp" )
	local item_teeth = IsItemAvailable( "item_teeth" )

	local item_stun = IsItemAvailable( "item_yuetufensuijvren" )
	if item_stun == nil then
		item_stun = IsItemAvailable( "item_pocket_watch" )
	end

	if (item_dragon_star~=nil and item_dragon_star:IsFullyCastable()) then
		local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, 450, false, BOT_MODE_NONE )
        if (npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH and #tableNearbyFriendlyHeroes > 0) or IsSeriouslyRetreating(npcBot) then
            npcBot:Action_UseAbility(item_dragon_star); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_dragon_star, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:34", "Action_UseAbility", nil, nil, nil) end) end
            return
        end
	end

	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; local castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:44", "Action_UseAbility", nil, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
			return
		end
	end

	if (item_teeth~=nil and item_teeth:IsFullyCastable()) then
		if not ability01:IsFullyCastable()
		and not ability04:IsFullyCastable()
		and (npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH) then
			npcBot:Action_UseAbility( item_teeth ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_teeth, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:53", "Action_UseAbility", nil, nil, nil) end) end
			return
		end
	end

	if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; local castItemHorseGreenDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:castItemHorseGreenDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseGreenDesire > 0 )
		then
			npcBot:Action_UseAbility(item_horse_red); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:63", "Action_UseAbility", nil, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:castItemHorseGreenDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; local castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:73", "Action_UseAbility", nil, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
			return
		end
	end

	if ( item_stun~=nil and item_stun:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; local castItemStunDesire, castItemStunTarget = ConsiderItemStun(item_stun); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_stun, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stun, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:85", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_phantom_lancer.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end
end

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	MyItemUsageThink()
	if ConsiderNeutralItems() then return end


	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdots_reisen_2_01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_reisen_2_02" )
	-- ability04 = npcBot:GetAbilityByName( "ability_thdots_reisen_2_04" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_reisen_2_ultimate" )

	-- Consider using each ability

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityReisen_2_01") end; cast01Desire, cast01Target = ConsiderAbilityReisen_2_01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_phantom_lancer.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityReisen_2_01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbilityOnEntity( ability01 , cast01Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_phantom_lancer.lua:AbilityUsageThink:114", "Action_UseAbilityOnEntity", cast01Target, "ability_item_usage_phantom_lancer.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityReisen_2_02") end; cast02Desire = ConsiderAbilityReisen_2_02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_phantom_lancer.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityReisen_2_02") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbility( ability02 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_phantom_lancer.lua:AbilityUsageThink:121", "Action_UseAbility", nil, "ability_item_usage_phantom_lancer.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityReisen_2_04") end; cast04Desire = ConsiderAbilityReisen_2_04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_phantom_lancer.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityReisen_2_04") end
	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbility( ability04 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_phantom_lancer.lua:AbilityUsageThink:128", "Action_UseAbility", nil, "ability_item_usage_phantom_lancer.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastReisen_2_01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, true)
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityReisen_2_01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() or IsYugi04NoDisplacementActive(npcBot) )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_01", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_01:149") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local nCastRange = ability01:GetCastRange() + 50

	if ( ((npcBot:GetActiveMode() == BOT_MODE_ATTACK and IsEnemyHeroCandidate(npcBot:GetTarget(), npcBot)) or
			IsRetreating(npcBot, 'ability_thdots_reisen_2_01') )
			and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH ) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_01", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_01:157") end; return BOT_ACTION_DESIRE_HIGH, npcBot
	end

	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	if #tableNearbyFriendlyHeroes > 0 then
		for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
		do
			if ( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5
				or npcFriend:WasRecentlyDamagedByAnyHero( 1.0 )
				or IsUnderAttack( npcFriend,true)
				) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_01", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_01:168") end; return BOT_ACTION_DESIRE_HIGH, npcBot
			end
		end
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:GetTarget() == npcEnemy and not IsPossibleIllusion( npcEnemy ))
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_01", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_01:178") end; return BOT_ACTION_DESIRE_HIGH, npcBot
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_01", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_01:181") end; return BOT_ACTION_DESIRE_NONE, nil
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityReisen_2_02()

	local npcBot = GetBot()
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 800 , true, BOT_MODE_NONE )
	local tableNearby600EnemyHeroes = CachedGetNearbyHeroes( npcBot, 600 , true, BOT_MODE_NONE )

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_02", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_02:194") end; return BOT_ACTION_DESIRE_NONE
	end
	-- 没盾
	if not npcBot:HasModifier( "modifier_ability_thdots_reisen2_02_buff_damageReduction" ) then
		-- 20%血以下
		if npcBot:GetHealth() < npcBot:GetMaxHealth()*0.2 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_02", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_02:200") end; return BOT_ACTION_DESIRE_HIGH
		end
		-- 50%血以下 或 被眩晕 且周围有人
		if npcBot:GetHealth() < npcBot:GetMaxHealth()*0.5 or GetModifiersTimeLeft(npcBot, ModifierNamesStun) > 0.5 then
			if #tableNearbyEnemyHeroes > 0 then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_02", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_02:205") end; return BOT_ACTION_DESIRE_HIGH
			end
		end

		if #tableNearby600EnemyHeroes > 2
		and npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_02", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_02:211") end; return BOT_ACTION_DESIRE_HIGH
		end
	else
	-- 有盾
		-- 50%血以下 且 被眩晕 且 周围有人
		if npcBot:GetHealth() < npcBot:GetMaxHealth()*0.5 and GetModifiersTimeLeft(npcBot, ModifierNamesStun) > 0.5 then
			if #tableNearbyEnemyHeroes > 0 then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_02", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_02:218") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_02", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_02:222") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------
function ConsiderAbilityReisen_2_04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_04", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_04:233") end; return BOT_ACTION_DESIRE_NONE
	end

	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 400 , true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_reisen_2_ultimate') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		if #tableNearbyEnemyHeroes > 1 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_04", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_04:240") end; return BOT_ACTION_DESIRE_HIGH
		else
			for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
			do
				if (GetCapability(npcEnemy) > GetCapability(npcBot) or npcBot:GetHealth() < npcEnemy:GetHealth()) and CanCastReisen_2_01OnTarget(npcEnemy) then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_04", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_04:245") end; return BOT_ACTION_DESIRE_HIGH
				end
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReisen_2_04", "ability_item_usage_phantom_lancer.lua:ConsiderAbilityReisen_2_04:250") end; return BOT_ACTION_DESIRE_NONE
end
