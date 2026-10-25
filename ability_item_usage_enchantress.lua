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

	local item_root = IsItemAvailable( "item_tentacle" )
	
	if ( item_root~=nil and item_root:IsFullyCastable() )
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemRoot") end; castItemRootDesire, castItemRootTarget = ConsiderItemRoot( item_root ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_enchantress.lua:MyItemUsageThink:castItemRootDesire", "ConsiderItemRoot") end
		if ( castItemRootDesire > 0 ) 
		then
			npcBot:Action_UseAbilityOnEntity( item_root, castItemRootTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_root, "ability_item_usage_enchantress.lua:MyItemUsageThink:26", "Action_UseAbilityOnEntity", castItemRootTarget, "ability_item_usage_enchantress.lua:MyItemUsageThink:castItemRootDesire", nil) end) end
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

	ability01 = npcBot:GetAbilityByName( "ability_thdots_youmu2_01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_youmu2_02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_youmu2_03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_youmu2_04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYoumu201") end; cast01Desire, cast01Location = ConsiderAbilityYoumu201(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_enchantress.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityYoumu201") end
	if ( cast01Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnLocation( ability01 , cast01Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_enchantress.lua:AbilityUsageThink:57", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_enchantress.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYoumu202") end; cast02Desire = ConsiderAbilityYoumu202(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_enchantress.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityYoumu202") end
	if ( cast02Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_enchantress.lua:AbilityUsageThink:64", "Action_UseAbility", nil, "ability_item_usage_enchantress.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYoumu203") end; cast03Desire = ConsiderAbilityYoumu203(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_enchantress.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityYoumu203") end
	if ( cast03Desire > 0 ) 
	then
		npcBot:Action_UseAbility( ability03 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_enchantress.lua:AbilityUsageThink:71", "Action_UseAbility", nil, "ability_item_usage_enchantress.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYoumu204") end; cast04Desire, cast04Target = ConsiderAbilityYoumu204(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_enchantress.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityYoumu204") end
	
	if ( cast04Desire > 0 ) 
	then
		npcBot:Action_UseAbilityOnEntity( ability04 , cast04Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_enchantress.lua:AbilityUsageThink:79", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_enchantress.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastYoumu201OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end


function CanCastYoumu202OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end


function CanCastYoumu203OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastYoumu204OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityYoumu201()
	
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu201", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu201:113") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	-- Get some of its values
	local nRadius = 300
	local nCastRange = 900
	local nDamage = 100 + ability01:GetLevel() * 50
	--attack mode
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH ) 
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy and CanCastYoumu201OnTarget( npcEnemy ) and not IsPossibleIllusion(npcEnemy) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu201", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu201:127") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
			end
		end
	end
	-- Can kill enemy hero
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( not IsPossibleIllusion(npcEnemy) and nDamage > npcEnemy:GetHealth() )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu201", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu201:137") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
		end
	end
	if ( npcBot:GetActiveMode() == BOT_MODE_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_TEAM_ROAM or
		 npcBot:GetActiveMode() == BOT_MODE_GANK or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_ALLY ) 
	then
		local npcTarget = npcBot:GetTarget()
		if ( npcTarget ~= nil ) 
		then
			if (CanCastYoumu201OnTarget(npcTarget) and not IsPossibleIllusion(npcTarget) and GetUnitToUnitDistance(npcBot,npcTarget)>800)
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu201", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu201:150") end; return BOT_ACTION_DESIRE_HIGH, npcTarget:GetLocation()
			end
		end
	end
	if (IsRetreating(npcBot, 'ability_thdots_youmu2_01') and
	npcBot:GetHealth() < npcBot:GetMaxHealth()*0.3) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu201", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu201:156") end; return BOT_ACTION_DESIRE_HIGH, GetShopLocation(npcBot:GetTeam(),SHOP_HOME)
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu201", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu201:158") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityYoumu202()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu202", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu202:170") end; return BOT_ACTION_DESIRE_NONE
	end
	
	if npcBot:GetLevel() < 6
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu202", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu202:175") end; return BOT_ACTION_DESIRE_NONE
	end
	
	if IsUnderAttack(npcBot,true) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu202", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu202:179") end; return BOT_ACTION_DESIRE_HIGH
	end
	
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu202", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu202:182") end; return BOT_ACTION_DESIRE_NONE
end


----------------------------------------------------------------------------------------------------

function ConsiderAbilityYoumu203()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu203", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu203:195") end; return BOT_ACTION_DESIRE_NONE
	end

	-- Get some of its values
	local nCastRange = 300

	local tableNearbyEnemyHeroes = npcBot:GetNearbyHeroes(nCastRange, true, BOT_MODE_NONE )
	-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
	if not IsRetreating(npcBot, 'ability_thdots_youmu2_03') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcEnemy ~= nil ) 
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu203", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu203:206") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu203", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu203:209") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityYoumu204()


	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() ) 
	then 
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu204", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu204:222") end; return BOT_ACTION_DESIRE_NONE, nil
	end
	
	local nCastRange = 300
	if npcBot:GetLevel() >= 30
	then
		nCastRange = 1300
	end
	
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE ) 
	then	
		local tableNearbyEnemyHeroes = npcBot:GetNearbyHeroes(nCastRange, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if (CanCastYoumu204OnTarget( npcEnemy ) and not IsPossibleIllusion(npcEnemy))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu204", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu204:238") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu204", "ability_item_usage_enchantress.lua:ConsiderAbilityYoumu204:242") end; return BOT_ACTION_DESIRE_NONE, nil
end


