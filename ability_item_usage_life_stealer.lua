local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

local cast01Desire,cast04Desire = 0,0
local ability01,ability04,cast04Target

local function GetVisibleHealth(unit)
	if unit == nil then return nil, nil end

	local ok, health, maxHealth = pcall(function()
		if unit:IsNull() or not unit:CanBeSeen() or not unit:IsAlive() then
			return nil, nil
		end
		return unit:GetHealth(), unit:GetMaxHealth()
	end)
	if not ok or type(health) ~= "number" or type(maxHealth) ~= "number" or maxHealth <= 0 then
		return nil, nil
	end
	return health, maxHealth
end


function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_ghost = IsItemAvailable( "item_ghost_balloon" )
	local item_weijin = IsItemAvailable( "item_xuenvdeweijin" )
	local item_kafziel = IsItemAvailable( "item_kafziel" )
	local item_shield = IsItemAvailable( "item_esdw" ) or IsItemAvailable( "item_trinity" )

	if ( item_ghost~=nil and item_ghost:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemGhost") end; local castItemGhostDesire, castItemGhostTarget = ConsiderItemGhost(item_ghost); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_life_stealer.lua:MyItemUsageThink:castItemGhostDesire", "ConsiderItemGhost") end
		if ( castItemGhostDesire > 0 )
		then
			--print("stun luanch")
			if not UseRescueItem(npcBot,item_ghost,castItemGhostTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_ghost, "ability_item_usage_life_stealer.lua:MyItemUsageThink:44", "Action_UseAbilityOnEntity", castItemGhostTarget, "ability_item_usage_life_stealer.lua:MyItemUsageThink:castItemGhostDesire", nil) end) end
			return true
		end
	end

	if ( item_shield~=nil and item_shield:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemShield") end; local castItemShieldDesire = ConsiderItemShield(item_shield); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_life_stealer.lua:MyItemUsageThink:castItemShieldDesire", "ConsiderItemShield") end
		if ( castItemShieldDesire > 0 )
		then
			npcBot:Action_UseAbility( item_shield ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_shield, "ability_item_usage_life_stealer.lua:MyItemUsageThink:54", "Action_UseAbility", nil, "ability_item_usage_life_stealer.lua:MyItemUsageThink:castItemShieldDesire", nil) end) end
			return
		end
	end

	if ( item_weijin~=nil and item_weijin:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemWeiJin") end; local castItemWeijinDesire = ConsiderItemWeiJin(item_weijin); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_life_stealer.lua:MyItemUsageThink:castItemWeijinDesire", "ConsiderItemWeiJin") end
		if ( castItemWeijinDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_weijin ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_weijin, "ability_item_usage_life_stealer.lua:MyItemUsageThink:66", "Action_UseAbility", nil, "ability_item_usage_life_stealer.lua:MyItemUsageThink:castItemWeijinDesire", nil) end) end
			return
		end
	end
	if ( item_kafziel~=nil and item_kafziel:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemKafziel") end; local castItemKafzielDesire, castItemKafzielTarget = ConsiderItemKafziel( item_kafziel ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_life_stealer.lua:MyItemUsageThink:castItemKafzielDesire", "ConsiderItemKafziel") end
		if ( castItemKafzielDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_kafziel, castItemKafzielTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_kafziel, "ability_item_usage_life_stealer.lua:MyItemUsageThink:75", "Action_UseAbilityOnEntity", castItemKafzielTarget, "ability_item_usage_life_stealer.lua:MyItemUsageThink:castItemKafzielDesire", nil) end) end
			return
		end
	end
end

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end


	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdots_rumia01" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_rumia04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityRumia01") end; cast01Desire = ConsiderAbilityRumia01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_life_stealer.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityRumia01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbility( ability01 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_life_stealer.lua:AbilityUsageThink:101", "Action_UseAbility", nil, "ability_item_usage_life_stealer.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityRumia04") end; cast04Desire, cast04Target = ConsiderAbilityRumia04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_life_stealer.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityRumia04") end

	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbilityOnEntity( ability04 , cast04Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_life_stealer.lua:AbilityUsageThink:109", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_life_stealer.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastRumia04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityRumia01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityRumia01", "ability_item_usage_life_stealer.lua:ConsiderAbilityRumia01:129") end; return BOT_ACTION_DESIRE_NONE
	end

	-- Fighting or Retreating 
	if ( IsRetreating(npcBot, 'ability_thdots_rumia01') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		-- Use ability before being catched ( Near By has enemy heros )
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1500, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityRumia01", "ability_item_usage_life_stealer.lua:ConsiderAbilityRumia01:141") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityRumia01", "ability_item_usage_life_stealer.lua:ConsiderAbilityRumia01:146") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityRumia04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityRumia04", "ability_item_usage_life_stealer.lua:ConsiderAbilityRumia04:158") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local item_ganggenier = IsItemAvailable( "item_ganggenier" )
	-- Get some of its values
	local nCastRange = ability04:GetCastRange()
	local nDamage = ability04:GetAbilityDamage()
	local nKafzielDamage = 270

	if item_ganggenier ~= nil then
		nDamage = nDamage*1.1
	end

	-- Can eat enemy hero
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100 , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( CanCastRumia04OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
		then
			local enemyHealth = GetVisibleHealth(npcEnemy)
			if enemyHealth ~= nil
			and ((npcEnemy:HasModifier("modifier_item_kafziel_debuff") and nDamage + nKafzielDamage > enemyHealth)
			or nDamage > enemyHealth) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityRumia04", "ability_item_usage_life_stealer.lua:ConsiderAbilityRumia04:181") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
			end
		end
	end

	if npcBot:GetActiveMode() == BOT_MODE_LANING
	or npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_TOP
	or npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_MID
	or npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_BOT
	or npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_TOP
	or npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_MID
	or npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_BOT then
        local tableNearbylanecreeps = npcBot:GetNearbyLaneCreeps(nCastRange + 450,true)
        if #tableNearbylanecreeps > 0 then
            local highestHP = 0
            local highestHPTarget
			for _,enemyCreep in pairs(tableNearbylanecreeps)
			do
				local enemyHealth, enemyMaxHealth = GetVisibleHealth(enemyCreep)
				if enemyHealth ~= nil then
					-- 先打旗手和炮车；不可见的列表残留不会进入选目标分支。
					if IsKeyWordUnit("flagbearer",enemyCreep) or IsKeyWordUnit("siege",enemyCreep) then
						highestHPTarget = enemyCreep
						break
					-- 然后打远程兵
					elseif IsKeyWordUnit("ranged",enemyCreep) then
						highestHPTarget = enemyCreep
						break
					end
					-- 最后从血量足够的普通兵中选择当前血量最高者，避免空目标解引用
					if enemyMaxHealth > 0
						and enemyHealth / enemyMaxHealth > 0.7
						and (highestHPTarget == nil or enemyHealth > highestHP) then
						highestHP = enemyHealth
						highestHPTarget = enemyCreep
					end
				end
			end
            if highestHPTarget ~= nil and CanCastRumia04OnTarget(highestHPTarget) then
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityRumia04", "ability_item_usage_life_stealer.lua:ConsiderAbilityRumia04:220") end; return BOT_ACTION_DESIRE_HIGH, highestHPTarget
            end
        end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityRumia04", "ability_item_usage_life_stealer.lua:ConsiderAbilityRumia04:224") end; return BOT_ACTION_DESIRE_NONE, nil
end

