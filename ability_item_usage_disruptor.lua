local MotionCast = require(GetScriptDirectory()..'/THDFuncLib/motion_cast_trace')
local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

local heroName = string.gsub(GetBot():GetUnitName(),"npc_dota_hero_","")

require(GetScriptDirectory() ..  "/thd2_item_usage")
require(GetScriptDirectory() ..  "/item_purchase_" .. heroName)
local CombatPower = require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')

----------------------------------------------------------------------------------------------------

local cast01Desire = 0
local cast02Desire = 0
local cast03Desire = 0
local cast04Desire = 0
local cast05Desire = 0

local ability01,ability02,ability03,ability04,ability05,
	cast01Location,cast02Location,cast03Location,cast04Location
local cachedCast01Location,cachedCast02Location,cachedCast03Location = 0,0,0
local cachedCast01Origin = nil


function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end


	local item_slow = IsItemAvailable( "item_zaiezhizhurenxing" ) or
					IsItemAvailable( "item_jiao_shou" )

	local item_xinyan = IsItemAvailable( "item_third_eyes" )
	local item_shield = IsItemAvailable( "item_esdw" ) or IsItemAvailable( "item_trinity" )
	if ( item_xinyan~=nil and item_xinyan:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemXinYan") end; local castItemXinYanDesire, castItemXinYanTarget = ConsiderItemXinYan( item_xinyan ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_disruptor.lua:MyItemUsageThink:castItemXinYanDesire", "ConsiderItemXinYan") end
		if ( castItemXinYanDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_xinyan, castItemXinYanTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_xinyan, "ability_item_usage_disruptor.lua:MyItemUsageThink:41", "Action_UseAbilityOnEntity", castItemXinYanTarget, "ability_item_usage_disruptor.lua:MyItemUsageThink:castItemXinYanDesire", nil) end) end
			return
		end
	end

	if ( item_shield~=nil and item_shield:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemShield") end; local castItemShieldDesire = ConsiderItemShield(item_shield); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_disruptor.lua:MyItemUsageThink:castItemShieldDesire", "ConsiderItemShield") end
		if ( castItemShieldDesire > 0 )
		then
			npcBot:Action_UseAbility( item_shield ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_shield, "ability_item_usage_disruptor.lua:MyItemUsageThink:51", "Action_UseAbility", nil, "ability_item_usage_disruptor.lua:MyItemUsageThink:castItemShieldDesire", nil) end) end
			return
		end
	end

	if ( item_slow~=nil and item_slow:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSlow") end; local castItemSlowDesire, castItemSlowTarget = ConsiderItemSlow( item_slow ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_disruptor.lua:MyItemUsageThink:castItemSlowDesire", "ConsiderItemSlow") end
		if ( castItemSlowDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_slow, castItemSlowTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_slow, "ability_item_usage_disruptor.lua:MyItemUsageThink:61", "Action_UseAbilityOnLocation", castItemSlowTarget, "ability_item_usage_disruptor.lua:MyItemUsageThink:castItemSlowDesire", nil) end) end
			return
		end
	end
	-- 补齐已购买的破魔；保留前面心眼、护盾、减速的既有顺序。
	local item_pomo=IsItemAvailable('item_pomojinlingli')
	if item_pomo~=nil then
		local desire,target,reason=ConsiderItemCounterplay(item_pomo)
		if desire>0 then
			npcBot:Action_UseAbilityOnEntity(item_pomo,target)
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.FinalSite,npcBot,item_pomo,
				'ability_item_usage_disruptor.lua:MyItemUsageThink:counterplay','Action_UseAbilityOnEntity',target,nil,reason) end
			return true
		end
	end
end

----------------------------------------------------------------------------------------------------

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end


	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdots_tojiko01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_tojiko02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_tojiko03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_tojiko04" )
	ability05 = npcBot:GetAbilityByName( "ability_thdots_tojiko05" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityTojiko01") end; cast01Desire, cast01Location = ConsiderAbilityTojiko01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_disruptor.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityTojiko01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability01, cast01Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_disruptor.lua:AbilityUsageThink:92", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_disruptor.lua:AbilityUsageThink:cast01Desire", nil) end) end
		cachedCast01Location = cast01Location
		cachedCast01Origin = npcBot:GetLocation()
		return
	end

	local studyInput, studyKind
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityTojiko02") end; cast02Desire, cast02Location, studyInput, studyKind = ConsiderAbilityTojiko02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_disruptor.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityTojiko02") end
	if ( cast02Desire > 0 )
	then
		-- 已确定原有落点；只保存对照样本，发单仍使用原策略选出的坐标。
		local ok, study = pcall(MotionCast.DelayedSnapshot, npcBot, ability02, cast02Location, studyInput, studyKind)
		local stamp = MotionCast.ENABLED and {start_game_time=GameTime(),start_time=DotaTime()} or nil
		npcBot:Action_UseAbilityOnLocation( ability02, cast02Location )
		if stamp then stamp.return_game_time,stamp.return_time=GameTime(),DotaTime() end
		if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_disruptor.lua:AbilityUsageThink:100", "Action_UseAbilityOnLocation", cast02Location, "ability_item_usage_disruptor.lua:AbilityUsageThink:cast02Desire", nil) end) end
		pcall(MotionCast.Order,npcBot,ability02,cast02Location,ok and study or nil,'tojiko02',0,stamp)
		cachedCast02Location = cast02Location
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityTojiko03") end; cast03Desire, cast03Location = ConsiderAbilityTojiko03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_disruptor.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityTojiko03") end
	if ( cast03Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability03, cast03Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_disruptor.lua:AbilityUsageThink:108", "Action_UseAbilityOnLocation", cast03Location, "ability_item_usage_disruptor.lua:AbilityUsageThink:cast03Desire", nil) end) end
		cachedCast03Location = cast03Location
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityTojiko04") end; cast04Desire, cast04Location, studyInput, studyKind = ConsiderAbilityTojiko04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_disruptor.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityTojiko04") end

	if ( cast04Desire > 0 )
	then
		-- 已确定原有落点；只保存对照样本，发单仍使用原策略选出的坐标。
		local ok, study = pcall(MotionCast.DelayedSnapshot, npcBot, ability04, cast04Location, studyInput, studyKind)
		local stamp = MotionCast.ENABLED and {start_game_time=GameTime(),start_time=DotaTime()} or nil
		npcBot:Action_UseAbilityOnLocation( ability04, cast04Location )
		if stamp then stamp.return_game_time,stamp.return_time=GameTime(),DotaTime() end
		if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_disruptor.lua:AbilityUsageThink:117", "Action_UseAbilityOnLocation", cast04Location, "ability_item_usage_disruptor.lua:AbilityUsageThink:cast04Desire", nil) end) end
		pcall(MotionCast.Order,npcBot,ability04,cast04Location,ok and study or nil,'tojiko04',0,stamp)
		return
	end

	if npcBot:HasModifier("modifier_item_wanbaochui") then
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityTojiko05") end; cast05Desire = ConsiderAbilityTojiko05(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_disruptor.lua:AbilityUsageThink:cast05Desire", "ConsiderAbilityTojiko05") end
		if ( cast05Desire > 0 )
		then
			npcBot:Action_UseAbility( ability05); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability05, "ability_item_usage_disruptor.lua:AbilityUsageThink:125", "Action_UseAbility", nil, "ability_item_usage_disruptor.lua:AbilityUsageThink:cast05Desire", nil) end) end
		end
		return
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastTojiko01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, true)
end

function CanCastTojiko02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, true)
end

function CanCastTojiko03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, true)
end

function CanCastTojiko04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, true)
end
----------------------------------------------------------------------------------------------------

local function ShouldChainTojiko01(bot, target)
	-- 一技能线形伤害即时结算；只接入单目标直放，不改多目标、残影复制和三技能优先级。
	if J.IsRetreating(bot) or target:IsChanneling() or IsTeleporting(target) then return true end
	local defense = CombatPower.GetDefenseSnapshot(target)
	if defense ~= nil then
		local damage = math.max(0, ability01:GetSpecialValueInt('damage')
			+ defense.armor * ability01:GetSpecialValueFloat('armor_damage_bonus')) * (1 + bot:GetSpellAmp())
		local incoming = CombatPower.EstimateIncomingDamageFromSnapshot(defense, damage, DAMAGE_TYPE_MAGICAL)
		if incoming ~= nil and incoming >= defense.health then return true end
	end
	return Control.Evaluate(target, { ability = ability01, impactDelay = ability01:GetCastPoint() }).decision == 'ALLOW'
end

function ConsiderAbilityTojiko01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() or ability03:IsFullyCastable())
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko01", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko01:170") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = ability01:GetCastRange()
	local nRadius = ability01:GetSpecialValueFloat("width")
	local nTime = ability01:GetCastPoint()
	local tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE ))
	local tableAllMapEnemyHeroes = CachedGetNearbyHeroes( npcBot, 99999, true, BOT_MODE_NONE )
	-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius, nTime, 0 , {filter = CanCastTojiko01OnTarget, shape = 'line', length = ability01:GetSpecialValueFloat('length')})
	local abilityBaseDamage = ability01:GetLevel()*60

	if #tableNearbyEnemyHeroes > 1 then
		if ( locationAoE.count > 0 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko01", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko01:183") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end
	elseif #tableNearbyEnemyHeroes > 0 then
		if CanCastTojiko01OnTarget(tableNearbyEnemyHeroes[1])
		and ShouldChainTojiko01(npcBot, tableNearbyEnemyHeroes[1])
		and CountEnemyHeroCandidatesAtLocation(npcBot, tableNearbyEnemyHeroes[1]:GetLocation(), nRadius, nTime,
			{origin = npcBot:GetLocation(), castRange = nCastRange, shape = 'line', length = ability01:GetSpecialValueFloat('length'), target = tableNearbyEnemyHeroes[1]}) > 0 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko01", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko01:188") end; return BOT_ACTION_DESIRE_HIGH, tableNearbyEnemyHeroes[1]:GetLocation()
		end
	end
	if #tableAllMapEnemyHeroes > 0 and cachedCast01Location ~= 0 then
		for _, npcEnemy in pairs(tableAllMapEnemyHeroes) do
			if CanCastTojiko01OnTarget(npcEnemy) then
				local defense = CombatPower.GetDefenseSnapshot(npcEnemy)
				local rawDamage = defense ~= nil
					and math.max(0, abilityBaseDamage + 4 * defense.armor) * (1 + npcBot:GetSpellAmp())
					or nil
				local incomingDamage = rawDamage ~= nil
					and CombatPower.EstimateIncomingDamageFromSnapshot(defense, rawDamage, DAMAGE_TYPE_MAGICAL)
					or nil
				if incomingDamage ~= nil
				and defense.health < incomingDamage
				and cachedCast01Origin ~= nil
				and CountEnemyHeroCandidatesAtLocation(npcBot, cachedCast01Location, nRadius, nTime,
					{origin = cachedCast01Origin, castRange = nCastRange, shape = 'line',
					 length = ability01:GetSpecialValueFloat('length'), target = npcEnemy}) > 0
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko01", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko01:205") end; return BOT_ACTION_DESIRE_HIGH, npcBot:GetLocation()
				end
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko01", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko01:210") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityTojiko02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() or ability01:IsFullyCastable() or ability03:IsFullyCastable())
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko02", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko02:222") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = ability02:GetCastRange()
	local nRadius = 250
	local nTime = ability02:GetCastPoint() + ability02:GetSpecialValueFloat("delay")
	local tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE ))
	local tableAllMapEnemyHeroes = CachedGetNearbyHeroes( npcBot, 99999, true, BOT_MODE_NONE )
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 2, npcBot:GetLocation(), nCastRange, nRadius, nTime, 0 , {filter = CanCastTojiko02OnTarget})
	local abilityBaseDamage = ability02:GetLevel()*60*1.35

	if #tableNearbyEnemyHeroes > 1 then
		if ( locationAoE.count > 0 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko02", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko02:235") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc, locationAoE, 'aoe'
		end
	elseif #tableNearbyEnemyHeroes > 0 then
		if CanCastTojiko02OnTarget(tableNearbyEnemyHeroes[1]) then
			if tableNearbyEnemyHeroes[1]:GetMovementDirectionStability() >= 0.75 then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko02", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko02:240") end; return BOT_ACTION_DESIRE_HIGH, tableNearbyEnemyHeroes[1]:GetExtrapolatedLocation(nTime), tableNearbyEnemyHeroes[1], 'native_single'
			else
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko02", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko02:242") end; return BOT_ACTION_DESIRE_HIGH, tableNearbyEnemyHeroes[1]:GetLocation(), tableNearbyEnemyHeroes[1], 'current_single'
			end
		end
	end
	if #tableAllMapEnemyHeroes > 0 and cachedCast02Location ~= 0 then
		for _, npcEnemy in pairs(tableAllMapEnemyHeroes) do
			if CountEnemyHeroCandidatesAtLocation(npcBot, cachedCast02Location, nRadius-50, nTime, {target = npcEnemy}) > 0
			and CanCastTojiko02OnTarget(npcEnemy) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko02", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko02:250") end; return BOT_ACTION_DESIRE_HIGH, npcBot:GetLocation(), npcEnemy, 'residual_setup'
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko02", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko02:254") end; return BOT_ACTION_DESIRE_NONE, 0
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityTojiko03()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko03", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko03:267") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = ability03:GetCastRange()
	local nRadius = 185
	local nTime = ability03:GetCastPoint()
	local tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE ))
	local tableAllMapEnemyHeroes = CachedGetNearbyHeroes( npcBot, 99999, true, BOT_MODE_NONE )
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 3, npcBot:GetLocation(), nCastRange, nRadius, nTime, 0 , {filter = CanCastTojiko03OnTarget})
	local abilityBaseDamage = 40+ability03:GetLevel()*40

	if #tableNearbyEnemyHeroes > 1 then
		if ( locationAoE.count > 0 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko03", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko03:280") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end
	elseif #tableNearbyEnemyHeroes > 0 then
		if CanCastTojiko03OnTarget(tableNearbyEnemyHeroes[1]) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko03", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko03:284") end; return BOT_ACTION_DESIRE_HIGH, tableNearbyEnemyHeroes[1]:GetLocation()
		end
	end
	if #tableAllMapEnemyHeroes > 0 and cachedCast03Location ~= 0 then
		for _, npcEnemy in pairs(tableAllMapEnemyHeroes) do
			if CanCastTojiko03OnTarget(npcEnemy) then
				local defense = CombatPower.GetDefenseSnapshot(npcEnemy)
				local rawDamage = defense ~= nil
					and math.max(0, abilityBaseDamage + 4 * defense.armor) * (1 + npcBot:GetSpellAmp())
					or nil
				local incomingDamage = rawDamage ~= nil
					and CombatPower.EstimateIncomingDamageFromSnapshot(defense, rawDamage, DAMAGE_TYPE_MAGICAL)
					or nil
				if incomingDamage ~= nil
				and defense.health < incomingDamage
				and CountEnemyHeroCandidatesAtLocation(npcBot, cachedCast03Location, nRadius, nTime, {target = npcEnemy}) > 0
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko03", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko03:301") end; return BOT_ACTION_DESIRE_HIGH, npcBot:GetLocation()
				end
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko03", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko03:306") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityTojiko04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko04", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko04:318") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = ability04:GetCastRange()
	local nRadius = 350
	local nDamage = 900
	local nTime = ability04:GetCastPoint() + ability04:GetSpecialValueFloat("delay")
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1400, true, BOT_MODE_NONE )
	local tableAllMapEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
	local locationAoELowHP = FindEnemyHeroAoELocation( npcBot, 4, npcBot:GetLocation(), nCastRange, nRadius, nTime, nDamage*0.7 , {filter = CanCastTojiko04OnTarget})
	if ( locationAoELowHP.count > 1 ) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko04", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko04:329") end; return BOT_ACTION_DESIRE_HIGH, locationAoELowHP.targetloc, locationAoELowHP, 'aoe'
	end
	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK or IsRetreating(npcBot, 'ability_thdots_tojiko04'))
	then
		local locationAoE = FindEnemyHeroAoELocation( npcBot, 5, npcBot:GetLocation(), 1000, nRadius, nTime, 0 , {filter = CanCastTojiko04OnTarget})
		if #tableNearbyEnemyHeroes > 1 then
			for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
			do
				if ( CanCastTojiko04OnTarget( npcEnemy ) and locationAoE.count >= 2
					and CountEnemyHeroCandidatesAtLocation(npcBot, locationAoE.targetloc, nRadius, nTime, {target = npcEnemy}) > 0)
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko04", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko04:339") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc, locationAoE, 'aoe'
				end
			end
		end
	end

	if #tableAllMapEnemyHeroes > 0 then
		for _, npcEnemy in pairs(tableAllMapEnemyHeroes) do
			if CanCastTojiko04OnTarget(npcEnemy) then
				local defense = CombatPower.GetDefenseSnapshot(npcEnemy)
				local incomingDamage = CombatPower.EstimateIncomingDamageFromSnapshot(
					defense,
					nDamage,
					DAMAGE_TYPE_MAGICAL
				)
				if incomingDamage ~= nil and defense.health < incomingDamage then
					if npcEnemy:GetMovementDirectionStability() >= 0.75 then
						if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko04", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko04:356") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetExtrapolatedLocation(nTime), npcEnemy, 'native_single'
					else
						if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko04", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko04:358") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation(), npcEnemy, 'current_single'
					end
				end
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko04", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko04:364") end; return BOT_ACTION_DESIRE_NONE, 0
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityTojiko05()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability05:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko05", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko05:375") end; return BOT_ACTION_DESIRE_NONE
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 600, true, BOT_MODE_NONE )
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, 450, false, BOT_MODE_NONE )

	if #tableNearbyEnemyHeroes > 0 then
		for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
		do
			if ( npcFriend:GetHealth() < npcFriend:GetMaxHealth()*0.4 and
				( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5
				or npcFriend:WasRecentlyDamagedByAnyHero( 1.0 )
				or IsUnderAttack( npcFriend )
				)
				) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko05", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko05:390") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityTojiko05", "ability_item_usage_disruptor.lua:ConsiderAbilityTojiko05:394") end; return BOT_ACTION_DESIRE_NONE
end
