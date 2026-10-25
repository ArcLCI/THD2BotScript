local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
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

	local item_jump = IsItemAvailable( "item_wanmeitiaoyuezhuangzhi" )
	local item_yuemianjidongzhuangzhi = IsItemAvailable( "item_yuemianjidongzhuangzhi" )
	item_stun = IsItemAvailable( "item_yuetufensuijvren" )
	if item_stun == nil then
		item_stun = IsItemAvailable( "item_pocket_watch" )
	end
	local item_root = IsItemAvailable( "item_morenjingjuan" )
	if item_root == nil then
		item_root = IsItemAvailable( "item_tentacle" )
	end
	local item_stand = IsItemAvailable( "item_dummy_doll1" )

	if ( item_stand~=nil and item_stand:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStand") end; castItemStandDesire = ConsiderItemStand( item_stand ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_centaur.lua:MyItemUsageThink:castItemStandDesire", "ConsiderItemStand") end
		if ( castItemStandDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbility( item_stand ); Actions.Protect(npcBot,item_stand,0.2); npcBot.THD_YugiItemUntil=DotaTime()+0.2; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stand, "ability_item_usage_centaur.lua:MyItemUsageThink:39", "Action_UseAbility", nil, "ability_item_usage_centaur.lua:MyItemUsageThink:castItemStandDesire", nil) end) end
			return true
		end
	end

	if ( item_jump~=nil and item_jump:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemJump") end; castItemJumpDesire, castItemJumpTarget = ConsiderItemJump( item_jump ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_centaur.lua:MyItemUsageThink:castItemJumpDesire", "ConsiderItemJump") end
		if ( castItemJumpDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_jump, castItemJumpTarget); Actions.Protect(npcBot,item_jump,0.2); npcBot.THD_YugiItemUntil=DotaTime()+0.2; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_jump, "ability_item_usage_centaur.lua:MyItemUsageThink:49", "Action_UseAbilityOnLocation", castItemJumpTarget, "ability_item_usage_centaur.lua:MyItemUsageThink:castItemJumpDesire", nil) end) end
			return true
		end
	end
	if ( item_root~=nil and item_root:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemRoot") end; castItemRootDesire, castItemRootTarget = ConsiderItemRoot( item_root ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_centaur.lua:MyItemUsageThink:castItemRootDesire", "ConsiderItemRoot") end
		if ( castItemRootDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_root, castItemRootTarget ); Actions.Protect(npcBot,item_root,0.2); npcBot.THD_YugiItemUntil=DotaTime()+0.2; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_root, "ability_item_usage_centaur.lua:MyItemUsageThink:60", "Action_UseAbilityOnEntity", castItemRootTarget, "ability_item_usage_centaur.lua:MyItemUsageThink:castItemRootDesire", nil) end) end
			return true
		end
	end

	if ( item_stun~=nil and item_stun:IsFullyCastable() )
	then
		--print("stun item exist")
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; castItemStunDesire, castItemStunTarget = ConsiderItemStun(item_stun); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_centaur.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 )
		then
			--print("stun luanch")
			npcBot:Action_UseAbilityOnEntity( item_stun, castItemStunTarget ); Actions.Protect(npcBot,item_stun,0.2); npcBot.THD_YugiItemUntil=DotaTime()+0.2; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_stun, "ability_item_usage_centaur.lua:MyItemUsageThink:72", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_centaur.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return true
		end
	end

--大推逻辑
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 500, true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcEnemy ~= nil
		and item_yuemianjidongzhuangzhi~=nil
		and item_yuemianjidongzhuangzhi:IsFullyCastable()
		and SafeHasModifier(npcEnemy, "modifier_thdots_yugi04_think_interval" ))
		then
			npcBot:Action_UseAbilityOnEntity( item_yuemianjidongzhuangzhi, npcEnemy ); Actions.Protect(npcBot,item_yuemianjidongzhuangzhi,0.2); npcBot.THD_YugiItemUntil=DotaTime()+0.2; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_yuemianjidongzhuangzhi, "ability_item_usage_centaur.lua:MyItemUsageThink:86", "Action_UseAbilityOnEntity", npcEnemy, nil, nil) end) end
			return true
		end
	end

end

local function TryRoamInitiation(npcBot, ability02, initiation)
	if initiation == nil
		or initiation.abilityName ~= "centaur_hoof_stomp"
		or initiation.castMode ~= 'no_target'
		or (initiation.status ~= 'pending' and initiation.status ~= 'pending_move')
		or ability02 == nil
		or not ability02:IsFullyCastable()
		or initiation.target == nil
	then
		return false
	end

	local target = initiation.target
	local castRange = initiation.castRange or 315
	local distance = GetUnitToUnitDistance(npcBot, target)
	local jump = IsItemAvailable("item_wanmeitiaoyuezhuangzhi")
	local jumpRange = 0
	if jump ~= nil and jump:IsFullyCastable() then
		if jump.GetCastRange ~= nil then jumpRange = jump:GetCastRange() or 0 end
		if jumpRange <= 0 then jumpRange = 1200 end
	end
	local useJump = distance > castRange and jumpRange >= distance
	if distance > castRange and not useJump then return false end

	-- Yugi 的跳刀接踩是一个不可被普通攻击插入的完整先手队列。
	if npcBot.Action_ClearActions ~= nil then npcBot:Action_ClearActions(false) end
	if useJump then
		npcBot:ActionQueue_UseAbilityOnLocation(jump, target:GetLocation()); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, jump, "ability_item_usage_centaur.lua:TryRoamInitiation:120", "ActionQueue_UseAbilityOnLocation", nil, nil, nil) end) end
		npcBot:ActionQueue_UseAbility(ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_centaur.lua:TryRoamInitiation:121", "ActionQueue_UseAbility", nil, nil, nil) end) end
	else
		npcBot:Action_UseAbility(ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_centaur.lua:TryRoamInitiation:123", "Action_UseAbility", nil, nil, nil) end) end
	end
	RoamInitiation.MarkIssued(npcBot, "centaur_hoof_stomp", target)
	return true
end

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end
	local npcBot = GetBot()
	-- 原生施法状态尚未确认时，短窗口阻止跨轮重发或接管。
	if DotaTime() < (npcBot.THD_YugiItemUntil or -90) then return end
	local item_jump = IsItemAvailable( "item_wanmeitiaoyuezhuangzhi" )

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	ability02 = npcBot:GetAbilityByName( "centaur_hoof_stomp" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_yugi04" )

	local initiation = RoamInitiation.GetIntent(npcBot)
	if initiation ~= nil then
		if TryRoamInitiation(npcBot, ability02, initiation) then return end
		if RoamInitiation.ShouldHoldGenericAction(npcBot) then return end
	end

	-- 物品下单消费本轮；既有物品顺序和跳踩/踩/R分支的相对顺序保持不变。
	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end

	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYugi02") end; cast02Desire = ConsiderAbilityYugi02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_centaur.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityYugi02") end
	if ( cast02Desire > 0 )
	then
		J.ClearActionsThrottled(npcBot, 'yugi_cast02', false, 0.6)
		J.QueueUseAbilityThrottled(npcBot, 'yugi_queue_cast02', ability02, 0.6)
		return
	end

	if ( item_jump~=nil and item_jump:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYugi02WithJump") end; cast02JumpDesire, cast02JumpLoc = ConsiderAbilityYugi02WithJump(item_jump); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_centaur.lua:AbilityUsageThink:cast02JumpDesire", "ConsiderAbilityYugi02WithJump") end
		if ( cast02JumpDesire > 0 )
		then
			if not J.ClearActionsThrottled(npcBot, 'yugi_jump_cast02', false, 0.8) then return end
			J.QueueUseAbilityOnLocationThrottled(npcBot, 'yugi_queue_jump_item02', item_jump, cast02JumpLoc, 0.8, 180)
			J.QueueUseAbilityThrottled(npcBot, 'yugi_queue_jump_cast02', ability02, 0.6)
			return
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYugi04") end; cast04Desire, cast04Target = ConsiderAbilityYugi04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_centaur.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityYugi04") end

	if ( cast04Desire > 0 )
	then
		J.ClearActionsThrottled(npcBot, 'yugi_cast04', false, 0.6)
		J.QueueUseAbilityOnEntityThrottled(npcBot, 'yugi_queue_cast04', ability04, cast04Target, 0.6)
		return
	end

	if ( item_jump~=nil and item_jump:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYugi04WithJump") end; cast04JumpDesire, cast04JumpTarget, cast04JumpLoc = ConsiderAbilityYugi04WithJump(item_jump); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_centaur.lua:AbilityUsageThink:cast04JumpDesire", "ConsiderAbilityYugi04WithJump") end
		if ( cast04JumpDesire > 0 )
		then
			if not J.ClearActionsThrottled(npcBot, 'yugi_jump_cast04', false, 0.8) then return end
			J.QueueUseAbilityOnLocationThrottled(npcBot, 'yugi_queue_jump_item04', item_jump, cast04JumpLoc, 0.8, 180)
			J.QueueUseAbilityOnEntityThrottled(npcBot, 'yugi_queue_jump_cast04', ability04, cast04JumpTarget, 0.6)
			return
		end
	end
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 500, true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcEnemy ~= nil
		and SafeHasModifier(npcEnemy, "modifier_thdots_yugi04_think_interval" ))
		then
			J.SetTargetIfChanged(npcBot, npcEnemy, 0.8)
			return
		end
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------



----------------------------------------------------------------------------------------------------

function ConsiderAbilityYugi02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi02", "ability_item_usage_centaur.lua:ConsiderAbilityYugi02:216") end; return BOT_ACTION_DESIRE_NONE
	end
	-- Fighting or Retreating with hero
	if ( J.IsRetreating(npcBot, 'centaur_hoof_stomp') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 300, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			-- 独立踩地只筛普通接控；跳跃连招走原专用入口，撤退/打断/击杀独立放行。
			if ( IsValidCastTarget(npcEnemy, true, false)
				and (not IsPossibleIllusion(npcEnemy) or J.IsRetreating(npcBot, 'centaur_hoof_stomp'))
			and (J.IsRetreating(npcBot, 'centaur_hoof_stomp')
				or npcEnemy:IsChanneling() or IsTeleporting(npcEnemy)
				or J.CanKillTarget(npcEnemy, ability02:GetSpecialValueInt('stomp_damage') * (1 + npcBot:GetSpellAmp()), DAMAGE_TYPE_MAGICAL)
				or Control.Evaluate(npcEnemy, { impactDelay = ability02:GetCastPoint() }).decision == 'ALLOW'))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi02", "ability_item_usage_centaur.lua:ConsiderAbilityYugi02:231") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi02", "ability_item_usage_centaur.lua:ConsiderAbilityYugi02:236") end; return BOT_ACTION_DESIRE_NONE
end

function ConsiderAbilityYugi02WithJump(item_jump)

	local npcBot = GetBot()

	if (not ability02:IsFullyCastable() or IsYugi04NoDisplacementActive(npcBot))
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi02WithJump", "ability_item_usage_centaur.lua:ConsiderAbilityYugi02WithJump:245") end; return BOT_ACTION_DESIRE_NONE, nil
	end
	
	if ( J.IsRetreating(npcBot, 'centaur_hoof_stomp') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 500, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil and CanCastStunOnTarget( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi02WithJump", "ability_item_usage_centaur.lua:ConsiderAbilityYugi02WithJump:255") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi02WithJump", "ability_item_usage_centaur.lua:ConsiderAbilityYugi02WithJump:260") end; return BOT_ACTION_DESIRE_NONE, nil
end

function ConsiderAbilityYugi04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi04", "ability_item_usage_centaur.lua:ConsiderAbilityYugi04:270") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- Fighting or Retreating with hero
	if ( J.IsRetreating(npcBot, 'ability_thdots_yugi04') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 285, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil and CanCastStunOnTarget( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi04", "ability_item_usage_centaur.lua:ConsiderAbilityYugi04:281") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi04", "ability_item_usage_centaur.lua:ConsiderAbilityYugi04:286") end; return BOT_ACTION_DESIRE_NONE, nil

end

function ConsiderAbilityYugi04WithJump(item_jump)

	local npcBot = GetBot()

	-- Make sure it's castable
	if (ability02:IsFullyCastable() or not ability04:IsFullyCastable() or IsYugi04NoDisplacementActive(npcBot))
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi04WithJump", "ability_item_usage_centaur.lua:ConsiderAbilityYugi04WithJump:297") end; return BOT_ACTION_DESIRE_NONE, nil, nil
	end

	-- Fighting or Retreating with hero
	if ( J.IsRetreating(npcBot, 'ability_thdots_yugi04') or npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 500, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcEnemy ~= nil and CanCastStunOnTarget( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi04WithJump", "ability_item_usage_centaur.lua:ConsiderAbilityYugi04WithJump:308") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy,  npcEnemy:GetLocation()
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYugi04WithJump", "ability_item_usage_centaur.lua:ConsiderAbilityYugi04WithJump:313") end; return BOT_ACTION_DESIRE_NONE, nil, nil

end

