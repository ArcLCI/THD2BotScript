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

local function ShouldChainKisume01(bot, ability, target)
	-- 只筛普通接控候选；紧急用途、击杀和英雄自己的组合入口不等待。
	if IsRetreating(bot, ability:GetName()) or target:IsChanneling() or IsTeleporting(target) then return true end
	local damage = ability:GetSpecialValueInt('damage')
	if damage > 0 and J.CanKillTarget(target, damage * (1 + bot:GetSpellAmp()), DAMAGE_TYPE_MAGICAL) then return true end
	return Control.Evaluate(target, { dimension = 'hard',
		impactDelay = ability:GetCastPoint() + GetUnitToUnitDistance(bot, target) / 1200,
	}).decision == 'ALLOW'
end

function MyItemUsageThink()
	
	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end
	

	local item_ghost = IsItemAvailable( "item_ghost_balloon" )
	local item_weijin = IsItemAvailable( "item_xuenvdeweijin" )
	local item_jump = IsItemAvailable( "item_wanmeitiaoyuezhuangzhi" )
	local item_frock = IsItemAvailable( "item_frock" )
	local item_rocket = IsItemAvailable( "item_rocket" ) or
				IsItemAvailable( "item_rocket_2" ) or
				IsItemAvailable( "item_rocket_3" ) or
				IsItemAvailable( "item_rocket_4" ) or
				IsItemAvailable( "item_rocket_5" )
	if ( item_ghost~=nil and item_ghost:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemGhost") end; castItemGhostDesire, castItemGhostTarget = ConsiderItemGhost(item_ghost); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_omniknight.lua:MyItemUsageThink:castItemGhostDesire", "ConsiderItemGhost") end
		if ( castItemGhostDesire > 0 ) 
		then
			--print("stun luanch")
			if not UseRescueItem(npcBot,item_ghost,castItemGhostTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_ghost, "ability_item_usage_omniknight.lua:MyItemUsageThink:49", "Action_UseAbilityOnEntity", castItemGhostTarget, "ability_item_usage_omniknight.lua:MyItemUsageThink:castItemGhostDesire", nil) end) end
			return true
		end
	end

	if ( item_weijin~=nil and item_weijin:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemWeiJin") end; castItemWeijinDesire = ConsiderItemWeiJin(item_weijin); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_omniknight.lua:MyItemUsageThink:castItemWeijinDesire", "ConsiderItemWeiJin") end
		if ( castItemWeijinDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_weijin ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_weijin, "ability_item_usage_omniknight.lua:MyItemUsageThink:61", "Action_UseAbility", nil, "ability_item_usage_omniknight.lua:MyItemUsageThink:castItemWeijinDesire", nil) end) end
			return
		end
	end
	
	if ( item_frock~=nil and item_frock:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemDuQun") end; castItemDuQunDesire = ConsiderItemDuQun(item_frock); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_omniknight.lua:MyItemUsageThink:castItemDuQunDesire", "ConsiderItemDuQun") end
		if ( castItemDuQunDesire > 0 ) 
		then
			npcBot:Action_UseAbility(item_frock); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_frock, "ability_item_usage_omniknight.lua:MyItemUsageThink:71", "Action_UseAbility", nil, "ability_item_usage_omniknight.lua:MyItemUsageThink:castItemDuQunDesire", nil) end) end
			return
		end
	end
	if ( item_jump~=nil and item_jump:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemJump") end; castItemJumpDesire, castItemJumpTarget = ConsiderItemJump( item_jump ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_omniknight.lua:MyItemUsageThink:castItemJumpDesire", "ConsiderItemJump") end
		if ( castItemJumpDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnLocation( item_jump, castItemJumpTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_jump, "ability_item_usage_omniknight.lua:MyItemUsageThink:80", "Action_UseAbilityOnLocation", castItemJumpTarget, "ability_item_usage_omniknight.lua:MyItemUsageThink:castItemJumpDesire", nil) end) end
			return
		end
	end
	if ( item_rocket~=nil and item_rocket:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; castItemStunDesire, castItemStunTarget = ConsiderItemStun( item_rocket ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_omniknight.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnEntity( item_rocket, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_rocket, "ability_item_usage_omniknight.lua:MyItemUsageThink:89", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_omniknight.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end
end
----------------------------------------------------------------------------------------------------

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end
	local npcBot = GetBot()
	ability01 = npcBot:GetAbilityByName( "ability_thdots_kisume01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_kisume02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_kisume03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_kisume04" )

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	-- 点目标投射物先锁定 roam 任务目标，再允许普通技能逻辑运行。
	local initiation = RoamInitiation.GetIntent(npcBot)
	if initiation ~= nil then
		local target = initiation.target
		local castRange = initiation.castRange or (ability01 ~= nil and ability01:GetCastRange() or 0)
		if initiation.abilityName == "ability_thdots_kisume01"
			and initiation.castMode == 'location'
			and initiation.status == 'pending'
			and ability01 ~= nil
			and ability01:IsFullyCastable()
			and target ~= nil
			and CanCastKisume01OnTarget(target)
			and GetUnitToUnitDistance(npcBot, target) <= castRange
		then
			npcBot:Action_UseAbilityOnLocation(ability01, target:GetLocation()); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_omniknight.lua:AbilityUsageThink:122", "Action_UseAbilityOnLocation", nil, nil, nil) end) end
			RoamInitiation.MarkIssued(npcBot, ability01:GetName(), target)
			return
		end
		if RoamInitiation.ShouldHoldGenericAction(npcBot) then return end
	end

	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityKisume01") end; cast01Desire, cast01Location = ConsiderAbilityKisume01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_omniknight.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityKisume01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability01, cast01Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_omniknight.lua:AbilityUsageThink:136", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_omniknight.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityKisume04") end; cast04Desire = ConsiderAbilityKisume04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_omniknight.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityKisume04") end
	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability04 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_omniknight.lua:AbilityUsageThink:143", "Action_UseAbility", nil, "ability_item_usage_omniknight.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityKisume02") end; cast02Desire, cast02Location = ConsiderAbilityKisume02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_omniknight.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityKisume02") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability02, cast02Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_omniknight.lua:AbilityUsageThink:150", "Action_UseAbilityOnLocation", cast02Location, "ability_item_usage_omniknight.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityKisume03") end; cast03Desire = ConsiderAbilityKisume03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_omniknight.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityKisume03") end
	if ( cast03Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability03 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_omniknight.lua:AbilityUsageThink:157", "Action_UseAbility", nil, "ability_item_usage_omniknight.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastKisume01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastKisume02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastKisume04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityKisume01()


	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume01", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume01:185") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nRadius = 120
	local nCastRange = 900
	local nDamage = ability01:GetAbilityDamage()

	--------------------------------------
	-- Mode based usage
	--------------------------------------

	-- If we're farming and can kill 3+ creeps with LSA
	if ( npcBot:GetActiveMode() == BOT_MODE_FARM ) then
		local locationAoE = CachedFindAoELocation( npcBot, 1, true, false, npcBot:GetLocation(), nCastRange, nRadius, 0, nDamage )

		if ( locationAoE.count >= 3 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume01", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume01:202") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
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
		local locationAoE = CachedFindAoELocation( npcBot, 2, true, false, npcBot:GetLocation(), nCastRange, nRadius, 0, 0 )

		if ( locationAoE.count >= 4 ) 
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume01", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume01:218") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + nRadius, true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:GetTarget() == npcEnemy and CanCastKisume01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )
		and ShouldChainKisume01(npcBot, ability01, npcEnemy))
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume01", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume01:228") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
		end
			
		if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) ) 
		then
			if ( CanCastKisume01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume01", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume01:235") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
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
			if ( CanCastKisume01OnTarget( npcTarget ) and ShouldChainKisume01(npcBot, ability01, npcTarget) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume01", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume01:252") end; return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation()
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume01", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume01:257") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityKisume02()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume02", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume02:269") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nCastRange = ability02:GetLevel()*100 + 300
	local nRadius = 500
	if npcBot:GetLevel() >= 20 then
		nCastRange = ability02:GetLevel()*100 + 800
	end
	local abilitycount = npcBot:GetModifierByName("modifier_ability_thdots_kisumeEx_telent_1")
	local num = npcBot:GetModifierStackCount(abilitycount)
	local maxnum = 4
	if npcBot:GetLevel() >= 25 then
		maxnum = 2
	end

	--------------------------------------
	-- Mode based usage
	--------------------------------------
	if num >= maxnum then
		if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK or
			 npcBot:GetActiveMode() == BOT_MODE_ROAM or
			 npcBot:GetActiveMode() == BOT_MODE_TEAM_ROAM or
			 npcBot:GetActiveMode() == BOT_MODE_GANK or
			 npcBot:GetActiveMode() == BOT_MODE_DEFEND_ALLY ) 
		then
			-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
			local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius, 1, 0 , {filter = CanCastKisume02OnTarget})
			if ( locationAoE.count >= 2 ) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume02", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume02:297") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
			end
			local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + nRadius - 100, true, BOT_MODE_NONE )
			for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
			do
				if ( CanCastKisume02OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )) 
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume02", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume02:304") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
				end
			end
		end
	end
	
	if (IsRetreating(npcBot, 'ability_thdots_kisume02') and npcBot:GetHealth() < npcBot:GetMaxHealth()*0.3) then
		local v_shop = GetShopLocation(npcBot:GetTeam(),SHOP_HOME)
		local v_target = - npcBot:GetLocation() + v_shop
		local dis = GetUnitToLocationDistance( npcBot,v_shop)
		local v_final = v_target/dis * nCastRange + npcBot:GetLocation()
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume02", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume02:315") end; return BOT_ACTION_DESIRE_HIGH, v_final
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume02", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume02:317") end; return BOT_ACTION_DESIRE_NONE, 0
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityKisume03()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume03", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume03:330") end; return BOT_ACTION_DESIRE_NONE
	end
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1200 , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) ) 
			then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume03", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume03:337") end; return BOT_ACTION_DESIRE_HIGH
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume03", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume03:340") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityKisume04()

	local npcBot = GetBot()
	
	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume04", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume04:352") end; return BOT_ACTION_DESIRE_NONE
	end
	
	local nRadius = 450
	local nDamage = ability04:GetLevel()*250 + 250
	
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK or
		 npcBot:GetActiveMode() == BOT_MODE_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_TEAM_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_GANK or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_ALLY ) 
	then
		local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), 0, nRadius, 0.1, nDamage , {filter = CanCastKisume04OnTarget})
		if ( locationAoE.count >= 2 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume04", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume04:366") end; return BOT_ACTION_DESIRE_HIGH
		end
	end
	if (IsRetreating(npcBot, 'ability_thdots_kisume04') and npcBot:GetHealth() < npcBot:GetMaxHealth()*0.15) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume04", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume04:370") end; return BOT_ACTION_DESIRE_HIGH
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKisume04", "ability_item_usage_omniknight.lua:ConsiderAbilityKisume04:372") end; return BOT_ACTION_DESIRE_NONE

end

