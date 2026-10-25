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
	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_green = IsItemAvailable( "item_horse_green" )
	local item_horse_blue = IsItemAvailable( "item_horse_blue" )
	local item_horse_king = IsItemAvailable( "item_horse_king")
	local item_slow = IsItemAvailable( "item_zaiezhizhurenxing" ) or
					IsItemAvailable( "item_jiao_shou" )
	local item_xinyan = IsItemAvailable( "item_third_eyes" )
	local item_morenjingjuan = IsItemAvailable( "item_morenjingjuan" )
	local item_qijizhixing = IsItemAvailable( "item_tuzhushen" ) or IsItemAvailable( "item_qijizhixing" )
	local item_speed = IsItemAvailable( "item_mystia_wings" ) or
					IsItemAvailable( "item_brother_sharp" ) or
					IsItemAvailable( "item_bone_flute" )
	if ( item_xinyan~=nil and item_xinyan:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemXinYan") end; castItemXinYanDesire, castItemXinYanTarget = ConsiderItemXinYan( item_xinyan ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemXinYanDesire", "ConsiderItemXinYan") end
		if ( castItemXinYanDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnEntity( item_xinyan, castItemXinYanTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_xinyan, "ability_item_usage_weaver.lua:MyItemUsageThink:35", "Action_UseAbilityOnEntity", castItemXinYanTarget, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemXinYanDesire", nil) end) end
			return
		end
	end
	
	if ( item_slow~=nil and item_slow:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSlow") end; castItemSlowDesire, castItemSlowTarget = ConsiderItemSlow( item_slow ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemSlowDesire", "ConsiderItemSlow") end
		if ( castItemSlowDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnLocation( item_slow, castItemSlowTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_slow, "ability_item_usage_weaver.lua:MyItemUsageThink:45", "Action_UseAbilityOnLocation", castItemSlowTarget, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemSlowDesire", nil) end) end
			return
		end
	end
	if ( item_morenjingjuan~=nil and item_morenjingjuan:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemRoot") end; castItemMoRenDesire, castItemMoRenTarget = ConsiderItemRoot( item_morenjingjuan ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemMoRenDesire", "ConsiderItemRoot") end
		if ( castItemMoRenDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_morenjingjuan, castItemMoRenTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_morenjingjuan, "ability_item_usage_weaver.lua:MyItemUsageThink:56", "Action_UseAbilityOnEntity", castItemMoRenTarget, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemMoRenDesire", nil) end) end
			return
		end
	end
	if ( item_qijizhixing~=nil and item_qijizhixing:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemQiJiZhiXing") end; castItemQiJjZhiXingDesire, castItemQiJjZhiXingTarget = ConsiderItemQiJiZhiXing(item_qijizhixing); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemQiJjZhiXingDesire", "ConsiderItemQiJiZhiXing") end
		if ( castItemQiJjZhiXingDesire > 0 ) 
		then
			if not UseRescueItem(npcBot,item_qijizhixing,castItemQiJjZhiXingTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_qijizhixing, "ability_item_usage_weaver.lua:MyItemUsageThink:65", "Action_UseAbilityOnEntity", castItemQiJjZhiXingTarget, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemQiJjZhiXingDesire", nil) end) end
			return true
		end
	end
	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_weaver.lua:MyItemUsageThink:74", "Action_UseAbility", nil, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
			return
		end
	end
	if ( item_horse_green~=nil and item_horse_green:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseGreen") end; castItemHorseGreenDesire = ConsiderItemHorseGreen(item_horse_green); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemHorseGreenDesire", "ConsiderItemHorseGreen") end
		if ( castItemHorseGreenDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_green ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_green, "ability_item_usage_weaver.lua:MyItemUsageThink:83", "Action_UseAbility", nil, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemHorseGreenDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_weaver.lua:MyItemUsageThink:93", "Action_UseAbility", nil, "ability_item_usage_weaver.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_lyrica01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_lyrica02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_lyrica03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_lyrica04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLyrica01") end; cast01Desire, cast01Location = ConsiderAbilityLyrica01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_weaver.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityLyrica01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability01 , cast01Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_weaver.lua:AbilityUsageThink:123", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_weaver.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLyrica02") end; cast02Desire, cast02Target = ConsiderAbilityLyrica02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_weaver.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityLyrica02") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability02, cast02Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_weaver.lua:AbilityUsageThink:130", "Action_UseAbilityOnEntity", cast02Target, "ability_item_usage_weaver.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLyrica04") end; cast04Desire, cast04Target = ConsiderAbilityLyrica04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_weaver.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityLyrica04") end
	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability04, cast04Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_weaver.lua:AbilityUsageThink:137", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_weaver.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastLyrica01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastLyrica02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastLyrica04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityLyrica01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLyrica01", "ability_item_usage_weaver.lua:ConsiderAbilityLyrica01:165") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	
	local nCastRange = 500
	local nRadius = ability01:GetSpecialValueInt( "radius" )
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange+200, true, BOT_MODE_NONE )
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	--救人
	if #tableNearbyEnemyHeroes > 0 then
		for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
		do
			if ( npcFriend:GetHealth() < npcFriend:GetMaxHealth()*0.5 and
				( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 
				or npcFriend:WasRecentlyDamagedByAnyHero( 1.0 )
				or IsUnderAttack( npcFriend )
				)
				) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLyrica01", "ability_item_usage_weaver.lua:ConsiderAbilityLyrica01:182") end; return BOT_ACTION_DESIRE_HIGH, npcFriend:GetLocation()
			end
		end
	end
	--追击
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK then
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			local target1 = npcBot:GetTarget()
			if ( target1 == npcEnemy and not IsPossibleIllusion(npcEnemy) and
			GetUnitToUnitDistance(npcBot,npcEnemy)>=400 and
			target1:GetHealth() < target1:GetMaxHealth()*0.3
			) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLyrica01", "ability_item_usage_weaver.lua:ConsiderAbilityLyrica01:196") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end
	end
		--逃命
	if IsRetreating(npcBot, 'ability_thdots_lyrica01') then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLyrica01", "ability_item_usage_weaver.lua:ConsiderAbilityLyrica01:202") end; return BOT_ACTION_DESIRE_HIGH, GetShopLocation(npcBot:GetTeam(),SHOP_HOME)
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLyrica01", "ability_item_usage_weaver.lua:ConsiderAbilityLyrica01:204") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityLyrica02()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLyrica02", "ability_item_usage_weaver.lua:ConsiderAbilityLyrica02:216") end; return BOT_ACTION_DESIRE_NONE,nil
	end

	-- Get some of its values
	local nCastRange = ability02:GetCastRange()
	
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	
	for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
	do
		if ( CanCastLyrica02OnTarget( npcFriend ) and 
				( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 or
				npcFriend:WasRecentlyDamagedByAnyHero( 1.0 ) or
				IsUnderAttack( npcFriend )
				)
			) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLyrica02", "ability_item_usage_weaver.lua:ConsiderAbilityLyrica02:233") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLyrica02", "ability_item_usage_weaver.lua:ConsiderAbilityLyrica02:237") end; return BOT_ACTION_DESIRE_NONE, nil

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityLyrica04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLyrica04", "ability_item_usage_weaver.lua:ConsiderAbilityLyrica04:250") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 900, true, BOT_MODE_NONE )
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, 550, false, BOT_MODE_NONE )
	
	if #tableNearbyEnemyHeroes > 0 then
		for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
		do
			if ( npcFriend:GetHealth() < npcFriend:GetMaxHealth()*0.3 and
				( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 
				or npcFriend:WasRecentlyDamagedByAnyHero( 1.0 )
				or IsUnderAttack( npcFriend )
				)
				) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLyrica04", "ability_item_usage_weaver.lua:ConsiderAbilityLyrica04:265") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
			end
		end
	end
		
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLyrica04", "ability_item_usage_weaver.lua:ConsiderAbilityLyrica04:270") end; return BOT_ACTION_DESIRE_NONE, nil

end

