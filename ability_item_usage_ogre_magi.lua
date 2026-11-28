local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local RoamInitiation = require(GetScriptDirectory() .. "/THDFuncLib/modes/roam/roam_initiation")
local Control = require(GetScriptDirectory() .. '/THDFuncLib/control_advice')
local J = require(GetScriptDirectory() .. '/THDFuncLib/thd_func')

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
castExDesire = 0
cast04Desire = 0


function MyItemUsageThink()

	local npcBot = GetBot()

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_pomo = IsItemAvailable( "item_pomojinlingli" )
	local item_xinyan = IsItemAvailable( "item_third_eyes" )
	local item_jump = IsItemAvailable( "item_wanmeitiaoyuezhuangzhi" )
	local item_qijizhixing = IsItemAvailable( "item_qijizhixing" ) or IsItemAvailable( "item_tuzhushen" )
	if ( item_xinyan~=nil and item_xinyan:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemXinYan") end; castItemXinYanDesire, castItemXinYanTarget = ConsiderItemXinYan( item_xinyan ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:castItemXinYanDesire", "ConsiderItemXinYan") end
		if ( castItemXinYanDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_xinyan, castItemXinYanTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_xinyan, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:32", "Action_UseAbilityOnEntity", castItemXinYanTarget, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:castItemXinYanDesire", nil) end) end
			return
		end
	end
	if ( item_pomo~=nil and item_pomo:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemStun") end; castItemStunDesire, castItemStunTarget = ConsiderItemStun( item_pomo ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:castItemStunDesire", "ConsiderItemStun") end
		if ( castItemStunDesire > 0 )
		then
			npcBot:Action_UseAbilityOnEntity( item_pomo, castItemStunTarget ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_pomo, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:41", "Action_UseAbilityOnEntity", castItemStunTarget, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:castItemStunDesire", nil) end) end
			return
		end
	end
	if ( item_jump~=nil and item_jump:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemJump") end; castItemJumpDesire, castItemJumpTarget = ConsiderItemJump( item_jump ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:castItemJumpDesire", "ConsiderItemJump") end
		if ( castItemJumpDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_jump, castItemJumpTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_jump, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:50", "Action_UseAbilityOnLocation", castItemJumpTarget, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:castItemJumpDesire", nil) end) end
			return
		end
	end
	if ( item_qijizhixing~=nil and item_qijizhixing:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemQiJiZhiXing") end; castItemQiJjZhiXingDesire, castItemQiJjZhiXingTarget = ConsiderItemQiJiZhiXing(item_qijizhixing); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:castItemQiJjZhiXingDesire", "ConsiderItemQiJiZhiXing") end
		if ( castItemQiJjZhiXingDesire > 0 )
		then
			if not UseRescueItem(npcBot,item_qijizhixing,castItemQiJjZhiXingTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_qijizhixing, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:59", "Action_UseAbilityOnEntity", castItemQiJjZhiXingTarget, "ability_item_usage_ogre_magi.lua:MyItemUsageThink:castItemQiJjZhiXingDesire", nil) end) end
			return true
		end
	end
end

----------------------------------------------------------------------------------------------------

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end

	if not IsBotAwake() then return end
	local npcBot = GetBot()
	ability01 = npcBot:GetAbilityByName( "ability_thdots_suwako01" )
	ability02 = npcBot:GetAbilityByName( "ability_thdots_suwako02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_suwako03z" )
	abilityEx = npcBot:GetAbilityByName( "ability_thdots_suwako05" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_suwako04new" )

	-- Check if we're already using an ability
	if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

	-- 无目标控制只在任务目标进入范围后施法，随后由默认进攻逻辑接管。
	local initiation = RoamInitiation.GetIntent(npcBot)
	if initiation ~= nil then
		local target = initiation.target
		local castRange = initiation.castRange or 450
		if initiation.abilityName == "ability_thdots_suwako01"
			and initiation.castMode == 'no_target'
			and initiation.status == 'pending'
			and ability01 ~= nil
			and ability01:IsFullyCastable()
			and target ~= nil
			and CanCastSuwako01OnTarget(target)
			and GetUnitToUnitDistance(npcBot, target) <= castRange
		then
			npcBot:Action_UseAbility(ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:94", "Action_UseAbility", nil, nil, nil) end) end
			RoamInitiation.MarkIssued(npcBot, ability01:GetName(), target)
			return
		end
		if RoamInitiation.ShouldHoldGenericAction(npcBot) then return end
	end

	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end

	castExToggleState = abilityEx:GetAutoCastState()

	if npcBot:GetLevel() < 25 and npcBot:HasModifier("modifier_ability_thdots_suwako02_telent")
	then return end
	-- Consider using each ability
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySuwako01") end; cast01Desire, cast01Location = ConsiderAbilitySuwako01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilitySuwako01") end
	if ( cast01Desire > 0 )
	then
		npcBot:Action_UseAbility( ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:112", "Action_UseAbility", nil, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySuwako02") end; cast02Desire = ConsiderAbilitySuwako02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilitySuwako02") end
	if ( cast02Desire > 0 )
	then
		npcBot:Action_UseAbility( ability02); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:119", "Action_UseAbility", nil, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySuwako03") end; cast03Desire = ConsiderAbilitySuwako03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilitySuwako03") end
	if ( cast03Desire > 0 )
	then
		npcBot:Action_UseAbility( ability03); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:126", "Action_UseAbility", nil, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySuwakoEx") end; castExDesire = ConsiderAbilitySuwakoEx(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:castExDesire", "ConsiderAbilitySuwakoEx") end
	if castExDesire >= BOT_ACTION_DESIRE_HIGH and not castExToggleState then
		abilityEx:ToggleAutoCast()
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySuwako04") end; cast04Desire = ConsiderAbilitySuwako04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilitySuwako04") end
	if ( cast04Desire > 0 )
	then
		npcBot:Action_UseAbility( ability04); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:139", "Action_UseAbility", nil, "ability_item_usage_ogre_magi.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastSuwako01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

function CanCastSuwako02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, true, false)
end

function CanCastSuwako04OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end
----------------------------------------------------------------------------------------------------

function ConsiderAbilitySuwako01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako01", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako01:167") end; return BOT_ACTION_DESIRE_NONE
	end

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK or
		IsRetreating(npcBot, 'ability_thdots_suwako01') or
		npcBot:GetActiveMode() == BOT_MODE_GANK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 450, true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_suwako01') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		-- 一技能是定身/缴械；保留撤退与游走先手入口，仅普通候选参考接控窗口。
		for _, enemy in pairs(tableNearbyEnemyHeroes) do
			if CanCastSuwako01OnTarget(enemy)
			and (IsRetreating(npcBot, 'ability_thdots_suwako01')
				-- 已定身但仍可攻击时，一技能的缴械仍有独立价值。
				or (enemy:IsRooted() and not enemy:IsDisarmed() and not enemy:IsStunned())
				or J.CanKillTarget(enemy, ability01:GetAbilityDamage(), DAMAGE_TYPE_PHYSICAL)
				or Control.Evaluate(enemy, {
					dimension = 'movement', impactDelay = ability01:GetCastPoint(),
				}).decision == 'ALLOW') then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako01", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako01:186") end; return BOT_ACTION_DESIRE_MODERATE
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako01", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako01:191") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySuwako02()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability02:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako02", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako02:203") end; return BOT_ACTION_DESIRE_NONE
	end

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK or
		IsRetreating(npcBot, 'ability_thdots_suwako02') or
		npcBot:GetActiveMode() == BOT_MODE_GANK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 800, true, BOT_MODE_NONE )
		-- 进攻人数不含可疑幻象；撤退时仍保留实际威胁。
		if not IsRetreating(npcBot, 'ability_thdots_suwako02') then tableNearbyEnemyHeroes = GetEnemyHeroCandidates(npcBot, tableNearbyEnemyHeroes) end
		if ( #tableNearbyEnemyHeroes > 0 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako02", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako02:213") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako02", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako02:217") end; return BOT_ACTION_DESIRE_NONE

end
----------------------------------------------------------------------------------------------------

function ConsiderAbilitySuwako03()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability03:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako03", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako03:229") end; return BOT_ACTION_DESIRE_NONE
	end
	--always open
	if not ability03:GetToggleState() then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako03", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako03:233") end; return BOT_ACTION_DESIRE_HIGH
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako03", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako03:236") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySuwakoEx()

	local npcBot = GetBot()
	local toggleState = abilityEx:GetAutoCastState()
	-- Make sure it's castable
	if not abilityEx:IsFullyCastable() then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwakoEx", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwakoEx:248") end; return BOT_ACTION_DESIRE_NONE
	end

	if not toggleState then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwakoEx", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwakoEx:252") end; return BOT_ACTION_DESIRE_HIGH
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwakoEx", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwakoEx:255") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySuwako04()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability04:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako04", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako04:267") end; return BOT_ACTION_DESIRE_NONE
	end

	-- Fighting with hero
	if (npcBot:GetActiveMode() == BOT_MODE_ATTACK or
		IsRetreating(npcBot, 'ability_thdots_suwako04new') or
		npcBot:GetActiveMode() == BOT_MODE_GANK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 800, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) and not IsPossibleIllusion( npcEnemy ))
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako04", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako04:280") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end

	for _,npcFriend in pairs(UnitScan.Units(UNIT_LIST_ALLIED_HEROES))
		do
			if ( npcFriend~=nil )
			then
			if ( npcFriend:IsAlive())
			then
			if ( ( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5 or
				npcFriend:WasRecentlyDamagedByAnyHero( 1.0 ) or
				IsUnderAttack( npcFriend, true)
				)
			) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako04", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako04:296") end; return BOT_ACTION_DESIRE_HIGH
			end
			end
			end
		end
	local nDamage = 50*ability04:GetLevel()+ 80
	for _,Enemy in pairs (UnitScan.Units(UNIT_LIST_ENEMY_HEROES))
	do
		if ( Enemy~=nil )
		then
			if ( Enemy:IsAlive() and CanCastSuwako04OnTarget(Enemy) and not IsPossibleIllusion(Enemy) )
			then
				if ( Enemy:GetHealth() < nDamage )
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako04", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako04:310") end; return BOT_ACTION_DESIRE_VERYHIGH
				end
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySuwako04", "ability_item_usage_ogre_magi.lua:ConsiderAbilitySuwako04:315") end; return BOT_ACTION_DESIRE_NONE
end

