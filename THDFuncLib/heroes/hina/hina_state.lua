local Config = require(GetScriptDirectory()..'/THDFuncLib/heroes/hina/hina_config')
local ProbeModel = require(GetScriptDirectory()..'/THDFuncLib/heroes/hina/hina_probe_model')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local ModeTasks = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Geometry = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local TowerSafety = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Rescue = require(GetScriptDirectory()..'/THDFuncLib/item_rescue')
local H = {}
local ULT = 'modifier_ability_thdots_hina04'
local SPIN = 'modifier_ability_thdots_hina05'
local SPIN_BUFF = 'modifier_ability_thdots_hina05_buff'
local SHIELD = 'modifier_ability_thdots_hina01_shield'
local BONDS = 'modifier_ability_thdots_hina02_bonds'
local CURSE = 'modifier_ability_thdots_hina03'
local TRINITY = 'modifier_item_trinity_active_shield'

function H.IsHero(bot)
    return bot ~= nil and bot:GetUnitName() == 'npc_dota_hero_witch_doctor' and not bot:IsIllusion()
end
local function Valid(unit)
    return unit ~= nil and not unit:IsNull() and unit:CanBeSeen() and unit:IsAlive()
end
local function Enemy(unit)
    return Valid(unit) and not unit:IsInvulnerable() and not unit:IsMagicImmune()
end
local function Ready(a)
    return a ~= nil and not a:IsNull() and not a:IsHidden() and a:IsActivated()
        and (a:IsItem() or a:GetLevel() > 0) and a:IsFullyCastable()
end
local function Ability(bot, n) return bot:GetAbilityByName('ability_thdots_hina0'..n) end
local function Value(a, key, fallback)
    local value = a and a:GetSpecialValueFloat(key) or 0
    return value > 0 and value or fallback
end
local function Remaining(bot, name)
    local index = bot:GetModifierByName(name)
    if index == nil or index < 0 then return 0 end
    return math.max(0, bot:GetModifierRemainingDuration(index))
end
local function HP(bot) return bot:GetHealth() / math.max(1, bot:GetMaxHealth()) end
local function Busy(bot)
    local a = bot:GetCurrentActiveAbility()
    return bot:IsUsingAbility() or bot:IsCastingAbility() or bot:IsChanneling()
        or (a ~= nil and (a:IsInAbilityPhase() or a:IsChanneling()))
end
local function Disabled(bot) return bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() end
local function Airborne(bot)
    return bot:HasModifier('modifier_eul_cyclone') or bot:HasModifier('modifier_wind_waker')
end
local function Data(bot)
    bot.THD_HinaData = bot.THD_HinaData or {nextScan=-90, retryAt=-90, nextOrdinary=-90}
    return bot.THD_HinaData
end
local function Log(bot, event, reason)
    local s = bot.THD_Hina
    print(string.format('[BOT][Hina] run=R14 pid=%d t=%.2f event=%s phase=%s reason=%s',
        bot:GetPlayerID(), DotaTime(), event, s and s.phase or 'idle', reason or 'none'))
end
-- Bot API速度可能滞后于实际停车，仅用于日志，禁止作为停稳/保持门槛。
local function SpinApiSpeed(bot)
    local ok,velocity=pcall(function() return bot:GetVelocity():Length2D() end)
    return ok and type(velocity)=='number' and velocity or -1
end
local function SampleSpinPosition(bot,s,resetReason)
    local now=DotaTime()
    local w=s.positionWindow
    -- 同一时刻的GetDesire/Think不能重复累计样本，也不靠空等补足稳定时长。
    if w and not resetReason and now>=w.at and now-w.at<Config.SPIN_POSITION_MIN_INTERVAL then return w end
    local location=bot:GetLocation()
    if resetReason or not w or now<w.at then
        w={anchor=location,location=location,at=now,since=now,samples=1,delta=0,dt=0,speed=-1,
            reset=resetReason or (w and 'clock_reset' or 'first_sample')}
        s.positionWindow=w
        return w
    end
    local dt=now-w.at
    local delta=Geometry.Distance(location,w.location)
    if s.origin then s.totalTravel=(s.totalTravel or 0)+delta end
    local drift=Geometry.Distance(location,w.anchor)
    if dt>Config.SPIN_POSITION_MAX_GAP then
        w.anchor,w.since,w.samples,w.reset=location,now,1,'sample_gap'
    elseif drift>Config.SPIN_POSITION_TOLERANCE or delta>Config.SPIN_POSITION_TOLERANCE then
        w.anchor,w.since,w.samples,w.reset=location,now,1,'position_drift'
    else w.samples=w.samples+1 end
    w.location,w.at,w.delta,w.dt,w.speed=location,now,delta,dt,delta/dt
    return w
end
local function SpinPositionStable(bot,s,duration)
    local w=SampleSpinPosition(bot,s)
    local action=bot:GetCurrentActionType()
    return (action==BOT_ACTION_TYPE_IDLE or action==BOT_ACTION_TYPE_NONE)
        and w.samples>=Config.SPIN_POSITION_MIN_SAMPLES and w.at-w.since>=duration
        and DotaTime()-w.at<=Config.SPIN_POSITION_MAX_GAP
end
-- 对窗口边界上的整个采样段计费，不按均速插值；下一步完整角度提前占预算。
local function SpinAngleUsed(s,now)
    local history=s.angleHistory or {}
    while history[1] and history[1].at<now-Config.SPIN_ANGLE_WINDOW do table.remove(history,1) end
    local used=0
    for _,sample in ipairs(history) do used=used+sample.angle end
    s.angleUsed=used
    return used
end
local function SpinLog(bot,s,event,reason,force)
    if not Config.SPIN_DIAGNOSTICS or not s then return end
    local now=DotaTime()
    if not force then
        if (s.logCount or 0)>=Config.SPIN_LOG_LIMIT then return end
        if event=='sample' and now<(s.nextLog or -90) then return end
        if event=='sample' then s.nextLog=now+Config.SPIN_LOG_INTERVAL end
        s.logCount=(s.logCount or 0)+1
    end
    local location=bot:GetLocation()
    local origin=s.origin or s.candidateOrigin or location
    local point=s.turnPoint or location
    local w=s.positionWindow
    local turn=s.turn or s.lastTurn
    print(string.format('[BOT][HinaSpin] revision=HINA-SPIN-R14 t=%.3f pid=%d attempt=%d event=%s reason=%s phase=%s mode=%d desire=%.3f action=%d x=%.1f y=%.1f origin_x=%.1f origin_y=%.1f origin_ready=%s displacement=%.1f candidate_displacement=%.1f stop_displacement=%.1f api_speed=%.1f position_speed=%.1f sample_dt=%.3f sample_delta=%.2f sample_age=%.3f stable_samples=%d stable_for=%.3f sample_reset=%s facing=%.1f wanted=%.1f target_x=%.1f target_y=%.1f step=%d angle_observed=%.1f callback=%s queued=%d sampled_travel=%.1f predicted_turn=%.3f first_change_dt=%.3f first_align_dt=%.3f observed_turn_dt=%.3f stop_lag=%.3f pose_gap=%.3f window_angle=%.1f step_degrees=%.1f stop_preserved=%s budget_wait=%s stop_skipped=%s stop_prior_speed=%.1f stop_prior_delta=%.2f guide_distance=%.1f step_travel=%.1f direct_chain=%s handoff_gap=%.3f history_ready_in=%.3f cast_elapsed=%.3f startup_wait_left=%.3f skill_remaining=%.3f first_early=%s early_stop_dt=%.3f early_stop_travel=%.3f post_stop_travel=%.3f',
        now,bot:GetPlayerID(),s.id or 0,event,reason or 'none',s.phase,bot:GetActiveMode(),bot:GetActiveModeDesire(),bot:GetCurrentActionType(),
        location.x,location.y,origin.x,origin.y,tostring(s.origin~=nil),s.origin and Geometry.Distance(location,s.origin) or -1,
        s.candidateOrigin and Geometry.Distance(location,s.candidateOrigin) or -1,s.stopOrigin and Geometry.Distance(location,s.stopOrigin) or -1,
        SpinApiSpeed(bot),w and w.speed or -1,w and w.dt or 0,w and w.delta or 0,w and now-w.at or -1,
        w and w.samples or 0,w and w.at-w.since or 0,w and w.reset or 'not_sampled',bot:GetFacing(),s.desiredFacing or -1,
        point.x,point.y,s.turns or 0,s.observedAngle or 0,s.lastCallback or 'none',bot:NumQueuedActions(),s.totalTravel or 0,
        turn and turn.predicted or -1,turn and turn.firstChangeAt and turn.firstChangeAt-turn.issuedAt or -1,
        turn and turn.firstAlignedAt and turn.firstAlignedAt-turn.issuedAt or -1,
        turn and turn.firstAlignedAt and turn.firstChangeAt and turn.firstAlignedAt-turn.firstChangeAt or -1,
        turn and turn.stopAt and turn.firstAlignedAt and turn.stopAt-turn.firstAlignedAt or -1,s.poseGap or -1,s.angleUsed or 0,turn and turn.degrees or -1,tostring(s.stopPreserved==true),s.budgetWaitReason or 'none',tostring(s.stopSkipped==true),s.stopPriorSpeed or -1,s.stopPriorDelta or -1,
        turn and turn.guideDistance or Config.SPIN_GUIDE_DISTANCE,turn and Geometry.Distance(location,turn.origin) or -1,
        tostring(turn and turn.direct==true),turn and turn.handoffGap or -1,math.max(0,(s.angleReadyAt or now)-now),s.innateOrder and now-s.innateOrder.at or -1,
        math.max(0,(Data(bot).orderUntil or now)-now),bot:HasModifier(SPIN) and Remaining(bot,SPIN) or 0,
        tostring(turn and turn.firstEarly==true or false),turn and turn.earlyStoppedAt and turn.earlyStoppedAt-turn.issuedAt or -1,
        turn and turn.earlyStopTravel or -1,turn and turn.earlyStopTotalTravel and (s.totalTravel or 0)-turn.earlyStopTotalTravel or -1))
end
local function SpinBudgetWait(bot,s,reason)
    if s.budgetWaitReason~=reason then
        s.budgetWaitReason=reason
        SpinLog(bot,s,'budget_wait',reason,false)
    end
end
-- 仅短段探针保存逐回调样本；同一DotaTime不重复累计，结束时一次输出有界缓冲。
local function RecordFarProbe(bot,s)
    local p=s.probe
    if not p then return end
    local now,location,heading=DotaTime(),bot:GetLocation(),bot:GetFacing()
    if p.at==now then return end
    local dt=p.at and now-p.at or 0
    local distance=p.location and Geometry.Distance(location,p.location) or 0
    local angle=p.heading and (heading-p.heading+540)%360-180 or 0
    p.travel=p.travel+distance
    if angle>0 then p.positive=p.positive+angle else p.negative=p.negative+angle end
    if p.updates>0 and angle>1 and not p.firstChangeAt then
        p.firstChangeAt,p.firstChangeTravel,p.firstChangeHeading=now,p.travel,heading
    end
    if p.goal then
        local error=math.abs((heading-p.goal+540)%360-180)
        if error<=Config.SPIN_FAR_PROBE_ALIGN_TOLERANCE then
            p.firstAlignedAt=p.firstAlignedAt or now
            p.alignedSamples=(p.alignedSamples or 0)+1
        else p.alignedSamples=0 end
    end
    local step=p.currentStep
    if step and not step.completed then
        if angle>1 and not step.firstChangeAt then
            step.firstChangeAt,step.firstChangeTravel=now,p.travel-step.travelStart
        end
        step.angle=p.positive-step.angleStart
        step.travel=p.travel-step.travelStart
        step.heading=heading
        if math.abs((heading-step.goal+540)%360-180)<=Config.SPIN_FAR_PROBE_ALIGN_TOLERANCE then
            step.alignedAt=step.alignedAt or now
            step.alignedSamples=(step.alignedSamples or 0)+1
        else step.alignedSamples=0 end
    end
    p.maxRadius=math.max(p.maxRadius,Geometry.Distance(location,p.origin))
    p.maxGap=math.max(p.maxGap,dt)
    if Config.SPIN_TRACE_ENABLED then
    if #p.samples<Config.SPIN_FAR_PROBE_MAX_SAMPLES then
        p.samples[#p.samples+1]={at=now,dt=dt,x=location.x,y=location.y,heading=heading,angle=angle,
            distance=distance,travel=p.travel,speed=dt>0 and distance/dt or 0,
            action=bot:GetCurrentActionType(),queued=bot:NumQueuedActions(),
            goal=p.goal or -1,tx=p.target and p.target.x or location.x,ty=p.target and p.target.y or location.y,
            phase=s.phase,window=s.angleUsed or 0,step=step and step.index or 0}
    else p.dropped=p.dropped+1 end
    end
    p.at,p.location,p.heading=now,location,heading
end
-- O1保留有界诊断；仅连续150探针可读取本帧准入结果，正常R14不使用此预算。
local function ObserveOverlapShadow(bot,s,now,degrees,used)
    if not Config.SPIN_TRACE_ENABLED then return end
    local p=s.probe
    if not p or not p.sequenceProbe then return end
    local d=p.overlapShadow
    if not d then d={rows={},dropped=0};p.overlapShadow=d end
    if d.failed or d.at==now then return end
    d.at=now
    if #d.rows>=192 then d.dropped=d.dropped+1;return end
    local ok=pcall(function()
        local window,phase,speed,margin,limit=0.267,0.03334,756,10,160
        local history,points={}, {0,window,math.max(0,degrees/speed-phase)}
        local valid,reason=true,'conditional_normal_path'
        if now-p.started<window then valid,reason=false,'history_warmup'
        elseif p.dropped>0 then valid,reason=false,'frame_buffer_dropped'
        elseif p.maxGap>phase+0.00001 then valid,reason=false,'observed_gap_exceeds_phase'
        elseif p.negative < -1 then valid,reason=false,'reverse_observed'
        elseif bot:HasModifier('modifier_windrunner_focusfire') or bot:HasModifier('modifier_razor_static_link') then
            valid,reason=false,'native_triple_speed_modifier'
        end
        for _,v in ipairs(p.samples) do
            local expires=v.at+window-now
            if v.dt>0 and expires>=0 and v.angle>0 then
                history[#history+1]={expires=expires,angle=v.angle}
                points[#points+1]=math.min(window,expires)
            end
        end
        -- 历史只会向下跳；在每个到期点保留该段，检查左极限及包络饱和点即可覆盖峰值。
        local peak,worst,histAtPeak,futureAtPeak,current=0,0,0,0,0
        for _,v in ipairs(history) do current=current+v.angle end
        for _,u in ipairs(points) do
            if u>=0 and u<=window then
                local h=0
                for _,v in ipairs(history) do if v.expires>=u then h=h+v.angle end end
                local f=math.min(degrees,speed*(u+phase))
                if h+f>peak then peak,worst,histAtPeak,futureAtPeak=h+f,u,h,f end
            end
        end
        d.rows[#d.rows+1]={at=now,step=p.capacityProbe and p.updates+1 or p.completed+1,used=used,history=current,peak=peak,worst=worst,
            h=histAtPeak,f=futureAtPeak,valid=valid,reason=reason,admit=valid and peak+margin<=limit,
            full=used+degrees+Config.SPIN_ANGLE_RESERVE<=Config.SPIN_ANGLE_LIMIT,
            since=p.currentStep and p.currentStep.alignedAt and now-p.currentStep.alignedAt or -1,
            gap=p.maxGap,degrees=degrees}
    end)
    if not ok then d.failed=true end
end
local function LogOverlapShadow(bot,s)
    if not Config.SPIN_TRACE_ENABLED then return end
    local p=s.probe
    local d=p and p.overlapShadow
    if not d or d.logged then return end
    d.logged=true
    -- 与实际frame/step_result及GAME逐采样离线对齐；O2订单另记实际采用的预算来源。
    pcall(function()
        print(string.format('[BOT][HinaOverlapShadow] revision=HINA-OVERLAP-O1 event=summary pid=%d attempt=%d rows=%d dropped=%d failed=%s window=0.267 phase=0.03334 vmax=756 margin=10 limit=160 forced_yaw=unverified authority=%s',
            bot:GetPlayerID(),s.id,#d.rows,d.dropped,tostring(d.failed==true),p.capacityProbe and 'capacity_observe_only' or 'pregame_probe_O2'))
        for _,v in ipairs(d.rows) do
            print(string.format('[BOT][HinaOverlapShadow] revision=HINA-OVERLAP-O1 event=candidate pid=%d attempt=%d t=%.6f step=%d requested=%.3f since_align=%.6f full_used=%.3f full_admit=%s history=%.3f peak=%.3f peak_with_margin=%.3f worst_u=%.6f history_at_peak=%.3f future_at_peak=%.3f assumptions_ok=%s reason=%s shadow_admit=%s max_bot_gap=%.6f',
                bot:GetPlayerID(),s.id,v.at,v.step,v.degrees,v.since,v.used,tostring(v.full),v.history,v.peak,v.peak+10,
                v.worst,v.h,v.f,tostring(v.valid),v.reason,tostring(v.admit),v.gap))
        end
        for _,step in ipairs(p.steps) do
            local excess,worst,observed=0,0,0
            for _,v in ipairs(p.samples) do
                local endAt=p.capacityProbe and (step.closedAt or p.at) or (step.completedAt or p.at)
                if v.at>step.issued and v.at<=endAt then
                    observed=observed+math.max(0,v.angle)
                    local bound=math.min(step.degrees,756*(v.at-step.issued+0.03334))
                    if observed-bound>excess then excess,worst=observed-bound,v.at-step.issued end
                end
            end
            print(string.format('[BOT][HinaOverlapShadow] revision=HINA-OVERLAP-O1 event=executed_envelope pid=%d attempt=%d step=%d issued=%.6f positive=%.3f max_nominal_excess=%.3f worst_u=%.6f exceeds_margin=%s samples_dropped=%d scope=%s full_lifecycle=HINA-LIFECYCLE-L1',
                bot:GetPlayerID(),s.id,step.index,step.issued,observed,excess,worst,tostring(excess>10),p.dropped,p.capacityProbe and 'order_interval' or 'through_control_completed'))
        end
    end)
end
local function FinishFarProbe(bot,s,reason)
    local p=s.probe
    if not p or p.logged then return end
    RecordFarProbe(bot,s);p.logged=true
    -- 正式旋转只保留结束摘要；角度与路程仍持续参与控制。
    if not Config.SPIN_TRACE_ENABLED then
        print(string.format('[BOT][HinaSpin] revision=HINA-CONTINUOUS-R1 event=summary pid=%d attempt=%d reason=%s orders=%d positive=%.1f travel=%.3f radius=%.3f hold=%s',
            bot:GetPlayerID(),s.id,reason,p.updates,p.positive,p.travel,p.maxRadius,p.holdReason or 'none'))
        return
    end
    LogOverlapShadow(bot,s)
    local modelLogOK=pcall(ProbeModel.Log,bot,s)
    if not modelLogOK then print('[BOT][HinaProbe85] event=diagnostic_error') end
    local active=(p.stopAt or DotaTime())-p.started
    if p.capacityProbe then
        print(string.format('[BOT][HinaCapacity] revision=HINA-CAPACITY-C1 event=summary pid=%d attempt=%d start=%.6f ended=%.6f reason=%s orders=%d samples=%d dropped=%d positive=%.3f negative=%.3f travel=%.3f radius=%.3f peak_window=%.3f samples_above160=%d samples_above180=%d angle_limit=%d hold_reason=%s',
            bot:GetPlayerID(),s.id,p.started,DotaTime(),reason,p.updates,#p.samples,p.dropped,p.positive,p.negative,p.travel,p.maxRadius,
            s.capacityPeak or 0,s.capacity160 or 0,s.capacity180 or 0,Config.SPIN_CAPACITY_ANGLE_LIMIT,p.holdReason or 'none'))
    elseif p.sequenceProbe then
        print(string.format('[BOT][HinaFarProbe] revision=HINA-150-EARLY-STOP-CHAIN-D1 event=summary pid=%d attempt=%d start=%.6f end=%.6f reason=%s issued=%d completed=%d planned=%d samples=%d dropped=%d travel=%.3f positive=%.3f negative=%.3f max_radius=%.3f max_gap=%.6f hold_reason=%s',
            bot:GetPlayerID(),s.id,p.started,DotaTime(),reason,p.updates,p.completed or 0,p.probe85 and Config.SPIN_PROBE85_MAX_ORDERS or #Config.SPIN_FAR_PROBE_SEQUENCE,
            #p.samples,p.dropped,p.travel,p.positive,p.negative,p.maxRadius,p.maxGap,p.holdReason or 'none'))
    else
        print(string.format('[BOT][HinaFarProbe] revision=HINA-EARLY-STOP-PROBE-D1 event=summary pid=%d attempt=%d start=%.6f stop=%.6f end=%.6f stop_reason=%s release_reason=%s updates=%d samples=%d dropped=%d active_travel=%.3f total_travel=%.3f positive=%.3f negative=%.3f active_positive=%.3f active_seconds=%.6f max_radius=%.3f max_gap=%.6f',
        bot:GetPlayerID(),s.id,p.started,p.stopAt or DotaTime(),DotaTime(),p.stopReason or reason,reason,
        p.updates,#p.samples,p.dropped,p.stopTravel or p.travel,p.travel,p.positive,p.negative,p.stopAngle or p.positive,
        active,p.maxRadius,p.maxGap))
    end
    for _,v in ipairs(p.samples) do
        print(string.format('[BOT][HinaFarProbe] revision=%s event=frame pid=%d attempt=%d t=%.6f dt=%.6f phase=%s x=%.3f y=%.3f delta=%.3f travel=%.3f position_speed=%.3f facing=%.3f angle_delta=%.3f target_x=%.3f target_y=%.3f wanted=%.3f action=%d queued=%d window_angle=%.3f step=%d',
            p.capacityProbe and 'HINA-CAPACITY-C1' or (p.sequenceProbe and 'HINA-150-EARLY-STOP-CHAIN-D1' or 'HINA-EARLY-STOP-PROBE-D1'),
            bot:GetPlayerID(),s.id,v.at,v.dt,v.phase,v.x,v.y,v.distance,v.travel,v.speed,v.heading,v.angle,v.tx,v.ty,v.goal,v.action,v.queued,v.window,v.step))
    end
    if p.sequenceProbe and not p.capacityProbe then
        for _,step in ipairs(p.steps) do
            print(string.format('[BOT][HinaFarProbe] revision=HINA-150-EARLY-STOP-CHAIN-D1 event=step_result pid=%d attempt=%d step=%d requested=%.3f completed=%s issued=%.6f first_change_dt=%.6f stop_dt=%.6f align_dt=%.6f after_stop_align_dt=%.6f travel=%.3f pre_stop_travel=%.3f post_stop_travel=%.3f angle=%.3f stop_angle=%.3f post_stop_angle=%.3f handoff_gap=%.6f stop_reason=%s start_facing=%.3f stop_facing=%.3f end_facing=%.3f wanted=%.3f confirm_gap=%.6f budget_wait=%.6f',
                bot:GetPlayerID(),s.id,step.index,step.degrees,tostring(step.completed==true),step.issued,
                step.firstChangeAt and step.firstChangeAt-step.issued or -1,step.stopAt and step.stopAt-step.issued or -1,
                step.alignedAt and step.alignedAt-step.issued or -1,step.alignedAt and step.stopAt and step.alignedAt-step.stopAt or -1,
                step.travel or 0,step.stopTravel or -1,step.stopTravel and (step.travel or 0)-step.stopTravel or -1,
                step.angle or 0,step.stopAngle or -1,step.stopAngle and (step.angle or 0)-step.stopAngle or -1,
                step.handoffGap or -1,step.stopReason or 'not_stopped',step.startHeading,step.stopHeading or -1,
                step.heading or step.startHeading,step.goal,step.completedAt and step.alignedAt and step.completedAt-step.alignedAt or -1,step.budgetWait or 0))
        end
    elseif not p.capacityProbe and Config.SPIN_FAR_PROBE_EARLY_STOP then
        print(string.format('[BOT][HinaFarProbe] revision=HINA-EARLY-STOP-PROBE-D1 event=turn_result pid=%d attempt=%d reached=%s requested=%.3f first_change_dt=%.6f first_change_travel=%.3f first_change_facing=%.3f stop_facing=%.3f stop_x=%.3f stop_y=%.3f end_facing=%.3f end_x=%.3f end_y=%.3f post_stop_travel=%.3f post_stop_angle=%.3f align_dt=%.6f after_stop_align_dt=%.6f tolerance=%.3f',
            bot:GetPlayerID(),s.id,tostring((p.alignedSamples or 0)>=2),Config.SPIN_FAR_PROBE_LEAD,
            p.firstChangeAt and p.firstChangeAt-p.started or -1,p.firstChangeTravel or -1,p.firstChangeHeading or -1,
            p.stopHeading or -1,p.stopLocation and p.stopLocation.x or 0,p.stopLocation and p.stopLocation.y or 0,
            p.heading or -1,p.location.x,p.location.y,p.stopTravel and p.travel-p.stopTravel or -1,
            p.stopAngle and p.positive-p.stopAngle or -1,p.firstAlignedAt and p.firstAlignedAt-p.started or -1,
            p.firstAlignedAt and p.stopAt and p.firstAlignedAt-p.stopAt or -1,Config.SPIN_FAR_PROBE_ALIGN_TOLERANCE))
    end
end
-- 回调只记录各自的真实到达间隔，不把重复入口当成新的游戏帧。
local function RecordSpinCallback(s,origin)
    s.lastCallback=origin
    if not Config.SPIN_TRACE_ENABLED then return end
    local now=DotaTime()
    s.callbacks=s.callbacks or {}
    local c=s.callbacks[origin] or {calls=0,intervals=0,total=0,min=math.huge,max=0,same=0}
    s.callbacks[origin]=c;c.calls=c.calls+1
    if c.last then
        if now>c.last then
            local dt=now-c.last;c.intervals=c.intervals+1;c.total=c.total+dt;c.min=math.min(c.min,dt);c.max=math.max(c.max,dt)
        elseif now==c.last then c.same=c.same+1 end
    end
    c.last=now;s.lastCallback=origin
end
local function SpinExitDiagnostic(bot,s,kind,reason,detail)
    if not s or s.kind~='spin' then return end
    s.exitDiagnostics=s.exitDiagnostics or {}
    if s.exitDiagnostics[kind] then return end
    s.exitDiagnostics[kind]=true
    -- 每轮每类最多一行；诊断失败不能影响安全退出，不依赖详细探针开关。
    pcall(function()
        print(string.format('[BOT][HinaSpinExit] revision=HINA-ACTUAL-MOTION-R1 t=%.6f pid=%d attempt=%d kind=%s reason=%s phase=%s %s',
            DotaTime(),bot:GetPlayerID(),s.id or 0,kind,reason,s.phase or 'none',detail or ''))
    end)
end
local function SpinGeometry(bot,s,event)
    local now,location,heading=DotaTime(),bot:GetLocation(),bot:GetFacing()
    local p=s.probe
    local target=p and p.target
    local row={at=now,event=event,phase=s.phase,x=location.x,y=location.y,yaw=heading,
        active=bot:HasModifier(SPIN),issued=s.spinCastIssued==true,action=bot:GetCurrentActionType(),queued=bot:NumQueuedActions()}
    if target then
        local dx,dy=target.x-location.x,target.y-location.y
        local ux,uy=math.cos(math.rad(heading)),math.sin(math.rad(heading))
        row.tx,row.ty=target.x,target.y
        row.cross,row.dot=ux*dy-uy*dx,ux*dx+uy*dy
        row.bearing=math.deg(math.atan2(dy,dx))%360
        row.liveDelta=math.deg(math.atan2(row.cross,row.dot))
        row.distance=math.sqrt(dx*dx+dy*dy)
        row.issueAt=p.currentStep and p.currentStep.issued or now
        row.ix,row.iy=p.orderOrigin.x,p.orderOrigin.y
        row.drift=Geometry.Distance(location,p.orderOrigin)
        row.wanted,row.orders=p.goal,p.updates
        row.sequence=p.sequence
    end
    s.geometryRows=s.geometryRows or {}
    if #s.geometryRows>=6 then table.remove(s.geometryRows,1) end
    s.geometryRows[#s.geometryRows+1]=row
    return row
end
local function LogSpinGeometry(bot,s,reason)
    s.geometryLogged=s.geometryLogged or {}
    if s.geometryLogged[reason] then return end
    s.geometryLogged[reason]=true
    -- 只在边界或反转时输出最近6条；保存的是Bot发单目标，不能当原生已接受目标。
    pcall(function()
        for _,r in ipairs(s.geometryRows or {}) do
            print(string.format('[BOT][HinaSpinGeometry] revision=HINA-REANCHOR-R1 pid=%d attempt=%d reason=%s t=%.6f event=%s phase=%s active=%s cast_issued=%s x=%.3f y=%.3f yaw=%.3f tx=%.3f ty=%.3f issue_x=%.3f issue_y=%.3f issue_at=%.6f age=%.6f drift=%.3f wanted=%.3f bearing=%.3f live_delta=%.3f cross=%.3f dot=%.3f distance=%.3f orders=%d sequence=%s action=%d queued=%d evidence=last_bot_order_not_native_acceptance',
                bot:GetPlayerID(),s.id,reason,r.at,r.event,r.phase,tostring(r.active),tostring(r.issued),r.x,r.y,r.yaw,
                r.tx or -1,r.ty or -1,r.ix or -1,r.iy or -1,r.issueAt or -1,r.issueAt and r.at-r.issueAt or -1,r.drift or -1,
                r.wanted or -1,r.bearing or -1,r.liveDelta or -999,r.cross or 0,r.dot or 0,r.distance or -1,r.orders or 0,tostring(r.sequence),r.action,r.queued))
        end
    end)
end
local function ObserveSpinFacing(bot,s)
    local now,heading=DotaTime(),bot:GetFacing()
    if not s.trackFacing then s.poseAt,s.poseHeading=now,heading;return end
    if s.poseAt==now then return end
    if s.capacityProbe then SpinGeometry(bot,s,'sample') end
    local dt=s.poseAt and now-s.poseAt or 0
    local delta=s.poseHeading and (heading-s.poseHeading+540)%360-180 or 0
    s.poseGap=dt
    if dt<=0 or dt>Config.SPIN_ANGLE_MAX_GAP then
        s.angleFault='observation_gap'
    else
        s.angleHistory=s.angleHistory or {}
        s.angleHistory[#s.angleHistory+1]={at=now,angle=math.abs(delta)}
        if s.phase=='spin_settle' and not s.spinCastIssued then
            -- 停车负转不属于技能收益期；只重置稳定确认，绝不续期或清空角度预算。
            if not s.settleYaw or math.abs((heading-s.settleYaw+540)%360-180)>1 then
                s.settleYaw,s.settleYawSince=heading,now
            end
        end
        if delta < -1 then
            local precast=s.phase=='spin_settle' and not s.spinCastIssued
            if not precast then s.angleFault='reverse_observed' end
            SpinExitDiagnostic(bot,s,precast and 'precast_reverse' or 'reverse',precast and 'settling_negative_turn' or 'reverse_observed',string.format('delta=%.3f previous=%.3f current=%.3f dt=%.6f wanted=%.3f',
                delta,s.poseHeading or -1,heading,dt,s.desiredFacing or -1))
            if s.capacityProbe then LogSpinGeometry(bot,s,precast and 'precast_reverse' or 'reverse') end
        end
        local window=SpinAngleUsed(s,now)
        if s.capacityProbe then
            s.capacityPeak=math.max(s.capacityPeak or 0,window)
            if window>160 then s.capacity160=(s.capacity160 or 0)+1 end
            if window>180 then s.capacity180=(s.capacity180 or 0)+1 end
        end
        local limit=s.capacityProbe and Config.SPIN_CAPACITY_ANGLE_LIMIT or Config.SPIN_ANGLE_LIMIT
        if window>limit then s.angleFault='window_exceeded' end
    end
    if dt>0 and dt<=Config.SPIN_POSITION_MAX_GAP then
        if delta>0 and s.spinConfirmed then s.observedAngle=(s.observedAngle or 0)+delta end
        if delta>1 then s.lastAngleAt=now end
        local turn=s.turn
        if turn and (not turn.stopAt or (turn.firstEarly and not turn.alignedAt)) then
            if math.abs(delta)>1 and not turn.firstChangeAt then
                turn.firstChangeAt=now;SpinLog(bot,s,'turn_motion_observed',delta>0 and 'positive' or 'negative',false)
            end
            if delta < -20 then turn.reverse=true end
        end
    end
    s.poseAt,s.poseHeading=now,heading
    local turn=s.turn
    if turn and (not turn.stopAt or (turn.firstEarly and not turn.alignedAt)) and not turn.firstAlignedAt
        and math.abs((heading-turn.goal+540)%360-180)<=(turn.firstEarly and Config.SPIN_FIRST_EARLY_STOP_TOLERANCE or Config.SPIN_FACING_TOLERANCE) then
        turn.firstAlignedAt=now
        SpinLog(bot,s,'turn_alignment_observed','actual_facing',false)
    end
end
local function LogSpinTiming(bot,s,reason)
    if not Config.SPIN_TRACE_ENABLED then return end
    for origin,c in pairs(s.callbacks or {}) do
        print(string.format('[BOT][HinaSpinTiming] revision=HINA-SPIN-R14 pid=%d attempt=%d origin=%s calls=%d intervals=%d same_time=%d mean_dt=%.4f min_dt=%.4f max_dt=%.4f reason=%s',
            bot:GetPlayerID(),s.id or 0,origin,c.calls,c.intervals,c.same,c.intervals>0 and c.total/c.intervals or -1,
            c.intervals>0 and c.min or -1,c.max,reason))
    end
end
-- 停止只发生于已取得的安全旋转任务；其他施法、道具确认与队列不能被清除。
local function SpinStop(bot,s,reason,takeover)
    if bot~=GetBot() or not s.started or bot:GetActiveMode()~=BOT_MODE_EVASIVE_MANEUVERS
        or Busy(bot) or Disabled(bot) or Airborne(bot) or Actions.Protected(bot,'hina',true)
        or DotaTime()<(Data(bot).orderUntil or -90) then return false end
    if bot:NumQueuedActions()>0 then return false end
    local action=bot:GetCurrentActionType()
    if action~=BOT_ACTION_TYPE_MOVE_TO and action~=BOT_ACTION_TYPE_MOVE_TO_DIRECTLY
        and action~=BOT_ACTION_TYPE_IDLE and action~=BOT_ACTION_TYPE_NONE then return false end
    if not takeover and (s.moveAt==nil or s.moveAt~=Data(bot).lastOrder) then return false end
    if not takeover and s.probe and s.moveAt and s.probe.sequence~=bot.THD_ActionSequence then return false end
    if not takeover and s.turn and (s.turn.sequence~=bot.THD_ActionSequence or action==BOT_ACTION_TYPE_MOVE_TO) then return false end
    -- IDLE可能仍在执行底层移动；只有新鲜、连续的实测位置证据才能跳过停车。
    local w=SampleSpinPosition(bot,s)
    local quiet=(action==BOT_ACTION_TYPE_IDLE or action==BOT_ACTION_TYPE_NONE)
        and w.samples>=2 and w.dt>0 and w.dt<=Config.SPIN_ANGLE_MAX_GAP
        and w.delta<=Config.SPIN_STOP_POSITION_DELTA
        and DotaTime()-w.at<=Config.SPIN_STOP_SAMPLE_MAX_AGE
    local skipped=quiet and SpinPositionStable(bot,s,Config.SPIN_SETTLE_SECONDS)
    s.stopPriorSpeed,s.stopPriorDelta=w.speed,w.delta
    if not skipped then bot:Action_ClearActions(true) end
    Actions.Forget(bot)
    s.moveAt=nil
    s.stopAt,Data(bot).lastOrder=DotaTime(),DotaTime()
    s.stopOrigin=bot:GetLocation()
    -- 已有安静样本即使尚未满0.15秒，也可在实际发停后保留，后续漂移仍自动重置。
    if not quiet then SampleSpinPosition(bot,s,'stop_order') end
    s.stopPreserved,s.stopSkipped=quiet,skipped
    SpinLog(bot,s,skipped and 'stop_preserved' or 'stop_order',reason,false)
    return true
end
-- L1账本不读取completed来截断；控制释放后仍由原有观察入口采集到技能消失。
local function ObserveProbeLifecycle(bot,o,now)
    local d=o.probeLifecycle
    if not d or d.failed or d.ended or d.at==now then return end
    local heading,location=bot:GetFacing(),bot:GetLocation()
    local alive=bot:IsAlive()
    local active=alive and bot:HasModifier(SPIN)
    local delta=d.heading and (heading-d.heading+540)%360-180 or 0
    local distance=d.location and Geometry.Distance(location,d.location) or 0
    local dt=d.at and now-d.at or 0
    d.positive=d.positive+math.max(0,delta);d.negative=d.negative+math.min(0,delta)
    d.absolute=d.absolute+math.abs(delta);d.travel=d.travel+distance;d.maxGap=math.max(d.maxGap,dt)
    if #d.rows<192 then
        d.rows[#d.rows+1]={at=now,dt=dt,heading=heading,delta=delta,x=location.x,y=location.y,
            distance=distance,travel=d.travel,positive=d.positive,negative=d.negative,absolute=d.absolute,
            active=active,action=bot:GetCurrentActionType(),queued=bot:NumQueuedActions(),
            sequence=bot.THD_ActionSequence or -1,owned=bot.THD_Hina~=nil,
            phase=bot.THD_Hina and bot.THD_Hina.phase or 'released'}
    else d.dropped=d.dropped+1 end
    d.at,d.heading,d.location=now,heading,location
    if active then d.lastActiveAt=now
    else d.ended,d.reason=now,alive and 'modifier_absent' or 'dead' end
end
local function AttachProbeLifecycle(bot,s)
    if not Config.SPIN_TRACE_ENABLED then return end
    local o=Data(bot).spinObservation
    if not o or o.probeLifecycle then return end
    o.probeLifecycle={probe=s.probe,rows={},dropped=0,positive=0,negative=0,absolute=0,travel=0,maxGap=0}
    local ok=pcall(ObserveProbeLifecycle,bot,o,DotaTime())
    if not ok then o.probeLifecycle.failed=true end
end
local function LogProbeLifecycle(bot,o,now)
    local d=o.probeLifecycle
    if not d then return end
    print(string.format('[BOT][HinaLifecycle] revision=HINA-LIFECYCLE-L1 event=summary pid=%d attempt=%d rows=%d dropped=%d failed=%s ended=%.6f last_active=%.6f reason=%s positive=%.3f negative=%.3f absolute=%.3f travel=%.3f max_gap=%.6f terminal_sample_included=true',
        bot:GetPlayerID(),o.id,#d.rows,d.dropped,tostring(d.failed==true),d.ended or -999,d.lastActiveAt or -999,
        d.reason or 'observation_timeout',d.positive,d.negative,d.absolute,d.travel,d.maxGap))
    for _,v in ipairs(d.rows) do
        print(string.format('[BOT][HinaLifecycle] revision=HINA-LIFECYCLE-L1 event=frame pid=%d attempt=%d t=%.6f dt=%.6f yaw=%.3f delta=%.3f x=%.3f y=%.3f distance=%.3f travel=%.3f positive=%.3f negative=%.3f absolute=%.3f active=%s owned=%s phase=%s action=%d queued=%d sequence=%s',
            bot:GetPlayerID(),o.id,v.at,v.dt,v.heading,v.delta,v.x,v.y,v.distance,v.travel,v.positive,v.negative,v.absolute,
            tostring(v.active),tostring(v.owned),v.phase,v.action,v.queued,tostring(v.sequence)))
    end
    -- 下一真实订单时刻的已采样区间归旧订单；末步含控制退出后的尾转，失去归属时靠原始帧核对。
    for index,step in ipairs(d.probe.steps) do
        local nextStep=d.probe.steps[index+1]
        local closed=nextStep and nextStep.issued or d.ended or d.at or now
        local positive,negative,absolute,postCompleted,excess,worst=0,0,0,0,0,0
        for _,v in ipairs(d.rows) do
            if v.at>step.issued and v.at<=closed then
                positive=positive+math.max(0,v.delta);negative=negative+math.min(0,v.delta);absolute=absolute+math.abs(v.delta)
                if step.completedAt and v.at>step.completedAt then postCompleted=postCompleted+math.max(0,v.delta) end
                local bound=math.min(step.degrees,756*(v.at-step.issued+0.03334))
                if positive-bound>excess then excess,worst=positive-bound,v.at-step.issued end
            end
        end
        print(string.format('[BOT][HinaLifecycle] revision=HINA-LIFECYCLE-L1 event=order_interval pid=%d attempt=%d step=%d issued=%.6f control_completed=%.6f closed=%.6f closed_by=%s requested=%.3f wanted=%.3f control_angle=%.3f positive=%.3f negative=%.3f absolute=%.3f post_completed_positive=%.3f max_nominal_excess=%.3f worst_u=%.6f exceeds_margin=%s complete_capture=%s attribution=order_interval_not_exclusive_cause',
            bot:GetPlayerID(),o.id,index,step.issued,step.completedAt or -999,closed,nextStep and 'next_order' or d.reason or 'observation_timeout',
            step.degrees,step.goal,step.angle or 0,positive,negative,absolute,postCompleted,excess,worst,tostring(excess>10),
            tostring(d.ended~=nil and d.dropped==0 and not d.failed)))
    end
end
-- D1与动作控制独立：仅准备阶段测试采集，释放任务后仍观察到技能结束，不向策略反馈。
local function ObserveSpinDiagnostic(bot,o,now)
    local d=o.diagnostic
    if not d or d.endedAt or d.lastPoll==now then return end
    d.lastPoll=now
    if not bot:IsAlive() then d.endedAt=now;d.endReason='dead';return end
    local heading=bot:GetFacing()
    if not bot:HasModifier(SPIN) then
        if d.startedAt then
            d.endedAt,d.endReason,d.endHeading=now,'modifier_absent',heading
            d.endDelta=(heading-d.heading+540)%360-180
        end
        return
    end
    if not d.startedAt then
        d.startedAt,d.firstHeading,d.heading,d.at=now,heading,heading,now
        return
    end
    local dt=now-d.at
    local delta=(heading-d.heading+540)%360-180
    d.count=d.count+1;d.signed=d.signed+delta
    if delta>0 then d.positive=d.positive+delta elseif delta<0 then d.negative=d.negative+delta;d.negativeCount=d.negativeCount+1 end
    d.maxGap=math.max(d.maxGap,dt)
    local sample={at=now,heading=heading,delta=delta,remaining=Remaining(bot,SPIN)}
    if not d.first then d.first=sample end
    table.insert(d.tail,sample);if #d.tail>3 then table.remove(d.tail,1) end
    d.at,d.heading=now,heading
end
local function LogSpinDiagnostic(bot,o,now)
    local d=o.diagnostic
    if not d then return end
    print(string.format('[BOT][HinaSpinSampling] revision=HINA-SAMPLING-D1 pid=%d attempt=%d event=summary issued=%.6f first_active=%.6f first_yaw=%.3f last_active=%.6f last_yaw=%.3f ended_observed=%.6f end_delta=%.3f positive_sum=%.3f negative_sum=%.3f signed_sum=%.3f negative_count=%d samples=%d max_gap=%.6f reason=%s',
        bot:GetPlayerID(),o.id,o.issuedAt,d.startedAt or -999,d.firstHeading or -999,d.at or -999,d.heading or -999,
        d.endedAt or -999,d.endDelta or 0,d.positive,d.negative,d.signed,d.negativeCount,d.count,d.maxGap,d.endReason or 'not_observed'))
    local function PrintSample(sample,kind)
        if not sample then return end
        print(string.format('[BOT][HinaSpinSampling] revision=HINA-SAMPLING-D1 pid=%d attempt=%d event=sample kind=%s t=%.6f yaw=%.3f delta=%.3f remaining=%.6f',
            bot:GetPlayerID(),o.id,kind,sample.at,sample.heading,sample.delta,sample.remaining))
    end
    if d.first and (not d.tail[1] or d.first.at<d.tail[1].at) then PrintSample(d.first,'first') end
    for _,sample in ipairs(d.tail) do PrintSample(sample,'last') end
end
function H.Observe(bot)
    if not H.IsHero(bot) then return end
    local d,now=Data(bot),DotaTime()
    local o=d.spinObservation
    if o and o.probeLifecycle then
        local ok=pcall(ObserveProbeLifecycle,bot,o,now)
        if not ok then o.probeLifecycle.failed=true end
    end
    if o and o.diagnostic then
        local ok=pcall(ObserveSpinDiagnostic,bot,o,now)
        if not ok then
            o.diagnostic=nil
            print('[BOT][HinaSpinSampling] revision=HINA-SAMPLING-D1 event=diagnostic_error')
        end
    end
    if not o or now<(o.nextPoll or -90) then return end
    o.nextPoll=now+0.10
    local alive=bot:IsAlive()
    local active=alive and bot:HasModifier(SPIN)
    if active and now<=o.expires then
        o.seen=true
        return
    end
    local index=alive and bot:GetModifierByName(SPIN_BUFF) or -1
    local reason=nil
    if not alive then reason='dead'
    elseif active then reason='observation_timeout'
    elseif index~=nil and index>=0 then reason='buff_observed'
    elseif not o.seen and now>o.confirmUntil then reason='cast_unconfirmed'
    elseif o.seen then
        o.endedAt=o.endedAt or now
        if now-o.endedAt>=0.35 then reason='ended_without_buff' end
    end
    if not reason and now>o.expires then reason='observation_timeout' end
    if not reason then return end
    local stacks=index~=nil and index>=0 and bot:GetModifierStackCount(index) or -1
    print(string.format('[BOT][HinaSpin] revision=HINA-CONTINUOUS-R1 t=%.3f pid=%d attempt=%d event=result reason=%s confirmed=%s stacks=%d exit_reason=%s net_hp=%.1f net_mana=%.1f elapsed=%.3f evidence=own_modifier_and_net_resources',
        now,bot:GetPlayerID(),o.id,reason,tostring(o.seen==true),stacks,o.exitReason or 'still_owned',bot:GetHealth()-o.health,bot:GetMana()-o.mana,now-o.issuedAt))
    local diagnosticOk=pcall(LogSpinDiagnostic,bot,o,now)
    if not diagnosticOk then print('[BOT][HinaSpinSampling] revision=HINA-SAMPLING-D1 event=diagnostic_error') end
    local lifecycleOk=pcall(LogProbeLifecycle,bot,o,now)
    if not lifecycleOk then print('[BOT][HinaLifecycle] revision=HINA-LIFECYCLE-L1 event=diagnostic_error') end
    d.spinObservation=nil
end
local function Survey(bot)
    local d, now = Data(bot), DotaTime()
    if now < d.nextScan then return d.survey end
    local q = {enemies={}, threats={}, friends={bot}, creeps={}, creepThreats={}, towers=TowerSafety.Observe(bot,'hina')}
    -- 仅低频扫描本机可见单位；进攻排除可疑幻象，安全检查保留全部实际威胁。
    for _, e in pairs(bot:GetNearbyHeroes(1600, true, BOT_MODE_NONE)) do
        if Valid(e) then
            table.insert(q.threats, e)
            if Enemy(e) and not J.IsSuspiciousIllusion(e) then table.insert(q.enemies,e) end
        end
    end
    for _, ally in pairs(bot:GetNearbyHeroes(1200, false, BOT_MODE_NONE)) do
        if ally ~= bot and Valid(ally) then table.insert(q.friends,ally) end
    end
    for _, creep in pairs(bot:GetNearbyCreeps(1100, true)) do
        -- 安全判断保留魔免等不可施法的小兵，进攻候选仍用原筛选。
        if Valid(creep) then table.insert(q.creepThreats,creep) end
        if Enemy(creep) then table.insert(q.creeps,creep) end
    end
    d.survey, d.nextScan = q, now + Config.SCAN_INTERVAL
    return q
end
local function SafePoint(bot, point, q)
    return q.towers.available and Geometry.ValidateMovementSegment(bot:GetLocation(),point,q.towers.towers,96)
        and Geometry.ValidateLocalTerrainSegment(bot:GetLocation(),point,true)
end
local function Retreat(bot)
    return bot:GetActiveMode() == BOT_MODE_RETREAT or J.IsTowerEscapeActive(bot)
end
local function Critical(bot)
    return HP(bot) < 0.22 and bot:WasRecentlyDamagedByAnyHero(1.5)
end
local function Release(bot, reason, stopMove)
    local s = bot.THD_Hina
    if not s then return end
    -- 仅停止本控制者尚未被其他指令替换的移动，绝不清除施法或队友任务。
    if s.kind=='spin' then
        if s.phase=='spin_finalize' then SpinLog(bot,s,'final_hold_end',reason,true) end
        if s.phase=='spin_probe_chain_hold' then SpinLog(bot,s,'probe_final_hold_end',reason,true) end
        if stopMove and s.moveAt~=nil and not SpinStop(bot,s,'release_'..reason,false) then
            SpinLog(bot,s,'stop_skipped','ownership_or_lifecycle_changed',true)
        end
        LogSpinTiming(bot,s,reason)
        SpinLog(bot,s,'release',reason,true)
        FinishFarProbe(bot,s,reason)
        if Data(bot).spinObservation then Data(bot).spinObservation.exitReason=reason end
    elseif stopMove and s.moveAt ~= nil and s.moveAt == Data(bot).lastOrder and bot:GetActiveMode() == BOT_MODE_EVASIVE_MANEUVERS
        and not Busy(bot) and not Disabled(bot) and not Airborne(bot)
        and (bot:GetCurrentActionType() == BOT_ACTION_TYPE_MOVE_TO
            or bot:GetCurrentActionType() == BOT_ACTION_TYPE_MOVE_TO_DIRECTLY) then bot:Action_ClearActions(true) end
    Log(bot,'release',reason)
    bot.THD_Hina = nil
    -- 旋转失败只退避旋转候选，不能因此延迟随后出现的开团或逃生机会。
    if s.kind=='spin' then Data(bot).spinRetryAt=DotaTime()+Config.SPIN_RETRY_SECONDS
    else Data(bot).retryAt=DotaTime()+1.0 end
end
-- 到位后若不能直续，就停车等待；不让预算等待变成继续滑行。
local function WaitForSpinBudget(bot,s,reason)
    if s.turn and s.turn.alignedAt and not s.turn.stopAt then
        if not SpinStop(bot,s,reason,false) then Release(bot,'spin_stop_blocked',false);return end
        s.turn.stopAt=DotaTime()
        s.phase,s.readyAt='spin_hold',DotaTime()
        SpinLog(bot,s,'turn_stopped',reason,true)
    end
    SpinBudgetWait(bot,s,reason)
end
function H.IsActive(bot)
    return H.IsHero(bot) and bot.THD_Hina ~= nil and bot:IsAlive()
        and DotaTime() <= bot.THD_Hina.expires
end
function H.OnEnd(bot)
    if not H.IsHero(bot) or not bot.THD_Hina then return false end
    Release(bot,'mode_interrupted',true)
    return true
end
local function Item(bot, name)
    for slot=0,5 do
        local item=bot:GetItemInSlot(slot)
        if item and item:GetName()==name and Ready(item)
            and (name~='item_trinity' or DotaTime()>=(bot.THD_HinaTrinityReadyAt or -90))
            and (name~='item_cyclone' and name~='item_wind_waker'
                or DotaTime()>=(bot.THD_HinaItemReadyAt or -90)) then return item end
    end
end
local function Cast(bot, a, target, point)
    if not Ready(a) or Busy(bot) or Disabled(bot) then return false end
    if a:IsItem() then if bot:IsMuted() then return false end
    elseif bot:IsSilenced() then return false end
    local s=bot.THD_Hina
    if s and s.kind=='combat' and not bot:HasModifier(ULT)
        and (s.phase=='prepare' or (s.phase=='jump_start' and s.jumpPlan and s.jumpPlan.kind=='initiate'))
        and a:GetName()~='ability_thdots_hina04' then
        -- 所有开团前置（含Q、物品与跳入）都保留R蓝量，避免准备完失去核心施放资格。
        local ult=Ability(bot,4)
        if not ult or bot:GetMana()-a:GetManaCost()<ult:GetManaCost() then return false end
    end
    if target and (not Valid(target) or (target~=bot and GetUnitToUnitDistance(bot,target)>a:GetCastRange())) then return false end
    local range=a:GetCastRange()
    -- 两种自定义跳刀服务端范围分别返回99999/0；用实际位移KV保守限距。
    if a:GetName()=='item_nb9ball' then range=Value(a,'AbilityCastRange',999)
    elseif a:GetName()=='item_wanmeitiaoyuezhuangzhi' then range=Value(a,'distance',499) end
    if point and GetUnitToLocationDistance(bot,point)>range then return false end
    if point and (a:GetName()=='item_nb9ball' or a:GetName()=='item_wanmeitiaoyuezhuangzhi')
        and (bot:IsRooted() or Airborne(bot)) then return false end
    local now=DotaTime()
    if now < (Data(bot).orderUntil or -90) then return false end
    if target then bot:Action_UseAbilityOnEntity(a,target)
    elseif point then bot:Action_UseAbilityOnLocation(a,point)
    else bot:Action_UseAbility(a) end
    Data(bot).lastOrder=now
    Data(bot).orderUntil=now+math.max(0.15,a:GetCastPoint()+0.10)
    Actions.Protect(bot,a,math.max(0.15,a:GetCastPoint()+0.10))
    if Trace.ENABLED then pcall(Trace.FinalSite,bot,a,'hina_state:Cast',target and 'Action_UseAbilityOnEntity'
        or point and 'Action_UseAbilityOnLocation' or 'Action_UseAbility',target or point,nil,nil) end
    return true
end
local function ObserveTrinity(bot)
    local d=Data(bot)
    if not d.trinityPendingUntil then return end
    if bot:HasModifier(TRINITY) then
        Log(bot,'trinity_confirmed',d.trinityReason)
        d.trinityPendingUntil=nil
    elseif DotaTime()>d.trinityPendingUntil then
        Log(bot,'trinity_unconfirmed',d.trinityReason)
        d.trinityPendingUntil=nil
    end
end
local function Trinity(bot,q,context,landing)
    ObserveTrinity(bot)
    local d=Data(bot)
    if bot:HasModifier(TRINITY) or d.trinityPendingUntil or Airborne(bot)
        or DotaTime()<(d.trinityRetryAt or -90) then return false end
    local item=Item(bot,'item_trinity')
    if not item then return false end
    local underFire=bot:WasRecentlyDamagedByAnyHero(1.5)
    local near,attackers=0,0
    local center=landing or bot:GetLocation()
    for _,e in ipairs(q.threats) do
        if Valid(e) then
            if Geometry.Distance(center,e:GetLocation())<=600 then near=near+1 end
            if e:GetAttackTarget()==bot then attackers=attackers+1 end
        end
    end
    local reason=nil
    -- 护盾破碎即失去状态抗性：危险入场优先生存，安全展开时留到大招末段。
    if (underFire and HP(bot)<0.45) or (attackers>=2 and HP(bot)<0.65) then reason='survival'
    elseif context=='entry' and near>=2 and HP(bot)<0.70 then reason='entry_pressure'
    elseif context=='ultimate' then
        local remaining=Remaining(bot,ULT)
        if underFire and HP(bot)<0.65 then reason='ultimate_pressure'
        elseif remaining>0.25 and remaining<=2.2 and near>0 then reason='ultimate_finish' end
    end
    if not reason or not Cast(bot,item) then return false end
    d.trinityPendingUntil,d.trinityRetryAt=DotaTime()+0.6,DotaTime()+1
    d.trinityReason=reason
    Log(bot,'trinity_order',reason)
    return true
end
local function Move(bot,s,point,direct)
    local now=DotaTime()
    if Busy(bot) or now < (Data(bot).orderUntil or -90) then return false end
    if direct then bot:Action_MoveDirectly(point) else bot:Action_MoveToLocation(point) end
    s.moveAt,Data(bot).lastOrder=now,now
    return true
end
local function InRange(bot,a,target)
    return Valid(target) and GetUnitToUnitDistance(bot,target)<=a:GetCastRange()
end
local function RescueItem(bot,q)
    local item=Item(bot,'item_ghost_balloon')
    if not item then return false end
    -- 复用共享救援评分；实际下单仍归英雄控制者，不能让共享保护反过来阻塞自身。
    local desire,target=Rescue.Select(bot,item,q.friends,q.threats)
    return desire>0 and target~=nil and Cast(bot,item,target)
end
local function Shield(bot,q,emergency)
    local a=Ability(bot,1)
    if not Ready(a) then return false end
    local curse=Ability(bot,3)
    -- 普通Q不能吃掉下一次E的蓝量；紧急救命仍可越过保蓝限制。
    if not emergency and curse and curse:GetLevel()>0
        and bot:GetMana()-a:GetManaCost()<curse:GetManaCost() then return false end
    local best,score=nil,0
    for _,ally in ipairs(q.friends) do
        if InRange(bot,a,ally) and not ally:IsInvulnerable() and not ally:HasModifier(SHIELD) then
            local threatened=ally:WasRecentlyDamagedByAnyHero(1.5)
            for _,e in ipairs(q.threats) do
                if Valid(e) and e:GetAttackTarget()==ally then threatened=true end
            end
            if threatened and (not emergency or HP(ally)<0.30) then
                local value=(1-HP(ally))*3+(ally==bot and bot:HasModifier(ULT) and 1 or 0)
                -- 万宝槌自施放按附近友军数量扣血，不把群盾当作免费救命。
                local safe=true
                if ally==bot and bot:HasModifier('modifier_item_wanbaochui') then
                    local count=0
                    for _,friend in ipairs(q.friends) do
                        if friend~=bot and Valid(friend) and GetUnitToUnitDistance(bot,friend)<=Value(a,'wanbaochui_radius',600) then count=count+1 end
                    end
                    safe=bot:GetHealth()-count*bot:GetMaxHealth()*0.10>bot:GetMaxHealth()*0.35
                end
                if safe and value>score then best,score=ally,value end
            end
        end
    end
    return best~=nil and Cast(bot,a,best)
end
local function LinkedScore(bot,a,root,q)
    local pool={}
    for _,e in ipairs(q.enemies) do if Enemy(e) then table.insert(pool,e) end end
    for _,e in ipairs(q.creeps) do if Enemy(e) then table.insert(pool,e) end end
    local used={[root]=true}
    local current,score,total=root,(root~=bot and root:IsHero()) and 1 or 0,1
    local maxTargets=Value(a,'max_targets',5)
    local talent=bot:GetAbilityByName('special_bonus_unique_hina_2')
    if talent and talent:GetLevel()>0 then maxTargets=maxTargets+Value(talent,'value',2) end
    -- 按游戏的最近邻链进行可见范围估计，不声称知道雾内连接结果。
    for index=2,maxTargets do
        local best,dist=nil,Value(a,'link_search_radius',500)+1
        for _,e in ipairs(pool) do
            local distance=GetUnitToUnitDistance(current,e)
            if not used[e] and distance<dist then best,dist=e,distance end
        end
        if not best then break end
        used[best],current=true,best
        total=total+1
        if best:IsHero() then score=score+1 end
    end
    return score,total,used
end
local function OffensiveReserve(bot)
    -- E为主要消耗手段，不再固定预留Q+R；只留基础余量和即将可用的大招蓝。
    local reserve=bot:GetMaxMana()*0.12
    local ult=Ability(bot,4)
    if ult and ult:GetLevel()>0 and ult:GetCooldownTimeRemaining()<=8 and not bot:HasModifier(ULT) then
        reserve=math.max(reserve,ult:GetManaCost())
    end
    return reserve
end
local function HarassSafe(bot,q)
    local mode=bot:GetActiveMode()
    return (mode==BOT_MODE_LANING or mode==BOT_MODE_ATTACK) and not Retreat(bot)
        and HP(bot)>=0.35 and SafePoint(bot,bot:GetLocation(),q)
end
local function CurseRefreshable(enemy)
    if not enemy:HasModifier(CURSE) then return true end
    local index=enemy:GetModifierByName(CURSE)
    -- 不把无法读取的敌方modifier时长当成已结束。
    if index==nil or index<0 then return false end
    local remaining=enemy:GetModifierRemainingDuration(index)
    return type(remaining)=='number' and remaining>=0 and remaining<=0.6
end
local function Bonds(bot,q,combat,setupE)
    local a=Ability(bot,2)
    if not Ready(a) then return false end
    local e=Ability(bot,3)
    if setupE and (not Ready(e) or not HarassSafe(bot,q)
        or bot:GetMana()-a:GetManaCost()-e:GetManaCost()<OffensiveReserve(bot)) then return false end
    local best,score,followup=nil,0,nil
    local roots={}
    for _,e in ipairs(q.enemies) do table.insert(roots,e) end
    for _,e in ipairs(q.creeps) do table.insert(roots,e) end
    if combat and HP(bot)>0.65 and bot:WasRecentlyDamagedByAnyHero(1) then table.insert(roots,bot) end
    for _,root in ipairs(roots) do
        if InRange(bot,a,root) and not root:HasModifier(BONDS) and (root==bot or Enemy(root)) then
            local heroes,total,linked=LinkedScore(bot,a,root,q)
            local value=heroes
            local preferred=nil
            if setupE then
                -- 对线允许“一名英雄+兵线”铺W，但必须有立即能接E的可见英雄。
                if heroes>=2 or (heroes>=1 and total>=3) then
                    for _,enemy in ipairs(q.enemies) do
                        if linked[enemy] and Enemy(enemy) and InRange(bot,e,enemy)
                            and not enemy:HasModifier(BONDS) and CurseRefreshable(enemy)
                            and (not preferred or HP(enemy)<HP(preferred)) then preferred=enemy end
                    end
                end
                value=preferred and heroes*3+math.min(total-heroes,3)*0.35 or 0
            elseif root==bot then value=value-0.5 end
            if value>score then best,score,followup=root,value,preferred end
        end
    end
    if best==nil or score<(combat and 1 or 2) or not Cast(bot,a,best) then return false end
    if setupE then
        -- 只短期记录本机选择，不锁定队友；W失败时E仍按普通消耗决策，不等待补单。
        Data(bot).bondFollowup={target=followup,untilAt=DotaTime()+1.2}
        Log(bot,'lane_combo','w_then_e')
    end
    return true
end
local function CombatBonds(bot,s,q)
    local now=DotaTime()
    if s.bondsIssued or now<(s.nextBondsAt or -90) then return false end
    -- 无合适目标不消耗本轮机会；在有界开团任务内每0.25秒重看，发单成功才标记。
    s.nextBondsAt=now+0.25
    if not Bonds(bot,q,true) then return false end
    s.bondsIssued=true
    return true
end
local function Curse(bot,q,combat,killOnly)
    local a=Ability(bot,3)
    if not Ready(a) then return false end
    local best,score=nil,0
    local reserve=OffensiveReserve(bot)
    local proactive=not combat and not killOnly and HarassSafe(bot,q)
    local followup=Data(bot).bondFollowup
    if followup and (DotaTime()>followup.untilAt or not Enemy(followup.target)) then
        Data(bot).bondFollowup=nil;followup=nil
    end
    local radius=Value(a,'radius',120)
    local talent=bot:GetAbilityByName('special_bonus_unique_hina_4')
    if talent and talent:GetLevel()>0 then radius=radius+Value(talent,'value',120) end
    for _,e in ipairs(q.enemies) do
        if Enemy(e) and InRange(bot,a,e) then
            local kill=e:GetHealth()<Value(a,'damage',60)
            local focus=e==bot:GetTarget()
            for _,ally in ipairs(q.friends) do if Valid(ally) and ally:GetAttackTarget()==e then focus=true end end
            if kill or (not killOnly and (combat or focus or proactive) and CurseRefreshable(e)) then
                if combat or kill or bot:GetMana()-a:GetManaCost()>=reserve then
                    local value=(kill and 10 or 0)+(focus and 2 or 0)+(1-HP(e))
                    if e:HasModifier(BONDS) then value=value+1 end
                    if followup and followup.target==e and e:HasModifier(BONDS) then value=value+3 end
                    for _,other in ipairs(q.enemies) do
                        if Enemy(other) and GetUnitToUnitDistance(e,other)<=radius then value=value+1 end
                    end
                    if value>score then best,score=e,value end
                end
            end
        end
    end
    if not best or not Cast(bot,a,best) then return false end
    Data(bot).bondFollowup=nil
    return true
end
local function CombatItems(bot,q,slowOnly)
    if bot:IsMuted() then return false end
    local slow=Item(bot,'item_zaiezhizhurenxing') or Item(bot,'item_jiao_shou')
    if slow then
        local best,score=nil,0
        for _,e in ipairs(q.enemies) do
            if Enemy(e) and InRange(bot,slow,e) then
                local n=0
                for _,other in ipairs(q.enemies) do
                    if Enemy(other) and GetUnitToUnitDistance(e,other)<=Value(slow,'effect_radius',500) then n=n+1 end
                end
                if n>score then best,score=e,n end
            end
        end
        if best and Cast(bot,slow,nil,best:GetLocation()) then return true end
    end
    if slowOnly then return false end
    local flute=Item(bot,'item_bone_flute') or Item(bot,'item_mystia_wings') or Item(bot,'item_brother_sharp')
    if flute and Cast(bot,flute) then return true end
    local scarf=Item(bot,'item_xuenvdeweijin')
    return scarf~=nil and Cast(bot,scarf)
end
local function Engagement(bot,q)
    local a=Ability(bot,4)
    if not Ready(a) or bot:IsSilenced() or Disabled(bot) or Critical(bot) then return nil end
    local targets={}
    local radius=Value(a,'radius',600)
    for _,e in ipairs(q.enemies) do
        if Enemy(e) and GetUnitToUnitDistance(bot,e)<=radius then
            table.insert(targets,e)
        end
    end
    if #targets==0 then return nil end
    local safe=SafePoint(bot,bot:GetLocation(),q)
    local best,bestPriority,nearest=nil,0,math.huge
    for _,target in ipairs(targets) do
        local allies,focus,rescue=0,false,false
        -- 救援与跟进按每个范围内敌人判断，不让最近的无关敌人遮住真正目标。
        for _,ally in ipairs(q.friends) do
            if Valid(ally) and GetUnitToUnitDistance(ally,target)<=900 then
                if ally~=bot and not Disabled(ally) and HP(ally)>0.25 then
                    allies=allies+1
                    if ally:GetAttackTarget()==target
                        and GetUnitToUnitDistance(ally,target)<=ally:GetAttackRange()+300 then focus=true end
                end
                if HP(ally)<0.4 and ally:WasRecentlyDamagedByAnyHero(1.5)
                    and target:GetAttackTarget()==ally then rescue=true end
            end
        end
        local kind,priority=nil,0
        if rescue and HP(bot)>=0.25 and (safe or bot:WasRecentlyDamagedByAnyHero(1)) then
            kind,priority='rescue',3
        elseif allies>=1 and #targets<=allies+2 and HP(bot)>=0.40 and safe and not Retreat(bot) then
            if #targets==1 and focus then kind,priority='single_focus',2
            elseif #targets>=2 then kind,priority='group',1 end
        end
        local distance=GetUnitToUnitDistance(bot,target)
        if kind and (priority>bestPriority or (priority==bestPriority and distance<nearest)) then
            best={target=target,kind=kind,urgent=rescue or focus or distance>radius-80}
            bestPriority,nearest=priority,distance
        end
    end
    return best
end
local function JumpPlan(bot,q,kind)
    if bot:IsRooted() or bot:IsMuted() or Disabled(bot) or Airborne(bot) then return nil end
    local item=Item(bot,'item_nb9ball') or Item(bot,'item_wanmeitiaoyuezhuangzhi')
    if not item or DotaTime()<(bot.THD_HinaJumpReadyAt or -90) then return nil end
    local range=item:GetName()=='item_nb9ball' and Value(item,'AbilityCastRange',999) or Value(item,'distance',499)
    local origin=bot:GetLocation()
    local function SafeLanding(point)
        if not q.towers.available or not Geometry.ValidateLocalTerrainSegment(point,point,true) then return false end
        for _,tower in ipairs(q.towers.towers) do
            if Geometry.Distance(point,tower.center)<tower.radius+96 then return false end
        end
        return true
    end
    local function Coverage(point)
        local n=0
        for _,e in ipairs(q.enemies) do
            if Enemy(e) and Geometry.Distance(point,e:GetLocation())<=Value(Ability(bot,4),'radius',600)-100 then n=n+1 end
        end
        return n
    end
    local best,score=nil,0
    if kind=='escape' then
        if not bot:WasRecentlyDamagedByAnyHero(2) or (HP(bot)>=0.35 and not Retreat(bot)) then return nil end
        local function Nearest(point)
            local nearest=1600
            for _,e in ipairs(q.threats) do if Valid(e) then nearest=math.min(nearest,Geometry.Distance(point,e:GetLocation())) end end
            return nearest
        end
        local old=Nearest(origin)
        for i=0,15 do
            local angle=i*math.pi/8
            local point=origin+Vector(math.cos(angle),math.sin(angle),0)*(range-24)
            local distance=Nearest(point)
            if distance>old+200 and SafeLanding(point) then
                local value=distance
                for _,ally in ipairs(q.friends) do
                    if ally~=bot and Valid(ally) and Geometry.Distance(point,ally:GetLocation())<600 then value=value+100 end
                end
                if value>score then best,score=point,value end
            end
        end
    else
        local ult=Ability(bot,4)
        if HP(bot)<0.5 or Retreat(bot) or bot:IsSilenced()
            or (kind=='initiate' and not Ready(ult))
            or (kind=='reposition' and Remaining(bot,ULT)<0.7) then return nil end
        if kind=='initiate' and bot:GetMana()-item:GetManaCost()<ult:GetManaCost() then return nil end
        local current=Coverage(origin)
        for _,e in ipairs(q.enemies) do
            if Enemy(e) then
                local offset=origin-e:GetLocation()
                local point=e:GetLocation()+offset:Normalized()*200
                local distance=Geometry.Distance(origin,point)
                if distance>=250 and distance<=range-24 and SafeLanding(point) then
                    local count,allies=Coverage(point),0
                    for _,ally in ipairs(q.friends) do
                        if ally~=bot and Valid(ally) and not Disabled(ally) and HP(ally)>0.25
                            and Geometry.Distance(point,ally:GetLocation())<=900 then allies=allies+1 end
                    end
                    if count>=2 and allies>=1 and count<=allies+2
                        and (kind=='initiate' or count>current) then
                        local value=count*1000-distance
                        if value>score then best,score=point,value end
                    end
                end
            end
        end
    end
    return best and {item=item,point=best,kind=kind} or nil
end
local function BeginJump(bot,s,plan)
    local origin=bot:GetLocation()
    if not plan or not Cast(bot,plan.item,nil,plan.point) then return false end
    s.phase,s.jumpOrigin,s.jumpPoint='jump_confirm',origin,plan.point
    s.jumpKind,s.confirmUntil=plan.kind,DotaTime()+0.6
    s.expires=math.max(s.expires,DotaTime()+1)
    Log(bot,'jump_order',plan.kind)
    return true
end
local function SpinSafe(bot,q,pregameTest)
    local function Reject(reason)
        SpinExitDiagnostic(bot,bot.THD_Hina,'unsafe',reason)
        return false
    end
    if bot:HasModifier(ULT) then return Reject('ultimate_active') end
    if Retreat(bot) then return Reject('retreat') end
    if Disabled(bot) then return Reject('disabled') end
    if bot:IsRooted() then return Reject('rooted') end
    if bot:WasRecentlyDamagedByAnyHero(3) then return Reject('recent_hero_damage') end
    if #q.threats>0 then return Reject('visible_enemy_hero') end
    if bot:WasRecentlyDamagedByCreep(2) then return Reject('recent_creep_damage') end
    -- 无关远处小兵不阻止恢复；已仇恨自身或进入近身/攻击距离的小兵仍阻止并中止旋转。
    for _,creep in ipairs(q.creepThreats) do
        if Valid(creep) then
            if creep:GetAttackTarget()==bot then return Reject('creep_attacking_self') end
            if GetUnitToUnitDistance(bot,creep)<=math.max(400,creep:GetAttackRange()+128) then return Reject('creep_nearby') end
        end
    end
    local mode=bot:GetActiveMode()
    local test=GetGameState()==GAME_STATE_PRE_GAME
        and (pregameTest or (bot.THD_Hina and bot.THD_Hina.pregameTest))
    -- 不借安全恢复打断游走、推进、守塔、取符等已选任务。
    if not test and mode~=BOT_MODE_NONE and mode~=BOT_MODE_LANING and mode~=BOT_MODE_FARM
        and not (mode==BOT_MODE_EVASIVE_MANEUVERS and bot.THD_Hina and bot.THD_Hina.kind=='spin') then return Reject('mode_'..tostring(mode)) end
    if bot:GetAttackTarget()~=nil then return Reject('attack_target_present') end
    if not q.towers.available then return Reject('tower_data_unavailable') end
    local location=bot:GetLocation()
    local safe,reason=Geometry.ValidateMovementSegment(location,location,q.towers.towers,96)
    if not safe then return Reject('current_tower_'..(reason or 'unsafe')) end
    safe,reason=Geometry.ValidateLocalTerrainSegment(location,location,true)
    if not safe then return Reject('current_terrain_'..(reason or 'unsafe')) end
    return true
end

function H.GetDesire(bot)
    if not H.IsHero(bot) then return 0 end
    H.Observe(bot)
    local now=DotaTime()
    if not bot:IsAlive() then Release(bot,'dead',false);return 0 end
    local s=bot.THD_Hina
    if s and now>s.expires then Release(bot,'timeout',true);s=nil end
    if s then
        local q=Survey(bot)
        if s.phase=='jump_confirm' then return 1.01 end
        if s.kind=='spin' and not SpinSafe(bot,q) then Release(bot,'spin_unsafe',true);return 0 end
        if s.kind=='spin' then
            SampleSpinPosition(bot,s)
            RecordSpinCallback(s,'desire_query')
            ObserveSpinFacing(bot,s)
            if s.spinConfirmed and not bot:HasModifier(SPIN) then Release(bot,'spin_finished',true);return 0 end
            if s.origin and (GetUnitToLocationDistance(bot,s.origin)>(s.capacityProbe and Config.SPIN_TOTAL_TRAVEL_LIMIT or Config.SPIN_MAX_DISPLACEMENT)
                or (s.totalTravel or 0)>Config.SPIN_TOTAL_TRAVEL_LIMIT) then Release(bot,'spin_travel_limit',true);return 0 end
            if bot:NumQueuedActions()>0 then Release(bot,'spin_foreign_queue',false);return 0 end
            SpinLog(bot,s,'sample','ownership',false)
            if not s.started and (Busy(bot) or Actions.Protected(bot,'hina')) then
                Release(bot,'spin_candidate_preempted',false);return 0
            end
            -- 已取得且安全的短转身任务独占；未取得的候选仍正常参加模式选择。
            return (s.started or s.pregameTest) and 1.01 or 0.98
        end
        if s.kind=='combat' and Critical(bot) and not Busy(bot) and not Airborne(bot) then
            Release(bot,'lethal_retreat',false);return 0
        end
        -- 只为已提交短施法窗口使用独占余量；普通持续任务仍让出紧急撤退。
        if Busy(bot) or now<(Data(bot).orderUntil or -90) or Airborne(bot) then return 1.01 end
        return s.kind=='spin' and 0.98 or 0.99
    end
    if now<Data(bot).retryAt or Busy(bot) or Disabled(bot) or Actions.Protected(bot)
        or J.IsTowerEscapeActive(bot) then return 0 end
    local q=Survey(bot)
    local escape=JumpPlan(bot,q,'escape')
    if escape then
        bot.THD_Hina={kind='escape',phase='jump_start',jumpPlan=escape,expires=now+1,acquireUntil=now+0.45}
        return 1.01
    end
    local engage=Engagement(bot,q)
    if engage then
        bot.THD_Hina={kind='combat',phase='prepare',target=engage.target,expires=now+1.5,acquireUntil=now+0.45}
        return 0.99
    end
    local jump=JumpPlan(bot,q,'initiate')
    if jump then
        bot.THD_Hina={kind='combat',phase='jump_start',jumpPlan=jump,expires=now+1.5,acquireUntil=now+0.45}
        return 0.99
    end
    -- -1:15后的首个安全回调申请一次；允许满血满蓝及准备阶段取符模式，危险仍让行。
    local pregameTest=Config.SPIN_PREGAME_TEST_ENABLED and GetGameState()==GAME_STATE_PRE_GAME
        and now>=Config.SPIN_PREGAME_TEST_AT
        and now<Config.SPIN_PREGAME_TEST_AT+Config.SPIN_PREGAME_TEST_WINDOW
        and not Data(bot).pregameSpinAttempted
    if Ready(Ability(bot,5)) and not bot:IsSilenced() and not bot:HasModifier(SPIN)
        and not bot:HasModifier(SPIN_BUFF) and not Data(bot).spinObservation
        and now>=(Data(bot).spinRetryAt or -90)
        and (pregameTest or HP(bot)<0.8 or bot:GetMana()<bot:GetMaxMana()*0.8)
        and SpinSafe(bot,q,pregameTest) then
        local d=Data(bot)
        if pregameTest then d.pregameSpinAttempted=true end
        d.spinSequence=(d.spinSequence or 0)+1
        local acquire=pregameTest and 2.0 or Config.SPIN_ACQUIRE_SECONDS
        bot.THD_Hina={kind='spin',phase='spin_acquire',id=d.spinSequence,candidateOrigin=bot:GetLocation(),
            expires=now+acquire,acquireUntil=now+acquire,pregameTest=pregameTest,
            -- C1用于正常安全恢复旋转；准备阶段自动触发由独立开关控制。
            farProbe=Config.SPIN_CONTINUOUS_ENABLED or (pregameTest and Config.SPIN_FAR_PROBE_ENABLED),
            capacityProbe=Config.SPIN_CONTINUOUS_ENABLED or (pregameTest and Config.SPIN_FAR_PROBE_ENABLED and Config.SPIN_CAPACITY_ENABLED==true)}
        SpinLog(bot,bot.THD_Hina,'candidate',pregameTest and 'pregame_observation' or 'safe_recovery',true)
        return pregameTest and 1.01 or 0.98
    end
    return 0
end

local function SpinTurnPrediction(bot,degrees,slow)
    local model=Data(bot).spinTurnModel
    local speed=bot:GetCurrentMovementSpeed()
    local fresh=model and DotaTime()-model.at<=Config.SPIN_MODEL_FRESH_SECONDS and model.rate>0
        and math.abs(speed-model.moveSpeed)<=math.max(30,model.moveSpeed*0.30)
    if not fresh then return Config.SPIN_MODEL_DEFAULT_TURN,nil end
    local rate=slow and (model.slowRate or model.rate) or model.rate
    return math.max(0.03,math.min(0.60,degrees/rate)),model
end
-- 预测两步仅比较时间/路程收益；虚拟匀速转角不能成为实际发单的安全凭据。
local function ForecastSpinPair(bot,s,first,defer,frame,rate)
    local now=DotaTime()
    local firstTicks=math.max(1,math.ceil((first/rate)/frame))
    if firstTicks>30 then return nil end
    local firstDuration=firstTicks*frame
    local origin,heading=bot:GetLocation(),bot:GetFacing()
    local function Point(from,angle)
        return from+Vector(math.cos(math.rad(angle)),math.sin(math.rad(angle)),0)*Config.SPIN_GUIDE_DISTANCE
    end
    local firstPoint=Point(origin,heading+first)
    if Geometry.Distance(firstPoint,s.origin)>Config.SPIN_MAX_DISPLACEMENT then return nil end
    local best=nil
    -- 最多9个第二步时点；只做小数组与几何运算，不查单位或地形。
    for index=0,8 do
        local secondAt=defer+firstDuration+index*frame
        local used=0
        for _,sample in ipairs(s.angleHistory or {}) do
            if sample.at>=now+secondAt-Config.SPIN_ANGLE_WINDOW then used=used+sample.angle end
        end
        for tick=1,firstTicks do
            if defer+tick*frame>=secondAt-Config.SPIN_ANGLE_WINDOW then used=used+first/firstTicks end
        end
        local second=math.floor(math.min(Config.SPIN_STEP_DEGREES,Config.SPIN_ANGLE_LIMIT-Config.SPIN_ANGLE_RESERVE-used))
        while second>=Config.SPIN_MIN_STEP_DEGREES
            and Geometry.Distance(Point(firstPoint,heading+first+second),s.origin)>Config.SPIN_MAX_DISPLACEMENT do second=second-5 end
        if second>=Config.SPIN_MIN_STEP_DEGREES then
            local finish=secondAt+math.max(1,math.ceil((second/rate)/frame))*frame
            local total=first+second
            if finish+Config.SPIN_FINAL_SAMPLE_MARGIN<=Remaining(bot,SPIN)
                and (not best or total/finish>best.total/best.finish) then
                best={total=total,finish=finish,first=first,second=second}
            end
        end
    end
    return best
end
local function PlanSpinLookahead(bot,s,degrees)
    if not Config.SPIN_LOOKAHEAD_ENABLED then return false end
    if degrees>Config.SPIN_LOOKAHEAD_LOW_MAX or degrees<Config.SPIN_MIN_STEP_DEGREES
        or s.planStep==s.turns or (s.planEvaluations or 0)>=Config.SPIN_LOOKAHEAD_MAX_EVALUATIONS
        or (s.planWaits or 0)>=Config.SPIN_LOOKAHEAD_MAX_WAITS then return false end
    local _,model=SpinTurnPrediction(bot,degrees,false)
    local frame=s.poseGap or 0
    if not model or model.samples<3 or frame<0.02 or frame>0.05
        or (s.planWaitTotal or 0)+frame>Config.SPIN_LOOKAHEAD_TOTAL_WAIT
        or (s.totalTravel or 0)+2*Config.SPIN_GUIDE_DISTANCE>Config.SPIN_TOTAL_TRAVEL_LIMIT then return false end
    -- 只在已有安静位置证据时计划一帧停车，不能把真实滑行误当可以立即续步。
    local w=s.positionWindow
    if not w or w.samples<3 or w.at-w.since<0.06 or w.delta>Config.SPIN_STOP_POSITION_DELTA
        or Geometry.Distance(bot:GetLocation(),w.anchor)>0.5
        or not (bot:GetCurrentActionType()==BOT_ACTION_TYPE_IDLE or bot:GetCurrentActionType()==BOT_ACTION_TYPE_NONE) then return false end
    s.planStep=s.turns;s.planEvaluations=(s.planEvaluations or 0)+1
    local futureUsed=0
    for _,sample in ipairs(s.angleHistory or {}) do
        if sample.at>=DotaTime()+frame-Config.SPIN_ANGLE_WINDOW then futureUsed=futureUsed+sample.angle end
    end
    local nextDegrees=math.floor(math.min(Config.SPIN_LOOKAHEAD_TARGET_MAX,Config.SPIN_ANGLE_LIMIT-Config.SPIN_ANGLE_RESERVE-futureUsed))
    if nextDegrees<Config.SPIN_LOOKAHEAD_TARGET_MIN then
        print(string.format('[BOT][HinaSpinPlan] revision=HINA-SPIN-R14 pid=%d attempt=%d t=%.3f event=reject reason=insufficient_next_angle now_angle=%d next_angle=%d',
            bot:GetPlayerID(),s.id,DotaTime(),degrees,nextDegrees))
        return false
    end
    local rate=model.slowRate or model.rate
    local immediate=ForecastSpinPair(bot,s,degrees,0,frame,rate)
    local delayed=ForecastSpinPair(bot,s,nextDegrees,frame,frame,rate)
    local wait=immediate and delayed and delayed.total>=immediate.total+Config.SPIN_LOOKAHEAD_MIN_GAIN
        and delayed.total/delayed.finish>=immediate.total/immediate.finish
        and delayed.finish<=immediate.finish+frame+0.001
    print(string.format('[BOT][HinaSpinPlan] revision=HINA-SPIN-R14 pid=%d attempt=%d t=%.3f event=evaluate wait=%s now_angle=%d next_angle=%d now_pair=%.1f next_pair=%.1f now_finish=%.3f next_finish=%.3f planned_travel=%.1f frame=%.4f',
        bot:GetPlayerID(),s.id,DotaTime(),tostring(wait==true),degrees,nextDegrees,immediate and immediate.total or -1,
        delayed and delayed.total or -1,immediate and immediate.finish or -1,delayed and delayed.finish or -1,2*Config.SPIN_GUIDE_DISTANCE,frame))
    if not wait then return false end
    WaitForSpinBudget(bot,s,'one_frame_lookahead')
    if bot.THD_Hina~=s then return true end
    s.lookahead={at=DotaTime(),location=bot:GetLocation(),frame=frame,
        sequence=bot.THD_ActionSequence,lastOrder=Data(bot).lastOrder}
    s.planWaits=(s.planWaits or 0)+1
    return true
end
local function StopFarProbe(bot,s,reason)
    local p=s.probe
    if s.moveAt and not SpinStop(bot,s,reason,false) then Release(bot,'probe_stop_blocked',false);return end
    p.stopAt,p.stopTravel,p.stopAngle,p.stopReason=DotaTime(),p.travel,p.positive,reason
    p.stopHeading,p.stopLocation=bot:GetFacing(),bot:GetLocation()
    p.stopSequence,p.stopOrder=bot.THD_ActionSequence,Data(bot).lastOrder
    s.phase,s.readyAt='spin_probe_settle',DotaTime()
    SpinLog(bot,s,'probe_stop',reason,true)
end
local function StopProbeChainStep(bot,s,reason)
    local step=s.probe.currentStep
    StopFarProbe(bot,s,reason)
    if bot.THD_Hina~=s then return end
    local p=s.probe
    step.stopAt,step.stopTravel,step.stopAngle=p.stopAt,p.travel-step.travelStart,p.positive-step.angleStart
    step.stopLocation,step.stopReason=bot:GetLocation(),reason
    step.stopHeading=bot:GetFacing()
    s.phase='spin_probe_chain_turn'
end
local function HoldProbeChain(bot,s,reason)
    -- 只从已停车的步间进入保持，最终层数不混入普通模式释放后的额外转向。
    s.probe.holdReason=reason
    s.phase='spin_probe_chain_hold'
    s.expires=DotaTime()+Remaining(bot,SPIN)+0.35
    SpinLog(bot,s,'probe_final_hold_start',reason,true)
end
local function ChooseProbe85(bot,s,now,used,index)
    local p=s.probe
    local remaining=Remaining(bot,SPIN)
    local lower=ProbeModel.RewardLower(p)
    if lower>=Config.SPIN_PROBE85_TARGET then return nil,nil,'reward_target_reached' end
    local wanted=math.max(4,math.min(150,Config.SPIN_PROBE85_TARGET+Config.SPIN_PROBE85_PLAN_MARGIN-(p.plannedAngle or 0)))
    local choices={wanted,math.min(wanted,120),math.min(wanted,60)}
    -- 首单仍固定150远点，保留N1既有触发契约；不能因暖机预算不足改成未采集的首单。
    if p.updates==0 then choices={wanted} end
    local seen,first={},nil
    for _,degrees in ipairs(choices) do
        if not seen[degrees] then
            seen[degrees]=true
            local result=ProbeModel.Evaluate(p,now,degrees,Config.SPIN_ANGLE_RESERVE,Config.SPIN_ANGLE_LIMIT)
            local duration=result.model.seconds or Config.SPIN_NO_PROGRESS_SECONDS
            if p.modelUncertain then duration=math.max(duration,Config.SPIN_NO_PROGRESS_SECONDS,p.slowestTurn or 0)+2/30 end
            local full=used+degrees+Config.SPIN_ANGLE_RESERVE<=Config.SPIN_ANGLE_LIMIT
            local phaseOK=s.lastCallback=='ability' or s.lastCallback=='item'
            local discrete=result.admit and phaseOK and GetGameState()==GAME_STATE_PRE_GAME
            result.admit=discrete
            if not phaseOK then result.reason='callback_phase_unknown' end
            if remaining>=duration+Config.SPIN_FINAL_SAMPLE_MARGIN then
                first=first or result
                if full or discrete then
                    ProbeModel.Note(p,result,index,remaining,lower)
                    return degrees,result,nil
                end
            end
        end
    end
    if first then ProbeModel.Note(p,first,index,remaining,lower);return nil,first,'angle_budget' end
    return nil,nil,'remaining_time_for_settlement'
end
local function RunEarlyStopChain(bot,s,q)
    local now=DotaTime()
    if not s.probe then
        s.probe={sequenceProbe=true,started=now,origin=bot:GetLocation(),updates=0,completed=0,steps={},samples={},dropped=0,
            travel=0,positive=0,negative=0,maxRadius=0,maxGap=0,
            stopSequence=bot.THD_ActionSequence,stopOrder=Data(bot).lastOrder,
            probe85=Config.SPIN_PROBE85_ENABLED==true and s.pregameTest==true,goalBase=bot:GetFacing(),plannedAngle=0}
        s.phase='spin_probe_chain_next'
        RecordFarProbe(bot,s)
        AttachProbeLifecycle(bot,s)
        SpinLog(bot,s,'probe_start','bounded_150_degree_chain',true)
    end
    local p=s.probe
    RecordFarProbe(bot,s)
    if p.probe85 then
        if bot:HasModifier('modifier_windrunner_focusfire') or bot:HasModifier('modifier_razor_static_link') then
            p.modelUncertain=p.modelUncertain or 'native_triple_speed_modifier'
        end
        local ok=pcall(ProbeModel.Audit,p,now)
        if not ok then p.modelUncertain=p.modelUncertain or 'model_audit_error' end
    end
    if now-p.started>=Config.SPIN_FAR_PROBE_TOTAL_SECONDS then Release(bot,'chain_time_limit',true);return end
    if p.travel>Config.SPIN_FAR_PROBE_TRAVEL then Release(bot,'chain_travel_limit',true);return end
    local step=p.currentStep
    if s.phase=='spin_probe_chain_move' then
        if p.sequence~=bot.THD_ActionSequence or s.moveAt~=Data(bot).lastOrder then Release(bot,'chain_external_order',false);return end
        local action=bot:GetCurrentActionType()
        if action~=BOT_ACTION_TYPE_IDLE and action~=BOT_ACTION_TYPE_NONE and action~=BOT_ACTION_TYPE_MOVE_TO_DIRECTLY then
            Release(bot,'chain_external_action',false);return
        end
        if Geometry.Distance(bot:GetLocation(),step.origin)>Config.SPIN_STEP_TRAVEL_LIMIT then
            StopProbeChainStep(bot,s,'chain_step_travel');return
        end
        if step.firstChangeAt then StopProbeChainStep(bot,s,'first_positive_turn');return end
        if now-step.issued>=Config.SPIN_FAR_PROBE_SECONDS then StopProbeChainStep(bot,s,'no_turn_start');return end
        local reserve=math.max(bot:GetCurrentMovementSpeed(),s.positionWindow.speed)*math.max(1/30,s.poseGap or 0)+1
        if p.travel+reserve>Config.SPIN_FAR_PROBE_TRAVEL then StopProbeChainStep(bot,s,'next_frame_budget');return end
        return -- 每步只有一个订单，未观测到角变也不重发。
    end
    if p.stopSequence~=bot.THD_ActionSequence or p.stopOrder~=Data(bot).lastOrder then
        Release(bot,'chain_wait_external_order',false);return
    end
    if s.phase=='spin_probe_chain_hold' then
        local action=bot:GetCurrentActionType()
        if action~=BOT_ACTION_TYPE_IDLE and action~=BOT_ACTION_TYPE_NONE then Release(bot,'chain_hold_external_action',false)
        elseif step and step.stopLocation and Geometry.Distance(bot:GetLocation(),step.stopLocation)>Config.SPIN_STOP_POSITION_DELTA then
            Release(bot,'chain_hold_position_drift',false)
        end
        return
    end
    if s.phase=='spin_probe_chain_turn' then
        local w=s.positionWindow
        local quiet=now>step.stopAt and w.at>step.stopAt and w.samples>=2
            and w.delta<=Config.SPIN_STOP_POSITION_DELTA and now-w.at<=Config.SPIN_STOP_SAMPLE_MAX_AGE
            and Geometry.Distance(bot:GetLocation(),step.stopLocation)<=Config.SPIN_STOP_POSITION_DELTA
            and (bot:GetCurrentActionType()==BOT_ACTION_TYPE_IDLE or bot:GetCurrentActionType()==BOT_ACTION_TYPE_NONE)
        local required=step.index==#Config.SPIN_FAR_PROBE_SEQUENCE and 2 or 1
        if p.probe85 then required=ProbeModel.RewardLower(p)>=Config.SPIN_PROBE85_TARGET and 2 or 1 end
        if quiet and (step.alignedSamples or 0)>=required and (not p.probe85 or ProbeModel.CanComplete(p)) then
            step.completed,step.completedAt=true,now
            p.completed=p.completed+1
            p.slowestTurn=math.max(p.slowestTurn or 0,step.alignedAt-step.issued)
            print(string.format('[BOT][HinaFarProbe] revision=HINA-150-EARLY-STOP-CHAIN-D1 event=step_complete pid=%d attempt=%d step=%d t=%.6f requested=%.3f actual=%.3f travel=%.3f aligned_at=%.6f',
                bot:GetPlayerID(),s.id,step.index,now,step.degrees,step.angle or 0,step.travel or 0,step.alignedAt))
            if step.stopReason~='first_positive_turn' then Release(bot,'chain_step_protected_stop',false);return end
            if (p.probe85 and ProbeModel.RewardLower(p)>=Config.SPIN_PROBE85_TARGET)
                or (not p.probe85 and p.completed==#Config.SPIN_FAR_PROBE_SEQUENCE) then
                if Config.SPIN_FAR_PROBE_KEEP_TO_END then HoldProbeChain(bot,s,p.probe85 and 'reward_target_reached' or 'step_cap_reached') else Release(bot,'chain_completed',false) end
                return
            end
            s.phase='spin_probe_chain_next'
        elseif now-step.stopAt>Config.SPIN_NO_PROGRESS_SECONDS then Release(bot,'chain_step_not_completed',false);return
        else return end
    end
    if s.phase~='spin_probe_chain_next' then Release(bot,'chain_unknown_phase',true);return end
    local index=p.completed+1
    if index>(p.probe85 and Config.SPIN_PROBE85_MAX_ORDERS or Config.SPIN_FAR_PROBE_MAX_UPDATES) then
        if p.probe85 then HoldProbeChain(bot,s,'order_safety_cap') else Release(bot,'chain_order_limit',false) end
        return
    end
    local action=bot:GetCurrentActionType()
    if action~=BOT_ACTION_TYPE_IDLE and action~=BOT_ACTION_TYPE_NONE then Release(bot,'chain_wait_external_action',false);return end
    if step and step.stopLocation and Geometry.Distance(bot:GetLocation(),step.stopLocation)>Config.SPIN_STOP_POSITION_DELTA then
        Release(bot,'chain_wait_position_drift',false);return
    end
    local degrees=Config.SPIN_FAR_PROBE_SEQUENCE[index]
    if not p.probe85 and Config.SPIN_FAR_PROBE_KEEP_TO_END and Remaining(bot,SPIN)<math.max(Config.SPIN_MODEL_DEFAULT_TURN,p.slowestTurn or 0)+Config.SPIN_FINAL_SAMPLE_MARGIN then
        HoldProbeChain(bot,s,'remaining_time_for_settlement');return
    end
    local used=SpinAngleUsed(s,now)
    local discrete
    if p.probe85 then
        local reason
        local ok
        ok,degrees,discrete,reason=pcall(ChooseProbe85,bot,s,now,used,index)
        if not ok then p.modelUncertain=p.modelUncertain or 'planner_error';HoldProbeChain(bot,s,'planner_error');return end
        if not degrees then
            if reason=='angle_budget' then
                ObserveOverlapShadow(bot,s,now,discrete.degrees,used)
                if p.waitStep~=index then
                    p.waitStep,p.waitAt=index,now
                    print(string.format('[BOT][HinaFarProbe] revision=HINA-150-EARLY-STOP-CHAIN-D1 event=chain_wait pid=%d attempt=%d step=%d t=%.6f reason=probe85_budget used=%.3f required=%.3f',
                        bot:GetPlayerID(),s.id,index,now,used,discrete.degrees))
                end
            else HoldProbeChain(bot,s,reason) end
            return
        end
    end
    ObserveOverlapShadow(bot,s,now,degrees,used)
    -- O2只放行本帧完整未来窗口已通过的准备阶段探针；历史/诊断失效仍走原完整预留。
    local fullBudget=used+degrees+Config.SPIN_ANGLE_RESERVE<=Config.SPIN_ANGLE_LIMIT
    local shadow=p.overlapShadow
    local candidate=shadow and shadow.rows[#shadow.rows]
    local overlapBudget=s.pregameTest==true and GetGameState()==GAME_STATE_PRE_GAME
        and shadow and not shadow.failed and shadow.dropped==0
        and candidate and candidate.at==now and candidate.step==index and candidate.degrees==degrees
        and candidate.valid and candidate.admit
    if p.probe85 then overlapBudget=discrete and discrete.admit end
    if not fullBudget and not overlapBudget then
        if p.waitStep~=index then
            p.waitStep=index
            p.waitAt=now
            print(string.format('[BOT][HinaFarProbe] revision=HINA-150-EARLY-STOP-CHAIN-D1 event=chain_wait pid=%d attempt=%d step=%d t=%.6f reason=angle_budget used=%.3f required=%.3f',
                bot:GetPlayerID(),s.id,index,now,used,degrees))
        end
        return -- 上一步已停车，预算等待期间不继续平移。
    end
    local location,heading=bot:GetLocation(),bot:GetFacing()
    local reserve=math.max(bot:GetCurrentMovementSpeed(),s.positionWindow.speed)*math.max(1/30,s.poseGap or 0)+1
    if p.travel+reserve>Config.SPIN_FAR_PROBE_TRAVEL or (s.totalTravel or 0)+reserve>Config.SPIN_TOTAL_TRAVEL_LIMIT
        or Geometry.Distance(location,s.origin)+reserve>Config.SPIN_MAX_DISPLACEMENT then
        if Config.SPIN_FAR_PROBE_KEEP_TO_END then HoldProbeChain(bot,s,'next_step_travel_budget') else Release(bot,'chain_next_step_budget',false) end
        return
    end
    -- 独立连续目标基准，避免284.999度被整数读成284后把下一段也丢掉1度。
    local goal=p.probe85 and (p.goalBase+p.plannedAngle+degrees)%360 or (heading+degrees)%360
    local point=location+Vector(math.cos(math.rad(goal)),math.sin(math.rad(goal)),0)*Config.SPIN_FAR_PROBE_DISTANCE
    if not SafePoint(bot,point,q) then Release(bot,'chain_path_unsafe',false);return end
    if not Move(bot,s,point,true) then Release(bot,'chain_order_unavailable',false);return end
    Actions.NoteIssued(bot,'hina_early_stop_chain',nil,point)
    print(string.format('[BOT][HinaOverlapBudget] revision=HINA-OVERLAP-O2 event=order pid=%d attempt=%d step=%d t=%.6f budget=%s full_used=%.3f peak_with_margin=%.3f worst_u=%.6f candidate_reason=%s evidence=order_call_only',
        bot:GetPlayerID(),s.id,index,now,fullBudget and 'full_reserve' or (p.probe85 and 'discrete_overlap' or 'dynamic_overlap'),used,
        (p.probe85 and fullBudget) and used+degrees+Config.SPIN_ANGLE_RESERVE or (discrete and discrete.peak or (candidate and candidate.peak+10 or -1)),
        discrete and discrete.worst/30 or (candidate and candidate.worst or -1),
        discrete and discrete.reason or (candidate and candidate.reason or 'unavailable')))
    local previous=p.currentStep
    step={index=index,degrees=degrees,goal=goal,issued=now,origin=location,angleStart=p.positive,travelStart=p.travel,startHeading=heading,
        handoffGap=previous and previous.alignedAt and now-previous.alignedAt or nil,budgetWait=p.waitAt and now-p.waitAt or 0}
    if p.probe85 then
        step.model=ProbeModel.Predict(degrees);step.signedStart=p.positive+p.negative
        p.plannedAngle=p.plannedAngle+degrees
    end
    p.waitAt=nil
    p.steps[#p.steps+1]=step;p.currentStep=step
    p.updates=p.updates+1;p.sequence=bot.THD_ActionSequence
    p.target,p.goal,p.orderOrigin=point,goal,location
    s.turnPoint,s.desiredFacing,s.phase=point,goal,'spin_probe_chain_move'
    print(string.format('[BOT][HinaFarProbe] revision=HINA-150-EARLY-STOP-CHAIN-D1 event=order pid=%d attempt=%d step=%d t=%.6f requested=%.3f facing=%.3f wanted=%.3f x=%.3f y=%.3f target_x=%.3f target_y=%.3f used=%.3f handoff_gap=%.6f reserve_distance=%.3f evidence=order_call_only',
        bot:GetPlayerID(),s.id,index,now,degrees,heading,goal,location.x,location.y,point.x,point.y,used,step.handoffGap or -1,reserve))
end
local function HoldCapacityProbe(bot,s,reason)
    StopFarProbe(bot,s,reason)
    if bot.THD_Hina~=s then return end
    s.probe.holdReason=reason
    s.phase='spin_capacity_hold'
    s.expires=DotaTime()+Remaining(bot,SPIN)+0.35
    SpinLog(bot,s,'probe_final_hold_start',reason,true)
end
local function CapacityShortRisk(bot,s,q,location)
    local p=s.probe
    local now=DotaTime()
    local previous,previousAt=p.riskLocation,p.riskAt
    if previousAt and now==previousAt then return true end
    p.riskLocation,p.riskAt=location,now
    if not previous then return true end
    local dt=now-previousAt
    local distance=Geometry.Distance(previous,location)
    local function Reject(reason,stage,target,reserve)
        SpinExitDiagnostic(bot,s,'short_motion',reason,string.format('stage=%s delta=%.4f dt=%.6f speed=%.3f reserve=%.3f from_x=%.2f from_y=%.2f x=%.2f y=%.2f check_x=%.2f check_y=%.2f',
            stage,distance,dt,dt>0 and distance/dt or -1,reserve,previous.x,previous.y,location.x,location.y,target.x,target.y))
        return false,reason
    end
    if dt<=0 or dt>Config.SPIN_ANGLE_MAX_GAP then return Reject('observation_gap','sample',location,0) end
    -- 静止时不投射朝向/旧目标/新引导方向。API移速只留给原累计路程预算，不推定实际平移。
    if distance<=0.01 then return true end
    if not q.towers.available then return Reject('tower_data_unavailable','observed',location,0) end
    local direction=Vector(location.x-previous.x,location.y-previous.y,0):Normalized()
    local reserve=2*(distance/dt)*math.max(1/30,dt)+2
    local shortPoint=location+direction*reserve
    -- 只检查已经观测到的位移段及同向短程延伸，不要求任何转向引导点可达。
    local function Check(origin,target,stage)
        local safe,reason=Geometry.ValidateMovementSegment(origin,target,q.towers.towers,96)
        if not safe then return Reject('tower_'..(reason or 'unsafe'),stage,target,reserve) end
        safe,reason=Geometry.ValidateLocalTerrainSegment(origin,target,true)
        if not safe then return Reject('terrain_'..(reason or 'unsafe'),stage,target,reserve) end
        return true
    end
    local safe,reason=Check(previous,location,'observed')
    if not safe then return false,reason end
    safe,reason=Check(location,shortPoint,'projected_actual')
    if not safe then return false,reason end
    return true
end
local function RunCapacityProbe(bot,s,q)
    local now=DotaTime()
    if not s.probe then
        s.probe={capacityProbe=true,sequenceProbe=true,started=now,origin=bot:GetLocation(),updates=0,completed=0,
            steps={},samples={},dropped=0,travel=0,positive=0,negative=0,maxRadius=0,maxGap=0,lastProgressAt=now}
        s.phase='spin_capacity_run'
        RecordFarProbe(bot,s)
        AttachProbeLifecycle(bot,s)
        SpinLog(bot,s,'probe_start','continuous_capacity_angle240',true)
    end
    local p=s.probe
    RecordFarProbe(bot,s)
    if s.phase=='spin_capacity_hold' then
        if p.stopSequence~=bot.THD_ActionSequence or p.stopOrder~=Data(bot).lastOrder then
            Release(bot,'capacity_hold_external_order',false)
        elseif bot:GetCurrentActionType()~=BOT_ACTION_TYPE_IDLE and bot:GetCurrentActionType()~=BOT_ACTION_TYPE_NONE then
            Release(bot,'capacity_hold_external_action',false)
        end
        return
    end
    if p.updates>0 and (p.sequence~=bot.THD_ActionSequence or s.moveAt~=Data(bot).lastOrder) then
        Release(bot,'capacity_external_order',false);return
    end
    local action=bot:GetCurrentActionType()
    if action~=BOT_ACTION_TYPE_IDLE and action~=BOT_ACTION_TYPE_NONE and action~=BOT_ACTION_TYPE_MOVE_TO_DIRECTLY then
        Release(bot,'capacity_external_action',false);return
    end
    if p.positive>(p.progressAngle or 0)+1 then p.lastProgressAt=now;p.progressAngle=p.positive end
    -- 只保留整体路程预算；不逐步要求到位、停车或单步位移26，首步150，后续保持已验证的165度引导。
    local w=s.positionWindow
    local reserve=2*math.max(bot:GetCurrentMovementSpeed(),w and w.speed or 0)*math.max(1/30,s.poseGap or 0)+2
    if (s.totalTravel or p.travel)+reserve>=Config.SPIN_TOTAL_TRAVEL_LIMIT then HoldCapacityProbe(bot,s,'capacity_travel_reserve');return end
    if Remaining(bot,SPIN)<=Config.SPIN_FINAL_SAMPLE_MARGIN+Config.SPIN_CAPACITY_TURN_FINISH_RESERVE then
        HoldCapacityProbe(bot,s,'capacity_settlement_reserve');return
    end
    if p.updates>=Config.SPIN_CAPACITY_MAX_ORDERS then HoldCapacityProbe(bot,s,'capacity_order_cap');return end
    if now-p.lastProgressAt>Config.SPIN_NO_PROGRESS_SECONDS then HoldCapacityProbe(bot,s,'capacity_no_positive_progress');return end
    local location,heading=bot:GetLocation(),bot:GetFacing()
    local geometry=s.geometryRows and s.geometryRows[#s.geometryRows]
    if not geometry or geometry.at~=now or geometry.event~='sample' then geometry=SpinGeometry(bot,s,'decision') end
    -- 以实测平移预留两次观测间隔，再留3度整数角/消费误差；静止时至少留10度边界余量。
    local driftReserve=2*math.max(0,w and w.speed or 0)*math.max(1/30,s.poseGap or 0)+2
    local radius=Config.SPIN_FAR_PROBE_DISTANCE
    local referenceDistance=math.min(radius,geometry.distance or radius)
    if driftReserve>=referenceDistance then
        LogSpinGeometry(bot,s,'boundary');HoldCapacityProbe(bot,s,'capacity_bearing_uncertain');return
    end
    local margin=math.max(10,3+math.deg(math.asin(driftReserve/referenceDistance)))
    local reanchor=false
    if p.target then
        -- 用当前位置重算最后发单点方位；检查早于15度刷新与10.5距离过滤。
        if geometry.liveDelta<=0 or math.abs(geometry.liveDelta)>=179.5 then
            LogSpinGeometry(bot,s,'boundary');HoldCapacityProbe(bot,s,'capacity_bearing_crossed');return
        end
        reanchor=geometry.liveDelta>=180-margin
    end
    local degrees=math.min(p.updates==0 and 150 or Config.SPIN_CAPACITY_LEAD,180-margin-5)
    local goal=(heading+degrees)%360
    local point=location+Vector(math.cos(math.rad(goal)),math.sin(math.rad(goal)),0)*Config.SPIN_FAR_PROBE_DISTANCE
    -- 即使尚未到刷新角度也检查近处漂移；不再把128距离的引导点当作实际落点。
    local safe,riskReason=CapacityShortRisk(bot,s,q,location)
    if not safe then HoldCapacityProbe(bot,s,'capacity_short_'..riskReason);return end
    if not reanchor and p.currentStep and p.positive-p.currentStep.angleStart<Config.SPIN_CAPACITY_REFRESH_ANGLE
        and now-p.lastProgressAt<0.10 then return end
    if p.target and Geometry.Distance(point,p.target)<=10.5 then
        if reanchor then LogSpinGeometry(bot,s,'boundary');HoldCapacityProbe(bot,s,'capacity_reanchor_filtered') end
        return
    end
    ObserveOverlapShadow(bot,s,now,degrees,SpinAngleUsed(s,now)) -- 仅旁观，不用160度预留阻止能力测试。
    if not Move(bot,s,point,true) then
        if reanchor then LogSpinGeometry(bot,s,'boundary') end
        HoldCapacityProbe(bot,s,'capacity_order_unavailable');return
    end
    Actions.NoteIssued(bot,'hina_capacity_probe',nil,point)
    if p.currentStep then p.currentStep.closedAt=now end
    local step={index=p.updates+1,degrees=degrees,goal=goal,issued=now,origin=location,angleStart=p.positive,
        travelStart=p.travel,startHeading=heading,closedReason='retarget_or_skill_end'}
    if Config.SPIN_TRACE_ENABLED then p.steps[#p.steps+1]=step end
    p.currentStep=step
    p.updates=p.updates+1;p.sequence=bot.THD_ActionSequence
    p.target,p.goal,p.orderOrigin=point,goal,location
    s.turnPoint,s.desiredFacing=point,goal
    SpinGeometry(bot,s,reanchor and 'reanchor_order' or 'order')
    if reanchor then LogSpinGeometry(bot,s,'boundary') end
    if Config.SPIN_TRACE_ENABLED then print(string.format('[BOT][HinaCapacity] revision=HINA-CAPACITY-C1 event=order pid=%d attempt=%d step=%d t=%.6f facing=%.3f guide_lead=%.3f wanted=%.3f target_x=%.3f target_y=%.3f positive=%.3f travel=%.3f remaining=%.6f window_angle=%.3f angle_limit=%d evidence=order_call_only',
        bot:GetPlayerID(),s.id,step.index,now,heading,degrees,goal,point.x,point.y,p.positive,p.travel,Remaining(bot,SPIN),s.angleUsed or 0,Config.SPIN_CAPACITY_ANGLE_LIMIT)) end
end
local function RunFarProbe(bot,s,q)
    if s.capacityProbe then RunCapacityProbe(bot,s,q);return end
    if Config.SPIN_FAR_PROBE_SEQUENCE and #Config.SPIN_FAR_PROBE_SEQUENCE>0 then RunEarlyStopChain(bot,s,q);return end
    local now=DotaTime()
    if not s.probe then
        -- 测试独立于正常转向步数；短段后停车核实，不自动切回本次R13旋转。
        s.probe={started=now,origin=bot:GetLocation(),updates=0,samples={},dropped=0,
            travel=0,positive=0,negative=0,maxRadius=0,maxGap=0}
        s.phase='spin_probe_run'
        RecordFarProbe(bot,s)
        SpinLog(bot,s,'probe_start',Config.SPIN_FAR_PROBE_EARLY_STOP and 'single_far_target_early_stop' or 'continuous_far_target',true)
    end
    local p=s.probe
    RecordFarProbe(bot,s)
    if s.phase=='spin_probe_settle' then
        if p.stopSequence~=bot.THD_ActionSequence or p.stopOrder~=Data(bot).lastOrder then
            Release(bot,'probe_settle_external_order',false)
        elseif p.travel>Config.SPIN_FAR_PROBE_TRAVEL then Release(bot,'probe_post_stop_travel_limit',false)
        elseif SpinPositionStable(bot,s,Config.SPIN_SETTLE_SECONDS)
            and (not Config.SPIN_FAR_PROBE_EARLY_STOP or (p.alignedSamples or 0)>=2) then
            Release(bot,Config.SPIN_FAR_PROBE_EARLY_STOP and 'probe_turn_completed_after_stop' or 'probe_stopped_confirmed',false)
        elseif now-s.readyAt>Config.SPIN_NO_PROGRESS_SECONDS then
            Release(bot,SpinPositionStable(bot,s,Config.SPIN_SETTLE_SECONDS) and 'probe_turn_not_completed' or 'probe_stop_timeout',false)
        end
        return
    end
    if p.updates>0 and (p.sequence~=bot.THD_ActionSequence or s.moveAt~=Data(bot).lastOrder) then
        Release(bot,'probe_external_order',false);return
    end
    if p.orderOrigin and Geometry.Distance(bot:GetLocation(),p.orderOrigin)>Config.SPIN_STEP_TRAVEL_LIMIT then
        StopFarProbe(bot,s,'probe_step_travel');return
    end
    local action=bot:GetCurrentActionType()
    if action~=BOT_ACTION_TYPE_IDLE and action~=BOT_ACTION_TYPE_NONE and action~=BOT_ACTION_TYPE_MOVE_TO_DIRECTLY then
        Release(bot,'probe_external_action',false);return
    end
    if p.travel>=Config.SPIN_FAR_PROBE_TRAVEL then StopFarProbe(bot,s,'probe_travel_limit');return end
    -- 单次远点：首次真实正向变化立即停车，不等待目标角度或最小位移。
    if Config.SPIN_FAR_PROBE_EARLY_STOP and p.updates>0 and p.firstChangeAt then
        StopFarProbe(bot,s,'probe_first_positive_turn');return
    end
    if now-p.started>=Config.SPIN_FAR_PROBE_SECONDS then StopFarProbe(bot,s,'probe_time_limit');return end
    if not Config.SPIN_FAR_PROBE_EARLY_STOP and p.updates>=Config.SPIN_FAR_PROBE_MAX_UPDATES then StopFarProbe(bot,s,'probe_update_limit');return end
    -- 以当前移速和已观察坐标速度较大者预留下一帧，不把小净位移当低累计路程。
    local w=s.positionWindow
    local reserve=math.max(bot:GetCurrentMovementSpeed(),w and w.speed or 0)
        *math.max(1/30,s.poseGap or 0)+1
    if p.travel+reserve>Config.SPIN_FAR_PROBE_TRAVEL
        or (s.totalTravel or 0)+reserve>Config.SPIN_TOTAL_TRAVEL_LIMIT
        or Geometry.Distance(bot:GetLocation(),s.origin)+reserve>Config.SPIN_MAX_DISPLACEMENT then
        StopFarProbe(bot,s,'probe_next_frame_budget');return
    end
    -- 尚无正转也不重发；只等下一观察或由已有时间/位移保护终止。
    if Config.SPIN_FAR_PROBE_EARLY_STOP and p.updates>0 then return end
    local used=SpinAngleUsed(s,now)
    if used+Config.SPIN_FAR_PROBE_LEAD+Config.SPIN_ANGLE_RESERVE>Config.SPIN_ANGLE_LIMIT then
        StopFarProbe(bot,s,'probe_angle_budget');return
    end
    local location,heading=bot:GetLocation(),bot:GetFacing()
    local goal=(heading+Config.SPIN_FAR_PROBE_LEAD)%360
    local point=location+Vector(math.cos(math.rad(goal)),math.sin(math.rad(goal)),0)*Config.SPIN_FAR_PROBE_DISTANCE
    if not SafePoint(bot,point,q) then StopFarProbe(bot,s,'probe_path_unsafe');return end
    local targetDelta=p.target and Geometry.Distance(point,p.target) or -1
    if p.target and targetDelta<=10.5 then
        -- 原生新旧目标<=10可能被忽略；不伪造接受回执，继续受时间/位移预算约束。
        if (p.skipLogs or 0)<Config.SPIN_FAR_PROBE_MAX_UPDATES then
            p.skipLogs=(p.skipLogs or 0)+1
            print(string.format('[BOT][HinaFarProbe] revision=HINA-EARLY-STOP-PROBE-D1 event=update_skipped pid=%d attempt=%d t=%.6f reason=target_delta_small target_delta=%.3f',
                bot:GetPlayerID(),s.id,now,targetDelta))
        end
        return
    end
    if Move(bot,s,point,true) then
        Actions.NoteIssued(bot,'hina_far_probe',nil,point)
        p.updates=p.updates+1;p.sequence=bot.THD_ActionSequence
        p.target,p.goal,p.orderOrigin=point,goal,location
        s.turnPoint,s.desiredFacing=point,goal
        print(string.format('[BOT][HinaFarProbe] revision=HINA-EARLY-STOP-PROBE-D1 event=order pid=%d attempt=%d t=%.6f n=%d x=%.3f y=%.3f facing=%.3f target_x=%.3f target_y=%.3f wanted=%.3f target_delta=%.3f action_before=%d window_angle=%.3f reserve_distance=%.3f evidence=order_call_only',
            bot:GetPlayerID(),s.id,now,p.updates,location.x,location.y,heading,point.x,point.y,goal,targetDelta,action,used,reserve))
    else StopFarProbe(bot,s,'probe_order_unavailable') end
end
local function SpinThink(bot,s,q)
    local now=DotaTime()
    local directContinuation=false
    local lookaheadResumed=false
    SampleSpinPosition(bot,s)
    if not SpinSafe(bot,q) then Release(bot,'spin_unsafe',true);return end
    if bot:NumQueuedActions()>0 then Release(bot,'spin_foreign_queue',false);return end
    if s.angleFault then Release(bot,'spin_angle_'..s.angleFault,true);return end
    if s.lookahead then
        local plan=s.lookahead
        if now<=plan.at then return end
        if plan.sequence~=bot.THD_ActionSequence or plan.lastOrder~=Data(bot).lastOrder then
            Release(bot,'spin_lookahead_external_order',false);return
        end
        local elapsed=now-plan.at
        s.planWaitTotal=(s.planWaitTotal or 0)+elapsed
        local w=s.positionWindow
        lookaheadResumed=elapsed<=plan.frame+0.01 and w and w.at>plan.at
            and w.delta<=Config.SPIN_STOP_POSITION_DELTA
            and Geometry.Distance(bot:GetLocation(),plan.location)<=Config.SPIN_STOP_POSITION_DELTA
            and (bot:GetCurrentActionType()==BOT_ACTION_TYPE_IDLE or bot:GetCurrentActionType()==BOT_ACTION_TYPE_NONE)
        s.lookahead=nil
        SpinLog(bot,s,'lookahead_resume',lookaheadResumed and 'position_confirmed' or 'fallback_settle',true)
    end
    if s.phase=='spin_acquire' then
        -- 首次接管取消旧普通移动，不在申请候选时清动作，也不消耗尚未停稳的天生。
        if not SpinStop(bot,s,'takeover',true) then Release(bot,'spin_takeover_blocked',false);return end
        -- 停车与施法期间并行收集安全角度历史，技能确认后不再清空重等一整窗。
        s.trackFacing,s.poseAt,s.poseHeading=true,now,bot:GetFacing()
        s.settleYaw,s.settleYawSince=s.poseHeading,now
        s.angleHistory,s.angleReadyAt={},now+Config.SPIN_ANGLE_WINDOW
        s.phase,s.stopDeadline,s.expires='spin_settle',now+Config.SPIN_STOP_TIMEOUT,now+Config.SPIN_STOP_TIMEOUT+0.2
        return
    end
    if s.phase=='spin_settle' then
        if now>s.stopDeadline then Release(bot,'spin_stop_not_confirmed',false);return end
        if not SpinPositionStable(bot,s,Config.SPIN_SETTLE_SECONDS) then
            if now>s.stopDeadline then Release(bot,'spin_stop_not_confirmed',false) end
            return
        end
        if now-(s.settleYawSince or now)<Config.SPIN_SETTLE_SECONDS then return end
        -- 五秒收益窗开始前完成连续朝向历史；不在施法后补等准备时间。
        if now<(s.angleReadyAt or now) then
            SpinBudgetWait(bot,s,'precast_history');return
        end
        -- 起点只在停稳之后记录；候选等待和旧移动不再消耗旋转位移预算。
        s.origin=bot:GetLocation()
        SpinLog(bot,s,'settled','origin_reset',true)
        local ability=Ability(bot,5)
        if Cast(bot,ability) then
            s.spinCastIssued=true
            local duration=Value(ability,'duration',5)
            s.phase,s.confirmUntil,s.expires='spin_confirm',now+0.6,now+duration+1
            -- 保存精确保护对象与订单身份，只能提前解除这一次天生自己的启动等待。
            s.innateOrder={at=now,ability=ability,untilAt=Data(bot).orderUntil,
                protection=bot.THD_ActionProtection,sequence=bot.THD_ActionSequence}
            Data(bot).spinObservation={id=s.id,issuedAt=now,confirmUntil=now+0.6,
                expires=now+duration+1,health=bot:GetHealth(),mana=bot:GetMana()}
            if s.pregameTest and Config.SPIN_TRACE_ENABLED then
                Data(bot).spinObservation.diagnostic={positive=0,negative=0,signed=0,negativeCount=0,count=0,maxGap=0,tail={}}
            end
            SpinLog(bot,s,'cast_order','innate',true)
        else Release(bot,'spin_unavailable',false) end
        return
    end
    if s.phase=='spin_confirm' then
        if bot:HasModifier(SPIN) then
            s.phase,s.readyAt='spin_ready',now
            s.turns,s.observedAngle=0,0
            -- 只重置技能收益计数；施法前的转角仍占安全预算，不能算入收益。
            s.spinConfirmed=true
            SpinLog(bot,s,'cast_confirmed','own_modifier',true)
        else
            if now>s.confirmUntil then Release(bot,'spin_unconfirmed',false) end
            return
        end
    end
    if not bot:HasModifier(SPIN) then
        Release(bot,'spin_finished',true)
        H.Observe(bot)
        return
    end
    -- 硬位移预算先于“对准成功”处理，不能走完目标后绕过预算。
    if GetUnitToLocationDistance(bot,s.origin)>(s.capacityProbe and Config.SPIN_TOTAL_TRAVEL_LIMIT or Config.SPIN_MAX_DISPLACEMENT)
        or (s.totalTravel or 0)>Config.SPIN_TOTAL_TRAVEL_LIMIT then Release(bot,'spin_travel_limit',true);return end
    if s.farProbe then RunFarProbe(bot,s,q);return end
    if s.phase=='spin_finalize' then
        if s.finalSequence~=bot.THD_ActionSequence or s.finalOrderAt~=Data(bot).lastOrder then
            Release(bot,'spin_final_external_order',false)
        elseif Geometry.Distance(bot:GetLocation(),s.finalLocation)>Config.SPIN_POSITION_TOLERANCE then
            Release(bot,'spin_final_position_drift',false)
        end
        return
    end
    if s.phase=='spin_turn' then
        local turn=s.turn
        local ownOrder=turn and (turn.earlyStoppedAt and turn.earlyStopOrder or s.moveAt)
        if turn and (turn.sequence~=bot.THD_ActionSequence or ownOrder~=Data(bot).lastOrder) then
            Release(bot,'spin_external_order',false);return
        end
        if not turn or Geometry.Distance(bot:GetLocation(),turn.origin)>Config.SPIN_STEP_TRAVEL_LIMIT then
            Release(bot,'spin_step_travel',true);return
        end
        if turn.reverse then Release(bot,'spin_reverse_turn',true);return end
        local action=bot:GetCurrentActionType()
        if action~=BOT_ACTION_TYPE_MOVE_TO_DIRECTLY and action~=BOT_ACTION_TYPE_IDLE and action~=BOT_ACTION_TYPE_NONE then
            Release(bot,'spin_external_action',false);return
        end
        if turn.firstEarly and not turn.earlyStoppedAt then
            -- 首个150度只发一次远点；首次正转即停车，不等位移或目标到位。
            if turn.firstChangeAt then
                if not SpinStop(bot,s,'first_turn_early_stop',false) then Release(bot,'spin_stop_blocked',false);return end
                turn.stopAt,turn.earlyStoppedAt,turn.earlyStopOrder=now,now,Data(bot).lastOrder
                turn.earlyStopLocation,turn.earlyStopHeading=bot:GetLocation(),bot:GetFacing()
                turn.earlyStopTravel=Geometry.Distance(turn.earlyStopLocation,turn.origin)
                turn.earlyStopTotalTravel=s.totalTravel or 0
                SpinLog(bot,s,'first_turn_early_stop','first_positive_change',true)
                return -- 停车回调不再发其他订单，剩余转向由后续实际朝向确认。
            end
            if now-turn.issuedAt>=Config.SPIN_FIRST_EARLY_STOP_START_TIMEOUT then Release(bot,'first_turn_no_rotation',true);return end
            local reserve=math.max(bot:GetCurrentMovementSpeed(),s.positionWindow.speed)*math.max(1/30,s.poseGap or 0)+1
            if Geometry.Distance(bot:GetLocation(),turn.origin)+reserve>Config.SPIN_STEP_TRAVEL_LIMIT
                or (s.totalTravel or 0)+reserve>Config.SPIN_TOTAL_TRAVEL_LIMIT
                or Geometry.Distance(bot:GetLocation(),s.origin)+reserve>Config.SPIN_MAX_DISPLACEMENT then
                Release(bot,'first_turn_next_frame_budget',true)
            end
            return
        end
        if turn.earlyStoppedAt then
            if action~=BOT_ACTION_TYPE_IDLE and action~=BOT_ACTION_TYPE_NONE then Release(bot,'first_turn_after_stop_action',false);return end
            if Geometry.Distance(bot:GetLocation(),turn.earlyStopLocation)>Config.SPIN_STOP_POSITION_DELTA then
                Release(bot,'first_turn_after_stop_drift',false);return
            end
        end
        local error=math.abs((bot:GetFacing()-turn.goal+540)%360-180)
        local tolerance=turn.firstEarly and Config.SPIN_FIRST_EARLY_STOP_TOLERANCE or Config.SPIN_FACING_TOLERANCE
        if error<=tolerance then
            if turn.earlyStoppedAt and (s.positionWindow.at<=turn.earlyStoppedAt
                or s.positionWindow.samples<2 or s.positionWindow.delta>Config.SPIN_STOP_POSITION_DELTA) then return end
            turn.alignedAt=now;turn.firstAlignedAt=turn.firstAlignedAt or now
            s.turns=s.turns+1
            local elapsed=turn.firstAlignedAt-turn.issuedAt
            if elapsed>0 and elapsed<=Config.SPIN_NO_PROGRESS_SECONDS then
                -- 有效速率含发单/观测延迟，只做预测；不拿模型动画或999配置替代实际角度。
                local rate=turn.degrees/elapsed
                local d=Data(bot);local old=d.spinTurnModel
                local fresh=old and now-old.at<=Config.SPIN_MODEL_FRESH_SECONDS
                d.spinTurnModel={at=now,rate=fresh and old.rate*0.75+rate*0.25 or rate,
                    slowRate=fresh and math.min(old.slowRate or old.rate,rate) or rate,
                    samples=fresh and old.samples+1 or 1,moveSpeed=bot:GetCurrentMovementSpeed()}
            end
            s.phase,s.readyAt='spin_ready',now
            directContinuation=true
            SpinLog(bot,s,'turn_complete','actual_alignment',true)
            if turn.firstEarly then SpinLog(bot,s,'first_turn_early_complete','remaining_turn_observed',true) end
            if (s.observedAngle or 0)>=Config.SPIN_TARGET_ANGLE then
                SpinLog(bot,s,'target_angle_reached','complete_step',true)
                if not SpinStop(bot,s,'final_settlement',false) then Release(bot,'spin_stop_blocked',false);return end
                turn.stopAt=now
                s.phase='spin_finalize'
                s.finalLocation,s.finalSequence,s.finalOrderAt=bot:GetLocation(),bot.THD_ActionSequence,Data(bot).lastOrder
                s.expires=now+Remaining(bot,SPIN)+0.35
                SpinLog(bot,s,'final_hold_start','await_modifier_end',true)
                return
            end
        else
            if now-turn.issuedAt>Config.SPIN_NO_PROGRESS_SECONDS then Release(bot,'spin_turn_timeout',true) end
            return
        end
    end
    if s.phase=='spin_hold' then
        if not lookaheadResumed and not SpinPositionStable(bot,s,Config.SPIN_SETTLE_SECONDS) then
            if now-s.readyAt>Config.SPIN_NO_PROGRESS_SECONDS then Release(bot,'spin_hold_moving',false) end
            return
        end
        SpinLog(bot,s,'turn_hold_complete','position_stable',false)
        s.lastTurn=s.turn;s.turn=nil;s.phase='spin_ready'
    end
    if s.phase~='spin_ready' then Release(bot,'spin_unknown_phase',true);return end
    if not directContinuation and not lookaheadResumed and not SpinPositionStable(bot,s,Config.SPIN_SETTLE_SECONDS) then
        if now-s.readyAt>Config.SPIN_NO_PROGRESS_SECONDS then Release(bot,'spin_ready_not_stable',false) end
        return
    end
    -- 首次建立完整观测窗口；后续只等待预算释放，允许较短角度更早衔接。
    local used=SpinAngleUsed(s,now)
    if now<(s.angleReadyAt or now) then WaitForSpinBudget(bot,s,'history_warmup');return end
    local available=math.min(Config.SPIN_STEP_DEGREES,Config.SPIN_ANGLE_LIMIT-Config.SPIN_ANGLE_RESERVE-used)
    if available<Config.SPIN_MIN_STEP_DEGREES then WaitForSpinBudget(bot,s,'angle_capacity');return end
    -- 先预留下一步完整引导路程，避免已知余额不足时发单后才触发硬上限。
    if (s.totalTravel or 0)+Config.SPIN_GUIDE_DISTANCE>Config.SPIN_TOTAL_TRAVEL_LIMIT then
        Release(bot,'spin_travel_budget',true);return
    end
    local origin,heading=bot:GetLocation(),bot:GetFacing()
    local degrees=math.floor(available)
    if lookaheadResumed then degrees=math.min(degrees,Config.SPIN_LOOKAHEAD_TARGET_MAX) end
    local goal,point
    -- 最多19次纯几何计算选取预算内落点；昂贵的地形安全检查只做一次。
    while degrees>=Config.SPIN_MIN_STEP_DEGREES do
        goal=(heading+degrees)%360
        point=origin+Vector(math.cos(math.rad(goal)),math.sin(math.rad(goal)),0)*Config.SPIN_GUIDE_DISTANCE
        if Geometry.Distance(point,s.origin)<=Config.SPIN_MAX_DISPLACEMENT then break end
        point=nil;degrees=degrees-5
    end
    if not point then
        -- 预算尚未释放时可等更大的安全转角；满额也无路则及时归还控制。
        if available>=Config.SPIN_STEP_DEGREES then Release(bot,'spin_path',true) end
        if bot.THD_Hina==s then WaitForSpinBudget(bot,s,'angle_for_bounded_path') end
        return
    end
    if not SafePoint(bot,point,q) then Release(bot,'spin_path',true);return end
    local firstEarly=false
    local guideDistance=Config.SPIN_GUIDE_DISTANCE
    if Config.SPIN_FIRST_EARLY_STOP_ENABLED and not s.firstMoveAt and (s.turns or 0)==0 and degrees==150 then
        local farPoint=origin+Vector(math.cos(math.rad(goal)),math.sin(math.rad(goal)),0)*Config.SPIN_FIRST_EARLY_STOP_DISTANCE
        local reserve=bot:GetCurrentMovementSpeed()*math.max(1/30,s.poseGap or 0)+1
        -- 特殊远点只作为方向引导，实际位置仍受原预算限制；高速或走廊不安全则保留原短步。
        if reserve<=Config.SPIN_GUIDE_DISTANCE+1 and SafePoint(bot,farPoint,q) then
            point=farPoint;guideDistance=Config.SPIN_FIRST_EARLY_STOP_DISTANCE;firstEarly=true
        else SpinLog(bot,s,'first_turn_early_skipped','speed_or_far_path',true) end
    end
    local predicted=SpinTurnPrediction(bot,degrees,false)
    local slowPrediction=SpinTurnPrediction(bot,degrees,true)
    if Remaining(bot,SPIN)<slowPrediction+Config.SPIN_FINAL_SAMPLE_MARGIN then Release(bot,'spin_final_sample_margin',true);return end
    if not lookaheadResumed and PlanSpinLookahead(bot,s,degrees) then return end
    if Move(bot,s,point,true) then
        Actions.NoteIssued(bot,'hina_spin_turn',nil,point)
        local previous=s.turn or s.lastTurn
        if directContinuation then
            s.lastTurn=s.turn
            SpinLog(bot,s,'turn_handoff','same_callback',true)
        end
        s.turn={issuedAt=now,origin=origin,startHeading=heading,goal=goal,degrees=degrees,predicted=predicted,
            sequence=bot.THD_ActionSequence,direct=directContinuation,firstEarly=firstEarly,guideDistance=guideDistance,
            handoffGap=previous and previous.alignedAt and now-previous.alignedAt or nil}
        s.desiredFacing,s.turnPoint,s.phase=goal,point,'spin_turn'
        s.budgetWaitReason=nil
        SpinLog(bot,s,'turn_order','actual_pose_feedback',true)
        if not s.firstMoveAt then
            s.firstMoveAt=now
            SpinLog(bot,s,'first_move_after_cast','observed_start',true)
        end
    elseif directContinuation then
        WaitForSpinBudget(bot,s,'followup_unavailable')
    end
end

function H.UpdateSpin(bot,origin)
    if not H.IsHero(bot) then return false end
    local s=bot.THD_Hina
    if not s or s.kind~='spin' then return false end
    RecordSpinCallback(s,origin or 'unknown')
    SampleSpinPosition(bot,s)
    ObserveSpinFacing(bot,s)
    RecordFarProbe(bot,s)
    if bot:GetActiveMode()~=BOT_MODE_EVASIVE_MANEUVERS then return false end
    local task=ModeTasks.Active(bot,'evasive_maneuvers')
    if not s.started then
        -- 准备阶段可能没有模式Think；仅已选中EVASIVE的测试可从现有快速入口提交同一任务。
        if not s.pregameTest or GetGameState()~=GAME_STATE_PRE_GAME then return false end
        if DotaTime()>s.acquireUntil then Release(bot,'mode_acquire_timeout',false);return false end
        task=ModeTasks.Commit(bot,'evasive_maneuvers')
        if not task or task.kind~='hina' then return false end
        s.started=true
        Log(bot,'start','pregame_callback')
    end
    if not task or task.kind~='hina' then Release(bot,'spin_owner_changed',false);return false end
    if not bot:IsAlive() or DotaTime()>s.expires then Release(bot,'spin_lifetime_end',true);return true end
    -- 多入口共用状态与每个游戏时间的一次执行额度，不产生竞争控制器。
    if s.updatedAt==DotaTime() then return true end
    s.updatedAt=DotaTime()
    if s.phase=='spin_confirm' and bot:HasModifier(SPIN) and not s.firstModifierSeen then
        s.firstModifierSeen=DotaTime()
        SpinLog(bot,s,'first_modifier_seen','own_innate',true)
    end
    if Busy(bot) then
        if s.phase=='spin_confirm' then SpinBudgetWait(bot,s,'innate_lifecycle_active') end
        if s.phase~='spin_confirm' then Release(bot,'spin_other_cast',false) end
        return true
    end
    if s.phase=='spin_confirm' and bot:HasModifier(SPIN) and s.innateOrder then
        local order=s.innateOrder
        local d=Data(bot)
        local protection=bot.THD_ActionProtection
        local action=bot:GetCurrentActionType()
        -- 仅已确认的零施法点天生：不同回调、无施法/队列、保护及动作身份完全匹配。
        if DotaTime()>order.at and DotaTime()<order.untilAt and bot:NumQueuedActions()==0
            and (action==BOT_ACTION_TYPE_IDLE or action==BOT_ACTION_TYPE_NONE)
            and order.ability==Ability(bot,5) and order.ability:GetCastPoint()==0
            and d.lastOrder==order.at and d.orderUntil==order.untilAt
            and bot.THD_ActionSequence==order.sequence
            and protection==order.protection and protection~=nil and protection.ability==order.ability
            and protection.untilTime==order.untilAt
            and not order.ability:IsInAbilityPhase() and not order.ability:IsChanneling() then
            d.orderUntil=DotaTime()
            bot.THD_ActionProtection=nil
            SpinLog(bot,s,'own_start_wait_released','modifier_and_lifecycle_confirmed',true)
        elseif DotaTime()<(d.orderUntil or -90) then
            SpinBudgetWait(bot,s,'innate_identity_or_queue_pending')
        end
    end
    if DotaTime()<(Data(bot).orderUntil or -90) then return true end
    if Actions.Protected(bot,'hina',true) then Release(bot,'spin_other_protection',false);return true end
    SpinThink(bot,s,Survey(bot))
    return true
end
local function Reposition(bot,s,q,airborne)
    if bot:IsRooted() or (not airborne and Disabled(bot)) or DotaTime()<(s.nextMove or -90) then return false end
    local best,score=nil,-math.huge
    local radius=Value(Ability(bot,4),'radius',600)
    local ending=Remaining(bot,ULT)<=1.2
    local function PositionScore(point)
        local value=0
        for _,e in ipairs(q.enemies) do
            if Enemy(e) then
                local dist=Geometry.Distance(point,e:GetLocation())
                if dist<=radius-40 then value=value+2+(radius-dist)/radius end
                if dist<180 then value=value-1 end
            end
        end
        for _,ally in ipairs(q.friends) do
            if ally~=bot and Valid(ally) then
                local dist=Geometry.Distance(point,ally:GetLocation())
                if dist<900 then value=value+(1-dist/900)*(ending and 2 or 0.5) end
            end
        end
        return value
    end
    local currentScore=PositionScore(bot:GetLocation())
    -- 有界短步优化覆盖；临近结束更偏向队友方向，不无限追出团战。
    for i=0,7 do
        local angle=i*math.pi/4
        local point=bot:GetLocation()+Vector(math.cos(angle),math.sin(angle),0)*96
        if SafePoint(bot,point,q) then
            local value=PositionScore(point)
            if value>score then best,score=point,value end
        end
    end
    if best and score>currentScore+0.12 and Move(bot,s,best,false) then s.nextMove=DotaTime()+0.35;return true end
    return false
end
local function CombatThink(bot,s,q)
    local now=DotaTime()
    if s.phase=='prepare' then
        local engage=Engagement(bot,q)
        if not engage then Release(bot,'engagement_lost',false);return end
        s.target,s.engagementKind=engage.target,engage.kind
        s.prepareAt=s.prepareAt or now
        if Trinity(bot,q,'entry') then return end
        if Shield(bot,q,true) then return end
        -- 已确认跳入后立即兑现R，只允许上方必要保命动作先行。
        if not s.jumpInitiated and not engage.urgent and now-s.prepareAt<Config.PREPARE_SECONDS then
            if not s.defenseIssued then
                s.defenseIssued=true
                local flute=Item(bot,'item_bone_flute') or Item(bot,'item_mystia_wings')
                if flute and Cast(bot,flute) then return end
            end
            if not s.slowIssued then s.slowIssued=true;if CombatItems(bot,q,true) then return end end
            if CombatBonds(bot,s,q) then return end
        end
        if Cast(bot,Ability(bot,4)) then
            s.phase,s.confirmUntil,s.expires='ult_confirm',now+0.6,now+10
            Log(bot,'cast','ultimate')
        end
        return
    end
    if s.phase=='ult_confirm' then
        if bot:HasModifier(ULT) then s.phase='ultimate';Log(bot,'confirmed','ultimate')
        elseif now>s.confirmUntil then Release(bot,'ultimate_unconfirmed',false) end
        return
    end
    if s.phase=='cyclone_confirm' then
        if Airborne(bot) then s.phase='airborne';Log(bot,'confirmed','self_cyclone')
        elseif now>s.confirmUntil then s.phase='ultimate';Log(bot,'unconfirmed','self_cyclone') end
        return
    end
    if s.phase=='airborne' then
        if Airborne(bot) then
            if Config.WIND_WAKER_MOVEMENT_ENABLED and s.windWaker and bot:HasModifier(ULT) then Reposition(bot,s,q,true) end
            return
        end
        s.phase=bot:HasModifier(ULT) and 'ultimate' or 'recovery'
    end
    if not bot:HasModifier(ULT) then
        if s.phase~='recovery' then s.phase='recovery';s.recoveryUntil=now+3.5 end
        if not Disabled(bot) or now>(s.recoveryUntil or s.expires) then Release(bot,'ultimate_finished',false) end
        return
    end
    local nearby=false
    for _,e in ipairs(q.threats) do
        if Valid(e) and GetUnitToUnitDistance(bot,e)<=900 then nearby=true;break end
    end
    if nearby then s.emptySince=nil
    else
        s.emptySince=s.emptySince or now
        if now-s.emptySince>0.4 then Release(bot,'no_combat_coverage',true);return end
    end
    if Trinity(bot,q,'ultimate') or RescueItem(bot,q) or Shield(bot,q,true) then return end
    if not s.repositionJump then
        local plan=JumpPlan(bot,q,'reposition')
        if plan and BeginJump(bot,s,plan) then s.repositionJump=true;return end
    end
    local remaining=Remaining(bot,ULT)
    local underFire=bot:WasRecentlyDamagedByAnyHero(1)
    if Config.SELF_CYCLONE_ENABLED and not s.cycloneAttempted and underFire
        and ((remaining<=2 and remaining>=1.5) or HP(bot)<0.35) then
        local item=Item(bot,'item_wind_waker') or Item(bot,'item_cyclone')
        if item and Cast(bot,item,bot) then
            s.cycloneAttempted,s.windWaker=true,item:GetName()=='item_wind_waker'
            s.phase,s.confirmUntil='cyclone_confirm',now+0.5
            return
        end
    end
    if remaining<=3 and Curse(bot,q,true) then return end
    if CombatItems(bot,q,false) then return end
    if CombatBonds(bot,s,q) then return end
    if Shield(bot,q,false) then return end
    Reposition(bot,s,q,false)
end
function H.Think(bot)
    H.Observe(bot)
    if not H.IsActive(bot) then return false end
    ObserveTrinity(bot)
    local s=bot.THD_Hina
    if not s.started then
        if DotaTime()>s.acquireUntil then Release(bot,'mode_acquire_timeout',false);return true end
        s.started=true;Log(bot,'start',s.kind)
    end
    if s.kind=='spin' then return H.UpdateSpin(bot,'evasive') end
    if Busy(bot) or DotaTime()<(Data(bot).orderUntil or -90) then return true end
    if s.phase=='jump_start' then
        local plan=JumpPlan(bot,Survey(bot),s.jumpPlan.kind)
        if plan and s.jumpPlan.kind~='escape' and Trinity(bot,Survey(bot),'entry',plan.point) then
            -- 主动先于跳入时，只延长这次已提交的保护窗口，不延长开团前置预算。
            s.expires=math.max(s.expires,DotaTime()+0.8)
            return true
        end
        if not BeginJump(bot,s,plan) then Release(bot,'jump_invalid',false) end
        return true
    end
    if s.phase=='jump_confirm' then
        -- 实际位移确认后才开大；发单/冷却变化不能冒充成功落地。
        if GetUnitToLocationDistance(bot,s.jumpOrigin)>=128 and GetUnitToLocationDistance(bot,s.jumpPoint)<=200 then
            Log(bot,'jump_arrived',s.jumpKind)
            Data(bot).nextScan=-90
            if s.jumpKind=='escape' then Release(bot,'escape_arrived',false)
            elseif s.jumpKind=='reposition' then s.phase='ultimate'
            else
                s.phase='prepare';s.prepareAt=nil;s.expires=DotaTime()+1.5
                s.jumpInitiated=true
            end
        elseif DotaTime()>s.confirmUntil then Release(bot,'jump_unconfirmed',false) end
        return true
    end
    -- 空中移动是验收后的显式例外，不能先被普通眩晕门禁截断。
    if Disabled(bot) and s.phase~='airborne' and s.phase~='cyclone_confirm' and s.phase~='recovery' then
        if not bot:HasModifier(ULT) and s.phase=='ultimate' then s.phase='recovery';s.recoveryUntil=DotaTime()+3.5 end
        return true
    end
    local q=Survey(bot)
    CombatThink(bot,s,q)
    return true
end
function H.Ordinary(bot)
    if not H.IsHero(bot) or not bot:IsAlive() or Disabled(bot) or Busy(bot) or Actions.Protected(bot) then return false end
    ObserveTrinity(bot)
    local d,now=Data(bot),DotaTime()
    if now<d.nextOrdinary or now<(d.orderUntil or -90) then return true end
    d.nextOrdinary=now+Config.SCAN_INTERVAL
    local q=Survey(bot)
    if Trinity(bot,q,'ordinary') or RescueItem(bot,q) or Shield(bot,q,true) then return true end
    if H.GetDesire(bot)>0 then return true end
    -- E击杀先行；有收益且可立即接E才铺W，否则直接E主动压血，不等普攻目标。
    if Curse(bot,q,false,true) then return true end
    if Bonds(bot,q,false,true) then return true end
    if Curse(bot,q,false) then return true end
    local nearCombat=false
    for _,e in ipairs(q.enemies) do if Enemy(e) and GetUnitToUnitDistance(bot,e)<=800 then nearCombat=true;break end end
    if nearCombat and (bot:GetActiveMode()==BOT_MODE_ATTACK or Retreat(bot)) then
        if CombatItems(bot,q,false) then return true end
    end
    local a=Ability(bot,2)
    if a and bot:GetMana()-a:GetManaCost()>=OffensiveReserve(bot) and not Retreat(bot)
        and Bonds(bot,q,false) then return true end
    return Shield(bot,q,false)
end
return H
