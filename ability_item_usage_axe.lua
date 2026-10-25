local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local J = require(GetScriptDirectory() ..  "/THDFuncLib/thd_func")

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
	local item_jump = IsItemAvailable( "item_wanmeitiaoyuezhuangzhi" )
	local item_frock = IsItemAvailable( "item_frock" )
	
	if ( item_ghost~=nil and item_ghost:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemGhost") end; castItemGhostDesire, castItemGhostTarget = ConsiderItemGhost(item_ghost); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_axe.lua:MyItemUsageThink:castItemGhostDesire", "ConsiderItemGhost") end
		if ( castItemGhostDesire > 0 ) 
		then
			--print("stun luanch")
			if not UseRescueItem(npcBot,item_ghost,castItemGhostTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_ghost, "ability_item_usage_axe.lua:MyItemUsageThink:33", "Action_UseAbilityOnEntity", castItemGhostTarget, "ability_item_usage_axe.lua:MyItemUsageThink:castItemGhostDesire", nil) end) end
			return true
		end
	end

	if ( item_weijin~=nil and item_weijin:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemWeiJin") end; castItemWeijinDesire = ConsiderItemWeiJin(item_weijin); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_axe.lua:MyItemUsageThink:castItemWeijinDesire", "ConsiderItemWeiJin") end
		if ( castItemWeijinDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_weijin ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_weijin, "ability_item_usage_axe.lua:MyItemUsageThink:45", "Action_UseAbility", nil, "ability_item_usage_axe.lua:MyItemUsageThink:castItemWeijinDesire", nil) end) end
			return
		end
	end
	
	if ( item_frock~=nil and item_frock:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemDuQun") end; castItemDuQunDesire = ConsiderItemDuQun(item_frock); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_axe.lua:MyItemUsageThink:castItemDuQunDesire", "ConsiderItemDuQun") end
		if ( castItemDuQunDesire > 0 ) 
		then
			npcBot:Action_UseAbility(item_frock); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_frock, "ability_item_usage_axe.lua:MyItemUsageThink:55", "Action_UseAbility", nil, "ability_item_usage_axe.lua:MyItemUsageThink:castItemDuQunDesire", nil) end) end
			return
		end
	end
	if ( item_jump~=nil and item_jump:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemJump") end; castItemJumpDesire, castItemJumpTarget = ConsiderItemJump( item_jump ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_axe.lua:MyItemUsageThink:castItemJumpDesire", "ConsiderItemJump") end
		if ( castItemJumpDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnLocation( item_jump, castItemJumpTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_jump, "ability_item_usage_axe.lua:MyItemUsageThink:64", "Action_UseAbilityOnLocation", castItemJumpTarget, "ability_item_usage_axe.lua:MyItemUsageThink:castItemJumpDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_cirno01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_cirno02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_cirno03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_cirno04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityCirno02") end; cast02Desire = ConsiderAbilityCirno02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_axe.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityCirno02") end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityCirno01") end; cast01Desire = ConsiderAbilityCirno01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_axe.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityCirno01") end
	if ( cast01Desire > 0 ) 
	then
		if ( cast02Desire > 0 ) 
		then
			npcBot:ActionPush_UseAbility( ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_axe.lua:AbilityUsageThink:98", "ActionPush_UseAbility", nil, "ability_item_usage_axe.lua:AbilityUsageThink:cast02Desire", nil) end) end
			npcBot:ActionPush_Delay(0.1)
			npcBot:ActionPush_UseAbility( ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_axe.lua:AbilityUsageThink:100", "ActionPush_UseAbility", nil, "ability_item_usage_axe.lua:AbilityUsageThink:cast02Desire", nil) end) end
		else
			npcBot:Action_UseAbility( ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_axe.lua:AbilityUsageThink:102", "Action_UseAbility", nil, "ability_item_usage_axe.lua:AbilityUsageThink:cast02Desire", nil) end) end
		end
		return
	end

	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityCirno03") end; cast03Desire, cast03Location = ConsiderAbilityCirno03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_axe.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityCirno03") end
	if ( cast03Desire > 0 ) 
	then
		if ( cast02Desire > 0 ) 
		then
			npcBot:ActionPush_UseAbility( ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_axe.lua:AbilityUsageThink:113", "ActionPush_UseAbility", nil, "ability_item_usage_axe.lua:AbilityUsageThink:cast02Desire", nil) end) end
			npcBot:ActionPush_Delay(0.2)
			npcBot:ActionPush_UseAbilityOnLocation( ability03, cast03Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_axe.lua:AbilityUsageThink:115", "ActionPush_UseAbilityOnLocation", cast03Location, "ability_item_usage_axe.lua:AbilityUsageThink:cast02Desire", nil) end) end
		else
			npcBot:Action_UseAbilityOnLocation( ability03, cast03Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_axe.lua:AbilityUsageThink:117", "Action_UseAbilityOnLocation", cast03Location, "ability_item_usage_axe.lua:AbilityUsageThink:cast02Desire", nil) end) end
		end
		return
	end

	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityCirno04") end; cast04Desire = ConsiderAbilityCirno04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_axe.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityCirno04") end
	if ( cast04Desire > 0 ) 
	then
		J.QueueUseAbilityThrottled(npcBot, 'cirno_queue_cast04', ability04, 0.8)
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastCirno01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastCirno02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastCirno03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastCirno04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityCirno01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno01", "ability_item_usage_axe.lua:ConsiderAbilityCirno01:158") end; return BOT_ACTION_DESIRE_NONE
	end
	
	-- 统一撤退评估已接管时，只为有效且尚未被充分控制的近身追兵施放范围减速。
	if J.IsRetreating(npcBot, 'ability_thdots_cirno01', { legacyEvasiveManeuvers = true }) then
		local retreatTarget = J.Retreat.GetControlTarget(npcBot, 400, { minimumControlTime = 0.5 })
		if retreatTarget ~= nil then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno01", "ability_item_usage_axe.lua:ConsiderAbilityCirno01:165") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end

	-- Fighting with hero
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 400, true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_cirno01') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil ) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno01", "ability_item_usage_axe.lua:ConsiderAbilityCirno01:176") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno01", "ability_item_usage_axe.lua:ConsiderAbilityCirno01:181") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityCirno02()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno02", "ability_item_usage_axe.lua:ConsiderAbilityCirno02:193") end; return BOT_ACTION_DESIRE_NONE
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno02", "ability_item_usage_axe.lua:ConsiderAbilityCirno02:196") end; return BOT_ACTION_DESIRE_HIGH
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityCirno03()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno03", "ability_item_usage_axe.lua:ConsiderAbilityCirno03:209") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	
	local nCastRange = 800
	local nRadius = 100
	local nDamage = ability03:GetAbilityDamage()
	-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
	local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange-50, nRadius, 0, 0 , {filter = CanCastCirno03OnTarget, allowIllusions = IsRetreating(npcBot, 'ability_thdots_cirno03')})
		if ( locationAoE.count >= 2 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno03", "ability_item_usage_axe.lua:ConsiderAbilityCirno03:217") end; return BOT_ACTION_DESIRE_MODERATE, locationAoE.targetloc
		end

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange-50 , true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastCirno03OnTarget( npcEnemy ) and (not IsPossibleIllusion(npcEnemy) or IsRetreating(npcBot, 'ability_thdots_cirno03')))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno03", "ability_item_usage_axe.lua:ConsiderAbilityCirno03:225") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end
		
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno03", "ability_item_usage_axe.lua:ConsiderAbilityCirno03:229") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityCirno04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno04", "ability_item_usage_axe.lua:ConsiderAbilityCirno04:241") end; return BOT_ACTION_DESIRE_NONE
	end
	if ( J.IsRetreating(npcBot, 'ability_thdots_cirno04') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
	-- Get some of its values
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 500, true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_cirno04') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, 800, false, BOT_MODE_NONE )

		if #tableNearbyEnemyHeroes > 0 and 
		(#tableNearbyEnemyHeroes <= #tableNearbyFriendlyHeroes + 1 or
		#tableNearbyFriendlyHeroes >2) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno04", "ability_item_usage_axe.lua:ConsiderAbilityCirno04:252") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityCirno04", "ability_item_usage_axe.lua:ConsiderAbilityCirno04:255") end; return BOT_ACTION_DESIRE_NONE
end

