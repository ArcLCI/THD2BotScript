local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Tasks = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Geometry = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local ControlTrace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local A = {}

local RUN = 'TEI-TURN-W-R9-20261107'
local ABILITY = 'ability_thdots_tei02'
local MOTION = 'modifier_ability_thdots_tei02_back'
local ACQUIRE_TIMEOUT, TURN_TIMEOUT, TURN_TOLERANCE = 0.65, 0.65, 8
-- 引导点只用于转向；实际移动仍受72短步、160累计预算约束。
local SOFT_TRAVEL, MAX_TRAVEL = 72, 160
local NO_PROGRESS_TIMEOUT, MAX_GAP = 0.35, 0.25
local EMPTY_CAST_GRACE, BACKSTEP_DURATION, STABLE_TIME = 0.10, 0.20, 0.05

local function IsSelf(bot)
	return bot ~= nil and bot == GetBot() and not bot:IsNull() and bot:GetTeam() == GetTeam()
		and bot:GetUnitName() == 'npc_dota_hero_gyrocopter' and not bot:IsIllusion()
end

local function ActorKey(bot)
	-- mode_task 会复制 table；跨快照只传标量，本体检查仍由 IsSelf 负责。
	return tostring(bot:GetTeam())..':'..tostring(bot:GetPlayerID())..':'..bot:GetUnitName()
end

local function AngleError(bot, state)
	return math.abs((bot:GetFacing() - state.facing + 180) % 360 - 180)
end

local function Matches(task, state)
	local snapshot = task and task.snapshot
	return task ~= nil and task.kind == 'tei' and snapshot ~= nil
		and snapshot.teiTask == state.id and snapshot.teiActor == state.actor
end

local function OwnsMode(bot, state)
	local mode = bot.THD_ModeTasks and bot.THD_ModeTasks.evasive_maneuvers
	return bot:GetActiveMode() == BOT_MODE_EVASIVE_MANEUVERS and mode ~= nil and Matches(mode.active, state)
end

local function ReleaseMode(bot, state, reason)
	local mode = bot.THD_ModeTasks and bot.THD_ModeTasks.evasive_maneuvers
	if mode == nil then return false end
	local active, candidate = mode.active, mode.candidate
	if Matches(active, state) or (active == nil and Matches(candidate, state)) then
		Tasks.Release(bot, 'evasive_maneuvers', reason)
		-- 旧任务结束不能清掉已经报价的其他 provider。
		if candidate ~= nil and not Matches(candidate, state) then mode.candidate = candidate end
		return true
	elseif Matches(candidate, state) then
		Tasks.Offer(bot, 'evasive_maneuvers', 0, nil)
		return true
	end
	return false
end

function A.ReleaseTask(bot, task)
	if not IsSelf(bot) or task == nil or task.snapshot == nil then return false end
	local snapshot = task.snapshot
	if snapshot.teiTask == nil or snapshot.teiActor == nil then return false end
	return ReleaseMode(bot, {id=snapshot.teiTask, actor=snapshot.teiActor}, 'tei_action_expired')
end

local function Log(bot, state, event, reason)
	local origin, location = state.castOrigin or bot:GetLocation(), bot:GetLocation()
	local dx, dy = location.x-origin.x, location.y-origin.y
	print(string.format('[BOT][TeiTurnW] run=%s player=%d actor=%s task=%d event=%s reason=%s phase=%s time=%.6f target_facing=%.2f facing=%.2f angle_error=%.2f turn_travel=%.2f moves=%d elapsed=%.6f cast_at=%.6f activated_at=%.6f hop_dx=%.2f hop_dy=%.2f hop_along=%.2f hop_lateral=%.2f action=%s mode=%s queued=%d pump=%s max_gap=%.3f own_until_cleared=%s mode_released=%s guide_distance=%.2f guide_x=%.2f guide_y=%.2f',
		RUN, bot:GetPlayerID(), state.actor, state.id, event, reason, state.phase, DotaTime(), state.facing,
		bot:GetFacing(), AngleError(bot,state), state.turnTravel or 0, state.moveCount, DotaTime()-state.plannedAt,
		state.castAt or -1, state.activatedAt or -1, dx, dy, dx*state.direction.x+dy*state.direction.y,
		dx*state.direction.y-dy*state.direction.x, tostring(bot:GetCurrentActionType()), tostring(bot:GetActiveMode()),
		bot:NumQueuedActions(), state.pump or 'none', state.maxGap or 0,
		tostring(state.ownUntilCleared), tostring(state.modeReleased), state.guideDistance or 0,
		state.guidePoint and state.guidePoint.x or 0, state.guidePoint and state.guidePoint.y or 0))
end

local function StopGuide(bot, state)
	-- 只能停自己仍持有的短移动，不清其他动作、队列或真实施法。
	if state.moveIntent == nil or bot.THD_ActionIntent ~= state.moveIntent or not OwnsMode(bot,state)
	or not bot:IsAlive() or bot:NumQueuedActions() > 0 or Actions.Protected(bot,'tei_turn',true)
	or bot:IsCastingAbility() or bot:IsUsingAbility() or bot:IsChanneling() or bot:HasModifier(MOTION) then return false end
	local action = bot:GetCurrentActionType()
	if action ~= BOT_ACTION_TYPE_MOVE_TO_DIRECTLY and action ~= BOT_ACTION_TYPE_IDLE and action ~= BOT_ACTION_TYPE_NONE then return false end
	bot:Action_ClearActions(true)
	Actions.Forget(bot)
	state.moveIntent, state.stoppedAt = nil, DotaTime()
	return true
end

local function Finish(bot, state, reason, stopGuide)
	if stopGuide then StopGuide(bot,state) end
	if bot.THD_TeiBackstep == state then bot.THD_TeiBackstep = nil end
	if bot.THD_TeiBackstepPending == state then bot.THD_TeiBackstepPending = nil end
	state.ownUntilCleared = state.actionUntil ~= nil and bot.THD_TeiActionUntil == state.actionUntil
	if state.ownUntilCleared then bot.THD_TeiActionUntil = nil end
	state.modeReleased = ReleaseMode(bot,state,'tei_'..reason)
	state.releasedAt, state.reason = DotaTime(), reason
	Log(bot,state,'released',reason)
	-- 保存最后一次结果，不把发单、冷却或计时转换成“动作成功”。
	bot.THD_TeiTurnWResult = state
	if state.acquiredAt ~= nil then bot.THD_TeiTurnWReleased = state end
	return false
end

local function State(bot)
	if not IsSelf(bot) then return nil end
	local state = bot.THD_TeiBackstep or bot.THD_TeiBackstepPending
	if state == nil or state.actor ~= ActorKey(bot) then return nil end
	if not bot:IsAlive() then Finish(bot,state,'dead',false); return nil end
	if state.phase ~= 'cast' and DotaTime() > state.expires then
		Finish(bot,state,state.phase == 'await_mode' and 'acquire_timeout' or 'turn_timeout',true)
		return nil
	end
	return state
end

local function Disabled(bot, ability)
	return ability == nil or ability:GetLevel() == 0 or not ability:IsFullyCastable()
		or bot:IsRooted() or bot:IsSilenced() or bot:IsStunned() or bot:IsHexed() or bot:IsNightmared()
end

function A.StartFacing(bot, facingDegrees)
	if not IsSelf(bot) or not bot:IsAlive() then return false,'not_alive_self' end
	if type(facingDegrees) ~= 'number' or facingDegrees ~= facingDegrees or math.abs(facingDegrees) == math.huge then
		return false,'invalid_facing'
	end
	if State(bot) ~= nil then return false,'busy' end
	if Disabled(bot,bot:GetAbilityByName(ABILITY)) then return false,'ability_unavailable_or_disabled' end
	if Actions.Protected(bot,'tei_turn') or bot:NumQueuedActions() > 0 then return false,'other_action_protected' end
	local facing = facingDegrees % 360
	local radians = math.rad(facing)
	bot.THD_TeiBackstepSequence = (bot.THD_TeiBackstepSequence or 0) + 1
	local state = {id=bot.THD_TeiBackstepSequence, actor=ActorKey(bot), facing=facing,
		direction=Vector(-math.cos(radians),-math.sin(radians),0), phase='await_mode',
		plannedAt=DotaTime(), expires=DotaTime()+ACQUIRE_TIMEOUT, moveCount=0, turnTravel=0}
	-- 请求不持动作锁，也不发移动；必须经过真实 Offer/Commit/Think 才取得控制。
	bot.THD_TeiBackstepPending = state
	Log(bot,state,'requested','fixed_absolute_facing')
	return true,state.id
end

function A.IsActive(bot) return State(bot) ~= nil end
function A.Result(bot) return IsSelf(bot) and bot.THD_TeiTurnWResult or nil end

function A.Cancel(bot)
	local state = State(bot)
	if state == nil then return false,'no_request' end
	-- 已发 W 的生命周期由同一执行器收尾；取消请求不能截断前摇或后跳。
	if state.phase == 'cast' then return false,'cast_lifecycle' end
	Finish(bot,state,'manual_cancel',true)
	return true,'cancelled'
end

function A.GetDesire(bot)
	local state = State(bot)
	if state == nil then return BOT_MODE_DESIRE_NONE end
	if state.phase == 'await_mode' and (Disabled(bot,bot:GetAbilityByName(ABILITY))
	or Actions.Protected(bot,'tei_turn') or bot:NumQueuedActions() > 0) then
		Finish(bot,state,'candidate_invalid_or_protected',false)
		return BOT_MODE_DESIRE_NONE
	end
	return BOT_MODE_DESIRE_ABSOLUTE + 0.01
end

local function ObserveCast(bot, state, ability, now)
	local motion, phase, channel = bot:HasModifier(MOTION), ability:IsInAbilityPhase(), ability:IsChanneling()
	if (phase or channel) and state.phaseAt == nil then
		state.phaseAt = now; Log(bot,state,'phase','ability_phase_observed')
	end
	if phase or channel then state.lastPhaseAt = now end
	if motion and state.motionSeenAt == nil then
		state.motionSeenAt = now; Log(bot,state,'motion','self_modifier_observed')
	end
	if state.activatedAt == nil and (motion or ability:GetCooldownTimeRemaining() > state.castCooldown + 0.01) then
		state.activatedAt = now; Log(bot,state,'activated',motion and 'self_modifier' or 'cooldown_changed')
	end
	-- 真实前摇/引导/后跳不受预算强行截断；同步保持共享动作锁的有效期限。
	if motion or phase or channel then state.expires = math.max(state.expires,now+MAX_GAP); return true end
	if state.motionSeenAt ~= nil then return Finish(bot,state,'motion_end_observed',false) end
	if state.activatedAt ~= nil then
		local location = bot:GetLocation()
		local dt = state.castPositionAt and now-state.castPositionAt or 0
		if dt > 0 and dt <= MAX_GAP and Geometry.Distance(location,state.castPosition) <= 0.25 then
			state.stableAt = state.stableAt or state.castPositionAt
		else state.stableAt = nil end
		state.castPosition, state.castPositionAt = Vector(location.x,location.y,location.z), now
		local anchor = math.max(state.activatedAt,state.lastPhaseAt or state.activatedAt)
		-- 隐藏后跳状态缺测时，保留两次位置稳定观察，覆盖末帧落点清理。
		if now >= anchor+BACKSTEP_DURATION and state.stableAt ~= nil and now-state.stableAt >= STABLE_TIME then
			return Finish(bot,state,'motion_end_inferred',false)
		end
	elseif bot:IsRooted() or bot:IsSilenced() or bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() then
		return Finish(bot,state,'cast_disabled_before_activation',false)
	else
		local active, action = bot:GetCurrentActiveAbility(), bot:GetCurrentActionType()
		if (bot:IsUsingAbility() or bot:IsCastingAbility() or bot:IsChanneling()) and active ~= ability then
			return Finish(bot,state,'other_action_started',false)
		end
		local quiet = action == BOT_ACTION_TYPE_IDLE or action == BOT_ACTION_TYPE_NONE
		-- 至少跨两个有效回调的空队列/空闲观察，才能结束没有启动证据的 W。
		if now > state.castAt and quiet and bot:NumQueuedActions() == 0
		and not bot:IsUsingAbility() and not bot:IsCastingAbility() and not bot:IsChanneling() then
			if state.emptyAt == nil or now-state.emptyLastAt > MAX_GAP then state.emptyAt = now end
			state.emptyLastAt = now
			if now > state.emptyAt and now-state.emptyAt >= EMPTY_CAST_GRACE then
				return Finish(bot,state,state.phaseAt and 'cast_interrupted' or 'cast_not_started',false)
			end
		else state.emptyAt, state.emptyLastAt = nil,nil end
	end
	if now > state.expires then return Finish(bot,state,'cast_timeout',false) end
	return true
end

function A.Think(bot, pump)
	local state = State(bot)
	if state == nil then return false end
	local ability, now = bot:GetAbilityByName(ABILITY), DotaTime()
	if ability == nil then return Finish(bot,state,'missing_ability',false) end
	if state.phase ~= 'cast' and not OwnsMode(bot,state) then
		if state.phase == 'turn' then Finish(bot,state,'mode_lost',false) end
		return false
	end
	-- 英雄回调和模式回调只推进这一个执行器，同一 DotaTime 不重复发单。
	if state.lastThinkAt == now then return true end
	state.maxGap = math.max(state.maxGap or 0,state.lastThinkAt and now-state.lastThinkAt or 0)
	state.lastThinkAt, state.pump = now,pump or 'mode'
	if state.phase == 'cast' then return ObserveCast(bot,state,ability,now) end
	if Disabled(bot,ability) then return Finish(bot,state,'disabled',true) end
	if Actions.Protected(bot,'tei_turn',true) or bot:NumQueuedActions() > 0
	or bot:IsUsingAbility() or bot:IsCastingAbility() or bot:IsChanneling() then
		return Finish(bot,state,'other_action_started',false)
	end
	local origin, error = bot:GetLocation(), AngleError(bot,state)
	if state.acquiredAt == nil then
		state.acquiredAt, state.turnStartedAt, state.progressAt = now,now,now
		state.bestError, state.expires = error,now+TURN_TIMEOUT
		state.lastLocation, state.locationAt = Vector(origin.x,origin.y,origin.z),now
		bot.THD_TeiBackstepPending, bot.THD_TeiBackstep = nil,state
		state.phase = 'turn'
		Log(bot,state,'acquired','scalar_snapshot_matched')
		if error <= TURN_TOLERANCE then
			-- 原生模式的残余转向可能穿过容差；已接管且空闲时先停，再跨帧确认。
			local action=bot:GetCurrentActionType()
			if action~=BOT_ACTION_TYPE_IDLE and action~=BOT_ACTION_TYPE_NONE then
				return Finish(bot,state,'entry_action_changed',false)
			end
			bot:Action_ClearActions(true)
			Actions.Forget(bot)
			state.stoppedAt,state.settleFacing=now,bot:GetFacing()
			Log(bot,state,'entry_stopped','aligned_mode_entry')
			return true
		end
	else
		local action = bot:GetCurrentActionType()
		local quiet = action == BOT_ACTION_TYPE_IDLE or action == BOT_ACTION_TYPE_NONE
		if (state.moveIntent ~= nil and (bot.THD_ActionIntent ~= state.moveIntent
			or (not quiet and action ~= BOT_ACTION_TYPE_MOVE_TO_DIRECTLY)))
		or (state.moveIntent == nil and (bot.THD_ActionIntent ~= nil or not quiet)) then
			return Finish(bot,state,'turn_order_changed',false)
		end
		local dt = now-state.locationAt
		if dt <= 0 or dt > MAX_GAP then return Finish(bot,state,'turn_observation_gap',true) end
		state.turnTravel = state.turnTravel + Geometry.Distance(origin,state.lastLocation)
		state.lastLocation, state.locationAt = Vector(origin.x,origin.y,origin.z),now
		if state.turnTravel > MAX_TRAVEL then return Finish(bot,state,'turn_hard_travel_limit',true) end
		if error <= state.bestError-4 then state.bestError, state.progressAt = error,now end
	end
	if error <= TURN_TOLERANCE then
		-- 实机发现移动直接接W会在前摇继续转向；先停自己的引导，再跨帧核对朝向。
		if state.moveIntent ~= nil then
			local alignedGuide=false
			if state.guidePoint~=nil and Geometry.Distance(origin,state.guidePoint)>=32 and error<=1 then
				local heading=math.deg(math.atan2(state.guidePoint.y-origin.y,state.guidePoint.x-origin.x))%360
				alignedGuide=math.abs((heading-state.facing+180)%360-180)<=1
			end
			if not StopGuide(bot,state) then return Finish(bot,state,'facing_stop_blocked',false) end
			state.settleFacing = bot:GetFacing()
			Log(bot,state,'guide_stopped',alignedGuide and 'guide_and_facing_aligned' or 'facing_reached')
			-- 只有自己的引导方位与当前朝向均已对准时同帧发W，避免无效停车帧；其余仍跨帧确认。
			if not alignedGuide then return true end
			state.settleFacing=nil
		end
		if state.settleFacing ~= nil then
			local drift = math.abs((bot:GetFacing()-state.settleFacing+180)%360-180)
			state.settleFacing = bot:GetFacing()
			if drift > 1 then return true end
		end
		state.phase, state.castOrigin = 'cast',Vector(origin.x,origin.y,origin.z)
		state.castAt, state.castCooldown, state.castFacing = now,ability:GetCooldownTimeRemaining(),bot:GetFacing()
		state.expires = now+math.max(0,ability:GetCastPoint())+0.55
		state.actionUntil = now+math.max(0,ability:GetCastPoint())+0.35
		bot.THD_TeiActionUntil = state.actionUntil
		Actions.Forget(bot)
		bot:Action_UseAbility(ability)
		if ControlTrace.ENABLED then pcall(function()
			ControlTrace.FinalSite(bot,ability,'tei_turn_w_action:Think:R9','Action_UseAbility',nil,nil,nil)
		end) end
		Log(bot,state,'cast_order','facing_observed')
		return true
	end
	if now-state.progressAt >= NO_PROGRESS_TIMEOUT then return Finish(bot,state,'turn_no_angle_progress',true) end
	if state.moveIntent ~= nil then
		local action = bot:GetCurrentActionType()
		if action == BOT_ACTION_TYPE_MOVE_TO_DIRECTLY then state.moveObserved = true end
		local done = state.moveObserved and (action == BOT_ACTION_TYPE_IDLE or action == BOT_ACTION_TYPE_NONE)
		-- 已走动却没有转角进展时，提前结束首段；第二段改用更近目标，避免持续绕行。
		if state.moveCount==1 and state.turnTravel>=8 and now-state.progressAt>=0.10 then
			if not StopGuide(bot,state) then return Finish(bot,state,'guide_stop_blocked',false) end
			Log(bot,state,'guide_stopped','no_angle_short_retry')
			return true
		end
		if Geometry.Distance(origin,state.moveOrigin) < SOFT_TRAVEL and not done then return true end
		if not StopGuide(bot,state) then return Finish(bot,state,'guide_stop_blocked',false) end
		Log(bot,state,'guide_stopped','short_step_limit')
		return true
	end
	if state.stoppedAt == now then return true end
	if state.moveCount >= 2 then return Finish(bot,state,'turn_retry_exhausted',false) end
	state.settleFacing = nil
	-- 只用局部引导点，避免较远目标触发引擎绕路；跨帧停车仍防止接W时继续转向。
	local guide
	for _,distance in ipairs(state.moveCount==0 and {128,64} or {64}) do
		local point=origin-state.direction*distance
		if Geometry.ValidateLocalTerrainSegment(origin,point,true) then guide=point;break end
	end
	if guide==nil then return Finish(bot,state,'guide_path_unavailable',false) end
	state.guidePoint,state.guideDistance=guide,Geometry.Distance(origin,guide)
	local accepted, issued = Actions.Move(bot,guide,10,'direct',true,'tei_turn')
	if not accepted or not issued then return Finish(bot,state,'guide_order_rejected',false) end
	state.moveIntent, state.moveOrigin, state.moveObserved = bot.THD_ActionIntent,Vector(origin.x,origin.y,origin.z),false
	state.moveCount = state.moveCount+1
	Log(bot,state,'guide_order',state.moveCount == 1 and 'first_step' or 'last_step')
	return true
end

local function ObserveRelease(bot)
	local state = bot.THD_TeiTurnWReleased
	if state == nil or state.actor ~= ActorKey(bot) then return end
	local now, action = DotaTime(), bot:GetCurrentActionType()
	if not state.ordinaryModeAt and bot:GetActiveMode() ~= BOT_MODE_EVASIVE_MANEUVERS then
		state.ordinaryModeAt = now; Log(bot,state,'resume_mode','ordinary_mode_observed')
	end
	local active = bot:GetCurrentActiveAbility()
	local ownGuide = state.moveIntent ~= nil and bot.THD_ActionIntent == state.moveIntent and action == BOT_ACTION_TYPE_MOVE_TO_DIRECTLY
	if not state.followupAt and not ownGuide and action ~= BOT_ACTION_TYPE_IDLE and action ~= BOT_ACTION_TYPE_NONE
	and not (action == BOT_ACTION_TYPE_USE_ABILITY and active ~= nil and active:GetName() == ABILITY) then
		state.followupAt = now; Log(bot,state,'resume_action','non_w_action_observed')
	end
	if not bot:IsAlive() or now-state.releasedAt > 1.0 or (state.ordinaryModeAt and state.followupAt) then
		if not state.ordinaryModeAt or not state.followupAt then Log(bot,state,'resume_window_end','incomplete_observation') end
		bot.THD_TeiTurnWReleased = nil
	end
end

function A.Update(bot)
	if not IsSelf(bot) then return false end
	ObserveRelease(bot)
	local state = State(bot)
	if state == nil then return false end
	if state.phase == 'await_mode' then
		if A.GetDesire(bot) <= BOT_MODE_DESIRE_NONE then return false end
		-- OnStart已提交同一标量任务时立即推进；未取得真实模式归属仍不发动作。
		if not OwnsMode(bot,state) then return false end
	end
	return A.Think(bot,'ability')
end

function A.OnEnd(bot)
	local state = State(bot)
	if state == nil then return false end
	if state.phase ~= 'cast' then Finish(bot,state,'mode_lost',false) end
	return true
end

return A
