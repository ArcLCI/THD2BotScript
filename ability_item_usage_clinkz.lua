local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")

----------------------------------------------------------------------------------------------------

function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_rocket = IsItemAvailable( "item_rocket" ) or
					IsItemAvailable( "item_rocket_2" ) or
					IsItemAvailable( "item_rocket_3" ) or
					IsItemAvailable( "item_rocket_4" ) or
					IsItemAvailable( "item_rocket_5" )
	local item_yukkuri_stick = IsItemAvailable( "item_yukkuri_stick" )

	--红魔火箭判定
	if ( item_rocket~=nil and item_rocket:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; castItemStunDesire, castItemStunTarget = ConsiderItemStun( item_rocket ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_clinkz.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_rocket, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_rocket, "ability_item_usage_clinkz.lua:MyItemUsageThink:26", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_clinkz.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end

	--油库里杖判定
	if ( item_yukkuri_stick~=nil and item_yukkuri_stick:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemYukkuriStick") end; castItemYukkuriStickDesire, castItemYukkuriStickTarget = ConsiderItemYukkuriStick( item_yukkuri_stick ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_clinkz.lua:MyItemUsageThink:castItemYukkuriStickDesire", "ConsiderItemYukkuriStick") end
		if ( castItemYukkuriStickDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_yukkuri_stick, castItemYukkuriStickTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_yukkuri_stick, "ability_item_usage_clinkz.lua:MyItemUsageThink:37", "Action_UseAbilityOnEntity", castItemYukkuriStickTarget, "ability_item_usage_clinkz.lua:MyItemUsageThink:castItemYukkuriStickDesire", nil) end) end
			return
		end
	end

end
----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end

	MyItemUsageThink()
	if ConsiderNeutralItems() then return end

	
	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability01 = npcBot:GetAbilityByName( "ability_thdots_wriggle01" )
	ability02 = npcBot:GetAbilityByName( "death_prophet_exorcism" )
	--ability03 = npcBot:GetAbilityByName( "ability_thdots_wriggle03" )
	--ability04 = npcBot:GetAbilityByName( "ability_thdots_wriggle04" )

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityWriggle01") end; cast01Desire = ConsiderAbilityWriggle01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_clinkz.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityWriggle01") end

	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbility( ability01 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_clinkz.lua:AbilityUsageThink:73", "Action_UseAbility", nil, "ability_item_usage_clinkz.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityWriggle02") end; cast02Desire = ConsiderAbilityWriggle02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_clinkz.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityWriggle02") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbility( ability02 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_clinkz.lua:AbilityUsageThink:80", "Action_UseAbility", nil, "ability_item_usage_clinkz.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------
function CanCastWriggle01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilityWriggle01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityWriggle01", "ability_item_usage_clinkz.lua:ConsiderAbilityWriggle01:99") end; return BOT_ACTION_DESIRE_NONE
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 800 , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcEnemy ~= nil )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityWriggle01", "ability_item_usage_clinkz.lua:ConsiderAbilityWriggle01:107") end; return BOT_ACTION_DESIRE_NONE
		end

	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityWriggle01", "ability_item_usage_clinkz.lua:ConsiderAbilityWriggle01:112") end; return BOT_ACTION_DESIRE_HIGH

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityWriggle02()
	-- Wriggle uses native death_prophet_exorcism here. In THI it can spawn
	-- dota_death_prophet_exorcism_spirit entities outside map bounds, so bots
	-- should not cast it until the ability is replaced with a safe custom implementation.
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityWriggle02", "ability_item_usage_clinkz.lua:ConsiderAbilityWriggle02:122") end; return BOT_ACTION_DESIRE_NONE
end
