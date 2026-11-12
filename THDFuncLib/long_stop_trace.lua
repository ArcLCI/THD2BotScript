-- 长窗普通停步旁路。使用原单的预测快照，所有候选点只写日志。
local T = {}
local Illusion = require(GetScriptDirectory()..'/THDFuncLib/illusion')
local ELLEN_R, TOJIKO_R = 'ability_thdots_ellen04', 'ability_thdots_tojiko04'
local MAX_GAP, STILL_RADIUS, NATIVE_OFFSET = 0.15, 20, 96

local function Distance(a, b)
	local x, y = a.x-b.x, a.y-b.y
	return math.sqrt(x*x+y*y)
end

local function Emit(row, event, fields)
	print('[BOT][LongStop] revision=STOP-R1 '..row.key..' event='..event..' '..fields)
end

local function Observe(bot, row, now)
	local u, dt = row.unit, now-row.at
	if not bot:IsAlive() or u:IsNull() or not u:CanBeSeen() or not u:IsAlive() then
		return 'target_or_observer_unavailable'
	end
	if dt < 0 or dt > MAX_GAP then return 'observation_gap' end
	if dt == 0 then return end
	local pos, speed = u:GetLocation(), u:GetCurrentMovementSpeed()
	if Distance(pos,row.last) > math.max(48, math.max(speed,row.speed)*dt*1.75+8) then
		return 'position_discontinuity'
	end
	local displacement = Distance(pos,row.origin)
	local controlled = u:IsStunned() or u:IsRooted()
	if not row.resolved and now >= row.due then
		-- 最后一段只计至 due 的插值，不能把 due 之后的位移算入预计窗口。
		local actual = row.last+(pos-row.last)*((row.due-row.at)/dt)
		local peak = math.max(row.peak,Distance(actual,row.origin))
		local focus = row.offset>=NATIVE_OFFSET and peak<=STILL_RADIUS and not row.firstControl and not controlled
		Emit(row,'due',string.format('actual_x=%.3f actual_y=%.3f bracket=%.4f max_excursion=%.3f focus=%d hold_error=%.3f native_error=%.3f half_error=%.3f cap96_error=%.3f',
			actual.x,actual.y,dt,peak,focus and 1 or 0,Distance(actual,row.origin),
			Distance(actual,row.native),Distance(actual,row.half),Distance(actual,row.cap96)))
		row.resolved = true
	end
	if displacement > STILL_RADIUS and not row.firstMove then row.firstMove = now end
	if controlled and not row.firstControl then row.firstControl = now end
	if not row.firstMove and not row.firstControl then row.cleanThrough = now end
	row.peak = math.max(row.peak,displacement)
	row.at, row.last, row.speed = now, pos, speed
	if now >= row.untilAt then return 'complete' end
end

local function Finish(row, reason)
	Emit(row,'end',string.format('reason=%s due_resolved=%d observed_through=%.4f still_uncontrolled_through=%.4f first_move=%.4f first_control=%.4f',
		reason,row.resolved and 1 or 0,row.at,row.cleanThrough,row.firstMove or -1,row.firstControl or -1))
end

function T.Start(bot, ability, order, index, unit, p)
	if (ability ~= ELLEN_R and ability ~= TOJIKO_R) or not p or p.delay < 2 or p.model ~= 'stopped'
		or p.controlled or p.observedStopSeconds == nil then return end
	local key = string.format('pid=%d team=%d ability=%s order=%d prediction=%d at=%.4f',bot:GetPlayerID(),
		bot:GetTeam(),ability,order,index,p.at)
	local row = {key=key}
	local pending = bot.THD_LongStopPending or {}
	if #pending >= 24 then Emit(row,'excluded','reason=sample_budget'); return end
	-- 两名英雄共用此入口；敌方身份未知时保留样本，只排除疑似幻象。
	if not unit or unit:IsNull() or not unit:CanBeSeen() or not unit:IsAlive() or not unit:IsHero()
		or Illusion.IsSuspected(unit) then
		Emit(row,'excluded','reason=unavailable_or_not_real_hero'); return
	end
	local origin, native = p.origin, p.native
	local offset = Distance(native,origin)
	row.origin, row.native, row.offset = origin, native, offset
	row.half = origin+(native-origin)*0.5
	row.cap96 = offset>192 and origin+(native-origin)*(96/offset) or row.half
	row.unit, row.at, row.last, row.speed = unit, p.at, origin, unit:GetCurrentMovementSpeed()
	row.due, row.cleanThrough, row.peak = p.at+p.delay, p.at, 0
	-- 屠自古的真实搜人可能略晚。短暂保留覆盖区间，供离线用游戏侧回调时间裁定。
	row.untilAt = row.due+(ability==TOJIKO_R and 0.35 or 0)
	Emit(row,'issued',string.format('target_pid=%d target=%s delay=%.4f due=%.4f stop_seconds=%.4f native_offset=%.3f native_far=%d origin_x=%.3f origin_y=%.3f native_x=%.3f native_y=%.3f half_x=%.3f half_y=%.3f cap96_x=%.3f cap96_y=%.3f',
		unit:GetPlayerID(),unit:GetUnitName(),p.delay,row.due,p.observedStopSeconds,offset,offset>=NATIVE_OFFSET and 1 or 0,origin.x,origin.y,
		native.x,native.y,row.half.x,row.half.y,row.cap96.x,row.cap96.y))
	local reason = Observe(bot,row,GameTime())
	if reason then Finish(row,reason); return end
	pending[#pending+1] = row
	bot.THD_LongStopPending = pending
end

function T.Pump(bot, now)
	local pending = bot.THD_LongStopPending
	if pending.pumpedAt and now>=pending.pumpedAt and now-pending.pumpedAt<0.05 then return end
	pending.pumpedAt = now
	for i = #pending, 1, -1 do
		local reason = Observe(bot,pending[i],now)
		if reason then Finish(pending[i],reason); table.remove(pending,i) end
	end
	if #pending == 0 then bot.THD_LongStopPending = nil end
end

return T
