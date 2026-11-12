-- 神奈子共用可见快照与逐英雄状态；不建立购买/库存调度器。
require(GetScriptDirectory()..'/thd2_item_usage')
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka_config')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Prediction=require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local S={}
function S.IsHero(bot)
    return bot~=nil and not bot:IsNull() and bot==GetBot() and bot:GetUnitName()==C.SLOT
        and bot:IsHero() and not bot:IsIllusion()
end
function S.State(bot)
    bot.THD_Yasaka=bot.THD_Yasaka or {nextScan=-90,nextDecision=-90,lastExit=-90,serial=0}
    return bot.THD_Yasaka
end
function S.HP(u) return u:GetHealth()/math.max(1,u:GetMaxHealth()) end
function S.Visible(u) return u~=nil and not u:IsNull() and u:IsAlive() and u:CanBeSeen() end
function S.Friendly(bot,u)
    return S.Visible(u) and u:IsHero() and u:GetTeam()==bot:GetTeam() and not u:IsIllusion()
end
function S.Enemy(bot,u)
    return S.Visible(u) and u:GetTeam()~=bot:GetTeam() and not u:IsInvulnerable()
end
function S.EnemyHero(bot,u) return S.Enemy(bot,u) and u:IsHero() and IsEnemyHeroCandidate(u,bot) end
function S.Attacking(attacker,target)
    return S.Visible(attacker) and S.Visible(target) and attacker:GetAttackTarget()==target
        and not attacker:IsStunned() and not attacker:IsDisarmed()
        and GetUnitToUnitDistance(attacker,target)<=attacker:GetAttackRange()+100
end
function S.Ready(a) return a~=nil and not a:IsNull() and a:GetLevel()>0 and not a:IsHidden() and a:IsFullyCastable() end
function S.Special(a,key,fallback)
    local n=a and a:GetSpecialValueFloat(key) or 0
    return n>0 and n or fallback
end
function S.Range(a) return math.max(0,a:GetCastRange()-20) end
function S.Copy(p) return Vector(p.x,p.y,p.z) end
function S.Distance(a,b) return (a-b):Length2D() end
function S.Toward(a,b,n)
    local d=b-a;local length=d:Length2D()
    return length<1 and S.Copy(a) or a+d/length*math.min(n,length)
end
function S.Item(bot,name)
    for i=0,5 do local a=bot:GetItemInSlot(i);if a and a:GetName()==name then return a end end
end
function S.Arena(bot) return bot:HasModifier(C.ARENA) end
function S.AttackTiming(bot,opening)
    -- 2019参考未给攻速单位；沿用thd_func/大妖精的归一化，R负值直接读取，不能经正值Special兜底。
    local speed=bot:GetAttackSpeed()
    if speed>10 then speed=speed/100 end
    speed=math.max(0.1,speed)
    local after=opening and math.max(0.1,speed+opening:GetSpecialValueFloat('attack_speed_down')/100) or speed
    -- 高攻速不再缩短一次GetAttackPoint；这是保守执行窗口，不是命中时间或DPS承诺。
    local point=math.max(0.05,bot:GetAttackPoint()/math.min(1,after))
    return point,bot:GetSecondsPerAttack()*speed/after
end
function S.AttackWait(bot,windup,period)
    -- 普攻时刻使用GameTime，阵内生命周期使用DotaTime。
    return math.max(0,period-windup-math.max(0,GameTime()-bot:GetLastAttackTime()))
end
function S.AttackMatches(bot)
    local a=S.State(bot).attack
    return a and a.order and bot.THD_LastIssuedAction==a.order
        and bot:GetCurrentActionType()==BOT_ACTION_TYPE_ATTACK and bot:GetAttackTarget()==a.target
end
function S.Log(bot,event,reason,detail)
    print(string.format('[BOT][Yasaka] revision=%s pid=%d time=%.3f profile=%s event=%s reason=%s%s',
        C.REVISION,bot:GetPlayerID(),DotaTime(),C.GetProfile(bot) or 'pending',event,reason or 'none',detail and ' '..detail or ''))
end
function S.LogArenaAction(bot,event,reason,target)
    local s=S.State(bot)
    local intent,last=bot.THD_ActionIntent,bot.THD_LastIssuedAction
    local task=s.lease
    local position=bot:GetLocation()
    local queued={}
    for i=0,bot:NumQueuedActions()-1 do queued[#queued+1]=tostring(bot:GetQueuedActionType(i)) end
    target=target or s.attack and s.attack.target or bot:GetAttackTarget()
    local visible=S.Visible(target)
    local p=visible and target:GetLocation() or nil
    local control=Control.Query(bot)
    local movement=control.valid and control.movement or {remaining=0,unknown=true}
    -- 事件日志保留目标身份和动作事实；最后攻击时刻变化只说明执行，不作命中/额外伤害回执。
    S.Log(bot,event,reason,string.format('mode=%d action=%d queue=%d queued=%s owner=%s task=%s intent=%s move_owner=%s last=%s last_age=%.2f center_dist=%.1f x=%.1f y=%.1f target=%s target_pid=%d target_name=%s tx=%.1f ty=%.1f distance=%.1f range=%.1f last_attack=%.3f issued_at=%.3f protected=%d control=%.2f control_unknown=%d',
        bot:GetActiveMode(),bot:GetCurrentActionType(),bot:NumQueuedActions(),table.concat(queued,','),
        tostring(bot.THD_ExecutionOwner or 'none'),task and task.key or 'none',task and task.intent or 'none',
        intent and intent.owner or 'none',last and last.kind or 'none',last and DotaTime()-last.at or -1,
        s.center and S.Distance(position,s.center) or -1,position.x,position.y,tostring(target or 'none'),
        visible and target:IsHero() and target:GetPlayerID() or -1,visible and target:GetUnitName() or 'unseen',p and p.x or -1,p and p.y or -1,
        visible and GetUnitToUnitDistance(bot,target) or -1,bot:GetAttackRange(),bot:GetLastAttackTime(),
        s.attack and s.attack.at or -1,Actions.Protected(bot) and 1 or 0,movement.remaining,movement.unknown and 1 or 0))
end
function S.ArenaSummary(bot,reason)
    local s=S.State(bot)
    local v=s.arenaStats
    if not v then return end
    S.Log(bot,'arena_summary',reason,string.format('duration=%.2f attack_orders=%d attack_time_changes=%d casts=%d attack_stops=%d displaced=%d aq_at=%.3f aw_at=%.3f ae_at=%.3f effects=external_receipts',
        DotaTime()-s.openAt,v.orders,v.executed,v.casts,v.stops,v.displaced and 1 or 0,v.aqAt or -1,v.awAt or -1,v.aeAt or -1))
    s.arenaStats=nil
end
local function RainEndObservation(bot,rain)
    local last=bot.THD_LastIssuedAction
    -- 只记录结束时本机的观察，不推断引导的中断来源。
    return string.format('seen_phase=%d seen_channel=%d action=%d stunned=%d hexed=%d silenced=%d nightmared=%d last_order=%s last_order_at=%.3f',
        rain.phaseSeen and 1 or 0,rain.observed and 1 or 0,bot:GetCurrentActionType(),
        bot:IsStunned() and 1 or 0,bot:IsHexed() and 1 or 0,bot:IsSilenced() and 1 or 0,bot:IsNightmared() and 1 or 0,
        last and last.kind or 'none',last and last.at or -1)
end
function S.LogRainEnd(bot,rain,reason)
    S.Log(bot,'rain_ended',reason,string.format('self_hp=%.3f mana=%.1f elapsed=%.2f %s',
        S.HP(bot),bot:GetMana(),DotaTime()-rain.startedAt,RainEndObservation(bot,rain)))
end
function S.LogRain(bot,c,v,remain,event,reason)
    local rain=S.State(bot).rain
    if not rain then return end
    -- 仅起读、停读和每秒状态采样；复用局部快照，不为诊断扩大单位扫描。
    local now,rows=DotaTime(),{}
    local radius=S.Special(bot:GetAbilityByName(C.AE),'regen_radius',600)-20
    for _,ally in ipairs(c.allies) do
        if S.Friendly(bot,ally) and GetUnitToUnitDistance(bot,ally)<=radius then
            rows[#rows+1]=string.format('%d:%.3f:%d',ally:GetPlayerID(),S.HP(ally),c.pressure[ally].active and 1 or 0)
        end
    end
    for _,building in ipairs(c.buildings) do
        if c.hammer and S.Visible(building) and GetUnitToUnitDistance(bot,building)<=radius then
            rows[#rows+1]=string.format('%s:%.3f:%d',building:GetUnitName(),S.HP(building),c.pressure[building].active and 1 or 0)
        end
    end
    local detail=string.format('remain=%d injured=%d pressed=%d self_hp=%.3f mana=%.1f elapsed=%.2f done_for=%.2f budget=%.2f covered=%s',
        remain,v.injured,v.pressed and 1 or 0,S.HP(bot),bot:GetMana(),now-rain.startedAt,
        rain.doneSince and now-rain.doneSince or 0,rain.deadline-now,table.concat(rows,','))
    if event=='rain_stop' then detail=detail..' '..RainEndObservation(bot,rain) end
    S.Log(bot,event,reason,detail)
    rain.nextLogAt=now+1
end
local function Motion(c,previous,u,now)
    local point=S.Copy(u:GetLocation())
    local old=previous and previous[u]
    local m={point=point,at=now,anchor=point}
    local target=u:GetAttackTarget()
    -- 旧目标句柄可跨眩晕/离场残留，只有每次采样仍能实际对打才累积持续关系。
    if not S.Visible(target) or u:IsStunned() or u:IsDisarmed()
        or GetUnitToUnitDistance(u,target)>u:GetAttackRange()+100 then target=nil end
    m.attackTarget=target;m.fightSince=now
    if old and now-old.at<=C.SCAN_INTERVAL*3 then
        local dt=now-old.at
        m.velocity=(point-old.point)/math.max(0.01,dt)
        m.speed=m.velocity:Length2D()
        m.fightSince=target~=nil and target==old.attackTarget and old.fightSince or now
        local control=c.controls[u]
        if m.speed<=40 and (not control or control.valid and not control.movement.active)
            and S.Distance(point,old.anchor)<=35 then
            m.anchor=old.anchor;m.stillSince=old.stillSince or old.at
        end
    end
    c.motion[u]=m
end
local function BuildingPressure(bot,c,s,now)
    local previous=s.buildingHealth or {}
    local healthSamples,pressure={},{}
    for _,building in ipairs(c.buildings) do
        local health,maxHealth=building:GetHealth(),building:GetMaxHealth()
        local old=previous[building]
        local lastLoss=nil
        -- 建筑没有Bot受伤记录；仅连续可见采样的净掉血保留3秒，不跨离场/失明推断。
        if old and now>=old.at and now-old.at<=C.SCAN_INTERVAL*3 then
            lastLoss=old.lastLoss
            if maxHealth==old.maxHealth and health<old.health then lastLoss=now end
        end
        healthSamples[building]={at=now,health=health,maxHealth=maxHealth,lastLoss=lastLoss}
        local p={active=lastLoss~=nil and now-lastLoss<=3}
        pressure[building]=p;c.pressure[building]=p
    end
    -- 每份0.2秒快照至多扫一次小兵，所有附近建筑共用可见攻击关系。
    if #c.buildings>0 then
        local creeps=bot:GetNearbyCreeps(1599,true)
        for _,units in ipairs({c.enemies,creeps}) do
            for _,unit in pairs(units) do
                if S.Enemy(bot,unit) and not unit:IsDisarmed() and not unit:IsStunned() then
                    local target=unit:GetAttackTarget()
                    local p=pressure[target]
                    if p and GetUnitToUnitDistance(unit,target)<=unit:GetAttackRange()+150 then p.active=true end
                end
            end
        end
    end
    s.buildingHealth=healthSamples
end
local function RecentLoss(bot,s,now)
    local hp,maxHP=bot:GetHealth(),bot:GetMaxHealth()
    local samples=s.healthSamples or {}
    local previous=samples[#samples]
    if previous and (now<=previous.at or now-previous.at>C.SCAN_INTERVAL*3 or previous.maxHP~=maxHP) then samples={} end
    while samples[1] and now-samples[1].at>1.25 do table.remove(samples,1) end
    local first=samples[1]
    samples[#samples+1]={at=now,hp=hp,maxHP=maxHP}
    s.healthSamples=samples
    if first and now-first.at>=0.55 then return math.max(0,first.hp-hp)/(now-first.at) end
    return 0
end
function S.Context(bot)
    local s,now=S.State(bot),DotaTime()
    if s.context and now<s.nextScan then return s.context end
    s.nextScan=now+C.SCAN_INTERVAL
    local c={at=now,mode=bot:GetActiveMode(),allies={bot},enemies={},buildings={},towers={},pressure={},motion={},controls={},retreat=J.IsRetreating(bot),
        defend=J.IsDefending(bot),profile=C.GetProfile(bot) or 'support',hammer=bot:HasModifier('modifier_item_wanbaochui')}
    for _,u in pairs(bot:GetNearbyHeroes(1500,false,BOT_MODE_NONE)) do
        if u~=bot and S.Friendly(bot,u) then c.allies[#c.allies+1]=u end
    end
    local readSources=#c.allies>1 and (s.objectiveArena~=nil or not S.Arena(bot) and S.Ready(bot:GetAbilityByName(C.R)))
    for _,u in pairs(bot:GetNearbyHeroes(1500,true,BOT_MODE_NONE)) do
        if S.EnemyHero(bot,u) then
            c.enemies[#c.enemies+1]=u;Prediction.Predict(bot,u,0);c.controls[u]=Control.Query(u,readSources)
        end
    end
    for _,u in pairs(bot:GetNearbyTowers(1599,true)) do if S.Visible(u) then c.towers[#c.towers+1]=u end end
    for _,u in pairs(bot:GetNearbyTowers(1200,false)) do if S.Visible(u) then c.buildings[#c.buildings+1]=u end end
    if c.hammer then
        for _,u in pairs(bot:GetNearbyBarracks(1200,false)) do if S.Visible(u) then c.buildings[#c.buildings+1]=u end end
        local ancient=GetAncient(bot:GetTeam())
        if S.Visible(ancient) and GetUnitToUnitDistance(bot,ancient)<=1200 then c.buildings[#c.buildings+1]=ancient end
    end
    for _,ally in ipairs(c.allies) do
        local p={active=ally:WasRecentlyDamagedByAnyHero(2),projectile=false,attackers=0}
        for _,enemy in ipairs(c.enemies) do
            if S.EnemyHero(bot,enemy) then
                local attacking=enemy:GetAttackTarget()==ally and GetUnitToUnitDistance(enemy,ally)<=enemy:GetAttackRange()+150
                    and not enemy:IsDisarmed() and not enemy:IsStunned()
                if attacking then p.attackers=p.attackers+1;p.active=true end
                -- 只在需要识别团战时，从己方接收者查询可见敌人的近期伤害。
                if readSources and (attacking or p.active and ally:WasRecentlyDamagedByHero(enemy,0.8)) then
                    p.sources=p.sources or {};p.sources[enemy]=true
                end
            end
        end
        local incoming=ally:GetIncomingTrackingProjectiles() or {}
        if ally==bot then c.incoming=incoming end
        for _,projectile in pairs(incoming) do
            if S.Visible(projectile.caster) and projectile.caster:GetTeam()~=bot:GetTeam()
                and projectile.location and S.Distance(projectile.location,ally:GetLocation())<400 then
                p.projectile=true;p.active=true
                p.sources=p.sources or {};p.sources[projectile.caster]=true
            end
        end
        c.pressure[ally]=p
    end
    BuildingPressure(bot,c,s,now)
    local p=c.pressure[bot]
    c.lossRate=RecentLoss(bot,s,now)
    c.serious=p.active and (S.HP(bot)<0.30 or p.attackers>=2 and S.HP(bot)<0.55
        or #c.enemies>#c.allies+1 and S.HP(bot)<0.55)
    c.target=bot:GetTarget()
    if not S.EnemyHero(bot,c.target) then c.target=bot:GetAttackTarget() end
    if not S.EnemyHero(bot,c.target) then c.target=nil end
    -- 复用0.2秒局部可见名单；每次替换地图，离场/失明后不保留停步或参战证据。
    for _,u in ipairs(c.allies) do Motion(c,s.motion,u,now) end
    for _,u in ipairs(c.enemies) do Motion(c,s.motion,u,now) end
    s.motion=c.motion
    s.context=c;return c
end
function S.SafePoint(bot,c,point)
    if not IsLocationPassable(point) then return false,'impassable' end
    for _,tower in ipairs(c.towers) do
        if S.Visible(tower) and S.Distance(point,tower:GetLocation())<tower:GetAttackRange()+80 then return false,'tower_range' end
    end
    for _,enemy in ipairs(c.enemies) do
        if S.EnemyHero(bot,enemy) and S.Distance(point,enemy:GetLocation())<350
            and GetUnitToUnitDistance(bot,enemy)>S.Distance(point,enemy:GetLocation())+40 then return false,'enemy_approach' end
    end
    return true,'safe'
end
function S.SpendableMana(bot,emergency)
    local e=bot:GetAbilityByName(C.E)
    -- 读取总回蓝，已含Lunatic增益；普通动作留出一次救援的净魔量。
    local reserve=emergency and 0 or math.max(0,(e and e:GetManaCost() or 100)-bot:GetManaRegen()*2)
    return bot:GetMana()-reserve
end
function S.CanSpend(bot,a,emergency)
    return S.Ready(a) and not bot:IsSilenced() and S.SpendableMana(bot,emergency)>=a:GetManaCost()
end
function S.Cast(bot,a,reason,target,point,isItem)
    if not S.Ready(a) or Actions.Protected(bot) or bot:IsStunned() or bot:IsHexed()
        or bot:IsNightmared() or (isItem and bot:IsMuted() or not isItem and bot:IsSilenced()) then return false end
    if target and (not S.Visible(target) or GetUnitToUnitDistance(bot,target)>S.Range(a)) then return false end
    if point and GetUnitToLocationDistance(bot,point)>S.Range(a) then return false end
    local s,now=S.State(bot),DotaTime()
    local name=a:GetName()
    local keepAttack=name~=C.R and name~=C.AE and name~=C.QUIT and S.AttackMatches(bot)
    if name==C.QUIT then S.LogArenaAction(bot,'arena_exit_action',reason) end
    if name==C.R or name==C.AE then
        -- 仅在决定进入受保护生命周期时清理旧队列；其它施法不清动作。
        bot:Action_ClearActions(false);Actions.Forget(bot)
    end
    if target then bot:Action_UseAbilityOnEntity(a,target)
    elseif point then bot:Action_UseAbilityOnLocation(a,point)
    else bot:Action_UseAbility(a) end
    Actions.NoteIssued(bot,'ability',target,point)
    -- 施法（尤其IGNORE_BACKSWING物品）可能保留旧攻击；仅继承自己的订单，保护解除后再核对。
    if keepAttack then s.attack.order=bot.THD_LastIssuedAction else s.attack=nil end
    s.pending={handle=a,kind=name,untilAt=now+a:GetCastPoint()+C.CAST_MARGIN}
    s.lastCastAt=now
    if s.arenaStats then
        local v=s.arenaStats
        v.casts=v.casts+1
        if name==C.AQ then v.aqAt=now elseif name==C.AW then v.awAt=now elseif name==C.AE then v.aeAt=now end
    end
    if name==C.R then s.openPoint=S.Copy(bot:GetLocation()) end
    if name==C.AE then s.rain={target=target,startedAt=now,deadline=now+a:GetCastPoint()+a:GetChannelTime()+0.5} end
    S.Log(bot,'order',reason);return true
end
function S.CleanseValue(ally)
    if ally:HasModifier('modifier_ability_thdots_ellen04_debuff') then return false end
    local control=Control.Query(ally)
    if not control.valid or control.castLocked then return false end
    for _,kind in ipairs({'stun','hex','root','silence'}) do
        local k=control.kinds[kind]
        if k.active and not k.unknown and k.remaining>0.5 then return true end
    end
    return false
end
function S.RainValue(bot,c,point)
    if not point and c.rainValue then return c.rainValue end
    local a=bot:GetAbilityByName(C.AE)
    local radius=S.Special(a,'regen_radius',600)
    local support=c.profile=='support'
    local single=support and C.SUPPORT_RAIN_SINGLE or C.DAMAGE_RAIN_SINGLE
    local group=support and C.SUPPORT_RAIN_GROUP or C.DAMAGE_RAIN_GROUP
    local v={count=0,injured=0,pressuredAllies=0,pressed=false,start=false,target=nil,beneficiaries={}}
    local best=-1
    for _,ally in ipairs(c.allies) do
        local visible=S.Friendly(bot,ally)
        local distance=visible and (point and (ally==bot and 0 or S.Distance(point,ally:GetLocation()))
            or GetUnitToUnitDistance(bot,ally)) or math.huge
        if distance<=radius-20 then
            local hp,p=S.HP(ally),c.pressure[ally]
            local threatened=p.active
            if not threatened then
                for _,enemy in ipairs(c.enemies) do
                    if S.EnemyHero(bot,enemy) and GetUnitToUnitDistance(enemy,ally)<900 then threatened=true;break end
                end
            end
            local cleanse=S.CleanseValue(ally) and threatened
            if hp<group then v.count=v.count+1 end
            if ally~=bot and hp<group and p.active then v.pressuredAllies=v.pressuredAllies+1 end
            if hp<C.RAIN_DONE_HEALTH then v.injured=v.injured+1;v.beneficiaries[ally]=true end
            v.pressed=v.pressed or p.active
            if hp<single and p.active or cleanse and (support or hp<C.EMERGENCY_HEALTH) then v.start=true end
            local score=(1-hp)*100+(cleanse and 200 or 0)
            -- 治疗仍可覆盖毒层友军，强驱散目标避开驱散会引爆的已知状态。
            if score>best and not ally:HasModifier('modifier_ability_thdots_ellen04_debuff')
                and distance<=S.Range(a) then best=score;v.target=ally end
        end
    end
    for _,building in ipairs(c.buildings) do
        if c.hammer and S.Visible(building)
            and (point and S.Distance(point,building:GetLocation()) or GetUnitToUnitDistance(bot,building))<=radius-20
            and c.pressure[building].active and S.HP(building)<0.85 then
            v.injured=v.injured+1;v.pressed=true;v.beneficiaries[building]=true
            if support then v.start=true end
        end
    end
    v.start=v.target~=nil and (v.start or v.count>=2)
    if not point then c.rainValue=v end
    return v
end
return S
