-- 只在实际 Action 返回后记录所用快照；不发单，不向游戏侧传递私有 Bot 状态。
local T = {ENABLED = true}
local Motion = require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local LongStop = require(GetScriptDirectory()..'/THDFuncLib/long_stop_trace')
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

local function HasStudyBudget(bot)
	local s=states[bot]
	return T.ENABLED and (not s or s.second~=math.floor(GameTime()) or s.count<2)
end

-- 只在衣玖已经决定发单的帧计算两档旁路预测；100ms直接用原快照，绝不重选落点。
function T.IkuLeads(bot, solution)
	local snap = solution and solution.prediction
	if not HasStudyBudget(bot) or not snap or snap.at ~= GameTime() or math.abs(snap.delay-0.100)>0.0001 then return end
	local bands = {}
	for i=1,math.min(24,#snap.records) do
		local rec=snap.records[i]
		if rec.prediction.at==snap.at then
			local a,b=Motion.Peek(bot,rec.unit,0.133),Motion.Peek(bot,rec.unit,0.167)
			if a and b and a.at==snap.at and b.at==snap.at then bands[i]={a,b} end
		end
	end
	return bands
end

-- 单目标/残影诱导分支保留原发单点，只观察同帧预测，不能标成采用了 R2 选点。
function T.DelayedSnapshot(bot, ability, point, input, kind)
	if not HasStudyBudget(bot) or not input then return nil end
	if kind=='aoe' then return input end
	local delay=ability:GetCastPoint()+ability:GetSpecialValueFloat('delay')
	local p=Motion.Peek(bot,input,delay)
	if not p then return nil end
	return {targetloc=point, prediction={at=p.at,delay=delay,radius=ability:GetSpecialValueFloat('radius'),
		kind=kind,records={{unit=input,prediction=p}}}}
end

function T.Order(bot, ability, point, solution, branch, effectDelay, orderTiming, bands)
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
				from_time = DotaTime(), until_time = DotaTime()+s.second+1-now, all_abilities = true,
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
		link = valid and (snapshot.kind and 'same_tick_shadow_snapshot' or 'exact_selected_snapshot') or 'missing_or_stale_snapshot',
		study = (branch=='ikuEx' or branch=='tojiko02' or branch=='tojiko04') and 'LEAD-R1' or nil,
		policy_point = valid and (snapshot.kind or 'aoe') or nil,
		evidence = 'action_call_returned_not_cast_or_hit'})
	s.dropped = 0
	for i = 1, math.min(24, #records) do
		local record = records[i]
		local p, unit = record.prediction, record.unit
		local pair = bands and bands[i]
		local a,b = pair and pair[1],pair and pair[2]
		local dx, dy = p.point.x-point.x, p.point.y-point.y
		Emit(bot, 'prediction', {order = s.sequence, prediction = i, ability = ability:GetName(),
			target_pid = unit:GetPlayerID(), target = unit:GetUnitName(), target_ref = tostring(unit),
			at = p.at, due = p.at+p.delay, delay = p.delay, model = p.model,
			recent_weight = p.recentWeight, samples = p.samples, span = p.span, history_span = p.historySpan,
			native_weight = p.nativeWeight, hold_weight = p.holdWeight,
			origin_x = p.origin.x, origin_y = p.origin.y, predicted_x = p.point.x, predicted_y = p.point.y,
			native_x = p.native.x, native_y = p.native.y, error_radius = p.errorRadius,
			r133_x=a and a.point.x, r133_y=a and a.point.y, n133_x=a and a.native.x, n133_y=a and a.native.y,
			r167_x=b and b.point.x, r167_y=b and b.point.y, n167_x=b and b.native.x, n167_y=b and b.native.y,
			inside = dx*dx+dy*dy <= snapshot.radius*snapshot.radius,
			evidence = snapshot.kind and 'shadow_reference_not_issued_point' or 'selected_snapshot_not_hit'})
		if branch=='tojiko04' and snapshot.kind~='residual_setup' then
			LongStop.Start(bot,ability:GetName(),s.sequence,i,unit,p)
		end
	end
end
return T
