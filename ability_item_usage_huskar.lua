local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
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

local function ShouldChainMinoriko01(bot, ability, target)
	-- 只筛普通接控候选；紧急用途、击杀和英雄自己的组合入口不等待。
	if IsRetreating(bot, ability:GetName()) or target:IsChanneling() or IsTeleporting(target) then return true end
	local damage = ability:GetSpecialValueInt('aoe_damage') + target:GetMaxHealth() * ability:GetSpecialValueFloat('heal_percent') / 100
	if damage > 0 and J.CanKillTarget(target, damage * (1 + bot:GetSpellAmp()), DAMAGE_TYPE_MAGICAL) then return true end
	return Control.Evaluate(target, { dimension = 'hard',
		impactDelay = ability:GetCastPoint() + GetUnitToUnitDistance(bot, target) / 1000,
	}).decision == 'ALLOW'
end

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_jump = IsItemAvailable( "item_wanmeitiaoyuezhuangzhi" )
	local item_slow = IsItemAvailable( "item_zaiezhizhurenxing" ) or
					IsItemAvailable( "item_jiao_shou" )
	local item_speed = IsItemAvailable( "item_mystia_wings" ) or
					IsItemAvailable( "item_brother_sharp" ) or
					IsItemAvailable( "item_bone_flute" )
	if ( item_jump~=nil and item_jump:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemJump") end; castItemJumpDesire, castItemJumpTarget = ConsiderItemJump( item_jump ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_huskar.lua:MyItemUsageThink:castItemJumpDesire", "ConsiderItemJump") end
		if ( castItemJumpDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_jump, castItemJumpTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_jump, "ability_item_usage_huskar.lua:MyItemUsageThink:43", "Action_UseAbilityOnLocation", castItemJumpTarget, "ability_item_usage_huskar.lua:MyItemUsageThink:castItemJumpDesire", nil) end) end
			return
		end
	end
	if ( item_slow~=nil and item_slow:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSlow") end; castItemSlowDesire, castItemSlowTarget = ConsiderItemSlow( item_slow ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_huskar.lua:MyItemUsageThink:castItemSlowDesire", "ConsiderItemSlow") end
		if ( castItemSlowDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_slow, castItemSlowTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_slow, "ability_item_usage_huskar.lua:MyItemUsageThink:52", "Action_UseAbilityOnLocation", castItemSlowTarget, "ability_item_usage_huskar.lua:MyItemUsageThink:castItemSlowDesire", nil) end) end
			return
		end
	end
	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_huskar.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 or cast04Desire > 0)
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_huskar.lua:MyItemUsageThink:61", "Action_UseAbility", nil, "ability_item_usage_huskar.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
			return
		end
	end
end


function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	local npcBot = GetBot()
	ability01 = npcBot:GetAbilityByName( "ability_thdots_minoriko01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_minoriko02" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_minoriko04" )

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	-- gank 先手控制必须先于普通治疗和主动道具；任务外仍走原有技能优先级。
	local initiation = RoamInitiation.GetIntent(npcBot)
	if initiation ~= nil then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMinoriko01") end; cast01Desire, cast01Target = ConsiderAbilityMinoriko01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_huskar.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityMinoriko01") end
		if ( cast01Desire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( ability01 , cast01Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_huskar.lua:AbilityUsageThink:86", "Action_UseAbilityOnEntity", cast01Target, "ability_item_usage_huskar.lua:AbilityUsageThink:cast01Desire", nil) end) end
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

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMinoriko01") end; cast01Desire, cast01Target = ConsiderAbilityMinoriko01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_huskar.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityMinoriko01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbilityOnEntity( ability01 , cast01Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_huskar.lua:AbilityUsageThink:104", "Action_UseAbilityOnEntity", cast01Target, "ability_item_usage_huskar.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMinoriko02") end; cast02Desire, cast02Location = ConsiderAbilityMinoriko02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_huskar.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityMinoriko02") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability02, cast02Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_huskar.lua:AbilityUsageThink:111", "Action_UseAbilityOnLocation", cast02Location, "ability_item_usage_huskar.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMinoriko04") end; cast04Desire, cast04Target = ConsiderAbilityMinoriko04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_huskar.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityMinoriko04") end
	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbilityOnEntity( ability04 , cast04Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_huskar.lua:AbilityUsageThink:118", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_huskar.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastMinoriko01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastMinoriko04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityMinoriko01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko01", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko01:143") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- 秋穰子一技能可以治疗友军，gank intent 必须在治疗分支之前明确锁定敌方目标。
	local initiation = RoamInitiation.GetIntent(npcBot)
	if initiation ~= nil then
		local target = initiation.target
		if initiation.status == 'pending'
			and IsEnemyHeroCandidate(target, npcBot)
			and CanCastMinoriko01OnTarget(target)
			and GetUnitToUnitDistance(npcBot, target) <= (initiation.castRange or 0)
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko01", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko01:155") end; return BOT_ACTION_DESIRE_VERYHIGH, target
		end
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko01", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko01:157") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local nCastRange = 650
	local nRadius = 400
	if npcBot:GetLevel() >= 25 then
		nCastRange = 950
	end

	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	if #tableNearbyFriendlyHeroes > 0 then
		for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
		do
			if npcFriend:GetHealth() < npcFriend:GetMaxHealth()*0.5
				and ( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5
				or npcFriend:WasRecentlyDamagedByAnyHero( 1.0 )
				or IsUnderAttack( npcFriend ,true)
				) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko01", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko01:175") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
			end
			if npcFriend:GetHealth() < npcFriend:GetMaxHealth()*0.3 then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko01", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko01:178") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
			end
		end
	end
	--没出灵异珠的时候
	if not npcBot:HasModifier("modifier_item_aghanims_shard") then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy and not IsPossibleIllusion( npcEnemy )
			and CanCastMinoriko01OnTarget(npcEnemy) and ShouldChainMinoriko01(npcBot, ability01, npcEnemy))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko01", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko01:190") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
			end

			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) and not IsPossibleIllusion( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko01", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko01:195") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
			end
		end
	--出灵异珠之后
	else
		local boxAbility = npcBot:GetAbilityByName('ability_thdots_minoriko02')
		local boxRadius = boxAbility ~= nil and boxAbility:GetSpecialValueFloat('aura_radius') or 500
		for _,allyUnit in pairs(UnitScan.Units(UNIT_LIST_ALLIES, 'npc_thdots_unit_minoriko02_box'))
		do
			if allyUnit:GetUnitName() == "npc_thdots_unit_minoriko02_box" then
				-- 以箱子实际伤害圈和追踪弹到达时刻计数，不能用 Bot 周围的人数代替。
				local impactDelay = ability01:GetCastPoint() + GetUnitToUnitDistance(npcBot, allyUnit) / 1000
				local enemyCount = CountEnemyHeroCandidatesAtLocation(npcBot, allyUnit:GetExtrapolatedLocation(impactDelay), boxRadius, impactDelay)
				if enemyCount > 2 then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko01", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko01:205") end; return BOT_ACTION_DESIRE_HIGH, allyUnit
				end
			end
		end
		-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
		local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius, 0, 0 , {filter = CanCastMinoriko01OnTarget})
		local minDist = 99999
		local target
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1600, true, BOT_MODE_NONE )
		for  _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if locationAoE.count > 0 and IsEnemyHeroCandidate(npcEnemy, npcBot)
			and CanCastMinoriko01OnTarget(npcEnemy) and GetUnitToUnitDistance(npcBot, npcEnemy) <= nCastRange
			and GetUnitToLocationDistance(npcEnemy,locationAoE.targetloc) <= nRadius
			and GetUnitToLocationDistance(npcEnemy,locationAoE.targetloc) < minDist then
				minDist = GetUnitToLocationDistance(npcEnemy,locationAoE.targetloc)
				target = npcEnemy
			end
		end
		if target ~= nil then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko01", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko01:220") end; return BOT_ACTION_DESIRE_HIGH, target
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko01", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko01:222") end; return BOT_ACTION_DESIRE_NONE, nil

end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityMinoriko02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko02", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko02:234") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	local nCastRange = 500
	if npcBot:GetLevel() >= 25 then
		nCastRange = 800
	end

	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
	do
		if (npcFriend:GetHealth() < npcFriend:GetMaxHealth()*0.5 or npcFriend:GetMana() < npcFriend:GetMaxMana()*0.5 or ability02:GetLevel() >= 3)
		and not npcFriend:HasModifier("modifier_fountain_aura_buff") then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko02", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko02:246") end; return BOT_ACTION_DESIRE_HIGH, npcFriend:GetLocation()
		end
	end
	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK or IsRetreating(npcBot, 'ability_thdots_minoriko02'))
		and (npcBot:GetHealth() < npcBot:GetMaxHealth()*0.5 or npcBot:GetMana() < npcBot:GetMaxMana()*0.5 or ability02:GetLevel() >= 3)
		and not npcBot:HasModifier("modifier_fountain_aura_buff") then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko02", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko02:252") end; return BOT_ACTION_DESIRE_HIGH, npcBot:GetLocation()
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko02", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko02:255") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------
function ConsiderAbilityMinoriko04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko04", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko04:266") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local nCastRange = 600
	if npcBot:GetLevel() >= 25 then
		nCastRange = 900
	end
	local nRadius = 600
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
	do
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcFriend, nRadius-100 , true, BOT_MODE_NONE )
		if #tableNearbyEnemyHeroes > 2 and CanCastMinoriko04OnTarget(npcFriend) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko04", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko04:279") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
		end
	end

	local tableNearbyEnemyHeroes2 = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes2 )
	do
		local tableNearbyFriendlyHeroes2 = CachedGetNearbyHeroes( npcEnemy, nRadius-100, false, BOT_MODE_NONE )
		if #tableNearbyFriendlyHeroes2 > 2 and CanCastMinoriko04OnTarget(npcEnemy) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko04", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko04:288") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMinoriko04", "ability_item_usage_huskar.lua:ConsiderAbilityMinoriko04:291") end; return BOT_ACTION_DESIRE_NONE, nil
end
