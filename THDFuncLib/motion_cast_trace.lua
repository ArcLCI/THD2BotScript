-- 只在实际 Action 返回后记录所用快照；不发单，不向游戏侧传递私有 Bot 状态。
local T = {ENABLED = true}
local states = setmetatable({}, {__mode = 'k'})
local function Token(value)
	if type(value) == 'number' then return string.format('%.4f', value) end
	return tostring(value):gsub('%s+', '_')
end
local function Emit(bot, event, fields)
	local text = '[BOT][MotionCast] revision=MOTION-CAST-R2.2 event='..event
		..' time='..Token(DotaTime())..' game_time='..Token(GameTime())
		..' pid='..bot:GetPlayerID()..' team='..bot:GetTeam()
	local keys = {}
	for key in pairs(fields) do keys[#keys+1] = key end
	table.sort(keys)
	for _, key in ipairs(keys) do text = text..' '..key..'='..Token(fields[key]) end
	print(text)
end

function T.Order(bot, ability, point, solution, branch, effectDelay, orderTiming)
	if not T.ENABLED then return end
	local now = GameTime()
	local s = states[bot]
	if not s or now < s.at then s = {sequence = 0, count = 0, dropped = 0}; states[bot] = s end
	s.at, s.sequence = now, s.sequence+1
	if s.second ~= math.floor(now) then s.second, s.count = math.floor(now), 0 end
	-- 每 Bot 每游戏秒最多两组，整组保留/丢弃；每组至多24个候选，与观察容量一致。
	if s.count >= 2 then
		s.dropped = s.dropped+1
		-- 第一次丢单即声明本秒余下的缺口，不等数秒后的下一张单才报告。
		if s.gapSecond ~= s.second then
			s.gapSecond = s.second
			Emit(bot, 'gap', {scope = 'bot_orders', ability = ability:GetName(),
				from_time = DotaTime(), until_time = DotaTime()+s.second+1-now,
				first_omitted_order = s.sequence, reason = 'order_group_budget'})
		end
		return
	end
	s.count = s.count+1
	local snapshot = solution and solution.prediction
	local samePoint = solution and solution.targetloc
		and math.abs(solution.targetloc.x-point.x) < 0.01 and math.abs(solution.targetloc.y-point.y) < 0.01
	local valid = samePoint and snapshot and now >= snapshot.at and now-snapshot.at <= 0.15
	local records = valid and snapshot.records or {}
	-- 衣玖提供紧贴 Action 的前后采样；旧调用者仅有日志入口时刻，明确标成近似。
	local returnGameTime = orderTiming and orderTiming.return_game_time or now
	local returnTime = orderTiming and orderTiming.return_time or DotaTime()
	Emit(bot, 'order', {order = s.sequence, ability = ability:GetName(), branch = branch,
		cast_x = point.x, cast_y = point.y, selection_delay = valid and snapshot.delay,
		cast_point_source = 'action_location',
		order_start_game_time = orderTiming and orderTiming.start_game_time or nil,
		order_start_time = orderTiming and orderTiming.start_time or nil,
		order_return_game_time = returnGameTime, order_return_time = returnTime,
		order_timing_source = orderTiming and 'around_action_call' or 'trace_entry_after_action',
		snapshot_game_time = valid and snapshot.at, predicted_acquire_game_time = valid and snapshot.at+snapshot.delay,
		effect_delay = effectDelay, prediction_age = valid and returnGameTime-snapshot.at,
		tag = valid and snapshot.tag, radius = valid and snapshot.radius, count = solution and solution.count,
		candidates = #records, logged_candidates = math.min(24, #records), dropped_orders = s.dropped,
		link = valid and 'exact_selected_snapshot' or 'missing_or_stale_snapshot',
		evidence = 'action_call_returned_not_cast_or_hit'})
	s.dropped = 0
	for i = 1, math.min(24, #records) do
		local record = records[i]
		local p, unit = record.prediction, record.unit
		local dx, dy = p.point.x-point.x, p.point.y-point.y
		Emit(bot, 'prediction', {order = s.sequence, prediction = i, ability = ability:GetName(),
			target_pid = unit:GetPlayerID(), target = unit:GetUnitName(), target_ref = tostring(unit),
			at = p.at, due = p.at+p.delay, delay = p.delay, model = p.model,
			recent_weight = p.recentWeight, samples = p.samples, span = p.span, history_span = p.historySpan,
			native_weight = p.nativeWeight, hold_weight = p.holdWeight,
			origin_x = p.origin.x, origin_y = p.origin.y, predicted_x = p.point.x, predicted_y = p.point.y,
			native_x = p.native.x, native_y = p.native.y, error_radius = p.errorRadius,
			inside = dx*dx+dy*dy <= snapshot.radius*snapshot.radius,
			evidence = 'selected_snapshot_not_hit'})
	end
end
return T
