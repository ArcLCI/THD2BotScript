-- 后撤/拉开/追击仅在提交前确认一次；R9接收后固定朝向，完成转向、W和收尾。
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Geometry = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local TowerSafety = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local CombatPower = require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local SkillMovement = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_avoidance')
local Burst = require(GetScriptDirectory()..'/THDFuncLib/heroes/tei/tei_burst')
local Action = require(GetScriptDirectory()..'/THDFuncLib/heroes/tei/tei_turn_w_action')
local B = {}
local TURN_TIMEOUT, TURN_TOLERANCE = 0.65, 8

local function AngleError(bot, direction)
	local facing = math.rad(bot:GetFacing())
	local dot = -direction.x * math.cos(facing) - direction.y * math.sin(facing)
	return math.deg(math.acos(math.max(-1, math.min(1, dot))))
end

local function Special(ability, name, fallback)
	local value = ability:GetSpecialValueFloat(name)
	return value ~= nil and value > 0 and value or fallback
end

local function Valid(bot, unit)
	return unit ~= nil and not unit:IsNull() and unit:CanBeSeen() and unit:IsAlive()
		and unit:GetTeam() ~= bot:GetTeam() and not unit:IsInvulnerable()
end

local function HopDistance(bot, ability)
	local distance, step = Special(ability, 'distance', 550), 120
	if bot:HasModifier('modifier_item_wanbaochui') then distance, step = distance * 2, step * 2 end
	-- 位移每0.03秒推进固定步长；按最后一步越过标称距离的终点检查。
	return math.ceil(distance / step) * step
end

local function Survey(bot)
	local enemies = {}
	-- 仅提交前直接感知一次，不复用共享0.12秒缓存；2019 API要求半径小于1600。
	for _, enemy in pairs(bot:GetNearbyHeroes(1599, true, BOT_MODE_NONE)) do
		if Valid(bot, enemy) and not J.IsSuspiciousIllusion(enemy) then table.insert(enemies, enemy) end
	end
	return enemies
end

local function Nearest(location, enemies)
	local distance, nearest = math.huge, nil
	for _, enemy in ipairs(enemies) do
		local d = Geometry.Distance(location, enemy:GetLocation())
		if d < distance then distance, nearest = d, enemy end
	end
	return distance, nearest
end

local function Rotate(direction, degrees)
	local a = math.rad(degrees)
	return Vector(direction.x * math.cos(a) - direction.y * math.sin(a),
		direction.x * math.sin(a) + direction.y * math.cos(a), 0)
end

local function TurnSurvivable(bot, enemies, ability, turnTime)
	local incoming = 0
	for _, enemy in ipairs(enemies) do
		if GetUnitToUnitDistance(bot, enemy) <= enemy:GetAttackRange() + 150
		or enemy:GetAttackTarget() == bot then
			local damage = CombatPower.EstimateAttackDamage(enemy, bot, math.max(0.1, turnTime + ability:GetCastPoint()), 1)
			if damage == nil then return false end
			incoming = incoming + damage
		end
	end
	local defense = CombatPower.GetDefenseSnapshot(bot)
	return defense ~= nil and incoming < defense.health * 0.65
end

local function SafeLanding(bot, state, landing, enemies, observation)
	local origin = bot:GetLocation()
	if observation.available ~= true
	or not Geometry.ValidateMovementSegment(origin, landing, observation.towers, 96)
	or not Geometry.ValidateLocalTerrainSegment(origin, landing, true) then return false end
	-- 不允许位移路径从敌人贴身区域穿过去；已被贴脸时至少不能更贴近。
	for _, enemy in ipairs(enemies) do
		local startDistance = GetUnitToUnitDistance(bot, enemy)
		if Geometry.SegmentDistanceToPoint(origin, landing, enemy:GetLocation()) < math.min(180, startDistance - 10) then return false end
	end
	local before = Nearest(origin, enemies)
	local after = Nearest(landing, enemies)
	if after < 400 then return false end
	if state.kind == 'escape' then return after >= before + 100 end
	if not Valid(bot, state.target) then return false end
	-- 接敌/侧跳同时检查落点附近人数，不能只用起点附近的友军作为掩护。
	local localEnemies, localAllies = 0, 1
	for _, enemy in ipairs(enemies) do
		if Geometry.Distance(landing, enemy:GetLocation()) <= 1000 then localEnemies = localEnemies + 1 end
	end
	for _, ally in pairs(CachedGetNearbyHeroes(bot, 1600, false, BOT_MODE_NONE)) do
		if ally ~= bot and ally:IsAlive() and not J.IsSuspiciousIllusion(ally)
		and Geometry.Distance(landing, ally:GetLocation()) <= 1000 then localAllies = localAllies + 1 end
	end
	if localEnemies > localAllies + (state.kind == 'chase' and 0 or 1) then return false end
	local predicted = state.target:GetExtrapolatedLocation(0.35)
	local targetDistance = Geometry.Distance(landing, predicted)
	if state.kind == 'kite' then
		return after >= before + 100 and targetDistance <= bot:GetAttackRange() + 150
	end
	return targetDistance >= 400 and targetDistance <= bot:GetAttackRange() + 75
		and targetDistance <= GetUnitToUnitDistance(bot, state.target) - 200
end

local function MissionValid(bot, state, ability, enemies)
	if #enemies == 0 then return false end
	if state.kind == 'escape' then return true end
	if state.kind == 'chase' and not Burst.CanEnterCombat(bot) then return false end
	if not Valid(bot, state.target) or state.target:IsAttackImmune() or bot:IsDisarmed() then return false end
	if bot:WasRecentlyDamagedByTower(2.0) then return false end
	local danger = TowerSafety.Scan(bot)
	if danger.unseenIncoming or danger.incomingCount > 0 then return false end
	local hp = J.GetHP(bot)
	if hp < (state.kind == 'chase' and 0.65 or 0.4) then return false end
	local count = 0
	for _, enemy in ipairs(enemies) do
		if GetUnitToUnitDistance(bot, enemy) <= 1000 then count = count + 1 end
	end
	local allies = 1
	for _, ally in pairs(bot:GetNearbyHeroes(1000, false, BOT_MODE_NONE)) do
		if ally ~= bot and ally:IsAlive() and not J.IsSuspiciousIllusion(ally) then allies = allies + 1 end
	end
	if count > allies + (state.kind == 'chase' and 0 or 1) then return false end
	if state.kind == 'chase' then
		return bot:GetMana() >= ability:GetManaCost() + state.manaReserve
			and GetUnitToUnitDistance(bot, state.target) > bot:GetAttackRange() + 150
	end
	-- 贴脸威胁已经解除时不再为了放炸弹进行多余位移。
	return Nearest(bot:GetLocation(), enemies) <= 450
end

-- 正式调用者仍须保留原入口顺序和门槛：escape 在 retreat 且有敌人时；
-- kite 在非 retreat/非 policyHold、受压、最近敌人<=450、未缴械且 SafeCombat(forBuff) 时；
-- chase 在 committed/非 policyHold、爆发已激活、postBurst/canCast 时，预留可用 E/R 的蓝量。
-- Plan 只返回选向，不能单独代替这些准入，也不发单或写动作锁。
function B.Plan(bot, ability, kind, target, manaReserve)
	if bot == nil or bot ~= GetBot() or bot:IsNull() or bot:GetTeam() ~= GetTeam()
	or bot:GetUnitName() ~= 'npc_dota_hero_gyrocopter' or bot:IsIllusion() or not bot:IsAlive() then return nil end
	-- 背身追击只能在爆发激活后开始；逃生和防贴脸侧跳不受这道进攻门槛限制。
	if kind == 'chase' and not Burst.CanEnterCombat(bot) then return nil end
	if J.IsTowerEscapeActive(bot) or SkillMovement.IsActive(bot) then return nil end
	if bot:IsSilenced() or bot:IsRooted() or not ability or ability:GetLevel() == 0 or not ability:IsFullyCastable() then return nil end
	local enemies = Survey(bot)
	local near, nearest = Nearest(bot:GetLocation(), enemies)
	local state = {kind = kind, target = target, manaReserve = manaReserve or 0}
	if kind == 'kite' or not Valid(bot, target) then state.target = nearest end
	if not MissionValid(bot, state, ability, enemies) then return nil end
	local origin = bot:GetLocation()
	local distance = HopDistance(bot, ability)
	local directions = {}
	local base
	if kind == 'chase' then
		if GetUnitToUnitDistance(bot, state.target) <= bot:GetAttackRange() + 200
		or GetUnitToUnitDistance(bot, state.target) > distance + bot:GetAttackRange() + 75 then return nil end
		base = (state.target:GetExtrapolatedLocation(0.35) - origin):Normalized()
		for _, angle in ipairs({0, -15, 15, -30, 30}) do table.insert(directions, Rotate(base, angle)) end
	else
		base = (origin - nearest:GetLocation()):Normalized()
		for angle = 0, 330, 30 do table.insert(directions, Rotate(base, angle)) end
		local ancient = GetAncient(bot:GetTeam())
		if ancient ~= nil then table.insert(directions, (ancient:GetLocation() - origin):Normalized()) end
	end
	local facing = math.rad(bot:GetFacing())
	table.insert(directions, Vector(-math.cos(facing), -math.sin(facing), 0))
	local observation = TowerSafety.Observe(bot, 'tei_backstep_plan')
	local best, bestScore
	for _, direction in ipairs(directions) do
		local landing = origin + direction * distance
		if direction:Length2D() > 0.9 and SafeLanding(bot, state, landing, enemies, observation) then
			local facePoint = origin - direction * 72
			local aligned = bot:IsFacingLocation(facePoint, TURN_TOLERANCE)
			local failed = bot.THD_TeiFailedTurn
			local sameFailed = failed ~= nil and DotaTime() < failed.expires
				and direction.x * failed.direction.x + direction.y * failed.direction.y > math.cos(math.rad(15))
			if (aligned or not sameFailed)
			and TurnSurvivable(bot, enemies, ability, aligned and 0 or TURN_TIMEOUT) then
				local after = Nearest(landing, enemies)
				-- 逃生尤其偏好小角度方案，避免为稍远落点强行转近180度。
				local score = after - near + (aligned and 120 or 0) - AngleError(bot, direction) * (kind == 'escape' and 3 or 2)
				if kind ~= 'escape' then score = score - math.abs(Geometry.Distance(landing, state.target:GetExtrapolatedLocation(0.35)) - 500) end
				if kind == 'escape' then
					local ancient = GetAncient(bot:GetTeam())
					if ancient ~= nil then score = score + (Geometry.Distance(origin, ancient:GetLocation()) - Geometry.Distance(landing, ancient:GetLocation())) * 0.2 end
				end
				if bestScore == nil or score > bestScore then best, bestScore = direction, score end
			end
		end
	end
	if best == nil then return nil end
	state.direction = best
	-- 替身在施法原地约1秒后爆炸；这里只记录预测覆盖，不把延迟伤害当成必中斩杀。
	state.blastTargets = 0
	for _, enemy in ipairs(enemies) do
		if not enemy:IsMagicImmune()
		and Geometry.Distance(origin, enemy:GetExtrapolatedLocation(Special(ability, 'duration', 1) + ability:GetCastPoint())) <= Special(ability, 'radius', 350) - 40 then
			state.blastTargets = state.blastTargets + 1
		end
	end
	state.facingDegrees = math.deg(math.atan2(-best.y, -best.x)) % 360
	return state
end

local function PolicyLog(bot, policy, event, reason)
	print(string.format('[BOT][TeiWPolicy] revision=TEI-W-POLICY-R2-20261107 player=%d task=%d kind=%s event=%s reason=%s time=%.6f facing=%.2f blast_targets=%d',
		bot:GetPlayerID(),policy.task,policy.kind,event,reason,DotaTime(),policy.facingDegrees,policy.blastTargets or 0))
end

local function ObserveResult(bot)
	local policy = bot and bot.THD_TeiWPolicy
	if policy == nil then return end
	local result = Action.Result(bot)
	if result == nil or result.id ~= policy.task then return end
	-- 保留旧判断层的失败方向退避与0.8秒重试间隔，手动请求不参与战术重试。
	if result.phase == 'turn' and (result.reason == 'turn_timeout' or result.reason == 'turn_no_angle_progress'
	or result.reason == 'turn_hard_travel_limit' or result.reason == 'turn_retry_exhausted') then
		bot.THD_TeiFailedTurn = {direction=policy.direction, expires=DotaTime()+3.0}
	end
	bot.THD_TeiBackstepRetry = DotaTime()+0.8
	PolicyLog(bot,policy,'finished',result.reason)
	if bot.THD_TeiWPolicy == policy then bot.THD_TeiWPolicy = nil end
end

function B.Start(bot, ability, kind, target, manaReserve)
	if Action.IsActive(bot) then return false end
	ObserveResult(bot)
	if DotaTime() < (bot.THD_TeiBackstepRetry or -90) then return false end
	local policy=B.Plan(bot,ability,kind,target,manaReserve)
	if policy == nil then return false end
	-- 这里完成唯一一次战术确认；接收后不再因目标、血线、塔区或落点变化撤销。
	local accepted,task=Action.StartFacing(bot,policy.facingDegrees)
	if not accepted then return false end
	policy.task=task
	bot.THD_TeiWPolicy=policy
	PolicyLog(bot,policy,'plan','single_confirmation_to_r9_action')
	return true
end

function B.GetDesire(bot)
	local desire=Action.GetDesire(bot)
	ObserveResult(bot)
	return desire
end

function B.Think(bot, pump)
	-- 活动任务只推进R9原有执行与生命周期，不再做第二次战术判断。
	local owned=Action.Think(bot,pump)
	ObserveResult(bot)
	return owned
end

function B.Update(bot)
	-- 无活动任务时也保留R9对释放后普通动作的观察。
	local owned=Action.Update(bot)
	ObserveResult(bot)
	return owned
end

function B.OnEnd(bot)
	local handled=Action.OnEnd(bot)
	ObserveResult(bot)
	return handled
end

B.IsActive=Action.IsActive
B.ReleaseTask=Action.ReleaseTask

return B
