local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
require(GetScriptDirectory() .. "/thd2_item_usage")
local J = require(GetScriptDirectory() .. "/THDFuncLib/thd_func")
local Control = require(GetScriptDirectory() .. '/THDFuncLib/control_advice')
local BotProfile = require(GetScriptDirectory() .. "/THDFuncLib/bot_profile")

local WOLF_UNIT_NAME = "ability_momiji_Spawn_unit"
local MOMIJI03_MIN_ACQUIRE_RANGE = 700
local MOMIJI03_EXTRA_ACQUIRE_RANGE = 550

local function GetBuildProfile(bot)
	local profile = BotProfile.GetProfile(bot)
	if profile ~= nil then return profile end
	-- 新物理加点与前排加点会出现相同技能等级组合，不能再靠技能等级可靠反推定位。
	return BotProfile.FRONTLINE
end

local function IsAbilityReady(ability)
	if ability == nil then return false end
	if ability.IsNull ~= nil and ability:IsNull() then return false end
	if ability.IsTrained ~= nil and not ability:IsTrained() then return false end
	return ability:IsFullyCastable()
end

local function IsValidVisibleUnit(unit)
	return unit ~= nil
		and not unit:IsNull()
		and unit:IsAlive()
		and unit:CanBeSeen()
end

local function IsValidEnemyHero(unit)
	return IsValidVisibleUnit(unit)
		and unit:IsHero()
		and IsValidCastTarget(unit, true, true)
end

local function IsInCastRange(bot, target, castRange)
	return target ~= nil and GetUnitToUnitDistance(bot, target) <= castRange
end

local function GetVisibleEnemyHeroes()
	local enemies = {}
	for _, enemy in pairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
		if IsValidEnemyHero(enemy) then
			table.insert(enemies, enemy)
		end
	end
	return enemies
end

local function CountNearbyEnemies(bot, enemies, radius)
	local count = 0
	for _, enemy in pairs(enemies) do
		if GetUnitToUnitDistance(bot, enemy) <= radius then
			count = count + 1
		end
	end
	return count
end

local function GetProperEnemyHero(bot)
	local target = J.GetProperTarget(bot)
	if IsValidEnemyHero(target) then
		return target
	end
	return nil
end

local heroCluster

local function CountAt(enemies, point, radius)
	local count = 0
	for _, enemy in ipairs(enemies) do
		if GetUnitToLocationDistance(enemy, point) <= radius then count = count + 1 end
	end
	return count
end

local function GetBestHeroCluster(enemies, radius, castPoint)
	local now = GameTime()
	-- 全图英雄聚类只周期性搜索新中心，其余回调按当前预测落点和名单复核。
	if heroCluster and now >= heroCluster.at and now - heroCluster.at < 0.20 then
		for _, enemy in ipairs(enemies) do
			if enemy == heroCluster.target then
				local point = enemy:GetExtrapolatedLocation(castPoint)
				return CountAt(enemies, point, radius), point
			end
		end
		return 0, nil
	end
	local bestCount, bestLocation = 0, nil
	heroCluster = {at=now}
	for _, enemy in ipairs(enemies) do
		local point = enemy:GetExtrapolatedLocation(castPoint)
		local count = CountAt(enemies, point, radius)
		if count > bestCount then
			bestCount, bestLocation, heroCluster.target = count, point, enemy
		end
	end
	return bestCount, bestLocation
end

local creepCluster

local function GetBestCreepCluster(radius)
	local now = GameTime()
	if creepCluster and now >= creepCluster.at and now - creepCluster.at < 0.25 and creepCluster.radius == radius then
		local count = 0
		for _, creep in ipairs(creepCluster.members) do
			if IsValidVisibleUnit(creep) and creep:GetTeam() ~= GetTeam()
			and GetUnitToLocationDistance(creep, creepCluster.point) <= radius then count = count + 1 end
		end
		return count, creepCluster.point
	end
	local creeps = {}
	for _, creep in pairs(GetUnitList(UNIT_LIST_ENEMY_CREEPS)) do
		if IsValidVisibleUnit(creep) and creep:IsCreep() then
			table.insert(creeps, creep)
		end
	end

	local bestLocation = nil
	local bestCount = 0
	for _, candidate in pairs(creeps) do
		local location = candidate:GetLocation()
		local count = 0
		for _, creep in pairs(creeps) do
			if GetUnitToLocationDistance(creep, location) <= radius then
				count = count + 1
			end
		end
		if count > bestCount then
			bestCount = count
			bestLocation = location
		end
	end
	-- 全图兵线聚类只在刷新时做两两比较。期间只复核获选圈内的可见兵，空圈同样限频。
	creepCluster = {at=now, radius=radius, point=bestLocation, members={}}
	if bestLocation then
		for _, creep in ipairs(creeps) do
			if GetUnitToLocationDistance(creep, bestLocation) <= radius then
				creepCluster.members[#creepCluster.members + 1] = creep
			end
		end
	end
	return bestCount, bestLocation
end

local function GetAliveWolves()
	local wolves = {}
	for _, unit in pairs(UnitScan.Units(UNIT_LIST_ALLIES, WOLF_UNIT_NAME)) do
		if IsValidVisibleUnit(unit) and unit:GetUnitName() == WOLF_UNIT_NAME then
			table.insert(wolves, unit)
		end
	end
	return wolves
end

local function GetExpectedWolfCount(bot)
	local talent = bot:GetAbilityByName("special_bonus_unique_momiji_1")
	return 2 + ((talent ~= nil and talent:GetLevel() > 0) and 1 or 0)
end

local function GetAverageHealthPercent(units)
	if #units == 0 then return 0 end
	local total = 0
	for _, unit in pairs(units) do
		total = total + J.GetHP(unit)
	end
	return total / #units
end

local function GetMomiji03AcquireRange(ability)
	return math.max(MOMIJI03_MIN_ACQUIRE_RANGE, ability:GetCastRange() + MOMIJI03_EXTRA_ACQUIRE_RANGE)
end

local function IsTeleporting(enemy)
	return enemy:HasModifier("modifier_teleporting")
		or enemy:HasModifier("modifier_teleporting_root_logic")
end

local function ShouldChainMomiji03(bot, ability, target)
	-- 保留原追近行为；只有已在施法范围内的普通压制才参考当前接控窗口。
	if GetUnitToUnitDistance(bot, target) > ability:GetCastRange() then return true end
	return Control.Evaluate(target, { impactDelay = ability:GetCastPoint() }).decision == 'ALLOW'
end

local function ConsiderMomiji03Emergency(bot, ability, enemies)
	if bot:IsSilenced() or not IsAbilityReady(ability) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji03Emergency", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji03Emergency:155") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local castRange = ability:GetCastRange()
	local acquireRange = GetMomiji03AcquireRange(ability)

	-- 回城和传送不一定稳定表现为 IsChanneling，显式检查两个传送 modifier。
	for _, enemy in pairs(enemies) do
		if IsInCastRange(bot, enemy, castRange + 50) and IsTeleporting(enemy) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji03Emergency", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji03Emergency:164") end; return BOT_ACTION_DESIRE_ABSOLUTE, enemy
		end
	end

	for _, enemy in pairs(enemies) do
		if IsInCastRange(bot, enemy, castRange + 50) and enemy:IsChanneling() then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji03Emergency", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji03Emergency:170") end; return BOT_ACTION_DESIRE_ABSOLUTE, enemy
		end
	end

	local damage = ability:GetAbilityDamage()
	for _, enemy in pairs(enemies) do
		if IsInCastRange(bot, enemy, acquireRange)
		and J.CanKillTarget(enemy, damage, DAMAGE_TYPE_MAGICAL)
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji03Emergency", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji03Emergency:179") end; return BOT_ACTION_DESIRE_VERYHIGH, enemy
		end
	end

	-- 强控制无需等到技能本身能够斩杀；进攻时主动压制七成血以下目标并衔接普攻。
	if J.IsGoingOnSomeone(bot) then
		local pressureTarget = nil
		local lowestHP = 1.1
		for _, enemy in pairs(enemies) do
			local hp = J.GetHP(enemy)
			if hp <= 0.7
			and hp < lowestHP
			and IsInCastRange(bot, enemy, acquireRange)
			and ShouldChainMomiji03(bot, ability, enemy)
			then
				pressureTarget = enemy
				lowestHP = hp
			end
		end
		if pressureTarget ~= nil then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji03Emergency", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji03Emergency:199") end; return BOT_ACTION_DESIRE_VERYHIGH, pressureTarget
		end
	end

	if J.IsSeriouslyRetreating(bot, 'ability_thdots_momiji03') then
		local closest = nil
		local closestDistance = math.huge
		for _, enemy in pairs(enemies) do
			local distance = GetUnitToUnitDistance(bot, enemy)
			if distance <= castRange + 250
			and distance < closestDistance
			and bot:WasRecentlyDamagedByHero(enemy, 2.0)
			then
				closest = enemy
				closestDistance = distance
			end
		end
		if closest ~= nil then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji03Emergency", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji03Emergency:217") end; return BOT_ACTION_DESIRE_VERYHIGH, closest
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji03Emergency", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji03Emergency:221") end; return BOT_ACTION_DESIRE_NONE, nil
end

local function ConsiderMomiji03Offensive(bot, ability, enemies)
	if bot:IsSilenced() or not IsAbilityReady(ability) or not J.IsGoingOnSomeone(bot) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji03Offensive", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji03Offensive:226") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	local acquireRange = GetMomiji03AcquireRange(ability)
	local target = GetProperEnemyHero(bot)
	if target ~= nil and IsInCastRange(bot, target, acquireRange)
	and ShouldChainMomiji03(bot, ability, target) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji03Offensive", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji03Offensive:233") end; return BOT_ACTION_DESIRE_VERYHIGH, target
	end

	local closest = nil
	local closestDistance = math.huge
	for _, enemy in pairs(enemies) do
		local distance = GetUnitToUnitDistance(bot, enemy)
		if distance <= acquireRange and distance < closestDistance
		and ShouldChainMomiji03(bot, ability, enemy) then
			closest = enemy
			closestDistance = distance
		end
	end
	if closest ~= nil then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji03Offensive", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji03Offensive:247") end; return BOT_ACTION_DESIRE_HIGH, closest
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji03Offensive", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji03Offensive:249") end; return BOT_ACTION_DESIRE_NONE, nil
end

local function ConsiderMomiji04(bot, ability, enemies)
	if bot:IsSilenced()
	or not bot:HasModifier("modifier_item_wanbaochui")
	or not IsAbilityReady(ability)
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji04", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji04:257") end; return BOT_ACTION_DESIRE_NONE
	end

	local nearbyEnemies = 0
	for _, enemy in pairs(enemies) do
		if GetUnitToUnitDistance(bot, enemy) <= 1400 then
			nearbyEnemies = nearbyEnemies + 1
		end
	end
	if nearbyEnemies >= 2
	and (J.IsGoingOnSomeone(bot) or J.IsInTeamFight(bot, 1400))
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji04", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji04:269") end; return BOT_ACTION_DESIRE_VERYHIGH
	end

	if J.IsSeriouslyRetreating(bot, 'ability_thdots_momiji04') and nearbyEnemies >= 1 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji04", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji04:273") end; return BOT_ACTION_DESIRE_VERYHIGH
	end

	local target = GetProperEnemyHero(bot)
	if J.IsGoingOnSomeone(bot) and target ~= nil then
		local distance = GetUnitToUnitDistance(bot, target)
		if distance > bot:GetAttackRange() + 100 and distance <= 1600 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji04", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji04:280") end; return BOT_ACTION_DESIRE_HIGH
		end
	end

	for i = 1, #GetTeamPlayers(GetTeam()) do
		local ally = GetTeamMember(i)
		if ally ~= nil and ally:IsAlive() then
			local enemiesNearAlly = 0
			for _, enemy in pairs(enemies) do
				if GetUnitToUnitDistance(ally, enemy) <= 1200 then
					enemiesNearAlly = enemiesNearAlly + 1
				end
			end
			if enemiesNearAlly >= 2 and J.IsInTeamFight(ally, 1200) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji04", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji04:294") end; return BOT_ACTION_DESIRE_VERYHIGH
			end
			if enemiesNearAlly >= 1
			and J.GetHP(ally) < 0.35
			and ally:WasRecentlyDamagedByAnyHero(2.0)
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji04", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji04:300") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji04", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji04:305") end; return BOT_ACTION_DESIRE_NONE
end

local function ConsiderMomiji02(bot, ability, enemies)
	if bot:IsSilenced() or not IsAbilityReady(ability) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji02", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji02:310") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- 二技能的 KV 施法距离为 0，但游戏侧按全图点目标处理。
	local radius = ability:GetSpecialValueInt("radius")
	local castPoint = ability:GetCastPoint()
	local heroCount, heroLocation = GetBestHeroCluster(enemies, radius, castPoint)
	if heroCount >= 2 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji02", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji02:318") end; return BOT_ACTION_DESIRE_VERYHIGH, heroLocation
	end

	local target = J.GetProperTarget(bot)
	if J.IsDoingRoshan(bot) and J.IsRoshan(target) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji02", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji02:323") end; return BOT_ACTION_DESIRE_HIGH, target:GetLocation()
	end

	local heroTarget = GetProperEnemyHero(bot)
	if J.IsGoingOnSomeone(bot)
	and bot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH
	and heroTarget ~= nil
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji02", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji02:331") end; return BOT_ACTION_DESIRE_HIGH, heroTarget:GetExtrapolatedLocation(castPoint)
	end

	if J.IsDefending(bot) or J.IsPushing(bot) or bot:GetActiveMode() == BOT_MODE_LANING then
		if J.GetMP(bot) >= 0.4 then
			local creepCount, creepLocation = GetBestCreepCluster(radius)
			if creepCount >= 4 then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji02", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji02:338") end; return BOT_ACTION_DESIRE_MODERATE, creepLocation
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji02", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji02:343") end; return BOT_ACTION_DESIRE_NONE, nil
end

local function ConsiderMomiji01(bot, ability)
	if bot:IsSilenced() or not IsAbilityReady(ability) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji01", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji01:348") end; return BOT_ACTION_DESIRE_NONE
	end

	local wolves = GetAliveWolves()
	local expectedCount = GetExpectedWolfCount(bot)
	if #wolves >= expectedCount then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji01", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji01:354") end; return BOT_ACTION_DESIRE_NONE
	end

	local mode = bot:GetActiveMode()
	local isCombat = J.IsGoingOnSomeone(bot)
	local isObjective = J.IsRoshanCommitmentActive(bot) or J.IsPushing(bot)
	local isFarm = mode == BOT_MODE_FARM
	local isDefend = J.IsDefending(bot)
	local laneCreeps = bot:GetNearbyLaneCreeps(800, true)
	local hasLaningWave = mode == BOT_MODE_LANING
		and J.GetMP(bot) >= 0.5
		and laneCreeps ~= nil
		and #laneCreeps >= 3

	if #wolves > 0 then
		local packIsWeak = GetAverageHealthPercent(wolves) < 0.45
		if not packIsWeak and not isCombat and not isObjective then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji01", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji01:371") end; return BOT_ACTION_DESIRE_NONE
		end
	end

	if isCombat or isObjective or isFarm or isDefend or hasLaningWave then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji01", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji01:376") end; return BOT_ACTION_DESIRE_HIGH
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderMomiji01", "ability_item_usage_bounty_hunter.lua:ConsiderMomiji01:378") end; return BOT_ACTION_DESIRE_NONE
end

local function TryUseTsundere(bot, enemies)
	local item = IsItemAvailable("item_tsundere")
	if item == nil or not item:IsFullyCastable() then return false end

	local underPressure = bot:WasRecentlyDamagedByAnyHero(1.5)
	local nearbyEnemies = CountNearbyEnemies(bot, enemies, 850)
	if underPressure
	and nearbyEnemies > 0
	and (J.GetHP(bot) < 0.35 or (J.IsSeriouslyRetreating(bot) and J.GetHP(bot) < 0.55))
	then
		bot:Action_UseAbility(item); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, item, "ability_item_usage_bounty_hunter.lua:TryUseTsundere:391", "Action_UseAbility", nil, nil, nil) end) end
		return true
	end
	return false
end

local function TryUseTrinity(bot, enemies)
	local item = IsItemAvailable("item_trinity") or IsItemAvailable("item_esdw")
	if item == nil or not item:IsFullyCastable() then return false end
	local shouldPreShield = CountNearbyEnemies(bot, enemies, 1200) >= 2
		and (J.IsGoingOnSomeone(bot) or J.IsInTeamFight(bot, 1200))
	if shouldPreShield or ConsiderItemShield(item) > BOT_ACTION_DESIRE_NONE then
		bot:Action_UseAbility(item); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, item, "ability_item_usage_bounty_hunter.lua:TryUseTrinity:403", "Action_UseAbility", nil, nil, nil) end) end
		return true
	end
	return false
end

local function TryUseFlowerUmbrella(bot, enemies, profile)
	if profile ~= BotProfile.FRONTLINE then return false end
	local item = IsItemAvailable("item_flower_umbrella")
	if item == nil or not item:IsFullyCastable() then return false end

	local nearbyEnemies = CountNearbyEnemies(bot, enemies, 1200)
	local isCommittedFight = nearbyEnemies >= 2 and J.IsInTeamFight(bot, 1200)
	local isCommittedAttack = nearbyEnemies >= 1
		and J.IsGoingOnSomeone(bot)
		and bot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH
	local isUnderPressure = nearbyEnemies >= 1
		and bot:WasRecentlyDamagedByAnyHero(2.0)
		and (J.GetHP(bot) < 0.7 or J.IsSeriouslyRetreating(bot))

	-- 花伞护盾按每名友军的力量逐次格挡物理伤害，开团前或承压时提前覆盖队伍。
	if isCommittedFight or isCommittedAttack or isUnderPressure then
		bot:Action_UseAbility(item); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, item, "ability_item_usage_bounty_hunter.lua:TryUseFlowerUmbrella:425", "Action_UseAbility", nil, nil, nil) end) end
		return true
	end
	return false
end

local function TryUseDragonStar(bot, enemies, profile)
	local item = IsItemAvailable("item_dragon_star")
	if item == nil or not item:IsFullyCastable() then return false end

	if J.IsSeriouslyRetreating(bot)
	and bot:WasRecentlyDamagedByAnyHero(2.0)
	and CountNearbyEnemies(bot, enemies, 1000) > 0
	then
		bot:Action_UseAbility(item); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, item, "ability_item_usage_bounty_hunter.lua:TryUseDragonStar:439", "Action_UseAbility", nil, nil, nil) end) end
		return true
	end

	local isEngaging = J.IsGoingOnSomeone(bot) or J.IsInTeamFight(bot, 1200)
	local engageRange = profile == BotProfile.FRONTLINE and 950 or 800
	if isEngaging
	and bot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH
	and CountNearbyEnemies(bot, enemies, engageRange) > 0
	then
		bot:Action_UseAbility(item); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, item, "ability_item_usage_bounty_hunter.lua:TryUseDragonStar:449", "Action_UseAbility", nil, nil, nil) end) end
		return true
	end
	return false
end

local function IsAlreadyHardDisabled(enemy)
	return enemy:IsStunned() or enemy:IsHexed()
end

local function TryUseYukkuri(bot, enemies, profile, interruptOnly)
	if profile ~= BotProfile.FRONTLINE then return false end
	local item = IsItemAvailable("item_yukkuri_stick")
	if item == nil or not item:IsFullyCastable() then return false end
	local castRange = item:GetCastRange()

	for _, enemy in pairs(enemies) do
		if GetUnitToUnitDistance(bot, enemy) <= castRange
		and CanCastStunOnTarget(enemy)
		and not IsAlreadyHardDisabled(enemy)
		and (enemy:IsChanneling() or IsTeleporting(enemy))
		then
			bot:Action_UseAbilityOnEntity(item, enemy); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, item, "ability_item_usage_bounty_hunter.lua:TryUseYukkuri:471", "Action_UseAbilityOnEntity", enemy, nil, nil) end) end
			return true
		end
	end
	if interruptOnly then return false end

	if J.IsSeriouslyRetreating(bot) then
		local closest = nil
		local closestDistance = math.huge
		for _, enemy in pairs(enemies) do
			local distance = GetUnitToUnitDistance(bot, enemy)
			if distance <= castRange
			and distance < closestDistance
			and not IsAlreadyHardDisabled(enemy)
			and bot:WasRecentlyDamagedByHero(enemy, 2.0)
			then
				closest = enemy
				closestDistance = distance
			end
		end
		if closest ~= nil then
			bot:Action_UseAbilityOnEntity(item, closest); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, item, "ability_item_usage_bounty_hunter.lua:TryUseYukkuri:492", "Action_UseAbilityOnEntity", closest, nil, nil) end) end
			return true
		end
	end

	local target = GetProperEnemyHero(bot)
	if target ~= nil
	and J.IsGoingOnSomeone(bot)
	and bot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH
	and GetUnitToUnitDistance(bot, target) <= castRange
	and CanCastStunOnTarget(target)
	-- 只迁移普通进攻物品接控；上方紧急打断和撤退分支保留英雄策略。
	and Control.Evaluate(target, { impactDelay = item:GetCastPoint() }).decision == 'ALLOW'
	then
		bot:Action_UseAbilityOnEntity(item, target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, item, "ability_item_usage_bounty_hunter.lua:TryUseYukkuri:506", "Action_UseAbilityOnEntity", target, nil, nil) end) end
		return true
	end
	return false
end

local function TryUseRetreatHorseKing(bot)
	if not J.IsSeriouslyRetreating(bot) then return false end
	local item = IsItemAvailable("item_horse_king")
	if item ~= nil and item:IsFullyCastable() and ConsiderItemHorseKing(item) > BOT_ACTION_DESIRE_NONE then
		bot:Action_UseAbility(item); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, item, "ability_item_usage_bounty_hunter.lua:TryUseRetreatHorseKing:516", "Action_UseAbility", nil, nil, nil) end) end
		return true
	end
	return false
end

local function TryUseHorseKing(bot)
	local horseKing = IsItemAvailable("item_horse_king")
	if horseKing ~= nil
	and horseKing:IsFullyCastable()
	and ConsiderItemHorseKing(horseKing) > BOT_ACTION_DESIRE_NONE
	then
		bot:Action_UseAbility(horseKing); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, horseKing, "ability_item_usage_bounty_hunter.lua:TryUseHorseKing:528", "Action_UseAbility", nil, nil, nil) end) end
		return true
	end
	return false
end


local function TryUseHorseRed(bot)
	local horseRed = IsItemAvailable("item_horse_red")
	if horseRed ~= nil
	and horseRed:IsFullyCastable()
	and ConsiderItemHorseRed(horseRed) > BOT_ACTION_DESIRE_NONE
	then
		bot:Action_UseAbility(horseRed); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, horseRed, "ability_item_usage_bounty_hunter.lua:TryUseHorseRed:541", "Action_UseAbility", nil, nil, nil) end) end
		return true
	end
	return false
end

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
	if not IsBotAwake() then return end

	local bot = GetBot()
	if J.CanNotUseAction(bot) then return end

	local ability01 = bot:GetAbilityByName("ability_thdots_momiji01")
	local ability02 = bot:GetAbilityByName("ability_thdots_momiji02")
	local ability03 = bot:GetAbilityByName("ability_thdots_momiji03")
	local ability04 = bot:GetAbilityByName("ability_thdots_momiji04")
	local enemies = GetVisibleEnemyHeroes()
	local profile = GetBuildProfile(bot)

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderMomiji03Emergency") end; local desire, target = ConsiderMomiji03Emergency(bot, ability03, enemies); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:desire", "ConsiderMomiji03Emergency") end
	if desire > BOT_ACTION_DESIRE_NONE and target ~= nil then
		bot:Action_UseAbilityOnEntity(ability03, target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, ability03, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:562", "Action_UseAbilityOnEntity", target, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:desire", nil) end) end
		return
	end
	-- 三技能够不到时，前排路线再用800距离油库里处理持续施法和传送。
	if TryUseYukkuri(bot, enemies, profile, true) then return end

	if TryUseTsundere(bot, enemies) then return end
	if TryUseTrinity(bot, enemies) then return end
	if TryUseRetreatHorseKing(bot) then return end
	if TryUseDragonStar(bot, enemies, profile) then return end
	if TryUseFlowerUmbrella(bot, enemies, profile) then return end
	-- 红马仅在共享 helper 判定脱战恢复安全时抢在进攻技能前使用。
	if TryUseHorseRed(bot) then return end
	if TryUseYukkuri(bot, enemies, profile, false) then return end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderMomiji04") end; desire = ConsiderMomiji04(bot, ability04, enemies); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:desire", "ConsiderMomiji04") end
	if desire > BOT_ACTION_DESIRE_NONE then
		bot:Action_UseAbility(ability04); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, ability04, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:579", "Action_UseAbility", nil, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:desire", nil) end) end
		return
	end

	local location
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderMomiji02") end; desire, location = ConsiderMomiji02(bot, ability02, enemies); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:desire", "ConsiderMomiji02") end
	if desire > BOT_ACTION_DESIRE_NONE and location ~= nil then
		bot:Action_UseAbilityOnLocation(ability02, location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, ability02, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:586", "Action_UseAbilityOnLocation", location, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderMomiji01") end; desire = ConsiderMomiji01(bot, ability01); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:desire", "ConsiderMomiji01") end
	if desire > BOT_ACTION_DESIRE_NONE then
		bot:Action_UseAbility(ability01); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, ability01, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:592", "Action_UseAbility", nil, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:desire", nil) end) end
		return
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderMomiji03Offensive") end; desire, target = ConsiderMomiji03Offensive(bot, ability03, enemies); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:desire", "ConsiderMomiji03Offensive") end
	if desire > BOT_ACTION_DESIRE_NONE and target ~= nil then
		bot:Action_UseAbilityOnEntity(ability03, target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, ability03, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:598", "Action_UseAbilityOnEntity", target, "ability_item_usage_bounty_hunter.lua:AbilityUsageThink:desire", nil) end) end
		return
	end

	if TryUseHorseKing(bot) then return end

	-- 中立物品放在末尾，确保本次 Think 不会再有 action 覆盖它。
	if ConsiderNeutralItems() then return end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------
