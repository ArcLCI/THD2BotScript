-- 建筑任务保留短时上下文；执行片段只在实际进入守塔模式后持有动作权限。
local Tasks = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Config = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local E = {}
local function Name(lane) return 'defend_'..tostring(lane) end
local function Mode(lane)
	return ({[LANE_TOP]=BOT_MODE_DEFEND_TOWER_TOP,[LANE_MID]=BOT_MODE_DEFEND_TOWER_MID,[LANE_BOT]=BOT_MODE_DEFEND_TOWER_BOT})[lane]
end
local function State(bot,lane)
	bot.THD_DefendExecution=bot.THD_DefendExecution or {}
	bot.THD_DefendExecution[lane]=bot.THD_DefendExecution[lane] or {serial=0}
	return bot.THD_DefendExecution[lane]
end
local function Copy(value)
	local result={};for k,v in pairs(value or {}) do result[k]=v end;return result
end
local function Near(a,b,tolerance)
	if a==nil or b==nil then return a==b end
	return (a.x-b.x)^2+(a.y-b.y)^2<=(tolerance or 120)^2
end
local function Token(value) return tostring(value):gsub('%s','_') end
local function Log(bot,lane,event,reason,task)
	if not Config.DEBUG then return end
	local state,now=State(bot,lane),DotaTime()
	local context=state.context
	-- 创建日志没有动作键；去重包含任务身份，避免换建筑后的新任务记录被吞掉。
	local signature=event..':'..tostring(reason)..':'..tostring(context and context.id)..':'..tostring(task and task.key)
	state.logs=state.logs or {}
	local previous=state.logs[event]
	if previous and previous.signature==signature and now-previous.at<1 then return end
	state.logs[event]={signature=signature,at=now}
	-- 只读取已有返防观察；安全时长固定在观察时刻，不补采样或推进确认。
	local handoff=bot.THDDefendHandoff
	local safeAge=handoff and handoff.observedAt and handoff.safeSince and handoff.observedAt-handoff.safeSince
	print(string.format('[BOT][DefendLifecycle] schema=1 run_id=%s time=%.3f pid=%d team=%d lane=%d owner=%s event=%s reason=%s mission_id=%s key=%s generation=%s mode=%d objective=%s phase=%s intent=%s deadline=%s progress_at=%s execution_owned=%s handoff_reason=%s handoff_observed_at=%s handoff_hp=%s handoff_recent_damage=%s handoff_pursuers=%s handoff_needs_rejoin=%s handoff_safe_age=%s',
		Config.RUN_ID,now,bot:GetPlayerID(),bot:GetTeam(),lane,Name(lane),event,Token(reason),Token(context and context.id),
		Token(task and task.key),Token(task and task.generation),bot:GetActiveMode(),Token(context and context.objective),
		Token(task and task.missionPhase),Token(task and task.intent),Token(task and task.deadline),Token(task and task.progressAt),
		tostring(bot.THD_ExecutionOwner==Name(lane)),Token(handoff and handoff.reason),Token(handoff and handoff.observedAt),
		Token(handoff and handoff.hp),Token(handoff and handoff.recentDamage),Token(handoff and handoff.pursuers),
		Token(handoff and handoff.needsRejoin),(Token(safeAge))))
end

function E.End(bot,lane,reason,terminate,retry)
	local state,now=State(bot,lane),DotaTime()
	local context,task=state.context,Tasks.Active(bot,Name(lane))
	if task or Tasks.Candidate(bot,Name(lane)) or bot.THD_ExecutionOwner==Name(lane) then
		Tasks.ReleaseExecution(bot,Name(lane),reason,math.max(Tasks.RetryAt(bot,Name(lane)),now+(retry or 0)))
	end
	if context then
		context.executing=false
		if terminate then
			Log(bot,lane,'terminated',reason,task);state.context=nil
		elseif not context.suspendedAt then
			context.suspendedAt=now;context.expires=now+8
			context.lease=context.lease+1;context.action=nil
			Log(bot,lane,'suspended',reason,task)
		end
	end
end

-- 报价期间只观察当前模式；原生接管不发移动、STOP或清队列。
function E.Observe(bot,lane)
	local state,now=State(bot,lane),DotaTime()
	local context=state.context
	if not context then return end
	if not bot:IsAlive() then E.End(bot,lane,'death',true);return end
	if context.objective and (context.objective:IsNull() or not context.objective:IsAlive()) then
		E.End(bot,lane,'building_lost',true);return
	end
	if context.executing and (bot:GetActiveMode()~=Mode(lane) or bot.THD_ExecutionOwner~=Name(lane)) then
		E.End(bot,lane,'owner_lost',false)
	end
	if context.suspendedAt then
		if now>=context.expires then E.End(bot,lane,'context_expired',true);return end
		local mode=bot:GetActiveMode()
		if context.observedMode~=mode then
			context.observedMode=mode
			if mode==BOT_MODE_ATTACK then Log(bot,lane,'native_attack_handoff','observed_mode')
			elseif mode==BOT_MODE_RUNE or mode==BOT_MODE_FARM or mode==BOT_MODE_ROAM then
				Log(bot,lane,'ordinary_handoff','observed_mode')
			end
		end
	end
end

local function Task(context,lane,score,base)
	local action=context.action
	local task=Copy(base)
	-- 建筑驻守点独立保存；攻击片段只有目标句柄，不能清掉防线观察仍需读取的点位。
	task.missionLocation=base.location
	task.key=context.id..':'..context.lease..':'..context.segment
	task.missionId,task.missionPhase=context.id,context.phase
	task.provider,task.mode,task.score='defend',Mode(lane),score
	task.intent,task.target,task.location=action.intent,action.target,action.location
	task.moveKind,task.tolerance,task.deadline=action.kind,action.tolerance,action.deadline
	task.preparedAt,task.validUntil=DotaTime(),DotaTime()+1
	task.stallSeconds=8
	return task
end
local function SetAction(context,intent,target,location,kind,tolerance)
	local old=context.action
	if old and old.intent==intent and old.target==target and old.kind==kind and Near(old.location,location,tolerance) then
		old.tolerance=tolerance or old.tolerance;return
	end
	context.segment=context.segment+1
	context.action={intent=intent,target=target,location=location,kind=kind,tolerance=tolerance or 120,
		deadline=intent=='wait' and DotaTime()+8 or nil}
end
function E.Offer(bot,lane,score,base)
	E.Observe(bot,lane)
	local state,now=State(bot,lane),DotaTime()
	if now<Tasks.RetryAt(bot,Name(lane)) then return 0 end
	if not base.objective or base.objective:IsNull() or not base.objective:IsAlive() then
		E.End(bot,lane,'building_lost',true)
		Tasks.NoteNoCandidate(bot,Name(lane),'defend_objective_missing')
		return 0
	end
	local context=state.context
	if context and context.objective~=base.objective then E.End(bot,lane,'objective_changed',true);context=nil end
	if not context then
		state.serial=state.serial+1
		context={id=Name(lane)..':'..bot:GetPlayerID()..':'..state.serial,objective=base.objective,lease=1,segment=0}
		state.context=context;Log(bot,lane,'created','positive_candidate')
	end
	local phase=base.snapshot.defendPhase
	-- 评分刷新保持当前动作；只有实际防线阶段或路段改变才准备新片段。
	if context.phase~=phase or not Near(context.planLocation,base.location,120) then context.action=nil end
	if context.action and context.action.target and not Actions.ValidTarget(context.action.target) then context.action=nil end
	context.phase,context.planLocation=phase,base.location
	if not context.action then SetAction(context,'move',nil,base.location,'move',120) end
	context.base,context.score=base,score
	local offered=Tasks.OfferExecutable(bot,Name(lane),score,Task(context,lane,score,base))
	Log(bot,lane,'candidate',offered>0 and 'offered' or 'unavailable',Tasks.Candidate(bot,Name(lane)))
	return offered
end
function E.Commit(bot,lane)
	if bot:GetActiveMode()~=Mode(lane) then return nil end
	E.Observe(bot,lane)
	local context=State(bot,lane).context
	if not context then return nil end
	local previous=Tasks.Active(bot,Name(lane))
	local task=Tasks.CommitExecutable(bot,Name(lane))
	if task then
		local resumed=context.suspendedAt~=nil
		context.executing=true
		context.suspendedAt,context.expires,context.observedMode=nil,nil,nil
		if not previous or previous.key~=task.key then Log(bot,lane,'committed',resumed and 'resumed' or 'mode_execution',task) end
	end
	return task
end
function E.Check(bot,lane)
	E.Observe(bot,lane)
	local task=Tasks.Active(bot,Name(lane))
	if not task then return nil end
	if Actions.Protected(bot,nil,true) then return task end
	local now=DotaTime()
	if now>=(task.deadline or math.huge) then E.End(bot,lane,'wait_deadline',false,0.75);return nil end
	if now-(task.progressAt or task.startedAt or now)>=8 then E.End(bot,lane,'no_progress',false,0.75);return nil end
	if bot.THD_ExecutionOwner~=Name(lane) or bot:GetActiveMode()~=Mode(lane) then
		E.End(bot,lane,'owner_lost',false);return nil
	end
	return task
end
function E.Prepare(bot,lane,intent,target,location,kind,tolerance)
	local context=State(bot,lane).context
	if not context or not E.Check(bot,lane) then return nil end
	SetAction(context,intent,target,location,kind,tolerance)
	if Tasks.OfferExecutable(bot,Name(lane),context.score,Task(context,lane,context.score,context.base))<=0 then return nil end
	local task=E.Commit(bot,lane)
	if not task then return nil end
	return {owner=Name(lane),mode=Mode(lane),key=task.key,generation=task.generation,missionId=task.missionId}
end
function E.Report(bot,lane,before,reason,accepted)
	local task=Tasks.Active(bot,Name(lane))
	if not task then return end
	local result=Tasks.ResultAfter(bot,task,before,task.intent=='wait' and task.deadline or nil,reason)
	if accepted==false and not Actions.Protected(bot) then result={status='BLOCKED',reason=reason or 'action_rejected',retryAt=DotaTime()+0.75} end
	result=Tasks.ReportExecution(bot,Name(lane),result)
	Log(bot,lane,result.status=='PROTECTED' and 'protected' or (result.status=='WAITING' and 'settled' or 'execution'),result.reason,task)
	if not Tasks.Active(bot,Name(lane)) then
		Tasks.ReleaseExecution(bot,Name(lane),result.reason,DotaTime()+0.75)
		E.End(bot,lane,result.reason,false,0.75)
	end
end
function E.Wait(bot,lane,location,reason)
	if not E.Prepare(bot,lane,'wait',nil,location,nil,120) then return false end
	E.Report(bot,lane,Tasks.Capture(bot),reason,true)
	return true
end
return E
