local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local X = {}
local CombatPower = require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local Buildings = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/building_rules')
local ownerBot

-- Minion 入口可独立加载，不依赖物品模块先注册同名全局函数。
local function IsKeyWordUnit(keyWord, unit)
    return string.find(unit:GetUnitName(), keyWord) ~= nil
end

local nEnemyAncient = GetAncient(GetOpposingTeam())
local RadiantFountain = Vector( -6619, -6336, 384 )
local DireFountain = Vector( 6928, 6372, 392 )

local SpecialUnits = {
	['npc_dota_phoenix_sun'] = 1,
	['npc_thdots_unit_minoriko02_box'] = 0.95,
	['npc_dota_rattletrap_cog'] = 0.9,
}

local MINION_ATTACK_INTERVAL = 0.45
local MINION_MOVE_INTERVAL = 0.65
local MINION_DEFAULT_FOLLOW_INTERVAL = 1.0
local MINION_LOCATION_BUCKET = 260

local function CanIssueMinionAction(unit)
    if unit == nil then return false end
    if unit == GetBot() then return true end

    if unit.IsCourier ~= nil then
        local ok, isCourier = pcall(function() return unit:IsCourier() end)
        if ok and isCourier == true then return true end
    end

    if unit.IsMinion == nil then return false end
    local ok, isMinion = pcall(function() return unit:IsMinion() end)
    -- 幻象只有被引擎登记为当前 Bot 的 minion 时，才允许作为 Bot Action receiver。
    return ok and isMinion == true
end

local MoveMinionToLocation

local function GetMinionUnitKey(unit)
    if unit == nil then return 'nil' end
    if unit.IsNull ~= nil then
        local ok, result = pcall(function() return unit:IsNull() end)
        if ok and result == true then return 'nil' end
    end
    if unit.entindex ~= nil then
        local ok, result = pcall(function() return unit:entindex() end)
        if ok and result ~= nil then return 'ent:' .. tostring(result) end
    end
    if unit.GetUnitName ~= nil then
        local ok, result = pcall(function() return unit:GetUnitName() end)
        if ok and result ~= nil then return 'name:' .. tostring(result) end
    end
    return tostring(unit)
end

local function GetMinionLocationKey(vLoc, bucket)
    if vLoc == nil then return 'nil' end
    if bucket == nil then bucket = MINION_LOCATION_BUCKET end
    local x = math.floor(vLoc.x / bucket + 0.5) * bucket
    local y = math.floor(vLoc.y / bucket + 0.5) * bucket
    return tostring(x) .. ':' .. tostring(y)
end

local function ShouldThrottleMinionAction(unit, actionName, targetKey, interval)
    if unit == nil then return false end
    if interval == nil then interval = MINION_MOVE_INTERVAL end
    if unit.thdMinionActionState == nil then unit.thdMinionActionState = {} end

    local now = DotaTime()
    local last = unit.thdMinionActionState[actionName]
    if last ~= nil and last.targetKey == targetKey and now - last.time < interval then
        return true
    end

    unit.thdMinionActionState[actionName] = { targetKey = targetKey, time = now }
    return false
end

local function MinionActionAttackUnit(unit, actionName, target, once, interval)
    if not CanIssueMinionAction(unit) then return false end
    if not IsValidUnit(target) then return false end
	local isBuilding = target.IsBuilding ~= nil
		and select(2, pcall(function() return target:IsBuilding() end)) == true
	if isBuilding then
		local allowed = Buildings.CanControlledUnitAttackBuilding(ownerBot, target)
		if not allowed then return false end
	end
    return Actions.Attack(unit,target,once)
end

local function MinionActionMoveToLocation(unit, actionName, vLoc, interval, bucket)
    if not CanIssueMinionAction(unit) then return false end
    if vLoc == nil then return false end
    return Actions.Move(unit,vLoc,bucket)
end

local function MinionActionAttackMove(unit, actionName, vLoc, interval, bucket)
    if not CanIssueMinionAction(unit) then return false end
    if vLoc == nil then return false end
    return Actions.Move(unit,vLoc,bucket,'attack_move')
end

local function GetStableMinionRandomLocation(unit, key, center, minRadius, maxRadius, interval)
    if unit == nil or center == nil then return center end
    if interval == nil then interval = MINION_DEFAULT_FOLLOW_INTERVAL end
    if unit.thdMinionRandomState == nil then unit.thdMinionRandomState = {} end

    local now = DotaTime()
    local stateKey = 'random_' .. tostring(key)
    local cached = unit.thdMinionRandomState[stateKey]
    if cached ~= nil and cached.location ~= nil and now - cached.time < interval then
        return cached.location
    end

    local location = GetRandomLocationWithinDist(center, minRadius, maxRadius)
    unit.thdMinionRandomState[stateKey] = { location = location, time = now }
    return location
end

function X.IllusionThink(owner, hMinionUnit)

	ownerBot = owner
	-- 外部回调先核对句柄与同队，避免对敌方查询原生幻象状态。
	if not IsValidUnit(hMinionUnit) or hMinionUnit:GetTeam() ~= GetTeam() then return end
	if not hMinionUnit:IsIllusion() then return end

	if hMinionUnit:IsIllusion() then
        if ConfuseEnemyWithIllusions(owner, hMinionUnit) > 0 then
            return
        end
    end

	hMinionUnit.attack_desire, hMinionUnit.attack_target = ConsiderAttack(hMinionUnit)
    if ConsiderRetreat(hMinionUnit, hMinionUnit.attack_target) then return end

    if hMinionUnit.attack_desire > 0 then
        if IsValidUnit(hMinionUnit.attack_target) then
			if MinionActionAttackUnit(hMinionUnit, 'illusion_attack', hMinionUnit.attack_target, false, MINION_ATTACK_INTERVAL) then
				return
			end
        end
    end

    if DotaTime() >= (hMinionUnit.nextMoveTime or 0) then
        hMinionUnit.move_desire, hMinionUnit.move_location = ConsiderMove(hMinionUnit)
        if hMinionUnit.move_desire > 0 then
            if GetUnitToLocationDistance(hMinionUnit, hMinionUnit.move_location) > 400 then
                MinionActionMoveToLocation(hMinionUnit, 'illusion_move', hMinionUnit.move_location, MINION_MOVE_INTERVAL, MINION_LOCATION_BUCKET)
            else
                local attackMoveLoc = GetStableMinionRandomLocation(hMinionUnit, 'illusion_attack_move', hMinionUnit.move_location, 0, 300, MINION_DEFAULT_FOLLOW_INTERVAL)
                MinionActionAttackMove(hMinionUnit, 'illusion_attack_move', attackMoveLoc, MINION_MOVE_INTERVAL, MINION_LOCATION_BUCKET)
            end
            hMinionUnit.nextMoveTime = DotaTime() + MINION_MOVE_INTERVAL
            return
        end

        -- Default
        local success = pcall(function()
                if ownerBot:IsAlive() then
                    local followLoc = GetStableMinionRandomLocation(hMinionUnit, 'illusion_follow_owner', ownerBot:GetLocation(), 400, 800, MINION_DEFAULT_FOLLOW_INTERVAL)
                    MinionActionMoveToLocation(hMinionUnit, 'illusion_follow_owner', followLoc, MINION_DEFAULT_FOLLOW_INTERVAL, MINION_LOCATION_BUCKET)
                else
                    MinionActionMoveToLocation(hMinionUnit, 'illusion_lane_fallback', GetClosestTeamLane(hMinionUnit), MINION_DEFAULT_FOLLOW_INTERVAL, MINION_LOCATION_BUCKET)
                end
            end)
            if not success then
                MinionActionMoveToLocation(hMinionUnit, 'illusion_lane_fallback', GetClosestTeamLane(hMinionUnit), MINION_DEFAULT_FOLLOW_INTERVAL, MINION_LOCATION_BUCKET)
            end
        hMinionUnit.nextMoveTime = DotaTime() + MINION_DEFAULT_FOLLOW_INTERVAL
    end
end

function X.DemonThink(owner, hMinionUnit)

    ownerBot = owner
	-- 外部回调先核对句柄与同队，避免对敌方查询原生幻象状态。
	if not IsValidUnit(hMinionUnit) or hMinionUnit:GetTeam() ~= GetTeam() then return end
    if IsKeyWordUnit("necronomicon",hMinionUnit) then

        --[[if IsKeyWordUnit("necronomicon_archer",hMinionUnit) then
            local abilityPurge = hMinionUnit:FindAbilityByName("necronomicon_archer_purge")
            local nCastRange = abilityPurge:GetCastRange()
            local tableNearbyEnemyHeroes = CachedGetNearbyHeroes(hMinionUnit, nCastRange, true, BOT_MODE_NONE)

            if abilityPurge:IsFullyCastable() and #tableNearbyEnemyHeroes > 0 then
                for _, enemy in pairs(tableNearbyEnemyHeroes) do
                    if ownerBot:GetActiveMode() == BOT_MODE_ATTACK and ownerBot:GetTarget() == enemy then
                        hMinionUnit:Action_UseAbilityOnEntity(abilityPurge,enemy)
                    end
                end
                hMinionUnit:Action_UseAbilityOnEntity(abilityPurge,tableNearbyEnemyHeroes[1])
            end
        end]]--
        hMinionUnit.attack_desire, hMinionUnit.attack_target = ConsiderAttack(hMinionUnit)
        if ConsiderRetreat(hMinionUnit, hMinionUnit.attack_target) then return end

        if hMinionUnit.attack_desire > 0 then
            if IsValidUnit(hMinionUnit.attack_target) then
				if MinionActionAttackUnit(hMinionUnit, 'demon_attack', hMinionUnit.attack_target, false, MINION_ATTACK_INTERVAL) then
					return
				end
            end
        end

        if DotaTime() >= (hMinionUnit.nextMoveTimeD or 0) then
            hMinionUnit.move_desire, hMinionUnit.move_location = ConsiderMove(hMinionUnit)
            if hMinionUnit.move_desire > 0 then
                if GetUnitToLocationDistance(hMinionUnit, hMinionUnit.move_location) > 400 then
                    MinionActionMoveToLocation(hMinionUnit, 'demon_move', hMinionUnit.move_location, MINION_MOVE_INTERVAL, MINION_LOCATION_BUCKET)
                else
                    local attackMoveLoc = GetStableMinionRandomLocation(hMinionUnit, 'demon_attack_move', hMinionUnit.move_location, 0, 300, MINION_DEFAULT_FOLLOW_INTERVAL)
                    MinionActionAttackMove(hMinionUnit, 'demon_attack_move', attackMoveLoc, MINION_MOVE_INTERVAL, MINION_LOCATION_BUCKET)
                end
                hMinionUnit.nextMoveTimeD = DotaTime() + MINION_MOVE_INTERVAL
                return
            end

            -- Default
            local success = pcall(function()
                if ownerBot:IsAlive() then
                    local followLoc = GetStableMinionRandomLocation(hMinionUnit, 'demon_follow_owner', ownerBot:GetLocation(), 400, 800, MINION_DEFAULT_FOLLOW_INTERVAL)
                    MinionActionMoveToLocation(hMinionUnit, 'demon_follow_owner', followLoc, MINION_DEFAULT_FOLLOW_INTERVAL, MINION_LOCATION_BUCKET)
                else
                    MinionActionMoveToLocation(hMinionUnit, 'demon_lane_fallback', GetClosestTeamLane(hMinionUnit), MINION_DEFAULT_FOLLOW_INTERVAL, MINION_LOCATION_BUCKET)
                end
            end)
            if not success then
                MinionActionMoveToLocation(hMinionUnit, 'demon_lane_fallback', GetClosestTeamLane(hMinionUnit), MINION_DEFAULT_FOLLOW_INTERVAL, MINION_LOCATION_BUCKET)
            end
            hMinionUnit.nextMoveTimeD = DotaTime() + MINION_DEFAULT_FOLLOW_INTERVAL
        end
    end
end
----------------------------------------------------------------------------------------------------
-- 幻象基础方法

function IsValidUnit(unit)
    return unit ~= nil
        and not unit:IsNull()
        and unit:IsAlive()
        and unit:CanBeSeen()
end

function IsValidTarget(unit)
	return IsValidUnit(unit)
	   and not unit:IsInvulnerable()
	   and not unit:IsAttackImmune()
end

function IsBusy(unit)
	return IsValidUnit(unit)
        and (unit:IsUsingAbility()
            or unit:IsCastingAbility()
            or unit:IsChanneling())
end

function CantMove(unit)
	return IsValidUnit(unit)
        and (unit:IsStunned()
            or unit:IsRooted()
            or unit:IsNightmared()
            or unit:IsInvulnerable() and not unit:HasModifier('modifier_fountain_invulnerability')
			or not unit:GetCurrentMovementSpeed() or unit:GetCurrentMovementSpeed() < 100
            )
end

function HasQueuedAction( unit )
	if unit ~= GetBot()
	then
		return false
	end
	return unit:NumQueuedActions() > 0
end

function CanNotUseAction( unit )
	return not unit:IsAlive()
			or HasQueuedAction( unit )
			or unit:IsInvulnerable()
			or unit:IsCastingAbility()
			or unit:IsUsingAbility()
			or unit:IsChanneling()
			or unit:IsStunned()
			or unit:IsNightmared()

end

function CanNotUseAbility( unit )
	return not IsValidUnit(unit)
			or unit:IsInvulnerable()
			or unit:IsCastingAbility()
			or unit:IsUsingAbility()
			or unit:IsChanneling()
			or unit:IsSilenced()
			or unit:IsStunned()
			or unit:IsHexed()
			or unit:IsNightmared()
end

function CantAttack(unit)
	if not IsValidUnit(unit) then return false end
	local attack = CombatPower.GetAttackSnapshot(unit)
	return attack == nil
		or unit:IsStunned()
            or unit:IsRooted()
            or unit:IsNightmared()
            or unit:IsDisarmed()
            or unit:IsInvulnerable()
			or attack.attackDamage <= 0
end

function IsInRange( bot, npcTarget, nRadius )
	if npcTarget == nil or not npcTarget:CanBeSeen() then
		return false
	end
	return GetUnitToUnitDistance( bot, npcTarget ) <= nRadius
end

function IsValidBuilding(target)
    return target ~= nil and not target:IsNull() and target:CanBeSeen() and target:IsAlive() and not target:IsInvulnerable() and target:IsBuilding()
end

function GetWeakestHero(nRadius, thisUnit)
    if IsValidUnit(thisUnit)
    then
        local nEnemyHeroes = thisUnit:GetNearbyHeroes(nRadius * 0.5, true, BOT_MODE_NONE)
        if #nEnemyHeroes == 0
        then
            nEnemyHeroes = thisUnit:GetNearbyHeroes(nRadius, true, BOT_MODE_NONE)
        end

        return GetWeakest(nEnemyHeroes)
    end

    return nil
end

function GetWeakestCreep(nRadius, hMinionUnit)
    if IsValidUnit(hMinionUnit)
    then
        local nCreeps = hMinionUnit:GetNearbyCreeps(nRadius * 0.5, true)

        if #nCreeps == 0
        then
            nCreeps = hMinionUnit:GetNearbyCreeps(nRadius, true)
        end

        return GetWeakest(nCreeps)
    end

    return nil
end

function GetWeakestTower(nRadius, hMinionUnit)
    if IsValidUnit(hMinionUnit)
    then
        if IsValidTarget(nEnemyAncient)
        and GetUnitToUnitDistance(hMinionUnit, nEnemyAncient) <= nRadius
        then
            return nEnemyAncient
        end

		local nTowers = hMinionUnit:GetNearbyTowers(nRadius, true)
        if nTowers == nil or #nTowers == 0
        then
			nTowers = hMinionUnit:GetNearbyBarracks(nRadius, true)
            if nTowers == nil or #nTowers == 0
            then
                nTowers = hMinionUnit:GetNearbyFillers(nRadius, true)
            end
        end

        return GetWeakest(nTowers)
    end

	return nil
end

function GetWeakest(unitList)
	local target = nil
	local minKillTime = 10000

	if #unitList > 0
	then
		for i = 1, #unitList
		do
			local unit = unitList[i]
			if IsValidTarget(unit) and not IsNotAllowedToAttack(unit) then
				local defense = CombatPower.GetDefenseSnapshot(unit)
				local incomingDamage = CombatPower.EstimateIncomingDamageFromSnapshot(
					defense,
					3000,
					DAMAGE_TYPE_PHYSICAL
				)
				if defense ~= nil and type(incomingDamage) == 'number'
				and incomingDamage > 0
				then
					local killUnitTime = defense.health / incomingDamage
					if killUnitTime < minKillTime then
						target = unit
						minKillTime = killUnitTime
					end
				end
			end
		end
	end

	return target
end

function IsNotAllowedToAttack(unit)
	if unit == nil or unit.GetUnitName == nil then return true end
	local ok, unit_name = pcall(function() return unit:GetUnitName() end)
	if not ok or unit_name == nil then return true end
	return unit_name == '#DOTA_OutpostName_North'
		or unit_name == '#DOTA_OutpostName_South'
		or unit_name == 'npc_dota_unit_twin_gate'
end

function IsTargetedByHero(unit)
	for _, enemy in pairs(GetUnitList(UNIT_LIST_ENEMY_HEROES))
	do
		if IsValidUnit(enemy)
		and enemy:IsHero()
		and GetUnitToUnitDistance( unit, enemy ) <= enemy:GetAttackRange() + 300
		and enemy:GetAttackTarget() == unit
		then
			return true
		end
	end

	return false
end

function IsTargetedByTower(unit)
	for _, enemy in pairs(GetUnitList(UNIT_LIST_ENEMY_BUILDINGS))
	do
		if IsValidUnit(enemy)
		and enemy:IsTower()
		and GetUnitToUnitDistance( unit, enemy ) <= enemy:GetAttackRange() + 300
		and enemy:GetAttackTarget() == unit
		then
			return true
		end
	end

	return false
end

function IsTargetedByCreep(unit)
	for _, enemy in pairs(GetUnitList(UNIT_LIST_ENEMY_CREEPS))
	do
		if IsValidUnit(enemy)
		and enemy:IsCreep()
		and GetUnitToUnitDistance( unit, enemy ) <= enemy:GetAttackRange() + 300
		and enemy:GetAttackTarget() == unit
		then
			return true
		end
	end

    for _, enemy in pairs(GetUnitList(UNIT_LIST_NEUTRAL_CREEPS))
	do
		if IsValidUnit(enemy)
		and enemy:IsCreep()
		and GetUnitToUnitDistance( unit, enemy ) <= enemy:GetAttackRange() + 300
		and enemy:GetAttackTarget() == unit
		then
			return true
		end
	end

	return false
end

function GetHP( unit )
	if unit == nil then return 0 end
	local ok, nCurHealth, nMaxHealth = pcall(function()
		if unit:IsNull() or not unit:CanBeSeen() then return nil, nil end
		return unit:GetHealth(), unit:GetMaxHealth()
	end)
	if not ok or type(nCurHealth) ~= 'number' or type(nMaxHealth) ~= 'number' or nMaxHealth <= 0 then
		-- 不可见目标不再读取实时血量，按不可用目标处理，避免跨帧句柄触发原生警告。
		return 0
	end
	if nCurHealth <= 0 then return 0 end
	return nCurHealth / nMaxHealth
end

function GetTeamFountain()

	local Team = GetTeam()
	if Team == TEAM_DIRE
	then
		return DireFountain
	else
		return RadiantFountain
	end
end

function IsValid( nTarget )
	return nTarget ~= nil
			and not nTarget:IsNull()
			and nTarget:CanBeSeen()
			and nTarget:IsAlive()
			and not nTarget:IsBuilding()
end

function IsRunning( bot )
	if not bot:IsAlive() then return false end

	return bot:GetAnimActivity() == ACTIVITY_RUN
end

function IsChasingTarget( bot, nTarget )
	if IsRunning( bot )
		and IsRunning( nTarget )
		and bot:IsFacingLocation( nTarget:GetLocation(), 20 )
		and not nTarget:IsFacingLocation( bot:GetLocation(), 150 )
	then
		return true
	end
	return false
end

function GetClosestTeamLane(unit)
	local v_top_lane = GetLaneFrontLocation(GetTeam(), LANE_TOP, 0)
	local v_mid_lane = GetLaneFrontLocation(GetTeam(), LANE_MID, 0)
	local v_bot_lane = GetLaneFrontLocation(GetTeam(), LANE_BOT, 0)

	local dist_from_top = GetUnitToLocationDistance(unit, v_top_lane)
	local dist_from_mid = GetUnitToLocationDistance(unit, v_mid_lane)
	local dist_from_bot = GetUnitToLocationDistance(unit, v_bot_lane)

	if dist_from_top < dist_from_mid and dist_from_top < dist_from_bot
	then
		return v_top_lane
	elseif dist_from_mid < dist_from_top and dist_from_mid < dist_from_bot
	then
		return v_mid_lane
	elseif dist_from_bot < dist_from_top and dist_from_bot < dist_from_mid
	then
		return v_bot_lane
	end

	return v_mid_lane
end

function GetRandomLocationWithinDist(sLoc, minDist, maxDist)
	local randomAngle = math.random() * 2 * math.pi
	local randomDist = math.random(minDist, maxDist)
	local newX = sLoc.x + randomDist * math.cos(randomAngle)
	local newY = sLoc.y + randomDist * math.sin(randomAngle)
	return Vector(newX, newY, sLoc.z)
end

function GetSpecialUnits()
	return SpecialUnits
end
----------------------------------------------------------------------------------------------------
-- 幻象逻辑用方法

-- 幻象迷惑对手
function ConfuseEnemyWithIllusions(bot, hMinionUnit)
    if IsValidUnit(bot) and GetHP(bot) < 0.4 and bot:GetActiveMode() == BOT_MODE_RETREAT then
        local retreatDirection = bot:GetFacing()
        local oppositeDirection = (retreatDirection + 180) % 360
        local confuseDistance = 800 -- distance illusions will move
        local confuseLocation = hMinionUnit:GetLocation() +
            Vector(confuseDistance * math.cos(math.rad(oppositeDirection)), confuseDistance * math.sin(math.rad(oppositeDirection))) + RandomVector(50)
        MinionActionMoveToLocation(hMinionUnit, 'illusion_confuse', confuseLocation, 0.8, MINION_LOCATION_BUCKET)
        return 1
    end
    return 0
end

function ConsiderRetreat(hMinionUnit, hTarget)
    -- 保留独立调用入口的同队约束，再读取幻象状态。
    if not IsValidUnit(hMinionUnit) or hMinionUnit:GetTeam() ~= GetTeam() then return nil end
    if hMinionUnit:IsIllusion() then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderRetreat", "thd2_illusion.lua:ConsiderRetreat:582") end; return nil end
    if ((IsValidUnit(hTarget) and GetHP(hTarget) > 0.5 and hTarget:IsFacingLocation( hMinionUnit:GetLocation(), 20 ))
        or GetHP(hMinionUnit) < 0.25)
    and GetHP(hMinionUnit) < 0.3
    and hMinionUnit:GetHealth() < 300
     then
        MinionActionMoveToLocation(hMinionUnit, 'minion_retreat_fountain', GetTeamFountain(), 1.0, MINION_LOCATION_BUCKET)
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderRetreat", "thd2_illusion.lua:ConsiderRetreat:589") end; return 1
    end
    if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderRetreat", "thd2_illusion.lua:ConsiderRetreat:591") end; return nil
end

function IsTargetInShouldAimToAttackRange(hMinionUnit, target, nMaxRange)
    if not IsValidUnit(target) then return false end
    return GetUnitToUnitDistance(hMinionUnit, target) <= hMinionUnit:GetAttackRange()
        or (not CantMove(hMinionUnit) and GetUnitToUnitDistance(hMinionUnit, target) < math.min(hMinionUnit:GetAttackRange() * 3, nMaxRange))
end

function ConsiderAttack(hMinionUnit)
	if CantAttack(hMinionUnit)
    then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAttack", "thd2_illusion.lua:ConsiderAttack:603") end; return BOT_ACTION_DESIRE_NONE, nil
    end

	local hTarget = GetAttackTarget(hMinionUnit)

	if hTarget ~= nil and not IsNotAllowedToAttack(hTarget)
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAttack", "thd2_illusion.lua:ConsiderAttack:610") end; return BOT_ACTION_DESIRE_HIGH, hTarget
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAttack", "thd2_illusion.lua:ConsiderAttack:613") end; return BOT_ACTION_DESIRE_NONE, nil
end

function GetAttackTarget(hMinionUnit)
	-- 每个召唤物独立限制全图选敌，未找到目标也等待下一次扫描。
	local now = GameTime()
	local last = hMinionUnit.thdAttackScanAt
	if not last or now < last or now - last >= 0.4 then
		hMinionUnit.thdAttackScanAt = now
		hMinionUnit.thdAttackCandidate = ComputeAttackTarget(hMinionUnit)
	end
	local target = hMinionUnit.thdAttackCandidate
	if IsValidUnit(target) and target:GetTeam() ~= hMinionUnit:GetTeam() then return target end
end

function ComputeAttackTarget(hMinionUnit)
	local target = nil
	local bot = GetBot()
	if not IsValidUnit(hMinionUnit) or not IsValidUnit(bot) then return nil end

    for _, enemy in pairs(GetUnitList(UNIT_LIST_ENEMIES))
    do
        if IsValid(enemy)
        then
            local enemyName = enemy:GetUnitName()
            local specialUnits = GetSpecialUnits()

            if specialUnits[enemyName]
            and enemy:GetTeam() ~= hMinionUnit:GetTeam()
            and GetUnitToUnitDistance(hMinionUnit, enemy) <= specialUnits[enemyName] * 1600
            and RandomInt(0, 100) <= specialUnits[enemyName] * 100
            then
                return enemy
            end
        end
    end

    if GetUnitToUnitDistance(bot, hMinionUnit) < 1600
    then
        local nInRangeEnemy = CachedGetNearbyHeroes( bot, 1200, true, BOT_MODE_NONE )
        if #nInRangeEnemy > 0 then target = bot:GetAttackTarget() end
    end

	if target == nil
    or bot:GetActiveMode() == BOT_MODE_RETREAT
    or (IsTargetedByHero(bot) and bot:GetAttackTarget() == nil)
	then
		target = GetWeakestHero(1600, hMinionUnit)
		if target == nil then target = GetWeakestCreep(1600, hMinionUnit) end
		if target == nil then target = GetWeakestTower(1600, hMinionUnit) end
	end

    if target ~= nil
    then
        if not target:IsBuilding()
        and not target:IsTower()
        and target ~= GetAncient(GetOpposingTeam())
        and IsTargetUnderEnemyTower(hMinionUnit, target)
        then
            if GetHP(target) > 0.25
            and bot:IsAlive()
            and not IsChasingTarget(bot, target)
            then
                return bot:GetAttackTarget()
            end
        end
    end

	return target
end

function ConsiderMove(hMinionUnit)
	if not IsValidUnit(hMinionUnit) then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMove", "thd2_illusion.lua:ConsiderMove:680") end; return BOT_MODE_DESIRE_NONE, nil end
	if CanNotUseAction(hMinionUnit) or CantMove(hMinionUnit) then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMove", "thd2_illusion.lua:ConsiderMove:681") end; return BOT_MODE_DESIRE_NONE, nil end

    local bot = GetBot()

    if GetUnitToUnitDistance(bot, hMinionUnit) > 1600
    or not bot:IsAlive()
    or bot:HasModifier('modifier_teleporting')
    then
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMove", "thd2_illusion.lua:ConsiderMove:689") end; return BOT_ACTION_DESIRE_HIGH, GetClosestTeamLane(hMinionUnit)
    else
        local ownerOffset = GetStableMinionRandomLocation(hMinionUnit, 'minion_owner_formation', bot:GetLocation(), 420, 760, MINION_DEFAULT_FOLLOW_INTERVAL)
        if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMove", "thd2_illusion.lua:ConsiderMove:692") end; return BOT_ACTION_DESIRE_HIGH, ownerOffset
    end
end

function IsTargetUnderEnemyTower(hMinionUnit, unit)
    local nEnemyTowers = hMinionUnit:GetNearbyTowers(1600, true)
    if nEnemyTowers then
        if IsValidBuilding(nEnemyTowers[1])
        and IsValidUnit(unit)
        and IsInRange(unit, nEnemyTowers[1], 880)
        then
            return true
        end
    end

    return false
end

function IsMinionInLane(hMinionUnit, lane)
	local bot = GetBot()
    for _, ally in pairs(GetUnitList(UNIT_LIST_ALLIES))
    do
        if IsValid(ally)
        and hMinionUnit ~= ally
        and ally:IsIllusion()
        and string.find(bot:GetUnitName(), ally:GetUnitName())
        then
            if ally.to_farm_lane == lane
            or GetUnitToLocationDistance(ally, GetLaneFrontLocation(GetTeam(), lane, 0)) < 1600
            then
                return true
            end
        end
    end

    return false
end

return X
