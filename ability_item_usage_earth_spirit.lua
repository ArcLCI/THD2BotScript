local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local RoamInitiation = require(GetScriptDirectory() .. "/THDFuncLib/modes/roam/roam_initiation")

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
	
	local item_frock = IsItemAvailable( "item_frock" )
	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_green = IsItemAvailable( "item_horse_green" )
	local item_horse_blue = IsItemAvailable( "item_horse_blue" )
	local item_horse_king = IsItemAvailable( "item_horse_king")
	
	if ( item_ghost~=nil and item_ghost:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemGhost") end; castItemGhostDesire, castItemGhostTarget = ConsiderItemGhost(item_ghost); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemGhostDesire", "ConsiderItemGhost") end
		if ( castItemGhostDesire > 0 ) 
		then
			--print("stun luanch")
			if not UseRescueItem(npcBot,item_ghost,castItemGhostTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_ghost, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:40", "Action_UseAbilityOnEntity", castItemGhostTarget, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemGhostDesire", nil) end) end
			return true
		end
	end

	if ( item_weijin~=nil and item_weijin:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemWeiJin") end; castItemWeijinDesire = ConsiderItemWeiJin(item_weijin); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemWeijinDesire", "ConsiderItemWeiJin") end
		if ( castItemWeijinDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_weijin ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_weijin, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:52", "Action_UseAbility", nil, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemWeijinDesire", nil) end) end
			return
		end
	end
	
	if ( item_slow~=nil and item_slow:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSlow") end; castItemSlowDesire, castItemSlowTarget = ConsiderItemSlow( item_slow ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemSlowDesire", "ConsiderItemSlow") end
		if ( castItemSlowDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnLocation( item_slow, castItemSlowTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_slow, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:62", "Action_UseAbilityOnLocation", castItemSlowTarget, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemSlowDesire", nil) end) end
			return
		end
	end
	if ( item_frock~=nil and item_frock:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemDuQun") end; castItemDuQunDesire = ConsiderItemDuQun(item_frock); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemDuQunDesire", "ConsiderItemDuQun") end
		if ( castItemDuQunDesire > 0 ) 
		then
			npcBot:Action_UseAbility(item_frock); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_frock, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:71", "Action_UseAbility", nil, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemDuQunDesire", nil) end) end
			return
		end
	end
	if ( item_horse_green~=nil and item_horse_green:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseGreen") end; castItemHorseGreenDesire = ConsiderItemHorseGreen(item_horse_green); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemHorseGreenDesire", "ConsiderItemHorseGreen") end
		if ( castItemHorseGreenDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_green ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_green, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:80", "Action_UseAbility", nil, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemHorseGreenDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:90", "Action_UseAbility", nil, "ability_item_usage_earth_spirit.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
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
	ability01 = npcBot:GetAbilityByName( "ability_thdots_Merlin01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_Merlin02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_Merlin03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_Merlin04" )

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	-- gank 先手锁定任务目标，避免物品或其他技能先消耗 Merlin 的控制。
	local initiation = RoamInitiation.GetIntent(npcBot)
	if initiation ~= nil then
		local target = initiation.target
		local castRange = initiation.castRange or (ability01 ~= nil and ability01:GetCastRange() or 0)
		if initiation.abilityName == "ability_thdots_Merlin01"
			and initiation.castMode == 'entity'
			and initiation.status == 'pending'
			and ability01 ~= nil
			and ability01:IsFullyCastable()
			and target ~= nil
			and CanCastMerlin01OnTarget(target)
			and GetUnitToUnitDistance(npcBot, target) <= castRange
		then
			npcBot:Action_UseAbilityOnEntity(ability01, target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_earth_spirit.lua:AbilityUsageThink:124", "Action_UseAbilityOnEntity", target, nil, nil) end) end
			RoamInitiation.MarkIssued(npcBot, ability01:GetName(), target)
			return
		end
		if RoamInitiation.ShouldHoldGenericAction(npcBot) then return end
	end

	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMerlin01") end; cast01Desire, cast01Target = ConsiderAbilityMerlin01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earth_spirit.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityMerlin01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability01 , cast01Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_earth_spirit.lua:AbilityUsageThink:138", "Action_UseAbilityOnEntity", cast01Target, "ability_item_usage_earth_spirit.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMerlin02") end; cast02Desire, cast02Target = ConsiderAbilityMerlin02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earth_spirit.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityMerlin02") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability02, cast02Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_earth_spirit.lua:AbilityUsageThink:145", "Action_UseAbilityOnEntity", cast02Target, "ability_item_usage_earth_spirit.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMerlin04") end; cast04Desire, cast04Target = ConsiderAbilityMerlin04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_earth_spirit.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityMerlin04") end
	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability04, cast04Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_earth_spirit.lua:AbilityUsageThink:152", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_earth_spirit.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastMerlin01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastMerlin02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastMerlin04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityMerlin01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMerlin01", "ability_item_usage_earth_spirit.lua:ConsiderAbilityMerlin01:180") end; return BOT_ACTION_DESIRE_NONE,nil
	end

	-- Get some of its values
	local nCastRange = ability01:GetCastRange()
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK or 
	IsRetreating(npcBot, 'ability_thdots_Merlin01')
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange+100, true, BOT_MODE_NONE )
		local mxcap=0
		local mxTarget=nil
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastMerlin01OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )) 
			then
				local capability = GetCapability(npcEnemy)
				if capability > mxcap then
					mxcap=capability
					mxTarget=npcEnemy
				end
			end
		end
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMerlin01", "ability_item_usage_earth_spirit.lua:ConsiderAbilityMerlin01:202") end; return BOT_ACTION_DESIRE_MODERATE, mxTarget
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMerlin01", "ability_item_usage_earth_spirit.lua:ConsiderAbilityMerlin01:204") end; return BOT_ACTION_DESIRE_NONE,nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityMerlin02()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMerlin02", "ability_item_usage_earth_spirit.lua:ConsiderAbilityMerlin02:216") end; return BOT_ACTION_DESIRE_NONE,nil
	end

	-- Get some of its values
	local nCastRange = ability02:GetCastRange()
	
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, false, BOT_MODE_NONE )
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	
	for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
	do
		if ( CanCastMerlin02OnTarget( npcFriend ) and 
				( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 or
				npcFriend:WasRecentlyDamagedByAnyHero( 1.0 ) or
				IsUnderAttack( npcFriend )
				)
			) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMerlin02", "ability_item_usage_earth_spirit.lua:ConsiderAbilityMerlin02:233") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMerlin02", "ability_item_usage_earth_spirit.lua:ConsiderAbilityMerlin02:237") end; return BOT_ACTION_DESIRE_NONE, nil

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityMerlin04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMerlin04", "ability_item_usage_earth_spirit.lua:ConsiderAbilityMerlin04:250") end; return BOT_ACTION_DESIRE_NONE,nil
	end

	-- Get some of its values
	local nCastRange = ability04:GetCastRange()
	
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange+50, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_thdots_Merlin04') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		local mxcap=0
		local mxTarget=nil
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastMerlin04OnTarget( npcEnemy ) and not IsPossibleIllusion( npcEnemy )) 
			then
				local capability = GetCapability(npcEnemy)
				if capability > mxcap then
					mxcap=capability
					mxTarget=npcEnemy
				end
			end
		end
		
	if #tableNearbyEnemyHeroes > 2 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMerlin04", "ability_item_usage_earth_spirit.lua:ConsiderAbilityMerlin04:272") end; return BOT_ACTION_DESIRE_MODERATE, mxTarget
	end
	
	if #tableNearbyEnemyHeroes > 0 and (
			npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH and(
				(npcBot:GetActiveMode() == BOT_MODE_ATTACK and #tableNearbyEnemyHeroes > 1) or
				IsRetreating(npcBot, 'ability_thdots_Merlin04')
			) 
		) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMerlin04", "ability_item_usage_earth_spirit.lua:ConsiderAbilityMerlin04:281") end; return BOT_ACTION_DESIRE_MODERATE, mxTarget
	end
	

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMerlin04", "ability_item_usage_earth_spirit.lua:ConsiderAbilityMerlin04:285") end; return BOT_ACTION_DESIRE_NONE,nil
end

