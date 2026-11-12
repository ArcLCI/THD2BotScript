local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local MotionCastTrace = require(GetScriptDirectory()..'/THDFuncLib/motion_cast_trace')
local castExSolution

require(GetScriptDirectory() ..  "/thd2_item_usage")
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Survival = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/combat_commitment')

----------------------------------------------------------------------------------------------------

local cast01Desire,cast02Desire,castExDesire,cast04Desire,castPoseDesire = 0,0,0,0,0
local ability01,ability02,ability04,abilityEx,abilityPose,cast04Location,castExLocation


function MyItemUsageThink()

	local npcBot = GetBot()
	if J.CanNotUseAction(npcBot) then return false end

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_king = IsItemAvailable( "item_horse_king")
	local item_root = IsItemAvailable( "item_morenjingjuan" ) or IsItemAvailable( "item_tentacle" )
	local item_speed = IsItemAvailable( "item_mystia_wings" ) or
					IsItemAvailable( "item_brother_sharp" ) or
					IsItemAvailable( "item_bone_flute" )

	if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; local castItemHorseRedDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_razor.lua:MyItemUsageThink:castItemHorseRedDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseRedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_red ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_razor.lua:MyItemUsageThink:33", "Action_UseAbility", nil, "ability_item_usage_razor.lua:MyItemUsageThink:castItemHorseRedDesire", nil) end) end
			return true
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; local castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_razor.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_razor.lua:MyItemUsageThink:43", "Action_UseAbility", nil, "ability_item_usage_razor.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
			return true
		end
	end
	if ( item_root~=nil and item_root:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemRoot") end; local castItemRootDesire, castItemRootTarget = ConsiderItemRoot( item_root ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_razor.lua:MyItemUsageThink:castItemRootDesire", "ConsiderItemRoot") end
		if ( castItemRootDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_root, castItemRootTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_root, "ability_item_usage_razor.lua:MyItemUsageThink:52", "Action_UseAbilityOnEntity", castItemRootTarget, "ability_item_usage_razor.lua:MyItemUsageThink:castItemRootDesire", nil) end) end
			return true
		end
	end
	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; local castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_razor.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 or cast04Desire > 0)
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_razor.lua:MyItemUsageThink:61", "Action_UseAbility", nil, "ability_item_usage_razor.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
			return true
		end
	end
end

----------------------------------------------------------------------------------------------------

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
	Survival.Observe(GetBot())

	if not IsBotAwake() then return end
	if J.CanNotUseAction(GetBot()) then return end

	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end
	if J.CanNotUseAction(GetBot()) then return end


	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdots_iku01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_iku02" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_iku04" )
	abilityEx = npcBot:GetAbilityByName( "ability_thdots_ikuEx" )
	abilityPose = npcBot:GetAbilityByName( "ability_thdots_iku_pose" )

	-- 近身受压时优先击退，不让雷衣开关先占据本次决策；没有近身威胁不主动减速逃跑。
	if IsRetreating(npcBot,'ability_thdots_iku02') or (J.GetHP(npcBot)<0.35 and npcBot:WasRecentlyDamagedByAnyHero(2)) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityIku02") end; cast02Desire=ConsiderAbilityIku02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_razor.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityIku02") end
		if cast02Desire>0 then
			npcBot:Action_UseAbility(ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_razor.lua:AbilityUsageThink:95", "Action_UseAbility", nil, "ability_item_usage_razor.lua:AbilityUsageThink:cast02Desire", nil) end) end
			Survival.Issued(npcBot,ability02,nil,'iku_defensive_knockback')
			return
		end
	end
	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityIku01") end; cast01Desire = ConsiderAbilityIku01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_razor.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityIku01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbility( ability01 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_razor.lua:AbilityUsageThink:104", "Action_UseAbility", nil, "ability_item_usage_razor.lua:AbilityUsageThink:cast01Desire", nil) end) end
		Survival.Issued(npcBot,ability01,nil,'iku_toggle')
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityIku02") end; cast02Desire = ConsiderAbilityIku02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_razor.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityIku02") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbility( ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_razor.lua:AbilityUsageThink:112", "Action_UseAbility", nil, "ability_item_usage_razor.lua:AbilityUsageThink:cast02Desire", nil) end) end
		Survival.Issued(npcBot,ability02,nil,'iku_knockback')
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityIku04") end; cast04Desire, cast04Location = ConsiderAbilityIku04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_razor.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityIku04") end
	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbilityOnLocation( ability04, cast04Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_razor.lua:AbilityUsageThink:120", "Action_UseAbilityOnLocation", cast04Location, "ability_item_usage_razor.lua:AbilityUsageThink:cast04Desire", nil) end) end
		Survival.Issued(npcBot,ability04,cast04Location,'iku_ultimate')
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityIkuEx") end; castExDesire, castExLocation, castExSolution = ConsiderAbilityIkuEx(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_razor.lua:AbilityUsageThink:castExDesire", "ConsiderAbilityIkuEx") end
	if ( castExDesire > 0 )
	then
		-- 只测量原发单调用的前后时刻，不增加队列、前摇等待或预测提前量。
		local leadOK, leads = pcall(MotionCastTrace.IkuLeads, npcBot, castExSolution)
		local orderTiming = MotionCastTrace.ENABLED and {start_game_time = GameTime(), start_time = DotaTime()} or nil
		npcBot:Action_UseAbilityOnLocation( abilityEx, castExLocation )
		if orderTiming then orderTiming.return_game_time, orderTiming.return_time = GameTime(), DotaTime() end
		if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityEx, "ability_item_usage_razor.lua:AbilityUsageThink:128", "Action_UseAbilityOnLocation", castExLocation, "ability_item_usage_razor.lua:AbilityUsageThink:castExDesire", nil) end) end
		pcall(MotionCastTrace.Order, npcBot, abilityEx, castExLocation, castExSolution, 'ikuEx', abilityEx:GetSpecialValueFloat('delay'), orderTiming, leadOK and leads or nil)
		Survival.Issued(npcBot,abilityEx,castExLocation,'iku_ex')
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityIkuPose") end; castPoseDesire = ConsiderAbilityIkuPose(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_razor.lua:AbilityUsageThink:castPoseDesire", "ConsiderAbilityIkuPose") end
	if ( castPoseDesire > 0 )
	then
		npcBot:Action_UseAbility( abilityPose ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityPose, "ability_item_usage_razor.lua:AbilityUsageThink:136", "Action_UseAbility", nil, "ability_item_usage_razor.lua:AbilityUsageThink:castPoseDesire", nil) end) end
		Survival.Issued(npcBot,abilityPose,nil,'iku_pose')
		return
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastIku01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastIku02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastIkuExOnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastIku04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastIkuPoseOnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityIku01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:172") end; return BOT_ACTION_DESIRE_NONE
	end

	-- on shit ruuuuuuuun
	if IsRetreating(npcBot, 'ability_thdots_iku01') then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1000, true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_iku01') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		if #tableNearbyEnemyHeroes > 0 then
			--open
			if not ability01:GetToggleState() then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:181") end; return BOT_ACTION_DESIRE_MODERATE
			else
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:183") end; return BOT_ACTION_DESIRE_NONE
			end
		else
			--close
			if ability01:GetToggleState() then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:188") end; return BOT_ACTION_DESIRE_MODERATE
			else
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:190") end; return BOT_ACTION_DESIRE_NONE
			end
		end
	end

	-- mana lower than 600(no mana for 2+4) and opening, close for util
	if npcBot:GetMana() < 600 and ability04:IsFullyCastable() and ability01:GetToggleState() then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:197") end; return BOT_ACTION_DESIRE_HIGH
	end

	-- mana lower than 700, don't open this ability for util
	if npcBot:GetMana() < 700 and ability04:IsFullyCastable() then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:202") end; return BOT_ACTION_DESIRE_NONE
	end

	-- mana lower than 100 and opening, close for now
	if npcBot:GetMana() < 100 and ability01:GetToggleState() then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:207") end; return BOT_ACTION_DESIRE_HIGH
	end

	-- mana lower than 300, don't open this ability
	if npcBot:GetMana() < 200 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:212") end; return BOT_ACTION_DESIRE_NONE
	end

	-- mana higher than 700

	--local nCastRange = npcBot:GetAttackRange()
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1000, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_thdots_iku01') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
	--local manacost = ability01:ToggleAutoCast()
	--open
	--print(ability01:GetToggleState()) true or false
	if npcBot:GetManaRegen() >= 19 and not ability01:GetToggleState() then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:223") end; return BOT_ACTION_DESIRE_HIGH
	end

	for _,npcEnemy in pairs( tableNearbyEnemyHeroes ) do
		-- 缓存敌人句柄可能已经销毁，复用受保护的modifier查询。
		if SafeCanBeSeen(npcEnemy) and SafeHasModifier(npcEnemy,"modifier_ability_thdots_iku04") and not ability01:GetToggleState()then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:229") end; return BOT_ACTION_DESIRE_HIGH
		end
		if (npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetMana() >= npcBot:GetMaxMana()* 0.6 and
		not ability01:GetToggleState()) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:233") end; return BOT_ACTION_DESIRE_HIGH
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku01", "ability_item_usage_razor.lua:ConsiderAbilityIku01:237") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityIku02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku02", "ability_item_usage_razor.lua:ConsiderAbilityIku02:249") end; return BOT_ACTION_DESIRE_NONE
	end

	local nCastRange = ability02:GetSpecialValueInt('radius')
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
	if IsRetreating(npcBot,'ability_thdots_iku02') or (J.GetHP(npcBot)<0.35 and npcBot:WasRecentlyDamagedByAnyHero(2)) then
		for _,enemy in pairs(tableNearbyEnemyHeroes) do
			if CanCastIku02OnTarget(enemy) and not IsPossibleIllusion(enemy)
			and (enemy:GetAttackTarget()==npcBot or npcBot:WasRecentlyDamagedByAnyHero(2)) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku02", "ability_item_usage_razor.lua:ConsiderAbilityIku02:258") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
		Survival.Note(npcBot,'iku_retreat_no_close_threat',ability02)
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku02", "ability_item_usage_razor.lua:ConsiderAbilityIku02:262") end; return BOT_ACTION_DESIRE_NONE
	end
	-- Fighting or Retreating with hero
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastIku02OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ) and
				GetUnitToLocationDistance(npcEnemy,GetShopLocation(npcBot:GetTeam(),SHOP_HOME))<=
			GetUnitToLocationDistance(npcBot,GetShopLocation(npcBot:GetTeam(),SHOP_HOME)))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku02", "ability_item_usage_razor.lua:ConsiderAbilityIku02:273") end; return BOT_ACTION_DESIRE_MODERATE
			end
			if npcEnemy:HasModifier("modifier_ability_thdots_iku04") then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku02", "ability_item_usage_razor.lua:ConsiderAbilityIku02:276") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku02", "ability_item_usage_razor.lua:ConsiderAbilityIku02:281") end; return BOT_ACTION_DESIRE_NONE
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityIkuEx()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not abilityEx:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIkuEx", "ability_item_usage_razor.lua:ConsiderAbilityIkuEx:294") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = abilityEx:GetCastRange()
	local nRadius = 250
	-- KV 在 OnSpellStart 取得 target_entities；1.7秒后沿用名单，不重新按落点搜人。
	local nTime = abilityEx:GetCastPoint()
	local nDamage = 100+10*npcBot:GetLevel()
	-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius, nTime, nDamage , {filter = CanCastIkuExOnTarget})
	if ( locationAoE.count >= 1 ) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIkuEx", "ability_item_usage_razor.lua:ConsiderAbilityIkuEx:302") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc, locationAoE
	end
	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK or IsRetreating(npcBot, 'ability_thdots_ikuEx'))
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 800, true, BOT_MODE_NONE )
		local locationAoE = FindEnemyHeroAoELocation( npcBot, 2, npcBot:GetLocation(), 800, nRadius, nTime, 0 , {filter = CanCastIkuExOnTarget})
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastIkuExOnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ) and locationAoE.count >= 1
			and CountEnemyHeroCandidatesAtLocation(npcBot, locationAoE.targetloc, nRadius, nTime, {target = npcEnemy}) > 0
			-- 选人几何提前锁定，控制衔接仍按1.7秒后真正施加眩晕的时刻判断。
			and (locationAoE.count >= 2 or IsRetreating(npcBot, 'ability_thdots_ikuEx')
				or Control.Evaluate(npcEnemy, { impactDelay = abilityEx:GetCastPoint() + abilityEx:GetSpecialValueFloat('delay') }).decision == 'ALLOW'))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIkuEx", "ability_item_usage_razor.lua:ConsiderAbilityIkuEx:314") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc, locationAoE
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIkuEx", "ability_item_usage_razor.lua:ConsiderAbilityIkuEx:318") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityIku04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku04", "ability_item_usage_razor.lua:ConsiderAbilityIku04:330") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	local nCastRange = ability04:GetCastRange()

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange-50, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastIku04OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku04", "ability_item_usage_razor.lua:ConsiderAbilityIku04:340") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIku04", "ability_item_usage_razor.lua:ConsiderAbilityIku04:344") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityIkuPose()

	local npcBot = GetBot()

	-- Make sure it's castable
	if (not abilityPose:IsFullyCastable())
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIkuPose", "ability_item_usage_razor.lua:ConsiderAbilityIkuPose:356") end; return BOT_ACTION_DESIRE_NONE
	end

	if (not npcBot:HasScepter())
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIkuPose", "ability_item_usage_razor.lua:ConsiderAbilityIkuPose:361") end; return BOT_ACTION_DESIRE_NONE
	end

	-- 游戏侧对全图各真身位置落雷，无目标技能的 GetCastRange 不能代表覆盖范围。
	local nCastRange = 99999
	local nTime = abilityPose:GetCastPoint() + 1.7
	local nRadius = 250
	local tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE ))
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		local strikePoint = npcEnemy:GetExtrapolatedLocation(abilityPose:GetCastPoint())
		if (GetModifiersTimeLeft(npcEnemy, ModifierNamesHighDebuff) >= 1.5 or
			GetModifiersTimeLeft(npcEnemy, ModifierNamesTeleporting) > 1.7)
		and CountEnemyHeroCandidatesAtLocation(npcBot, strikePoint, nRadius, nTime, {target = npcEnemy}) > 0
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIkuPose", "ability_item_usage_razor.lua:ConsiderAbilityIkuPose:372") end; return BOT_ACTION_DESIRE_HIGH
		end
		-- Pose 在各真身当前位置产生延迟雷击，不把任意预测聚类点当作实际雷击点。
		local locationAoE = {count = CountEnemyHeroCandidatesAtLocation(npcBot, strikePoint, nRadius, nTime, {filter = CanCastIkuPoseOnTarget})}
		if ( locationAoE.count >= 3 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIkuPose", "ability_item_usage_razor.lua:ConsiderAbilityIkuPose:376") end; return BOT_ACTION_DESIRE_HIGH
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityIkuPose", "ability_item_usage_razor.lua:ConsiderAbilityIkuPose:379") end; return BOT_ACTION_DESIRE_NONE
end
