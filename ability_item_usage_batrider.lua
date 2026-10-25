local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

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

	local item_doupeng = IsItemAvailable( "item_zun_glasses" )
	local item_slow = IsItemAvailable( "item_zaiezhizhurenxing" ) or
						IsItemAvailable( "item_jiao_shou" )
	local item_xinyan = IsItemAvailable( "item_third_eyes" )
	if ( item_doupeng~=nil and item_doupeng:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemDouPeng") end; castItemDouPengDesire = ConsiderItemDouPeng( item_doupeng ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_batrider.lua:MyItemUsageThink:castItemDouPengDesire", "ConsiderItemDouPeng") end
		if ( castItemDouPengDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_doupeng ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_doupeng, "ability_item_usage_batrider.lua:MyItemUsageThink:27", "Action_UseAbility", nil, "ability_item_usage_batrider.lua:MyItemUsageThink:castItemDouPengDesire", nil) end) end
			return
		end
	end
	
	if ( item_slow~=nil and item_slow:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSlow") end; castItemSlowDesire = ConsiderItemSlow( item_slow ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_batrider.lua:MyItemUsageThink:castItemSlowDesire", "ConsiderItemSlow") end
		if ( castItemSlowDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnLocation( item_slow, npcBot:GetLocation() ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_slow, "ability_item_usage_batrider.lua:MyItemUsageThink:37", "Action_UseAbilityOnLocation", nil, "ability_item_usage_batrider.lua:MyItemUsageThink:castItemSlowDesire", nil) end) end
			return
		end
	end
	
	if ( item_xinyan~=nil and item_xinyan:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemXinYan") end; castItemXinYanDesire, castItemXinYanTarget = ConsiderItemXinYan( item_xinyan ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_batrider.lua:MyItemUsageThink:castItemXinYanDesire", "ConsiderItemXinYan") end
		if ( castItemXinYanDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnEntity( item_xinyan, castItemXinYanTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_xinyan, "ability_item_usage_batrider.lua:MyItemUsageThink:47", "Action_UseAbilityOnEntity", castItemXinYanTarget, "ability_item_usage_batrider.lua:MyItemUsageThink:castItemXinYanDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_seija01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_seija02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_seija03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_seija04" )
	abilityEx = npcBot:GetAbilityByName( "ability_thdots_seijaEx" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySeija01") end; cast01Desire, cast01Location = ConsiderAbilitySeija01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_batrider.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilitySeija01") end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySeija02") end; cast02Desire, cast02Location = ConsiderAbilitySeija02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_batrider.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilitySeija02") end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySeija03") end; cast03Desire, cast03Target = ConsiderAbilitySeija03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_batrider.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilitySeija03") end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySeija04") end; cast04Desire, cast04Location = ConsiderAbilitySeija04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_batrider.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilitySeija04") end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySeijaEx") end; castExDesire, castExTarget = ConsiderAbilitySeijaEx(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_batrider.lua:AbilityUsageThink:castExDesire", "ConsiderAbilitySeijaEx") end
	
	mode04 = 0
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability01 , cast01Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_batrider.lua:AbilityUsageThink:84", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_batrider.lua:AbilityUsageThink:cast01Desire", nil) end) end
	end

	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability02, cast02Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_batrider.lua:AbilityUsageThink:89", "Action_UseAbilityOnLocation", cast02Location, "ability_item_usage_batrider.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ( cast03Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability03 , cast03Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_batrider.lua:AbilityUsageThink:95", "Action_UseAbilityOnEntity", cast03Target, "ability_item_usage_batrider.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

	if ( cast04Desire > 0 ) 
	then
		if mode04 == 0
		then
		npcBot:Action_UseAbilityOnEntity( ability04 , cast04Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_batrider.lua:AbilityUsageThink:103", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_batrider.lua:AbilityUsageThink:cast04Desire", nil) end) end
		else
		npcBot:Action_UseAbilityOnLocation( ability04 , cast04Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_batrider.lua:AbilityUsageThink:105", "Action_UseAbilityOnLocation", cast04Location, "ability_item_usage_batrider.lua:AbilityUsageThink:cast04Desire", nil) end) end
		end
		return
	end
	
	if ( castExDesire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( abilityEx , castExTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityEx, "ability_item_usage_batrider.lua:AbilityUsageThink:112", "Action_UseAbilityOnEntity", castExTarget, "ability_item_usage_batrider.lua:AbilityUsageThink:castExDesire", nil) end) end
		return
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastSeija01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end


function CanCastSeija02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end


function CanCastSeija03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false, { allowMagicImmune = GetBot():HasScepter() })
end

function CanCastSeija04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastSeijaExOnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false, { allowMagicImmune = GetBot():HasScepter() })
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilitySeija01()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija01", "ability_item_usage_batrider.lua:ConsiderAbilitySeija01:149") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	
	local nCastRange = ability01:GetCastRange()

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastMedicine01OnTarget( npcEnemy ) ) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija01", "ability_item_usage_batrider.lua:ConsiderAbilitySeija01:159") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
			end
		end
		
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija01", "ability_item_usage_batrider.lua:ConsiderAbilitySeija01:163") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySeija02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija02", "ability_item_usage_batrider.lua:ConsiderAbilitySeija02:175") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nRadius = ability02:GetSpecialValueInt( "radius" )
	local nCastRange = ability02:GetCastRange()
	local nDamage = ability02:GetAbilityDamage()

	--------------------------------------
	-- Mode based usage
	--------------------------------------

	-- If we're farming and can kill 3+ creeps with LSA
	if ( npcBot:GetActiveMode() == BOT_MODE_FARM ) then
		local locationAoE = CachedFindAoELocation( npcBot, 1, true, false, npcBot:GetLocation(), nCastRange, nRadius, 0, nDamage )

		if ( locationAoE.count >= 3 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija02", "ability_item_usage_batrider.lua:ConsiderAbilitySeija02:192") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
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
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija02", "ability_item_usage_batrider.lua:ConsiderAbilitySeija02:208") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end
	end

		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + nRadius + 200, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy and CanCastMedicine02OnTarget( npcEnemy )  ) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija02", "ability_item_usage_batrider.lua:ConsiderAbilitySeija02:217") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
				
			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) ) 
			then
				if ( CanCastMedicine02OnTarget( npcEnemy ) ) 
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija02", "ability_item_usage_batrider.lua:ConsiderAbilitySeija02:224") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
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
			if ( CanCastMedicine02OnTarget( npcTarget ) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija02", "ability_item_usage_batrider.lua:ConsiderAbilitySeija02:241") end; return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation()
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija02", "ability_item_usage_batrider.lua:ConsiderAbilitySeija02:246") end; return BOT_ACTION_DESIRE_NONE, 0
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilitySeija03()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija03", "ability_item_usage_batrider.lua:ConsiderAbilitySeija03:259") end; return BOT_ACTION_DESIRE_NONE,nil
	end

	-- Get some of its values
	local nCastRange = ability03:GetCastRange()
	
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	
	for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
	do
		if ( CanCastMedicine03OnTarget( npcFriend ) and 
				( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 or
				npcFriend:WasRecentlyDamagedByAnyHero( 1.0 ) or
				IsUnderAttack( npcFriend )
				)
			) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija03", "ability_item_usage_batrider.lua:ConsiderAbilitySeija03:276") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija03", "ability_item_usage_batrider.lua:ConsiderAbilitySeija03:280") end; return BOT_ACTION_DESIRE_NONE, nil

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySeija04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija04", "ability_item_usage_batrider.lua:ConsiderAbilitySeija04:293") end; return BOT_ACTION_DESIRE_NONE,nil
	end

	-- Get some of its values
	local nCastRange = ability04:GetCastRange()
	
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange+100, true, BOT_MODE_NONE )
		local mxcap=0
		local mxTarget=nil
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastMedicine04OnTarget( npcEnemy ) ) 
			then
				local capability = GetCapability(npcEnemy)
				if capability > mxcap then
					mxcap=capability
					mxTarget=npcEnemy
				end
			end
		end
		
	if #tableNearbyEnemyHeroes > 2 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija04", "ability_item_usage_batrider.lua:ConsiderAbilitySeija04:315") end; return BOT_ACTION_DESIRE_MODERATE, mxTarget
	end
	
	if #tableNearbyEnemyHeroes > 0 and (
			npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH and(
				(npcBot:GetActiveMode() == BOT_MODE_ATTACK and #tableNearbyEnemyHeroes > 1) or
				IsRetreating(npcBot, 'ability_thdots_seija04')
			) 
		) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija04", "ability_item_usage_batrider.lua:ConsiderAbilitySeija04:324") end; return BOT_ACTION_DESIRE_MODERATE, mxTarget
	end
	

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySeija04", "ability_item_usage_batrider.lua:ConsiderAbilitySeija04:328") end; return BOT_ACTION_DESIRE_NONE,nil

end

