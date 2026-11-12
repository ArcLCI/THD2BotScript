-- 神奈子R1.5.5：英雄入口施法，ROAM执行阵内动作、进团短步和高压撤离。
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka_config')
local S=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka_common')
local Objective=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka_objective')
local Items=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka_items')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Prediction=require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local GenericItems=require(GetScriptDirectory()..'/THDFuncLib/generic_items')
local ResourceItems=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/map_resource_items')
local ExecutionConfig=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local Auxiliary=require(GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_auxiliary')
local Teleport=require(GetScriptDirectory()..'/THDFuncLib/teleport')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Y={IsHero=S.IsHero,InArena=S.Arena}
local function Observe(bot)
    local s,now=S.State(bot),DotaTime()
    if not bot:IsAlive() then
        if s.rain then S.LogRainEnd(bot,s.rain,'death') end
        S.ArenaSummary(bot,'death')
        s.pending,s.rain,s.center,s.plan,s.lease,s.context,s.exitReason=nil,nil,nil,nil,nil,nil,nil
        s.attack,s.motion=nil,nil
        s.arenaPrimary,s.towerRiskAt,s.objectiveArena=nil,nil,nil
        s.healthSamples,s.objectiveSite,s.objectiveApproach,s.egress=nil,nil,nil,nil
        s.inArena=false;s.noValueSince=nil;s.wait=nil;s.nextScan=-90;s.nextDecision=-90
        return
    end
    local arena=S.Arena(bot)
    if arena and not s.inArena then
        -- 第一次观察到阵法时记录实际位置，前摇期间由生命周期阻止移动。
        s.center=S.Copy(bot:GetLocation());s.openAt=now;s.noValueSince=now;s.wait=nil
        s.arenaStats={orders=0,executed=0,casts=0,stops=0};s.attack=nil
        s.objectiveApproach=nil
        if s.objectiveArena then s.objectiveArena.lastValue=now end
        s.serial=s.serial+1;S.Log(bot,'arena_observed','opened')
    elseif not arena and s.inArena then
        if s.rain then S.LogRainEnd(bot,s.rain,'arena_ended') end
        S.ArenaSummary(bot,s.exitReason or 'ended')
        s.center,s.rain,s.exitReason,s.plan,s.lease=nil,nil,nil,nil,nil
        s.attack=nil
        s.arenaPrimary,s.objectiveArena=nil,nil
        -- 高压退出的走位在阵消失后才开始，不跟着阵内租约清掉。
        if s.egress then
            s.egress.origin=S.Copy(bot:GetLocation())
            s.egress.startedAt=now
        end
        s.lastExit=now;s.noValueSince=nil;s.wait=nil;S.Log(bot,'arena_observed','ended')
    end
    s.inArena=arena
    if arena and s.arenaStats and not s.arenaStats.displaced and S.Distance(bot:GetLocation(),s.center)>=64 then
        s.arenaStats.displaced=true
        local action=bot:GetCurrentActionType()
        local moving=action==BOT_ACTION_TYPE_MOVE_TO or action==BOT_ACTION_TYPE_MOVE_TO_DIRECTLY or action==BOT_ACTION_TYPE_ATTACKMOVE
        S.LogArenaAction(bot,'arena_first_displacement',Actions.Protected(bot) and 'protected'
            or action==BOT_ACTION_TYPE_ATTACK and 'attack' or moving and 'move' or s.wait and 'wait' or 'other')
    end
    local attack=s.attack
    if attack and attack.order and not attack.executed and bot.THD_LastIssuedAction==attack.order
        and bot:GetLastAttackTime()~=attack.lastAttack then
        attack.lastAttack=bot:GetLastAttackTime();attack.executed=true
        if s.arenaStats then
            s.arenaStats.executed=s.arenaStats.executed+1
            s.arenaStats.lastAttackAt=now
        end
        if s.objectiveArena then s.objectiveArena.first=nil end
        if attack.log then S.LogArenaAction(bot,'arena_attack_executed','last_attack_time_changed',attack.target) end
    end
    local p=s.pending
    if not arena and (s.arenaPrimary or s.objectiveArena) and (not p or p.kind~=C.R) then
        s.arenaPrimary,s.objectiveArena=nil,nil
    end
    if p and (p.handle:IsNull() or now>=p.untilAt and not p.handle:IsInAbilityPhase() and not p.handle:IsChanneling()) then s.pending=nil end
    local rain=s.rain
    if not rain then return end
    local a=bot:GetAbilityByName(C.AE)
    if not a then return end
    local channeling,inPhase=a:IsChanneling(),a:IsInAbilityPhase()
    if channeling then rain.observed=true end
    if inPhase then rain.phaseSeen=true end
    -- 保留已经观察到的前摇和引导，结束时只描述采样事实。
    if not channeling and not inPhase and (rain.observed or now>rain.startedAt+a:GetCastPoint()+0.5) then
        S.LogRainEnd(bot,rain,rain.observed and 'channel_observed_then_ended' or 'channel_not_observed')
        s.rain=nil
    end
end
function Y.Protected(bot) return S.IsHero(bot) and Actions.YasakaProtected(bot) end
local function SplashNeighbors(target,points,radius)
    local count=0
    for other,point in pairs(points) do
        if other~=target and S.Distance(points[target],point)<radius then count=count+1 end
    end
    return count
end
local function AttackTarget(bot,c)
    if bot:IsDisarmed() then return nil end
    if c.attackScanned then
        local target=c.attackTarget
        return S.EnemyHero(bot,target) and not target:IsAttackImmune()
            and GetUnitToUnitDistance(bot,target)<=bot:GetAttackRange()-25 and target or nil
    end
    c.attackScanned=true
    local best,score=nil,-math.huge
    local windup=S.AttackTiming(bot)
    local s=S.State(bot)
    local primary=s.arenaPrimary
    local points=primary and {} or nil
    local first=s.arenaStats and s.arenaStats.executed==0
    for _,enemy in ipairs(c.enemies) do
        if S.EnemyHero(bot,enemy) and not enemy:IsAttackImmune()
            and GetUnitToUnitDistance(bot,enemy)<=bot:GetAttackRange()-25 then
            -- 先筛掉首攻前摇内出射程者，再使用当前目标偏好；一次攻击本身不保证禁止追击。
            local forecast=Prediction.Predict(bot,enemy,windup)
            if forecast and GetUnitToLocationDistance(bot,forecast.point)<=bot:GetAttackRange()-25 then
                if points then
                    -- 首击仍可用时沿用开阵主目标，失效则从当前可打目标重选。
                    if first and enemy==primary then c.attackTarget=primary;return primary end
                    points[enemy]=forecast.point
                else
                    local n=(enemy==c.target and 100 or 0)+(1-S.HP(enemy))*50
                    if n>score then best,score=enemy,n end
                end
            end
        end
    end
    if points then
        local radius=S.Special(bot:GetAbilityByName(C.R),'damage_radius',200)-20
        for _,enemy in ipairs(c.enemies) do
            if points[enemy] then
                local n=SplashNeighbors(enemy,points,radius)*75+(enemy==c.target and 50 or 0)+(1-S.HP(enemy))*25
                if n>score then best,score=enemy,n end
            end
        end
    end
    c.attackTarget=best;return best
end
local function DefenseTarget(bot,c)
    if bot:IsDisarmed() then return nil end
    if c.defenseScanned then return S.Enemy(bot,c.defenseTarget) and c.defenseTarget or nil end
    c.defenseScanned=true
    if not c.defend and #c.buildings==0 then return nil end
    for _,building in ipairs(c.buildings) do
        if c.pressure[building].active then
            for _,creep in pairs(bot:GetNearbyCreeps(math.min(1600,bot:GetAttackRange()),true)) do
                if S.Enemy(bot,creep) and creep:GetAttackTarget()==building and not creep:IsAttackImmune() then c.defenseTarget=creep;return creep end
            end
        end
    end
end
local function SafetyExit(bot)
    -- 复用共享模块已经核验的避险任务，不另算逃生路线，也不改其移动订单。
    local task=Tasks.Candidate(bot,'team_roam')
    if not task or DotaTime()-(task.scoredAt or -90)>0.6 then
        task=bot:GetActiveMode()==BOT_MODE_TEAM_ROAM and Tasks.Active(bot,'team_roam') or nil
    end
    if task and (task.kind=='avoid' or task.kind=='clown_exit') and DotaTime()<(task.deadline or math.huge)
        and DotaTime()-(task.scoredAt or -90)<=0.6 then return task.kind end
end
local function RequestEgress(bot,reason,live)
    local s=S.State(bot)
    if s.egress then return end
    local pressure=live and live.pressure
    s.egress={reason=reason,partner=live and live.partner,point=pressure and pressure.escape,
        towerRisk=pressure and (pressure.towerRange or pressure.lockedTower or pressure.incoming>0)
            or bot:WasRecentlyDamagedByTower(0.8)}
end
local function EscapeOwner(bot)
    local mode=bot:GetActiveMode()
    if mode==BOT_MODE_RETREAT then return 'retreat' end
    if bot.THD_TowerEscapeActive or bot.THD_SkillEscapeActive or mode==BOT_MODE_EVASIVE_MANEUVERS then return 'evasive' end
    local task=mode==BOT_MODE_TEAM_ROAM and Tasks.Active(bot,'team_roam')
    if task and (task.kind=='avoid' or task.kind=='clown_exit') then return task.kind end
end
local function CanWalk(bot)
    return not (bot:IsRooted() or bot:IsStunned() or bot:IsHexed() or bot:IsNightmared())
end
local function EgressPlan(bot,c)
    local s,now=S.State(bot),DotaTime()
    local egress=s.egress
    if not egress or not egress.startedAt or S.Arena(bot) then return nil end
    local owner=EscapeOwner(bot)
    local walk=CanWalk(bot)
    -- 活动撤离计时从首个可走动帧开始。租约一旦建立就不续长。
    if walk and not egress.deadline then egress.deadline=now+C.OBJECTIVE_ESCAPE_SECONDS end
    local expired=egress.deadline and now>=egress.deadline
    local position=bot:GetLocation()
    if not expired and c.egress==egress and c.egressOwner==owner and c.egressCanWalk==walk
        and S.Distance(c.egressAt,position)<40 then
        return egress,c.egressPoint
    end
    local point,clear,moved,inRange,locked=Objective.Escape(bot,c,egress,owner~=nil or not walk or expired)
    if moved>=64 and not egress.displaced then
        egress.displaced=true
        S.Log(bot,'arena_egress_displacement',egress.reason,string.format(
            'elapsed=%.2f moved=%.1f owner=%s',now-egress.startedAt,moved,owner or 'roam'))
    end
    if clear or expired then
        S.Log(bot,'arena_egress_end',clear and 'clear' or 'deadline',string.format(
            'exit=%s elapsed=%.2f moved=%.1f tower_range=%d tower_lock=%d',
            egress.reason,now-egress.startedAt,moved,inRange and 1 or 0,locked and 1 or 0))
        s.egress=nil
        return nil
    end
    if owner and owner~=egress.owner then S.Log(bot,'arena_egress_handoff',owner) end
    egress.owner=owner
    if point then egress.point=point end
    c.egress,c.egressOwner,c.egressCanWalk,c.egressAt,c.egressPoint=egress,owner,walk,S.Copy(position),point
    return egress,point
end
local function EgressBlocked(bot,s,reason)
    if s.egress and s.egress.blocked~=reason then
        s.egress.blocked=reason;S.Log(bot,'arena_egress_blocked',reason)
    end
end
local function FinishAttack(bot,protected)
    local s=S.State(bot)
    local a=s.attack
    if not a then return false end
    -- 已执行的一次攻击交回引擎收后摇，不为短租约续期重复STOP。
    if a.executed then s.attack=nil;return false end
    a.finish=nil
    if S.Enemy(bot,a.target) and not a.target:IsAttackImmune() then
        local distance=GetUnitToUnitDistance(bot,a.target)
        if distance>bot:GetAttackRange() then a.finish='target_out_of_range'
        elseif distance>bot:GetAttackRange()-25 then
            local moved=bot:GetLocation()-a.position
            local toward=a.target:GetLocation()-a.position
            if moved:Length2D()>=C.ATTACK_DRIFT
                and (moved.x*toward.x+moved.y*toward.y)>0.7*moved:Length2D()*toward:Length2D() then
                a.finish='possible_attack_chase'
            end
        end
    else a.finish='target_unavailable' end
    -- 前摇、群疗、物品确认/队列优先；只记待收尾，解除后重新核对订单是否仍属于自己。
    if protected then return false end
    if not S.AttackMatches(bot) then s.attack=nil;return false end
    local active=Tasks.Active(bot,'roam')
    if bot:GetActiveMode()~=BOT_MODE_ROAM or bot.THD_ExecutionOwner and bot.THD_ExecutionOwner~='roam' or SafetyExit(bot)
        or active and active.provider~='yasaka_arena' then s.attack=nil;return false end
    local lease=s.lease
    local valid=lease and active==lease and lease.intent=='attack' and lease.target==a.target and DotaTime()<lease.deadline
    -- 同一目标的新鲜报价容许短暂续租交接；没有活动租约或新报价才收尾失效攻击。
    local nextPlan=s.plan
    local renewal=nextPlan and nextPlan.intent=='attack' and nextPlan.target==a.target
        and DotaTime()<nextPlan.validUntil and DotaTime()<nextPlan.deadline
    if valid or renewal then a.lostSince=nil else a.lostSince=a.lostSince or DotaTime() end
    local reason=a.finish or a.lostSince and DotaTime()-a.lostSince>=C.SCAN_INTERVAL and 'attack_lease_lost'
    if not reason or bot:NumQueuedActions()>0 then return false end
    S.LogArenaAction(bot,'arena_attack_stop',reason,a.target)
    bot:Action_ClearActions(true);Actions.Forget(bot);Actions.NoteIssued(bot,'yasaka_attack_stop')
    if s.arenaStats then s.arenaStats.stops=s.arenaStats.stops+1 end
    s.attack=nil;s.nextDecision=-90
    return true
end
local function UpdateArenaValue(bot,c)
    local s,now=S.State(bot),DotaTime()
    if not S.Arena(bot) then return end
    if not s.objectiveArena and (c.serious or c.retreat and c.pressure[bot].active) then
        s.exitReason='danger';RequestEgress(bot,s.exitReason)
    end
    local escape=SafetyExit(bot)
    if escape then s.exitReason='safety_'..escape;RequestEgress(bot,s.exitReason) end
    if not s.exitReason and bot.THD_YasakaExitRequest and now-bot.THD_YasakaExitRequest.at<1 then s.exitReason='travel' end
    bot.THD_YasakaExitRequest=nil
    if s.objectiveArena then
        local arena=s.objectiveArena
        local live=Objective.Live(bot,c,arena)
        if live.fight then arena.partner,arena.contact=live.fight.partner,live.fight.contact end
        local lastAction=math.max(s.openAt,s.lastCastAt or -90,s.arenaStats and s.arenaStats.lastAttackAt or -90)
        local reason
        if c.retreat or bot:GetActiveMode()==BOT_MODE_RETREAT or not live.pressure.safe
            or live.lostPartner and live.pressure.underFire then
            reason='objective_pressure'
            RequestEgress(bot,reason,live)
        elseif not s.rain and now-lastAction>=math.max(C.NO_VALUE_SECONDS,bot:GetSecondsPerAttack()+C.CAST_MARGIN) then
            reason='objective_no_progress'
        elseif live.value then arena.lastValue=now
        elseif now-arena.lastValue>=C.OBJECTIVE_LOST_SECONDS then reason='objective_value_lost' end
        if reason and (not s.exitReason or reason=='objective_pressure' and s.exitReason~='objective_pressure'
            and not string.find(s.exitReason,'^safety_')) then
            s.exitReason=reason
            Objective.Log(bot,'arena_objective_exit',reason,live)
        end
        return
    end
    local rain=S.RainValue(bot,c)
    local a=bot:GetAbilityByName(C.AE)
    local healValue=rain.start and S.CanSpend(bot,a,true) and bot:GetMana()>S.Special(a,'mana_spend',30)
        or s.rain and rain.injured>0
    -- 冷却中的群疗不能当作当前可执行价值，避免空阵等待下一轮冷却。
    if AttackTarget(bot,c) or healValue or DefenseTarget(bot,c) then s.noValueSince=nil
    elseif not s.noValueSince then s.noValueSince=now end
    if s.noValueSince and now-s.noValueSince>=C.NO_VALUE_SECONDS then s.exitReason=s.exitReason or 'no_value' end
end
local function CheckTravel(bot)
    local s,now=S.State(bot),DotaTime()
    if now<(s.nextTravelCheck or -90) then return end
    s.nextTravelCheck=now+0.5
    local item=Teleport.Item(bot)
    if not item or not item:IsFullyCastable() then return end
    -- 仅调用公共TP候选函数；阵内不发TP。退阵后由同一公共入口重新核对路线。
    local desire=GenericItems.ConsiderTeleport(bot,item)
    if desire and desire>0 then s.exitReason='tp_candidate' end
end
function Y.LifecycleDesire(bot)
    if not S.IsHero(bot) then return 0 end
    Observe(bot)
    if not bot:IsAlive() then return 0 end
    if Y.Protected(bot) then return C.CAST_DESIRE end
    if S.Arena(bot) then
        UpdateArenaValue(bot,S.Context(bot))
        if S.State(bot).exitReason and S.Ready(bot:GetAbilityByName(C.QUIT)) and not bot:IsSilenced()
            and not bot:IsStunned() and not bot:IsHexed() then return C.CAST_DESIRE end
    end
    return 0
end
local function RainLifecycle(bot,c)
    local s,now=S.State(bot),DotaTime()
    if not s.rain then return false end
    local a=bot:GetAbilityByName(C.AE)
    if not a then
        S.LogRainEnd(bot,s.rain,'ability_unavailable')
        s.rain=nil
        return false
    end
    if a:IsInAbilityPhase() then
        s.rain.phaseSeen=true
        return true
    end
    if not a:IsChanneling() then return Y.Protected(bot) end
    s.rain.observed=true
    local v=S.RainValue(bot,c)
    local drain=S.Special(a,'mana_spend',30)
    local reason=s.exitReason
    if bot:GetMana()<drain*0.5+math.max(0,drain-bot:GetManaRegen()) then reason='low_mana' end
    local remain=0
    for u in pairs(s.rain.beneficiaries or {}) do
        if S.Visible(u) and GetUnitToUnitDistance(bot,u)<S.Special(a,'regen_radius',600)-20 then remain=remain+1 end
    end
    if remain==0 and v.injured==0 then reason=reason or 'beneficiaries_left' end
    if v.injured==0 and not v.pressed then s.rain.doneSince=s.rain.doneSince or now else s.rain.doneSince=nil end
    if s.rain.doneSince and now-s.rain.doneSince>=C.RAIN_DONE_SECONDS then reason=reason or 'recovered' end
    if now>=s.rain.deadline then reason=reason or 'channel_budget' end
    if reason then
        S.LogRain(bot,c,v,remain,'rain_stop',reason)
        -- 仅明确停止自己的群疗；不替其它技能/物品清动作。
        bot:Action_ClearActions(true);Actions.Forget(bot)
        s.rain,s.pending=nil,nil;s.lastCastAt=now
    elseif now>=(s.rain.nextLogAt or -90) then
        S.LogRain(bot,c,v,remain,'rain_state','channeling')
    end
    return true
end
local function UseE(bot,c,emergencyOnly)
    local a=bot:GetAbilityByName(C.E)
    if not S.CanSpend(bot,a,true) then return false end
    local heal=S.Special(a,'heal_amt',100+50*(a:GetLevel()-1))
    local best,score=nil,0
    for _,ally in ipairs(c.allies) do
        if S.Friendly(bot,ally) and GetUnitToUnitDistance(bot,ally)<=S.Range(a) then
            local hp,p=S.HP(ally),c.pressure[ally]
            local missing=ally:GetMaxHealth()-ally:GetHealth()
            local emergency=hp<=C.EMERGENCY_HEALTH and p.active
            if emergency or not emergencyOnly and missing>=heal*0.8 and (hp<0.75 or p.active) then
                local n=math.min(missing,heal)+(emergency and 500 or 0)+(p.active and 100 or 0)
                if n>score then best,score=ally,n end
            end
        end
    end
    if best then return S.Cast(bot,a,'E_heal',best) end
    if emergencyOnly then return false end
    for _,building in ipairs(c.buildings) do
        if c.hammer and S.Visible(building) and GetUnitToUnitDistance(bot,building)<=S.Range(a)
            and (c.defend or c.pressure[building].active) and building:GetMaxHealth()-building:GetHealth()>=heal then
            return S.Cast(bot,a,'E_building',building)
        end
    end
    local target=c.target
    if S.EnemyHero(bot,target) and not c.retreat and not target:IsMagicImmune()
        and not target:HasModifier('modifier_thdots_yasaka03_debuff') and CanCastStunOnTarget(target) then
        for _,ally in ipairs(c.allies) do
            if S.Friendly(bot,ally) and ally:GetAttackTarget()==target then return S.Cast(bot,a,'E_focus',target) end
        end
    end
    return false
end
local function UseQ(bot,c,urgent)
    local a=bot:GetAbilityByName(C.Q)
    if not S.CanSpend(bot,a,urgent) then return false end
    local delay=a:GetCastPoint()+0.5
    local laneHarass,alliedCreeps=false,{}
    if not urgent and not c.retreat and not c.serious and #c.enemies>0
        and (bot:GetActiveMode()==BOT_MODE_LANING or J.IsInLaningPhase()) then
        -- 原生可能短暂切到attack；用附近兵线确认仍在对线，不要求先取得英雄攻击目标。
        local enemies=bot:GetNearbyLaneCreeps(1000,true)
        for _,creep in pairs(bot:GetNearbyLaneCreeps(1000,false)) do
            if S.Visible(creep) then alliedCreeps[creep]=true end
        end
        laneHarass=#enemies>0 or next(alliedCreeps)~=nil
    end
    local best,value,point,reason=nil,-1,nil,'Q_predict'
    for _,enemy in ipairs(c.enemies) do
        if S.EnemyHero(bot,enemy) and not enemy:IsMagicImmune() and CanCastStunOnTarget(enemy) then
            local prediction=Prediction.Predict(bot,enemy,delay)
            local control=Control.Query(enemy)
            local reliable=control.movement.remaining>=delay-0.1 or enemy:GetMovementDirectionStability()>0.85
                or enemy:IsChanneling() or S.Distance(enemy:GetExtrapolatedLocation(delay),enemy:GetLocation())<35
            local talent=bot:GetAbilityByName('special_bonus_unique_yasaka_4')
            local damage=a:GetAbilityDamage()+(talent and talent:GetLevel()>0 and 90 or 0)
            local kill=enemy:GetHealth()+enemy:GetHealthRegen()*delay<enemy:GetActualIncomingDamage(damage,DAMAGE_TYPE_MAGICAL)
            local attackTarget=enemy:GetAttackTarget()
            local lastHit=laneHarass and alliedCreeps[attackTarget]==true and S.Visible(attackTarget)
                and not enemy:IsDisarmed() and not enemy:IsStunned()
                and GetUnitToUnitDistance(enemy,attackTarget)<=enemy:GetAttackRange()+50
            -- 两条路线都可主动消耗，优先抓敌方补刀；打断/击杀/接控仍排在消耗之前。
            local harassPriority=laneHarass and (lastHit and 225 or 200) or 0
            local priority=enemy:IsChanneling() and 500 or kill and 400 or control.movement.remaining>0 and 300
                or harassPriority>0 and harassPriority or enemy==c.target and 150 or 0
            if reliable and prediction and GetUnitToLocationDistance(bot,prediction.point)<=S.Range(a)
                and control.hard.remaining<=delay+0.25 and (not urgent or priority>=300)
                and (priority>0 or not c.retreat and c.profile=='damage') and priority>value then
                best,value,point=enemy,priority,prediction.point
                reason=priority==225 and 'Q_lane_harass_last_hit' or priority==200 and 'Q_lane_harass' or 'Q_predict'
            end
        end
    end
    if best then return S.Cast(bot,a,reason,nil,point) end
    if urgent or c.profile~='damage' or c.retreat or #c.enemies>0 or #c.towers>0 then return false end
    -- GetNearbyCreeps含中立野怪；普通Q清兵仅以线上小兵为落点和计数依据。
    local creeps=bot:GetNearbyLaneCreeps(math.min(1599,S.Range(a)),true)
    for _,creep in pairs(creeps) do
        if S.Enemy(bot,creep) then
            local p=creep:GetExtrapolatedLocation(delay);local count=0
            for _,other in pairs(creeps) do
                if S.Enemy(bot,other) and S.Distance(other:GetExtrapolatedLocation(delay),p)<=155 then count=count+1 end
            end
            if count>=3 then return S.Cast(bot,a,'Q_lane_creeps_three',nil,p) end
        end
    end
    return false
end
local function UseW(bot,c)
    local a=bot:GetAbilityByName(C.W)
    if not S.CanSpend(bot,a,c.retreat) then return false end
    local radius=S.Special(a,'radius',330)
    local close,disturb,dodge=false,false,false
    for _,enemy in ipairs(c.enemies) do
        if S.EnemyHero(bot,enemy) and GetUnitToUnitDistance(bot,enemy)<radius-45 then close=true end
    end
    for _,ally in ipairs(c.allies) do
        if S.Friendly(bot,ally) and GetUnitToUnitDistance(bot,ally)<radius+200 then
            if ally~=bot then disturb=true end
            if c.pressure[ally].projectile and S.HP(ally)<0.5 and GetUnitToUnitDistance(bot,ally)<radius-30 then dodge=true end
        end
    end
    if dodge or close and not disturb and (c.retreat or c.pressure[bot].active) then return S.Cast(bot,a,'W_counter_or_dodge') end
    return false
end
local Attacking=S.Attacking
local function TowerFightFor(bot,c,enemy,allies,reach)
    -- 单目标必须与同一友军、同一建筑形成真实交战；远处另一座受压塔不能背书。
    for _,ally in ipairs(allies) do
        local allyFighting=Attacking(ally,enemy) or Attacking(enemy,ally)
        local botFighting=Attacking(bot,enemy) or Attacking(enemy,bot)
        for _,tower in ipairs(c.towers) do
            if S.Enemy(bot,tower) and GetUnitToUnitDistance(bot,tower)<=reach+200
                and GetUnitToUnitDistance(enemy,tower)<=tower:GetAttackRange()+350
                and GetUnitToUnitDistance(ally,tower)<=tower:GetAttackRange()+350 then
                local allyAtTower=Attacking(ally,tower) or Attacking(tower,ally)
                local botAtTower=Attacking(bot,tower) or Attacking(tower,bot)
                if allyAtTower and (allyFighting or botFighting) or botAtTower and allyFighting then
                    return true,'attack',tower,ally
                end
            end
        end
        for _,tower in ipairs(c.buildings) do
            if S.Visible(tower) and GetUnitToUnitDistance(bot,tower)<=reach+200
                and (Attacking(enemy,tower) or Attacking(tower,enemy)) and allyFighting then
                return true,'defend',tower,ally
            end
        end
    end
    return false,'none'
end
local function OffensiveArenaSafe(bot,c,delay)
    if c.pressure[bot].attackers>=2 then return false,'visible_focus',0 end
    local incoming=bot:GetIncomingTrackingProjectiles() or {}
    for _,tower in ipairs(c.towers) do
        if S.Enemy(bot,tower) then
            if Attacking(tower,bot) then
                S.State(bot).towerRiskAt=DotaTime()
                return false,'tower_attack',0
            end
            for _,projectile in pairs(incoming) do
                if projectile.caster==tower then
                    S.State(bot).towerRiskAt=DotaTime()
                    return false,'tower_projectile',0
                end
            end
        end
    end
    local closing=0
    for _,enemy in ipairs(c.enemies) do
        if S.EnemyHero(bot,enemy) then
            local forecast=Prediction.Predict(bot,enemy,delay)
            local distance=GetUnitToUnitDistance(bot,enemy)
            local future=forecast and GetUnitToLocationDistance(bot,forecast.point) or distance
            if future<450 and (future<distance-80 or distance<300) then closing=closing+1 end
        end
    end
    -- 所有进攻阵都检查站定风险；多人覆盖不能绕过近身夹击和可见集火。
    if closing>=2 or closing>0 and c.pressure[bot].active then return false,'closing_enemies',closing end
    return true,'safe',closing
end
local function ParticipatingAlly(bot,c,ally,alliedTargets,eligibleAllies)
    if ally==bot or not S.Friendly(bot,ally) or S.HP(ally)<=0.35 or ally:IsStunned()
        or GetUnitToUnitDistance(bot,ally)>=1000 then return false end
    local motion=c.motion[ally]
    if not motion or not motion.velocity then return false end
    local nearest,distance=nil,math.huge
    local fighting=false
    local targets=alliedTargets and {} or nil
    for _,enemy in ipairs(c.enemies) do
        if S.EnemyHero(bot,enemy) then
            local d=GetUnitToUnitDistance(ally,enemy)
            if d<distance then nearest,distance=enemy,d end
            if (targets or not fighting) and (Attacking(ally,enemy) or Attacking(enemy,ally)) then
                fighting=true
                if targets then targets[#targets+1]=enemy end
            end
        end
    end
    for _,tower in ipairs(c.towers) do fighting=fighting or Attacking(ally,tower) or Attacking(tower,ally) end
    -- 受过伤不足以证明仍在掩护；只用可见位置趋势识别离场，不读取他人模式。
    if nearest and S.Distance(motion.point+motion.velocity*0.6,nearest:GetLocation())>distance+80 then return false end
    if targets then
        eligibleAllies[ally]=true
        for _,enemy in ipairs(targets) do alliedTargets[enemy]=alliedTargets[enemy] or ally end
    end
    return fighting
end
local function StayValue(bot,c,enemy,delay,sustainDelay)
    local first=Prediction.Predict(bot,enemy,delay)
    local later=Prediction.Predict(bot,enemy,sustainDelay)
    local control=c.controls[enemy]
    local movement=control and control.valid and control.movement or {active=false,remaining=0,unknown=true}
    local motion=c.motion[enemy]
    local distance=GetUnitToUnitDistance(bot,enemy)
    local v={distance=distance,firstPoint=first and first.point,
        first=first and GetUnitToLocationDistance(bot,first.point) or math.huge,
        later=later and GetUnitToLocationDistance(bot,later.point) or math.huge,model=first and first.model or 'none',
        remaining=math.max(0,movement.remaining-(DotaTime()-c.at)),unknown=movement.unknown,stable=0,outward=false,reason='unproven'}
    if motion and motion.velocity then
        local delta=enemy:GetLocation()-bot:GetLocation()
        local radial=(motion.velocity.x*delta.x+motion.velocity.y*delta.y)/math.max(1,distance)
        v.outward=radial>60
        if v.outward then
            -- 已观察到外移时以实际可执行窗口复核，防止停步模型掩盖离场趋势。
            local point=motion.point+motion.velocity*delay
            local distance=GetUnitToLocationDistance(bot,point)
            if distance>v.first then v.first,v.firstPoint=distance,point end
            v.later=math.max(v.later,GetUnitToLocationDistance(bot,motion.point+motion.velocity*sustainDelay))
        end
        v.stable=motion.stillSince and DotaTime()-motion.stillSince or 0
    end
    if not movement.unknown and v.remaining>=sustainDelay+0.1 then v.reason='known_control'
    elseif control and control.valid and not movement.active and v.stable>=C.STABLE_SECONDS then v.reason='observed_stay'
    else
        local target=enemy:GetAttackTarget()
        if motion and DotaTime()-motion.fightSince>=C.FIGHT_SECONDS and S.Visible(target)
            and target:GetTeam()==bot:GetTeam() and Attacking(enemy,target) then v.reason='sustained_attack' end
    end
    v.reliable=v.reason~='unproven'
    return v
end
local function DamagePrimary(c,a,targets,values,reach,requireStay)
    local points={}
    for _,enemy in ipairs(targets) do points[enemy]=values[enemy].firstPoint end
    local radius=S.Special(a,'damage_radius',200)-20
    local best,score,splash=nil,-math.huge,0
    for _,enemy in ipairs(targets) do
        local v=values[enemy]
        local stays=v.reliable and v.later<reach-80
        if stays or not requireStay then
            local neighbors=SplashNeighbors(enemy,points,radius)
            -- 续留和同目标协同有价值，预测聚集时再提高溅射中心的优先级。
            local n=(stays and 200 or 0)+(v.ally and 75 or 0)+neighbors*75
                +(enemy==c.target and 50 or 0)+(1-S.HP(enemy))*25
            if n>score then best,score,splash=enemy,n,neighbors end
        end
    end
    return best,splash
end
local function LogOpenGate(bot,c,a,reason,action)
    local s,now=S.State(bot),DotaTime()
    if now<(s.nextOpenGateLog or -90) or not a or a:IsNull() or a:GetLevel()==0 or not a:IsCooldownReady() then return end
    if #c.enemies<2 then
        if c.profile~='support' or #c.enemies>0 or #c.allies<2 then return end
        local rain=S.RainValue(bot,c)
        if not rain.target or rain.count<2 then return end
    end
    -- 只记录尚未评估的潜在窗口，优先动作发单不代表R本来满足开阵条件。
    s.nextOpenGateLog=now+2
    S.Log(bot,'arena_open_blocked',reason,string.format('enemies=%d prior_action=%s evaluated=0',
        #c.enemies,action or 'none'))
end
local function OpenArena(bot,c)
    local s,a=S.State(bot),bot:GetAbilityByName(C.R)
    local now=DotaTime()
    local blocked=now-s.lastExit<C.REOPEN_SECONDS and 'reopen_interval'
        or c.retreat and 'retreat' or c.serious and 'serious_danger' or SafetyExit(bot)
    if blocked or not S.CanSpend(bot,a,false) then
        LogOpenGate(bot,c,a,blocked or 'unavailable_or_mana_reserve')
        return false
    end
    local damageTeamFight=c.profile=='damage' and #c.enemies>=2
    local alliedTargets,eligibleAllies=damageTeamFight and {} or nil,damageTeamFight and {} or nil
    local availableAllies,participating,coveredTargets,values={},{},{},{}
    local reach=bot:GetAttackRange()+S.Special(a,'attack_range_bonus',450)
    local attackTarget=bot:GetAttackTarget()
    local windup,period=S.AttackTiming(bot,a)
    local startDelay=a:GetCastPoint()+C.CAST_MARGIN
    if damageTeamFight then startDelay=math.max(startDelay,S.AttackWait(bot,windup,period)) end
    local delay=startDelay+windup
    -- 保护余量与S.Cast同源，续留估计计入R减攻速；两时点通过仍不是两次命中承诺。
    local sustainDelay=delay+math.max(0.5,period)
    for _,ally in ipairs(c.allies) do
        if ParticipatingAlly(bot,c,ally,alliedTargets,eligibleAllies) then
            availableAllies[#availableAllies+1]=ally
            participating[ally]=true
        end
    end
    for _,enemy in ipairs(c.enemies) do
        -- 快照中的句柄使用前再校验；只把本目标的交战计入覆盖，避免一个攻击目标替全场背书。
        if S.EnemyHero(bot,enemy) and not enemy:IsAttackImmune() and GetUnitToUnitDistance(bot,enemy)<reach-80 then
            local enemyTarget=enemy:GetAttackTarget()
            local ally=alliedTargets and alliedTargets[enemy]
            local assist=ally and 'attack' or 'none'
            local control=c.controls[enemy]
            local sources=damageTeamFight and not ally and control and control.movementSources
            if sources then
                for _,source in ipairs(c.allies) do
                    if eligibleAllies[source] and (sources[source] or 0)>now-c.at then
                        ally,assist=source,'control'
                        break
                    end
                end
            end
            local engaged=ally or enemy==c.target or enemy==attackTarget
                or S.Visible(enemyTarget) and enemyTarget:GetTeam()==bot:GetTeam()
            if engaged then
                local value=StayValue(bot,c,enemy,delay,sustainDelay)
                value.ally,value.assist=ally,assist
                values[enemy]=value
                if value.first<reach-80 then
                    coveredTargets[#coveredTargets+1]=enemy
                    if ally and not participating[ally] then
                        availableAllies[#availableAllies+1]=ally
                        participating[ally]=true
                    end
                end
            end
        end
    end
    local allies,covered=#availableAllies,#coveredTargets
    local safe,safetyReason,closing=OffensiveArenaSafe(bot,c,delay)
    local waitSafe,waitReason=S.SafePoint(bot,c,bot:GetLocation())
    local towerFight,towerKind,tower,partner=false,'none',nil,nil
    local reject=not safe and safetyReason or 'no_sustained_fight'
    if covered==1 and safe then
        local enemy=coveredTargets[1]
        local value=values[enemy]
        -- 短控末端或刚停一步不能背书塔内空等；可靠续留的真实塔战仍允许开阵。
        if value.later<reach-80 and value.reliable then
            towerFight,towerKind,tower,partner=TowerFightFor(bot,c,enemy,availableAllies,reach)
        else reject=value.later>=reach-80 and 'leaving_before_sustain' or not waitSafe and 'unsafe_wait_unproven_stay' or 'unproven_stay' end
    end
    local offensive=safe and not bot:IsDisarmed() and S.HP(bot)>=C.OPEN_HEALTH and (covered>=2 and allies>=1 or towerFight)
    local primary,splash=nil,0
    local recentTower=now-(s.towerRiskAt or -math.huge)<C.TOWER_RISK_SECONDS
    local requireStay=damageTeamFight and covered>=2 and (not waitSafe or c.pressure[bot].active or recentTower)
    if offensive and damageTeamFight and covered>=2 then
        -- 塔弹刚消失或仍受压时，两个仅能赶上首击的目标不足以支持站定。
        primary,splash=DamagePrimary(c,a,coveredTargets,values,reach,requireStay)
        if not primary then
            offensive=false
            reject=waitReason=='tower_range' and 'tower_range_no_reliable_stay'
                or not waitSafe and 'unsafe_position_no_reliable_stay' or 'pressure_no_reliable_stay'
        end
    end
    if bot:IsDisarmed() then reject='disarmed' elseif S.HP(bot)<C.OPEN_HEALTH then reject='low_health' end
    local rain=c.profile=='support' and #c.enemies==0 and S.RainValue(bot,c)
    local wantsRecovery=rain and rain.target and rain.count>=2 and S.HP(bot)>=C.OPEN_HEALTH
    -- R以脚下为阵心。先让原走位离开塔火力和无效落点，到安全位置再重算覆盖。
    local recovery=wantsRecovery and safe and waitSafe
    if wantsRecovery and not recovery then reject='recovery_'..(not safe and safetyReason or waitReason) end
    local function LogOpen(event,reason)
        local rows,partners,assists={},{},{}
        for _,enemy in ipairs(c.enemies) do
            local v=values[enemy]
            if v and S.EnemyHero(bot,enemy) then
                rows[#rows+1]=string.format('%d:%s:%s:d%.1f:f%.1f:s%.1f:%s:ctrl%.2f:unknown%d:still%.2f:out%d:%s',
                    enemy:GetPlayerID(),tostring(enemy),enemy:GetUnitName(),v.distance,v.first,v.later,v.model,v.remaining,
                    v.unknown and 1 or 0,v.stable,v.outward and 1 or 0,v.reason)
                if v.ally then
                    assists[#assists+1]=string.format('%d:%s:%d',enemy:GetPlayerID(),v.assist,v.ally:GetPlayerID())
                end
            end
        end
        for _,ally in ipairs(availableAllies) do partners[#partners+1]=tostring(ally:GetPlayerID()) end
        S.Log(bot,event,reason,string.format('allies=%d covered=%d tower_fight=%d reach=%.1f delay=%.2f sustain_delay=%.2f first_at=%.3f period_estimate=%.2f tower_kind=%s tower=%s partner=%d self_hp=%.3f focus=%d closing=%d safety=%s wait_safe=%d wait_reason=%s primary=%d splash_neighbors=%d require_stay=%d recent_tower=%d assists=%s partners=%s candidates=%s',
            allies,covered,towerFight and 1 or 0,reach,delay,sustainDelay,DotaTime()+delay,period,towerKind,tower and tower:GetUnitName() or 'none',
            partner and partner:GetPlayerID() or -1,S.HP(bot),c.pressure[bot].attackers,closing,safetyReason,waitSafe and 1 or 0,waitReason,
            primary and primary:GetPlayerID() or -1,splash,requireStay and 1 or 0,recentTower and 1 or 0,
            table.concat(assists,','),table.concat(partners,','),table.concat(rows,';')))
    end
    if offensive or recovery then
        if S.Cast(bot,a,recovery and 'R_group_recovery' or 'R_sustained_fight') then
            s.openReject=nil
            s.arenaPrimary=primary
            s.objectiveArena=nil
            LogOpen('arena_open_value',recovery and 'recovery' or 'combat')
            return true
        end
    elseif wantsRecovery or next(values)~=nil then
        local signature=reject..':'..covered..':'..allies
        if signature~=s.openReject and DotaTime()>=(s.nextOpenLog or -90) then
            -- 候选拒绝原因发生变化才限频留证，避免每轮思考重复打印。
            s.openReject=signature;s.nextOpenLog=DotaTime()+2;LogOpen('arena_open_reject',reject)
        end
    else s.openReject=nil
    end
    return false
end
local function FirstAttackTarget(bot,c)
    local s=S.State(bot)
    if not s.arenaPrimary or not s.arenaStats or s.arenaStats.executed>0 or c.retreat or c.pressure[bot].active
        or bot:GetActiveMode()~=BOT_MODE_ROAM or not ExecutionConfig.RoamEnabled()
        or bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() then return nil end
    local windup,period=S.AttackTiming(bot)
    local now=DotaTime()
    -- 给阵起手后的ROAM交接和一次前摇留出短窗口。超时即恢复普通阵内技能顺序。
    local deadline=s.openAt+math.min(1.25,C.CAST_MARGIN+windup+C.SCAN_INTERVAL*2)
    local position=bot:GetLocation()
    if now>=deadline or now<Tasks.RetryAt(bot,'roam') or not s.center
        or S.Distance(position,s.center)>C.ARENA_RADIUS-30 then return nil end
    local target=AttackTarget(bot,c)
    if not target or target:HasModifier('modifier_fountain_glyph') or not S.SafePoint(bot,c,position) then return nil end
    local wait=S.AttackWait(bot,windup,period)
    local attacking=S.AttackMatches(bot) and s.attack.target==target
    local queued=bot:NumQueuedActions()
    -- 当前ROAM自己的单次普攻也可能占一个队列位，核对来源后才允许等它出手。
    if queued>0 and (not attacking or queued~=1 or bot:GetQueuedActionType(0)~=BOT_ACTION_TYPE_ATTACK) then return nil end
    if not attacking and (wait>C.SCAN_INTERVAL or now+wait+windup>deadline) then return nil end
    local delay=attacking and windup or windup+wait
    if not OffensiveArenaSafe(bot,c,delay) then return nil end
    if not attacking and wait>0 then
        local forecast=Prediction.Predict(bot,target,delay)
        if not forecast or GetUnitToLocationDistance(bot,forecast.point)>bot:GetAttackRange()-25 then return nil end
    end
    return target
end
local function ObjectivePlan(bot,c)
    local s,a=S.State(bot),bot:GetAbilityByName(C.R)
    if c.retreat or EscapeOwner(bot) or SafetyExit(bot) or S.HP(bot)<C.OPEN_HEALTH
        or DotaTime()-s.lastExit<C.REOPEN_SECONDS or not S.CanSpend(bot,a,false)
        or bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() then return nil end
    return Objective.Opening(bot,c,a),a
end
local function CanPosition(bot)
    return ExecutionConfig.RoamEnabled() and CanWalk(bot) and DotaTime()>=Tasks.RetryAt(bot,'roam')
end
local function StepValid(bot,c,plan,a,task)
    return plan and plan.move and DotaTime()<plan.deadline and Objective.SameFight(task.objectiveFight,plan.fight)
        and Objective.CanStep(bot,c,plan,a,task)
end
local function RememberApproach(s,plan)
    if not s.objectiveApproach then
        s.objectiveApproach={fight=plan.fight,deadline=plan.deadline,steps=0,seenAt=DotaTime()}
    end
end
local function TryObjectiveArena(bot,c)
    local s=S.State(bot)
    local plan,a=ObjectivePlan(bot,c)
    if not plan then
        if c.objectiveMissing and DotaTime()>=(s.nextObjectiveReject or -90) then
            s.nextObjectiveReject=DotaTime()+2;Objective.LogMissing(bot,c)
        end
        return false
    end
    if plan.move then
        local positioning=DotaTime()<plan.deadline and CanPosition(bot)
        if positioning then RememberApproach(s,plan) end
        return false,true,positioning
    end
    if plan.value and S.Cast(bot,a,'R_objective_'..plan.fight.site.kind) then
        s.objectiveArena={site=plan.fight.site,partner=plan.fight.partner,contact=plan.fight.contact,
            first=plan.value.kind,lastValue=DotaTime()}
        s.arenaPrimary=plan.value.target
        s.openReject=nil
        Objective.Log(bot,'arena_objective_open',plan.fight.site.kind,plan)
        return true
    end
    if not plan.value and DotaTime()>=(s.nextObjectiveReject or -90) then
        s.nextObjectiveReject=DotaTime()+2
        Objective.Log(bot,'arena_objective_reject',plan.reason,plan)
    end
    return false,true
end
local function ArenaSpells(bot,c)
    local arena=S.State(bot).objectiveArena
    local live=arena and Objective.Live(bot,c,arena)
    local value=live and live.value
    local rain=value and value.rain or S.RainValue(bot,c)
    local canRain=live and live.pressure.safe or not arena and not c.serious
    local a=bot:GetAbilityByName(C.AE)
    if rain.start and S.CanSpend(bot,a,true) and canRain
        and bot:GetMana()>S.Special(a,'mana_spend',30) then
        if Items.Defensive(bot,c,true) then return true end
        if S.Cast(bot,a,'AE_rescue',rain.target) then
            S.State(bot).rain.beneficiaries=rain.beneficiaries
            if arena then arena.first=nil end
            S.LogRain(bot,c,rain,rain.injured,'rain_state','started');return true
        end
    end
    if arena then
        if value and value.kind=='blind' and S.Cast(bot,bot:GetAbilityByName(C.AW),'AW_objective_blind',nil,value.point)
            or value and value.kind=='area_control' and S.Cast(bot,bot:GetAbilityByName(C.AQ),'AQ_objective_control') then
            arena.first=nil
            Objective.Log(bot,'arena_objective_action',value.kind,live)
            return true
        end
        -- 团战分支已确定当前动作。普攻交给持有租约的ROAM，空窗按阵内预算退出。
        return false,true
    end
    a=bot:GetAbilityByName(C.AW)
    if S.CanSpend(bot,a,false) then
        local first=FirstAttackTarget(bot,c)
        local pressure={}
        if first then
            for _,enemy in ipairs(c.enemies) do
                if S.EnemyHero(bot,enemy) and not enemy:IsMagicImmune() then
                    local target=enemy:GetAttackTarget()
                    if S.Friendly(bot,target) and Attacking(enemy,target) then
                        pressure[enemy]=S.HP(target)<C.SUPPORT_RAIN_SINGLE and 2 or 1
                    end
                end
            end
        end
        local best,score,point,urgent=nil,0,nil,false
        local radius=S.Special(a,'effect_radius',375)
        for _,enemy in ipairs(c.enemies) do
            if S.EnemyHero(bot,enemy) and not enemy:IsMagicImmune() then
                local p=enemy:GetExtrapolatedLocation(a:GetCastPoint())
                local count,threat=0,0
                for _,other in ipairs(c.enemies) do
                    if S.EnemyHero(bot,other) and S.Distance(other:GetLocation(),p)<radius then
                        count=count+1;threat=threat+(pressure[other] or 0)
                    end
                end
                local enemyTarget=enemy:GetAttackTarget()
                local attacking=S.Visible(enemyTarget) and enemyTarget:GetTeam()==bot:GetTeam()
                local sustained=attacking or enemy==c.target or Control.Query(enemy).movement.remaining>1
                local n=count*100+(attacking and enemy:GetAttackDamage()/math.max(0.3,enemy:GetSecondsPerAttack()) or 0)
                local immediate=threat>=2
                if (sustained or immediate) and (immediate and not urgent or immediate==urgent and n>score)
                    and GetUnitToLocationDistance(bot,p)<=S.Range(a) then
                    best,score,point,urgent=enemy,n,p,immediate
                end
            end
        end
        if best and first and not urgent then
            local stats=S.State(bot).arenaStats
            if not stats.awDeferred then
                stats.awDeferred=true
                S.LogArenaAction(bot,'arena_aw_deferred','first_attack_ready',first)
            end
            -- 低优先级动作一起让出本次普攻窗口，避免AQ或物品接替AW抢占。
            return false,true
        end
        if best and S.Cast(bot,a,'AW_blind_area',nil,point) then return true end
    end
    -- 阵内Q是无目标技能：固定中心取施法时神奈子的位置，并非鼠标区域。
    a=bot:GetAbilityByName(C.AQ)
    if S.CanSpend(bot,a,false) then
        local radius=S.Special(a,'radius',550)-60
        for _,enemy in ipairs(c.enemies) do
            if S.EnemyHero(bot,enemy) and not enemy:IsMagicImmune() and GetUnitToUnitDistance(bot,enemy)<radius then
                local enemyTarget=enemy:GetAttackTarget()
                if enemy==c.target or S.Visible(enemyTarget) and enemyTarget:GetTeam()==bot:GetTeam()
                    or Control.Query(enemy).movement.remaining>1 then
                    return S.Cast(bot,a,'AQ_fixed_self_area')
                end
            end
        end
    end
    return false
end
function Y.Think(bot)
    if not S.IsHero(bot) then return false end
    Observe(bot)
    -- 先确认已发单的消耗品，避免等待确认的保护分支挡住确认入口。
    ResourceItems.PumpCastConfirmation(bot)
    if not bot:IsAlive() then return true end
    local s,c=S.State(bot),S.Context(bot)
    if not S.Arena(bot) then Objective.ObserveSite(bot,c) end
    UpdateArenaValue(bot,c)
    local confirmation=Auxiliary.PendingConfirmation(bot)
    local protected=Y.Protected(bot) or s.lastCastAt==DotaTime() or Actions.Protected(bot)
        or confirmation and DotaTime()<confirmation
    -- 收尾不占用新的决策间隔；可同帧停旧追击后发救命物品，不等待攻击完成。
    local stopped=FinishAttack(bot,protected or bot:IsStunned() or bot:IsHexed() or bot:IsNightmared())
    if RainLifecycle(bot,c) then return true end
    if protected then EgressBlocked(bot,s,'protected_lifecycle');return true end
    local egress=EgressPlan(bot,c)
    if egress then
        -- 撤离交给持有租约的模式，英雄入口只允许已有急救路径。
        if DotaTime()>=s.nextDecision then
            s.nextDecision=DotaTime()+C.SCAN_INTERVAL
            if not UseE(bot,c,true) then Items.Defensive(bot,c,false) end
        end
        return true
    end
    if DotaTime()<s.nextDecision then return stopped end
    s.nextDecision=DotaTime()+C.SCAN_INTERVAL
    if S.Arena(bot) then
        if not s.exitReason then CheckTravel(bot) end
        if s.exitReason and S.Cast(bot,bot:GetAbilityByName(C.QUIT),'R_quit_'..s.exitReason) then return true end
        if Items.Defensive(bot,c,false) or Items.Control(bot,c,true) then return true end
        if s.exitReason then EgressBlocked(bot,s,'quit_unavailable');return false end
        local cast,defer=ArenaSpells(bot,c)
        if cast then return true end
        if defer then return stopped end
        if Items.Control(bot,c,false) or Items.Offensive(bot,c) then return true end
    else
        local priority=UseE(bot,c,true) or Items.Defensive(bot,c,false) or UseW(bot,c) or Items.Mobility(bot,c)
            or Items.Control(bot,c,true) or UseQ(bot,c,true)
        if priority then
            LogOpenGate(bot,c,bot:GetAbilityByName(C.R),'priority_action',s.pending and s.pending.kind)
            return true
        end
        local cast,objectiveFight,positioning=TryObjectiveArena(bot,c)
        if cast then return true end
        if positioning then return stopped end
        if UseE(bot,c,false) then
            LogOpenGate(bot,c,bot:GetAbilityByName(C.R),'normal_e',s.pending and s.pending.kind)
            return true
        end
        if not objectiveFight and OpenArena(bot,c)
            or Items.Control(bot,c,false) or UseQ(bot,c,false) or Items.Offensive(bot,c) then return true end
    end
    return stopped
end
local function Candidate(bot,c)
    local s=S.State(bot)
    if not s.center or s.exitReason then return nil end
    local position=bot:GetLocation()
    if S.Distance(position,s.center)>C.ARENA_RADIUS-30 then
        local point=S.Toward(s.center,position,C.ARENA_RADIUS-100)
        if S.SafePoint(bot,c,point) then return {intent='move',location=point,reason='arena_boundary'} end
        s.exitReason='unsafe_boundary';return nil
    end
    if s.objectiveArena then
        local value=Objective.Live(bot,c,s.objectiveArena).value
        if value and value.kind=='attack' then return {intent='attack',target=value.target,reason='arena_objective_attack'} end
        return {intent='wait',reason='arena_objective_action'}
    end
    if c.profile=='support' then
        for _,ally in ipairs(c.allies) do
            if ally~=bot and S.Friendly(bot,ally) and S.HP(ally)<C.SUPPORT_RAIN_SINGLE and c.pressure[ally].active
                and GetUnitToUnitDistance(bot,ally)>550 then
                local point=S.Toward(position,ally:GetLocation(),math.min(180,GetUnitToUnitDistance(bot,ally)-500))
                point=S.Toward(s.center,point,C.ARENA_RADIUS)
                if S.SafePoint(bot,c,point) and GetUnitToLocationDistance(bot,point)>50 then
                    return {intent='move',location=point,reason='arena_heal_coverage'}
                end
            end
        end
    end
    local target=AttackTarget(bot,c)
    if target then return {intent='attack',target=target,reason='arena_hero_attack'} end
    target=DefenseTarget(bot,c)
    if target then return {intent='attack',target=target,reason='arena_defense_no_hero_proc'} end
    return {intent='wait',reason='arena_value_grace'}
end
function Y.Prepare(bot)
    if not S.IsHero(bot) or not bot:IsAlive() then return nil,0 end
    Observe(bot)
    local s,now=S.State(bot),DotaTime()
    local arena=S.Arena(bot)
    if Actions.Protected(bot) or not arena and not s.egress and not S.Ready(bot:GetAbilityByName(C.R)) then return nil,0 end
    local c=S.Context(bot)
    local p
    if arena then
        UpdateArenaValue(bot,c)
        p=Candidate(bot,c)
    else
        -- 退阵后 R 在冷却，撤离任务直接经过动作准入。
        local egress,point=EgressPlan(bot,c)
        if egress then
            if point and CanPosition(bot) then
                p={intent='move',location=point,reason='arena_egress',egress=egress,deadline=egress.deadline}
            elseif not EscapeOwner(bot) then
                EgressBlocked(bot,s,not CanWalk(bot) and 'movement_control' or point and 'movement_unavailable' or 'no_escape_point')
            end
        elseif S.Ready(bot:GetAbilityByName(C.R)) and CanPosition(bot) then
            local objective,a=ObjectivePlan(bot,c)
            local active=s.lease and s.lease.objectiveStep and now<s.lease.deadline
                and GetUnitToLocationDistance(bot,s.lease.location)>40 and s.lease
            if active and StepValid(bot,c,objective,a,active) then
                p={intent='move',location=active.location,reason=active.reason,objectiveStep=active.objectiveStep,
                    objectiveFight=active.objectiveFight,objectiveLanding=active.objectiveLanding,key=active.key,deadline=active.deadline}
            elseif not active and objective and objective.move and now<objective.deadline then
                p={intent='move',location=objective.move,reason='arena_objective_position',objectiveStep=objective.fight.site,
                    objectiveFight=objective.fight,objectiveLanding=objective.landing,
                    deadline=math.min(objective.deadline,now+C.OBJECTIVE_STEP_SECONDS)}
            end
        end
    end
    if not p then return nil,0 end
    local old=s.plan
    if not p.key and old and now<old.deadline and p.intent==old.intent and p.target==old.target
        and p.egress==old.egress
        and (not p.objectiveStep and not old.objectiveStep or Objective.SameFight(p.objectiveFight,old.objectiveFight))
        and (not p.location or S.Distance(p.location,old.location)<60) then
        p.key=old.key;p.deadline=old.deadline
        if p.objectiveStep then p.location=old.location end
    elseif not p.key then
        s.serial=s.serial+1;p.key='yasaka_arena:'..s.serial
        p.deadline=p.deadline or now+0.8
    end
    p.provider='yasaka_arena';p.actor=bot;p.executionVersion=2;p.mode=BOT_MODE_ROAM
    p.preparedAt=now;p.validUntil=math.min(now+0.25,p.deadline);p.score=C.ARENA_DESIRE
    p.tolerance=40;p.arrivalRadius=40;p.stallSeconds=math.max(0.8,bot:GetSecondsPerAttack()+0.5)
    p.externalProgress=p.intent=='wait'
    s.plan=p;return p,p.score
end
function Y.Start(bot,task)
    if not S.IsHero(bot) or S.State(bot).exitReason or DotaTime()>=task.deadline then return false end
    if task.egress then
        local egress,point=EgressPlan(bot,S.Context(bot))
        if egress~=task.egress or not point or not CanPosition(bot) or S.Distance(point,task.location)>=1 then return false end
    elseif task.objectiveStep then
        if S.Arena(bot) or not CanPosition(bot) then return false end
        local c=S.Context(bot)
        local objective,a=ObjectivePlan(bot,c)
        if not StepValid(bot,c,objective,a,task) then return false end
        RememberApproach(S.State(bot),objective)
    elseif not S.Arena(bot) then return false end
    S.State(bot).lease=task;return true
end
local function OrdinaryAction(action)
    return action==BOT_ACTION_TYPE_NONE or action==BOT_ACTION_TYPE_IDLE or action==BOT_ACTION_TYPE_ATTACK
        or action==BOT_ACTION_TYPE_MOVE_TO or action==BOT_ACTION_TYPE_MOVE_TO_DIRECTLY or action==BOT_ACTION_TYPE_ATTACKMOVE
end
function Y.Execute(bot,task)
    local s=S.State(bot)
    if not s.lease or s.lease.key~=task.key or bot:GetActiveMode()~=BOT_MODE_ROAM
        or bot.THD_ExecutionOwner~='roam' or Tasks.Active(bot,'roam')~=task then
        return {status='INVALID',reason='arena_lease_lost'}
    end
    if task.egress then
        ResourceItems.PumpCastConfirmation(bot)
        local confirmation=Auxiliary.PendingConfirmation(bot)
        if Actions.Protected(bot) or not CanWalk(bot) or confirmation and DotaTime()<confirmation then
            EgressBlocked(bot,s,'movement_protected')
            return {status='PROTECTED',reason='arena_egress_protected'}
        end
        local egress,point=EgressPlan(bot,S.Context(bot))
        if egress~=task.egress or not point or S.Distance(point,task.location)>=1 then
            return {status='COMPLETE',reason='arena_egress_changed'}
        end
        local before=Tasks.Capture(bot)
        local accepted,issued=Actions.Move(bot,point,40,'move',false,'roam')
        if not accepted and issued then return {status='COMPLETE',reason='arena_egress_yielded'} end
        if issued then
            egress.blocked=nil
            S.Log(bot,'arena_egress_order',egress.reason,string.format(
                'x=%.1f y=%.1f elapsed=%.2f',point.x,point.y,DotaTime()-egress.startedAt))
        end
        return Tasks.ResultAfter(bot,task,before)
    end
    if Y.Think(bot) then return {status='PROTECTED',reason='yasaka_cast'} end
    if task.objectiveStep then
        if S.Arena(bot) or DotaTime()>=task.deadline then return {status='COMPLETE',reason='objective_step_done'} end
        if GetUnitToLocationDistance(bot,task.location)<=40 then return {status='COMPLETE',reason='objective_arrived'} end
        local c=S.Context(bot)
        local plan,a=ObjectivePlan(bot,c)
        if bot:IsRooted() or not StepValid(bot,c,plan,a,task) then
            return {status='COMPLETE',reason='objective_position_changed'}
        end
        local before=Tasks.Capture(bot)
        local accepted,issued=Actions.Move(bot,task.location,40,'move',false,'roam')
        if not accepted and issued then return {status='COMPLETE',reason='objective_position_yielded'} end
        if issued then
            RememberApproach(s,plan)
            local approach=s.objectiveApproach
            if approach.lastKey~=task.key then approach.steps=approach.steps+1;approach.lastKey=task.key end
            Objective.Log(bot,'arena_objective_position',plan.fight.site.kind,plan)
        end
        return Tasks.ResultAfter(bot,task,before)
    end
    if not S.Arena(bot) then return {status='COMPLETE',reason='arena_ended'} end
    if s.exitReason then return {status='COMPLETE',reason='arena_exit_requested'} end
    local p=Candidate(bot,S.Context(bot))
    if not p or p.intent~=task.intent or p.target~=task.target then return {status='COMPLETE',reason='arena_value_changed'} end
    local before=Tasks.Capture(bot)
    if task.intent=='attack' then
        s.wait=nil
        local _,issued=Actions.Attack(bot,task.target,true,'roam')
        if issued then
            local v=s.arenaStats
            local log=v and (v.orders==0 or v.lastTarget~=task.target)
            s.attack={target=task.target,at=DotaTime(),position=S.Copy(bot:GetLocation()),
                order=bot.THD_LastIssuedAction,lastAttack=bot:GetLastAttackTime(),log=log}
            if v then v.orders=v.orders+1;v.lastTarget=task.target end
            if log then S.LogArenaAction(bot,'arena_attack_order','first_or_target_changed',task.target) end
        end
    elseif task.intent=='move' then
        s.wait=nil
        if not S.SafePoint(bot,S.Context(bot),task.location) or S.Distance(task.location,s.center)>C.ARENA_RADIUS then
            return {status='COMPLETE',reason='arena_position_changed'}
        end
        if GetUnitToLocationDistance(bot,task.location)<=40 then return {status='COMPLETE',reason='arena_arrived'} end
        Actions.Move(bot,task.location,40,'move',false,'roam')
    else
        if task.reason=='arena_objective_action' then
            return {status='WAITING',reason='arena_objective_action',deadline=task.deadline}
        end
        if not s.wait then
            local safe,reason=S.SafePoint(bot,S.Context(bot),bot:GetLocation())
            if not safe then
                s.exitReason='unsafe_wait_'..reason;return {status='COMPLETE',reason='arena_unsafe_wait'}
            end
            if not OrdinaryAction(bot:GetCurrentActionType()) then return {status='PROTECTED',reason='arena_other_action'} end
            for i=0,bot:NumQueuedActions()-1 do
                if not OrdinaryAction(bot:GetQueuedActionType(i)) then return {status='PROTECTED',reason='arena_other_queue'} end
            end
            -- 只有有效ROAM等待接管时停一次；不通过寻路移动到自身，也不随0.8秒任务续期反复STOP。
            -- 施法/物品确认已由Think保护，已知避险由UpdateArenaValue请求退阵。
            S.LogArenaAction(bot,'arena_wait_enter','stop_expired_order')
            bot:Action_ClearActions(true);Actions.Forget(bot);Actions.NoteIssued(bot,'yasaka_wait_stop')
            s.attack=nil
            s.wait={position=S.Copy(bot:GetLocation())}
        end
        return {status='WAITING',reason='arena_value_grace',deadline=task.deadline}
    end
    return Tasks.ResultAfter(bot,task,before)
end
function Y.End(bot,task,reason)
    if not S.IsHero(bot) then return end
    local s=S.State(bot)
    if s.lease and (not task or s.lease.key==task.key) then s.lease=nil end
    if s.plan and (not task or s.plan.key==task.key) then s.plan=nil end
    if reason=='mode_end' then s.wait=nil end
    -- 释放不直接STOP；旧普通攻击由Think在保护解除且订单仍匹配时收尾，允许同目标正常续租。
end
return Y
