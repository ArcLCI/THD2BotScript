local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0
cast05Desire = 0

function MyItemUsageThink()
	
	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_slow = IsItemAvailable( "item_zaiezhizhurenxing" ) or
					IsItemAvailable( "item_jiao_shou" )
	local item_rocket = IsItemAvailable( "item_rocket" ) or
					IsItemAvailable( "item_rocket_2" ) or
					IsItemAvailable( "item_rocket_3" ) or
					IsItemAvailable( "item_rocket_4" ) or
					IsItemAvailable( "item_rocket_5" )
	local item_ghost = IsItemAvailable( "item_ghost_balloon" )
	local item_weijin = IsItemAvailable( "item_xuenvdeweijin" )
	local item_jump = IsItemAvailable( "item_wanmeitiaoyuezhuangzhi" )
	
	if ( item_slow~=nil and item_slow:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSlow") end; castItemSlowDesire, castItemSlowTarget = ConsiderItemSlow( item_slow ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_death_prophet.lua:MyItemUsageThink:castItemSlowDesire", "ConsiderItemSlow") end
		if ( castItemSlowDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnLocation( item_slow, castItemSlowTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_slow, "ability_item_usage_death_prophet.lua:MyItemUsageThink:35", "Action_UseAbilityOnLocation", castItemSlowTarget, "ability_item_usage_death_prophet.lua:MyItemUsageThink:castItemSlowDesire", nil) end) end
			return
		end
	end
	
	if ( item_rocket~=nil and item_rocket:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; castItemStunDesire, castItemStunTarget = ConsiderItemStun( item_rocket ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_death_prophet.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnEntity( item_rocket, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_rocket, "ability_item_usage_death_prophet.lua:MyItemUsageThink:45", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_death_prophet.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end
	
	if ( item_ghost~=nil and item_ghost:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemGhost") end; castItemGhostDesire, castItemGhostTarget = ConsiderItemGhost(item_ghost); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_death_prophet.lua:MyItemUsageThink:castItemGhostDesire", "ConsiderItemGhost") end
		if ( castItemGhostDesire > 0 ) 
		then
			--print("stun luanch")
			if not UseRescueItem(npcBot,item_ghost,castItemGhostTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_ghost, "ability_item_usage_death_prophet.lua:MyItemUsageThink:57", "Action_UseAbilityOnEntity", castItemGhostTarget, "ability_item_usage_death_prophet.lua:MyItemUsageThink:castItemGhostDesire", nil) end) end
			return true
		end
	end

	if ( item_weijin~=nil and item_weijin:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemWeiJin") end; castItemWeijinDesire = ConsiderItemWeiJin(item_weijin); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_death_prophet.lua:MyItemUsageThink:castItemWeijinDesire", "ConsiderItemWeiJin") end
		if ( castItemWeijinDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_weijin ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_weijin, "ability_item_usage_death_prophet.lua:MyItemUsageThink:69", "Action_UseAbility", nil, "ability_item_usage_death_prophet.lua:MyItemUsageThink:castItemWeijinDesire", nil) end) end
			return
		end
	end
	
	if ( item_jump~=nil and item_jump:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemJump") end; castItemJumpDesire, castItemJumpTarget = ConsiderItemJump( item_jump ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_death_prophet.lua:MyItemUsageThink:castItemJumpDesire", "ConsiderItemJump") end
		if ( castItemJumpDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnLocation( item_jump, castItemJumpTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_jump, "ability_item_usage_death_prophet.lua:MyItemUsageThink:79", "Action_UseAbilityOnLocation", castItemJumpTarget, "ability_item_usage_death_prophet.lua:MyItemUsageThink:castItemJumpDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_shion_01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_shion_02" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_shion_04" )
	ability05 = npcBot:GetAbilityByName( "ability_thdots_shion_05" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityShion01") end; cast01Desire = ConsiderAbilityShion01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_death_prophet.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityShion01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_death_prophet.lua:AbilityUsageThink:109", "Action_UseAbility", nil, "ability_item_usage_death_prophet.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityShion02") end; cast02Desire = ConsiderAbilityShion02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_death_prophet.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityShion02") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_death_prophet.lua:AbilityUsageThink:116", "Action_UseAbility", nil, "ability_item_usage_death_prophet.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityShion04") end; cast04Desire, cast04Target = ConsiderAbilityShion04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_death_prophet.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityShion04") end
	
	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability04 , cast04Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_death_prophet.lua:AbilityUsageThink:124", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_death_prophet.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastShion04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityShion01()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShion01", "ability_item_usage_death_prophet.lua:ConsiderAbilityShion01:144") end; return BOT_ACTION_DESIRE_NONE
	end
	
	-- Fighting or Retreating with hero
	local tableNearbyEnemyHeroes = npcBot:GetNearbyHeroes( 700, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_thdots_shion_01') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcEnemy ~= nil ) 
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShion01", "ability_item_usage_death_prophet.lua:ConsiderAbilityShion01:153") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end
	
	if npcBot:HasModifier("modifier_ability_thdots_shion_04_caster")
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShion01", "ability_item_usage_death_prophet.lua:ConsiderAbilityShion01:159") end; return BOT_ACTION_DESIRE_MODERATE
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShion01", "ability_item_usage_death_prophet.lua:ConsiderAbilityShion01:162") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityShion02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShion02", "ability_item_usage_death_prophet.lua:ConsiderAbilityShion02:174") end; return BOT_ACTION_DESIRE_NONE
	end
	
	if npcBot:HasModifier("modifier_ability_thdots_shion_04_caster")
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShion02", "ability_item_usage_death_prophet.lua:ConsiderAbilityShion02:179") end; return BOT_ACTION_DESIRE_MODERATE
	end
	
	
	local tableNearbyEnemyHeroes = npcBot:GetNearbyHeroes(300, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_thdots_shion_02') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcEnemy ~= nil ) 
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShion02", "ability_item_usage_death_prophet.lua:ConsiderAbilityShion02:188") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShion02", "ability_item_usage_death_prophet.lua:ConsiderAbilityShion02:191") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityShion04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShion04", "ability_item_usage_death_prophet.lua:ConsiderAbilityShion04:203") end; return BOT_ACTION_DESIRE_NONE,nil
	end
--[[	
	if npcBot:HasModifier("modifier_ability_thdots_shion_04_caster")
	then
		return BOT_ACTION_DESIRE_NONE,nil
	end
--]]	
	-- Get some of its values
	local nCastRange = 300
	if npcBot:GetLevel() >= 20
	then
		nCastRange = 700
	end
	
	local tableNearbyEnemyHeroes = npcBot:GetNearbyHeroes(nCastRange, true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( CanCastShion04OnTarget( npcEnemy ) and not IsPossibleIllusion(npcEnemy) )
		then
			if ability01:IsFullyCastable() then 
				npcBot:Action_UseAbility( ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_death_prophet.lua:ConsiderAbilityShion04:224", "Action_UseAbility", nil, nil, nil) end) end
			end
			if ability02:IsFullyCastable() then 
				npcBot:Action_UseAbility( ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_death_prophet.lua:ConsiderAbilityShion04:227", "Action_UseAbility", nil, nil, nil) end) end
			end
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShion04", "ability_item_usage_death_prophet.lua:ConsiderAbilityShion04:229") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
		end
	end	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityShion04", "ability_item_usage_death_prophet.lua:ConsiderAbilityShion04:232") end; return BOT_ACTION_DESIRE_NONE,nil
end

