local TeamStrategy=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/team_strategy')
local Tasks = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local ExecutionConfig=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local DefendExecution=require(GetScriptDirectory()..'/THDFuncLib/modes/defend/defend_execution')
local BuildingDefense=require(GetScriptDirectory()..'/THDFuncLib/modes/defend/building_defense')
local EvaluationBuild=require(GetScriptDirectory()..'/THDFuncLib/acceptance_build')
local CandidateDebug = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_candidate_debug')
local J = require( GetScriptDirectory()..'/THDFuncLib/thd_func')
local Timer = require(GetScriptDirectory()..'/thd2_timer')


local Defend = {}
local objectiveHistory = {}
local currentTime = DotaTime()
local maxDesire = 0.98
local DEFEND_DESIRE_CACHE_INTERVAL = 0.10 -- 保留原实际欲望缓存周期。
local DEFEND_DEBUG_INTERVAL = 3.0
local LANE_MODE_DEBUG = false -- 验证期间输出三路守塔欲望，确认后可关闭。
-- 基地预警覆盖兵营后的接近段；仍按最近存活建筑归属，避免近身圈在攻击间隙丢压。
local BASE_TOWER_DEFENSE_RADIUS = 1200
local ANCIENT_DEFENSE_RADIUS = 1200
local HIGH_GROUND_DEFENSE_RADIUS = 1200
local DEFENSE_OBJECTIVE_CACHE_INTERVAL = 0.5
local BASE_DEFENSE_SETTLED_RADIUS = 1000
local DEFEND_REJOIN_SAFE_SECONDS = 0.8
local DEFEND_HANDOFF_SCAN_INTERVAL = 0.2
local DEFEND_HANDOFF_LOG_INTERVAL = 2.0
local DEFEND_HANDOFF_LOG_MIN_INTERVAL = 0.5
local DEFEND_HANDOFF_TRACE_GRACE = 6.0
local DEFEND_COVER_DISTANCE = 375
local DEFEND_COVER_ARRIVAL_RADIUS = 80
local DEFEND_COVER_ADJUST_RADIUS = 400
local DEFEND_LOCAL_STALL_SECONDS = 1.5
local DEFEND_LOCAL_RETRY_SECONDS = 3.0
local DEFEND_RALLY_ARRIVAL_RADIUS = 175
local DEFEND_FRONT_RADIUS = 1800
local DEFEND_SUPPORT_RADIUS = 1200
local DEFEND_CLOSE_SUPPORT_RADIUS = 900
local DEFEND_CLOSE_THREAT_MARGIN = 300
local DEFEND_SCREEN_MIN_HP = 0.55
local DEFEND_HIT_HOLD_MIN_HP = 0.65
local DEFEND_EXIT_DISTANCES = {450, 650}
local DEFEND_EXIT_SIDE_OFFSETS = {0, -240, 240}
local DEFEND_PRESSURE_MEMORY_SECONDS = 5.0
local DEFEND_APPROACH_CHECK_DISTANCE = 2400
local DEFEND_RALLY_DISTANCES = {900, 1100, 1300}
local DEFEND_RALLY_SIDE_OFFSETS = {0, -240, 240, -480, 480}
local DEFEND_RALLY_MAX_DISTANCE = 1600
local DEFEND_RALLY_REACH_MARGIN = 200
local DEFEND_RALLY_DESIRE = 0.96
local DEFEND_RALLY_HOLD_DESIRE = 0.97
-- 仅有效的受压建筑后侧任务使用此权重；转入 cover 后仍需压过普通追击，生存交接先行。
local DEFEND_FRONT_MISSION_DESIRE = 0.96
local DEFEND_FRONT_MISSION_HOLD_DESIRE = 0.97
local ENEMY_HIGH_GROUND_RADIUS = 3500
local QUICK_HIGH_GROUND_TOWER_HP = 0.3
local GLYPH_TOWER_HP = 0.36
local GLYPH_CRITICAL_BUILDING_HP = 0.5
local LANE_HIGH_GROUND_BUILDINGS = {
	[LANE_TOP] = {tower = TOWER_TOP_3, melee = BARRACKS_TOP_MELEE, ranged = BARRACKS_TOP_RANGED},
	[LANE_MID] = {tower = TOWER_MID_3, melee = BARRACKS_MID_MELEE, ranged = BARRACKS_MID_RANGED},
	[LANE_BOT] = {tower = TOWER_BOT_3, melee = BARRACKS_BOT_MELEE, ranged = BARRACKS_BOT_RANGED},
}

local function IsMoreThreatened(objective, previous)
	if previous == nil then return true end
	if objective.directPressure ~= previous.directPressure then return objective.directPressure > previous.directPressure end
	if objective.heroPressure ~= previous.heroPressure then return objective.heroPressure > previous.heroPressure end
	if objective.pressure ~= previous.pressure then return objective.pressure > previous.pressure end
	return objective.nearestEnemy < previous.nearestEnemy
end

local function GetDefenseObjectives(team)
	-- 三路欲望与行动复用短时观察；每个敌人只归属一个存活防守点，避免高地压力重复计入基地。
	return Timer.GetOrCompute('DefendObjectives-'..tostring(team), DEFENSE_OBJECTIVE_CACHE_INTERVAL, function()
		local objectives = {}
		local heroes, observedAt = {}, DotaTime()
		local function AddObjective(building, lane, kind, radius)
			-- 塔防/无敌期间建筑仍然存活，不能因此把防线提前退到后方。
			if Defend.IsValidBuildingTarget(building) then
				-- 只采己方建筑的真实血量变化，供等待失效和响应需求使用；不把无观测当作零伤害。
				local health=building:GetHealth()
				local previous=objectiveHistory[building]
				local lastLoss,rate=previous and previous.lastLoss,previous and previous.rate or 0
				if previous and observedAt>previous.at and health<previous.health then
					lastLoss,rate=observedAt,(previous.health-health)/(observedAt-previous.at)
				elseif lastLoss and observedAt-lastLoss>2 then rate=0 end
				local recent=lastLoss~=nil and observedAt-lastLoss<=2
				objectiveHistory[building]={at=observedAt,health=health,lastLoss=lastLoss,rate=rate}
				table.insert(objectives, {building = building, location = building:GetLocation(), lane = lane,
					kind = kind, radius = radius, pressure = 0, heroPressure = 0, directPressure = 0, nearestEnemy = math.huge,
					heroCount=0,heroLevels=0,creepPressure=0,units={},unitSet={},directVisibleCount=0,lossRate=rate,recentLoss=recent,
					healthObserved=previous~=nil and observedAt-previous.at<=2,timeToFall=recent and rate>0 and health/rate or nil})
			end
		end
		for _, lane in ipairs({LANE_TOP, LANE_MID, LANE_BOT}) do
			-- 新建筑策略也覆盖外塔；V2关闭时保留原有高地/基地观察范围。
			if ExecutionConfig.DefendEnabled(GetBot()) then
				local first=({[LANE_TOP]=TOWER_TOP_1,[LANE_MID]=TOWER_MID_1,[LANE_BOT]=TOWER_BOT_1})[lane]
				local second=({[LANE_TOP]=TOWER_TOP_2,[LANE_MID]=TOWER_MID_2,[LANE_BOT]=TOWER_BOT_2})[lane]
				AddObjective(GetTower(team,first),lane,'outer_tower',HIGH_GROUND_DEFENSE_RADIUS)
				AddObjective(GetTower(team,second),lane,'outer_tower',HIGH_GROUND_DEFENSE_RADIUS)
			end
			local ids = LANE_HIGH_GROUND_BUILDINGS[lane]
			local tower = GetTower(team, ids.tower)
			if Defend.IsValidBuildingTarget(tower) then
				AddObjective(tower, lane, 'high_ground_tower', HIGH_GROUND_DEFENSE_RADIUS)
			else
				AddObjective(GetBarracks(team, ids.melee), lane, 'barracks', HIGH_GROUND_DEFENSE_RADIUS)
				AddObjective(GetBarracks(team, ids.ranged), lane, 'barracks', HIGH_GROUND_DEFENSE_RADIUS)
			end
		end
		AddObjective(GetTower(team, TOWER_BASE_1), nil, 'base_tower', BASE_TOWER_DEFENSE_RADIUS)
		AddObjective(GetTower(team, TOWER_BASE_2), nil, 'base_tower', BASE_TOWER_DEFENSE_RADIUS)
		AddObjective(GetAncient(team), nil, 'ancient', ANCIENT_DEFENSE_RADIUS)

		local function ObserveEnemy(location, pressure, isHero, attackTarget, attackRange, playerId, seenAge, unit)
			if isHero and playerId ~= nil and playerId >= 0 then
				-- 同一次可见/公开最近位置观察供建筑压力与返防共用，不随 Bot 后退丢失敌情。
				table.insert(heroes, {id = playerId, location = location, attackRange = attackRange, seenAt = observedAt - (seenAge or 0),unit=unit})
			end
			local nearest, direct, nearestDistance = nil, nil, math.huge
			for _, objective in ipairs(objectives) do
				local distance = J.GetLocationToLocationDistance(location, objective.location)
				-- 可见敌人的实际攻击目标优先，也保留长射程攻击四塔/主堡的回防。
				if attackTarget == objective.building and distance <= attackRange + 200 then direct = objective end
				if distance <= objective.radius and distance < nearestDistance then
					nearest, nearestDistance = objective, distance
				end
			end
			local objective = direct or nearest
			if objective == nil then return end
			objective.pressure = objective.pressure + pressure
			if isHero then
				objective.heroPressure = objective.heroPressure + pressure
				objective.heroCount=objective.heroCount+1
				objective.heroLevels=objective.heroLevels+math.max(1,(pressure-2)*3)
			else objective.creepPressure=objective.creepPressure+pressure end
			if unit then
				objective.unitSet[unit]=true
				-- 具体目标列表最多32个，当前拆建筑者/英雄优先；压力统计仍覆盖本次全部合法观察。
				if direct then
					table.insert(objective.units,1,unit)
					objective.directVisibleCount=math.min(32,objective.directVisibleCount+1)
				elseif isHero then table.insert(objective.units,objective.directVisibleCount+1,unit)
				elseif #objective.units<32 then objective.units[#objective.units+1]=unit end
				if #objective.units>32 then table.remove(objective.units) end
			end
			if direct ~= nil then objective.directPressure = objective.directPressure + pressure end
			objective.nearestEnemy = math.min(objective.nearestEnemy, J.GetLocationToLocationDistance(location, objective.location))
		end

		local visibleHeroIds = {}
		for _, enemy in pairs(GetUnitList(UNIT_LIST_ENEMIES)) do
			if J.IsValid(enemy) and enemy:CanBeSeen() then
				local isHero = enemy:IsHero()
				if (isHero and not J.IsSuspiciousIllusion(enemy)) or enemy:IsCreep() then
					local pressure = isHero and (enemy:GetLevel() / 3 + 2) or (enemy:IsAncientCreep() and 2 or 1)
					ObserveEnemy(enemy:GetLocation(), pressure, isHero, enemy:GetAttackTarget(), enemy:GetAttackRange(), isHero and enemy:GetPlayerID() or nil, 0, enemy)
					if isHero then visibleHeroIds[enemy:GetPlayerID()] = true end
				end
			end
		end
		-- 失去视野后只沿用 Bot 已知的五秒内位置，不读取隐藏敌人的当前状态。
		for _, id in pairs(GetTeamPlayers(GetOpposingTeam())) do
			if not visibleHeroIds[id] and IsHeroAlive(id) then
				local info = GetHeroLastSeenInfo(id)
				local seen = info ~= nil and info[1] or nil
				if seen ~= nil and seen.time_since_seen < 5.0 then
					ObserveEnemy(seen.location, GetHeroLevel(id) / 3 + 2, true, nil, 0, id, seen.time_since_seen)
				end
			end
		end

		local result = {lanes = {}, basePressure = 0, baseHeroPressure = 0, heroes = heroes, towers = {},allies={},objectives={}}
		for index=1,#GetTeamPlayers(team) do
			local ally=GetTeamMember(index)
			if ally and not ally:IsNull() and ally:IsAlive() then result.allies[#result.allies+1]=ally end
		end
		for _, objective in ipairs(objectives) do
			if objective.pressure>0 or objective.recentLoss then result.objectives[#result.objectives+1]=objective end
			-- 复用同一批存活建筑观察，兵营不能被当成提供火力掩护的防御塔。
			if objective.kind == 'high_ground_tower' or objective.kind == 'base_tower' or objective.kind=='outer_tower' then table.insert(result.towers, objective) end
			if objective.pressure > 0 then
				if objective.lane ~= nil then
					if IsMoreThreatened(objective, result.lanes[objective.lane]) then result.lanes[objective.lane] = objective end
				else
					result.basePressure = result.basePressure + objective.pressure
					result.baseHeroPressure = result.baseHeroPressure + objective.heroPressure
					if IsMoreThreatened(objective, result.base) then result.base = objective end
				end
			end
		end
		return result
	end)
end

function Defend.CanPauseTravelForRune(bot,lane)
	-- 本路塔受攻时，赶路者仍可在脚下拾取一次；基地受攻和已到位的防守动作优先。
	if bot.THD_KeineSiege then return false end
	local world=GetDefenseObjectives(bot:GetTeam())
	for _,objective in ipairs(world.objectives) do
		if not objective.lane and (objective.directPressure>0 or objective.recentLoss) then return false end
	end
	local state=bot.THD_BuildingDefense and bot.THD_BuildingDefense[lane]
	return not state or not state.planValid or DotaTime()-(state.observedAt or -90)>1
		or state.phase=='approach' or state.phase=='observe'
end

local function IsGlyphController(bot)
	for i = 1, #GetTeamPlayers(bot:GetTeam()) do
		local member = GetTeamMember(i)
		if member ~= nil and member:IsAlive() and not member:IsIllusion() then
			return member == bot
		end
	end
	return false
end

local function ShouldGlyphBuilding(building, hpThreshold)
	return J.IsValidBuilding(building)
		and J.GetHP(building) < hpThreshold
		and J.Utils.IsBuildingAttackedByEnemy(building) ~= nil
end

function Defend.TryUseGlyph(bot)
	if ExecutionConfig.CUSTOM_DEFEND_ENABLED == false then return false end
	-- 纯 Bot 队伍由一名存活 Bot 统一判断，避免同一帧重复使用塔防。
	if bot == nil
	or J.Utils.IsHumanPlayerInTeam(bot:GetTeam())
	or not IsGlyphController(bot)
	or (bot.THDLastGlyphAttemptTime ~= nil and GameTime() - bot.THDLastGlyphAttemptTime < 0.5)
	or DotaTime() < 60
	or GetGlyphCooldown() > 0
	then
		return
	end

	local towerIds = {
		TOWER_TOP_1, TOWER_MID_1, TOWER_BOT_1,
		TOWER_TOP_2, TOWER_MID_2, TOWER_BOT_2,
		TOWER_TOP_3, TOWER_MID_3, TOWER_BOT_3,
		TOWER_BASE_1, TOWER_BASE_2,
	}
	for _, towerId in pairs(towerIds) do
		if ShouldGlyphBuilding(GetTower(bot:GetTeam(), towerId), GLYPH_TOWER_HP) then
			bot.THDLastGlyphAttemptTime = GameTime()
			bot:ActionImmediate_Glyph()
			return
		end
	end

	local meleeBarracksIds = {
		BARRACKS_TOP_MELEE,
		BARRACKS_MID_MELEE,
		BARRACKS_BOT_MELEE,
	}
	for _, barracksId in pairs(meleeBarracksIds) do
		if ShouldGlyphBuilding(GetBarracks(bot:GetTeam(), barracksId), GLYPH_CRITICAL_BUILDING_HP) then
			bot.THDLastGlyphAttemptTime = GameTime()
			bot:ActionImmediate_Glyph()
			return
		end
	end

	if ShouldGlyphBuilding(GetAncient(bot:GetTeam()), GLYPH_CRITICAL_BUILDING_HP) then
		bot.THDLastGlyphAttemptTime = GameTime()
		bot:ActionImmediate_Glyph()
	end
end

local function IsEnemyHighGroundQuicklyBreakable()
	local enemyTeam = GetOpposingTeam()
	local enemyAncient = GetAncient(enemyTeam)
	local alliesNearHighGround = J.GetAlliesNearLoc(enemyAncient:GetLocation(), ENEMY_HIGH_GROUND_RADIUS)
	if #alliesNearHighGround < 2 then return false end
	if J.CanBeAttacked(enemyAncient) then return true end

	local tierThreeIds = {TOWER_TOP_3, TOWER_MID_3, TOWER_BOT_3}
	for _, towerId in pairs(tierThreeIds) do
		local tower = GetTower(enemyTeam, towerId)
		if not J.IsValidBuilding(tower) then
			return true
		end
		if J.GetHP(tower) <= QUICK_HIGH_GROUND_TOWER_HP
		and #J.GetAlliesNearLoc(tower:GetLocation(), 2000) >= 2
		then
			return true
		end
	end

	return false
end

local function IsBaseDefenseEmergency(defense)
	defense = defense or GetDefenseObjectives(GetTeam())
	return defense.baseHeroPressure > 0 and not IsEnemyHighGroundQuicklyBreakable(), defense.basePressure, defense.base
end


local function GetLaneState(bot, lane)
	if bot.DefendLaneState == nil then bot.DefendLaneState = {} end
	if bot.DefendLaneState[lane] == nil then bot.DefendLaneState[lane] = {} end
	return bot.DefendLaneState[lane]
end

local function GetLaneName(lane)
	if lane == LANE_TOP then return 'TOP' end
	if lane == LANE_MID then return 'MID' end
	if lane == LANE_BOT then return 'BOT' end
	return tostring(lane)
end

local function IsHighGroundObjective(objective)
	return objective ~= nil and (objective.kind == 'high_ground_tower' or objective.kind == 'barracks')
end

local function GetSelectedDefenseObjective(defense, lane)
	return defense.basePressure > 0 and defense.base or defense.lanes[lane]
end

local function GetDefendCoverLocation(bot, defendLoc, isSafe)
	-- 建筑后侧优先选择可守点；失败的备选只供诊断。
	local fountain = J.Utils.GetTeamFountainTpPoint()
	local dx, dy = fountain.x - defendLoc.x, fountain.y - defendLoc.y
	local length = math.sqrt(dx * dx + dy * dy)
	if length < 1 then return nil, false end
	dx, dy = dx / length, dy / length
	local side, fallback = (bot:GetPlayerID() % 5 - 2) * 30, nil
	for _, distance in ipairs({DEFEND_COVER_DISTANCE, 300, 450}) do
		local location = Vector(defendLoc.x + dx * distance - dy * side, defendLoc.y + dy * distance + dx * side, defendLoc.z)
		if IsLocationPassable(location) then
			fallback = fallback or location
			if isSafe == nil or isSafe(location) then return location, true end
		end
	end
	return fallback, false
end

local function IsDefendPointExposed(threats, location, margin)
	for _, enemy in pairs(threats) do
		if J.GetLocationToLocationDistance(enemy.location, location) <= math.max(650, enemy.attackRange + 200) + (margin or 0) then return true end
	end
	return false
end

local function IsDefendApproachSafe(bot, location, threats, margin, allowWithdrawal, startLocation)
	local origin = startLocation or bot:GetLocation()
	local dx, dy = location.x - origin.x, location.y - origin.y
	local lengthSquared = dx * dx + dy * dy
	-- 只核对近防线的直接接近段；远途仍交给原有移动和原生撤退处理。
	if lengthSquared < 1 then return true, 'at_point' end
	if lengthSquared > DEFEND_APPROACH_CHECK_DISTANCE * DEFEND_APPROACH_CHECK_DISTANCE then return true, 'far' end
	local withdrawal = false
	for _, enemy in pairs(threats) do
		local ox, oy = origin.x - enemy.location.x, origin.y - enemy.location.y
		local away = ox * dx + oy * dy
		local fraction = math.max(0, math.min(1, -away / lengthSquared))
		local ex, ey = enemy.location.x - origin.x - dx * fraction, enemy.location.y - origin.y - dy * fraction
		local reach = math.max(650, enemy.attackRange + 200) + (margin or 0)
		if ex * ex + ey * ey <= reach * reach then
			local originExposed = ox * ox + oy * oy <= reach * reach
			-- 后撤只可从已有威胁圈向外走；全段必须远离该敌人，终点出圈，且不能穿入其它威胁圈。
			if allowWithdrawal and originExposed and away >= 0
			and (ox + dx) * (ox + dx) + (oy + dy) * (oy + dy) > reach * reach then
				withdrawal = true
			else
				return false, originExposed and 'origin_exposed' or 'enemy_crossing'
			end
		end
	end
	return true, withdrawal and 'withdrawal' or 'direct'
end

local function IsDefendLocalWithdrawal(bot, location, front)
	if GetUnitToLocationDistance(bot, location) > DEFEND_COVER_ADJUST_RADIUS then return false end
	local origin, goal, fountain = bot:GetLocation(), front.objective.location, J.Utils.GetTeamFountainTpPoint()
	local dx, dy = fountain.x - goal.x, fountain.y - goal.y
	-- 只修正建筑后侧的近距离落位，不借微调许可向前压或绕过远途接近检查。
	return (origin.x - goal.x) * dx + (origin.y - goal.y) * dy >= 0
		and (location.x - origin.x) * dx + (location.y - origin.y) * dy > 0
end

local function IsDefendLocalSegmentPassable(bot, location)
	local origin = bot:GetLocation()
	local steps = math.max(1, math.ceil(GetUnitToLocationDistance(bot, location) / 80))
	-- 只给四百范围内的短落脚段使用直达移动；端点可走不代表中间可以穿过树林或不可见区域。
	for index = 1, steps do
		local fraction = index / steps
		local point = Vector(origin.x + (location.x - origin.x) * fraction, origin.y + (location.y - origin.y) * fraction, location.z)
		if not IsLocationPassable(point) then return false, 'local_impassable' end
		if not IsLocationVisible(point) then return false, 'local_not_visible' end
	end
	return true, 'local_ready'
end

local function GetDefendExitLocation(bot, front)
	local goal, cover, fountain = front.objective.location, front.coverLoc, J.Utils.GetTeamFountainTpPoint()
	local dx, dy = fountain.x - goal.x, fountain.y - goal.y
	local length = math.sqrt(dx * dx + dy * dy)
	if length < 1 then return nil, 'rear_axis_unavailable', 0 end
	dx, dy = dx / length, dy / length
	local reason, checked = 'unavailable', 0
	-- 只核对近塔点向后撤出的短段，不把退路点变成新的移动任务。
	for _, offset in ipairs(DEFEND_EXIT_SIDE_OFFSETS) do
		for _, distance in ipairs(DEFEND_EXIT_DISTANCES) do
			local location = Vector(cover.x + dx * distance - dy * offset, cover.y + dy * distance + dx * offset, cover.z)
			local midpoint = Vector((cover.x + location.x) / 2, (cover.y + location.y) / 2, cover.z)
			checked = checked + 1
			if not IsLocationPassable(location) or not IsLocationPassable(midpoint) then reason = 'impassable'
			elseif not IsLocationVisible(location) or not IsLocationVisible(midpoint) then reason = 'not_visible'
			elseif IsDefendPointExposed(front.threats, location, 100) then reason = 'enemy_reach'
			elseif not IsDefendApproachSafe(bot, location, front.threats, 0, false, cover) then reason = 'approach_exposed'
			else return location, 'ready', checked end
		end
	end
	return nil, reason, checked
end

local function GetDefendCoverAdmission(bot, front, defense, handoff)
	front.coverThreats, front.towerCover, front.coverTower = 0, false, 'none'
	front.exitLoc, front.exitSafe, front.exitReason, front.exitChecked = nil, false, 'not_needed', 0
	front.coverGate = 'point_or_approach_unsafe'
	if front.coverLoc == nil then return nil end
	for _, enemy in pairs(front.threats) do
		if J.GetLocationToLocationDistance(enemy.location, front.coverLoc) <= math.max(650, enemy.attackRange + 200) + DEFEND_CLOSE_THREAT_MARGIN then
			front.coverThreats = front.coverThreats + 1
		end
	end
	if front.enemies == 0 then front.coverGate = 'no_pressure'; return nil end
	if not front.coverSafe or not front.approachSafe then return nil end
	front.exitLoc, front.exitReason, front.exitChecked = GetDefendExitLocation(bot, front)
	front.exitSafe = front.exitLoc ~= nil
	if not front.exitSafe then front.coverGate = 'exit_unsafe'; return 'front_exit_exposed' end
	-- 防御塔须能覆盖驻守点及至少一个敌人，且当前能攻击；多座塔最多补一份掩护。
	for _, tower in ipairs(defense.towers) do
		if Defend.IsValidBuildingTarget(tower.building) and not tower.building:IsDisarmed() and not tower.building:IsStunned() then
			local range = tower.building:GetAttackRange()
			if range > 0 and J.GetLocationToLocationDistance(tower.location, front.coverLoc) <= range then
				for _, enemy in pairs(front.threats) do
					if J.GetLocationToLocationDistance(tower.location, enemy.location) <= range then
						front.towerCover, front.coverTower = true, tower.building:GetUnitName()
						break
					end
				end
			end
		end
		if front.towerCover then break end
	end
	if front.enemies <= front.support then front.coverGate = 'matched_support'; return nil end
	-- 人数劣势限制前压，不一票否决安全后侧驻守；只按已到近区的支援和眼前威胁核对清兵条件。
	local support = front.closeSupport + (front.towerCover and 1 or 0)
	if handoff.hp < DEFEND_SCREEN_MIN_HP then front.coverGate = 'wait_health'; return 'front_low_health' end
	if support < 2 then front.coverGate = 'wait_near_support'; return 'front_wait_support' end
	if front.coverThreats > support then front.coverGate = 'wait_close_threat'; return 'front_wait_threat' end
	front.coverGate = front.towerCover and 'tower_screen' or 'support_screen'
	return nil
end

local function EvaluateDefendCover(bot, front, location, defense, handoff, allies)
	front.coverLoc, front.coverSafe = location, location ~= nil and IsLocationPassable(location)
		and IsLocationVisible(location) and not IsDefendPointExposed(front.threats, location)
	front.approachSafe, front.coverApproach, front.coverAdjust = false, 'not_checked', false
	if front.coverSafe then
		front.approachSafe, front.coverApproach = IsDefendApproachSafe(bot, location, front.threats)
		if not front.approachSafe and front.coverApproach == 'origin_exposed' and IsDefendLocalWithdrawal(bot, location, front) then
			front.approachSafe, front.coverApproach = IsDefendApproachSafe(bot, location, front.threats, 0, true)
			if front.approachSafe then front.coverAdjust, front.coverApproach = true, 'local_withdrawal' end
		end
		if front.approachSafe and GetUnitToLocationDistance(bot, location) <= DEFEND_COVER_ADJUST_RADIUS then
			local passable, reason = IsDefendLocalSegmentPassable(bot, location)
			if not passable then front.approachSafe, front.coverApproach = false, reason end
		end
	end
	front.support, front.closeSupport = 1, 0
	if location ~= nil then
		if GetUnitToLocationDistance(bot, location) <= DEFEND_CLOSE_SUPPORT_RADIUS then front.closeSupport = 1 end
		for _, ally in pairs(allies) do
			if ally ~= bot and not ally:IsIllusion() and J.GetHP(ally) >= 0.4 and ally:GetActiveMode() ~= BOT_MODE_RETREAT
			and GetUnitToLocationDistance(ally, location) <= DEFEND_SUPPORT_RADIUS then
				front.support = front.support + 1
				if GetUnitToLocationDistance(ally, location) <= DEFEND_CLOSE_SUPPORT_RADIUS then front.closeSupport = front.closeSupport + 1 end
			end
		end
	end
	return GetDefendCoverAdmission(bot, front, defense, handoff)
end

local function IsDefendLocalCoverPoint(front, location)
	if location == nil or front.coverIdeal == nil then return false end
	local goal, fountain = front.objective.location, J.Utils.GetTeamFountainTpPoint()
	local dx, dy, rx, ry = fountain.x - goal.x, fountain.y - goal.y, location.x - goal.x, location.y - goal.y
	local length = math.sqrt(dx * dx + dy * dy)
	return length >= 1 and (rx * dx + ry * dy) / length >= 150
		and rx * rx + ry * ry <= 800 * 800
		and J.GetLocationToLocationDistance(location, front.coverIdeal) <= DEFEND_COVER_ADJUST_RADIUS
end

local function UpdateDefendCover(bot, lane, front, defense, handoff)
	local ideal = GetDefendCoverLocation(bot, front.objective.location, function(location)
		return IsLocationVisible(location) and not IsDefendPointExposed(front.threats, location)
	end)
	front.coverIdeal, front.localChecked, front.localBlocked = ideal, 0, false
	front.coverSource, front.localReason = 'preset', 'not_needed'
	-- 所有近点候选共用一次友军观察，再按候选点复核支援，避免每个候选重新扩大单位扫描。
	local allies = ideal ~= nil and J.GetAlliesNearLoc(ideal, DEFEND_SUPPORT_RADIUS + DEFEND_COVER_ADJUST_RADIUS) or {}
	front.coverAllies = allies
	local reason = EvaluateDefendCover(bot, front, ideal, defense, handoff, allies)
	if ideal == nil or front.enemies == 0 then front.localCoverLoc, front.localAttempts, front.rallyAttempts = nil, 0, 0; return reason end
	local now, task = DotaTime(), Tasks.Active(bot, 'defend_'..tostring(lane))
	local taskLocation = task ~= nil and (task.missionLocation or task.location) or nil
	if task ~= nil and task.objective == front.objective.building and task.snapshot.defendPhase == 'rally' then
		local distance = GetUnitToLocationDistance(bot, taskLocation)
		local settled = distance <= DEFEND_RALLY_ARRIVAL_RADIUS and not IsDefendPointExposed(front.threats, bot:GetLocation(), DEFEND_RALLY_REACH_MARGIN)
		if settled then front.rallyAttempts = 0
		elseif distance <= DEFEND_COVER_ADJUST_RADIUS and now - task.progressAt >= DEFEND_LOCAL_STALL_SECONDS
		and (front.rallyAttempts or 0) < 2 and not J.CanNotUseAction(bot) then
			front.failedLocalLoc, front.failedLocalUntil = taskLocation, now + DEFEND_LOCAL_RETRY_SECONDS
			front.localBlocked, front.localReason, front.rallyAttempts = true, 'rally_no_progress', (front.rallyAttempts or 0) + 1
		end
	end
	local stalled = task ~= nil and task.objective == front.objective.building and task.snapshot.defendPhase == 'cover'
		and (GetUnitToLocationDistance(bot, taskLocation) > DEFEND_COVER_ARRIVAL_RADIUS or IsDefendPointExposed(front.threats, bot:GetLocation()))
		and GetUnitToLocationDistance(bot, taskLocation) <= DEFEND_COVER_ADJUST_RADIUS
		and now - task.progressAt >= DEFEND_LOCAL_STALL_SECONDS and not J.CanNotUseAction(bot)
	if stalled then front.failedLocalLoc, front.failedLocalUntil = taskLocation, now + DEFEND_LOCAL_RETRY_SECONDS end
	local function Failed(location)
		return front.failedLocalLoc ~= nil and now < front.failedLocalUntil
			and J.GetLocationToLocationDistance(location, front.failedLocalLoc) <= 40
	end
	local function Consider(location, source)
		if not IsDefendLocalCoverPoint(front, location) or Failed(location) then return false end
		front.localChecked = front.localChecked + 1
		local candidate = {objective = front.objective, threats = front.threats, enemies = front.enemies}
		local candidateReason = EvaluateDefendCover(bot, candidate, location, defense, handoff, allies)
		if not candidate.coverSafe or not candidate.approachSafe or candidateReason ~= nil then return false end
		for key, value in pairs(candidate) do front[key] = value end
		local shared = source == 'retained' and front.localCoverSource == 'koakuma_position'
		front.localCoverLoc, front.coverSource = Vector(location.x, location.y, location.z), shared and 'koakuma_retained' or source
		front.localCoverSource = shared and 'koakuma_position' or source
		front.localReason = shared and 'shared_safe_cover' or (source == 'local_hold' and 'safe_actual_landing' or (source == 'retained' and 'safe_retained' or 'safe_local_reselect'))
		if not shared and front.positionReason ~= nil then front.positionReason = 'hold_cover' end
		if GetUnitToLocationDistance(bot, location) <= DEFEND_COVER_ARRIVAL_RADIUS and not candidate.coverAdjust then front.localAttempts = 0 end
		return true
	end
	if not stalled and Consider(front.localCoverLoc, 'retained') then return nil end
	front.localCoverLoc = nil
	if front.coverSafe and front.approachSafe and not stalled and not Failed(ideal) then
		-- 已准入的预设点也保留为锚点，避免300/375/450备选的细小波动不断重启任务路段。
		if reason == nil then
			front.localCoverLoc, front.localCoverSource = Vector(ideal.x, ideal.y, ideal.z), 'preset'
			if front.positionReason ~= nil then front.positionReason = 'hold_cover' end
		end
		return reason
	end
	if GetUnitToLocationDistance(bot, ideal) > DEFEND_COVER_ADJUST_RADIUS then return reason end
	-- 安全的实际落点可重选为新锚点；原到位半径仍是80，不把威胁圈内的误差位置当作到位。
	if Consider(bot:GetLocation(), 'local_hold') then return nil end
	if (front.localAttempts or 0) < 2 then
		local origin, goal, fountain = bot:GetLocation(), front.objective.location, J.Utils.GetTeamFountainTpPoint()
		local dx, dy = fountain.x - goal.x, fountain.y - goal.y
		local length = math.sqrt(dx * dx + dy * dy)
		if length >= 1 then
			dx, dy = dx / length, dy / length
			for _, distance in ipairs({120, 240}) do
				for _, side in ipairs({0, -120, 120}) do
					local location = Vector(origin.x + dx * distance - dy * side, origin.y + dy * distance + dx * side, origin.z)
					if Consider(location, 'local_rear') then front.localAttempts = (front.localAttempts or 0) + 1; return nil end
				end
			end
		end
	end
	-- 有限重选失败后交给同一防线的安全等援点；不靠换目标反复重置计时制造假进展。
	front.localBlocked, front.localReason = true, 'local_unavailable'
	return 'front_local_unavailable'
end

local function UpdateDefendConfirm(bot, front)
	local previous = front.confirmLoc
	front.confirmLoc, front.confirmSafe, front.confirmKind, front.confirmReason = nil, false, 'none', 'not_needed'
	if front.reason ~= 'front_rejoin_confirm' then return end
	front.confirmReason = 'unavailable'
	local goal, fountain = front.objective.location, J.Utils.GetTeamFountainTpPoint()
	local dx, dy = fountain.x - goal.x, fountain.y - goal.y
	local function Accept(location, kind)
		if location == nil or GetUnitToLocationDistance(bot, location) > DEFEND_COVER_ADJUST_RADIUS then return false end
		local rx, ry = location.x - goal.x, location.y - goal.y
		if rx * dx + ry * dy < 0 or rx * rx + ry * ry > DEFEND_RALLY_MAX_DISTANCE * DEFEND_RALLY_MAX_DISTANCE
		or J.GetLocationToLocationDistance(location, front.coverLoc) > DEFEND_SUPPORT_RADIUS then front.confirmReason = 'outside_rear'; return false end
		if not IsLocationPassable(location) then front.confirmReason = 'impassable'; return false end
		if not IsLocationVisible(location) then front.confirmReason = 'not_visible'; return false end
		if IsDefendPointExposed(front.threats, location) then front.confirmReason = 'enemy_reach'; return false end
		local safe, approach = IsDefendApproachSafe(bot, location, front.threats, 0, IsDefendLocalWithdrawal(bot, location, front))
		if not safe then front.confirmReason = approach; return false end
		local passable, reason = IsDefendLocalSegmentPassable(bot, location)
		if not passable then front.confirmReason = reason; return false end
		front.confirmLoc, front.confirmSafe = Vector(location.x, location.y, location.z), true
		front.confirmKind, front.confirmReason = approach == 'withdrawal' and 'adjust' or kind, approach
		return true
	end
	-- 确认期先停在已复核的安全近点；当前点受威胁时只准安全短后撤，不继续走向远集结点。
	if Accept(previous, 'hold') or Accept(bot:GetLocation(), 'hold') then return end
	if front.coverAdjust then Accept(front.coverLoc, 'adjust') end
end

local function UpdateDefendRally(bot, front)
	front.rallySafe, front.rallyApproachSafe, front.rallyChecked = false, false, 0
	front.rallyReason, front.rallyApproach = 'not_needed', 'not_checked'
	if not front.blocked or front.enemies == 0 then return end
	local goal, fountain = front.objective.location, J.Utils.GetTeamFountainTpPoint()
	local dx, dy = fountain.x - goal.x, fountain.y - goal.y
	local length = math.sqrt(dx * dx + dy * dy)
	if length < 1 then
		front.rallyLoc, front.rallyBuilding, front.rallySource, front.rallyReason = nil, nil, 'none', 'rear_axis_unavailable'
		return
	end
	dx, dy = dx / length, dy / length
	local function Evaluate(location)
		local rx, ry = location.x - goal.x, location.y - goal.y
		-- 继承点必须仍在新建筑后侧，且能处于现有支援统计区域，不能沿用无关旧防线。
		if rx * dx + ry * dy < DEFEND_COVER_DISTANCE
		or rx * rx + ry * ry > DEFEND_RALLY_MAX_DISTANCE * DEFEND_RALLY_MAX_DISTANCE
		or (front.coverLoc ~= nil and J.GetLocationToLocationDistance(location, front.coverLoc) > DEFEND_SUPPORT_RADIUS) then
			return false, false, 'outside_rear', 0
		end
		if not IsLocationPassable(location) then return false, false, 'impassable', 1 end
		if not IsLocationVisible(location) then return false, false, 'not_visible', 2 end
		if IsDefendPointExposed(front.threats, location, DEFEND_RALLY_REACH_MARGIN) then return false, false, 'enemy_reach', 3 end
		if front.failedLocalLoc ~= nil and DotaTime() < front.failedLocalUntil
		and J.GetLocationToLocationDistance(location, front.failedLocalLoc) <= 40 then return true, false, 'local_no_progress', 4, 'local_no_progress' end
		local origin = bot:GetLocation()
		local rearward = (location.x - origin.x) * dx + (location.y - origin.y) * dy > 0
		local approachSafe, approach = IsDefendApproachSafe(bot, location, front.threats, DEFEND_RALLY_REACH_MARGIN, rearward)
		if not approachSafe then
			return true, false, 'approach_exposed', 4, approach
		end
		if GetUnitToLocationDistance(bot, location) <= DEFEND_COVER_ADJUST_RADIUS then
			local passable, reason = IsDefendLocalSegmentPassable(bot, location)
			if not passable then return true, false, reason, 4, reason end
		end
		return true, true, approach == 'withdrawal' and 'withdrawal_ready' or 'ready', 5, approach
	end
	-- 失败候选只供诊断，任务许可仍要求点位与接近段都安全。
	local bestLoc, bestSafe, bestSource, bestReason, bestRank = nil, false, 'none', 'unavailable', -1
	local bestApproach = 'not_checked'
	local function Consider(location, source)
		front.rallyChecked = front.rallyChecked + 1
		local safe, approachSafe, reason, rank, approach = Evaluate(location)
		if safe and approachSafe and source == 'local_hold' then reason = 'approach_hold' end
		if rank > bestRank then
			bestLoc, bestSafe = rank >= 2 and location or nil, safe
			bestSource, bestReason, bestRank = source, reason, rank
			bestApproach = approach or 'not_checked'
		end
		return safe and approachSafe
	end
	-- 建筑切换也先复核旧点；仍安全就留在原处，任务目标照常切到存活的新建筑。
	local previousSource = front.rallyBuilding ~= front.objective.building and 'inherited' or (front.rallySource or 'retained')
	local found = false
	-- 近点走不通时优先复核原地和短后侧点，能在本地安全等援就不继续走向远集结点。
	if front.localBlocked then
		found = Consider(bot:GetLocation(), 'local_hold')
		if not found then
			local origin = bot:GetLocation()
			for _, side in ipairs({0, -120, 120}) do
				local location = Vector(origin.x + dx * 240 - dy * side, origin.y + dy * 240 + dx * side, origin.z)
				if Consider(location, 'local_rear') then found = true; break end
			end
		end
	end
	if not found then found = front.rallyLoc ~= nil and Consider(front.rallyLoc, previousSource) end
	if not found then
		local side = (bot:GetPlayerID() % 5 - 2) * 30
		-- 原轴线上三个点失败后有限侧移，最多检查十五个预设新点，沿用半秒观察缓存。
		for _, offset in ipairs(DEFEND_RALLY_SIDE_OFFSETS) do
			for _, distance in ipairs(DEFEND_RALLY_DISTANCES) do
				local location = Vector(goal.x + dx * distance - dy * (side + offset), goal.y + dy * distance + dx * (side + offset), goal.z)
				if Consider(location, offset == 0 and 'rear' or 'side_'..tostring(offset)) then found = true; break end
			end
			if found then break end
		end
	end
	-- 真正无法接近时，只可停在已复核的本地后侧安全点；不因远处点位安全就强穿危险路线。
	if not found and bestReason == 'approach_exposed' then found = Consider(bot:GetLocation(), 'local_hold') end
	front.rallyLoc, front.rallySafe, front.rallyApproachSafe = bestLoc, bestSafe, found == true
	front.rallySource, front.rallyReason = bestLoc ~= nil and bestSource or 'none', bestReason
	front.rallyApproach = bestApproach
	front.rallyBuilding = bestLoc ~= nil and front.objective.building or nil
end

local function ObserveDefendHandoff(bot)
	bot.THDDefendHandoff = bot.THDDefendHandoff or {logs = {}}
	local state, now = bot.THDDefendHandoff, DotaTime()
	if state.observedAt == now then return state end
	-- 被其它受保护模式接管期间若观察中断，不能把空白时间计入连续安全窗口。
	if state.observedAt ~= nil and now - state.observedAt > 0.5 then
		state.safeSince, state.wasNativeRetreat = nil, false
	end
	state.observedAt = now
	state.mode, state.modeDesire = bot:GetActiveMode(), bot:GetActiveModeDesire()
	state.health, state.maxHealth = bot:GetHealth(), math.max(1, bot:GetMaxHealth())
	state.hp = state.health / state.maxHealth
	state.recentDamage = bot:WasRecentlyDamagedByAnyHero(1.0)
	if not bot:IsAlive() then
		state.needsRejoin, state.wasNativeRetreat, state.safeSince = false, false, nil
		state.fronts, state.enemies, state.pursuers, state.allies = nil, 0, 0, 0
		state.blocked, state.reason = true, 'dead'
		return state
	end

	-- 三路共用 Bot 可见的近身观察；不读取原生撤退的未激活候选，也不另发撤退动作。
	if now - (state.nearbyAt or -90) >= DEFEND_HANDOFF_SCAN_INTERVAL then
		state.nearbyAt, state.enemies, state.pursuers = now, 0, 0
		state.allies = #J.GetAlliesNearLoc(bot:GetLocation(), 1600)
		for _, enemy in pairs(J.GetNearbyHeroes(bot, 1600, true, BOT_MODE_NONE)) do
			if J.IsValidHero(enemy) then
				state.enemies = state.enemies + 1
				if GetUnitToUnitDistance(bot, enemy) <= math.max(900, enemy:GetAttackRange() + 200)
				and (enemy:GetAttackTarget() == bot or J.IsChasingTarget(enemy, bot)) then
					state.pursuers = state.pursuers + 1
				end
			end
		end
	end
	local nativeRetreat = state.mode == BOT_MODE_RETREAT
	if nativeRetreat and not state.wasNativeRetreat then
		state.needsRejoin, state.safeSince = true, nil
	end
	state.wasNativeRetreat = nativeRetreat
	local retreatState = J.Retreat.GetState(bot)
	local reason
	if retreatState.severity >= J.Retreat.CRITICAL
	or (not bot:HasModifier('modifier_fountain_aura_buff')
		and (state.hp < 0.1 or (nativeRetreat and state.modeDesire >= BOT_MODE_DESIRE_VERYHIGH))) then
		reason = 'critical_retreat'
	elseif retreatState.severity >= J.Retreat.HIGH then
		local emergency, _, baseObjective = IsBaseDefenseEmergency()
		if not emergency or GetUnitToLocationDistance(bot, baseObjective.location) <= BASE_DEFENSE_SETTLED_RADIUS then
			reason = 'high_retreat'
		end
	end
	if reason == nil and state.hp <= 0.35 and (state.recentDamage or state.pursuers > 0) then
		reason = 'low_health_under_fire'
	elseif reason == nil and nativeRetreat and (state.recentDamage or state.pursuers > 0) then
		reason = 'native_retreat_under_pressure'
	elseif reason == nil and state.needsRejoin and (state.recentDamage or state.pursuers > 0) then
		reason = 'rejoin_under_pressure'
	end
	if reason ~= nil then
		state.needsRejoin, state.safeSince = true, nil
	elseif state.needsRejoin then
		state.safeSince = state.safeSince or now
		if now - state.safeSince < DEFEND_REJOIN_SAFE_SECONDS then
			reason = 'rejoin_confirm'
		else
			state.needsRejoin = false
		end
	end
	state.blocked, state.reason = reason ~= nil, reason or 'ready'
	return state
end

local function GetDefendFront(bot, lane, defense)
	local handoff, now = ObserveDefendHandoff(bot), DotaTime()
	if not bot:IsAlive() then return nil end
	defense = defense or GetDefenseObjectives(bot:GetTeam())
	local objective = GetSelectedDefenseObjective(defense, lane)
	local selected = objective
	handoff.fronts = handoff.fronts or {}
	local front = handoff.fronts[lane]
	if objective ~= nil and not IsHighGroundObjective(objective) then
		handoff.fronts[lane] = nil
		return nil
	end
	-- 压力短暂移出归属圆时仍核对同一存活建筑；塔倒/兵营倒后按新防线重新核对。
	if objective == nil and front ~= nil and now - (front.pressureAt or -90) < DEFEND_PRESSURE_MEMORY_SECONDS
	and Defend.IsValidBuildingTarget(front.objective.building) then objective = front.objective end
	if not IsHighGroundObjective(objective) then handoff.fronts[lane] = nil; return nil end
	if front ~= nil and front.objective.building == objective.building
	and not front.forceRefresh and now - front.at < DEFENSE_OBJECTIVE_CACHE_INTERVAL then return front end
	front = front or {threats = {}, needsConfirm = false}
	if front.objective == nil or front.objective.building ~= objective.building or now - front.at > 1.0 then
		-- 确认窗口重新计时，旧集结点交给新建筑的安全检查决定是否继承。
		front.safeSince, front.confirmLoc = nil, nil
		front.localCoverLoc, front.localCoverSource, front.failedLocalLoc, front.localAttempts = nil, nil, nil, 0
		front.positionReason = nil
		front.rallyAttempts = 0
	end
	front.objective, front.at, front.forceRefresh = objective, now, false
	handoff.fronts[lane] = front
	if defense.lanes[lane] ~= nil then front.pressureAt = now end
	for _, enemy in ipairs(defense.heroes) do
		local previous = front.threats[enemy.id]
		if J.GetLocationToLocationDistance(enemy.location, objective.location) <= DEFEND_FRONT_RADIUS then
			front.threats[enemy.id] = {location = enemy.location, seenAt = enemy.seenAt,
				attackRange = enemy.attackRange > 0 and enemy.attackRange or (previous ~= nil and previous.attackRange or 600)}
		else
			front.threats[enemy.id] = nil
		end
	end
	front.enemies, front.latestSeenAt = 0, nil
	for id, enemy in pairs(front.threats) do
		if not IsHeroAlive(id) or now - enemy.seenAt >= DEFEND_PRESSURE_MEMORY_SECONDS
		or J.GetLocationToLocationDistance(enemy.location, objective.location) > DEFEND_FRONT_RADIUS then
			front.threats[id] = nil
		else
			front.enemies = front.enemies + 1
			front.latestSeenAt = math.max(front.latestSeenAt or enemy.seenAt, enemy.seenAt)
		end
	end
	if selected == nil and front.enemies == 0 then handoff.fronts[lane] = nil; return nil end
	local coverReason = UpdateDefendCover(bot, lane, front, defense, handoff)
	local reason
	if front.coverLoc == nil then reason = 'front_cover_unavailable'
	elseif not front.coverSafe then reason = 'front_cover_exposed'
	elseif not front.approachSafe then reason = 'front_approach_exposed'
	elseif front.enemies > 0 and handoff.hp < 0.45 then reason = 'front_low_health'
	elseif handoff.blocked and handoff.reason ~= 'rejoin_confirm' then reason = 'front_survival'
	else reason = coverReason end
	if handoff.needsRejoin then front.needsConfirm = true end
	if reason ~= nil then
		front.needsConfirm, front.safeSince = true, nil
	elseif front.needsConfirm then
		front.safeSince = front.safeSince or now
		if now - front.safeSince < DEFEND_REJOIN_SAFE_SECONDS then reason = 'front_rejoin_confirm'
		else front.needsConfirm = false end
	end
	front.blocked, front.reason, front.holdCover = reason ~= nil, reason or 'front_ready', front.enemies > 0
	UpdateDefendConfirm(bot, front)
	UpdateDefendRally(bot, front)
	return front
end

local IsDefendMissionSettled
local function GetDefendFrontMission(bot, front)
	if front == nil then return nil end
	front.hitGate = 'no_mission'
	if front.enemies == 0 or bot:IsIllusion() then return nil end
	local handoff = ObserveDefendHandoff(bot)
	front.hitGate = 'clear'
	-- 生存撤退仍先行；近期受击只允许健康、无人追击时安全驻守或执行已核对的短后撤。
	if handoff.blocked then front.hitGate = 'survival'; return nil end
	if handoff.hp < 0.45 then front.hitGate = 'low_health'; return nil end
	if handoff.pursuers > 0 then front.hitGate = 'pursuit'; return nil end
	local function Select(location, phase)
		if handoff.recentDamage then
			front.hitGate = 'hit_unsafe'
			if handoff.hp < DEFEND_HIT_HOLD_MIN_HP or (phase == 'cover' and not front.exitSafe) then return nil end
			if IsDefendMissionSettled(bot, front, location, phase) then
				front.hitGate = 'safe_hold'
			else
				-- 不用受击许可返身前压、长途返防或穿过其它敌人的威胁圈。
				if not IsDefendLocalWithdrawal(bot, location, front) then return nil end
				local margin = phase == 'rally' and DEFEND_RALLY_REACH_MARGIN or 0
				if not IsDefendApproachSafe(bot, location, front.threats, margin, true)
				or not IsDefendLocalSegmentPassable(bot, location) then return nil end
				front.hitGate = 'safe_withdrawal'
			end
		end
		-- 阶段、建筑或实际锚点改变是新路段，不能把旧点的最佳距离/停滞年龄带到新点。
		if front.missionBuilding ~= front.objective.building or front.missionPhase ~= phase or front.missionLoc == nil
		or J.GetLocationToLocationDistance(front.missionLoc, location) > 40 then
			front.missionGeneration = (front.missionGeneration or 0) + 1
			front.missionBuilding, front.missionPhase, front.missionLoc = front.objective.building, phase, location
		end
		return location, phase, phase..':'..tostring(front.missionGeneration)
	end
	if front.blocked then
		if front.reason == 'front_rejoin_confirm' and front.confirmSafe then return Select(front.confirmLoc, 'confirm') end
		if front.rallySafe and front.rallyApproachSafe then return Select(front.rallyLoc, 'rally') end
	elseif front.coverSafe and front.approachSafe then
		return Select(front.coverLoc, 'cover')
	end
	return nil
end

IsDefendMissionSettled = function(bot, front, location, phase)
	if front == nil or location == nil or (phase ~= 'cover' and phase ~= 'confirm' and phase ~= 'rally') then return false end
	local radius = phase == 'rally' and DEFEND_RALLY_ARRIVAL_RADIUS or DEFEND_COVER_ARRIVAL_RADIUS
	local current = bot:GetLocation()
	if GetUnitToLocationDistance(bot, location) > radius or not IsLocationPassable(current) or not IsLocationVisible(current)
	or IsDefendPointExposed(front.threats, current, phase == 'rally' and DEFEND_RALLY_REACH_MARGIN or 0) then return false end
	local goal, fountain = front.objective.location, J.Utils.GetTeamFountainTpPoint()
	return (current.x - goal.x) * (fountain.x - goal.x) + (current.y - goal.y) * (fountain.y - goal.y) >= 0
end

-- 专用站位只读取仍有效的防线任务；候选复核与发单继续由守塔持有，避免另一个模式拉回/拉出锚点。
function Defend.GetPositionMission(bot)
	if ExecutionConfig.CUSTOM_DEFEND_ENABLED == false then return nil end
	if ExecutionConfig.DefendEnabled(bot) then return BuildingDefense.GetPositionMission(bot) end
	if bot.THDDefendHandoff == nil or bot.THDDefendHandoff.fronts == nil then return nil end
	local handoff, now = ObserveDefendHandoff(bot), DotaTime()
	if handoff.blocked or handoff.fronts == nil then return nil end
	local defense, best, bestDistance = GetDefenseObjectives(bot:GetTeam()), nil, math.huge
	local modes = {[LANE_TOP] = BOT_MODE_DEFEND_TOWER_TOP, [LANE_MID] = BOT_MODE_DEFEND_TOWER_MID, [LANE_BOT] = BOT_MODE_DEFEND_TOWER_BOT}
	for _, lane in ipairs({LANE_TOP, LANE_MID, LANE_BOT}) do
		local front = handoff.fronts[lane]
		local selected = GetSelectedDefenseObjective(defense, lane)
		if front ~= nil and now - front.at <= DEFENSE_OBJECTIVE_CACHE_INTERVAL + DEFEND_HANDOFF_SCAN_INTERVAL
		and Defend.IsValidBuildingTarget(front.objective.building)
		and (selected == nil or selected.building == front.objective.building) then
			local location, phase, key = GetDefendFrontMission(bot, front)
			if location ~= nil then
				if phase ~= 'cover' then front.positionReason = 'hold_'..phase
				elseif front.positionReason ~= 'shared_cover' and front.positionReason ~= 'point_rejected' then front.positionReason = 'hold_cover' end
				local mission = {lane = lane, building = front.objective.building, location = location, phase = phase, key = key}
				if bot:GetActiveMode() == modes[lane] then return mission end
				local distance = GetUnitToLocationDistance(bot, location)
				if distance < bestDistance then best, bestDistance = mission, distance end
			end
		end
	end
	return best
end

function Defend.TryPositionCover(bot, mission, location)
	if ExecutionConfig.CUSTOM_DEFEND_ENABLED == false then return false end
	if ExecutionConfig.DefendEnabled(bot) then return BuildingDefense.TryPositionCover(bot,mission,location) end
	local current = Defend.GetPositionMission(bot)
	if current == nil or current.lane ~= mission.lane or current.building ~= mission.building
	or current.key ~= mission.key or current.phase ~= 'cover' then return false end
	local front, handoff = bot.THDDefendHandoff.fronts[current.lane], ObserveDefendHandoff(bot)
	front.positionReason = 'hold_cover'
	-- 已到位后才接收一次短步，行进途中不追着建议改点；受击时继续沿用安全驻守/后撤许可。
	if Actions.Protected(bot) or J.CanNotUseAction(bot) or handoff.recentDamage
	or not IsDefendMissionSettled(bot, front, current.location, 'cover') or front.coverAdjust
	or (front.localAttempts or 0) >= 2 or location == nil or GetUnitToLocationDistance(bot, location) > 250
	or not IsDefendLocalCoverPoint(front, location) then return false end
	if front.failedLocalLoc ~= nil and DotaTime() < front.failedLocalUntil
	and J.GetLocationToLocationDistance(location, front.failedLocalLoc) <= 40 then return false end
	local candidate = {objective = front.objective, threats = front.threats, enemies = front.enemies}
	local reason = EvaluateDefendCover(bot, candidate, location, GetDefenseObjectives(bot:GetTeam()), handoff, front.coverAllies or {})
	if reason ~= nil or not candidate.coverSafe or not candidate.approachSafe or not candidate.exitSafe then
		front.positionReason = 'point_rejected'; return false
	end
	for key, value in pairs(candidate) do front[key] = value end
	front.localCoverLoc, front.localCoverSource = Vector(location.x, location.y, location.z), 'koakuma_position'
	front.coverSource, front.localReason, front.positionReason = 'koakuma_position', 'shared_safe_cover', 'shared_cover'
	front.localAttempts = (front.localAttempts or 0) + 1
	return true
end

local function ReleaseDefendTask(bot,lane,reason,terminate)
	if ExecutionConfig.DefendEnabled(bot) then DefendExecution.End(bot,lane,reason,terminate)
	else Tasks.Release(bot,'defend_'..tostring(lane),({objective_changed='defend_objective_changed',building_lost='defend_building_lost'})[reason] or reason) end
end

-- 仅候选守塔携带执行凭据；路径选择和英雄动作入口继续沿用既有实现。
local function DefendMove(bot,lane,actionName,location,interval,tolerance,kind)
	local enabled=ExecutionConfig.DefendEnabled(bot)
	local credential=enabled and DefendExecution.Prepare(bot,lane,'move',nil,location,kind or 'move',tolerance) or nil
	if enabled and not credential then return false end
	local before=Tasks.Capture(bot)
	local accepted
	if kind=='direct' then accepted=Actions.Move(bot,location,tolerance,'direct',false,credential and credential.owner,credential)
	elseif kind=='attack_move' then accepted=J.ActionAttackMove(bot,actionName,location,interval,tolerance,credential)
	else accepted=J.ActionMoveToLocation(bot,actionName,location,interval,tolerance,nil,nil,credential) end
	if enabled then DefendExecution.Report(bot,lane,before,actionName,accepted) end
	return accepted,(bot.THD_ActionSequence or 0)>before
end
local function DefendAttack(bot,lane,actionName,target,once,interval)
	local enabled=ExecutionConfig.DefendEnabled(bot)
	local credential=enabled and DefendExecution.Prepare(bot,lane,'attack',target,nil,nil,120) or nil
	if enabled and not credential then return false end
	local before=Tasks.Capture(bot)
	local accepted=J.ActionAttackUnit(bot,actionName,target,once,interval,credential)
	if enabled then DefendExecution.Report(bot,lane,before,actionName,accepted) end
	return accepted
end

local function CheckDefendTask(bot, lane, front)
	if ExecutionConfig.DefendEnabled(bot) then return DefendExecution.Check(bot,lane) end
	local task = Tasks.Active(bot, 'defend_'..tostring(lane))
	if task ~= nil and front ~= nil and task.objective == front.objective.building and task.snapshot.defendPhase ~= nil then
		-- 到位日志、攻击准入和任务进展使用同一实际落脚检查；不安全时不能靠半径刷新进展。
		local phase = task.snapshot.defendPhase
		task.arrivalRadius = IsDefendMissionSettled(bot, front, task.location, phase)
			and (phase == 'rally' and DEFEND_RALLY_ARRIVAL_RADIUS or DEFEND_COVER_ARRIVAL_RADIUS) or -1
	end
	return Tasks.Check(bot, 'defend_'..tostring(lane), true)
end

local function MoveDefendMission(bot, lane, front, location, phase)
	if ExecutionConfig.DefendEnabled(bot) and IsDefendMissionSettled(bot,front,location,phase)
	and not (phase=='confirm' and front.confirmKind=='adjust') then
		return DefendExecution.Wait(bot,lane,location,phase..'_settled')
	end
	if GetUnitToLocationDistance(bot, location) > DEFEND_COVER_ADJUST_RADIUS then
		front.moveKind, front.moveReason, front.moveIssued = 'path', 'approach', nil
		return DefendMove(bot,lane,'defend_'..phase..'_'..tostring(lane),location,0.5,40)
	end
	local margin = phase == 'rally' and DEFEND_RALLY_REACH_MARGIN or 0
	local safe, reason = IsDefendApproachSafe(bot, location, front.threats, margin, IsDefendLocalWithdrawal(bot, location, front))
	if safe then safe, reason = IsDefendLocalSegmentPassable(bot, location) end
	if not safe then
		front.moveKind, front.moveReason, front.moveIssued = 'blocked', reason, false
		front.failedLocalLoc, front.failedLocalUntil, front.forceRefresh = location, DotaTime() + DEFEND_LOCAL_RETRY_SECONDS, true
		if ExecutionConfig.DefendEnabled(bot) then DefendExecution.Report(bot,lane,Tasks.Capture(bot),reason,false) end
		return false
	end
	-- 已校验的短段绕过机器人寻路落点修正；仍走既有动作仲裁，施法/物品保护可拒绝本次移动。
	local accepted, issued = DefendMove(bot,lane,'defend_local_'..phase,location,0.5,24,'direct')
	front.moveKind, front.moveReason, front.moveIssued = 'direct', accepted and (issued and 'submitted' or 'reused') or 'action_protected', issued
	return accepted
end

local function TraceDefendHandoff(bot, lane, score, reason, event, actionLoc, accepted)
	local handoff, now = ObserveDefendHandoff(bot), DotaTime()
	local defense = GetDefenseObjectives(bot:GetTeam())
	-- 日志只读取返防决策的最近观察，不通过打印入口推进返防确认。
	local selected = GetSelectedDefenseObjective(defense, lane)
	local front = handoff.fronts ~= nil and handoff.fronts[lane] or nil
	if front ~= nil and (now - front.at > 1.0 or (selected ~= nil and selected.building ~= front.objective.building)) then front = nil end
	local objective = selected or (front ~= nil and front.objective or nil)
	local log = handoff.logs[lane]
	if IsHighGroundObjective(objective) then
		log = log or {at = -90, changes = 0}
		handoff.logs[lane], log.focusAt = log, now
	elseif log == nil or now - log.focusAt > DEFEND_HANDOFF_TRACE_GRACE then
		return
	end
	local laneState = GetLaneState(bot, lane)
	local goal = objective ~= nil and objective.location or laneState.defendLoc
	local building = objective ~= nil and objective.building or nil
	local buildingName = building ~= nil and building:GetUnitName() or 'none'
	local kind = objective ~= nil and objective.kind or 'lane_defense'
	if score ~= nil then log.score, log.reason, log.scoredAt = score, reason, now end
	local task = Tasks.Active(bot, 'defend_'..tostring(lane))
	local taskBuilding = task ~= nil and Defend.IsValidBuildingTarget(task.objective) and task.objective:GetUnitName() or 'none'
	local taskPhase = task ~= nil and task.snapshot ~= nil and task.snapshot.defendPhase or 'none'
	if actionLoc ~= nil then
		-- 这里只证明守塔提交过哪个行动点；实际移动由 bot_x/y 与后续样本确认。
		log.action, log.actionLoc, log.actionAt, log.accepted = event, actionLoc, now, accepted
		log.orderBuilding = taskBuilding
	end
	if event == 'mode_end' or event == 'building_lost' or event == 'safety_yield' or event == 'front_yield' or event == 'task_release' then
		log.release, log.releaseAt = reason or event, now
	end
	local signature = table.concat({tostring(handoff.mode), kind, buildingName,
		handoff.reason, front ~= nil and front.reason or 'no_front', front ~= nil and front.rallyReason or 'none',
		front ~= nil and front.rallySource or 'none', front ~= nil and front.rallyApproach or 'none',
		front ~= nil and front.coverGate or 'none', front ~= nil and front.confirmKind or 'none',
		front ~= nil and front.coverSource or 'none', front ~= nil and front.moveKind or 'none',
		front ~= nil and front.hitGate or 'none', front ~= nil and front.positionReason or 'none',
		taskPhase, log.reason or 'none', log.action or 'none'}, ':')
	if signature ~= log.observedSignature then log.changes = log.changes + 1; log.observedSignature = signature end
	if now - (handoff.logAt or -90) < DEFEND_HANDOFF_LOG_MIN_INTERVAL
	or (signature == log.signature and now - log.at < (string.find(EvaluationBuild.BUILD_ID or '', '^THD%-EVAL%-') and 1 or DEFEND_HANDOFF_LOG_INTERVAL)) then return end
	local position, action = bot:GetLocation(), log.actionLoc
	print(string.format('[BOT][DefendHandoff] time=%.3f pid=%s lane=%s event=%s mode=%s desire=%.3f score=%.3f reason=%s building=%s objective=%s pressure=%.1f base_pressure=%.1f goal_x=%.0f goal_y=%.0f bot_x=%.0f bot_y=%.0f hp=%.0f max_hp=%.0f recent_damage=%s pursuers=%d allies=%d enemies=%d rejoin=%s safe_age=%.2f order=%s order_x=%.0f order_y=%.0f order_age=%.2f order_accepted=%s release=%s release_age=%.2f changes=%d',
		now, tostring(bot:GetPlayerID()), GetLaneName(lane), event or 'candidate', tostring(handoff.mode), handoff.modeDesire,
		log.score or 0, log.reason or reason or 'none', buildingName, kind, objective ~= nil and objective.pressure or 0, defense.basePressure,
		goal ~= nil and goal.x or 0, goal ~= nil and goal.y or 0, position.x, position.y, handoff.health, handoff.maxHealth,
		tostring(handoff.recentDamage), handoff.pursuers or 0, handoff.allies or 0, handoff.enemies or 0, handoff.reason,
		handoff.safeSince ~= nil and now - handoff.safeSince or -1, log.action or 'none', action ~= nil and action.x or 0,
		action ~= nil and action.y or 0, log.actionAt ~= nil and now - log.actionAt or -1, tostring(log.accepted),
		log.release or 'none', log.releaseAt ~= nil and now - log.releaseAt or -1, log.changes)
		..string.format(' front_gate=%s front_enemies=%d front_support=%d cover_safe=%s approach_safe=%s cover_x=%.0f cover_y=%.0f front_safe_age=%.2f pressure_age=%.2f front_age=%.2f task_building=%s order_building=%s score_age=%.2f',
			front ~= nil and front.reason or 'no_front', front ~= nil and front.enemies or 0, front ~= nil and front.support or 0,
			tostring(front ~= nil and front.coverSafe), tostring(front ~= nil and front.approachSafe),
			front ~= nil and front.coverLoc ~= nil and front.coverLoc.x or 0, front ~= nil and front.coverLoc ~= nil and front.coverLoc.y or 0,
			front ~= nil and front.safeSince ~= nil and now - front.safeSince or -1,
			front ~= nil and front.latestSeenAt ~= nil and now - front.latestSeenAt or -1,
			front ~= nil and now - front.at or -1,
			taskBuilding, log.orderBuilding or 'none', log.scoredAt ~= nil and now - log.scoredAt or -1)
		..string.format(' task_phase=%s rally_safe=%s rally_approach_safe=%s rally_x=%.0f rally_y=%.0f rally_distance=%.0f cover_distance=%.0f',
			taskPhase, tostring(front ~= nil and front.rallySafe), tostring(front ~= nil and front.rallyApproachSafe),
			front ~= nil and front.rallyLoc ~= nil and front.rallyLoc.x or 0, front ~= nil and front.rallyLoc ~= nil and front.rallyLoc.y or 0,
			front ~= nil and front.rallyLoc ~= nil and GetUnitToLocationDistance(bot, front.rallyLoc) or -1,
			front ~= nil and front.coverLoc ~= nil and GetUnitToLocationDistance(bot, front.coverLoc) or -1)
		..string.format(' rally_reason=%s rally_source=%s rally_checked=%d rally_approach=%s cover_approach=%s',
			front ~= nil and front.rallyReason or 'none', front ~= nil and front.rallySource or 'none',
			front ~= nil and front.rallyChecked or 0, front ~= nil and front.rallyApproach or 'none',
			front ~= nil and front.coverApproach or 'none')
		..string.format(' cover_gate=%s cover_threats=%d close_support=%d tower_cover=%s cover_tower=%s exit_safe=%s exit_x=%.0f exit_y=%.0f exit_reason=%s exit_checked=%d',
			front ~= nil and front.coverGate or 'none', front ~= nil and front.coverThreats or 0, front ~= nil and front.closeSupport or 0,
			tostring(front ~= nil and front.towerCover), front ~= nil and front.coverTower or 'none', tostring(front ~= nil and front.exitSafe),
			front ~= nil and front.exitLoc ~= nil and front.exitLoc.x or 0, front ~= nil and front.exitLoc ~= nil and front.exitLoc.y or 0,
			front ~= nil and front.exitReason or 'none', front ~= nil and front.exitChecked or 0)
		..string.format(' cover_adjust=%s cover_arrival=%d confirm_safe=%s confirm_kind=%s confirm_reason=%s confirm_x=%.0f confirm_y=%.0f confirm_distance=%.0f',
			tostring(front ~= nil and front.coverAdjust), DEFEND_COVER_ARRIVAL_RADIUS, tostring(front ~= nil and front.confirmSafe),
			front ~= nil and front.confirmKind or 'none', front ~= nil and front.confirmReason or 'none',
			front ~= nil and front.confirmLoc ~= nil and front.confirmLoc.x or 0, front ~= nil and front.confirmLoc ~= nil and front.confirmLoc.y or 0,
			front ~= nil and front.confirmLoc ~= nil and GetUnitToLocationDistance(bot, front.confirmLoc) or -1)
		..string.format(' cover_source=%s local_reason=%s local_checked=%d local_attempts=%d rally_attempts=%d cover_ideal_x=%.0f cover_ideal_y=%.0f move_kind=%s move_reason=%s move_issued=%s settled=%s task_progress_age=%.2f mission_generation=%d',
			front ~= nil and front.coverSource or 'none', front ~= nil and front.localReason or 'none',
			front ~= nil and front.localChecked or 0, front ~= nil and front.localAttempts or 0, front ~= nil and front.rallyAttempts or 0,
			front ~= nil and front.coverIdeal ~= nil and front.coverIdeal.x or 0, front ~= nil and front.coverIdeal ~= nil and front.coverIdeal.y or 0,
			front ~= nil and front.moveKind or 'none', front ~= nil and front.moveReason or 'none', tostring(front ~= nil and front.moveIssued),
			tostring(front ~= nil and task ~= nil and task.objective == front.objective.building and IsDefendMissionSettled(bot, front, task.missionLocation or task.location, taskPhase)),
			task ~= nil and task.progressAt ~= nil and now - task.progressAt or -1, front ~= nil and front.missionGeneration or 0)
		..string.format(' hit_gate=%s position_coord=%s', front ~= nil and front.hitGate or 'none',
			front ~= nil and front.positionReason or 'none')
		..string.format(' schema=1 run_id=%s team=%d actor=%s task_key=%s execution_generation=%s',
			EvaluationBuild.RUN_ID, bot:GetTeam(), tostring(bot):gsub('%s','_'),
			tostring(task and task.key or 'unknown'):gsub('%s','_'), tostring(task and (task.generation or task.executionGeneration) or 'unknown')))
	handoff.logAt, log.at, log.signature, log.changes = now, now, signature, 0
end

local function DefendScore(state, reason, score)
	state.handoffReason = reason
	CandidateDebug.Note(reason)
	return score
end

local function DebugDefendDesire(bot, lane, desire, state)
	if not (LANE_MODE_DEBUG or J.Utils.DebugMode) then return end

	bot.THDDefendLaneDebug = bot.THDDefendLaneDebug or {}
	local now = GameTime()
	local previous = bot.THDDefendLaneDebug[lane]
	if previous ~= nil
	and now - previous.time < DEFEND_DEBUG_INTERVAL
	and math.abs(desire - previous.desire) < 0.05
	then
		return
	end

	bot.THDDefendLaneDebug[lane] = {time = now, desire = desire}
	local enemyCount = state.lEnemyHeroesAroundLoc ~= nil and #state.lEnemyHeroesAroundLoc or 0
	local allyCount = state.nEffctiveAllyHeroesNearPingedDefendLoc or 0
	print(string.format(
		'[BOT][LaneMode][Defend] time=%.1f pid=%s lane=%s desire=%.3f distance=%.0f allies=%d enemies=%d objective=%s goal_x=%.0f goal_y=%.0f',
		now,
		tostring(bot:GetPlayerID()),
		GetLaneName(lane),
		desire,
		state.distanceToLane or -1,
		allyCount,
		enemyCount,
		state.defendReason or 'lane_defense',
		state.defendLoc ~= nil and state.defendLoc.x or 0,
		state.defendLoc ~= nil and state.defendLoc.y or 0
	))
end

function Defend.ShouldYieldToRetreat(bot)
	if ExecutionConfig.CUSTOM_DEFEND_ENABLED == false then return false, 'custom_defense_disabled' end
	local state = ObserveDefendHandoff(bot)
	return state.blocked, state.reason
end

local function ComputeModeDesire(bot, lane)
	-- 三路必须各自先完成原始欲望计算，避免首个被查询的模式阻断另外两路。
	return Timer.GetOrComputeBotLane('DefendDesire', bot, lane, DEFEND_DESIRE_CACHE_INTERVAL, function()
		return Defend.ComputeDefendDesire(bot, lane)
	end)
end

local function TaskName(lane) return 'defend_'..tostring(lane) end
function Defend.AllowSupplementalResponse(bot,target)
	-- 总开关关闭时不额外观察世界，也不影响原有游走；仅V2具体建筑任务使用补位门槛。
	if not ExecutionConfig.DefendEnabled(bot) then return true,'custom_defense_disabled' end
	return BuildingDefense.AllowSupport(bot,target,GetDefenseObjectives(bot:GetTeam()))
end
function Defend.GetDefendDesire(bot,lane)
	if ExecutionConfig.CUSTOM_DEFEND_ENABLED == false then return 0 end
	local name=TaskName(lane)
	if ExecutionConfig.DefendEnabled(bot) then DefendExecution.Observe(bot,lane) end
	Defend.TryUseGlyph(bot)
	local defense=GetDefenseObjectives(bot:GetTeam())
	if ExecutionConfig.DefendEnabled(bot) then return BuildingDefense.GetDesire(bot,lane,defense) end
	local front=GetDefendFront(bot,lane,defense)
	-- 生存与返防确认先于缓存、进展加分，三路不能绕过同一次撤退交接。
	local yield, reason=Defend.ShouldYieldToRetreat(bot)
	if yield then
		ReleaseDefendTask(bot,lane,ExecutionConfig.DefendEnabled(bot) and 'serious_danger' or reason,true)
		Timer.Set(Timer.GetBotLaneKey('DefendDesire',bot,lane),nil)
		CandidateDebug.Note(reason)
		TraceDefendHandoff(bot,lane,0,reason,'safety_yield')
		return 0
	end
	local missionLoc,missionPhase,missionKey=GetDefendFrontMission(bot,front)
	if front~=nil and front.blocked and missionPhase~='rally' and missionPhase~='confirm' then
		ReleaseDefendTask(bot,lane,front.reason,true)
		Timer.Set(Timer.GetBotLaneKey('DefendDesire',bot,lane),nil)
		CandidateDebug.Note(front.reason)
		TraceDefendHandoff(bot,lane,0,front.reason,'front_yield')
		return 0
	end
	local expected=front~=nil and front.objective or GetSelectedDefenseObjective(defense,lane)
	local laneState=GetLaneState(bot,lane)
	if laneState.defendBuilding~=(expected~=nil and expected.building or nil)
	or laneState.defendPhase~=missionPhase
	or laneState.defendMissionKey~=missionKey
	or (missionLoc~=nil and (laneState.defendActionLoc==nil
		or J.GetLocationToLocationDistance(laneState.defendActionLoc,missionLoc)>100)) then
		Timer.Set(Timer.GetBotLaneKey('DefendDesire',bot,lane),nil)
	end
	local active=Tasks.Active(bot,name)
	if active~=nil and ((expected~=nil and active.objective~=expected.building)
	or (expected==nil and (active.reason=='high_ground_tower' or active.reason=='barracks'))) then
		ReleaseDefendTask(bot,lane,'objective_changed',true)
		active=nil
	end
	-- 阶段切换由 Commit 接收新点位，不能先拿旧驻守点把合法集结判成停滞。
	if active~=nil and active.snapshot.defendPhase==missionPhase and (active.frontKey or active.key)==missionKey and not CheckDefendTask(bot,lane,front) then
		TraceDefendHandoff(bot,lane,0,'task_invalid_or_stalled','task_release')
		return 0
	end
	local score=ComputeModeDesire(bot,lane)
	local defendMode=({[LANE_TOP]=BOT_MODE_DEFEND_TOWER_TOP,[LANE_MID]=BOT_MODE_DEFEND_TOWER_MID,[LANE_BOT]=BOT_MODE_DEFEND_TOWER_BOT})[lane]
	if missionPhase~=nil and score>0 and bot:GetActiveMode()==defendMode then
		-- 有效的等援和后侧驻守均保留连续性，不能在 rally 转 cover 时降权被追击带走；安全门槛失败即撤销。
		local holdDesire=missionPhase=='cover' and DEFEND_FRONT_MISSION_HOLD_DESIRE or DEFEND_RALLY_HOLD_DESIRE
		score=math.max(score,holdDesire)
	end
	if score<=0 then
		ReleaseDefendTask(bot,lane,'score_or_safety',false)
		TraceDefendHandoff(bot,lane,0,laneState.handoffReason,'score_release')
		return 0
	end
	local objective=laneState.defendBuilding or (ExecutionConfig.DefendEnabled(bot) and laneState.defendTaskBuilding or nil)
	local snapshot={}
	-- 原生建筑句柄放在任务顶层，避免快照复制把句柄当作普通 Lua 表展开。
	for key,value in pairs(laneState) do if key~='defendBuilding' and key~='defendTaskBuilding' then snapshot[key]=value end end
	local taskLoc=snapshot.defendActionLoc or snapshot.defendLoc
	if active and bot:GetActiveMode()==defendMode then
		local valueTask={key=name,objective=objective,location=taskLoc}
		if missionPhase==nil then valueTask.target=bot:GetAttackTarget() end
		Tasks.ObserveValue(bot,name,valueTask)
		score=Tasks.ProgressScore(bot,name,score)
	end
	local arrivalRadius=missionPhase=='rally' and DEFEND_RALLY_ARRIVAL_RADIUS or (missionPhase~=nil and DEFEND_COVER_ARRIVAL_RADIUS or 1000)
	-- 任务和动作共用实际到位判定；新路段先由Commit交接，不能用旧点的停滞清空有效防守权重。
	if missionPhase~=nil and not IsDefendMissionSettled(bot,front,taskLoc,missionPhase) then arrivalRadius=-1 end
	local offerTask={key=missionKey,frontKey=missionKey,lane=lane,objective=objective,location=taskLoc,
		reason=snapshot.defendReason or 'lane_defense',
		snapshot=snapshot,arrivalRadius=arrivalRadius,stallSeconds=8}
	local offered
	if ExecutionConfig.DefendEnabled(bot) then offered=DefendExecution.Offer(bot,lane,score,offerTask)
	else offered=Tasks.Offer(bot,name,score,offerTask) end
	TraceDefendHandoff(bot,lane,offered,offered>0 and laneState.handoffReason or 'task_unavailable','candidate')
	return offered
end
function Defend.OnStart(bot,lane)
	if ExecutionConfig.CUSTOM_DEFEND_ENABLED == false then return end
	if ExecutionConfig.DefendEnabled(bot) then BuildingDefense.OnStart(bot,lane);return end
	local task
	if ExecutionConfig.DefendEnabled(bot) then task=DefendExecution.Commit(bot,lane)
	else task=Tasks.Start(bot,TaskName(lane)) end
	if task~=nil then
		bot.laneToDefend=lane
		TraceDefendHandoff(bot,lane,nil,nil,'mode_start')
	end
end

function Defend.ComputeDefendDesire(bot, lane)
	if ExecutionConfig.CUSTOM_DEFEND_ENABLED == false then return 0 end
	if bot:IsIllusion() then return DefendScore(GetLaneState(bot,lane),'illusion',BOT_MODE_DESIRE_NONE) end
	if bot.DefendLaneDesire == nil then bot.DefendLaneDesire = {0, 0, 0} end
	local state = GetLaneState(bot, lane)

	currentTime = DotaTime()

	state.weAreStronger = false
	local defendLoc = GetLaneFrontLocation( bot:GetTeam(), lane, 0 )
	state.defendLoc = defendLoc

	-- 如果己方没有兵线，防御点设为对方兵线
	if J.Utils.GetLocationToLocationDistance(J.Utils.GetTeamFountainTpPoint(), defendLoc) < 3000 then
		local enemyLaneFront = GetLaneFrontLocation(GetOpposingTeam(), lane, 0)
		local hEnemyNearEnemyLaneFront = J.GetLastSeenEnemiesNearLoc(enemyLaneFront, 1600)
		local hAllyNearEnemyLaneFront = J.GetAlliesNearLoc(enemyLaneFront, 1600)
		if GetUnitToLocationDistance(bot, enemyLaneFront) > bot:GetAttackRange()
		and #hEnemyNearEnemyLaneFront <= #hAllyNearEnemyLaneFront + 1 then
			defendLoc = enemyLaneFront
			state.defendLoc = defendLoc
		end
	end

	state.distanceToLane = GetUnitToLocationDistance(bot, defendLoc)
	state.nInRangeAlly = J.GetNearbyHeroes(bot,1600,false,BOT_MODE_NONE)
	state.nInRangeEnemy = J.GetLastSeenEnemiesNearLoc( bot:GetLocation(), 1600)

	bot.DefendLaneDesire[lane] = Defend.GetDefendDesireHelper(bot, lane, state)
	local defendDesire = bot.DefendLaneDesire[lane]
	DebugDefendDesire(bot, lane, defendDesire, state)
	if defendDesire > 0.9 then
		J.Utils.GameStates['recentDefendTime'] = DotaTime()
	end
	return defendDesire
end

function Defend.GetDefendDesireHelper(bot, lane, state)
	if ExecutionConfig.CUSTOM_DEFEND_ENABLED == false then return 0 end

	local nSearchRange = 2500
	local team = bot:GetTeam()
	local laneFront = GetLaneFrontLocation(team, lane, 0)
	local ancient = GetAncient(team)
	local attackRange = bot:GetAttackRange()
	local defendLoc = state.defendLoc or GetLaneFrontLocation(team, lane, 0)
	local defense = GetDefenseObjectives(team)
	local front = GetDefendFront(bot, lane, defense)
	local defenseObjective = front ~= nil and front.objective or GetSelectedDefenseObjective(defense, lane)
	local missionLoc, missionPhase, missionKey = GetDefendFrontMission(bot, front)
	state.defendPhase, state.defendActionLoc, state.defendMissionKey = missionPhase, missionLoc, missionKey
	local isBaseDefenseEmergency, baseEnemyPressure = IsBaseDefenseEmergency(defense)
	-- 高地塔尚在则守塔；塔倒后按敌人位置和实际攻击目标选择仍存活的兵营。
	if defenseObjective ~= nil then defendLoc = defenseObjective.location end
	state.defendLoc = defendLoc
	state.defendBuilding = defenseObjective ~= nil and defenseObjective.building or nil
	state.defendReason = defenseObjective ~= nil and (defenseObjective.lane ~= nil and defenseObjective.kind or 'base_defense') or 'lane_defense'
	state.botTarget = J.GetProperTarget(bot);
	state.weAreStronger = J.WeAreStronger(bot, nSearchRange)

	-- 普通回防与基地告急共用敌人归属，不能再用主堡大圆把高地攻势吸到后方。
	state.nEnemyUnitsAroundAncient = defense.basePressure

	local nDefendAllyHeroes = J.GetAlliesNearLoc(defendLoc, nSearchRange)
	state.nEffctiveAllyHeroesNearPingedDefendLoc = #nDefendAllyHeroes + #J.Utils.GetAllyIdsInTpToLocation(defendLoc, nSearchRange)
	state.lEnemyHeroesAroundLoc = J.GetLastSeenEnemiesNearLoc(defendLoc, nSearchRange)
	state.aliveAllyHeroes = J.GetNumOfAliveHeroes(false)

	-- 敌人已压到四塔区域时，除非我方正在迅速攻破一路高地，否则全队立即回防基地。
	if isBaseDefenseEmergency then
		state.distanceToLane = GetUnitToLocationDistance(bot, state.defendLoc)
		state.nEnemyUnitsAroundAncient = baseEnemyPressure
		-- 已到实际受威胁的四塔/主堡后释放紧急权重，让攻击、撤退等模式正常接管。
		if state.distanceToLane <= BASE_DEFENSE_SETTLED_RADIUS then
			return DefendScore(state, 'base_defense_arrived', BOT_MODE_DESIRE_MODERATE)
		end
		return DefendScore(state, 'base_emergency', BOT_MODE_DESIRE_ABSOLUTE * 0.98)
	end

	-- 只有敌人已归属四塔/主堡防区时才回防基地；单纯高地压塔/拆兵营继续守对应建筑。
	if state.nEnemyUnitsAroundAncient > 0
	then
		nSearchRange = 1800
		local ancientHp = J.GetHP(ancient)

		nDefendAllyHeroes = J.GetAlliesNearLoc(defendLoc, nSearchRange)
		state.nEffctiveAllyHeroesNearPingedDefendLoc = #nDefendAllyHeroes + #J.Utils.GetAllyIdsInTpToLocation(defendLoc, nSearchRange)
		state.lEnemyHeroesAroundLoc = J.GetLastSeenEnemiesNearLoc(defendLoc, nSearchRange)
		state.distanceToLane = GetUnitToLocationDistance(bot, defendLoc)

		if #state.lEnemyHeroesAroundLoc == 0 and (J.IsAnyAllyDefending(bot, lane) or state.nEffctiveAllyHeroesNearPingedDefendLoc >= 1) then
			return DefendScore(state, 'base_defense_covered', BOT_MODE_DESIRE_NONE)
		end
		if (#nDefendAllyHeroes < state.nEnemyUnitsAroundAncient + 1
		or ancientHp < 0.95
		or (state.nEffctiveAllyHeroesNearPingedDefendLoc < state.aliveAllyHeroes and state.nEffctiveAllyHeroesNearPingedDefendLoc <= #state.lEnemyHeroesAroundLoc + 1 )
		or (#state.lEnemyHeroesAroundLoc >= TeamStrategy.Group(3) and state.nEffctiveAllyHeroesNearPingedDefendLoc < state.aliveAllyHeroes))
		and J.GetLocationToLocationDistance(defendLoc, laneFront) < nSearchRange
		and #J.GetNearbyHeroes(bot, math.max(attackRange + 100, 1000), true, BOT_MODE_NONE) <= 0
		and ((#state.nInRangeEnemy <= 1 and not (J.IsValidHero(state.botTarget) and J.GetHP(state.botTarget) < 0.3)) or not bot:WasRecentlyDamagedByAnyHero(2)) then
			if LANE_MODE_DEBUG or J.Utils.DebugMode then print("Ancient is in danger for team " .. team) end
			local desire = RemapValClamped(J.GetHP(bot), 0.25, 0.5, BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_ABSOLUTE)
			return DefendScore(state, 'ancient_danger', desire)
		end
	end

	local distanceToDefendLoc = GetUnitToLocationDistance(bot, defendLoc)
	state.distanceToLane = distanceToDefendLoc
	local tpScoll = J.Utils.GetItemFromFullInventory(bot, 'item_tpscroll')

	-- 受压的存活高地塔/兵营仍有防守任务，不能在 1200 距离处无条件清零；生存交接已在评分前处理。
	if (not IsHighGroundObjective(defenseObjective) and #state.nInRangeEnemy > 0 and distanceToDefendLoc < 1200)
	or bot:GetLevel() < 3
	or (bot:GetAssignedLane() == LANE_MID and bot:GetLevel() < 10)
	or (J.IsRoshanCommitmentActive(bot) and J.GetRoshanTeamState(2800).isDoingRoshanWithTeam)
	then
		return DefendScore(state, 'local_fight_or_level_or_roshan', BOT_MODE_DESIRE_NONE)
	end

	if missionLoc ~= nil then
		-- 集结与后侧驻守沿用同一建筑任务；持续英雄压力下不再被普通守塔清零或距离折扣带走。
		state.distanceToLane = GetUnitToLocationDistance(bot, missionLoc)
		-- 集结、确认落脚和驻守都沿用当前安全任务，确认期不向远点继续移动。
		return DefendScore(state, missionPhase == 'cover' and 'front_cover'
			or (missionPhase == 'confirm' and 'front_confirm_guard' or 'front_rally_guard'),
			missionPhase == 'cover' and DEFEND_FRONT_MISSION_DESIRE or DEFEND_RALLY_DESIRE)
	end

	local furthestBuilding, urgentNum, nBuildingfTier = Defend.GetFurthestBuildingOnLane(lane)
	if defenseObjective ~= nil then
		furthestBuilding = defenseObjective.building
		nBuildingfTier = defenseObjective.lane ~= nil and 3 or 4
		urgentNum = defenseObjective.kind == 'high_ground_tower'
			and RemapValClamped(J.GetHP(furthestBuilding), 0.25, 1, 1.5, 2)
			or (defenseObjective.kind == 'barracks' and 2.5 or 3)
	end
	-- 普通守线复用本分支已选中的建筑，只补全任务身份，不改变选点与欲望。
	if ExecutionConfig.DefendEnabled(bot) then state.defendTaskBuilding=furthestBuilding end

	-- 如果防御塔快没了，则不防守
	if J.CanBeAttacked(furthestBuilding) and furthestBuilding ~= GetAncient(team)
	then
		if (nBuildingfTier == 1 and J.GetHP(furthestBuilding) <= 0.15)
			or (nBuildingfTier == 2 and J.GetHP(furthestBuilding) <= 0.1)
		then
			return DefendScore(state, 'tower_unsalvageable', BOT_MODE_DESIRE_NONE)
		end
	end

	-- 非关键性建筑，没tp，不防守
	if (currentTime < 4 * 60 )
	and bot:GetAssignedLane() ~= lane
	and distanceToDefendLoc > nSearchRange * 2
	and nBuildingfTier < 2
	then
		if not J.CanCastAbility(tpScoll) then
			return DefendScore(state, 'early_offlane_no_tp', BOT_MODE_DESIRE_NONE)
		end
	end

	local nDefendDesire = 0

	-- 如果不在当前线上，且等级低，不防守
	local botLevel = bot:GetLevel()
	if bot:GetAssignedLane() ~= lane
	and distanceToDefendLoc > 3000 and botLevel < 5 then
	return DefendScore(state, 'low_level_far_offlane', BOT_MODE_DESIRE_NONE)
	end

	-- 如果附近没有敌方英雄，同时队友去防守了，则不防守
	if #state.lEnemyHeroesAroundLoc == 0 and J.IsAnyAllyDefending(bot, lane) then
		return DefendScore(state, 'ally_defending_no_enemy_hero', BOT_MODE_DESIRE_NONE)
	end

	-- 如果附近有1个敌方英雄，同时队友去防守了，则不防守
	if #state.lEnemyHeroesAroundLoc == 1
	and (state.nEffctiveAllyHeroesNearPingedDefendLoc > #state.lEnemyHeroesAroundLoc
		or (J.IsAnyAllyDefending(bot, lane) and J.GetAverageLevel(false) >= J.GetAverageLevel(true)))
	then
		return DefendScore(state, 'ally_defending_covered_enemy', BOT_MODE_DESIRE_NONE)
	end

	local nUnitsAroundBuilding = J.GetEnemiesAroundLoc(furthestBuilding:GetLocation(), nSearchRange)
	local lCloseEnemyHeroesAroundLoc = J.GetLastSeenEnemiesNearLoc(furthestBuilding:GetLocation(), 1200)
	local urgentMultipler = RemapValClamped(nUnitsAroundBuilding * urgentNum, 1, 15, 0.6, 3)

	-- 如果建筑物优先级大于等于3，且我方英雄数量不少于敌方英雄数量，则提高欲望
	if nBuildingfTier >= 3 and state.nEffctiveAllyHeroesNearPingedDefendLoc >= #state.lEnemyHeroesAroundLoc then
		maxDesire = 1
	end
	-- 按照血量、建筑物优先级 和初始欲望来重新计算欲望
	nDefendDesire = RemapValClamped(J.GetHP(bot), 0.75, 0.2, RemapValClamped(GetDefendLaneDesire(lane) * urgentMultipler, 0, 1, BOT_ACTION_DESIRE_NONE, maxDesire), BOT_ACTION_DESIRE_LOW)

	-- 如果距离防御点小于1600，且敌方英雄数量大于我方英雄数量，且我方不强，则降低欲望
	if (distanceToDefendLoc and distanceToDefendLoc < 1600 and #state.nInRangeEnemy > #state.nInRangeAlly) and not state.weAreStronger then
		-- 1. if we are not stronger, most likely defend == feed
		-- 2. we dont want to get stuck in defend mode too much because other modes are also important after bots arrive the location.
		nDefendDesire = RemapValClamped(nDefendDesire, 0, 1, BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_HIGH)
	end

	-- 如果敌方英雄血量低于我方英雄血量，且距离小于1500，则降低欲望
	if J.IsValidHero(state.botTarget) and J.GetHP(state.botTarget) < 0.6 and J.GetHP(bot) > J.GetHP(state.botTarget) and GetUnitToUnitDistance(bot, state.botTarget) < 1500 then
		nDefendDesire = nDefendDesire * 0.4
	end

	-- 如果没tp，且距离大于4000，且目标地点建筑物附近没有敌方英雄，则降低欲望
	if not J.CanCastAbility(tpScoll) and distanceToDefendLoc > 4000
	then
		if #lCloseEnemyHeroesAroundLoc == 0 or bot:WasRecentlyDamagedByAnyHero(2) then
			nDefendDesire = nDefendDesire * 0.5
		end
		nDefendDesire = RemapValClamped(distanceToDefendLoc/4000, 0, 2, nDefendDesire, BOT_ACTION_DESIRE_VERYLOW)
	end

	CandidateDebug.Detail('lane', lane)
	CandidateDebug.Detail('distance_to_defend', distanceToDefendLoc)
	CandidateDebug.Detail('enemy_heroes', #state.lEnemyHeroesAroundLoc)
	CandidateDebug.Detail('effective_allies', state.nEffctiveAllyHeroesNearPingedDefendLoc)
	CandidateDebug.Detail('defend_objective', state.defendReason)
	-- 常规兵线压力不使用紧急基地权重；真实英雄压力仍可切换，紧急分支在前面返回。
	local ordinaryCap=not ExecutionConfig.ENABLED and 1 or (#lCloseEnemyHeroesAroundLoc>0
		and ExecutionConfig.ORDINARY_DEFEND_HEROES_CAP or ExecutionConfig.ORDINARY_DEFEND_CREEPS_CAP)
	return DefendScore(state, 'defend_score', math.min(nDefendDesire,ordinaryCap))
end

function Defend.DefendThink(bot, lane)
	if ExecutionConfig.CUSTOM_DEFEND_ENABLED == false then return end
	if ExecutionConfig.DefendEnabled(bot) then BuildingDefense.Think(bot,lane);return end
	-- 施法前摇、持续施法、物品确认及既有逃生动作先完成，交接不清动作队列。
	if J.CanNotUseAction(bot) then
		-- 保留任务框架对受保护施法的进展刷新，避免长施法结束后被误判为停滞。
		if ExecutionConfig.DefendEnabled(bot) then
			DefendExecution.Observe(bot,lane)
			DefendExecution.Report(bot,lane,Tasks.Capture(bot),'action_unavailable')
		elseif Tasks.Active(bot,TaskName(lane)) ~= nil then Tasks.Check(bot,TaskName(lane),true) end
		TraceDefendHandoff(bot,lane,nil,nil,'action_protected')
		return
	end
	local yield, reason=Defend.ShouldYieldToRetreat(bot)
	if yield then
		ReleaseDefendTask(bot,lane,ExecutionConfig.DefendEnabled(bot) and 'serious_danger' or reason,true)
		Timer.Set(Timer.GetBotLaneKey('DefendDesire',bot,lane),nil)
		TraceDefendHandoff(bot,lane,0,reason,'safety_yield')
		return
	end
	local defense=GetDefenseObjectives(bot:GetTeam())
	local front=GetDefendFront(bot,lane,defense)
	local missionLoc,missionPhase,missionKey=GetDefendFrontMission(bot,front)
	if front~=nil and front.blocked and missionPhase~='rally' and missionPhase~='confirm' then
		ReleaseDefendTask(bot,lane,front.reason,true)
		Timer.Set(Timer.GetBotLaneKey('DefendDesire',bot,lane),nil)
		TraceDefendHandoff(bot,lane,0,front.reason,'front_yield')
		return
	end
	if missionKey~=nil then
		local candidate=Tasks.Candidate(bot,TaskName(lane))
		-- 观察在评分和Think之间换点时，也先生成同一路段快照再Commit，不拿旧点继续走或判停滞。
		if candidate==nil or (candidate.frontKey or candidate.key)~=missionKey then Defend.GetDefendDesire(bot,lane) end
	end
	local task
	if ExecutionConfig.DefendEnabled(bot) then task=DefendExecution.Commit(bot,lane)
	else task=Tasks.Commit(bot,TaskName(lane)) end
	task=CheckDefendTask(bot,lane,front)
	if not task then
		TraceDefendHandoff(bot,lane,0,'task_invalid_or_stalled','task_release')
		return
	end

	local retreatState = J.Retreat.GetState(bot)
	if retreatState.severity >= J.Retreat.HIGH then
		local isBaseDefenseEmergency, _, baseObjective = IsBaseDefenseEmergency()
		if retreatState.severity >= J.Retreat.CRITICAL
		or not isBaseDefenseEmergency
		or GetUnitToLocationDistance(bot, baseObjective.location) <= BASE_DEFENSE_SETTLED_RADIUS
		then
			if ExecutionConfig.DefendEnabled(bot) then DefendExecution.End(bot,lane,'serious_danger',true) end
			return
		end

		local moveLoc = J.GetStableFormationLocation(bot, 'defend_retreat_to_base_'..tostring(lane), baseObjective.location, 300, 10.0)
		local accepted = DefendMove(bot,lane,'defend_retreat_to_base',moveLoc,0.4,260)
		TraceDefendHandoff(bot,lane,nil,nil,'base_return',moveLoc,accepted)
		return
	end

	local state = task.snapshot
	if task.objective ~= nil and not Defend.IsValidBuildingTarget(task.objective) then
		-- 建筑被拆后丢弃旧点位，下一次欲望计算按剩余建筑重新选点。
		Timer.Set('DefendObjectives-'..tostring(bot:GetTeam()), nil)
		Timer.Set(Timer.GetBotLaneKey('DefendDesire', bot, lane), nil)
		ReleaseDefendTask(bot,lane,'building_lost',true)
		TraceDefendHandoff(bot,lane,0,'defend_building_lost','building_lost')
		return
	end
	local expected=front~=nil and front.objective or GetSelectedDefenseObjective(defense,lane)
	if (expected~=nil and task.objective~=expected.building)
	or (expected==nil and (state.defendReason=='high_ground_tower' or state.defendReason=='barracks')) then
		-- 最新观察和任务快照必须指向同一建筑，不能带着旧四塔点位执行新的兵营任务。
		Timer.Set(Timer.GetBotLaneKey('DefendDesire',bot,lane),nil)
		ReleaseDefendTask(bot,lane,'objective_changed',true)
		TraceDefendHandoff(bot,lane,0,'defend_objective_changed','task_release')
		return
	end
	if missionPhase=='rally' or missionPhase=='confirm' then
		-- 确认只落脚在复核过的近点，动作仍走原有入口；必要等援继续使用原集结点。
		local isConfirm=missionPhase=='confirm'
		local accepted=MoveDefendMission(bot,lane,front,missionLoc,missionPhase)
		local arrived=IsDefendMissionSettled(bot,front,missionLoc,missionPhase) and (not isConfirm or front.confirmKind~='adjust')
		local event=isConfirm and (arrived and 'confirm_hold' or 'confirm_adjust') or (arrived and 'rally_hold' or 'rally_approach')
		TraceDefendHandoff(bot,lane,nil,nil,event,missionLoc,accepted)
		return
	end
	local nSearchRange = 1800

	local attackRange = bot:GetAttackRange()
	local defendLoc = state.defendLoc or GetLaneFrontLocation(GetTeam(), lane, 0)
	local distanceToDefendLoc = GetUnitToLocationDistance(bot, defendLoc)
	state.distanceToLane = distanceToDefendLoc
	local nInRangeAlly = state.nInRangeAlly or J.GetNearbyHeroes(bot, 1600, false, BOT_MODE_NONE)
	local weAreStronger = state.weAreStronger or false
	local nAttackSearchRange = attackRange < 900 and 900 or math.min(attackRange, nSearchRange)

	local nEnemyHeroes = bot:GetNearbyHeroes(1600, true, BOT_MODE_NONE)
	local nEnemyHeroes_real = J.GetEnemiesNearLoc(defendLoc, nSearchRange)
	if front ~= nil and (front.holdCover or #nEnemyHeroes_real > 0) then
		local coverLoc, target = front.coverLoc, nil
		-- 到位收紧到80；仍在威胁圈内时先完成安全后撤，不能在前缘把微调误当成已经驻守。
		if IsDefendMissionSettled(bot,front,coverLoc,'cover') and not front.coverAdjust then
			for _, enemy in ipairs(nEnemyHeroes_real) do
				if J.CanBeAttacked(enemy) and J.IsInRange(bot,enemy,attackRange) then target=enemy; break end
			end
			if target == nil then
				for _, creep in ipairs(bot:GetNearbyLaneCreeps(math.min(1500,attackRange),true)) do
					if J.IsValid(creep) and J.CanBeAttacked(creep) and J.IsInRange(bot,creep,attackRange) then target=creep; break end
				end
			end
		end
		if target ~= nil then
			local accepted=DefendAttack(bot,lane,'defend_cover_attack',target,true,0.35)
			TraceDefendHandoff(bot,lane,nil,nil,'cover_attack',target:GetLocation(),accepted)
		else
			local accepted=MoveDefendMission(bot,lane,front,coverLoc,'cover')
			TraceDefendHandoff(bot,lane,nil,nil,front.coverAdjust and 'cover_adjust' or 'building_cover',coverLoc,accepted)
		end
		return
	end

	if J.IsValidHero(nEnemyHeroes_real[1]) and J.IsInRange(bot, nEnemyHeroes_real[1], nAttackSearchRange)
	then
		local target = J.GetStickyTarget(bot, 'defend_real_enemy_'..tostring(lane), nEnemyHeroes_real[1], 1.2, nAttackSearchRange + 250)
		local accepted = DefendAttack(bot,lane,'defend_attack_real_enemy',target,true,0.35)
		TraceDefendHandoff(bot,lane,nil,nil,'attack_real_enemy',target ~= nil and target:GetLocation() or nil,accepted)
		return
	elseif J.IsValidHero(nEnemyHeroes[1]) and J.IsInRange(bot, nEnemyHeroes[1], nAttackSearchRange)
	then
		local target = J.GetStickyTarget(bot, 'defend_near_enemy_'..tostring(lane), nEnemyHeroes[1], 1.2, nAttackSearchRange + 250)
		local accepted = DefendAttack(bot,lane,'defend_attack_near_enemy',target,true,0.35)
		TraceDefendHandoff(bot,lane,nil,nil,'attack_near_enemy',target ~= nil and target:GetLocation() or nil,accepted)
		return
	end


	if state.defendReason == 'base_defense' and distanceToDefendLoc > 3000 then
		local moveLoc = J.GetStableFormationLocation(bot, 'defend_move_ancient_'..tostring(lane), defendLoc, 300, 30.0)
		local accepted = DefendMove(bot,lane,'defend_move_ancient',moveLoc,0.5,240)
		TraceDefendHandoff(bot,lane,nil,nil,'base_approach',moveLoc,accepted)
		return
	end

	if distanceToDefendLoc > nSearchRange then
		local moveLoc = J.GetStableFormationLocation(bot, 'defend_move_location_'..tostring(lane), defendLoc, 300, 30.0)
		local accepted = DefendMove(bot,lane,'defend_move_location_'..tostring(lane),moveLoc,0.5,240)
		TraceDefendHandoff(bot,lane,nil,nil,'building_approach',moveLoc,accepted)
		return
	end


	local nEnemyLaneCreeps = bot:GetNearbyLaneCreeps(900, true)
	if (nEnemyHeroes_real == nil or #nEnemyHeroes_real <= 0)
	and nEnemyLaneCreeps ~= nil and #nEnemyLaneCreeps > 0
	then
		local targetCreep = nil
		local attackDMG = 0
		for _, creep in pairs(nEnemyLaneCreeps)
		do
			if J.IsValid(creep)
			and J.CanBeAttacked(creep)
			and creep:GetAttackDamage() > attackDMG
			then
				attackDMG = creep:GetAttackDamage()
				targetCreep = creep
			end
		end

		if targetCreep ~= nil
		then
			targetCreep = J.GetStickyTarget(bot, 'defend_creep_'..tostring(lane), targetCreep, 1.0, 1200)
			local accepted = DefendAttack(bot,lane,'defend_attack_creep',targetCreep,true,0.35)
			TraceDefendHandoff(bot,lane,nil,nil,'attack_creep',targetCreep ~= nil and targetCreep:GetLocation() or nil,accepted)
			return
		end
	end

	local actionLoc = J.GetStableFormationLocation(bot, 'defend_action_'..tostring(lane), defendLoc, 300, 30.0)
	if weAreStronger or #nInRangeAlly >= #nEnemyHeroes_real then
		local accepted = DefendMove(bot,lane,'defend_attack_move_'..tostring(lane),actionLoc,0.5,260,'attack_move')
		TraceDefendHandoff(bot,lane,nil,nil,'attack_move',actionLoc,accepted)
	else
		local accepted = DefendMove(bot,lane,'defend_move_fallback_'..tostring(lane),actionLoc,0.5,100)
		TraceDefendHandoff(bot,lane,nil,nil,'move_fallback',actionLoc,accepted)
	end

end

function Defend.GetFurthestBuildingOnLane(lane)
	local bot = GetBot()
	local FurthestBuilding = nil

	if lane == LANE_TOP then
		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_TOP_1)
		if Defend.IsValidBuildingTarget(FurthestBuilding)
		then
			local nHealth = FurthestBuilding:GetHealth() / FurthestBuilding:GetMaxHealth()
			local mul = RemapValClamped(nHealth, 0.25, 1, 0.5, 3)
			return FurthestBuilding, mul, 1
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_TOP_2)
		if Defend.IsValidBuildingTarget(FurthestBuilding)
		then
			local nHealth = FurthestBuilding:GetHealth() / FurthestBuilding:GetMaxHealth()
			local mul = RemapValClamped(nHealth, 0.25, 1, 1, 2)
			return FurthestBuilding, mul, 2
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_TOP_3)
		if Defend.IsValidBuildingTarget(FurthestBuilding)
		then
			local nHealth = FurthestBuilding:GetHealth() / FurthestBuilding:GetMaxHealth()
			local mul = RemapValClamped(nHealth, 0.25, 1, 1.5, 2)
			return FurthestBuilding, mul, 3
		end

		FurthestBuilding = GetBarracks(bot:GetTeam(), BARRACKS_TOP_MELEE)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return FurthestBuilding, 2.5, 3
		end

		FurthestBuilding = GetBarracks(bot:GetTeam(), BARRACKS_TOP_RANGED)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return FurthestBuilding, 2.5, 3
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_BASE_1)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return GetAncient(bot:GetTeam()), 2.5, 3
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_BASE_2)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return GetAncient(bot:GetTeam()), 2.5, 3
		end

		FurthestBuilding = GetAncient(bot:GetTeam())
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return GetAncient(bot:GetTeam()), 3, 4
		end
	end

	if lane == LANE_MID then
		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_MID_1)
		if Defend.IsValidBuildingTarget(FurthestBuilding)
		then
			local nHealth = FurthestBuilding:GetHealth() / FurthestBuilding:GetMaxHealth()
			local mul = RemapValClamped(nHealth, 0.25, 1, 0.5, 3)
			return FurthestBuilding, mul, 1
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_MID_2)
		if Defend.IsValidBuildingTarget(FurthestBuilding)
		then
			local nHealth = FurthestBuilding:GetHealth() / FurthestBuilding:GetMaxHealth()
			local mul = RemapValClamped(nHealth, 0.25, 1, 1, 2)
			return FurthestBuilding, mul, 2
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_MID_3)
		if Defend.IsValidBuildingTarget(FurthestBuilding)
		then
			local nHealth = FurthestBuilding:GetHealth() / FurthestBuilding:GetMaxHealth()
			local mul = RemapValClamped(nHealth, 0.25, 1, 1.5, 2)
			return FurthestBuilding, mul, 3
		end

		FurthestBuilding = GetBarracks(bot:GetTeam(), BARRACKS_MID_MELEE)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return FurthestBuilding, 2.5, 3
		end

		FurthestBuilding = GetBarracks(bot:GetTeam(), BARRACKS_MID_RANGED)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return FurthestBuilding, 2.5, 3
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_BASE_1)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return GetAncient(bot:GetTeam()), 2.5, 3
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_BASE_2)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return GetAncient(bot:GetTeam()), 2.5, 3
		end

		FurthestBuilding = GetAncient(bot:GetTeam())
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return GetAncient(bot:GetTeam()), 3, 4
		end
	end

	if lane == LANE_BOT then
		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_BOT_1)
		if Defend.IsValidBuildingTarget(FurthestBuilding)
		then
			local nHealth = FurthestBuilding:GetHealth() / FurthestBuilding:GetMaxHealth()
			local mul = RemapValClamped(nHealth, 0.25, 1, 0.5, 3)
			return FurthestBuilding, mul, 1
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_BOT_2)
		if Defend.IsValidBuildingTarget(FurthestBuilding)
		then
			local nHealth = FurthestBuilding:GetHealth() / FurthestBuilding:GetMaxHealth()
			local mul = RemapValClamped(nHealth, 0.25, 1, 1, 2)
			return FurthestBuilding, mul, 2
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_BOT_3)
		if Defend.IsValidBuildingTarget(FurthestBuilding)
		then
			local nHealth = FurthestBuilding:GetHealth() / FurthestBuilding:GetMaxHealth()
			local mul = RemapValClamped(nHealth, 0.25, 1, 1.5, 2)
			return FurthestBuilding, mul, 3
		end

		FurthestBuilding = GetBarracks(bot:GetTeam(), BARRACKS_BOT_MELEE)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return FurthestBuilding, 2.5, 3
		end

		FurthestBuilding = GetBarracks(bot:GetTeam(), BARRACKS_BOT_RANGED)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return FurthestBuilding, 2.5, 3
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_BASE_1)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return GetAncient(bot:GetTeam()), 2.5, 3
		end

		FurthestBuilding = GetTower(bot:GetTeam(), TOWER_BASE_2)
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return GetAncient(bot:GetTeam()), 2.5, 3
		end

		FurthestBuilding = GetAncient(bot:GetTeam())
		if Defend.IsValidBuildingTarget(FurthestBuilding) then
			return GetAncient(bot:GetTeam()), 3, 4
		end
	end

	return nil, 1, 0
end

function Defend.IsValidBuildingTarget(unit)
	if unit == nil then return false end

	local ok, result = pcall(function()
		return unit.IsAlive ~= nil
		and unit.IsBuilding ~= nil
		and unit.CanBeSeen ~= nil
		and unit:IsAlive()
		and unit:IsBuilding()
		and unit:CanBeSeen()
	end)

	return ok and result == true
end

function Defend.OnEnd(bot,lane)
	if ExecutionConfig.CUSTOM_DEFEND_ENABLED == false then return end
	if ExecutionConfig.DefendEnabled(bot) then BuildingDefense.OnEnd(bot,lane);return end
	TraceDefendHandoff(bot,lane,nil,'mode_end','mode_end')
	ReleaseDefendTask(bot,lane,'mode_end',false)
end

return Defend
