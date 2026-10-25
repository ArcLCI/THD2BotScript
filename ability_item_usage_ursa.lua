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
	
	local item_feixiangjian = IsItemAvailable( "item_feixiangjian" )
	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_green = IsItemAvailable( "item_horse_green" )
	local item_horse_blue = IsItemAvailable( "item_horse_blue" )
	local item_horse_king = IsItemAvailable( "item_horse_king")
	
	item_stun = IsItemAvailable( "item_yuetufensuijvren" )
	if item_stun == nil then
		item_stun = IsItemAvailable( "item_pocket_watch" )
	end
	
	if ( item_feixiangjian~=nil and item_feixiangjian:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemFeiXiangJian") end; castItemFeiXiangJianDesire, castItemFeiXiangJianTarget = ConsiderItemFeiXiangJian( item_feixiangjian ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ursa.lua:MyItemUsageThink:castItemFeiXiangJianDesire", "ConsiderItemFeiXiangJian") end
		if ( castItemFeiXiangJianDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnEntity( item_feixiangjian, castItemFeiXiangJianTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_feixiangjian, "ability_item_usage_ursa.lua:MyItemUsageThink:34", "Action_UseAbilityOnEntity", castItemFeiXiangJianTarget, "ability_item_usage_ursa.lua:MyItemUsageThink:castItemFeiXiangJianDesire", nil) end) end
			return
		end
	end
	
	if ( item_horse_green~=nil and item_horse_green:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseGreen") end; castItemHorseGreenDesire = ConsiderItemHorseGreen(item_horse_green); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ursa.lua:MyItemUsageThink:castItemHorseGreenDesire", "ConsiderItemHorseGreen") end
		if ( castItemHorseGreenDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_green ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_green, "ability_item_usage_ursa.lua:MyItemUsageThink:44", "Action_UseAbility", nil, "ability_item_usage_ursa.lua:MyItemUsageThink:castItemHorseGreenDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ursa.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_ursa.lua:MyItemUsageThink:54", "Action_UseAbility", nil, "ability_item_usage_ursa.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
			return
		end
	end

	if ( item_stun~=nil and item_stun:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; castItemStunDesire, castItemStunTarget = ConsiderItemStun(item_stun); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ursa.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_stun, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stun, "ability_item_usage_ursa.lua:MyItemUsageThink:66", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_ursa.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end
end

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	MyItemUsageThink()
	if ConsiderNeutralItems() then return end

	
	local npcBot = GetBot()
	
	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdotsr_Nazrin01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdotsr_Nazrin02" )
	ability04 = npcBot:GetAbilityByName( "ability_thdotsr_Nazrin04" )

	-- Consider using each ability

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityNazrin01") end; cast01Desire = ConsiderAbilityNazrin01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ursa.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityNazrin01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability01 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_ursa.lua:AbilityUsageThink:94", "Action_UseAbility", nil, "ability_item_usage_ursa.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityNazrin02") end; cast02Desire, cast02Target = ConsiderAbilityNazrin02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ursa.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityNazrin02") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability02 , cast02Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_ursa.lua:AbilityUsageThink:101", "Action_UseAbilityOnEntity", cast02Target, "ability_item_usage_ursa.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityNazrin04") end; cast04Desire, cast04Target = ConsiderAbilityNazrin04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ursa.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityNazrin04") end
	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability04 , cast04Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_ursa.lua:AbilityUsageThink:108", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_ursa.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastNazrin02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastNazrin04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityNazrin01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() or IsYugi04NoDisplacementActive(npcBot) )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin01", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin01:133") end; return BOT_ACTION_DESIRE_NONE
	end
	
	local nCastRange = 800
	
	if (((npcBot:GetActiveMode() == BOT_MODE_ATTACK and IsEnemyHeroCandidate(npcBot:GetTarget(), npcBot)) or
			IsRetreating(npcBot, 'ability_thdotsr_Nazrin01') )
			and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH ) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin01", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin01:141") end; return BOT_ACTION_DESIRE_HIGH
	end
	
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	if #tableNearbyFriendlyHeroes > 0 then
		for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
		do
			if ( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 
				or npcFriend:WasRecentlyDamagedByAnyHero( 1.0 )
				or IsUnderAttack( npcFriend,true )
				) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin01", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin01:152") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end
	
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:GetTarget() == npcEnemy and not IsPossibleIllusion( npcEnemy )) 
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin01", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin01:162") end; return BOT_ACTION_DESIRE_HIGH
		end
		
		if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) and not IsPossibleIllusion( npcEnemy )) 
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin01", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin01:167") end; return BOT_ACTION_DESIRE_MODERATE
		end
		
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin01", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin01:172") end; return BOT_ACTION_DESIRE_NONE
	
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityNazrin02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin02", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin02:184") end; return BOT_ACTION_DESIRE_NONE, nil
	end
	local nRadius = 300
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK then
		local tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, CachedGetNearbyHeroes( npcBot, nRadius , true, BOT_MODE_NONE ))
		if #tableNearbyEnemyHeroes > 0 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin02", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin02:190") end; return BOT_ACTION_DESIRE_HIGH, npcBot
		end
	end
	
	local nCastRange = 500
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )	
	for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
	do
		if ( CanCastNazrin02OnTarget( npcFriend ) and 
			( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 or
			npcFriend:WasRecentlyDamagedByAnyHero( 1.0 ) or
			IsUnderAttack( npcFriend,true )))
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin02", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin02:203") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin02", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin02:206") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------
function ConsiderAbilityNazrin04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin04", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin04:217") end; return BOT_ACTION_DESIRE_NONE, nil
	end
	
	local nCastRange = 750
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE ) 
	then	
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if (CanCastNazrin04OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin04", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin04:228") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityNazrin04", "ability_item_usage_ursa.lua:ConsiderAbilityNazrin04:232") end; return BOT_ACTION_DESIRE_NONE, nil
end
