local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local heroName = string.gsub(GetBot():GetUnitName(),"npc_dota_hero_","")

require(GetScriptDirectory() ..  "/thd2_item_usage")
require(GetScriptDirectory() ..  "/item_purchase_" .. heroName)

----------------------------------------------------------------------------------------------------

local cast01Desire = 0
local cast02Desire = 0
local cast03Desire = 0
local cast04Desire = 0
local castExDesire = 0

local ability01,ability02,ability03,ability04,abilityEx,
    cast01Target,cast02Target,cast03Location,cast04Location

local lilyInitRoll = false
local lilyInitRollResult = RandomInt(1,3)
local lilyModeEnum = {WHITE = 1, GREY1 = 2, GREY2 = 3}
local lilyMode = 0
local lilyStatus = false

local function GetVisibleHealth(unit)
    if unit == nil then return nil, nil end
    local ok, health, maxHealth = pcall(function()
        if unit:IsNull() or not unit:CanBeSeen() or not unit:IsAlive() then
            return nil, nil
        end
        return unit:GetHealth(), unit:GetMaxHealth()
    end)
    if not ok or type(health) ~= "number" or type(maxHealth) ~= "number" or maxHealth <= 0 then
        return nil, nil
    end
    return health, maxHealth
end

function MyItemUsageThink()
    local npcBot = GetBot()

    if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end

	local item_fan = IsItemAvailable("item_fan")
    local item_horse_red = IsItemAvailable("item_horse_red")
	local item_horse_king = IsItemAvailable("item_horse_king")
    local item_slow = IsItemAvailable( "item_zaiezhizhurenxing" ) or
						IsItemAvailable( "item_jiao_shou" )
    local item_qijizhixing = IsItemAvailable( "item_qijizhixing" ) or IsItemAvailable( "item_tuzhushen" )

    if ( item_fan~=nil and item_fan:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemFan") end; local castItemFanDesire, castItemFanTarget = ConsiderItemFan(item_fan); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_leshrac.lua:MyItemUsageThink:castItemFanDesire", "ConsiderItemFan") end
		if ( castItemFanDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_fan, castItemFanTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_fan, "ability_item_usage_leshrac.lua:MyItemUsageThink:54", "Action_UseAbilityOnLocation", castItemFanTarget, "ability_item_usage_leshrac.lua:MyItemUsageThink:castItemFanDesire", nil) end) end
			return
		end
	end

    if ( item_slow~=nil and item_slow:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSlow") end; local castItemSlowDesire, castItemSlowTarget = ConsiderItemSlow(item_slow); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_leshrac.lua:MyItemUsageThink:castItemSlowDesire", "ConsiderItemSlow") end
		if ( castItemSlowDesire > 0 )
		then
			npcBot:Action_UseAbilityOnLocation( item_slow, castItemSlowTarget); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_slow, "ability_item_usage_leshrac.lua:MyItemUsageThink:64", "Action_UseAbilityOnLocation", castItemSlowTarget, "ability_item_usage_leshrac.lua:MyItemUsageThink:castItemSlowDesire", nil) end) end
			return
		end
	end


    if ( item_qijizhixing~=nil and item_qijizhixing:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemQiJiZhiXing") end; local castItemQiJjZhiXingDesire, castItemQiJjZhiXingTarget = ConsiderItemQiJiZhiXing(item_qijizhixing); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_leshrac.lua:MyItemUsageThink:castItemQiJjZhiXingDesire", "ConsiderItemQiJiZhiXing") end
		if ( castItemQiJjZhiXingDesire > 0 )
		then
			if not UseRescueItem(npcBot,item_qijizhixing,castItemQiJjZhiXingTarget) then return end; if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_qijizhixing, "ability_item_usage_leshrac.lua:MyItemUsageThink:75", "Action_UseAbilityOnEntity", castItemQiJjZhiXingTarget, "ability_item_usage_leshrac.lua:MyItemUsageThink:castItemQiJjZhiXingDesire", nil) end) end
			return true
		end
	end

    if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; local castItemHorseRedDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_leshrac.lua:MyItemUsageThink:castItemHorseRedDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseRedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_red ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_leshrac.lua:MyItemUsageThink:85", "Action_UseAbility", nil, "ability_item_usage_leshrac.lua:MyItemUsageThink:castItemHorseRedDesire", nil) end) end
			return
		end
	end

	if ( item_horse_king~=nil and item_horse_king:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseKing") end; local castItemHorseKingDesire = ConsiderItemHorseKing(item_horse_king); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_leshrac.lua:MyItemUsageThink:castItemHorseKingDesire", "ConsiderItemHorseKing") end
		if ( castItemHorseKingDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_king ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_king, "ability_item_usage_leshrac.lua:MyItemUsageThink:95", "Action_UseAbility", nil, "ability_item_usage_leshrac.lua:MyItemUsageThink:castItemHorseKingDesire", nil) end) end
			return
		end
	end

end

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
    -- 莉莉白随机模式
    if not lilyInitRoll then
        lilyInitRoll = true
        lilyMode = lilyInitRollResult
        print("lilyInitRollResult")
        print(lilyInitRollResult)
    end

    if not IsBotAwake() then return end
    local npcBot = GetBot()

    lilyStatus = npcBot:HasModifier("modifier_lily_black")

	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end


    if ( npcBot:IsSilenced() or npcBot:IsUsingAbility() ) then return end

    ability01 = npcBot:GetAbilityByName( "ability_thdots_lily01" )
    ability02 = npcBot:GetAbilityByName( "ability_thdots_lily02" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_lily03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_lily04" )
	abilityEx = npcBot:GetAbilityByName( "ability_thdots_lily05" )

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLily01") end; cast01Desire, cast01Target = ConsiderAbilityLily01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_leshrac.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityLily01") end
	if cast01Desire > 0 then
		npcBot:Action_UseAbilityOnEntity(ability01, cast01Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability01, "ability_item_usage_leshrac.lua:AbilityUsageThink:130", "Action_UseAbilityOnEntity", cast01Target, "ability_item_usage_leshrac.lua:AbilityUsageThink:cast01Desire", nil) end) end
		return
	end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLily02") end; cast02Desire, cast02Target = ConsiderAbilityLily02(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_leshrac.lua:AbilityUsageThink:cast02Desire", "ConsiderAbilityLily02") end
	if cast02Desire > 0 then
		npcBot:Action_UseAbilityOnEntity(ability02, cast02Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability02, "ability_item_usage_leshrac.lua:AbilityUsageThink:136", "Action_UseAbilityOnEntity", cast02Target, "ability_item_usage_leshrac.lua:AbilityUsageThink:cast02Desire", nil) end) end
		return
	end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLily03") end; cast03Desire, cast03Location = ConsiderAbilityLily03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_leshrac.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityLily03") end
	if cast03Desire > 0 then
		npcBot:Action_UseAbilityOnLocation(ability03, cast03Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability03, "ability_item_usage_leshrac.lua:AbilityUsageThink:142", "Action_UseAbilityOnLocation", cast03Location, "ability_item_usage_leshrac.lua:AbilityUsageThink:cast03Desire", nil) end) end
		return
	end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLily04") end; cast04Desire, cast04Location = ConsiderAbilityLily04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_leshrac.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityLily04") end
	if cast04Desire > 0 then
		npcBot:Action_UseAbilityOnLocation(ability04, cast04Location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_leshrac.lua:AbilityUsageThink:148", "Action_UseAbilityOnLocation", cast04Location, "ability_item_usage_leshrac.lua:AbilityUsageThink:cast04Desire", nil) end) end
		return
	end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityLilyEx") end; castExDesire = ConsiderAbilityLilyEx(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_leshrac.lua:AbilityUsageThink:castExDesire", "ConsiderAbilityLilyEx") end
	if castExDesire > 0 then
		npcBot:Action_UseAbility(abilityEx); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, abilityEx, "ability_item_usage_leshrac.lua:AbilityUsageThink:154", "Action_UseAbility", nil, "ability_item_usage_leshrac.lua:AbilityUsageThink:castExDesire", nil) end) end
		return
	end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastLily01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, true)
end

function CanCastLily02OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false)
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityLilyEx()
    if (not abilityEx:IsFullyCastable()) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLilyEx", "ability_item_usage_leshrac.lua:ConsiderAbilityLilyEx:173") end; return BOT_ACTION_DESIRE_NONE
	end

    if lilyMode == lilyModeEnum.WHITE and lilyStatus then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLilyEx", "ability_item_usage_leshrac.lua:ConsiderAbilityLilyEx:177") end; return BOT_ACTION_DESIRE_HIGH
    elseif lilyMode == lilyModeEnum.BLACK and not lilyStatus then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLilyEx", "ability_item_usage_leshrac.lua:ConsiderAbilityLilyEx:179") end; return BOT_ACTION_DESIRE_HIGH
    elseif lilyMode == lilyModeEnum.GREY1 or lilyMode == lilyModeEnum.GREY2 then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLilyEx", "ability_item_usage_leshrac.lua:ConsiderAbilityLilyEx:181") end; return BOT_ACTION_DESIRE_HIGH
    end
    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLilyEx", "ability_item_usage_leshrac.lua:ConsiderAbilityLilyEx:183") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityLily01()
    local npcBot = GetBot()
    local nCastRange = ability01:GetCastRange()

    if (not ability01:IsFullyCastable()) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily01", "ability_item_usage_leshrac.lua:ConsiderAbilityLily01:193") end; return BOT_ACTION_DESIRE_NONE, nil
	end

    if lilyStatus and GetHP(npcBot) > 0.35 then
        local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 200, true, BOT_MODE_NONE )
        if #tableNearbyEnemyHeroes > 0 then
            local lowestHP = 99999
            local lowestHPTarget
            for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		    do
                if CanCastLily01OnTarget(npcEnemy) and npcEnemy:GetHealth() <= lowestHP then
                    lowestHP = npcEnemy:GetHealth()
                    lowestHPTarget = npcEnemy
			    end
            end
            if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily01", "ability_item_usage_leshrac.lua:ConsiderAbilityLily01:208") end; return BOT_ACTION_DESIRE_HIGH, lowestHPTarget
        end
    elseif not lilyStatus then
        local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 200, false, BOT_MODE_NONE )
	    if #tableNearbyFriendlyHeroes > 0 then
            local lowestHP = 99999
            local lowestHPTarget
		    for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
		    do
                if CanCastLily02OnTarget(npcFriend) and not IsPossibleIllusion(npcFriend) and npcFriend:GetHealth() <= lowestHP then
                    lowestHP = npcFriend:GetHealth()
                    lowestHPTarget = npcFriend
                end
		    end
            if GetHP(lowestHPTarget) < 0.8 then
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily01", "ability_item_usage_leshrac.lua:ConsiderAbilityLily01:223") end; return BOT_ACTION_DESIRE_HIGH, lowestHPTarget
            end
	    end
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily01", "ability_item_usage_leshrac.lua:ConsiderAbilityLily01:228") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityLily02()
    local npcBot = GetBot()
    local nCastRange = ability02:GetCastRange()

    if (not ability02:IsFullyCastable()) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily02", "ability_item_usage_leshrac.lua:ConsiderAbilityLily02:238") end; return BOT_ACTION_DESIRE_NONE, nil
	end

    if lilyStatus and GetHP(npcBot) > 0.2 then
        local tableNearbylanecreeps = npcBot:GetNearbyLaneCreeps(nCastRange + 200,true)
        if #tableNearbylanecreeps > 0 then
            local highestHP = 0
            local highestHPTarget
            for _,enemyCreep in pairs(tableNearbylanecreeps)
            do
                local enemyHealth = GetVisibleHealth(enemyCreep)
                -- 先打旗手和炮车
                if enemyHealth ~= nil
                and (IsKeyWordUnit("flagbearer",enemyCreep) or IsKeyWordUnit("siege",enemyCreep)) then
                    highestHPTarget = enemyCreep
                    break
                -- 然后打远程兵
                elseif enemyHealth ~= nil and IsKeyWordUnit("ranged",enemyCreep) then
                    highestHPTarget = enemyCreep
                    break
                end
                -- 最后打血多的
                if enemyHealth ~= nil and highestHPTarget ~= nil then
                    local targetHealth, targetMaxHealth = GetVisibleHealth(highestHPTarget)
                    if targetHealth ~= nil and enemyHealth < highestHP
                        and targetHealth / targetMaxHealth > 0.7 then
                        highestHP = enemyHealth
                        highestHPTarget = enemyCreep
                    end
                end
            end
            if highestHPTarget ~= nil and CanCastLily02OnTarget(highestHPTarget) then
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily02", "ability_item_usage_leshrac.lua:ConsiderAbilityLily02:270") end; return BOT_ACTION_DESIRE_HIGH, highestHPTarget
            end
        end
    elseif not lilyStatus then
        local tableNearbylanecreeps = npcBot:GetNearbyLaneCreeps(nCastRange + 200,false)
        if #tableNearbylanecreeps > 0 then
            local lowestHP = 99999
            local lowestHPTarget
            for _,friendlyCreep in pairs(tableNearbylanecreeps)
            do
                local friendlyHealth, friendlyMaxHealth = GetVisibleHealth(friendlyCreep)
                -- 先奶旗手或者炮车
                if (IsKeyWordUnit("flagbearer",friendlyCreep) or IsKeyWordUnit("siege",friendlyCreep))
                and friendlyHealth ~= nil and friendlyHealth / friendlyMaxHealth < 0.4 then
                    lowestHPTarget = friendlyCreep
                    break
                end
                -- 然后奶血少的
                if friendlyHealth ~= nil and friendlyHealth < lowestHP then
                    lowestHP = friendlyHealth
                    lowestHPTarget = friendlyCreep
                end
            end
            local lowestHealth, lowestMaxHealth = GetVisibleHealth(lowestHPTarget)
            if lowestHealth ~= nil and lowestHealth / lowestMaxHealth < 0.3 then
                if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily02", "ability_item_usage_leshrac.lua:ConsiderAbilityLily02:295") end; return BOT_ACTION_DESIRE_HIGH, lowestHPTarget
            end
        end
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily02", "ability_item_usage_leshrac.lua:ConsiderAbilityLily02:300") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityLily03()
    local npcBot = GetBot()
    local nCastRange = ability03:GetCastRange()
    local nRadius = 375
    local nFriendlyHeroesAttackingCount = 0
    local nFriendlyHeroesRetreatingCount = 0

    if (not ability03:IsFullyCastable()) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily03", "ability_item_usage_leshrac.lua:ConsiderAbilityLily03:313") end; return BOT_ACTION_DESIRE_NONE, 0
	end

    if lilyStatus and GetHP(npcBot) > 0.3 then
        -- 英雄进攻选点排除可疑幻象，返回人数按最终生效范围复核。
        local locationAoE = FindEnemyHeroAoELocation( npcBot, 1, npcBot:GetLocation(), nCastRange, nRadius, 0, 0)
        if ( locationAoE ~= nil and locationAoE.count > 0 ) then
		    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily03", "ability_item_usage_leshrac.lua:ConsiderAbilityLily03:319") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
	    end
    elseif not lilyStatus then
        local locationAoE = CachedFindAoELocation( npcBot, 2, false, true, npcBot:GetLocation(), nCastRange, nRadius, 0, 0)
        local tableNearbyFriendlyHeroesAttacking = CachedGetNearbyHeroes(npcBot, nCastRange, false, BOT_MODE_ATTACK)
        for _,npcFriend in pairs(tableNearbyFriendlyHeroesAttacking)
		do
            if not IsPossibleIllusion(npcFriend) then
                nFriendlyHeroesAttackingCount = nFriendlyHeroesAttackingCount + 1
            end
        end
        local tableNearbyFriendlyHeroesRetreating = CachedGetNearbyHeroes(npcBot, nCastRange, false, BOT_MODE_ATTACK)
        for _,npcFriend in pairs(tableNearbyFriendlyHeroesRetreating)
		do
            if not IsPossibleIllusion(npcFriend) then
                nFriendlyHeroesRetreatingCount = nFriendlyHeroesRetreatingCount + 1
            end
        end
        if nFriendlyHeroesAttackingCount > 1 or nFriendlyHeroesRetreatingCount > 1 then
            if ( locationAoE ~= nil and locationAoE.count > 1 ) then
		        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily03", "ability_item_usage_leshrac.lua:ConsiderAbilityLily03:339") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
	        end
        end
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily03", "ability_item_usage_leshrac.lua:ConsiderAbilityLily03:344") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityLily04()
    local npcBot = GetBot()
    local nCastRange = 99999
    local nRadius = 600
    local nFriendlyHeroesAttackingCount = 0
    local nFriendlyHeroesRetreatingCount = 0

    if (not ability04:IsFullyCastable()) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily04", "ability_item_usage_leshrac.lua:ConsiderAbilityLily04:357") end; return BOT_ACTION_DESIRE_NONE, 0
	end

    if lilyStatus and GetHP(npcBot) > 0.4 then
        local locationAoE = FindEnemyHeroAoELocation( npcBot, 3, npcBot:GetLocation(), nCastRange, nRadius, 0, 0)
        if ( locationAoE ~= nil and locationAoE.count > 2 ) then
		    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily04", "ability_item_usage_leshrac.lua:ConsiderAbilityLily04:363") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
	    end
    elseif not lilyStatus then
        local locationAoE = CachedFindAoELocation( npcBot, 4, false, true, npcBot:GetLocation(), nCastRange, nRadius, 0, 0)
        local tableNearbyFriendlyHeroesAttacking = CachedGetNearbyHeroes(npcBot, nCastRange, false, BOT_MODE_ATTACK)
        for _,npcFriend in pairs(tableNearbyFriendlyHeroesAttacking)
		do
            if not IsPossibleIllusion(npcFriend) then
                nFriendlyHeroesAttackingCount = nFriendlyHeroesAttackingCount + 1
            end
        end
        local tableNearbyFriendlyHeroesRetreating = CachedGetNearbyHeroes(npcBot, nCastRange, false, BOT_MODE_ATTACK)
        for _,npcFriend in pairs(tableNearbyFriendlyHeroesRetreating)
		do
            if not IsPossibleIllusion(npcFriend) then
                nFriendlyHeroesRetreatingCount = nFriendlyHeroesRetreatingCount + 1
            end
        end
        if nFriendlyHeroesAttackingCount > 2 then
            if ( locationAoE ~= nil and locationAoE.count > 3 ) then
		        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily04", "ability_item_usage_leshrac.lua:ConsiderAbilityLily04:383") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
	        end
        end
    end

    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityLily04", "ability_item_usage_leshrac.lua:ConsiderAbilityLily04:388") end; return BOT_ACTION_DESIRE_NONE, 0
end
