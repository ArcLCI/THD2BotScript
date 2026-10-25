-- 魔晶旁路诊断：只观察已提交的同一技能，不参与欲望、施法、取消或保护判断。
local T={}
local PUSH='modifier_ability_thdots_remilia_shard_knockback_both'
local function Now() return DotaTime() end
local function XY(p) return p and string.format('%.1f,%.1f',p.x,p.y) or 'unknown' end
local function Token(v) return tostring(v):gsub('%s','_') end
local function Self(bot,a)
    local active=bot:GetCurrentActiveAbility()
    return {at=Now(),phase=a:IsInAbilityPhase(),channel=a:IsChanneling(),cd=a:GetCooldownTimeRemaining(),
        mana=bot:GetMana(),point=bot:GetLocation(),facing=bot:GetFacing(),alive=bot:IsAlive(),
        stunned=bot:IsStunned(),silenced=bot:IsSilenced(),hexed=bot:IsHexed(),
        using=bot:IsUsingAbility(),casting=bot:IsCastingAbility(),action=bot:GetCurrentActionType(),
        mode=bot:GetActiveMode(),active=active and not active:IsNull() and active:GetName() or 'none'}
end
local function Subject(unit)
    if not unit or unit:IsNull() or not unit:CanBeSeen() then return nil end
    return {handle=unit,pid=unit:GetPlayerID(),name=unit:GetUnitName()}
end
local function View(subject)
    if not subject then return {class='none',public='unknown',visible=false,at=Now()} end
    local u=subject.handle
    local public=subject.pid>=0 and tostring(IsHeroAlive(subject.pid)) or 'unknown'
    local v={class='unseen',public=public,visible=false,at=Now()}
    -- 死亡可读公共存活信号；不可见时不读取位置、生命或modifier，保留的旧位置明确带年龄。
    if u and not u:IsNull() and u:CanBeSeen() then
        v.visible=true;v.class=u:IsAlive() and 'alive_visible' or 'dead_visible'
        v.point=u:GetLocation();v.hp=u:GetHealth();v.push=u:HasModifier(PUSH)
        subject.last={at=Now(),point=v.point,hp=v.hp}
    elseif public=='false' then v.class='dead_public' end
    return v
end
local function UpdateSubjects(t)
    local changed=false
    for _,key in ipairs({'target','ally'}) do
        local subject=t[key]
        local view=View(subject)
        if t[key..'View'] and view.class~=t[key..'View'].class then changed=true end
        t[key..'View']=view
        if view.class=='dead_visible' or view.class=='dead_public' then
            t[key..'DeadAt']=t[key..'DeadAt'] or Now()
        end
        if key=='target' and view.push then t.pushSeen=true end
    end
    return changed
end
local function Describe(t,key)
    local subject,view=t[key],t[key..'View']
    view=view or {class='none',public='unknown',visible=false,at=Now()}
    local last=subject and subject.last
    local distance=view.point and math.sqrt((view.point.x-t.point.x)^2+(view.point.y-t.point.y)^2) or -1
    return string.format('%s_pid=%s %s_name=%s %s_state=%s %s_public_alive=%s %s_visible=%s %s_pos=%s %s_hp=%s %s_point_distance=%.1f %s_view_age=%.3f %s_last_pos=%s %s_last_age=%.3f',
        key,subject and subject.pid or -1,key,subject and subject.name or 'none',key,view.class,key,view.public,
        key,tostring(view.visible),key,XY(view.point),key,view.hp or 'unknown',key,distance,key,Now()-view.at,
        key,XY(last and last.point),key,last and Now()-last.at or -1)
end
local function Emit(bot,t,event,sample,terminal)
    if t.logs>=(terminal and 20 or 19) then t.dropped=t.dropped+1;return end
    local budget=bot.THD_RemiliaShardLogBudget
    if not budget or Now()-budget.at>=60 then
        budget={at=Now(),count=0,dropped=budget and budget.dropped or 0};bot.THD_RemiliaShardLogBudget=budget
    end
    if budget.count>=128 then budget.dropped=budget.dropped+1;return end
    budget.count=budget.count+1;t.logs=t.logs+1
    sample=sample or Self(bot,t.ability)
    local pending=bot.THD_Remilia and bot.THD_Remilia.pending
    local angle=math.deg(math.atan2(t.point.y-sample.point.y,t.point.x-sample.point.x))%360
    local error=math.abs((angle-sample.facing+540)%360-180)
    print(string.format('[BOT][RemiliaShard] revision=R14 evidence=observation_only pid=%d t=%.3f cast_id=%d event=%s reason=%s elapsed=%.3f previous_sample_at=%.3f point=%s predicted=%s target_at_plan=%s plan_at=%.3f delay=%.3f cast_point=%.3f mana_cost=%.1f phase=%s channel=%s pending_shard=%s active=%s using=%s casting=%s alive=%s stunned=%s silenced=%s hexed=%s action=%d mode=%d self_pos=%s facing=%.1f facing_error=%.1f mana=%.1f mana_before=%.1f mana_delta=%.1f mana_step=%.1f cd=%.3f cd_before=%.3f cd_previous=%.3f outcome=%s target_dead_at=%.3f ally_dead_at=%.3f push_seen=%s trace_dropped=%d log_dropped=%d %s %s',
        bot:GetPlayerID(),Now(),t.id,event,t.reason,Now()-t.issuedAt,t.previousAt or t.before.at,XY(t.point),XY(t.predicted),XY(t.targetAtPlan),t.planAt,
        t.delay,t.castPoint,t.cost,tostring(sample.phase),tostring(sample.channel),tostring(pending and pending.handle==t.ability or false),
        sample.active,tostring(sample.using),tostring(sample.casting),tostring(sample.alive),tostring(sample.stunned),
        tostring(sample.silenced),tostring(sample.hexed),sample.action,sample.mode,XY(sample.point),sample.facing,error,
        sample.mana,t.before.mana,sample.mana-t.before.mana,sample.mana-(t.lastMana or t.before.mana),sample.cd,t.before.cd,
        t.lastCD or t.before.cd,t.outcome or 'pending',t.targetDeadAt or -1,t.allyDeadAt or -1,tostring(t.pushSeen==true),
        t.dropped,budget.dropped,Describe(t,'target'),Describe(t,'ally')))
    budget.dropped=0
end
local function Finish(bot,t,reason,sample)
    UpdateSubjects(t)
    local result=reason
    if reason~='caster_dead' then
        if not t.outcome then result='cast_pending_observation_end'
        elseif t.outcome=='unconfirmed' then
            result=t.allyDeadAt and t.reason=='peel_ally' and 'cast_unconfirmed_ally_dead'
                or t.targetDeadAt and 'cast_unconfirmed_target_dead' or 'cast_unconfirmed'
        elseif t.pushSeen then result='push_observed'
        elseif t.allyDeadAt and t.reason=='peel_ally' then result='peel_ally_dead_observed'
        elseif t.targetDeadAt then
            result=t.outcomeAt and t.targetDeadAt>t.outcomeAt and 'target_dead_after_receipt' or 'target_dead_by_receipt'
        elseif t.targetView.class=='unseen' then result='target_visibility_lost'
        else result='alive_no_push_observed' end
    end
    -- 分类只描述观察到的死亡/击退，不把死亡自动归因为魔晶击杀。
    Emit(bot,t,'finish_'..result,sample,true)
    bot.THD_RemiliaShardTrace=nil
end
local function Begin(bot,a,candidate,before)
    if not before then return end
    local old=bot.THD_RemiliaShardTrace
    if old then Finish(bot,old,'replaced_by_later_cast') end
    bot.THD_RemiliaShardSerial=(bot.THD_RemiliaShardSerial or 0)+1
    local t={ability=a,id=bot.THD_RemiliaShardSerial,issuedAt=before.at,before=before,
        point=candidate.point,predicted=candidate.tracePrediction,targetAtPlan=candidate.traceTarget,
        planAt=candidate.traceAt or before.at,delay=candidate.delay,castPoint=a:GetCastPoint(),cost=a:GetManaCost(),
        target=before.targetSubject,ally=before.allySubject,reason=candidate.reason,
        lastPhase=before.phase,lastCD=before.cd,lastMana=before.mana,nextSubjects=Now()+0.1,
        nextSample=Now()+0.25,samples=0,logs=0,dropped=0,deadline=Now()+3}
    bot.THD_RemiliaShardTrace=t
    UpdateSubjects(t);Emit(bot,t,'issue',before)
end
local function Poll(bot)
    local t=bot.THD_RemiliaShardTrace
    if not t or t.lastAt==Now() then return end
    t.previousAt=t.lastAt or t.before.at
    t.lastAt=Now()
    if t.ability:IsNull() then bot.THD_RemiliaShardTrace=nil;return end
    local sample=Self(bot,t.ability)
    if not sample.alive then Finish(bot,t,'caster_dead',sample);return end
    local events={}
    if sample.phase~=t.lastPhase then
        events[#events+1]=sample.phase and 'phase_enter_observed' or 'phase_exit_observed'
    end
    if not t.cdSeen and sample.cd>t.before.cd+0.01 then t.cdSeen=true;events[#events+1]='cooldown_enter' end
    if not t.manaSeen and not t.outcome and t.lastMana-sample.mana>=math.max(1,t.cost*0.5) then
        t.manaSeen=true;events[#events+1]='mana_drop'
    end
    if Now()>=t.nextSubjects or #events>0 then
        t.nextSubjects=Now()+0.1
        if UpdateSubjects(t) then events[#events+1]='subject_state_change' end
    end
    if #events>0 then Emit(bot,t,table.concat(events,'+'),sample)
    elseif Now()>=t.nextSample and t.samples<6 then
        t.samples=t.samples+1;t.nextSample=Now()+0.25;UpdateSubjects(t);Emit(bot,t,'position_sample',sample)
    end
    t.lastPhase=sample.phase;t.lastCD=sample.cd;t.lastMana=sample.mana
    if Now()>=t.deadline then Finish(bot,t,'observation_end',sample) end
end
local function Result(bot,reason)
    local t=bot.THD_RemiliaShardTrace
    if not t then return end
    t.outcome=reason;t.outcomeAt=Now();UpdateSubjects(t);Emit(bot,t,'cast_'..reason)
end
local function Effect(bot,reason,target)
    local t=bot.THD_RemiliaShardTrace
    if not t then return end
    if target and t.target and target==t.target.handle then t.pushSeen=true end
    UpdateSubjects(t);Emit(bot,t,'effect_'..reason)
end
local function Safe(bot,fn,...)
    if bot.THD_RemiliaShardTraceDisabled then return end
    local ok,value=pcall(fn,bot,...)
    if ok then return value end
    bot.THD_RemiliaShardTrace=nil;bot.THD_RemiliaShardTraceDisabled=true
    print(string.format('[BOT][RemiliaShard] revision=R14 pid=%d t=%.3f event=disabled error=%s',
        bot:GetPlayerID(),Now(),Token(value)))
end
function T.Prepare(bot,a,candidate)
    return Safe(bot,function(unit,ability)
        local before=Self(unit,ability)
        before.targetSubject=Subject(candidate.target);before.allySubject=Subject(candidate.traceAlly)
        return before
    end,a)
end
function T.Begin(bot,a,candidate,before) Safe(bot,Begin,a,candidate,before) end
function T.Poll(bot) if bot.THD_RemiliaShardTrace then Safe(bot,Poll) end end
function T.Result(bot,reason) if bot.THD_RemiliaShardTrace then Safe(bot,Result,reason) end end
function T.Effect(bot,reason,target) if bot.THD_RemiliaShardTrace then Safe(bot,Effect,reason,target) end end
return T
