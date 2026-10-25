local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0


function MyItemUsageThink()
	
	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end
	

	local item_ghost = IsItemAvailable( "item_ghost_balloon" )
	local item_weijin = IsItemAvailable( "item_xuenvdeweijin" )
	
	local item_slow = IsItemAvailable( "item_zaiezhizhurenxing" ) or
					IsItemAvailable( "item_jiao_shou" )
	local item_xinyan = IsItemAvailable( "item_third_eyes" )
	local item_speed = IsItemAvailable( "item_mystia_wings" ) or
					IsItemAvailable( "item_brother_sharp" ) or
					IsItemAvailable( "item_bone_flute" )	
	if ( item_xinyan~=nil and item_xinyan:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemXinYan") end; castItemXinYanDesire, castItemXinYanTarget = ConsiderItemXinYan( item_xinyan ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_oracle.lua:MyItemUsageThink:castItemXinYanDesire", "ConsiderItemXinYan") end
		if ( castItemXinYanDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnEntity( item_xinyan, castItemXinYanTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_xinyan, "ability_item_usage_oracle.lua:MyItemUsageThink:36", "Action_UseAbilityOnEntity", castItemXinYanTarget, "ability_item_usage_oracle.lua:MyItemUsageThink:castItemXinYanDesire", nil) end) end
			return
		end
	end
	
	if ( item_ghost~=nil and item_ghost:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemGhost") end; castItemGhostDesire, castItemGhostTarget = ConsiderItemGhost(item_ghost); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_oracle.lua:MyItemUsageThink:castItemGhostDesire", "ConsiderItemGhost") end
		if ( castItemGhostDesire > 0 ) 
		then
			--print("stun luanch")
			if not UseRescueItem(npcBot,item_ghost,castItemGhostTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_ghost, "ability_item_usage_oracle.lua:MyItemUsageThink:48", "Action_UseAbilityOnEntity", castItemGhostTarget, "ability_item_usage_oracle.lua:MyItemUsageThink:castItemGhostDesire", nil) end) end
			return true
		end
	end

	if ( item_weijin~=nil and item_weijin:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemWeiJin") end; castItemWeijinDesire = ConsiderItemWeiJin(item_weijin); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_oracle.lua:MyItemUsageThink:castItemWeijinDesire", "ConsiderItemWeiJin") end
		if ( castItemWeijinDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_weijin ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_weijin, "ability_item_usage_oracle.lua:MyItemUsageThink:60", "Action_UseAbility", nil, "ability_item_usage_oracle.lua:MyItemUsageThink:castItemWeijinDesire", nil) end) end
			return
		end
	end
	
	if ( item_slow~=nil and item_slow:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSlow") end; castItemSlowDesire, castItemSlowTarget = ConsiderItemSlow( item_slow ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_oracle.lua:MyItemUsageThink:castItemSlowDesire", "ConsiderItemSlow") end
		if ( castItemSlowDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnLocation( item_slow, castItemSlowTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_slow, "ability_item_usage_oracle.lua:MyItemUsageThink:70", "Action_UseAbilityOnLocation", castItemSlowTarget, "ability_item_usage_oracle.lua:MyItemUsageThink:castItemSlowDesire", nil) end) end
			return
		end
	end
	
	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_oracle.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 or cast04Desire > 0) 
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_oracle.lua:MyItemUsageThink:80", "Action_UseAbility", nil, "ability_item_usage_oracle.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
			return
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
	if ( npcBot:IsHexed() or npcBot:IsStunned() ) then return end
	
	ability01 = npcBot:GetAbilityByName( "ability_thdotsr_star01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdotsr_star02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdotsr_star03" )

	--ability01 = npcBot:GetAbilityInSlot( 0 )
	--ability02 = npcBot:GetAbilityInSlot( 1 )
	--ability03 = npcBot:GetAbilityInSlot( 2 )
	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityStar01") end; cast01Desire, cast01Location = ConsiderAbilityStar01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_oracle.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityStar01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability01 , cast01Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_oracle.lua:AbilityUsageThink:113", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_oracle.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityStar02") end; cast02Desire, cast02Target = ConsiderAbilityStar02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_oracle.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityStar02") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability02, cast02Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_oracle.lua:AbilityUsageThink:120", "Action_UseAbilityOnEntity", cast02Target, "ability_item_usage_oracle.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityStar03") end; cast03Desire = ConsiderAbilityStar03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_oracle.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityStar03") end

	if ( cast03Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability03); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_oracle.lua:AbilityUsageThink:128", "Action_UseAbility", nil, "ability_item_usage_oracle.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastStar01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastStar02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastStar03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

----------------------------------------------------------------------------------------------------

local function ShouldChainStar01(bot, target)
	-- 多目标与原二技能优先级仍由调用者保留；仅单目标直放检查接控。
	if IsRetreating(bot, ability01:GetName()) or target:IsChanneling() or IsTeleporting(target) then return true end
	local damage = (ability01:GetSpecialValueInt('base_damage')
		+ bot:GetAttributeValue(ATTRIBUTE_INTELLECT) * ability01:GetSpecialValueFloat('int_scale')) * (1 + bot:GetSpellAmp())
	if J.CanKillTarget(target, damage, DAMAGE_TYPE_MAGICAL) then return true end
	return Control.Evaluate(target, { impactDelay = ability01:GetCastPoint() + 0.57 }).decision == 'ALLOW'
end

local function ShouldChainStar02(bot, target)
	-- Q/W 准备齐全时保留原组合起手；定身不能被当作通用引导打断。
	if ability01:IsFullyCastable() or IsRetreating(bot, ability02:GetName()) then return true end
	return Control.Evaluate(target, { dimension = 'movement', impactDelay = ability02:GetCastPoint() }).decision == 'ALLOW'
end

function ConsiderAbilityStar01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityStar01", "ability_item_usage_oracle.lua:ConsiderAbilityStar01:172") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	
	local nCastRange = ability01:GetCastRange()
	local nRadius = ability01:GetSpecialValueInt( "radius" )
	local nTime = 0.57
	local locationAoE = CachedFindAoELocation( npcBot, 1, true, true, npcBot:GetLocation(), nCastRange, nRadius, nTime, 0 )
		if ( locationAoE.count >= 2 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityStar01", "ability_item_usage_oracle.lua:ConsiderAbilityStar01:180") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastStar01OnTarget( npcEnemy ) and ShouldChainStar01(npcBot, npcEnemy) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityStar01", "ability_item_usage_oracle.lua:ConsiderAbilityStar01:188") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end
		
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityStar01", "ability_item_usage_oracle.lua:ConsiderAbilityStar01:192") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityStar02()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityStar02", "ability_item_usage_oracle.lua:ConsiderAbilityStar02:204") end; return BOT_ACTION_DESIRE_NONE, nil
	end
	
	local nCastRange = ability02:GetCastRange()

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastStar02OnTarget( npcEnemy ) and ShouldChainStar02(npcBot, npcEnemy) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityStar02", "ability_item_usage_oracle.lua:ConsiderAbilityStar02:214") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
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
			if ( CanCastStar02OnTarget( npcTarget ) and ShouldChainStar02(npcBot, npcTarget) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityStar02", "ability_item_usage_oracle.lua:ConsiderAbilityStar02:230") end; return BOT_ACTION_DESIRE_HIGH, npcTarget
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityStar02", "ability_item_usage_oracle.lua:ConsiderAbilityStar02:235") end; return BOT_ACTION_DESIRE_NONE, nil
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityStar03()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityStar03", "ability_item_usage_oracle.lua:ConsiderAbilityStar03:248") end; return BOT_ACTION_DESIRE_NONE
	else
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityStar03", "ability_item_usage_oracle.lua:ConsiderAbilityStar03:250") end; return BOT_ACTION_DESIRE_HIGH
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityStar03", "ability_item_usage_oracle.lua:ConsiderAbilityStar03:252") end; return BOT_ACTION_DESIRE_NONE

end

