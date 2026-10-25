local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0
castExDesire = 0

last_time = 0
function MyItemUsageThink()
	
	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end
	local item_horse_red = IsItemAvailable( "item_horse_red" )
	local item_horse_green = IsItemAvailable( "item_horse_green" )
	local item_horse_blue = IsItemAvailable( "item_horse_blue" )
	local item_horse_king = IsItemAvailable( "item_horse_king")
	item_stun = IsItemAvailable( "item_yuetufensuijvren" )
	if item_stun == nil then
		item_stun = IsItemAvailable( "item_pocket_watch" )
	end
	
	if ( item_stun~=nil and item_stun:IsFullyCastable() )
	then 
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; castItemStunDesire, castItemStunTarget = ConsiderItemStun(item_stun); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_pangolier.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 ) 
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_stun, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stun, "ability_item_usage_pangolier.lua:MyItemUsageThink:35", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_pangolier.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end
	
	if ( item_horse_green~=nil and item_horse_green:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseGreen") end; castItemHorseGreenDesire = ConsiderItemHorseGreen(item_horse_green); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_pangolier.lua:MyItemUsageThink:castItemHorseGreenDesire", "ConsiderItemHorseGreen") end
		if ( castItemHorseGreenDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_green ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_green, "ability_item_usage_pangolier.lua:MyItemUsageThink:45", "Action_UseAbility", nil, "ability_item_usage_pangolier.lua:MyItemUsageThink:castItemHorseGreenDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_pangolier.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 ) 
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_pangolier.lua:MyItemUsageThink:55", "Action_UseAbility", nil, "ability_item_usage_pangolier.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_flandrev2_01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_flandrev2_02" )
	ability3A = npcBot:GetAbilityByName( "ability_thdots_flandrev2_04" )
	ability3B = npcBot:GetAbilityByName( "ability_thdots_flandrev2_05" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_flandrev2_06" )
	abilityEx = npcBot:GetAbilityByName( "ability_thdots_flandrev2_wanbaochui" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityFlandrev201") end; cast01Desire, cast01Target = ConsiderAbilityFlandrev201(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_pangolier.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityFlandrev201") end
	if ( cast01Desire > 0 ) 
	then
		if not npcBot:HasModifier("modifier_ability_thdots_flandrev2_01_change") then
			npcBot:Action_UseAbilityOnEntity( ability01, cast01Target ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_pangolier.lua:AbilityUsageThink:89", "Action_UseAbilityOnEntity", cast01Target, "ability_item_usage_pangolier.lua:AbilityUsageThink:cast01Desire", nil) end) end
		else
			npcBot:Action_UseAbility( ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_pangolier.lua:AbilityUsageThink:91", "Action_UseAbility", nil, "ability_item_usage_pangolier.lua:AbilityUsageThink:cast01Desire", nil) end) end
		end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityFlandrev202") end; cast02Desire = ConsiderAbilityFlandrev202(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_pangolier.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityFlandrev202") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability02 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_pangolier.lua:AbilityUsageThink:99", "Action_UseAbility", nil, "ability_item_usage_pangolier.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityFlandrev203") end; cast3ADesire, cast3BDesire = ConsiderAbilityFlandrev203(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_pangolier.lua:AbilityUsageThink:cast3ADesire", "ConsiderAbilityFlandrev203") end
	if ( cast3ADesire > cast3BDesire ) then
		last_time = GameTime()
		npcBot:Action_UseAbility( ability3A ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability3A, "ability_item_usage_pangolier.lua:AbilityUsageThink:106", "Action_UseAbility", nil, "ability_item_usage_pangolier.lua:AbilityUsageThink:cast3ADesire", nil) end) end
		return
	elseif ( cast3ADesire < cast3BDesire ) then
		last_time = GameTime()
		npcBot:Action_UseAbility( ability3B ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability3B, "ability_item_usage_pangolier.lua:AbilityUsageThink:110", "Action_UseAbility", nil, "ability_item_usage_pangolier.lua:AbilityUsageThink:cast3ADesire", nil) end) end
		return
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityFlandrev204") end; cast04Desire, cast04Target = ConsiderAbilityFlandrev204(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_pangolier.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityFlandrev204") end
	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability04, cast04Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_pangolier.lua:AbilityUsageThink:117", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_pangolier.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end
	if npcBot:HasScepter() then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityFlandrev2Ex") end; castExDesire = ConsiderAbilityFlandrev2Ex(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_pangolier.lua:AbilityUsageThink:castExDesire", "ConsiderAbilityFlandrev2Ex") end
		if ( castExDesire > 0 ) 
		then
			npcBot:Action_UseAbility( abilityEx ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityEx, "ability_item_usage_pangolier.lua:AbilityUsageThink:124", "Action_UseAbility", nil, "ability_item_usage_pangolier.lua:AbilityUsageThink:castExDesire", nil) end) end
		end
		return
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastFlandrev201OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastFlandrev204OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false, { allowMagicImmune = true })
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityFlandrev201()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev201", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev201:148") end; return BOT_ACTION_DESIRE_NONE, nil
	end
	
	--local nCastRange = ability01:GetCastRange()
	local nCastRange = npcBot:GetAttackRange() * 0.7

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( CanCastFlandrev201OnTarget( npcEnemy ) ) 
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev201", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev201:159") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
		end
	end
		
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev201", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev201:163") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityFlandrev202()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev202", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev202:175") end; return BOT_ACTION_DESIRE_NONE
	end
	local nCastRange = 180 + ability02:GetLevel()*30
	if ( npcBot:GetActiveMode() == BOT_MODE_GANK or npcBot:GetActiveMode() == BOT_MODE_ATTACK ) 
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil ) 
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev202", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev202:185") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev202", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev202:189") end; return BOT_ACTION_DESIRE_NONE
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityFlandrev203()

	local npcBot = GetBot()

	-- Make sure it's castable
	if (not ability3A:IsFullyCastable()) or (not ability3B:IsFullyCastable())
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev203", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev203:202") end; return BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_NONE
	end
	
	local least_interval = 1
	if npcBot:GetLevel() >= 15 then
		least_interval = 0.5
	end
	
	local Is3AOn = npcBot:HasModifier("modifier_ability_thdots_flandrev2_04")
	local Is3BOn = npcBot:HasModifier("modifier_ability_thdots_flandrev2_05")
	local nCastRange = npcBot:GetAttackRange()
	
	--切换瞬间就会掉血 所以当开着一个的时候就等一等再切
	if Is3AOn or Is3BOn then
		if GameTime() - last_time < 2 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev203", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev203:217") end; return BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_NONE
		end
	end
	
	--挨打开3A
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
	if (npcBot:WasRecentlyDamagedByAnyHero(least_interval) or IsUnderAttack(npcBot,true)) and #tableNearbyEnemyHeroes > 0 then
		-- print("flandrev2 3A")
		-- print(Is3AOn, Is3BOn)
		if not Is3AOn then	
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev203", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev203:227") end; return BOT_ACTION_DESIRE_HIGH, BOT_ACTION_DESIRE_NONE
		end
	end
	
	--打人开3B
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
	local Target = npcBot:GetTarget()
		if ( Target == npcEnemy ) 
		then
			local TargetDistance = GetUnitToUnitDistance(npcBot, Target)
			if TargetDistance <= nCastRange then --能打着，开3B
				-- print("flandrev2 3B")
				-- print(Is3AOn, Is3BOn)
				if not Is3BOn then						
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev203", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev203:242") end; return BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_HIGH
				end
			end
		end
	end
	
	--无所谓开着哪个
	if npcBot:GetLevel() >= 25 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev203", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev203:250") end; return BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_NONE
	end
	--关闭所有
	if not (#tableNearbyEnemyHeroes > 0) then
		-- print("flandrev2 3C")
		-- print(Is3AOn, Is3BOn)
		if Is3AOn then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev203", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev203:257") end; return BOT_ACTION_DESIRE_HIGH, BOT_ACTION_DESIRE_NONE
		elseif Is3BOn then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev203", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev203:259") end; return BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_HIGH
		else
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev203", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev203:261") end; return BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_NONE
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev203", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev203:264") end; return BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityFlandrev204()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev204", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev204:276") end; return BOT_ACTION_DESIRE_NONE, nil
	end
	
	local nCastRange = 850

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange, true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( CanCastFlandrev204OnTarget( npcEnemy ) ) 
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev204", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev204:286") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
		end
	end
		
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev204", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev204:290") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityFlandrev2Ex()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not abilityEx:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev2Ex", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev2Ex:302") end; return BOT_ACTION_DESIRE_NONE
	end
	
	local nCastRangeEnemy = 800
	local nCastRangeFriend = 1200
	
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRangeEnemy, true, BOT_MODE_NONE )
	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRangeFriend, false, BOT_MODE_NONE )
	
	if not (#tableNearbyFriendlyHeroes > 0) and #tableNearbyEnemyHeroes > 2 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev2Ex", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev2Ex:312") end; return BOT_ACTION_DESIRE_HIGH
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityFlandrev2Ex", "ability_item_usage_pangolier.lua:ConsiderAbilityFlandrev2Ex:314") end; return BOT_ACTION_DESIRE_NONE
end
