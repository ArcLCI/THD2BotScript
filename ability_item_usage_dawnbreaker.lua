local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0

last_time = 0
function MyItemUsageThink()
	
	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	item_stun = IsItemAvailable( "item_yuetufensuijvren" )
	if item_stun == nil then
		item_stun = IsItemAvailable( "item_pocket_watch" )
	end
	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_green = IsItemAvailable( "item_horse_green" )
	local item_horse_blue = IsItemAvailable( "item_horse_blue" )
	local item_horse_king = IsItemAvailable( "item_horse_king")
	
	if ( item_stun~=nil and item_stun:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; castItemStunDesire, castItemStunTarget = ConsiderItemStun(item_stun); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dawnbreaker.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_stun, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stun, "ability_item_usage_dawnbreaker.lua:MyItemUsageThink:35", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_dawnbreaker.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end
	
	if ( item_horse_green~=nil and item_horse_green:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseGreen") end; castItemHorseGreenDesire = ConsiderItemHorseGreen(item_horse_green); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dawnbreaker.lua:MyItemUsageThink:castItemHorseGreenDesire", "ConsiderItemHorseGreen") end
		if ( castItemHorseGreenDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_green ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_green, "ability_item_usage_dawnbreaker.lua:MyItemUsageThink:45", "Action_UseAbility", nil, "ability_item_usage_dawnbreaker.lua:MyItemUsageThink:castItemHorseGreenDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dawnbreaker.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_dawnbreaker.lua:MyItemUsageThink:55", "Action_UseAbility", nil, "ability_item_usage_dawnbreaker.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_miko01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_miko02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_miko03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_miko04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMiko01") end; cast01Desire, cast01Location = ConsiderAbilityMiko01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dawnbreaker.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityMiko01") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability01, cast01Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_dawnbreaker.lua:AbilityUsageThink:85", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_dawnbreaker.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityMiko02") end; cast02Desire = ConsiderAbilityMiko02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_dawnbreaker.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityMiko02") end
	if ( cast02Desire > 0 ) 
	then
		last_time = GameTime()
		npcBot:Action_UseAbility( ability02 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_dawnbreaker.lua:AbilityUsageThink:93", "Action_UseAbility", nil, "ability_item_usage_dawnbreaker.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end
	--[[
	cast04Desire, cast04Target = ConsiderAbilityMiko04()

	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability04, cast04Target)
		return
	end
	--]]
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastMiko01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end


function CanCastMiko02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end


function CanCastMiko04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityMiko01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() or IsYugi04NoDisplacementActive(npcBot) )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko01", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko01:131") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	
	local nCastRange = 600
	local nRadius = 300
	
	if npcBot:GetLevel() >= 25 then
		nRadius = 600
	end
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 50, true, BOT_MODE_NONE )
	
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK or npcBot:GetActiveMode() == BOT_MODE_GANK then
		-- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
		local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius, 1, 0 , {filter = CanCastMiko01OnTarget})
		if ( locationAoE.count >= 2 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko01", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko01:145") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end

		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( CanCastMiko01OnTarget( npcEnemy ) and not IsPossibleIllusion(npcEnemy)) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko01", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko01:152") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end
	end
	if IsSeriouslyRetreating(npcBot, 'ability_thdots_miko01') then
		local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 50, false, BOT_MODE_NONE )
		if not (#tableNearbyFriendlyHeroes > 0) and npcBot:GetHealth() < npcBot:GetMaxHealth()*0.3 then
			local v_shop = GetShopLocation(npcBot:GetTeam(),SHOP_HOME)
			local v_target = - npcBot:GetLocation() + v_shop
			local dis = GetUnitToLocationDistance( npcBot,v_shop)
			local v_final = v_target/dis * nCastRange + npcBot:GetLocation()
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko01", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko01:163") end; return BOT_ACTION_DESIRE_HIGH, v_final
		else
			for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
			do
				if ( CanCastMiko01OnTarget( npcEnemy ) and not IsPossibleIllusion(npcEnemy) ) 
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko01", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko01:169") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
				end
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko01", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko01:174") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityMiko02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko02", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko02:186") end; return BOT_ACTION_DESIRE_NONE
	end
	
	if GameTime() - last_time < 1.5 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko02", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko02:190") end; return BOT_ACTION_DESIRE_NONE
	end
	
	local IsToggleOn = npcBot:HasModifier("modifier_ability_miko02_aura")
	--on 回蓝很高或仙人模式时，无条件开启,且不执行之后的判断(else里的return)
	if npcBot:GetLevel() >= 20 or npcBot:GetManaRegen() >= 32 then
		if not IsToggleOn then --没开就开
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko02", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko02:197") end; return BOT_ACTION_DESIRE_HIGH
		else --开了就不管了
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko02", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko02:199") end; return BOT_ACTION_DESIRE_NONE
		end
	end
	
	if npcBot:GetMana() < 150 then
		if IsToggleOn then --off 没蓝了
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko02", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko02:205") end; return BOT_ACTION_DESIRE_HIGH
		end
	end
	
	--根据实际情况判断是否要开启
	--大逻辑内的小循环还是不要写else，不然两个return之后的代码就失效了
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK or npcBot:GetActiveMode() == BOT_MODE_GANK then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1000, true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_miko02') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		if #tableNearbyEnemyHeroes > 0 and npcBot:GetMana() >= npcBot:GetMaxMana()* 0.6 then
			if not IsToggleOn then --on 周围有人且蓝还够
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko02", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko02:215") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
		if not (#tableNearbyEnemyHeroes > 0) and npcBot:GetMana() <= npcBot:GetMaxMana()* 0.4 then
			if IsToggleOn then --off 周围没人且快没蓝了
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko02", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko02:220") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end
	
	if IsRetreating(npcBot, 'ability_thdots_miko02') then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1000, true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_miko02') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		if #tableNearbyEnemyHeroes > 0 then --周围有人追杀
			if not IsToggleOn then --on 没开就开
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko02", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko02:229") end; return BOT_ACTION_DESIRE_HIGH
			end
		else --周围没人追杀
			if IsToggleOn then --off 别跑了，没人追
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko02", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko02:233") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko02", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko02:237") end; return BOT_ACTION_DESIRE_NONE
end


----------------------------------------------------------------------------------------------------


----------------------------------------------------------------------------------------------------

function ConsiderAbilityMiko04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko04", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko04:253") end; return BOT_ACTION_DESIRE_NONE, nil
	end
	
	for _,npcFriend in pairs(UnitScan.Units(UNIT_LIST_ALLIED_HEROES))
	do
		if ( npcFriend~=nil )
		then
			if ( npcFriend:IsAlive())
			then
				if ( CanCastMiko04OnTarget( npcFriend ) and npcFriend:GetHealth() < npcFriend:GetMaxHealth()*0.3 and
				( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 
				or npcFriend:WasRecentlyDamagedByAnyHero( 1.0 )
				or IsUnderAttack( npcFriend )))
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko04", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko04:267") end; return BOT_ACTION_DESIRE_HIGH, npcFriend
				end
			end
		end
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityMiko04", "ability_item_usage_dawnbreaker.lua:ConsiderAbilityMiko04:273") end; return BOT_ACTION_DESIRE_NONE, nil
	
end


