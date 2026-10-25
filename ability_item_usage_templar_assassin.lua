local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')

----------------------------------------------------------------------------------------------------

local cast01Desire = 0
local cast02Desire = 0
local cast03Desire = 0
local cast04Desire = 0
local castExDesire = 0

local ability01,ability02,ability03,ability04,abilityEx,
    cast01Location,cast02Location,cast03Location

local DQERDesire,QERDesire,ERDesire,theWorldtarget
local theWorldWDesire,theWorldWTargetloc,theWorldQDesire,theWorldQTargetloc

local theWorldRadius
local theWorldStatus = false
local theWorldLocation
local theWorldTime = 0

local nNextActionTime= 0

function MyItemUsageThink()
    local npcBot = GetBot()

	if J.IsTowerEscapeActive(npcBot) then return end
    if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

    local item_yukkuri_stick = IsItemAvailable("item_yukkuri_stick")
    local item_dragon_star = IsItemAvailable( "item_dragon_star" )
    local item_blue = IsItemAvailable("item_yatagarasu") or IsItemAvailable("item_yueyaomishi")
    local item_horse_red = IsItemAvailable("item_horse_red")
	local item_horse_king = IsItemAvailable("item_horse_king")

	if (item_blue~=nil and item_blue:IsFullyCastable())
	then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemBlue") end; local castItemBlueDesire = ConsiderItemBlue(item_blue); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:castItemBlueDesire", "ConsiderItemBlue") end
		if ( castItemBlueDesire > 0 )
		then
            npcBot:Action_UseAbility(item_blue); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_blue, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:43", "Action_UseAbility", nil, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:castItemBlueDesire", nil) end) end
			return
		end
	end

    if (item_dragon_star~=nil and item_dragon_star:IsFullyCastable()) then
	if IsSeriouslyRetreating(npcBot) then
            npcBot:Action_UseAbility(item_dragon_star); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_dragon_star, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:50", "Action_UseAbility", nil, nil, nil) end) end
            return
        end
	end

    if ( item_yukkuri_stick~=nil and item_yukkuri_stick:IsFullyCastable() )
	then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemYukkuriStick") end; local castItemYukkuriStickDesire, castItemYukkuriStickTarget = ConsiderItemYukkuriStick(item_yukkuri_stick); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:castItemYukkuriStickDesire", "ConsiderItemYukkuriStick") end
		if ( castItemYukkuriStickDesire > 0 )
		then
            npcBot:Action_UseAbilityOnEntity(item_yukkuri_stick, castItemYukkuriStickTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_yukkuri_stick, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:60", "Action_UseAbilityOnEntity", castItemYukkuriStickTarget, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:castItemYukkuriStickDesire", nil) end) end
			return
		end
	end

    if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; local castItemHorseRedDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:castItemHorseRedDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseRedDesire > 0 )
		then
            npcBot:Action_UseAbility( item_horse_red ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:70", "Action_UseAbility", nil, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:castItemHorseRedDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; local castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 )
		then
            npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:80", "Action_UseAbility", nil, "ability_item_usage_templar_assassin.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
			return
		end
	end
end

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
    local npcBot = GetBot()
    -- 咲夜大招期间需要按0.2秒技能前摇连续利用冷却重置，不能受IsBotAwake的0.25秒全局门控限制。
    if npcBot == nil
    or not npcBot:IsAlive()
    or npcBot:IsIllusion()
    or npcBot:IsHexed()
    or npcBot:IsStunned()
    then
        return
    end
	-- 防越塔租约期间保留已经排入队列的连招，但不再追加技能或物品指令。
	if J.IsTowerEscapeActive(npcBot) then return end
	if type(ObserveAbilityUsageTask) == 'function' then
		ObserveAbilityUsageTask(npcBot, 'ability_usage_unthrottled', 0)
	end

    local item_dragon_star = IsItemAvailable( "item_dragon_star" )

	ability01 = npcBot:GetAbilityByName( "ability_thdots_sakuya01" )
    ability02 = npcBot:GetAbilityByName( "ability_thdots_sakuya02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_sakuya03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_sakuya04" )
	abilityEx = npcBot:GetAbilityByName( "ability_thdots_sakuyaEx" )

    theWorldRadius = 250 + (150 * ability04:GetLevel())
    local theWorldBuffTime = 3 + ability04:GetLevel()

    if ability04:GetLevel() > 0 and npcBot:HasModifier("modifier_item_wanbaochui") then
        theWorldRadius = 99999
    end

    if theWorldTime > 0 and theWorldTime >= DotaTime() - theWorldBuffTime and
    not ability04:IsCooldownReady() and
    GetUnitToLocationDistance(npcBot,theWorldLocation) < theWorldRadius then
        theWorldStatus = true
    else
        theWorldStatus = false
    end

    if npcBot:IsSilenced() or npcBot:IsCastingAbility() or npcBot:IsChanneling() then return end
    -- 大招区域内的技能均无视后摇；前摇结束后允许继续决策，由0.2秒连发时钟防止指令互相覆盖。
    if npcBot:IsUsingAbility() and not theWorldStatus then return end
    if not theWorldStatus then
        MyItemUsageThink()
        if ConsiderNeutralItems() then return end
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderTHEWORLD") end; DQERDesire,QERDesire,ERDesire,theWorldtarget = ConsiderTHEWORLD(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:DQERDesire", "ConsiderTHEWORLD") end
    if DQERDesire > 0 and theWorldtarget ~= nil then
        if not J.ClearActionsThrottled(npcBot, 'sakuya_combo_dqer', false, 1.0) then return end
        npcBot:ActionQueue_UseAbility(abilityEx); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityEx, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:137", "ActionQueue_UseAbility", nil, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:DQERDesire", nil) end) end
        npcBot:ActionQueue_Delay(0.1)
        npcBot:ActionQueue_UseAbilityOnLocation(ability01,theWorldtarget:GetLocation()); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:139", "ActionQueue_UseAbilityOnLocation", nil, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:DQERDesire", nil) end) end
        npcBot:ActionQueue_Delay(0.1)
        if (item_dragon_star~=nil and item_dragon_star:IsFullyCastable()) then
            npcBot:ActionQueue_UseAbility(item_dragon_star); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_dragon_star, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:142", "ActionQueue_UseAbility", nil, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:DQERDesire", nil) end) end
            npcBot:ActionQueue_Delay(0.1)
        end
        npcBot:ActionQueue_UseAbilityOnLocation(ability03,theWorldtarget:GetLocation()); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:145", "ActionQueue_UseAbilityOnLocation", nil, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:DQERDesire", nil) end) end
        if ability02:IsFullyCastable() then
            npcBot:ActionQueue_Delay(0.1)
            npcBot:ActionQueue_UseAbilityOnLocation(ability02, theWorldtarget:GetLocation()); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:148", "ActionQueue_UseAbilityOnLocation", nil, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:DQERDesire", nil) end) end
        end
        npcBot:ActionQueue_Delay(0.1)
        npcBot:ActionQueue_UseAbility(ability04); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:151", "ActionQueue_UseAbility", nil, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:DQERDesire", nil) end) end
        theWorldTime = DotaTime()
        theWorldLocation = npcBot:GetLocation()
        return
    end
    if QERDesire > 0 and theWorldtarget ~= nil then
        if not J.ClearActionsThrottled(npcBot, 'sakuya_combo_qer', false, 0.2) then return end
        npcBot:ActionQueue_UseAbilityOnLocation(ability01,theWorldtarget:GetLocation()); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:158", "ActionQueue_UseAbilityOnLocation", nil, nil, nil) end) end
        npcBot:ActionQueue_Delay(0.1)
        if (item_dragon_star~=nil and item_dragon_star:IsFullyCastable()) then
            npcBot:ActionQueue_UseAbility(item_dragon_star); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_dragon_star, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:161", "ActionQueue_UseAbility", nil, nil, nil) end) end
            npcBot:ActionQueue_Delay(0.1)
        end
        npcBot:ActionQueue_UseAbilityOnLocation(ability03,theWorldtarget:GetLocation()); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:164", "ActionQueue_UseAbilityOnLocation", nil, nil, nil) end) end
        if ability02:IsFullyCastable() then
            npcBot:ActionQueue_Delay(0.1)
            npcBot:ActionQueue_UseAbilityOnLocation(ability02, theWorldtarget:GetLocation()); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:167", "ActionQueue_UseAbilityOnLocation", nil, nil, nil) end) end
        end
        npcBot:ActionQueue_Delay(0.1)
        npcBot:ActionQueue_UseAbility(ability04); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:170", "ActionQueue_UseAbility", nil, nil, nil) end) end
        theWorldTime = DotaTime()
        theWorldLocation = npcBot:GetLocation()
        return
    end
    if ERDesire > 0 and theWorldtarget ~= nil then
        if not J.ClearActionsThrottled(npcBot, 'sakuya_combo_er', false, 0.2) then return end
        if (item_dragon_star~=nil and item_dragon_star:IsFullyCastable()) then
            npcBot:ActionQueue_UseAbility(item_dragon_star); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_dragon_star, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:178", "ActionQueue_UseAbility", nil, nil, nil) end) end
            npcBot:ActionQueue_Delay(0.1)
        end
        npcBot:ActionQueue_UseAbilityOnLocation(ability03,theWorldtarget:GetLocation()); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:181", "ActionQueue_UseAbilityOnLocation", nil, nil, nil) end) end
        if ability02:IsFullyCastable() then
            npcBot:ActionQueue_Delay(0.1)
            npcBot:ActionQueue_UseAbilityOnLocation(ability02, theWorldtarget:GetLocation()); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:184", "ActionQueue_UseAbilityOnLocation", nil, nil, nil) end) end
        end
        npcBot:ActionQueue_Delay(0.1)
        npcBot:ActionQueue_UseAbility(ability04); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:187", "ActionQueue_UseAbility", nil, nil, nil) end) end
        theWorldTime = DotaTime()
        theWorldLocation = npcBot:GetLocation()
        return
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsidertheWorldW") end; theWorldWDesire, theWorldWTargetloc  = ConsidertheWorldW(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:theWorldWDesire", "ConsidertheWorldW") end
    if theWorldWDesire > 0 and theWorldWTargetloc ~= nil and DotaTime() >= nNextActionTime then
        npcBot:Action_UseAbilityOnLocation(ability02, theWorldWTargetloc); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:195", "Action_UseAbilityOnLocation", theWorldWTargetloc, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:theWorldWDesire", nil) end) end
        nNextActionTime = DotaTime() + 0.2
		return
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsidertheWorldQ") end; theWorldQDesire, theWorldQTargetloc = ConsidertheWorldQ(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:theWorldQDesire", "ConsidertheWorldQ") end
    if theWorldQDesire > 0 and theWorldQTargetloc ~= nil and DotaTime() >= nNextActionTime then
        if abilityEx:IsFullyCastable() and not npcBot:HasModifier("modifier_thdots_sakuyaEx_flag") then
            npcBot:ActionQueue_UseAbility(abilityEx); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityEx, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:203", "ActionQueue_UseAbility", nil, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:theWorldQDesire", nil) end) end
            npcBot:ActionQueue_UseAbilityOnLocation(ability01, theWorldQTargetloc); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:204", "ActionQueue_UseAbilityOnLocation", theWorldQTargetloc, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:theWorldQDesire", nil) end) end
            nNextActionTime = DotaTime() + 0.2
            return
        end
        npcBot:Action_UseAbilityOnLocation(ability01, theWorldQTargetloc); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:208", "Action_UseAbilityOnLocation", theWorldQTargetloc, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:theWorldQDesire", nil) end) end
        nNextActionTime = DotaTime() + 0.2
		return
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySakuya04") end; cast04Desire = ConsiderAbilitySakuya04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilitySakuya04") end
	if ( cast04Desire > 0 )
	then
        if not J.ClearActionsThrottled(npcBot, 'sakuya_cast04', false, 0.2) then return end
        npcBot:Action_UseAbility( ability04 ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:217", "Action_UseAbility", nil, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:cast04Desire", nil) end) end
        theWorldTime = DotaTime()
        theWorldLocation = npcBot:GetLocation()
		return
	end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySakuyaEx") end; castExDesire = ConsiderAbilitySakuyaEx(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:castExDesire", "ConsiderAbilitySakuyaEx") end
	if ( castExDesire > 0 and not theWorldStatus)
	then
        if not J.ClearActionsThrottled(npcBot, 'sakuya_cast_ex', false, 0.2) then return end
        npcBot:Action_UseAbility( abilityEx ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityEx, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:227", "Action_UseAbility", nil, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:castExDesire", nil) end) end
		return
	end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySakuya01") end; cast01Desire, cast01Location = ConsiderAbilitySakuya01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilitySakuya01") end
	if ( cast01Desire > 0 and cast01Location ~= nil and not theWorldStatus)
	then
        if not J.ClearActionsThrottled(npcBot, 'sakuya_cast01', false, 0.2) then return end
        npcBot:Action_UseAbilityOnLocation( ability01, cast01Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:235", "Action_UseAbilityOnLocation", cast01Location, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySakuya03") end; cast03Desire, cast03Location = ConsiderAbilitySakuya03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilitySakuya03") end
	if ( cast03Desire > 0 and cast03Location ~= nil)
	then
        if not J.ClearActionsThrottled(npcBot, 'sakuya_cast03', false, 0.2) then return end
        npcBot:Action_UseAbilityOnLocation( ability03, cast03Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:243", "Action_UseAbilityOnLocation", cast03Location, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilitySakuya02") end; cast02Desire, cast02Location = ConsiderAbilitySakuya02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilitySakuya02") end
	if ( cast02Desire > 0 and cast02Location ~= nil and not theWorldStatus)
	then
        if not J.ClearActionsThrottled(npcBot, 'sakuya_cast02', false, 0.2) then return end
        npcBot:Action_UseAbilityOnLocation( ability02, cast02Location ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:251", "Action_UseAbilityOnLocation", cast02Location, "ability_item_usage_templar_assassin.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastSakuya01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, true)
end

function CanCastSakuya02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, true)
end

function CanCastSakuya03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, true)
end

----------------------------------------------------------------------------------------------------
function ConsiderTHEWORLD()
    local npcBot = GetBot()

    if ability03:IsFullyCastable() and ability04:IsFullyCastable() and npcBot:GetActiveMode() == BOT_MODE_ATTACK then
        local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 500 + (100 *ability03:GetLevel()), true, BOT_MODE_NONE )
        local tempTarget
        for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if (npcBot:GetTarget() == npcEnemy and CanCastSakuya01OnTarget(npcEnemy)) then
                tempTarget = npcEnemy
            end
        end
        if ability01:IsFullyCastable() then
            if abilityEx:IsFullyCastable() then
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderTHEWORLD", "ability_item_usage_templar_assassin.lua:ConsiderTHEWORLD:285") end; return BOT_ACTION_DESIRE_HIGH, BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_NONE, tempTarget
            elseif npcBot:HasModifier("modifier_thdots_sakuyaEx_flag") then
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderTHEWORLD", "ability_item_usage_templar_assassin.lua:ConsiderTHEWORLD:287") end; return BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_HIGH, BOT_ACTION_DESIRE_NONE, tempTarget
            end
        end
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderTHEWORLD", "ability_item_usage_templar_assassin.lua:ConsiderTHEWORLD:290") end; return BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_HIGH, tempTarget
    end
    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderTHEWORLD", "ability_item_usage_templar_assassin.lua:ConsiderTHEWORLD:292") end; return BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_NONE, 0
end

function ConsidertheWorldW()
    local npcBot = GetBot()
    local nCastRange = 600

    if not theWorldStatus or not ability02:IsFullyCastable() then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsidertheWorldW", "ability_item_usage_templar_assassin.lua:ConsidertheWorldW:300") end; return BOT_ACTION_DESIRE_NONE, 0
    end

    local tableNearbyEnemyHeroes = CachedGetNearbyHeroes(npcBot, nCastRange, true, BOT_MODE_NONE)
    if #tableNearbyEnemyHeroes > 1 then
        local lowestHP = 99999
        local lowestHPTarget
        for _,npcEnemy in pairs(tableNearbyEnemyHeroes)
        do
            if CanCastSakuya02OnTarget(npcEnemy) then
                if npcEnemy:GetHealth() <= lowestHP then
                    lowestHP = npcEnemy:GetHealth()
                    lowestHPTarget = npcEnemy:GetLocation()
                end
            end
        end
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsidertheWorldW", "ability_item_usage_templar_assassin.lua:ConsidertheWorldW:316") end; return BOT_ACTION_DESIRE_HIGH, lowestHPTarget
    else
    	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	    do
	    	if CanCastSakuya02OnTarget(npcEnemy) then
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsidertheWorldW", "ability_item_usage_templar_assassin.lua:ConsidertheWorldW:321") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
	    	end
    	end
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsidertheWorldW", "ability_item_usage_templar_assassin.lua:ConsidertheWorldW:326") end; return BOT_ACTION_DESIRE_NONE, 0
end

function ConsidertheWorldQ()
    local npcBot = GetBot()
    local nCastRange = 1000 + (150 * ability01:GetLevel())
    local nProjectileSpeed = 2000

    if not theWorldStatus or not ability01:IsFullyCastable() then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsidertheWorldQ", "ability_item_usage_templar_assassin.lua:ConsidertheWorldQ:335") end; return BOT_ACTION_DESIRE_NONE, 0
    end

    local tableNearbyEnemyHeroes = CachedGetNearbyHeroes(npcBot, nCastRange, true, BOT_MODE_NONE)
    if #tableNearbyEnemyHeroes > 1 then
        local lowestHP = 99999
        local lowestHPTarget
        for _,npcEnemy in pairs(tableNearbyEnemyHeroes)
        do
            if CanCastSakuya01OnTarget(npcEnemy) then
                if npcEnemy:GetHealth() <= lowestHP then
                    lowestHP = npcEnemy:GetHealth()
                    lowestHPTarget = npcEnemy
                end
            end
        end
        -- 邻近列表可能全部被魔免、无敌或幻象筛掉，不能解引用空目标。
        if lowestHPTarget == nil then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsidertheWorldQ", "ability_item_usage_templar_assassin.lua:ConsidertheWorldQ:352") end; return BOT_ACTION_DESIRE_NONE, 0 end
        if lowestHPTarget:GetMovementDirectionStability() >= 0.75 then
            local eta = 0.2 + (GetUnitToUnitDistance(npcBot,lowestHPTarget)/nProjectileSpeed)
            if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsidertheWorldQ", "ability_item_usage_templar_assassin.lua:ConsidertheWorldQ:355") end; return BOT_ACTION_DESIRE_HIGH, lowestHPTarget:GetExtrapolatedLocation(eta)
        end
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsidertheWorldQ", "ability_item_usage_templar_assassin.lua:ConsidertheWorldQ:357") end; return BOT_ACTION_DESIRE_HIGH, lowestHPTarget:GetLocation()
    else
    	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	    do
	    	if CanCastSakuya01OnTarget(npcEnemy) then
                if npcEnemy:GetMovementDirectionStability() >= 0.75 then
                local eta = 0.2 + (GetUnitToUnitDistance(npcBot,npcEnemy)/nProjectileSpeed)
                    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsidertheWorldQ", "ability_item_usage_templar_assassin.lua:ConsidertheWorldQ:364") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetExtrapolatedLocation(eta)
                end
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsidertheWorldQ", "ability_item_usage_templar_assassin.lua:ConsidertheWorldQ:366") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
	    	end
    	end
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsidertheWorldQ", "ability_item_usage_templar_assassin.lua:ConsidertheWorldQ:371") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySakuyaEx()
    local npcBot = GetBot()

    if (not abilityEx:IsFullyCastable())
	then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuyaEx", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuyaEx:381") end; return BOT_ACTION_DESIRE_NONE
	end

    if not npcBot:HasModifier("modifier_thdots_sakuyaEx_flag") then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuyaEx", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuyaEx:385") end; return BOT_ACTION_DESIRE_HIGH
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuyaEx", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuyaEx:388") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySakuya01()
    local npcBot = GetBot()

    local nCastRange = 1000 + (150 * ability01:GetLevel())
    local nProjectileSpeed = 2000

    if (not ability01:IsFullyCastable()) then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya01", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya01:400") end; return BOT_ACTION_DESIRE_NONE, 0
	end

    if ( npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_BOT or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_BOT )
	then
		local tableNearbylanecreeps = npcBot:GetNearbyLaneCreeps(900,true)
		if tableNearbylanecreeps ~= nil and #tableNearbylanecreeps >= 2
        then
            if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya01", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya01:413") end; return BOT_ACTION_DESIRE_HIGH, GetCenterOfUnits(tableNearbylanecreeps)
        end
	end

    local tableNearbyEnemyHeroes = CachedGetNearbyHeroes(npcBot, nCastRange, true, BOT_MODE_NONE)
    if #tableNearbyEnemyHeroes > 1 then
        local lowestHP = 99999
        local lowestHPTarget
        for _,npcEnemy in pairs(tableNearbyEnemyHeroes)
        do
            if CanCastSakuya01OnTarget(npcEnemy) then
                if npcEnemy:GetHealth() <= lowestHP then
                    lowestHP = npcEnemy:GetHealth()
                    lowestHPTarget = npcEnemy
                end
            end
        end
        -- 邻近列表可能全部被魔免、无敌或幻象筛掉，不能解引用空目标。
        if lowestHPTarget == nil then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya01", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya01:431") end; return BOT_ACTION_DESIRE_NONE, 0 end
        if lowestHPTarget:GetMovementDirectionStability() >= 0.75 then
            local eta = 0.2 + (GetUnitToUnitDistance(npcBot,lowestHPTarget)/nProjectileSpeed)
            if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya01", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya01:434") end; return BOT_ACTION_DESIRE_HIGH, lowestHPTarget:GetExtrapolatedLocation(eta)
        end
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya01", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya01:436") end; return BOT_ACTION_DESIRE_HIGH, lowestHPTarget:GetLocation()
    else
    	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	    do
	    	if CanCastSakuya01OnTarget(npcEnemy) then
                if npcEnemy:GetMovementDirectionStability() >= 0.75 then
                local eta = 0.2 + (GetUnitToUnitDistance(npcBot,npcEnemy)/nProjectileSpeed)
                    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya01", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya01:443") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetExtrapolatedLocation(eta)
                end
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya01", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya01:445") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
	    	end
    	end
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya01", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya01:450") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySakuya02()
    local npcBot = GetBot()

    local nCastRange = 600

    if (not ability02:IsFullyCastable()) then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya02", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya02:461") end; return BOT_ACTION_DESIRE_NONE, 0
	end

    if ( npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_BOT or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_BOT )
	then
		local tableNearbylanecreeps = npcBot:GetNearbyLaneCreeps(600,true)
		if tableNearbylanecreeps ~= nil and #tableNearbylanecreeps >= 3
        then
            if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya02", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya02:474") end; return BOT_ACTION_DESIRE_HIGH, GetCenterOfUnits(tableNearbylanecreeps)
        end
	end

    local tableNearbyEnemyHeroes = CachedGetNearbyHeroes(npcBot, nCastRange-50, true, BOT_MODE_NONE)
    if #tableNearbyEnemyHeroes > 1 then
        local lowestHP = 99999
        local lowestHPTarget
        for _,npcEnemy in pairs(tableNearbyEnemyHeroes)
        do
            if CanCastSakuya02OnTarget(npcEnemy) then
                if npcEnemy:GetHealth() <= lowestHP then
                    lowestHP = npcEnemy:GetHealth()
                    lowestHPTarget = npcEnemy:GetLocation()
                end
            end
        end
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya02", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya02:491") end; return BOT_ACTION_DESIRE_HIGH, lowestHPTarget
    else
    	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	    do
	    	if CanCastSakuya02OnTarget(npcEnemy) then
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya02", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya02:496") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
	    	end
    	end
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya02", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya02:501") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySakuya03()
    local npcBot = GetBot()

    local nCastRange = 500 + (100 *ability03:GetLevel())

    if (not ability03:IsFullyCastable()) then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya03", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya03:512") end; return BOT_ACTION_DESIRE_NONE, 0
	end

    -- 追人
    if (npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH and not theWorldStatus)
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if (npcBot:GetTarget() == npcEnemy and CanCastSakuya03OnTarget(npcEnemy)
            and (npcEnemy:GetHealth() < 320 or GetHP(npcEnemy) < 0.15 ))
			then
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya03", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya03:524") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end

		end
	end
    -- 撤退
    if IsSeriouslyRetreating(npcBot, 'ability_thdots_sakuya03') then
		local v_home = GetAncient(npcBot:GetTeam()):GetLocation()
		local v_target = ( v_home - npcBot:GetLocation() ) / GetUnitToLocationDistance( npcBot, v_home)
		local v_final = npcBot:GetLocation() + v_target * nCastRange
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya03", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya03:534") end; return BOT_ACTION_DESIRE_HIGH, v_final
	end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya03", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya03:537") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilitySakuya04()
    local npcBot = GetBot()

    if (not ability04:IsFullyCastable()) then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya04", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya04:546") end; return BOT_ACTION_DESIRE_NONE
	end

    local tableNearbyEnemyHeroes = CachedGetNearbyHeroes(npcBot, 400, true, BOT_MODE_NONE)
    
    if #tableNearbyEnemyHeroes > 0 and npcBot:GetActiveMode() == BOT_MODE_ATTACK then
        for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	    do
	    	if CanCastSakuya02OnTarget(npcEnemy) then
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya04", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya04:555") end; return BOT_ACTION_DESIRE_HIGH
	    	end
    	end
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilitySakuya04", "ability_item_usage_templar_assassin.lua:ConsiderAbilitySakuya04:560") end; return BOT_ACTION_DESIRE_NONE
end
