local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/kaguya/kaguya_common')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Q={}
local STEP=360/7
local GUIDE=12
local MAX_TRAVEL=180
local PHASE_MARGIN=0.045

local function Owned(bot)
    local task=Tasks.Active(bot,'evasive_maneuvers')
    return bot:GetActiveMode()==BOT_MODE_EVASIVE_MANEUVERS and task and task.kind=='kaguya'
end
local function TargetState(target)
    if target==nil or target:IsNull() then return 'removed' end
    -- 死亡先于视野判断；尸体消失不能把已死亡目标误归为仅仅丢失视野。
    if not target:IsAlive() then return 'dead' end
    if not target:CanBeSeen() then return 'lost_vision' end
    if target:IsInvulnerable() then return 'invulnerable' end
    if target:IsMagicImmune() then return 'magic_immune' end
    return 'alive_visible'
end
local function ObserveHits(record)
    if not record or not C.Valid(record.target) then return end
    record.lastVisibleAt=DotaTime()
    local hits=C.Stacks(record.target,C.HITS)
    if hits~=nil then record.hits=math.max(record.hits or 0,hits) end
end
local function SelectTarget(s,target,pulse)
    -- 每个目标独立记账；新目标可能已有旁伤叠层，入场层数也须保留，不能拼成七连。
    s.targets=s.targets or {}
    local record={target=target,id=s.id..':'..(#s.targets+1),name=target:GetUnitName(),entryPulse=pulse,
        baseline=C.Stacks(target,C.HITS)}
    s.targets[#s.targets+1]=record
    s.target,s.targetRecord=target,record
    ObserveHits(record)
end
local function Geometry(bot,s,pulse,delay,target)
    target=target or s.target
    local p=C.Forecast(bot,target,delay)
    if not p then return nil end
    local origin=bot:GetLocation()
    local wanted=(C.Angle(p.point,origin)-pulse*STEP)%360
    local center=origin+C.Direction(bot:GetFacing()+pulse*STEP)*350
    return {wanted=wanted,facing=bot:GetFacing(),at=DotaTime(),point=p.point,actualPoint=C.Copy(target:GetLocation()),
        distance=C.Distance(origin,p.point),actualDistance=C.Distance(origin,target:GetLocation()),
        center=center,error=C.Distance(center,p.point),speed=C.Speed(bot),
        -- 预测余量只是几何启发值，不是统计置信区间。
        margin=math.min(60,math.max(18,p.errorRadius or 0)),prediction=p}
end

local function HarassPointSafe(bot,c,point)
    if not C.Safe(bot,c,point) or not C.LandingSafe(bot,c,point) then return false end
    local enemies,friends=0,0
    for _,u in ipairs(c.enemies) do
        if C.Enemy(bot,u) and C.Distance(point,u:GetLocation())<650 then enemies=enemies+1 end
    end
    for _,u in ipairs(c.friends) do
        if C.Valid(u) and C.Distance(point,u:GetLocation())<850 then friends=friends+1 end
    end
    return enemies<=friends+1
end

function Q.PlanHarass(bot,c,preferred)
    local d,now=C.Data(bot),DotaTime()
    -- 只复用0.2秒可见缓存选点；七波高频反馈不搜索英雄或重新选择消耗目标。
    if d.lanePlanCache and now<d.lanePlanCache.at+0.20 then return d.lanePlanCache.plan end
    local origin=bot:GetLocation()
    local speed=math.max(1,bot:GetCurrentMovementSpeed())
    local interval=C.Value(bot:GetAbilityByName(C.Q),'damage_interval',0.3)
    local best,score
    for _,target in ipairs(c.enemies) do
        if C.Enemy(bot,target) and C.Distance(origin,target:GetLocation())<=650 then
            local distance=C.Distance(origin,target:GetLocation())
            local prediction=C.Forecast(bot,target,interval+math.min(0.5,math.max(0,distance-450)/speed))
            if prediction then
                local points={origin}
                local bearing=C.Angle(origin,prediction.point)
                if not bot:IsRooted() then
                    for _,radius in ipairs({350,425,450}) do
                        for _,offset in ipairs({0,-20,20}) do
                            points[#points+1]=prediction.point+C.Direction(bearing+offset)*radius
                        end
                    end
                end
                for _,point in ipairs(points) do
                    local travel=C.Distance(origin,point)
                    local range=C.Distance(point,prediction.point)
                    -- 最多150距离主动走位，给原180接近预算留下转向余量；不绕塔或远追英雄。
                    if travel<=150 and range>=250 and range<=450
                        and HarassPointSafe(bot,c,point) and HarassPointSafe(bot,c,(origin+point)*0.5) then
                        local value=(target==preferred and 4 or 0)
                            +((target:IsStunned() or target:IsRooted() or target:IsHexed()) and 2 or 0)
                            -travel/80-math.abs(range-375)/150
                        if not score or value>score then
                            best,score={target=target,point=C.Copy(point),travel=travel},value
                        end
                    end
                end
            end
        end
    end
    d.lanePlanCache={at=now,plan=best}
    return best
end

local function FinishPulses(bot,s,now)
    if not s.confirmed then return 0 end
    local finished=math.min(7,math.max(0,math.floor((now-s.began-PHASE_MARGIN)/s.interval)))
    for pulse=s.logged+1,finished do
        local sample=s.pulseSample and s.pulseSample[pulse]
        local record=sample and sample.record
        ObserveHits(record)
        C.Log(bot,'q_pulse',string.format('cast=%d pulse=%d target_id=%s target=%s error=%s covered=%s facing=%s wanted=%s actual_distance=%s predicted_distance=%s sample_age=%s hits=%s entry_hits=%s target_state=%s orders=%d evidence=last_geometry_and_visible_stacks',
            s.id,pulse,record and record.id or 'unknown',record and record.name or 'unknown',
            sample and string.format('%.1f',sample.error) or 'unknown',sample and tostring(sample.error<=s.radius) or 'unknown',
            sample and string.format('%.1f',sample.facing) or 'unknown',sample and string.format('%.1f',sample.wanted) or 'unknown',
            sample and string.format('%.1f',sample.actualDistance) or 'unknown',sample and string.format('%.1f',sample.distance) or 'unknown',
            sample and string.format('%.3f',s.began+pulse*s.interval-sample.at) or 'unknown',
            record and record.hits~=nil and tostring(record.hits) or 'unknown',
            record and record.baseline~=nil and tostring(record.baseline) or 'unknown',
            record and TargetState(record.target) or 'unknown',s.orders))
        s.logged=pulse
    end
    return finished
end
local function Release(bot,reason)
    local s=bot.THD_Kaguya
    if not s then return false end
    FinishPulses(bot,s,DotaTime())
    local record=s.targetRecord
    ObserveHits(record)
    local g=s.lastGeometry
    C.Log(bot,'q_end',string.format('cast=%d reason=%s submitted=%s confirmed=%s pulses_observed_by_clock=%d target_id=%s target_state=%s hits=%s targets=%d travel=%.1f approach_travel=%.1f ring_travel=%.1f motion=%s speed=%.1f actual_distance=%s predicted_distance=%s hp=%.3f mp=%.3f evidence=per_target_visible_stacks_or_unknown_not_order_count',
        s.id,reason,tostring(s.issued==true),tostring(s.confirmed==true),s.logged or 0,
        record and record.id or 'unknown',TargetState(s.target),record and record.hits~=nil and tostring(record.hits) or 'unknown',
        #(s.targets or {}),s.travel or 0,s.approachTravel or 0,s.ringTravel or 0,s.motion or 'none',C.Speed(bot),
        g and string.format('%.1f',g.actualDistance) or 'unknown',g and string.format('%.1f',g.distance) or 'unknown',C.HP(bot),C.MP(bot)))
    -- 只交还所有权，不能用STOP清除接手者订单；Q余下自伤仍然存在。
    bot.THD_Kaguya=nil
    C.Data(bot).retryAt=DotaTime()+0.7
    return true
end
Q.Release=Release
function Q.IsActive(bot)
    return C.IsHero(bot) and bot.THD_Kaguya~=nil and bot:IsAlive()
end

function Q.Create(bot,target,farm,intent,lanePlan)
    local d=C.Data(bot)
    d.sequence=d.sequence+1
    local a=bot:GetAbilityByName(C.Q)
    local interval=C.Value(a,'damage_interval',0.3)
    bot.THD_Kaguya={id=d.sequence,farm=farm,intent=intent,phase='aim',started=false,
        created=DotaTime(),expires=DotaTime()+0.50,interval=interval,
        duration=C.Value(a,'duration',2.15),radius=C.Value(a,'damage_radius',250),
        healthFraction=C.Value(a,'health_cost',4)/100,travel=0,approachTravel=0,ringTravel=0,logged=0,orders=0,
        lanePoint=lanePlan and lanePlan.travel>18 and C.Copy(lanePlan.point) or nil}
    SelectTarget(bot.THD_Kaguya,target,1)
end

local function Retarget(bot,s,c,pulse,delay)
    local state=TargetState(s.target)
    if state~='dead' and state~='removed' then return false end
    local best,score
    -- 只在死亡后搜索低频缓存；按下一波预测环带筛选，优先英雄及当前较容易覆盖的方向。
    for group,targets in ipairs({c.enemies,c.creeps}) do
        for _,target in ipairs(targets) do
            if C.Enemy(bot,target) then
                local g=Geometry(bot,s,pulse,delay,target)
                local distance=g and C.Distance(bot:GetLocation(),g.point) or 0
                if g and math.abs(distance-350)<=s.radius-g.margin then
                    local value=(group==1 and 8 or 0)+(g.error<=s.radius-g.margin and 3 or 0)
                        -math.abs(C.Delta(g.wanted,bot:GetFacing()))/90-math.abs(distance-350)/200
                    if not score or value>score then best,score=target,value end
                end
            end
        end
    end
    if best then
        local old=s.targetRecord
        SelectTarget(s,best,pulse+1)
        s.turnHeading,s.turnProgressAt,s.guide,s.nextOrder=nil,nil,nil,nil
        s.ringUntil,s.ringPulse,s.outsideSince=nil,nil,nil
        C.Log(bot,'q_retarget',string.format('cast=%d reason=previous_target_%s old_id=%s old_target=%s old_hits=%s target_id=%s target=%s entry_hits=%s next_pulse=%d remaining=%d',
            s.id,state,old.id,old.name,old.hits~=nil and tostring(old.hits) or 'unknown',s.targetRecord.id,s.targetRecord.name,
            s.targetRecord.baseline~=nil and tostring(s.targetRecord.baseline) or 'unknown',pulse+1,7-pulse))
        return true
    end
    return false
end

local function Move(bot,s,point,kind,now)
    if kind=='approach' then bot:Action_MoveToLocation(point) else bot:Action_MoveDirectly(point) end
    Actions.NoteIssued(bot,'kaguya_q_'..kind,nil,point)
    s.motion,s.motionPoint,s.orderAt,s.nextOrder=kind,C.Copy(point),now,now+0.045
    s.actionSequence=bot.THD_ActionSequence
    s.orders=s.orders+1
    if kind~='hold' then s.holdSince=nil end
end
local function Hold(bot,s,now)
    local origin=bot:GetLocation()
    if s.motion=='hold' then
        if C.Speed(bot)<12 or C.Distance(origin,s.motionPoint)<2 then return true end
        if now-s.orderAt<0.12 then return false end
        if now-(s.holdSince or now)>0.25 then Release(bot,'motion_not_settled');return false end
    end
    -- 仅在仍持有本次Q时用当前位置替换自己的移动；不STOP、不清其它所有者队列。
    s.holdSince=s.holdSince or now
    Move(bot,s,C.Copy(origin),'hold',now)
    s.turnHeading,s.turnProgressAt=nil,nil
    return false
end
local function Guide(bot,s,g,now)
    if now<(s.nextOrder or -90) then return end
    local heading=bot:GetFacing()
    if math.abs(C.Delta(g.wanted,heading))<3 then return end
    if s.turnHeading==nil or math.abs(C.Delta(heading,s.turnHeading))>=2 then
        s.turnHeading,s.turnProgressAt=heading,now
    elseif now-(s.turnProgressAt or now)>0.25 then
        Release(bot,'turn_no_progress');return
    end
    local origin=bot:GetLocation()
    -- 短点仅引导转向；不重套远落点/整条路径的安全准入。
    local point=origin+C.Direction(g.wanted)*GUIDE
    -- 同一方向保留原短落点，不能随自身移动不断把12距离落点向前续长。
    if s.motion=='guide' and s.lastWanted and math.abs(C.Delta(g.wanted,s.lastWanted))<4
        and C.Distance(origin,s.motionPoint)>3 and now-s.orderAt<0.13 then return end
    Move(bot,s,point,'guide',now)
    s.guide,s.lastWanted=point,g.wanted
end
local function RingStep(bot,s,c,g,pulse,due,now)
    local radial=C.Angle(g.point,bot:GetLocation())+(g.distance<350 and 180 or 0)
    -- 转向预留是保守启发值，不冒充引擎转速；最终仍按GetFacing闭环。
    local reserve=math.min(0.25,0.08+math.abs(C.Delta(g.wanted,radial))/900)
    if s.ringUntil then
        if now<s.ringUntil and due-now>reserve and C.Distance(bot:GetLocation(),s.motionPoint)>5 then return true end
        s.ringUntil=nil;Hold(bot,s,now);return true
    end
    if s.ringPulse==pulse or bot:IsRooted() then return false end
    local drift=g.distance-g.actualDistance
    local need=(g.distance>475 and drift>8) or (g.distance<225 and drift< -8)
        or g.distance<350-s.radius+10 or g.distance>350+s.radius-10
    local available=due-now-reserve
    if not need or available<0.045 then return false end
    local speed=math.max(1,bot:GetCurrentMovementSpeed())
    -- 环带修正也消耗原180总路程，最多用100，并为后续转向留45；不放大预算掩盖漂移。
    local distance=math.min(35,100-s.ringTravel,MAX_TRAVEL-s.travel-45,speed*math.min(0.10,available))
    if distance<8 then return false end
    local point=bot:GetLocation()+C.Direction(radial)*distance
    if not C.Safe(bot,c,point) then return false end
    s.ringPulse,s.ringUntil=pulse,math.min(due-reserve,now+distance/speed)
    s.turnHeading,s.turnProgressAt=nil,nil
    Move(bot,s,point,'ring',now)
    return true
end

function Q.Desire(bot)
    local s=bot.THD_Kaguya
    if not s then return 0 end
    if not bot:IsAlive() or DotaTime()>s.expires then Release(bot,'expired');return 0 end
    local safe,why=C.Safe(bot,C.Context(bot),bot:GetLocation())
    if not safe then Release(bot,why);return 0 end
    if not C.Enemy(bot,s.target) and not s.confirmed then
        Release(bot,'target_'..TargetState(s.target));return 0
    end
    -- 已接管的短生命周期保留微小独占余量；严重危险先由上面的安全复核释放。
    return s.started and BOT_MODE_DESIRE_ABSOLUTE+0.01 or 0.99
end

function Q.Update(bot,origin)
    if not Q.IsActive(bot) then return false end
    local s,now=bot.THD_Kaguya,DotaTime()
    if not s.started then return true end
    if not Owned(bot) then Release(bot,'owner_lost');return false end
    if s.updatedAt==now then return true end
    s.updatedAt=now
    local c=C.Context(bot)
    local safe,why=C.Safe(bot,c,bot:GetLocation())
    if not safe then Release(bot,why);return false end
    if now>s.expires then Release(bot,'expired');return false end
    if bot:NumQueuedActions()>0 then Release(bot,'foreign_queue');return false end
    if s.actionSequence~=nil and bot.THD_ActionSequence~=s.actionSequence then
        Release(bot,'foreign_order');return false
    end
    if s.lastPosition then
        local step=C.Distance(bot:GetLocation(),s.lastPosition)
        if s.phase=='aim' then s.approachTravel=s.approachTravel+step else s.travel=s.travel+step end
        if s.phase~='aim' and s.motion=='ring' then s.ringTravel=s.ringTravel+step end
        -- 只检查已经发生的位移及其短延伸，不检查朝向引导圆是否可走。
        if step>0.01 then
            local ahead=bot:GetLocation()+(bot:GetLocation()-s.lastPosition)*math.min(1,12/step)
            local movementSafe,movementWhy=C.Safe(bot,c,ahead)
            if not movementSafe then Release(bot,'motion_'..movementWhy);return false end
        end
    end
    s.lastPosition=C.Copy(bot:GetLocation())
    if s.approachTravel>MAX_TRAVEL then Release(bot,'approach_travel_budget');return false end
    if s.travel>MAX_TRAVEL then Release(bot,'actual_travel_budget');return false end
    local a=bot:GetAbilityByName(C.Q)
    if s.phase=='confirm' then
        if bot:HasModifier(C.ACTIVE) then
            local remaining=C.Remaining(bot,C.ACTIVE)
            if remaining==nil then Release(bot,'modifier_time_unreadable');return false end
            local began=now-(s.duration-remaining)
            local anchor='modifier_remaining'
            -- 2019参考没有承诺剩余时间的小数精度；粗读数改用连续观测到的modifier边沿。
            if began<s.issuedAt-0.01 or began>now+0.01 then
                if now-(s.lastInactiveAt or s.issuedAt)>0.10 then Release(bot,'cast_phase_gap');return false end
                began,anchor=now,'modifier_edge'
            end
            s.began=math.max(s.issuedAt,began)
            s.endsAt,s.expires,s.phase,s.confirmed=s.began+s.duration,s.began+s.duration+0.15,'pulses',true
            s.cooldownSpent=a:GetCooldownTimeRemaining()>s.cooldown+0.01
            C.Log(bot,'q_confirm',string.format('cast=%d started=%.4f remaining=%.4f cooldown_spent=%s anchor=%s',
                s.id,s.began,remaining,tostring(s.cooldownSpent),anchor))
        elseif now>s.confirmUntil and not a:IsInAbilityPhase() and not a:IsChanneling() then
            Release(bot,'cast_unconfirmed');return false
        else s.lastInactiveAt=now;return true end
    end
    -- 真正的施法前摇/引导期间只等待；modifier持续期本身不是引导。
    if C.Busy(bot) or C.OtherProtection(bot) then return true end
    if s.phase=='aim' then
        if not C.Enemy(bot,s.target) then Release(bot,'target_'..TargetState(s.target));return false end
        if not C.Ready(a) or bot:IsSilenced() then Release(bot,'q_unavailable');return false end
        if now>s.aimUntil then Release(bot,'aim_timeout');return false end
        local g=Geometry(bot,s,0,s.interval)
        if not g then Release(bot,'aim_prediction_lost');return false end
        s.lastGeometry=g
        if s.lanePoint and not s.lanePositioned then
            local point=s.lanePoint
            -- 接近期间的邻近压力也限于0.2秒复核；高频朝向反馈继续只跟本次目标。
            if now>=(s.laneSafetyAt or -90)+0.20 then
                s.laneSafetyAt=now
                if not HarassPointSafe(bot,c,point)
                    or not HarassPointSafe(bot,c,(bot:GetLocation()+point)*0.5) then
                    Release(bot,'lane_position_unsafe');return false
                end
            end
            if not s.approachIssued and C.Distance(bot:GetLocation(),point)>18 then
                if bot:IsRooted() then Release(bot,'lane_position_rooted');return false end
                if C.Distance(bot:GetLocation(),point)>150 then Release(bot,'lane_position_drift');return false end
                if not C.CanPay(bot,7*s.healthFraction,s.duration,c,s.healthFraction) then
                    Release(bot,'full_q_budget');return false
                end
                Move(bot,s,point,'approach',now)
                s.approachIssued=true;s.approachPoint=C.Copy(point)
                s.approachUntil=now+math.min(0.65,C.Distance(bot:GetLocation(),point)/math.max(1,bot:GetCurrentMovementSpeed())+0.12)
                C.Log(bot,'q_position',string.format('cast=%d intent=lane_harass target=%s distance=%.1f move=%.1f evidence=planned_position_not_cast',
                    s.id,s.targetRecord.name,g.actualDistance,C.Distance(bot:GetLocation(),point)))
                return true
            end
            if s.approachUntil and now<s.approachUntil and C.Distance(bot:GetLocation(),point)>18 then return true end
            s.approachUntil=nil
            if not Hold(bot,s,now) then return bot.THD_Kaguya~=nil end
            s.lanePositioned=true
        end
        local distance=g.distance
        local coverage=s.radius-g.margin-20
        local drifting=(distance>475 and distance-g.actualDistance>8) or (distance<225 and distance-g.actualDistance< -8)
        -- 有覆盖保留线上消耗；向边缘移动的目标先做一次有界修正，不无限追到理想圆心。
        if (math.abs(distance-350)>coverage or drifting) and not s.approachIssued then
            local direction=(bot:GetLocation()-g.point):Normalized()
            local desired=drifting and math.min(450,math.max(250,distance))
                or math.min(350+coverage-25,math.max(350-coverage+25,distance))
            local point=g.point+direction*desired
            if C.Distance(point,bot:GetLocation())>180 then Release(bot,'approach_too_far');return false end
            local approachSafe=C.Safe(bot,c,point)
            if not approachSafe then Release(bot,'approach_unsafe');return false end
            Move(bot,s,point,'approach',now)
            s.approachIssued=true;s.approachUntil=now+0.45;s.approachPoint=C.Copy(point)
            return true
        end
        if s.approachUntil and now<s.approachUntil and C.Distance(bot:GetLocation(),s.approachPoint)>18 then return true end
        s.approachUntil=nil
        if g.error<=coverage then
            if not Hold(bot,s,now) then return bot.THD_Kaguya~=nil end
            if not C.CanPay(bot,7*s.healthFraction,s.duration,c,s.healthFraction) then Release(bot,'full_q_budget');return false end
            s.phase,s.issued,s.cooldown='confirm',true,a:GetCooldownTimeRemaining()
            s.issuedAt,s.lastInactiveAt=now,now
            s.confirmUntil=now+math.max(0.35,a:GetCastPoint()+0.25)
            s.expires=s.confirmUntil+s.duration+0.15
            bot:Action_UseAbility(a)
            Actions.NoteIssued(bot,'kaguya_q_cast',s.target)
            s.actionSequence=bot.THD_ActionSequence
            C.Log(bot,'q_start',string.format('cast=%d interval=%.3f radius=%.1f target_id=%s target=%s intent=%s distance=%.1f approach_travel=%.1f callback=%s evidence=order_only',
                s.id,s.interval,s.radius,s.targetRecord.id,s.targetRecord.name,s.intent or 'combat',distance,s.approachTravel,origin or 'mode'))
            return true
        end
        Guide(bot,s,g,now)
        return true
    end
    if s.phase~='pulses' then Release(bot,'unknown_phase');return false end
    ObserveHits(s.targetRecord)
    -- 先结算旧目标的波次摘要，再转火；上一波之后留0.045秒余量才推进方向。
    local finished=FinishPulses(bot,s,now)
    if not bot:HasModifier(C.ACTIVE) then Release(bot,'modifier_ended');return false end
    if finished>=7 then return true end
    local due=s.began+(finished+1)*s.interval
    if now>=due then return true end
    if not C.Enemy(bot,s.target) and not Retarget(bot,s,c,finished,due-now) then
        local state=TargetState(s.target)
        Release(bot,'target_'..state..((state=='dead' or state=='removed') and '_no_replacement' or ''));return false
    end
    local g=Geometry(bot,s,finished,math.max(0,due-now))
    if not g then Release(bot,'prediction_lost');return false end
    s.lastGeometry=g
    s.pulseSample=s.pulseSample or {}
    g.record=s.targetRecord
    s.pulseSample[finished+1]=g
    if not C.CanPay(bot,(7-finished)*s.healthFraction,math.max(0.1,s.endsAt-now),c,s.healthFraction) then
        Release(bot,'remaining_self_damage_budget');return false
    end
    if RingStep(bot,s,c,g,finished+1,due,now) then return bot.THD_Kaguya~=nil end
    if g.distance<350-s.radius or g.distance>350+s.radius then
        s.outsideSince=s.outsideSince or now
        local actualOutside=g.actualDistance<350-s.radius or g.actualDistance>350+s.radius
        if now-s.outsideSince>0.18 then
            Release(bot,actualOutside and 'target_outside_annulus' or 'prediction_outside_annulus');return false
        end
    else s.outsideSince=nil end
    -- 命中圆已有充足覆盖即保持，不能为追逐精确圆心而持续走动。
    if g.error>s.radius-g.margin-20 then Guide(bot,s,g,now)
    else Hold(bot,s,now) end
    return true
end

function Q.Think(bot)
    local s=bot.THD_Kaguya
    if not s then return end
    if not s.started then
        if not Owned(bot) then return end
        -- 主动对线点位只增加有界预瞄时间；七波时钟、施放后路程与命中要求不变。
        s.started=true;s.aimUntil=DotaTime()+(s.lanePoint and 1.25 or 1.0);s.expires=s.aimUntil+0.1
        s.lastPosition=C.Copy(bot:GetLocation())
    end
    Q.Update(bot,'mode')
end
function Q.OnEnd(bot) return Release(bot,'mode_end') end
return Q
