-- 首轮执行诊断只计数/打印，不发动作、不参与候选评分，也不另设thinker。
local Config=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local T={}
-- require缓存会被同队Bot共享；计数、位置原点和输出节流必须跟随实际actor句柄。
local states=setmetatable({}, {__mode='k'})
local function State(bot)
	local state=states[bot]
	if not state then
		state={desireCalls=0,thinkCalls=0,executeCalls=0,modeStartCalls=0,modeEndCalls=0,gates={}}
		states[bot]=state
	end
	return state
end
local function Enabled()
	return Config.DEBUG and DotaTime()>=-90 and DotaTime()<=12
end
local function Emit(bot,state,task,event,force)
	local now=DotaTime()
	if not force and state.logAt and now-state.logAt<5 then return end
	state.logAt=now
	local point=bot:GetLocation()
	state.origin=state.origin or point
	if not state.motionAt and (point.x-state.origin.x)^2+(point.y-state.origin.y)^2>=48^2 then state.motionAt=now end
	local ability=bot:GetCurrentActiveAbility()
	local phase=ability and not ability:IsNull() and ability:IsInAbilityPhase() or false
	local gates={}
	for reason,count in pairs(state.gates) do gates[#gates+1]=reason..':'..count end
	table.sort(gates)
	print(string.format('[BOT][OpeningExecution] revision=OPENING-RUNE-20261025-R8 run=%s time=%.3f pid=%s event=%s session=%s kind=%s phase=%s mode=%s action=%s queued=%s desire_calls=%d think_calls=%d execute_calls=%d',
		Config.RUN_ID,now,bot:GetPlayerID(),event,tostring(task and task.runeSession),tostring(task and task.kind),tostring(task and task.phase),
		tostring(bot:GetActiveMode()),tostring(bot:GetCurrentActionType()),tostring(bot:NumQueuedActions()),state.desireCalls,state.thinkCalls,state.executeCalls)
		..string.format(' first_think_at=%s last_think_at=%s first_execute_at=%s last_execute_at=%s gate=%s gate_at=%s first_move_at=%s move_result=%s move_reason=%s first_motion_sample_at=%s',
			tostring(state.firstThinkAt),tostring(state.lastThinkAt),tostring(state.firstExecuteAt),tostring(state.lastExecuteAt),
			tostring(state.gate),tostring(state.gateAt),tostring(state.firstMoveAt),tostring(state.moveResult),tostring(state.moveReason),tostring(state.motionAt))
		..string.format(' gates=%s game_state=%s x=%.1f y=%.1f z=%.1f goal_x=%s goal_y=%s alive=%s invulnerable=%s fountain_invulnerability=%s stunned=%s rooted=%s nightmared=%s casting=%s using_ability=%s channeling=%s ability_phase=%s',
			table.concat(gates,';'),tostring(GetGameState()),point.x,point.y,point.z,tostring(task and task.location and task.location.x),tostring(task and task.location and task.location.y),
			tostring(bot:IsAlive()),tostring(bot:IsInvulnerable()),tostring(bot:HasModifier('modifier_fountain_invulnerability')),
			tostring(bot:IsStunned()),tostring(bot:IsRooted()),tostring(bot:IsNightmared()),tostring(bot:IsCastingAbility()),
			tostring(bot:IsUsingAbility()),tostring(bot:IsChanneling()),tostring(phase))
		..string.format(' actor_token=%s actor_name=%s state_time_remaining=%s mode_start_calls=%d mode_end_calls=%d first_mode_start_at=%s last_lifecycle=%s last_lifecycle_at=%s',
			tostring(bot):gsub('%s','_'),bot:GetUnitName(),tostring(GetGameStateTimeRemaining()),state.modeStartCalls,state.modeEndCalls,
			tostring(state.firstModeStartAt),tostring(state.lifecycle),tostring(state.lifecycleAt)))
end
function T.Lifecycle(bot,task,event)
	if not Enabled() then return end
	local state=State(bot)
	state.lifecycle,state.lifecycleAt=event,DotaTime()
	if event=='mode_start' then
		state.modeStartCalls=state.modeStartCalls+1;state.firstModeStartAt=state.firstModeStartAt or DotaTime()
	else state.modeEndCalls=state.modeEndCalls+1 end
	Emit(bot,state,task,event,true)
end
function T.Desire(bot,task)
	if not Enabled() then return end
	local state=State(bot)
	state.desireCalls=state.desireCalls+1
	Emit(bot,state,task,'desire_sample',false)
end
function T.Enter(bot,task,stage)
	if not Enabled() then return end
	local state=State(bot)
	local now,first=DotaTime(),false
	if stage=='think' then
		state.thinkCalls=state.thinkCalls+1;state.lastThinkAt=now
		if not state.firstThinkAt then state.firstThinkAt=now;first=true end
	elseif stage=='execute' then
		state.executeCalls=state.executeCalls+1;state.lastExecuteAt=now
		if not state.firstExecuteAt then state.firstExecuteAt=now;first=true end
	end
	state.gate=stage..'_entered';state.gateAt=now
	if first then Emit(bot,state,task,stage..'_first_enter',true) end
end
function T.Gate(bot,reason)
	if not Enabled() then return end
	local state=State(bot)
	state.gate,state.gateAt=reason,DotaTime()
	state.gates[reason]=(state.gates[reason] or 0)+1
end
function T.Move(bot,task,feedback)
	if not Enabled() then return end
	local state=State(bot)
	state.moveResult=feedback.accepted and (feedback.issued and 'issued' or 'reused') or 'rejected'
	state.moveReason=feedback.reason
	T.Gate(bot,'move_'..state.moveResult)
	if feedback.accepted and not state.firstMoveAt then
		state.firstMoveAt=DotaTime();Emit(bot,state,task,'first_move_accepted',true)
	end
end
return T
