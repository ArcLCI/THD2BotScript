-- ROAM 内部同模式交接；原生 Attack/Retreat 仍由引擎仲裁，不主动抢回模式。
local Config=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Auxiliary=require(GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_auxiliary')
local Gank=require(GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_gank')
local GankConfig=require(GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_config')
local Lotus=require(GetScriptDirectory()..'/THDFuncLib/modes/roam/lotus_pool')
local ResourcePickup=require(GetScriptDirectory()..'/THDFuncLib/modes/roam/resource_pickup')
local KoakumaPosition=require(GetScriptDirectory()..'/THDFuncLib/heroes/koakuma/koakuma_position')
local EirinSupport=require(GetScriptDirectory()..'/THDFuncLib/heroes/eirin/eirin_support')
local RanSupport=require(GetScriptDirectory()..'/THDFuncLib/heroes/ran/ran_support')
local Yasaka=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka')
local KeinePosition=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/keine_position')
local E={}
local function State(bot)
	bot.THD_RoamExecution=bot.THD_RoamExecution or {nextPrepare=-90}
	return bot.THD_RoamExecution
end
local function EndProvider(bot,reason)
	local state=State(bot)
	if state.provider=='auxiliary' then Auxiliary.OnEnd(bot)
	elseif state.provider=='gank' then Gank.OnEnd(bot,reason)
	elseif state.provider=='lotus_pool' then Lotus.End(bot,state.task,reason)
	elseif state.provider=='resource_pickup' then ResourcePickup.End(bot,state.task,reason)
	elseif state.provider=='koakuma_position' then KoakumaPosition.End(bot,state.task,reason)
	elseif state.provider=='eirin_support' then EirinSupport.End(bot,state.task,reason)
	elseif state.provider=='ran_support' then RanSupport.End(bot,state.task,reason)
	elseif state.provider=='keine_position' then KeinePosition.End(bot,state.task)
	elseif state.provider=='yasaka_arena' then Yasaka.End(bot,state.task,reason) end
	state.provider,state.key,state.task=nil,nil,nil
end
local function Prepare(bot,force,exclude)
	local state,now=State(bot),DotaTime()
	-- 慧音只在确有护人或回收落点时申请移动；复核独立于通用ROAM的准备缓存。
	if bot:GetUnitName()=='npc_dota_hero_void_spirit' and not bot:IsIllusion() then
		local plan,score=KeinePosition.Prepare(bot)
		local active=plan and Tasks.Active(bot,'roam')
		if active and active.provider~='keine_position' and (active.claimAt or score<0.96)
		and Tasks.IsExecutionActive(bot,'roam') then plan=nil end
		if plan and plan.key~=exclude then
			state.plan,state.score,state.reason=plan,score,plan.reason
			state.nextPrepare=plan.validUntil;state.nextCandidateAt=plan.validUntil
			return plan,score,plan.reason,plan.validUntil
		elseif state.plan and state.plan.provider=='keine_position' then
			state.plan=nil;state.nextPrepare=-90
		end
	end
	-- 阵外只接收神奈子在有效推进或防守团战中提出的短步候选。
	if Yasaka.IsHero(bot) then
		local plan,score=Yasaka.Prepare(bot)
		if plan or Yasaka.InArena(bot) or state.plan and state.plan.provider=='yasaka_arena' then
			if plan and plan.key==exclude then plan=nil;score=0 end
			state.plan,state.score,state.reason=plan,score or 0,plan and plan.reason or 'yasaka_arena_unavailable'
			state.nextPrepare=now+0.2;state.nextCandidateAt=state.nextPrepare
			return plan,state.score,state.reason,state.nextPrepare
		end
	end
	-- 短退交回已有输出机会时不马上插入拾取等普通任务；不抬高ROAM欲望或保留模式。
	if KoakumaPosition.YieldToCombat(bot) then
		state.plan,state.score,state.reason=nil,0,'koakuma_combat_handoff'
		state.nextPrepare=now+0.10
		return nil,0,state.reason,state.nextPrepare
	end
	-- 小恶魔租约短于通用准备缓存，终态/施法交接必须当轮失效，不能复用旧0.965报价。
	if not force and state.plan and state.plan.provider=='koakuma_position' then
		local fresh,score=KoakumaPosition.Prepare(bot)
		if fresh and fresh.key==state.plan.key then state.plan,state.score=fresh,score;return fresh,score,fresh.reason,fresh.validUntil end
		state.plan=nil;state.nextPrepare=-90
	end
	-- 正候选必须仍可提交；失效后不把0.75秒准备缓存当作执行承诺。
	if not force and now<state.nextPrepare and (not state.plan or
		(now<(state.plan.validUntil or -90) and now<(state.plan.deadline or math.huge)
		and Tasks.Valid(bot,state.plan))) then return state.plan,state.score,state.reason,state.nextPrepare end
	state.nextPrepare=now+Config.PLAN_INTERVAL
	-- 永琳只缩短自己的救援候选复核周期，不改变其他英雄或通用ROAM节奏。
	if EirinSupport.IsHero(bot) then state.nextPrepare=math.min(state.nextPrepare,now+0.20) end
	if RanSupport.IsHero(bot) then state.nextPrepare=math.min(state.nextPrepare,now+0.20) end
	if KoakumaPosition.IsHero(bot) then state.nextPrepare=math.min(state.nextPrepare,now+0.25) end
	local active=Tasks.Active(bot,'roam')
	if active and active.provider=='lotus_pool' and active.claimAt then
		local finish=Lotus.Prepare(bot)
		local finishScore=finish and Lotus.Score(bot,finish) or 0
		if finish and finish.key~=exclude and finishScore>=Config.LOTUS_CLAIM_DESIRE then
			-- 原期限内的安全领取收尾，不让新出现的普通ROAM候选每帧打断倒计时。
			state.plan,state.score,state.reason=finish,finishScore,'lotus_claim_finish'
			state.nextPrepare=math.min(state.nextPrepare,finish.validUntil,finish.deadline)
			return finish,finishScore,state.reason,state.nextPrepare
		end
	end
	-- 小恶魔仅在有原生配套和具体安全落点时提交一次短纠偏。
	local plan,score=KoakumaPosition.Prepare(bot)
	-- 只有明显降低危险的纠偏可抢占正在执行的其它ROAM使命；普通射程调整让路。
	if plan and active and active.provider~='koakuma_position' and not plan.positionDefensive
	and Tasks.IsExecutionActive(bot,'roam') then plan=nil end
	if not plan then
		plan,score=EirinSupport.Prepare(bot)
		-- 普通队友距离调整让出已有使命；明确救援或安全纠偏才可申请短交接。
		if plan and active and active.provider~='eirin_support' and not plan.rescueAbility
		and not plan.positionDefensive and Tasks.IsExecutionActive(bot,'roam') then plan=nil end
	end
	if not plan then
		plan,score=RanSupport.Prepare(bot)
		-- 普通阵地站位让出现有使命，明确救援/安全纠偏才可交接。
		if plan and active and active.provider~='ran_support' and not plan.rescueAbility
		and not plan.positionDefensive and Tasks.IsExecutionActive(bot,'roam') then plan=nil end
	end
	if plan and plan.key==exclude then plan=nil end
	local source
	if not plan then score,source=Auxiliary.GetDesire(bot) end
	local gankRejection
	if not plan then plan=score and score>0 and Auxiliary.PrepareExecutable(score,source,bot) or nil end
	if plan and plan.key==exclude then plan=nil end
	if not plan and type(GankConfig.IsEnabled)=='function' and GankConfig.IsEnabled() then
		score=Gank.GetDesire(bot)
		if score and score>0 then plan,gankRejection=Gank.PrepareExecutable(bot) end
		if plan and plan.mission and plan.mission.phase~='engage' then score=Tasks.OpportunityScore(bot,score,'gank_travel') end
		if plan and plan.key==exclude then plan=nil end
	end
	local reason,nextAt
	if not plan then
		local pickup,pickupScore=ResourcePickup.Prepare(bot)
		if pickup and pickup.key~=exclude then plan,score=pickup,Tasks.OpportunityScore(bot,pickupScore,'resource_pickup',pickup.pickupAt~=nil) end
	end
	-- 莲花与非交战Gank行程比较收益，英雄专用/受保护动作仍优先。
	if not plan or (plan.provider=='gank' and plan.mission and plan.mission.phase~='engage') then
		local lotus=Lotus.Prepare(bot)
		if lotus and lotus.key~=exclude then
			local lotusScore=Tasks.OpportunityScore(bot,Lotus.Score(bot,lotus),'lotus_travel',lotus.claimAt~=nil)
			if not plan or lotusScore>(score or 0)+0.05 then
				plan,score=lotus,lotusScore;Lotus.Note(bot,'candidate_selected',lotus,lotusScore)
			else Lotus.Note(bot,'lost_to_gank_travel',lotus,lotusScore) end
		end
	else
		Lotus.Note(bot,'higher_priority_provider:'..tostring(plan.provider))
	end
	if not plan then score=0;reason=gankRejection and 'gank:'..gankRejection or 'no_candidate' end
	state.plan,state.score,state.reason=plan,score or 0,reason or (plan and plan.reason) or 'no_safe_option'
	if plan then state.nextPrepare=math.min(state.nextPrepare,plan.validUntil or now,plan.deadline or math.huge) end
	state.nextCandidateAt=nextAt or state.nextPrepare
	if not plan then Tasks.NoteNoCandidate(bot,'roam',state.reason,state.nextCandidateAt) end
	return plan,state.score,state.reason,state.nextCandidateAt
end
function E.GetDesire(bot)
	if bot then KoakumaPosition.Update(bot) end
	if not bot or not bot:IsAlive() then return 0 end
	-- 永琳仅续期可见英雄历史，TP/施法保护期间也不发布动作。
	EirinSupport.WarmArrowPrediction(bot)
	Tasks.NoteExecutionReady(bot)
	if bot:GetActiveMode()==BOT_MODE_ROAM then Tasks.ObserveExecutionGap(bot,'roam') end
	local confirmation=Auxiliary.PendingConfirmation(bot)
	if Actions.Protected(bot) or (confirmation and DotaTime()<confirmation) then
		return bot:GetActiveMode()==BOT_MODE_ROAM and bot:GetActiveModeDesire() or 0
	end
	local plan,score=Prepare(bot,false)
	local offered,rejection=Tasks.OfferExecutable(bot,'roam',score,plan)
	-- 只有实际准入的报价参与短交接识别，不改变分数或强占模式。
	EirinSupport.NoteGankOffer(bot,plan,offered)
	return offered,rejection
end
local function Commit(bot)
	local task,rejection=Tasks.CommitExecutable(bot,'roam')
	if not task then State(bot).reason='commit:'..tostring(rejection);return nil end
	local state=State(bot)
	local changed=state.provider~=task.provider
	if changed or ((task.provider=='koakuma_position' or task.provider=='eirin_support' or task.provider=='ran_support' or task.provider=='yasaka_arena' or task.provider=='keine_position')
	and state.key~=task.key) then EndProvider(bot,'preempted') end
	if task.provider=='auxiliary' and (changed or state.key~=task.key) then
		-- 提交时再次核对辅助任务主体，拒绝串到当前Bot的旧快照。
		if task.auxiliaryOwner~=bot or not Auxiliary.OnStart(task.auxiliary,bot) then
			Tasks.ReleaseExecution(bot,'roam','auxiliary_owner_mismatch')
			return nil
		end
	elseif task.provider=='koakuma_position' then
		if not KoakumaPosition.Start(bot,task) then
			KoakumaPosition.End(bot,task,'admission_lost')
			state.plan=nil;state.nextPrepare=-90
			Tasks.ReleaseExecution(bot,'roam','koakuma_position_admission_lost')
			return nil
		end
	elseif task.provider=='eirin_support' then
		if not EirinSupport.Start(bot,task) then
			Tasks.ReleaseExecution(bot,'roam','eirin_support_admission_lost')
			return nil
		end
	elseif task.provider=='ran_support' then
		if not RanSupport.Start(bot,task) then
			Tasks.ReleaseExecution(bot,'roam','ran_support_admission_lost')
			return nil
		end
	elseif task.provider=='yasaka_arena' then
		if not Yasaka.Start(bot,task) then
			Tasks.ReleaseExecution(bot,'roam','yasaka_arena_admission_lost')
			return nil
		end
	elseif task.provider=='gank' and changed then
		if not Gank.OnStart(bot) then
			-- 已有有效 mission 不需要重复 Start；首次提交失败不能假装开始执行。
			local existing=Gank.PrepareExecutable(bot)
			if not existing then return nil end
		end
	end
	state.provider,state.key,state.task=task.provider,task.key,task
	-- Think内修订和评分缓存使用同一候选；禁止下一次评分重新发布旧修订。
	state.plan,state.score,state.reason=task,task.score,task.reason
	state.nextPrepare=math.min(state.nextPrepare,task.validUntil or DotaTime(),task.deadline or math.huge)
	if task.provider=='gank' then EirinSupport.NoteGankCommit(bot,task)
	else EirinSupport.NoteGankOffer(bot,nil,0) end
	return task
end
function E.OnStart(bot) Commit(bot) end
function E.OnEnd(bot)
	local state,now=State(bot),DotaTime()
	EirinSupport.NoteGankOffer(bot,nil,0) -- 只清报价，不动旅行终态、订单确认或技能保护。
	local task,active=state.task,Tasks.Active(bot,'roam')
	local completion
	-- 已发拾取只在原活动任务和原期限内补收库存终态，不为确认保留模式或发新动作。
	local canObserve=bot:IsAlive() and state.provider=='resource_pickup' and task and active==task
	and bot.THD_ExecutionOwner=='roam' and task.owner=='roam' and task.provider=='resource_pickup'
	and task.key~=nil and state.key==task.key and task.generation~=nil and active.generation==task.generation
	and task.pickupAt~=nil and task.intent=='wait' and task.deadline~=nil and now<task.deadline
	ResourcePickup.LogEndCheck(bot,task,active,state,now,canObserve)
	if canObserve then
		completion=ResourcePickup.ObserveCompletion(bot,task,'on_end')
	end
	local confirmation=Auxiliary.PendingConfirmation(bot)
	if completion then
		-- 必须先按原 key/generation 记 COMPLETE，再释放 provider 和执行权。
		Tasks.ReportExecution(bot,'roam',completion)
		EndProvider(bot,'complete')
	elseif state.provider=='koakuma_position' or state.provider=='eirin_support' or state.provider=='ran_support' or state.provider=='yasaka_arena' or state.provider=='keine_position' then
		-- 位置任务没有待收集的物品终态；只释放建议，不碰技能保护和动作队列。
		EndProvider(bot,'mode_end')
	elseif bot:IsAlive() and (Actions.Protected(bot) or (confirmation and DotaTime()<confirmation)) then
		-- 模式结束不等于技能/物品生命周期结束；保留 provider 的终态收集上下文。
		state.detached=true
	else EndProvider(bot,'mode_end') end
	Tasks.ReleaseExecution(bot,'roam','mode_end')
	state.plan=nil;state.nextPrepare=-90
end
local function Execute(bot,task)
	if task.provider=='auxiliary' then return Auxiliary.ExecutePlan(task,bot)
	elseif task.provider=='gank' then return Gank.ExecutePlan(bot,task)
	elseif task.provider=='lotus_pool' then return Lotus.Execute(bot,task)
	elseif task.provider=='resource_pickup' then return ResourcePickup.Execute(bot,task)
	elseif task.provider=='koakuma_position' then return KoakumaPosition.Execute(bot,task)
	elseif task.provider=='eirin_support' then return EirinSupport.Execute(bot,task)
	elseif task.provider=='ran_support' then return RanSupport.Execute(bot,task)
	elseif task.provider=='keine_position' then return KeinePosition.Execute(bot,task)
	elseif task.provider=='yasaka_arena' then return Yasaka.Execute(bot,task) end
	return {status='INVALID',reason='unknown_provider'}
end
function E.Think(bot)
	Tasks.ObserveExecutionGap(bot,'roam')
	local state=State(bot)
	-- 已提交旅行先收集引导/落点终态，仅允许原旅行生命周期明确支持的动作。
	if state.provider=='gank' and Gank.AdvanceCommittedTravel(bot) then
		Tasks.ReportExecution(bot,'roam',{status='PROTECTED',reason='committed_travel'});return
	end
	if J.CanNotUseAction(bot) then Tasks.ReportExecution(bot,'roam',{status='PROTECTED',reason='protected_or_unavailable'});return end
	local confirmation=Auxiliary.PendingConfirmation(bot)
	if confirmation and DotaTime()<confirmation and state.task then
		local result=Execute(bot,state.task)
		if result.status=='BLOCKED' or result.status=='COMPLETE' then result={status='WAITING',reason='inventory_confirmation',deadline=confirmation} end
		Tasks.ReportExecution(bot,'roam',result);return
	end
	if DotaTime()<Tasks.RetryAt(bot,'roam') then return end
	local task=Commit(bot)
	if not task then
		local plan,score=Prepare(bot,true)
		local offered,rejection=Tasks.OfferExecutable(bot,'roam',score,plan)
		if offered>0 then task=Commit(bot)
		elseif plan then state.reason='admission:'..tostring(rejection) end
	end
	if not task then
		EndProvider(bot,'no_candidate')
		Tasks.ReportExecution(bot,'roam',{status='BLOCKED',reason='NO_SAFE_OPTION:'..tostring(state.reason),retryAt=state.nextCandidateAt or state.nextPrepare})
		return
	end
	local before=Tasks.Capture(bot)
	local positionHandoff=false
	local result=Execute(bot,task)
	if task.provider=='koakuma_position' and (result.status=='COMPLETE' or result.status=='INVALID' or result.status=='BLOCKED')
	and not Actions.Protected(bot) then
		-- 先记录原任务终态并撤销native租约，再同轮重选一次；位置失败不把0.75秒重试传播给其它任务。
		Tasks.ReportExecution(bot,'roam',result)
		EndProvider(bot,result.reason)
		Tasks.ReleaseExecution(bot,'roam','koakuma_handoff',DotaTime())
		state.plan=nil;state.nextPrepare=-90
		local plan,score=Prepare(bot,true,task.key)
		if Tasks.OfferExecutable(bot,'roam',score,plan)<=0 then return end
		local nextTask=Commit(bot)
		if not nextTask then return end
		positionHandoff=true;task=nextTask;before=Tasks.Capture(bot);result=Execute(bot,nextTask)
	end
	if result.replan and not positionHandoff and task.provider=='gank' and Tasks.Capture(bot)==before and not Actions.Protected(bot) then
		-- 同使命战术修订只重提候选一次，不调用EndProvider清掉整次Gank。
		local replacement=Gank.PrepareExecutable(bot)
		if replacement and Tasks.OfferExecutable(bot,'roam',task.score,replacement)>0 then
			local nextTask=Commit(bot)
			if nextTask then task=nextTask;result=Execute(bot,nextTask) end
		end
	end
	if positionHandoff and result.status=='COMPLETE' then
		Tasks.ReportExecution(bot,'roam',result);EndProvider(bot,'complete')
		state.plan=nil;state.nextPrepare=DotaTime();return
	end
	if result.status=='COMPLETE' and Tasks.Capture(bot)==before and not Actions.Protected(bot) then
		Tasks.ReportExecution(bot,'roam',result)
		EndProvider(bot,'complete')
		local plan,score=Prepare(bot,true,task.key)
		if Tasks.OfferExecutable(bot,'roam',score,plan)>0 then
			local nextTask=Commit(bot)
			if nextTask then task=nextTask;result=Execute(bot,nextTask)
			else result={status='INVALID',reason='handoff_commit_failed'} end
		else result={status='BLOCKED',reason='NO_SAFE_OPTION:'..tostring(state.reason),retryAt=state.nextCandidateAt or state.nextPrepare} end
	end
	if result.status=='BLOCKED' or result.status=='INVALID' then
		result.retryAt=result.retryAt or DotaTime()+Config.PLAN_INTERVAL
		EndProvider(bot,result.reason)
		state.plan=nil;state.nextPrepare=result.retryAt
	end
	local reported=Tasks.ReportExecution(bot,'roam',result)
	if (reported.status=='BLOCKED' or reported.status=='INVALID') and state.provider~=nil then
		EndProvider(bot,reported.reason);state.plan=nil;state.nextPrepare=DotaTime()+Config.PLAN_INTERVAL
	end
end
return E
