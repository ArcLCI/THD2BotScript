-- 只根据 Bot 可见位置预测；不发单、不清队列、不读取游戏侧路径或隐藏终点。
local M = { ENABLED = true, TRACE_ENABLED = true, REVISION = 'MOTION-PREDICTION-R2.1' }
local LongStop = require(GetScriptDirectory()..'/THDFuncLib/long_stop_trace')
local SAMPLE_INTERVAL, SHORT_WINDOW, MEDIUM_WINDOW = 0.05, 0.12, 0.45
local MAX_GAP, MAX_SAMPLES, MAX_TARGETS, TARGET_TTL = 0.35, 12, 24, 2
local STOP_SPEED, TRACE_INTERVAL, TRACE_MAX_DELAY, TRACE_MAX_GAP = 20, 2, 3, 0.15

local function Copy(p) return Vector(p.x, p.y, p.z) end
local function Length(v) return math.sqrt(v.x*v.x + v.y*v.y) end
local function Distance(a, b) return Length(a-b) end
local function Velocity(a, b, dt) return Vector((a.x-b.x)/dt, (a.y-b.y)/dt, 0) end
local function Dot(a, b) return (a.x*b.x + a.y*b.y) / math.max(0.001, Length(a)*Length(b)) end
local function Visible(unit)
	return unit ~= nil and not unit:IsNull() and unit:CanBeSeen() and unit:IsAlive()
end

local function State(bot)
	-- 不在模块加载时缓存 GetBot；同一 Bot 的多个入口共用记录，双方/其他 Bot 不串用。
	if bot == nil or bot ~= GetBot() or bot:IsNull() or not bot:IsHero() or bot:IsIllusion() then return nil end
	local now = GameTime()
	local s = bot.THD_MovementPrediction
	if not s or s.revision ~= M.REVISION or now < s.at then
		local hero = bot:GetUnitName()
		s = {revision = M.REVISION, at = now, pumpAt = -100, nextTrace = -100,
			traceStopAge = hero == 'npc_dota_hero_arc_warden' or hero == 'npc_dota_hero_disruptor',
			records = {}, sequence = 0, dropped = 0}
		bot.THD_MovementPrediction = s
	end
	s.at = now
	return s, now
end

local function Token(value)
	if type(value) == 'number' then return string.format('%.3f', value) end
	return tostring(value):gsub('%s+', '_')
end

local function Emit(bot, s, event, fields)
	if not M.TRACE_ENABLED then return false end
	local second = math.floor(GameTime())
	if s.logSecond ~= second then s.logSecond, s.logCount = second, 0 end
	if s.logCount >= 2 then s.dropped = s.dropped + 1; return false end
	s.logCount = s.logCount + 1
	local text = '[BOT][MotionPrediction] revision='..M.REVISION..' event='..event
		..' time='..Token(DotaTime())..' game_time='..Token(GameTime())
		..' pid='..bot:GetPlayerID()..' team='..bot:GetTeam()..' dropped='..s.dropped
	local keys = {}
	for key in pairs(fields) do keys[#keys+1] = key end
	table.sort(keys)
	for _, key in ipairs(keys) do text = text..' '..key..'='..Token(fields[key]) end
	s.dropped = 0
	return pcall(print, text) -- 日志输出失败不改变预测结果。
end

local function DropComparison(bot, s, entry, reason)
	local pending = entry.pending
	if not pending then return end
	entry.pending = nil
	Emit(bot, s, 'unresolved', {sequence = pending.sequence, tag = pending.tag,
		reason = reason, due = pending.due, evidence = 'no_position_error_sample'})
end

local function ResolveComparison(bot, s, entry, previous, current, continuous)
	local pending = entry.pending
	if not pending or current.at < pending.due then return end
	if not continuous or not previous or previous.at > pending.due
		or current.at-previous.at > TRACE_MAX_GAP then
		DropComparison(bot, s, entry, 'sample_gap_or_discontinuity')
		return
	end
	entry.pending = nil
	-- 只用截止时刻两侧连续可见的样本插值；迟到样本不能冒充精确时刻真值。
	local dt = current.at-previous.at
	local fraction = dt > 0 and (pending.due-previous.at)/dt or 0
	local actual = previous.point + (current.point-previous.point)*fraction
	Emit(bot, s, 'resolved', {sequence = pending.sequence, tag = pending.tag, due = pending.due,
		bracket = dt, lateness = current.at-pending.due, actual_x = actual.x, actual_y = actual.y,
		error = Distance(actual, pending.point), native_error = Distance(actual, pending.native),
		evidence = 'visible_interpolated_position_not_hit'})
end

local function Observe(bot, s, entry, now)
	if not Visible(entry.unit) then
		DropComparison(bot, s, entry, 'target_unseen_dead_or_invalid')
		entry.history, entry.current, entry.velocity = {}, nil, nil
		entry.stopSince = nil
		entry.reset = 'reacquired_hold'
		entry.transition, entry.change = nil, 0
		return false
	end
	if entry.current and entry.current.at == now then return true end
	local current = {at = now, point = Copy(entry.unit:GetLocation())}
	local previous = entry.current
	local speed = math.max(0, entry.unit:GetCurrentMovementSpeed())
	local gap = previous and now-previous.at or 0
	local continuous = previous ~= nil and gap <= MAX_GAP
	local reset
	if previous and gap > MAX_GAP then
		reset = 'gap_hold'
	elseif previous and Distance(current.point, previous.point) > math.max(48, math.max(speed, entry.speed or 0)*gap*1.75+8) then
		reset = 'jump_hold'
		continuous = false
	end
	ResolveComparison(bot, s, entry, previous, current, continuous)
	entry.current, entry.speed = current, speed
	entry.controlled = entry.unit:IsStunned() or entry.unit:IsRooted()
	-- 诊断独立计时：只累计相邻可见、未受控的低速帧，不受估速历史裁剪影响。
	if entry.traceStopAge then
		if entry.controlled or not bot:IsAlive() then
			entry.stopSince = nil
		elseif not entry.stopSince or not continuous or gap > TRACE_MAX_GAP
			or Distance(current.point, previous.point) > STOP_SPEED*gap then
			entry.stopSince = now
		end
	end
	if reset then
		entry.history, entry.velocity, entry.reset = {}, nil, reset
		entry.transition, entry.change = nil, 0
	end
	local history = entry.history
	local last = history[#history]
	if last and now-last.at < SAMPLE_INTERVAL then return true end
	if last then
		local velocity = Velocity(current.point, last.point, now-last.at)
		local moving = Length(velocity)
		local prior = entry.velocity
		local priorSpeed = prior and Length(prior) or moving
		local transition
		if moving <= STOP_SPEED and priorSpeed > STOP_SPEED then transition = 'stopped'
		elseif moving > STOP_SPEED and priorSpeed <= STOP_SPEED then transition = 'starting'
		elseif prior and moving > STOP_SPEED and priorSpeed > STOP_SPEED and Dot(velocity, prior) < 0.5 then
			transition = 'turning'
		elseif math.abs(moving-priorSpeed) > math.max(80, priorSpeed*0.6) then transition = 'speed_change' end
		if transition then
			-- 起停/明显转向后从刚发生变化的这一段重新估速，不让旧方向继续拖拽。
			history = {last}
			entry.history, entry.transition, entry.transitionAt = history, transition, now
			entry.change = prior and Length(velocity-prior) or 0
		end
		entry.velocity = velocity
	end
	history[#history+1] = current
	while #history > MAX_SAMPLES or (#history > 2 and now-history[1].at > 0.65) do table.remove(history, 1) end
	return true
end

local function FindEntry(s, unit)
	for _, entry in ipairs(s.records) do if entry.unit == unit then return entry end end
end

local function Register(bot, s, unit, now)
	local entry = FindEntry(s, unit)
	if not entry then
		if #s.records >= MAX_TARGETS then
			local oldest = 1
			for i = 2, #s.records do if s.records[i].touched < s.records[oldest].touched then oldest = i end end
			-- 同一批大量幻象不能循环挤掉刚采到的历史；容量外继续用原生预测。
			if now-s.records[oldest].touched < MAX_GAP then return nil end
			DropComparison(bot, s, s.records[oldest], 'target_capacity')
			table.remove(s.records, oldest)
		end
		entry = {unit = unit, history = {}, reset = 'cold_native', traceStopAge = s.traceStopAge}
		s.records[#s.records+1] = entry
	end
	entry.touched = now
	entry.expires = math.max(entry.expires or 0, now+TARGET_TTL)
	return entry
end

local function WindowVelocity(entry, window)
	local current, history = entry.current, entry.history
	local prior
	for i = #history, 1, -1 do
		if current.at-history[i].at >= SAMPLE_INTERVAL then
			prior = history[i]
			if current.at-prior.at >= window then break end
		end
	end
	if not prior then return nil end
	return Velocity(current.point, prior.point, current.at-prior.at), current.at-prior.at
end

function M.Pump(bot)
	if not M.ENABLED then return end
	local s, now = State(bot)
	if not s or now-s.pumpAt < SAMPLE_INTERVAL then return end
	s.pumpAt = now
	if bot.THD_LongStopPending then LongStop.Pump(bot, now) end
	-- 只更新已被查询的有限目标；沿用现有回调，不调用 GetUnitList 或另建定时器。
	for i = #s.records, 1, -1 do
		local entry = s.records[i]
		if now > entry.expires then
			DropComparison(bot, s, entry, 'observation_expired')
			table.remove(s.records, i)
		else
			Observe(bot, s, entry, now)
		end
	end
end

local function ProjectPrediction(entry, unit, now, delay)
	local current = entry.current
	local result = {point = Copy(current.point), origin = Copy(current.point), at = now, delay = delay,
		samples = #entry.history, span = 0, model = 'current', errorRadius = 0, controlled = entry.controlled}
	result.native = delay > 0 and unit:GetExtrapolatedLocation(delay) or Copy(current.point)
	result.recentWeight, result.nativeWeight, result.holdWeight = 0, 0, 1
	if delay == 0 then return result end
	local short, span = WindowVelocity(entry, SHORT_WINDOW)
	if not short then
		result.model = entry.reset
		if entry.reset == 'cold_native' then
			result.point, result.nativeWeight, result.holdWeight = result.native, 1, 0
		end
		-- 重新可见/跳变后的原生趋势可能已失真，先保留当前位置等待新运动段。
		result.errorRadius = 12+entry.speed*delay*0.5
		return result
	end
	local medium = WindowVelocity(entry, MEDIUM_WINDOW)
	local recent = entry.velocity or short
	local velocity, model = short, 'linear'
	if Length(recent) <= STOP_SPEED then
		velocity = Vector(0, 0, 0)
		model = entry.controlled and 'controlled_still' or 'stopped'
	elseif entry.transition and now-entry.transitionAt < 0.2 then
		velocity, model = recent, entry.transition
	elseif medium and Dot(short, medium) > 0.9
		and math.abs(Length(short)-Length(medium)) < math.max(30, Length(short)*0.25) then
		velocity = short*0.75 + medium*0.25
	end
	if entry.controlled and Length(velocity) > STOP_SPEED then model = 'controlled_moving' end
	-- 眩晕/禁足布尔值不提供剩余时间，也不能排除击退；不据此强行冻结移动目标。
	local disagreement = medium and Length(short-medium) or 0
	local change = entry.transition and now-entry.transitionAt < 0.2 and (entry.change or 0)*0.25 or 0
	local recentPoint = current.point + velocity*delay
	local historySpan = now-entry.history[1].at
	-- R1 的短运动段远距离外推误差较大：移动时以原生为主，样本少/预测远时继续降权。
	local recentWeight = 0.5*math.min(1, historySpan/0.24)*math.min(1, 0.25/delay)
	if entry.transition and now-entry.transitionAt < 0.2 then recentWeight = recentWeight*0.5 end
	-- 已观察到的停步仍纠正原生残余惯性，不把控制布尔值当作整个预测期的保证。
	if model == 'stopped' or model == 'controlled_still' then recentWeight = 1 end
	result.point = result.native*(1-recentWeight) + recentPoint*recentWeight
	result.recentWeight, result.historySpan = recentWeight, historySpan
	result.nativeWeight, result.holdWeight = 1-recentWeight, 0
	result.model, result.span, result.velocity = model, span, velocity
	if delay >= 2 and model == 'stopped' and entry.stopSince then
		result.observedStopSeconds = now-entry.stopSince
	end
	-- 这是初始几何余量估计，不是置信区间或命中概率；不作为全局禁用施法的门槛。
	result.errorRadius = 8+(disagreement+change)*delay+entry.speed*delay*delay*0.25
	if model == 'stopped' or model == 'controlled_still' then
		result.errorRadius = result.errorRadius+entry.speed*delay*0.25
	end
	return result
end

function M.Predict(bot, unit, delay)
	if not Visible(unit) then
		local state = bot and bot.THD_MovementPrediction
		local entry = state and state.traceStopAge and FindEntry(state,unit)
		if entry then entry.stopSince = nil end
		return nil
	end
	delay = math.max(0, delay or 0)
	local s, now = State(bot)
	if not M.ENABLED or not s then
		local native = delay > 0 and unit:GetExtrapolatedLocation(delay) or unit:GetLocation()
		return {point = native, native = native, origin = Copy(unit:GetLocation()),
			recentWeight = 0, nativeWeight = 1, holdWeight = 0,
			errorRadius = 0, model = 'native_disabled', at = GameTime(), delay = delay}
	end
	local entry = Register(bot, s, unit, now)
	if not entry then
		local native = delay > 0 and unit:GetExtrapolatedLocation(delay) or unit:GetLocation()
		return {point = native, native = native, origin = Copy(unit:GetLocation()),
			recentWeight = 0, nativeWeight = 1, holdWeight = 0,
			errorRadius = delay > 0 and 12+unit:GetCurrentMovementSpeed()*delay*0.5 or 0,
			model = 'capacity_native', at = now, delay = delay}
	end
	if not Observe(bot, s, entry, now) then return nil end
	return ProjectPrediction(entry, unit, now, delay)
end

-- 旁路复用同一投影公式。观察不同帧时只更新局部副本，不注册/续期、不消费 pending。
function M.Peek(bot, unit, delay)
	if not M.ENABLED or not Visible(unit) then return nil end
	local now, state = GameTime(), bot.THD_MovementPrediction
	local e = state and state.revision == M.REVISION and now >= state.at and FindEntry(state, unit) or nil
	if not e or not e.current or e.current.at ~= now then
		local temp = {unit = unit, reset = 'cold_native', history = {}}
		if e then
			for _, k in ipairs({'current','velocity','speed','reset','transition','transitionAt','change','traceStopAge','stopSince'}) do temp[k]=e[k] end
			for i, v in ipairs(e.history) do temp.history[i]=v end
		end
		if not Observe(bot, nil, temp, now) then return nil end
		e = temp
	end
	return ProjectPrediction(e, unit, now, delay)
end

function M.Compare(bot, unit, prediction, context)
	if not M.ENABLED or not M.TRACE_ENABLED or not prediction or prediction.delay <= 0
		or prediction.delay > TRACE_MAX_DELAY then return end
	local s, now = State(bot)
	if not s or now < s.nextTrace or now ~= prediction.at or not Visible(unit) then return end
	local entry = FindEntry(s, unit)
	if not entry or entry.pending then return end
	local native = prediction.native
	s.sequence = s.sequence+1
	s.nextTrace = now+TRACE_INTERVAL
	local pending = {sequence = s.sequence, tag = context.tag, due = now+prediction.delay,
		point = Copy(prediction.point), native = Copy(native)}
	if Emit(bot, s, 'forecast', {sequence = pending.sequence, tag = context.tag,
		target_pid = unit:GetPlayerID(), target = unit:GetUnitName(), delay = prediction.delay, due = pending.due,
		model = prediction.model, samples = prediction.samples, span = prediction.span,
		recent_weight = prediction.recentWeight, history_span = prediction.historySpan,
		native_weight = prediction.nativeWeight, hold_weight = prediction.holdWeight,
		error_radius = prediction.errorRadius, stability = unit:GetMovementDirectionStability(),
		controlled = prediction.controlled, origin_x = prediction.origin.x, origin_y = prediction.origin.y,
		predicted_x = pending.point.x, predicted_y = pending.point.y, native_x = native.x, native_y = native.y,
		count = context.count, margin_count = context.marginCount, radius = context.radius,
		shape = context.shape or 'circle', center_x = context.center.x, center_y = context.center.y,
		evidence = 'candidate_forecast_not_order'}) then
		entry.pending = pending
		entry.expires = math.max(entry.expires, pending.due+TRACE_MAX_GAP)
	end
end

return M
