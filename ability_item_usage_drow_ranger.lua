local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_green = IsItemAvailable( "item_horse_green" )
	local item_horse_king = IsItemAvailable( "item_horse_king")

	if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; local castItemHorseRedDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_drow_ranger.lua:MyItemUsageThink:castItemHorseRedDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseRedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_red ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_drow_ranger.lua:MyItemUsageThink:22", "Action_UseAbility", nil, "ability_item_usage_drow_ranger.lua:MyItemUsageThink:castItemHorseRedDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; local castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_drow_ranger.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_drow_ranger.lua:MyItemUsageThink:32", "Action_UseAbility", nil, "ability_item_usage_drow_ranger.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
			return
		end
	end

end

----------------------------------------------------------------------------------------------------

Cast01Desire = 0
Cast02Desire = 0
Cast03Desire = 0
Cast04Desire = 0

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	MyItemUsageThink()
	if ConsiderNeutralItems() then return end

	
	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	Ability01 = npcBot:GetAbilityByName( "ability_thdots_koishi01" )
	Ability04 = npcBot:GetAbilityByName( "ability_thdots_koishi04" )
	AbilityEx = npcBot:GetAbilityByName( "phantom_assassin_blur" )


	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityKoishi01") end; Cast01Desire = ConsiderAbilityKoishi01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_drow_ranger.lua:AbilityUsageThink:Cast01Desire", "ConsiderAbilityKoishi01") end
	if ( Cast01Desire > 0 )
	then
		npcBot:Action_UseAbility( Ability01 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, Ability01, "ability_item_usage_drow_ranger.lua:AbilityUsageThink:68", "Action_UseAbility", nil, "ability_item_usage_drow_ranger.lua:AbilityUsageThink:Cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityKoishiEx") end; CastExDesire = ConsiderAbilityKoishiEx(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_drow_ranger.lua:AbilityUsageThink:CastExDesire", "ConsiderAbilityKoishiEx") end
	if ( CastExDesire > 0 )
	then
		npcBot:Action_UseAbility( AbilityEx ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, AbilityEx, "ability_item_usage_drow_ranger.lua:AbilityUsageThink:75", "Action_UseAbility", nil, "ability_item_usage_drow_ranger.lua:AbilityUsageThink:CastExDesire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityKoishi04") end; Cast04Desire = ConsiderAbilityKoishi04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_drow_ranger.lua:AbilityUsageThink:Cast04Desire", "ConsiderAbilityKoishi04") end
	if ( Cast04Desire > 0 )
	then
		if ( AbilityEx ~= nil and AbilityEx:IsFullyCastable() )
		then
			npcBot:Action_UseAbility( AbilityEx ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, AbilityEx, "ability_item_usage_drow_ranger.lua:AbilityUsageThink:84", "Action_UseAbility", nil, "ability_item_usage_drow_ranger.lua:AbilityUsageThink:Cast04Desire", nil) end) end
		end

		npcBot:Action_UseAbility( Ability04 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, Ability04, "ability_item_usage_drow_ranger.lua:AbilityUsageThink:87", "Action_UseAbility", nil, "ability_item_usage_drow_ranger.lua:AbilityUsageThink:Cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityKoishi01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( Ability01 == nil or not Ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi01", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi01:102") end; return BOT_ACTION_DESIRE_NONE
	end

	local tableNearbyHeroes = CachedGetNearbyHeroes( npcBot, 1000, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_thdots_koishi01') then tableNearbyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyHeroes) end
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK then
		if (#tableNearbyHeroes < 5 and #tableNearbyHeroes >= 2) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi01", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi01:108") end; return BOT_ACTION_DESIRE_MODERATE
		elseif #tableNearbyHeroes >= 1 and #tableNearbyHeroes < 3 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi01", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi01:110") end; return BOT_ACTION_DESIRE_HIGH
		else
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi01", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi01:112") end; return BOT_ACTION_DESIRE_NONE
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi01", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi01:116") end; return BOT_ACTION_DESIRE_NONE
end

function ConsiderAbilityKoishiEx()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( AbilityEx == nil or not AbilityEx:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishiEx", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishiEx:126") end; return BOT_ACTION_DESIRE_NONE
	end

	if IsRetreating(npcBot, 'phantom_assassin_blur')
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 800, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishiEx", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishiEx:136") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishiEx", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishiEx:141") end; return BOT_ACTION_DESIRE_NONE

end

function ConsiderAbilityKoishi04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not Ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi04", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi04:152") end; return BOT_ACTION_DESIRE_NONE
	end

	TableNearbyEnemyHeroes1300 = CachedGetNearbyHeroes( npcBot, 1300, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_thdots_koishi04') then TableNearbyEnemyHeroes1300 = GetEnemyHeroCandidates(npcBot, TableNearbyEnemyHeroes1300) end
	TableNearbyEnemyHeroes800 = CachedGetNearbyHeroes( npcBot, 800, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_thdots_koishi04') then TableNearbyEnemyHeroes800 = GetEnemyHeroCandidates(npcBot, TableNearbyEnemyHeroes800) end

	if ( npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_BOT  )
	then
		local tableNearbyEnemyBarracks = npcBot:GetNearbyBarracks( 800, true )
		if #tableNearbyEnemyBarracks > 0 then
			if #TableNearbyEnemyHeroes1300 > 1 then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi04", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi04:165") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end

	if IsRetreating(npcBot, 'ability_thdots_koishi04')
	then
		if npcBot:GetHealth() > npcBot:GetMaxHealth() * 0.3 then
			if #TableNearbyEnemyHeroes800 >= 3 then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi04", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi04:174") end; return BOT_ACTION_DESIRE_MODERATE
			end
			for _,npcEnemy in pairs( TableNearbyEnemyHeroes800 )
			do
				if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) )
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi04", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi04:180") end; return BOT_ACTION_DESIRE_MODERATE
				end
			end
		end
	end

	if #TableNearbyEnemyHeroes1300 > 4 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi04", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi04:187") end; return BOT_ACTION_DESIRE_MODERATE
	end
	if #TableNearbyEnemyHeroes800 > 3 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi04", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi04:190") end; return BOT_ACTION_DESIRE_MODERATE
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityKoishi04", "ability_item_usage_drow_ranger.lua:ConsiderAbilityKoishi04:192") end; return BOT_ACTION_DESIRE_NONE

end

