local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

local cast01Desire = 0
local cast02Desire = 0
local cast03Desire = 0
local cast04Desire = 0

local ability01,ability02,ability03,ability04,
	cast01Location,cast03Target,cast03TargetLocation

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_rocket = IsItemAvailable( "item_rocket" ) or
					IsItemAvailable( "item_rocket_2" ) or
					IsItemAvailable( "item_rocket_3" ) or
					IsItemAvailable( "item_rocket_4" ) or
					IsItemAvailable( "item_rocket_5" )

	local item_root = IsItemAvailable( "item_tentacle" ) or IsItemAvailable( "item_morenjingjuan" )
	local item_slow = IsItemAvailable( "item_zaiezhizhurenxing" ) or
						IsItemAvailable( "item_jiao_shou" )

	if ( item_rocket~=nil and item_rocket:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; local castItemStunDesire, castItemStunTarget = ConsiderItemStun( item_rocket ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lina.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_rocket, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_rocket, "ability_item_usage_lina.lua:MyItemUsageThink:37", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_lina.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end


	if ( item_root~=nil and item_root:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemRoot") end; local castItemRootDesire, castItemRootTarget = ConsiderItemRoot( item_root ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lina.lua:MyItemUsageThink:castItemRootDesire", "ConsiderItemRoot") end
		if ( castItemRootDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_root, castItemRootTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_root, "ability_item_usage_lina.lua:MyItemUsageThink:48", "Action_UseAbilityOnEntity", castItemRootTarget, "ability_item_usage_lina.lua:MyItemUsageThink:castItemRootDesire", nil) end) end
			return
		end
	end

	if ( item_slow~=nil and item_slow:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSlow") end; local castItemSlowDesire, castItemSlowTarget = ConsiderItemSlow( item_slow ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lina.lua:MyItemUsageThink:castItemSlowDesire", "ConsiderItemSlow") end
		if ( castItemSlowDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_slow, castItemSlowTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_slow, "ability_item_usage_lina.lua:MyItemUsageThink:58", "Action_UseAbilityOnLocation", castItemSlowTarget, "ability_item_usage_lina.lua:MyItemUsageThink:castItemSlowDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_dota2x_reimu01" )
	ability02 = npcBot:GetAbilityByName( "ability_dota2x_reimu02" )
	ability03 = npcBot:GetAbilityByName( "ability_dota2x_reimu03" )
	ability04 = npcBot:GetAbilityByName( "ability_dota2x_reimu04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityReimu01") end; cast01Desire, cast01Location = ConsiderAbilityReimu01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lina.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityReimu01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability01, cast01Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_lina.lua:AbilityUsageThink:91", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_lina.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityReimu02") end; cast02Desire = ConsiderAbilityReimu02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lina.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityReimu02") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbility( ability02 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_lina.lua:AbilityUsageThink:98", "Action_UseAbility", nil, "ability_item_usage_lina.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if not npcBot:HasModifier("modifier_item_wanbaochui") then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityReimu03") end; cast03Desire, cast03Target = ConsiderAbilityReimu03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lina.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityReimu03") end
		if ( cast03Desire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( ability03 , cast03Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_lina.lua:AbilityUsageThink:106", "Action_UseAbilityOnEntity", cast03Target, "ability_item_usage_lina.lua:AbilityUsageThink:cast03Desire", nil) end) end
			return
		end
	else
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityReimu03") end; cast03Desire, cast03TargetLocation = ConsiderAbilityReimu03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lina.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityReimu03") end
		if ( cast03Desire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( ability03 , cast03TargetLocation); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_lina.lua:AbilityUsageThink:113", "Action_UseAbilityOnLocation", cast03TargetLocation, "ability_item_usage_lina.lua:AbilityUsageThink:cast03Desire", nil) end) end
			return
		end
	end


	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityReimu04") end; cast04Desire = ConsiderAbilityReimu04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lina.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityReimu04") end

	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbility( ability04 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_lina.lua:AbilityUsageThink:123", "Action_UseAbility", nil, "ability_item_usage_lina.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastReimu01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, true)
end


function CanCastReimu02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, true)
end


function CanCastReimu03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false, { allowMagicImmune = GetBot():HasScepter() })
end

function CanCastReimu04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityReimu01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu01", "ability_item_usage_lina.lua:ConsiderAbilityReimu01:157") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nRadius = 200
	local nCastRange = ability01:GetCastRange()
	local eta = 0.66

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange +100 , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:GetTarget() == npcEnemy and CanCastReimu01OnTarget( npcEnemy ))
		then
			local locationAoE = FindEnemyHeroAoELocation(npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius, eta, 0,
				{target = npcEnemy, filter = CanCastReimu01OnTarget})

			if ( locationAoE.count >= 2 ) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu01", "ability_item_usage_lina.lua:ConsiderAbilityReimu01:173") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
			end
			if npcEnemy:GetMovementDirectionStability() >= 0.75 then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu01", "ability_item_usage_lina.lua:ConsiderAbilityReimu01:176") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetExtrapolatedLocation(eta)
			end
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu01", "ability_item_usage_lina.lua:ConsiderAbilityReimu01:178") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
		end
	end

	if IsSeriouslyRetreating(npcBot, 'ability_dota2x_reimu01') then
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if (CanCastReimu01OnTarget(npcEnemy)) then
				if npcEnemy:GetMovementDirectionStability() >= 0.75 then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu01", "ability_item_usage_lina.lua:ConsiderAbilityReimu01:187") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetExtrapolatedLocation(eta)
				end
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu01", "ability_item_usage_lina.lua:ConsiderAbilityReimu01:189") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end
	end
	if ( npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_BOT or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_BOT )
	then
		local tableNearbylanecreeps = npcBot:GetNearbyLaneCreeps(750,true)
		if tableNearbylanecreeps ~= nil and #tableNearbylanecreeps >= 3
        then
            if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu01", "ability_item_usage_lina.lua:ConsiderAbilityReimu01:203") end; return BOT_ACTION_DESIRE_HIGH, GetCenterOfUnits(tableNearbylanecreeps)
        end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu01", "ability_item_usage_lina.lua:ConsiderAbilityReimu01:207") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityReimu02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu02", "ability_item_usage_lina.lua:ConsiderAbilityReimu02:219") end; return BOT_ACTION_DESIRE_NONE
	end

	-- Get some of its values
	local nRadius = 650

	local tableNearbyEnemyHeroes = npcBot:GetNearbyHeroes(nRadius, true, BOT_MODE_NONE)
	local tableNearbylanecreeps = npcBot:GetNearbyLaneCreeps(nRadius,true)
	local t300 = CachedGetNearbyHeroes( npcBot, 300 , true, BOT_MODE_NONE )

	if tableNearbyEnemyHeroes~=nil and #tableNearbyEnemyHeroes > 0 and npcBot:GetActiveMode() == BOT_MODE_ATTACK then
		for _,npcEnemy in pairs(tableNearbyEnemyHeroes)
        do
			if (tableNearbylanecreeps == nil
			or GetUnitToUnitDistance(npcBot,tableNearbylanecreeps[1]) > GetUnitToUnitDistance(npcBot,npcEnemy))
			and npcBot:GetTarget() == npcEnemy
			and CanCastReimu02OnTarget(npcEnemy) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu02", "ability_item_usage_lina.lua:ConsiderAbilityReimu02:236") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end
	if #t300 > 0 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu02", "ability_item_usage_lina.lua:ConsiderAbilityReimu02:241") end; return BOT_ACTION_DESIRE_HIGH
	end
	if (tableNearbyEnemyHeroes~=nil and #tableNearbyEnemyHeroes > 0
	and IsRetreating(npcBot, 'ability_dota2x_reimu02', { legacyModeDesire = BOT_MODE_DESIRE_VERYHIGH }) ) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu02", "ability_item_usage_lina.lua:ConsiderAbilityReimu02:245") end; return BOT_ACTION_DESIRE_HIGH
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu02", "ability_item_usage_lina.lua:ConsiderAbilityReimu02:248") end; return BOT_ACTION_DESIRE_NONE
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityReimu03()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu03", "ability_item_usage_lina.lua:ConsiderAbilityReimu03:261") end; return BOT_ACTION_DESIRE_NONE,nil
	end

	-- Get some of its values
	local nCastRange = ability03:GetCastRange()

	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )

	for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
	do
		if ( CanCastReimu03OnTarget( npcFriend ) and
				( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 or
				npcFriend:WasRecentlyDamagedByAnyHero( 1.0 ) or
				IsUnderAttack( npcFriend )
				)
			) then
				if npcBot:HasModifier("modifier_item_wanbaochui") then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu03", "ability_item_usage_lina.lua:ConsiderAbilityReimu03:279") end; return BOT_ACTION_DESIRE_HIGH, npcFriend:GetLocation()
				end
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu03", "ability_item_usage_lina.lua:ConsiderAbilityReimu03:281") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
		end
	end

	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH )
	then
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy )
			then
				if ( CanCastReimu03OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )
				and (npcBot:HasModifier('modifier_item_wanbaochui') or npcEnemy:IsChanneling()
					or Control.Evaluate(npcEnemy, { ability = ability03, dimension = 'casting', impactDelay = ability03:GetCastPoint() }).decision == 'ALLOW'))
				then
					if npcBot:HasModifier("modifier_item_wanbaochui") then
						if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu03", "ability_item_usage_lina.lua:ConsiderAbilityReimu03:296") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
					end
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu03", "ability_item_usage_lina.lua:ConsiderAbilityReimu03:298") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
				end
			end
		end
	end

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if IsRetreating(npcBot, 'ability_dota2x_reimu03', { legacyModeDesire = BOT_MODE_DESIRE_VERYHIGH })
	then
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) )
			then
				if npcBot:HasModifier("modifier_item_wanbaochui") then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu03", "ability_item_usage_lina.lua:ConsiderAbilityReimu03:312") end; return BOT_ACTION_DESIRE_HIGH, npcBot:GetLocation()
				end
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu03", "ability_item_usage_lina.lua:ConsiderAbilityReimu03:314") end; return BOT_ACTION_DESIRE_MODERATE, npcBot
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu03", "ability_item_usage_lina.lua:ConsiderAbilityReimu03:319") end; return BOT_ACTION_DESIRE_NONE, nil

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityReimu04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu04", "ability_item_usage_lina.lua:ConsiderAbilityReimu04:332") end; return BOT_ACTION_DESIRE_NONE
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 500, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_dota2x_reimu04') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end

	if #tableNearbyEnemyHeroes > 2 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu04", "ability_item_usage_lina.lua:ConsiderAbilityReimu04:338") end; return BOT_ACTION_DESIRE_MODERATE
	end

	if #tableNearbyEnemyHeroes > 0 and
		tableNearbyEnemyHeroes[1]:GetHealth() < 150.0 + 100 * ability04:GetLevel() then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu04", "ability_item_usage_lina.lua:ConsiderAbilityReimu04:343") end; return BOT_ACTION_DESIRE_MODERATE
	end

	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and
		npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_VERYHIGH and
		#tableNearbyEnemyHeroes > 0) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu04", "ability_item_usage_lina.lua:ConsiderAbilityReimu04:349") end; return BOT_ACTION_DESIRE_MODERATE
	end

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if IsRetreating(npcBot, 'ability_dota2x_reimu04', { legacyModeDesire = BOT_MODE_DESIRE_VERYHIGH })
	then
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) and not IsPossibleIllusion( npcEnemy ))
			then
				if ( CanCastReimu04OnTarget( npcBot ) )
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu04", "ability_item_usage_lina.lua:ConsiderAbilityReimu04:361") end; return BOT_ACTION_DESIRE_MODERATE
				end
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityReimu04", "ability_item_usage_lina.lua:ConsiderAbilityReimu04:367") end; return BOT_ACTION_DESIRE_NONE

end

