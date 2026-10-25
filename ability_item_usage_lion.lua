local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local Control = require(GetScriptDirectory() .. '/THDFuncLib/control_advice')
local ControlTrace = require(GetScriptDirectory() .. '/THDFuncLib/control_trace')
local J = require(GetScriptDirectory() .. '/THDFuncLib/thd_func')
local SelfFlight = require(GetScriptDirectory() .. '/THDFuncLib/self_control_flight')

----------------------------------------------------------------------------------------------------

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_rocket = IsItemAvailable( "item_rocket" ) or
					IsItemAvailable( "item_rocket_2" ) or
					IsItemAvailable( "item_rocket_3" ) or
					IsItemAvailable( "item_rocket_4" ) or
					IsItemAvailable( "item_rocket_5" )

	local item_yukkuri_stick = IsItemAvailable( "item_yukkuri_stick" )

	--红魔火箭判定
	if ( item_rocket~=nil and item_rocket:IsFullyCastable() )
	then
		local branch
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; castItemStunDesire, castItemStunTarget, branch = ConsiderItemStun( item_rocket ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lion.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 )
		then
			local flight = SelfFlight.Prepare(npcBot, item_rocket, castItemStunTarget)
			npcBot:Action_UseAbilityOnEntity( item_rocket, castItemStunTarget )
			SelfFlight.Record(npcBot, flight)
			if ControlTrace.ENABLED then pcall(ControlTrace.FinalOrder, npcBot, item_rocket, branch, 'shared_item_consider', castItemStunTarget) end
			return
		end
	end

	--油库里杖判定
	if ( item_yukkuri_stick~=nil and item_yukkuri_stick:IsFullyCastable() )
	then
		local branch
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemYukkuriStick") end; castItemYukkuriStickDesire, castItemYukkuriStickTarget, branch = ConsiderItemYukkuriStick( item_yukkuri_stick ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lion.lua:MyItemUsageThink:castItemYukkuriStickDesire", "ConsiderItemYukkuriStick") end
		if ( castItemYukkuriStickDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_yukkuri_stick, castItemYukkuriStickTarget )
			if ControlTrace.ENABLED then pcall(ControlTrace.FinalOrder, npcBot, item_yukkuri_stick, branch, 'shared_item_consider', castItemYukkuriStickTarget) end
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

	MyItemUsageThink()
	if ConsiderNeutralItems() then return end

	
	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdots_sanae01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_sanae02" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_sanae04" )

	-- Consider using each ability
	local branch, allowReason, selectedTarget, witness
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySanae") end; cast01Desire, cast01Location, branch, allowReason, selectedTarget, witness = ConsiderAbilitySanae( ability01 ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lion.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilitySanae") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability01, cast01Location )
		if ControlTrace.ENABLED then pcall(ControlTrace.FinalOrder, npcBot, ability01, branch, allowReason, selectedTarget, witness, cast01Location) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySanae") end; cast02Desire, cast02Location, branch, allowReason, selectedTarget, witness = ConsiderAbilitySanae( ability02 ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lion.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilitySanae") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability02, cast02Location )
		if ControlTrace.ENABLED then pcall(ControlTrace.FinalOrder, npcBot, ability02, branch, allowReason, selectedTarget, witness, cast02Location) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySanae04") end; cast04Desire = ConsiderAbilitySanae04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_lion.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilitySanae04") end

	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbility( ability04 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_lion.lua:AbilityUsageThink:98", "Action_UseAbility", nil, "ability_item_usage_lion.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastSanae01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastSanae04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

local function ShouldUseSanaeControl(bot, ability, target, enemies)
	-- 共用决策中的一技能是持续伤害/减速，只有二技能接入硬控建议。
	if ability:GetName() ~= 'ability_thdots_sanae02' then return true, 'damage_skill' end
	if J.IsRetreating(bot) then return true, 'retreat' end
	local radius = ability:GetSpecialValueInt('damage_radius')
	local delay = ability:GetCastPoint() + ability:GetSpecialValueFloat('delay_time')
	-- 同一落点只要仍有可接控或可击杀的敌人，就保留原来的范围施法候选。
	for _, enemy in pairs(enemies) do
		if CanCastSanae01OnTarget(enemy) and not IsPossibleIllusion(enemy)
		and GetUnitToUnitDistance(target, enemy) <= radius then
			-- 保持原短路求值顺序，只随 true 结果返回用于放行的原因和实际见证目标。
			if enemy:IsChanneling() then return true, 'interrupt_channel', enemy end
			if IsTeleporting(enemy) then return true, 'interrupt_teleport', enemy end
			if J.CanKillTarget(enemy, ability:GetAbilityDamage(), DAMAGE_TYPE_MAGICAL) then return true, 'kill', enemy end
			if Control.Evaluate(enemy, { ability = ability, impactDelay = delay, selfFlight = true }).decision == 'ALLOW' then return true, 'chain_window', enemy end
		end
	end
	return false
end

function ConsiderAbilitySanae( abilityX )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not abilityX:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySanae", "ability_item_usage_lion.lua:ConsiderAbilitySanae:142") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nRadius = abilityX:GetSpecialValueInt( "radius" )
	local nCastRange = abilityX:GetCastRange()
	local nDamage = abilityX:GetAbilityDamage()

	--------------------------------------
	-- Mode based usage
	--------------------------------------

	-- If we're farming and can kill 3+ creeps with LSA
	if ( npcBot:GetActiveMode() == BOT_MODE_FARM ) then
		local locationAoE = CachedFindAoELocation( npcBot, 1, true, false, npcBot:GetLocation(), nCastRange, nRadius, 0, nDamage )

		if ( locationAoE.count >= 3 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySanae", "ability_item_usage_lion.lua:ConsiderAbilitySanae:159") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc, 'farm_aoe', 'creep_threshold'
		end
	end

	-- If we're pushing or defending a lane and can hit 4+ creeps, go for it
	if ( npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_BOT or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_BOT )
	then
		local locationAoE = CachedFindAoELocation( npcBot, 1, true, false, npcBot:GetLocation(), nCastRange, nRadius, 0, 0 )

		if ( locationAoE.count >= 4 )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySanae", "ability_item_usage_lion.lua:ConsiderAbilitySanae:175") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc, 'push_defend_aoe', 'creep_threshold'
		end
	end

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + nRadius + 200, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy and CanCastSanae01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
			then
				local allow, reason, witness = ShouldUseSanaeControl(npcBot, abilityX, npcEnemy, tableNearbyEnemyHeroes)
				if allow then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySanae", "ability_item_usage_lion.lua:ConsiderAbilitySanae:185") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation(), 'current_target', reason, npcEnemy, witness end
			end

			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ))
			then
				if ( CanCastSanae01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySanae", "ability_item_usage_lion.lua:ConsiderAbilitySanae:192") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation(), 'recent_damage_response', 'bypass_control_advice', npcEnemy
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
			if ( CanCastSanae01OnTarget( npcTarget ) and not IsPossibleIllusion( npcTarget ))
			then
				local allow, reason, witness = ShouldUseSanaeControl(npcBot, abilityX, npcTarget, tableNearbyEnemyHeroes)
				if allow then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySanae", "ability_item_usage_lion.lua:ConsiderAbilitySanae:210") end; return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation(), 'roam_gank_defend', reason, npcTarget, witness end
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySanae", "ability_item_usage_lion.lua:ConsiderAbilitySanae:215") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySanae04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySanae04", "ability_item_usage_lion.lua:ConsiderAbilitySanae04:227") end; return BOT_ACTION_DESIRE_NONE
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 900, true, BOT_MODE_NONE )
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, 550, false, BOT_MODE_NONE )

	if #tableNearbyEnemyHeroes > 0 then
		for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
		do
			if ( npcFriend:GetHealth() < npcFriend:GetMaxHealth()*0.3 and
				( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5
				or npcFriend:WasRecentlyDamagedByAnyHero( 1.0 )
				or IsUnderAttack( npcFriend )
				)
				) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySanae04", "ability_item_usage_lion.lua:ConsiderAbilitySanae04:242") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySanae04", "ability_item_usage_lion.lua:ConsiderAbilitySanae04:247") end; return BOT_ACTION_DESIRE_NONE

end

