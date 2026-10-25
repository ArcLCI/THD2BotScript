local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

local cast02Desire, cast03Desire, cast04Desire = 0, 0, 0
local ability02, ability03, ability04

local tmp = 0

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_jump = IsItemAvailable( "item_wanmeitiaoyuezhuangzhi" )
	local item_speed = IsItemAvailable( "item_mystia_wings" ) or
					IsItemAvailable( "item_brother_sharp" ) or
					IsItemAvailable( "item_bone_flute" )

	local item_stun = IsItemAvailable( "item_yuetufensuijvren" )
	if item_stun == nil then
		item_stun = IsItemAvailable( "item_pocket_watch" )
	end

	if ( item_jump~=nil and item_jump:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemJump") end; local castItemJumpDesire, castItemJumpTarget = ConsiderItemJump( item_jump ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_meepo.lua:MyItemUsageThink:castItemJumpDesire", "ConsiderItemJump") end
		if ( castItemJumpDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_jump, castItemJumpTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_jump, "ability_item_usage_meepo.lua:MyItemUsageThink:33", "Action_UseAbilityOnLocation", castItemJumpTarget, "ability_item_usage_meepo.lua:MyItemUsageThink:castItemJumpDesire", nil) end) end
			return
		end
	end

	if ( item_stun~=nil and item_stun:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; local castItemStunDesire, castItemStunTarget = ConsiderItemStun(item_stun); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_meepo.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_stun, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stun, "ability_item_usage_meepo.lua:MyItemUsageThink:45", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_meepo.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end

	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; local castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_meepo.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_meepo.lua:MyItemUsageThink:55", "Action_UseAbility", nil, "ability_item_usage_meepo.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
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

	ability02 = npcBot:GetAbilityByName( "ability_thdots_Jyoon_2" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_Jyoon_3" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_Jyoon_4" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityJyoon02") end; cast02Desire, cast02Location = ConsiderAbilityJyoon02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_meepo.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityJyoon02") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability02, cast02Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_meepo.lua:AbilityUsageThink:84", "Action_UseAbilityOnLocation", cast02Location, "ability_item_usage_meepo.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityJyoon03") end; cast03Desire = ConsiderAbilityJyoon03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_meepo.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityJyoon03") end
	if ( cast03Desire > 0 )
	then
		npcBot:Action_UseAbility( ability03); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_meepo.lua:AbilityUsageThink:91", "Action_UseAbility", nil, "ability_item_usage_meepo.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityJyoon04") end; cast04Desire = ConsiderAbilityJyoon04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_meepo.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityJyoon04") end

	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbility( ability04); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_meepo.lua:AbilityUsageThink:99", "Action_UseAbility", nil, "ability_item_usage_meepo.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastJyoon02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end


function CanCastJyoon04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------


function ConsiderAbilityJyoon02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon02", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon02:125") end; return BOT_ACTION_DESIRE_NONE,0
	end

	local nCastRange = 700
	local nRadius = 350 + 25 * ability02:GetLevel()


	if ((npcBot:GetActiveMode() == BOT_MODE_ATTACK
		or npcBot:GetActiveMode() == BOT_MODE_GANK
		or IsRetreating(npcBot, 'ability_thdots_Jyoon_2') )
		and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH ) then
		-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
		local locationAoE = FindEnemyHeroAoELocation( npcBot, 60001, npcBot:GetLocation(), nCastRange, nRadius, 0, 0 , {filter = CanCastJyoon02OnTarget, allowIllusions = IsRetreating(npcBot, 'ability_thdots_Jyoon_2')})
		if locationAoE.count > 1 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon02", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon02:138") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + nRadius, true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:GetTarget() == npcEnemy and CanCastJyoon02OnTarget( npcEnemy ) and not IsPossibleIllusion(npcEnemy) )
		then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon02", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon02:147") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
		end

		if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) )
		then
			if ( CanCastJyoon02OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon02", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon02:154") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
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
			if ( CanCastJyoon02OnTarget( npcTarget ) and not IsPossibleIllusion(npcTarget) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon02", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon02:171") end; return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation()
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon02", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon02:176") end; return BOT_ACTION_DESIRE_NONE,0
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityJyoon03()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon03", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon03:189") end; return BOT_ACTION_DESIRE_NONE
	end

	local nRadius = 750

	-- Fighting or Retreating with hero
	if ( IsRetreating(npcBot, 'ability_thdots_Jyoon_3') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = npcBot:GetNearbyHeroes(nRadius, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil and not IsPossibleIllusion( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon03", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon03:202") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon03", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon03:206") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityJyoon04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon04", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon04:219") end; return BOT_ACTION_DESIRE_NONE
	end

	local nCastRange = 200
	if (( npcBot:GetActiveMode() == BOT_MODE_ATTACK or npcBot:GetActiveMode() == BOT_MODE_GANK) and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE )
	then
		local tableNearbyEnemyHeroes = npcBot:GetNearbyHeroes( nCastRange , true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_Jyoon_4') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		if #tableNearbyEnemyHeroes > 1 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon04", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon04:227") end; return BOT_ACTION_DESIRE_HIGH
		else
			for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
			do
				if (GetCapability(npcEnemy) > GetCapability(npcBot) or npcBot:GetHealth() < npcEnemy:GetHealth()) and not npcEnemy:IsAttackImmune() then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon04", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon04:232") end; return BOT_ACTION_DESIRE_HIGH
				end
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityJyoon04", "ability_item_usage_meepo.lua:ConsiderAbilityJyoon04:237") end; return BOT_ACTION_DESIRE_NONE
end

