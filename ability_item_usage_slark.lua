local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local Retreat = require(GetScriptDirectory()..'/THDFuncLib/modes/retreat/aba_retreat')

----------------------------------------------------------------------------------------------------

local cast01Desire,cast02Desire,castFantasyDesire,cast04Desire = 0,0,0,0
local ability01,ability02,abilityFantasy,ability04,cast01Location,cast02Target,castFantasyLocation

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_stun = IsItemAvailable( "item_yuetufensuijvren" )
	if item_stun == nil then
		item_stun = IsItemAvailable( "item_pocket_watch" )
	end
	local item_dragon_star = IsItemAvailable( "item_dragon_star" )
	local item_blue = IsItemAvailable("item_yatagarasu") or IsItemAvailable("item_yueyaomishi")

	if (item_blue~=nil and item_blue:IsFullyCastable())
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemBlue") end; local castItemBlueDesire = ConsiderItemBlue(item_blue); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_slark.lua:MyItemUsageThink:castItemBlueDesire", "ConsiderItemBlue") end
		if ( castItemBlueDesire > 0 )
		then
			npcBot:Action_UseAbility(item_blue); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_blue, "ability_item_usage_slark.lua:MyItemUsageThink:29", "Action_UseAbility", nil, "ability_item_usage_slark.lua:MyItemUsageThink:castItemBlueDesire", nil) end) end
			return
		end
	end
	if ( item_stun~=nil and item_stun:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; local castItemStunDesire, castItemStunTarget = ConsiderItemStun(item_stun); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_slark.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_stun, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stun, "ability_item_usage_slark.lua:MyItemUsageThink:40", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_slark.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end
	if (item_dragon_star~=nil and item_dragon_star:IsFullyCastable()) then
        local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, 450, false, BOT_MODE_NONE )
        if (npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH and #tableNearbyFriendlyHeroes > 0) or IsSeriouslyRetreating(npcBot) then
            npcBot:Action_UseAbility(item_dragon_star); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_dragon_star, "ability_item_usage_slark.lua:MyItemUsageThink:47", "Action_UseAbility", nil, nil, nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_aya01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_aya02" )
	abilityFantasy = npcBot:GetAbilityByName( "aya_fantasy" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_aya04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityAya01") end; cast01Desire, cast01Location = ConsiderAbilityAya01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_slark.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityAya01") end
	if ( cast01Desire > 0 ) then
		npcBot:Action_UseAbilityOnLocation( ability01, cast01Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_slark.lua:AbilityUsageThink:75", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_slark.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityAya02") end; cast02Desire, cast02Target = ConsiderAbilityAya02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_slark.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityAya02") end
	if ( cast02Desire > 0 ) then
		npcBot:Action_UseAbilityOnEntity( ability02 , cast02Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_slark.lua:AbilityUsageThink:81", "Action_UseAbilityOnEntity", cast02Target, "ability_item_usage_slark.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityAyaFantasy") end; castFantasyDesire, castFantasyLocation = ConsiderAbilityAyaFantasy(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_slark.lua:AbilityUsageThink:castFantasyDesire", "ConsiderAbilityAyaFantasy") end
	if castFantasyDesire > 0 then
		npcBot:Action_UseAbilityOnLocation( abilityFantasy, castFantasyLocation ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityFantasy, "ability_item_usage_slark.lua:AbilityUsageThink:87", "Action_UseAbilityOnLocation", castFantasyLocation, "ability_item_usage_slark.lua:AbilityUsageThink:castFantasyDesire", nil) end) end
		return
	end


	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityAya04") end; cast04Desire = ConsiderAbilityAya04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_slark.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityAya04") end

	if ( cast04Desire > 0 ) then
		npcBot:Action_UseAbility( ability04 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_slark.lua:AbilityUsageThink:95", "Action_UseAbility", nil, "ability_item_usage_slark.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastAya01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, true, { allowMagicImmune = true })
end

function CanCastAya02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, true)
end

function CanCastAya04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false, { allowMagicImmune = true })
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityAya01()

	local npcBot = GetBot()

	if not ability01:IsFullyCastable() or IsYugi04NoDisplacementActive(npcBot) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya01", "ability_item_usage_slark.lua:ConsiderAbilityAya01:122") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local nLevel = ability01:GetLevel()
	local nCastRange = 300*nLevel + 300
	local nDamage = 50*nLevel + 30
	local nRadius = ability01:GetSpecialValueFloat("damage_radius")
	local nAheadDis = 0
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100, true, BOT_MODE_NONE )
		-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
		local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange - 200, nRadius, 0, 0, {filter = CanCastAya01OnTarget, shape = 'line', lineFromCaster = true, length = nCastRange})
		if npcBot:HasModifier("modifier_thdots_aya04_blink") and locationAoE.count >0
		and GetUnitToLocationDistance(npcBot, locationAoE.targetloc) > 0 then
			nAheadDis = 300
			local vAhead = (locationAoE.targetloc - npcBot:GetLocation())/GetUnitToLocationDistance(npcBot,locationAoE.targetloc)
			local finalPoint = locationAoE.targetloc + vAhead * nAheadDis
			if CountEnemyHeroCandidatesAtLocation(npcBot, finalPoint, nRadius, 0,
				{origin = npcBot:GetLocation(), castRange = nCastRange, shape = "line", lineFromCaster = true, length = nCastRange, filter = CanCastAya01OnTarget}) <= 0 then
				return BOT_ACTION_DESIRE_NONE, nil
			end
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya01", "ability_item_usage_slark.lua:ConsiderAbilityAya01:136") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc + (vAhead * nAheadDis)
		end
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if npcBot:GetTarget() == npcEnemy and CanCastAya01OnTarget(npcEnemy) then
				nAheadDis = 175
				local vAhead = (npcEnemy:GetLocation() - npcBot:GetLocation())/GetUnitToUnitDistance(npcEnemy,npcBot)
				if npcBot:HasModifier("modifier_thdots_aya04_blink") then
					nAheadDis = 350
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya01", "ability_item_usage_slark.lua:ConsiderAbilityAya01:145") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation() + (vAhead * nAheadDis)
				end
				if GetHP(npcEnemy) < 0.25 and math.abs(npcEnemy:GetFacing() - npcBot:GetFacing()) < 45 then
					local vEnemyFacing = Vector(math.sin(math.rad(npcEnemy:GetFacing())),math.cos(math.rad(npcEnemy:GetFacing())))
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya01", "ability_item_usage_slark.lua:ConsiderAbilityAya01:149") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation() + (vEnemyFacing * nAheadDis)
				end
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya01", "ability_item_usage_slark.lua:ConsiderAbilityAya01:151") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation() + (vAhead * nAheadDis)
			end
		end
	end

	if (IsSeriouslyRetreating(npcBot, 'ability_thdots_aya01') and not npcBot:HasModifier("modifier_fountain_aura_buff")) then
		local v_home = GetAncient(npcBot:GetTeam()):GetLocation()
		local v_target = ( v_home - npcBot:GetLocation() ) / GetUnitToLocationDistance( npcBot, v_home)
		local v_final = npcBot:GetLocation() + v_target * nCastRange
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya01", "ability_item_usage_slark.lua:ConsiderAbilityAya01:160") end; return BOT_ACTION_DESIRE_HIGH, v_final
	end

	if ( npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_BOT or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_BOT )
	then
		local tableNearbylanecreeps = npcBot:GetNearbyLaneCreeps(750,true)
		if tableNearbylanecreeps ~= nil and #tableNearbylanecreeps >= 3
        then
            if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya01", "ability_item_usage_slark.lua:ConsiderAbilityAya01:173") end; return BOT_ACTION_DESIRE_HIGH, GetCenterOfUnits(tableNearbylanecreeps)
        end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya01", "ability_item_usage_slark.lua:ConsiderAbilityAya01:177") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityAyaFantasy()
	local npcBot = GetBot()
	local nCastRange = 1200
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
	local tableTrueHeros = {}
	if not abilityFantasy:IsFullyCastable() then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAyaFantasy", "ability_item_usage_slark.lua:ConsiderAbilityAyaFantasy:188") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	for _, npcEnemy in pairs(tableNearbyEnemyHeroes) do
		if not IsPossibleIllusion(npcEnemy) then
			table.insert(tableTrueHeros, npcEnemy)
		end
	end

	-- 只有统一撤退框架确认原始风险且技能确实可用时，才把幻想风靡作为保命位移。
	if Retreat.ShouldPrepareDefense(npcBot, 'aya_fantasy') then
		local home = GetAncient(npcBot:GetTeam()):GetLocation()
		local distance = GetUnitToLocationDistance(npcBot, home)
		if distance > 1 then
			local direction = (home - npcBot:GetLocation()) / distance
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAyaFantasy", "ability_item_usage_slark.lua:ConsiderAbilityAyaFantasy:202") end; return BOT_ACTION_DESIRE_HIGH, npcBot:GetLocation() + direction * math.min(1000, nCastRange)
		end
	end

	if npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH and #tableTrueHeros > 2 then
		local vLocation = GetCenterOfUnits(tableTrueHeros)
		if GetUnitToLocationDistance(npcBot,vLocation) < 900 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAyaFantasy", "ability_item_usage_slark.lua:ConsiderAbilityAyaFantasy:209") end; return BOT_ACTION_DESIRE_HIGH, vLocation
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAyaFantasy", "ability_item_usage_slark.lua:ConsiderAbilityAyaFantasy:212") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityAya04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya04", "ability_item_usage_slark.lua:ConsiderAbilityAya04:224") end; return BOT_ACTION_DESIRE_NONE
	end

	-- If we're seriously retreating, or attack
	if IsSeriouslyRetreating(npcBot, 'ability_thdots_aya04') then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya04", "ability_item_usage_slark.lua:ConsiderAbilityAya04:229") end; return BOT_ACTION_DESIRE_MODERATE
	end

	-- If we're seriously retreating, or attack
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_VERYHIGH )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya04", "ability_item_usage_slark.lua:ConsiderAbilityAya04:235") end; return BOT_ACTION_DESIRE_MODERATE
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya04", "ability_item_usage_slark.lua:ConsiderAbilityAya04:238") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityAya02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya02", "ability_item_usage_slark.lua:ConsiderAbilityAya02:251") end; return BOT_ACTION_DESIRE_NONE,nil
	end

	-- Get some of its values
	local nCastRange = ability02:GetCastRange()

	-- If we're seriously attacking
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if CanCastAya02OnTarget( npcEnemy ) then
				if ( not npcEnemy:HasModifier("modifier_thdots_aya02_buff") )
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya02", "ability_item_usage_slark.lua:ConsiderAbilityAya02:266") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
				else
					local mf_index = npcEnemy:GetModifierByName("modifier_thdots_aya02_buff")
					if( npcEnemy:GetModifierRemainingDuration(mf_index) < 4.0 ) then
						if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya02", "ability_item_usage_slark.lua:ConsiderAbilityAya02:270") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
					end
				end
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityAya02", "ability_item_usage_slark.lua:ConsiderAbilityAya02:276") end; return BOT_ACTION_DESIRE_NONE, nil
end
