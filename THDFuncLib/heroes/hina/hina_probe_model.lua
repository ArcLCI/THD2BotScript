-- 只用于准备阶段探针：固定7.38普通转向的条件性离散区间模型。
-- N1是离线诊断，不向本模块提供私有目标/角速度；可见轨迹失配后本次锁定回退。
local M = {}
local DT, DT_LO, DT_HI = 1/30, 0.03330, 0.03337
local SPEED, ACCEL, BRAKE = 756, 13333, 12000
local GOAL_ERROR, MAX_TICKS, WINDOW_TICKS = 2, 16, 8
local cache = {}

local function Advance(s,glo,ghi)
    if s.done then return {lo=glo,hi=ghi,vlo=0,vhi=0,done=true} end
    local dlo,dhi=math.max(0,glo-s.hi),math.max(0,ghi-s.lo)
    local qlo=dhi>0 and s.vlo*s.vlo/(2*dhi) or 0
    local qhi=dlo>0 and s.vhi*s.vhi/(2*dlo) or math.huge
    local low,high=math.huge,0
    -- 分支不确定时取两支并集，不能只模拟一个“最可能”的减速轨迹。
    if s.vlo==0 or dlo==0 or qlo<BRAKE then
        low=math.min(low,math.min(SPEED,s.vlo+ACCEL*DT_LO))
        high=math.max(high,math.min(SPEED,s.vhi+ACCEL*DT_HI))
    end
    if s.vhi>0 and dhi>0 and qhi>=BRAKE then
        low=math.min(low,math.max(0,s.vlo-qhi*DT_HI))
        high=math.max(high,math.max(0,s.vhi-qlo*DT_LO))
    end
    if low==math.huge then low=0 end
    local rawLo,rawHi=s.lo+low*DT_LO,s.hi+high*DT_HI
    if rawLo>=ghi then return {lo=glo,hi=ghi,vlo=0,vhi=0,done=true} end
    return {lo=math.min(glo,rawLo),hi=math.min(ghi,rawHi),
        vlo=rawHi>=glo and 0 or low,vhi=high,done=false}
end

function M.Predict(degrees)
    if cache[degrees] then return cache[degrees] end
    local model={glo=math.max(0,degrees-GOAL_ERROR),ghi=degrees+GOAL_ERROR,states={}}
    model.states[0]={lo=0,hi=0,vlo=0,vhi=0,done=false}
    for tick=1,MAX_TICKS do
        model.states[tick]=Advance(model.states[tick-1],model.glo,model.ghi)
        if model.states[tick].done and not model.ticks then model.ticks=tick;model.seconds=tick*DT_HI end
    end
    -- 候选为有限整数角，缓存只保留本探针常用范围，避免长期增长。
    if degrees==150 or degrees==120 or degrees==60 or degrees<=10 then cache[degrees]=model end
    return model
end

function M.RewardLower(p)
    return math.max(0,(p.positive or 0)+(p.negative or 0)-1)
end

local function Invalidate(p,reason)
    p.modelUncertain=p.modelUncertain or reason
end

function M.Audit(p,now)
    local step=p.currentStep
    if not step or step.auditAt==now then return end
    step.auditAt=now
    local heading=p.heading
    if step.auditHeading==heading then step.stableHeadingSamples=(step.stableHeadingSamples or 1)+1
    else step.stableHeadingSamples=1 end
    step.auditHeading=heading
    if p.dropped>0 then Invalidate(p,'history_dropped') end
    if p.maxGap>DT_HI or p.negative < -1 then Invalidate(p,'gap_or_reverse') end
    if not step.model then return end
    local elapsed=now-step.issued
    local tick=math.floor(elapsed/DT+0.5)
    if math.abs(elapsed-tick*DT)>0.001 then Invalidate(p,'frame_phase_drift') end
    local expected=step.model.states[math.min(MAX_TICKS,math.max(0,tick))]
    local actual=(p.positive+p.negative)-step.signedStart
    if actual<expected.lo-1.1 or actual>expected.hi+1.1 then Invalidate(p,'trajectory_outside_model') end
    if step.firstChangeAt then
        local first=step.firstChangeAt-step.issued
        if first<DT_LO or first>DT_HI then Invalidate(p,'first_update_phase_unknown') end
    end
    local error=math.abs((heading-step.goal+540)%360-180)
    step.modelTerminal=expected.done and error<=1.1 and step.firstChangeAt~=nil and not p.modelUncertain
    if expected.done and error>1.1 then Invalidate(p,'endpoint_not_confirmed') end
    if step.modelTerminal then p.modelPhaseObserved=true end
end

function M.CanComplete(p)
    local step=p.currentStep
    if not step then return false end
    if step.modelTerminal and not p.modelUncertain then return true end
    -- 未界定终点时不凭经过±2度就续转；保持原目标观察，完整预留路径也等待静稳。
    return (step.stableHeadingSamples or 0)>=3
end

function M.Evaluate(p,now,degrees,reserve,limit)
    local model=M.Predict(degrees)
    local result={at=now,degrees=degrees,model=model,peak=-1,worst=0,admit=false,reason='normal_discrete_contract'}
    if p.modelUncertain then result.reason=p.modelUncertain;return result end
    if not p.currentStep or not p.modelPhaseObserved or not p.currentStep.modelTerminal then
        result.reason='endpoint_or_phase_unconfirmed';return result
    end
    if not model.ticks then result.reason='settle_bound_unknown';return result end
    if p.dropped>0 or #p.samples<WINDOW_TICKS then result.reason='history_incomplete';return result end
    local recent={}
    for index=#p.samples-WINDOW_TICKS+1,#p.samples do
        local sample=p.samples[index]
        if sample.dt<DT_LO or sample.dt>DT_HI then result.reason='nonuniform_frame_history';return result end
        recent[#recent+1]=math.abs(sample.angle)
    end
    result.peak=0
    -- 固定帧相位下枚举未来8次更新，窗口左端状态已包含当帧朝向，不能重复算第9段。
    -- 2度终点区间已经放入F上界，其余reserve-2保留给读数量化/模型误差，160不变。
    for tick=0,WINDOW_TICKS do
        local history=0
        for index=tick+1,WINDOW_TICKS do history=history+recent[index] end
        local future=model.states[tick].hi
        local total=history+future+math.max(0,reserve-GOAL_ERROR)
        if total>result.peak then result.peak,result.worst=total,tick end
    end
    -- 此后历史退出；单条新指令仍须受同一终点上界约束。
    result.peak=math.max(result.peak,model.ghi+math.max(0,reserve-GOAL_ERROR))
    result.admit=result.peak<=limit
    if not result.admit then result.reason='discrete_window_budget' end
    return result
end

function M.Note(p,result,index,remaining,lower)
    p.modelRows=p.modelRows or {}
    if #p.modelRows>=192 then p.modelRowsDropped=(p.modelRowsDropped or 0)+1;return end
    p.modelRows[#p.modelRows+1]={at=result.at,index=index,degrees=result.degrees,peak=result.peak,worst=result.worst,
        admit=result.admit,reason=result.reason,remaining=remaining,lower=lower,ticks=result.model.ticks or -1}
end

function M.Log(bot,s)
    local p=s.probe
    if not p or not p.probe85 then return end
    print(string.format('[BOT][HinaProbe85] revision=HINA-PROBE85-P1 event=summary pid=%d attempt=%d target=2550 planned_angle=%.3f reward_lower=%.3f issued=%d model_uncertain=%s rows=%d dropped=%d window_updates=8 goal_error=2 max_speed=756 assumption=fixed_738_normal_target_and_frame_phase',
        bot:GetPlayerID(),s.id,p.plannedAngle or 0,M.RewardLower(p),p.updates,p.modelUncertain or 'none',#(p.modelRows or {}),p.modelRowsDropped or 0))
    for _,row in ipairs(p.modelRows or {}) do
        print(string.format('[BOT][HinaProbe85] revision=HINA-PROBE85-P1 event=candidate pid=%d attempt=%d t=%.6f step=%d degrees=%.3f peak_with_reserve=%.3f worst_tick=%d admit=%s reason=%s remaining=%.6f reward_lower=%.3f turn_ticks_bound=%d',
            bot:GetPlayerID(),s.id,row.at,row.index,row.degrees,row.peak,row.worst,tostring(row.admit),row.reason,row.remaining,row.lower,row.ticks))
    end
end

return M
