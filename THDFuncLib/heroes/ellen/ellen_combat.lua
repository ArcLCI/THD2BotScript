-- 爱莲R2.5：中距离优先穿插输出；保持独立D方向、清线节奏与1400-1600远射目标。
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Prediction=require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local PredictionTrace=require(GetScriptDirectory()..'/THDFuncLib/heroes/ellen/ellen_prediction_trace')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Towers=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local Position=require(GetScriptDirectory()..'/THDFuncLib/heroes/ellen/ellen_position')
local VectorCast=require(GetScriptDirectory()..'/THDFuncLib/heroes/ellen/ellen_vector')
local M={}
local Q,W,E,P,R,D='ability_thdots_ellen01','ability_thdots_ellen02','ability_thdots_ellen03',
    'ability_thdots_ellen03_end','ability_thdots_ellen04','void_spirit_aether_remnant'
local R_DEBUFF='modifier_ability_thdots_ellen04_debuff'
local ORB='modifier_ability_thdots_ellen03_orb_controller'
local ORB_OBSERVATION='modifier_ability_thdots_ellen03_bot_observation'
local PUSH='modifier_ability_thdots_ellen03_knockback'
local function Dist(a,b) local x,y=a.x-b.x,a.y-b.y;return math.sqrt(x*x+y*y) end
local function Copy(p) return Vector(p.x,p.y,p.z) end
local function Unit(a,b) local d=Dist(a,b);return d>1 and (b-a)/d or Vector(0,0,0) end
local function HP(u) return u:GetHealth()/math.max(1,u:GetMaxHealth()) end
local function Visible(u) return u~=nil and not u:IsNull() and u:CanBeSeen() and u:IsAlive() end
local function Enemy(bot,u)
    return Visible(u) and u:GetTeam()~=bot:GetTeam() and not u:IsInvulnerable()
end
local function Magic(bot,u) return Enemy(bot,u) and not u:IsMagicImmune() end
local function Ready(a)
    return a~=nil and not a:IsNull() and not a:IsHidden() and a:IsActivated()
        and (a:IsItem() or a:GetLevel()>0) and a:IsFullyCastable()
end
local function Value(a,key,fallback)
    local v=a and a:GetSpecialValueFloat(key) or 0
    return v>0 and v or fallback
end
local function Item(bot,name)
    for slot=0,5 do local a=bot:GetItemInSlot(slot);if a and a:GetName()==name then return a end end
end
local function Remaining(u,name)
    local i=u:GetModifierByName(name)
    return i~=nil and i>=0 and math.max(0,u:GetModifierRemainingDuration(i)) or 0
end
function M.IsHero(bot)
    return bot~=nil and bot==GetBot() and not bot:IsNull() and not bot:IsIllusion()
        and bot:GetUnitName()=='npc_dota_hero_arc_warden' and bot:GetAbilityByName(E)~=nil
end
local function State(bot)
    bot.THD_Ellen=bot.THD_Ellen or {records={},nextScan=-90,nextThink=-90,nextOrb=-90,
        lastCast=-90,lastMove=-90,retryAt=-90}
    return bot.THD_Ellen
end
local function Log(bot,event,detail)
    print(string.format('[BOT][Ellen] revision=R2.5 pid=%d t=%.3f event=%s %s',
        bot:GetPlayerID(),DotaTime(),event,detail or ''))
end
local function Record(s,u)
    if not s.records[u] then s.records[u]={shots={},volley=0,lastArrival=-90,stacks=0,remaining=0} end
    return s.records[u]
end
local function Confirm(bot,s,p,now)
    p.confirmed=true;s.lastCast=now
    if p.kind=='r' then
        for _,hit in ipairs(p.hits or {}) do
            if Enemy(bot,hit.unit) then
                local r=Record(s,hit.unit)
                local arrival=now+hit.travel
                table.insert(r.shots,{arrival=arrival})
                r.volley=r.volley+1;r.lastArrival=math.max(r.lastArrival,arrival)
            end
        end
        if not p.wave then s.target=p.target end
    elseif p.kind=='pulse' then
        -- 这只是预测中心；只有目标实际带击退modifier时才用于后续瞄准。
        s.pushCenter=p.center;s.pushUntil=now+1.15
    end
    if p.kind=='r' or p.kind=='e' or p.kind=='pulse' then
        s.anchor=Copy(bot:GetLocation())
        if p.wave then s.lastWaveCast=now else s.lastHeroCast=now end
    end
    Log(bot,'cast_confirmed','kind='..p.kind..' purpose='..(p.wave and 'wave' or 'combat')
        ..' target='..(Visible(p.target) and p.target:GetUnitName() or 'none')
        ..' distance='..tostring(p.distance or -1)..' aim_quality='..tostring(p.quality or -1)
        ..' spacing='..tostring(p.spacing==true)..' step_distance='..tostring(p.spacingTravel or -1))
end
local function LaneMode(bot)
    local mode=bot:GetActiveMode()
    return mode==BOT_MODE_PUSH_TOWER_TOP or mode==BOT_MODE_PUSH_TOWER_MID or mode==BOT_MODE_PUSH_TOWER_BOT
        or mode==BOT_MODE_DEFEND_TOWER_TOP or mode==BOT_MODE_DEFEND_TOWER_MID or mode==BOT_MODE_DEFEND_TOWER_BOT
        or mode==BOT_MODE_FARM or mode==BOT_MODE_LANING
end
local function LaneContext(bot,s)
    if LaneMode(bot) then return true end
    local task=Tasks.Active(bot,'evasive_maneuvers')
    return bot:GetActiveMode()==BOT_MODE_EVASIVE_MANEUVERS and task and task.kind=='ellen'
        and DotaTime()<math.max(s.waveUntil or -90,(s.lastWaveCast or -90)+3.5)
end
local function ObserveWave(bot,s,now)
    if LaneMode(bot) then s.waveUntil=now+2.4 end
    if now<(s.nextWave or -90) then return end
    s.nextWave=now+0.35;s.waveCreeps={}
    local e=bot:GetAbilityByName(E)
    if not LaneContext(bot,s) or not e or e:GetLevel()<2 then return end
    -- 2019附近小兵接口限制1600；远程清线只在需要时扫描可见兵表，并限到16个近端目标。
    for _,u in pairs(GetUnitList(UNIT_LIST_ENEMY_CREEPS)) do
        if Enemy(bot,u) and Dist(bot:GetLocation(),u:GetLocation())<=2250 then
            local name=u:GetUnitName()
            if string.find(name,'npc_dota_creep_',1,true)==1 or name=='npc_dota_badguys_siege'
                or name=='npc_dota_goodguys_siege' then table.insert(s.waveCreeps,u) end
        end
    end
    table.sort(s.waveCreeps,function(a,b) return Dist(bot:GetLocation(),a:GetLocation())<Dist(bot:GetLocation(),b:GetLocation()) end)
    while #s.waveCreeps>16 do table.remove(s.waveCreeps) end
end
function M.Observe(bot)
    if not M.IsHero(bot) then return end
    if bot.THD_EllenTrace then PredictionTrace.Observe(bot) end
    if not bot:IsAlive() then bot.THD_Ellen=nil;return end
    local s,now=State(bot),DotaTime()
    local p=s.pending
    if p then
        local a=p.handle
        local active=a and not a:IsNull() and (a:IsInAbilityPhase() or a:IsChanneling())
        if not p.confirmed and a and not a:IsNull() and
            (a:GetCooldownTimeRemaining()>p.cooldown+0.05 or (p.kind=='e' and bot:HasModifier(ORB))
            or (p.toggle~=nil and a:GetToggleState()~=p.toggle)) then
            Confirm(bot,s,p,now)
        end
        if not active and now>p.untilAt then
            if not p.confirmed then Log(bot,'cast_unconfirmed','kind='..p.kind) end
            if p.spacing then
                -- 从完整前摇/启动保护结束后计算移动间隔，不把施法耗时冒充后撤。
                p.spacingOrigin=Copy(bot:GetLocation())
                p.spacingReadyAt=now+(p.wave and 0.30 or 0.20)
                if s.position and s.position==p.spacingTask then s.position.progressAt=now end
            end
            s.pending=nil
        end
    end
    if now>=s.nextScan then
        s.nextScan=now+0.16
        -- 封装对>1600的查询使用可见英雄列表；不读取游戏侧单位或隐藏敌人。
        s.enemies=J.GetNearbyHeroes(bot,3250,true,BOT_MODE_NONE)
        s.allies=J.GetNearbyHeroes(bot,2200,false,BOT_MODE_NONE)
        s.creeps=bot:GetNearbyLaneCreeps(1200,true)
        s.towers=Towers.Observe(bot,'ellen').towers
        s.zones=Zones.Get(bot)
        for _,u in ipairs(s.enemies) do
            if Magic(bot,u) and u:HasModifier(R_DEBUFF) and not s.records[u] then
                local r=Record(s,u);r.lastArrival=now
            end
        end
        for u,r in pairs(s.records) do
            if not Enemy(bot,u) or now>r.lastArrival+6 then s.records[u]=nil
            else
                local index=u:GetModifierByName(R_DEBUFF)
                local readable=type(u.GetModifierSourceAbility)=='function'
                local source=readable and index and index>=0 and u:GetModifierSourceAbility(index) or nil
                if s.rSourceApi~=readable then
                    s.rSourceApi=readable
                    Log(bot,'r_source','getter='..tostring(readable)..' unknown_source=estimated_volley')
                end
                r.stacks,r.remaining=0,0
                -- 当前7.38实机可能没有来源getter；未知来源不冒充自己的层数，也不中断整个决策。
                if index and index>=0 and source==bot:GetAbilityByName(R) then
                    r.stacks=math.max(0,u:GetModifierStackCount(index))
                    r.remaining=math.max(0,u:GetModifierRemainingDuration(index))
                    if r.stacks>0 then r.observed=true end
                end
                if readable and r.observed and r.stacks==0 and now>r.lastArrival+0.35 then
                    r.volley=0;r.observed=false;r.waiting=false
                end
                for i=#r.shots,1,-1 do if r.shots[i].arrival+0.18<now then table.remove(r.shots,i) end end
                -- 已等完最后预计到达+爆发窗口，重新开始估算轮次，不能永久停留在六发以上。
                if not r.observed and r.volley>=6 and now>=r.lastArrival+5.3 then
                    Log(bot,'r_cycle_reset','reason=estimated_window_elapsed target='..u:GetUnitName()
                        ..' previous_casts='..r.volley)
                    r.volley=0;r.waiting=false;r.waitReason=nil
                end
            end
        end
    end
    if bot:HasModifier(ORB) then
        s.orb=s.orb or {started=now,wave=s.orbWave==true}
        if now>=s.nextOrb then
            s.nextOrb=now+0.08
            local orb=s.orb
            local index=bot:GetModifierByName(ORB_OBSERVATION)
            local markerLocation,markerAt
            if index and index>=0 then
                local life=bot:GetModifierRemainingDuration(index)
                local encoded=bot:GetModifierStackCount(index)
                if life>0.06 and life<=0.31 and encoded>=0 and encoded<16777216 then
                    markerLocation=Vector(math.floor(encoded/4096)*8-16380,(encoded%4096)*8-16380,bot:GetLocation().z)
                    markerAt=now-(0.30-life)
                end
            end
            local projectile=orb.handle and GetLinearProjectileByHandle(orb.handle) or nil
            if not projectile then
                for _,v in pairs(GetLinearProjectiles()) do
                    if v.caster==bot and v.ability==bot:GetAbilityByName(E) then projectile=v;orb.handle=v.handle;break end
                end
            end
            if projectile and projectile.caster==bot and projectile.ability==bot:GetAbilityByName(E)
                and projectile.location and projectile.velocity then
                orb.location=Copy(projectile.location);orb.velocity=projectile.velocity;orb.seenAt=now
                orb.source='projectile'
                if markerLocation and Dist(markerLocation,orb.location)>220 then
                    -- 两路明显冲突时本次不脉冲，下个样本再核对，不猜测命中位置。
                    orb.seenAt=-90
                end
            elseif markerLocation then
                local previous=orb.markerLocation
                if previous and markerAt>(orb.markerAt or -90)+0.025 and Dist(previous,markerLocation)>12 then
                    orb.velocity=Unit(previous,markerLocation)*Value(bot:GetAbilityByName(E),'orb_speed',650)
                elseif not orb.velocity and s.orbDirection then
                    orb.velocity=s.orbDirection*Value(bot:GetAbilityByName(E),'orb_speed',650)
                end
                orb.location=markerLocation;orb.seenAt=markerAt;orb.source='self_marker'
            end
            if markerLocation then orb.markerLocation=markerLocation;orb.markerAt=markerAt end
            if orb.source and orb.source~=s.lastOrbSource then
                s.lastOrbSource=orb.source;Log(bot,'orb_source','source='..orb.source)
            end
        end
    else s.orb=nil;s.lastOrbSource=nil end
    ObserveWave(bot,s,now)
end
function M.Protected(bot) return M.IsHero(bot) and Actions.EllenProtected(bot) end
local function Predict(s,u,delay)
    local pos=u:GetLocation()
    if s.pushCenter and DotaTime()<(s.pushUntil or -90) and u:HasModifier(PUSH) then
        return pos+Unit(s.pushCenter,pos)*375*math.min(delay,Remaining(u,PUSH)),{model='pulse_motion'}
    end
    -- 复用可见运动历史；控制布尔值不等于整个弹道飞行期都静止。
    local p=Prediction.Predict(GetBot(),u,delay)
    return p and p.point or u:GetExtrapolatedLocation(delay),p
end
local function CanSpend(bot,a,urgent)
    if not Ready(a) or bot:IsStunned() or bot:IsHexed() then return false end
    if a:IsItem() then return not bot:IsMuted() end
    if bot:IsSilenced() then return false end
    if urgent then return true end
    local reserve=0
    for _,name in ipairs({W,R}) do
        local b=bot:GetAbilityByName(name)
        if b and b~=a and b:GetLevel()>0 then reserve=reserve+b:GetManaCost() end
    end
    if a:GetName()==E then
        local pulse=bot:GetAbilityByName(P)
        reserve=reserve+2*(pulse and pulse:GetManaCost() or 35)
    end
    return bot:GetMana()>=a:GetManaCost()+reserve
end
local function Incoming(bot,damage,u)
    -- 忽略自身法强，给击杀/停止刷新留出余量；不把Q未确认的额外弹道算入。
    return u:GetActualIncomingDamage(damage,DAMAGE_TYPE_MAGICAL)
end
local function WaitR(bot,s,u)
    local r=s.records[u]
    if not r then return false end
    local a=bot:GetAbilityByName(R)
    local direct=Incoming(bot,Value(a,'hit_damage',80),u)
    if direct>=u:GetHealth()+20 then return false end
    local reason
    if r.stacks>0 then
        local talent=bot:GetAbilityByName('special_bonus_unique_ellen_3')
        local multiplier=2+(talent and talent:GetLevel()>0 and Value(talent,'value',0.2) or 0)
        local delayed=Incoming(bot,Value(a,'stack_damage',85)*multiplier^(r.stacks-1),u)
        if r.stacks>=6 or delayed>=u:GetHealth()*1.15+50 then r.waiting=true end
        if r.waiting then reason='observed_detonation'
        elseif r.stacks+#r.shots>=6 then reason='pending_arrivals' end
    end
    -- 无可读命中证据时最多六次已确认施法，等待最后预计到达+5秒；计数不是命中层数。
    if not reason and not r.observed and r.volley>=6 and DotaTime()<r.lastArrival+5.3 then reason='estimated_volley' end
    if reason and reason~=r.waitReason then
        Log(bot,'r_wait',string.format('reason=%s target=%s observed_stacks=%d pending=%d confirmed_casts=%d',
            reason,u:GetUnitName(),r.stacks,#r.shots,r.volley))
    end
    r.waitReason=reason
    return reason~=nil
end
local function Projection(origin,direction,pos)
    local offset=pos-origin
    local along=offset.x*direction.x+offset.y*direction.y
    return along,Dist(origin+direction*along,pos)
end
local function Aim(bot,s,a,u,length,speed,radius,wave)
    local origin=bot:GetLocation()
    local delay=a:GetCastPoint()+Dist(origin,u:GetLocation())/speed
    local function Forecast(time)
        if wave then return u:GetExtrapolatedLocation(time),nil end
        return Predict(s,u,time)
    end
    local pos=Forecast(delay)
    delay=a:GetCastPoint()+Dist(origin,pos)/speed
    local forecast
    pos,forecast=Forecast(delay)
    local distance=Dist(origin,pos)
    if distance<30 or distance>length-35 then return nil end
    local stable=u:GetMovementDirectionStability()
    local control=not wave and Control.Query(u).movement or nil
    local fixed=control and control.active and not control.unknown and control.remaining>=delay
    local movement=Dist(u:GetLocation(),u:GetExtrapolatedLocation(0.3))
    local direction=Unit(origin,pos)
    -- 质量是几何启发值而非命中概率。越远/越慢的球要求更稳定的移动，不为低质量射线走近。
    local quality=1
    if not fixed and movement>18 and distance>1000 then
        local required=a:GetName()==E and 0.72 or 0.62
        if distance>1800 then required=required+0.10 end
        if distance>2400 then required=required+0.08 end
        if stable<required then return nil end
        local error=(1-stable)*u:GetCurrentMovementSpeed()*delay*0.55
        if forecast and forecast.native then
            local _,side=Projection(pos,direction,forecast.native)
            error=error+side
        end
        quality=math.max(0,1-error/math.max(1,radius-30))
        if quality<0.5 then return nil end
    end
    local hits={}
    local primary=wave==true
    for _,enemy in ipairs(s.enemies or {}) do
        if Magic(bot,enemy) then
            local travel=Dist(origin,enemy:GetLocation())/speed
            local predicted=Predict(s,enemy,a:GetCastPoint()+travel)
            travel=Dist(origin,predicted)/speed
            predicted=Predict(s,enemy,a:GetCastPoint()+travel)
            local along,side=Projection(origin,direction,predicted)
            if along>0 and along<length and side<radius-30 then
                if a:GetName()==R and WaitR(bot,s,enemy) then return nil end
                table.insert(hits,{unit=enemy,travel=along/speed})
                if enemy==u then primary=true end
            end
        end
    end
    if not primary then return nil end
    -- 下单点仅表达方向，避免射程加成/预测点触发自动接近；弹道长度独立核对。
    local orderRange=math.min(length-20,math.max(0,a:GetCastRange()-25))
    if orderRange<30 then return nil end
    return {ability=a,location=origin+direction*math.min(700,orderRange),target=u,
        hits=hits,arrival=delay,kind=a:GetName()==R and 'r' or 'e',wave=wave,
        direction=direction,distance=distance,quality=quality,forecast=forecast}
end
local function Better(best,c)
    if not c then return best end
    if not best then return c end
    if (c.emergency==true)~=(best.emergency==true) then return c.emergency and c or best end
    return c.score>best.score and c or best
end
local function Pulse(bot,s,critical)
    local a,orb=bot:GetAbilityByName(P),s.orb
    if not CanSpend(bot,a,true) or not orb or not orb.velocity or not orb.seenAt or DotaTime()-orb.seenAt>0.20 then return nil end
    if Remaining(bot,ORB)<=a:GetCastPoint()+0.05 then return nil end
    local delay=a:GetCastPoint()+0.04
    local center=orb.location+orb.velocity*(DotaTime()-orb.seenAt+delay)
    local score,hits,deadline,saving=0,0,math.huge,false
    local witness,forecast
    for _,u in ipairs(s.enemies or {}) do
        if Magic(bot,u) then
            local pos,p=Predict(s,u,delay)
            local d=Dist(center,pos)
            if d<Value(a,'radius',375)-25 then
                local after=pos+Unit(center,pos)*Value(a,'knockback_distance',375)
                local close=Dist(bot:GetLocation(),pos)<950
                local away=Dist(bot:GetLocation(),after)-Dist(bot:GetLocation(),pos)
                local lethal=Incoming(bot,Value(a,'damage',80),u)>u:GetHealth()+20
                local benefit=45
                if close and away>80 then benefit=benefit+80 end
                if not close and away>220 then benefit=benefit-25 end
                if u:IsStunned() or u:IsRooted() then benefit=benefit-20 end
                if u:IsChanneling() then benefit=benefit+100 end
                if lethal then benefit=benefit+130 end
                -- 避免把目标推离已在途R射线；紧急驱离/击杀仍可优先。
                local r=s.records[u]
                if r and #r.shots>0 and not close then benefit=benefit-30 end
                if not critical or close or lethal then
                    -- 无目标的脉冲只旁观一个确实计入评分的英雄，不把它设成施法目标。
                    if not witness then witness,forecast=u,p end
                    score=score+benefit;hits=hits+1
                    if (close and away>80) or lethal or u:IsChanneling() then saving=true end
                    deadline=math.min(deadline,(Value(a,'radius',375)-d)/650)
                end
            end
        end
    end
    if hits==0 or score<=0 then return nil end
    return {ability=a,kind='pulse',center=center,score=(saving and 600 or 220)+math.min(150,score),
        deadline=deadline,emergency=saving,traceUnit=witness,forecast=forecast}
end
local function Threat(bot,s)
    return Position.Evaluate(bot,s)
end
local function SafePoint(bot,s,point,jump)
    return Position.SafePoint(bot,s,point,jump)
end
local function RetreatPoint(bot,s,threat,length,jump)
    return Position.RetreatPoint(bot,s,threat,length,jump)
end
local function DefensiveItem(bot,s,t)
    if bot:IsMuted() then return nil end
    local lamp=Remaining(bot,'modifier_item_tsundere_invulnerable')
    local shield=Remaining(bot,'modifier_item_trinity_active_shield')
    local dragon=Remaining(bot,'modifier_item_dragon_star_buff')
    local pressured=t.incoming or t.focused>0 or (t.distance<1100 and (t.hurt or t.count>=2))
    local a=Item(bot,'item_tsundere')
    if CanSpend(bot,a,true) and lamp<=0 and pressured and (HP(bot)<0.48 or (HP(bot)<0.7 and t.count>=2)) then
        return {ability=a,kind='lamp',score=1000,emergency=true}
    end
    a=Item(bot,'item_dragon_star')
    if CanSpend(bot,a,true) and lamp<=0.25 and dragon<=0 and shield<=0.3
        and (bot:IsSilenced() or bot:IsRooted() or (t.incoming and t.distance<1800)) then
        return {ability=a,kind='dragon',score=950,emergency=true}
    end
    -- 冰精跳跃装置是随机方向的无目标技能，不用它假装完成定向撤离。
    a=Item(bot,'item_nb9ball') or Item(bot,'item_wanmeitiaoyuezhuangzhi')
    if CanSpend(bot,a,true) and not bot:IsRooted() and t.reposition
        and (t.distance<1200 or t.projected<1000 or t.critical) then
        -- 跳跃Lua的服务端GetCastRange可能为99999；取真实基础距离，不向前追击。
        local range=a:GetName()=='item_nb9ball' and Value(a,'AbilityCastRange',999) or Value(a,'distance',499)
        local point=RetreatPoint(bot,s,t,math.min(range-30,950),true)
        if point then return {ability=a,location=point,kind='jump',score=900,emergency=true} end
    end
    a=Item(bot,'item_trinity')
    if CanSpend(bot,a,true) and lamp<=0 and dragon<=0.3 and shield<=0 and pressured then
        return {ability=a,kind='shield',score=850,emergency=true}
    end
    a=Item(bot,'item_horse_king')
    if CanSpend(bot,a,true) then
        local wanted=t.reposition and (t.hurt or t.critical) and bot:GetMana()/bot:GetMaxMana()>0.5
        if a:GetToggleState()~=wanted then
            return {ability=a,kind='comet_toggle',toggle=a:GetToggleState(),score=wanted and 800 or 405,emergency=wanted}
        end
    end
    a=Item(bot,'item_horse_red')
    if CanSpend(bot,a,true) and HP(bot)<0.8 and t.distance>1300 and not bot:WasRecentlyDamagedByAnyHero(3)
        and not bot:HasModifier('modifier_item_horse_red_active') then
        return {ability=a,kind='broom_heal',score=60}
    end
end
local function CombatCandidate(bot,s,t)
    local best=DefensiveItem(bot,s,t)
    if bot:IsSilenced() then return best end
    local pulse=Pulse(bot,s,t.critical)
    best=Better(best,pulse)
    local w=bot:GetAbilityByName(W)
    if CanSpend(bot,w,true) and t.unit and Magic(bot,t.unit) then
        local predicted,forecast=Predict(s,t.unit,0.5)
        local approaching=Dist(bot:GetLocation(),predicted)<t.distance-40
        -- 光粒固定在四个方向；按实际420环及185触发半径提前留障。
        local radius=Value(w,'cogs_radius',420)
        local trigger=Value(w,'trigger_distance',185)
        local origin=bot:GetLocation()
        local covered=false
        for _,offset in ipairs({Vector(radius,0,0),Vector(-radius,0,0),Vector(0,radius,0),Vector(0,-radius,0)}) do
            if Dist(origin+offset,predicted)<trigger+70 then covered=true end
        end
        if covered and (approaching or t.hurt or t.critical) then
            best=Better(best,{ability=w,kind='w',score=700,emergency=true,traceUnit=t.unit,forecast=forecast})
        end
    end
    local r,e=bot:GetAbilityByName(R),bot:GetAbilityByName(E)
    local d=bot:GetAbilityByName(D)
    local vectorPlans=0
    for _,u in ipairs(s.enemies or {}) do
        if Magic(bot,u) then
            local lethal=r and Incoming(bot,Value(r,'hit_damage',80),u)>u:GetHealth()+20
            if CanSpend(bot,r,lethal) and not WaitR(bot,s,u) and (not t.critical or lethal) then
                local c=Aim(bot,s,r,u,Value(r,'cast_range',1800),Value(r,'speed',1200),Value(r,'radius',225))
                if c then
                    local record=s.records[u]
                    local urgency=record and record.remaining-c.arrival or math.huge
                    c.emergency=lethal
                    c.score=lethal and 780 or 125+#c.hits*12+(s.target==u and 18 or 0)+c.quality*20
                    if not lethal and record and record.stacks>0 and urgency>0 and urgency<2.4 then
                        c.score=275
                        if pulse then c.score=pulse.score+(pulse.deadline<=urgency and -1 or 1) end
                    end
                    best=Better(best,c)
                end
            end
            if CanSpend(bot,e,u:IsChanneling()) and not s.orb and not t.critical then
                local c=Aim(bot,s,e,u,Value(e,'max_distance',2200),Value(e,'orb_speed',650),Value(e,'radius',275))
                if c then
                    c.score=165+#c.hits*12
                    -- 慢球不能保证打断即将结束的引导；仅把足够近的可见引导列为急件。
                    if u:IsChanneling() and c.arrival<0.6 then c.score=760;c.emergency=true end
                    best=Better(best,c)
                end
            end
            local q=bot:GetAbilityByName(Q)
            if CanSpend(bot,q,t.critical) then
                local pos,forecast=Predict(s,u,q:GetCastPoint()+Value(q,'activation_delay',1))
                if Dist(bot:GetLocation(),pos)<q:GetCastRange()-25 then
                    local creepNear=false
                    for _,creep in ipairs(s.creeps or {}) do
                        if Visible(creep) and Dist(pos,creep:GetLocation())<Value(q,'radius',275) then creepNear=true;break end
                    end
                    if not creepNear or t.critical then
                        best=Better(best,{ability=q,location=pos,kind='q',score=t.critical and 230 or 90,target=u,forecast=forecast})
                    end
                end
            end
            if vectorPlans<6 and CanSpend(bot,d,true) and (t.urgent or u:IsChanneling() or (t.distance<750 and t.hurt)) then
                vectorPlans=vectorPlans+1
                best=Better(best,VectorCast.Plan(bot,d,u,s,t,Predict))
            end
        end
    end
    return best
end
local function Issue(bot,s,c)
    if not c or M.Protected(bot) or Actions.Protected(bot) or not CanSpend(bot,c.ability,true) then return false end
    local now,a=DotaTime(),c.ability
    if now<s.nextThink then return false end
    if c.target and not Magic(bot,c.target) then return false end
    if c.location and Dist(bot:GetLocation(),c.location)>a:GetCastRange()-10 then return false end
    s.nextThink=now+0.12
    c.handle=a;c.cooldown=a:GetCooldownTimeRemaining();c.untilAt=now+math.max(0.22,a:GetCastPoint()+0.18)
    if c.spacing then
        c.spacingTravel=s.spacingShot and Dist(bot:GetLocation(),s.spacingShot.spacingOrigin) or -1
        c.spacingOrigin=Copy(bot:GetLocation());c.spacingTask=s.position
        s.spacingShot=c
    end
    s.pending=c
    s.plan=nil
    if c.kind=='e' then s.orbDirection=Unit(bot:GetLocation(),c.location);s.orbWave=c.wave==true end
    Actions.Protect(bot,a,c.untilAt-now)
    if c.kind=='d' then
        -- 保留真实落点供射程/动作记账；仅传给地图桥接的这一笔订单编码方向。
        local payload,step=VectorCast.Encode(c.location,c.direction)
        bot:Action_UseAbilityOnLocation(a,payload)
        Log(bot,'vector_request',string.format('protocol=1 point=%.0f,%.0f angle_step=%d direction=%.3f,%.3f orientation=%s arrival=%.2f quality=%.2f',
            c.location.x,c.location.y,step,c.direction.x,c.direction.y,c.orientation,c.arrival,c.quality))
    elseif c.location then bot:Action_UseAbilityOnLocation(a,c.location) else bot:Action_UseAbility(a) end
    Actions.NoteIssued(bot,'ellen_'..c.kind,c.target,c.location)
    -- 仅在原动作返回后登记被采用的英雄预测快照，采样结果不回流到选点。
    if not c.wave and (c.traceUnit or c.target) then
        PredictionTrace.Issued(bot,c)
    end
    return true
end
local function WaveShot(bot,s,a)
    if not CanSpend(bot,a,false) then return nil end
    local e=a:GetName()==E
    if e and s.orb then return nil end
    local length=Value(a,e and 'max_distance' or 'cast_range',e and 2200 or 1800)
    local speed=Value(a,e and 'orb_speed' or 'speed',e and 650 or 1200)
    local radius=Value(a,'radius',e and 275 or 225)
    local best
    -- 只取六条近端射线，线内计数最多16兵；不为每个兵建立独立预测历史。
    for i,u in ipairs(s.waveCreeps or {}) do
        if i>6 then break end
        if Magic(bot,u) then
            local c=Aim(bot,s,a,u,length,speed,radius,true)
            if c then
                local count=0
                for _,other in ipairs(s.waveCreeps) do
                    if Magic(bot,other) then
                        local delay=a:GetCastPoint()+Dist(bot:GetLocation(),other:GetLocation())/speed
                        local along,side=Projection(bot:GetLocation(),c.direction,other:GetExtrapolatedLocation(delay))
                        if along>0 and along<length-30 and side<radius-30 then count=count+1 end
                    end
                end
                if count>=3 then c.score=(e and 170 or 130)+count*10;best=Better(best,c) end
            end
        end
    end
    return best
end
local function WavePulse(bot,s)
    local a,orb=bot:GetAbilityByName(P),s.orb
    if not orb or not orb.wave or not orb.velocity or not orb.seenAt or DotaTime()-orb.seenAt>0.20
        or not CanSpend(bot,a,false) or Remaining(bot,ORB)<=a:GetCastPoint()+0.05 then return nil end
    local delay=a:GetCastPoint()+0.04
    local center=orb.location+orb.velocity*(DotaTime()-orb.seenAt+delay)
    local count=0
    for _,u in ipairs(s.waveCreeps or {}) do
        if Magic(bot,u) and Dist(center,u:GetExtrapolatedLocation(delay))<Value(a,'radius',375)-25 then count=count+1 end
    end
    if count>=2 then return {ability=a,kind='pulse',center=center,score=230+count*10,wave=true} end
end
local function Farming(bot,s,t)
    if not LaneContext(bot,s) or t.critical or t.hurt or t.incoming or t.distance<2100
        or bot:GetMana()/math.max(1,bot:GetMaxMana())<0.55 then return nil end
    local best=WavePulse(bot,s)
    best=Better(best,WaveShot(bot,s,bot:GetAbilityByName(E)))
    best=Better(best,WaveShot(bot,s,bot:GetAbilityByName(R)))
    if best then return best end
    local q=bot:GetAbilityByName(Q)
    if not CanSpend(bot,q,false) then return nil end
    local creeps=bot:GetNearbyLaneCreeps(math.min(1500,q:GetCastRange()),true)
    for _,u in ipairs(creeps) do
        if Enemy(bot,u) then
            local pos=u:GetExtrapolatedLocation(q:GetCastPoint()+1)
            local count=0
            for _,other in ipairs(creeps) do if Enemy(bot,other) and Dist(pos,other:GetLocation())<240 then count=count+1 end end
            if count>=3 and Dist(bot:GetLocation(),pos)<q:GetCastRange()-25 then
                return {ability=q,location=pos,kind='farm_q',wave=true,score=80}
            end
        end
    end
end
local function Ranged(c) return c and (c.kind=='r' or c.kind=='e' or c.kind=='pulse') end
local function SpacingStepDone(bot,s,now)
    local shot=s.spacingShot
    return not shot or (shot.spacingReadyAt and now>=shot.spacingReadyAt
        and Dist(bot:GetLocation(),shot.spacingOrigin)>=(shot.wave and 100 or 60))
end
local function PositionTask(bot,s,kind,target,point)
    local now=DotaTime()
    local p=s.position
    if p and (p.kind~=kind or p.target~=target or (p.target and not Visible(p.target))) then p=nil;s.position=nil end
    if p then
        local distance=Dist(bot:GetLocation(),p.location)
        if distance<p.best-25 then p.best=distance;p.progressAt=now end
        if now>p.expires or now-p.progressAt>0.9 then
            s.position=nil;s.retryAt=now+0.5;return nil
        end
        if distance<65 then s.position=nil
        elseif SafePoint(bot,s,p.location,false) then return p
        else s.position=nil end
    end
    if now<s.retryAt or not point then return nil end
    s.position={kind=kind,target=target,location=point,expires=now+1.6,progressAt=now,
        best=Dist(bot:GetLocation(),point)}
    return s.position
end
local function NoteDecision(bot,s,plan,now)
    local t=plan.threat
    if now>=(s.nextDecisionLog or -90) and (plan.desire>0 or t.unit or t.nativeRetreat) then
        s.nextDecisionLog=now+1
        Log(bot,'decision',string.format('reason=%s distance=%.0f projected=%.0f near=%d mid=%d far=%d front=%d ideal=%d move=%s kind=%s offered=%s blocked=%s',
            plan.reason,t.unit and t.distance or -1,t.projected<math.huge and t.projected or -1,
            t.near,t.mid,t.far,t.front,t.ideal,tostring(plan.position~=nil),
            plan.candidate and plan.candidate.kind or 'none',plan.offered,plan.blocked or 'none'))
    end
end
local function Decision(bot,s)
    local now=DotaTime()
    if s.plan and now<s.plan.untilAt then return s.plan end
    local t=Threat(bot,s)
    local c=CombatCandidate(bot,s,t)
    if not c then c=Farming(bot,s,t) end
    local plan={threat=t,candidate=c,desire=0,untilAt=now+0.10,reason=t.reason,offered=c and c.kind or 'none'}
    s.plan=plan
    -- 原生严重撤退仍拥有移动；英雄入口仅提交明确自保，不用固定分数压住撤退。
    if t.nativeRetreat then
        s.position=nil
        if c and not c.emergency then plan.candidate=nil;plan.blocked='native_retreat' end
        plan.reason='native_retreat';NoteDecision(bot,s,plan,now)
        return plan
    end
    local kind,target,point
    if t.reposition and not bot:IsRooted() then
        kind,target='hero',t.unit
        point=RetreatPoint(bot,s,t,math.min(400,math.max(180,t.ideal-t.distance)),false)
    elseif t.ranged and c and c.wave and Ranged(c) and not bot:IsRooted() then
        target=s.waveCreeps and s.waveCreeps[1]
        if Enemy(bot,target) then point=Position.WavePoint(bot,s,target);kind='wave' end
    end
    if kind and point then
        local p=PositionTask(bot,s,kind,target,point)
        if p then
            plan.position=p;plan.desire=0.98;plan.reason=kind=='wave' and 'wave_spacing' or t.reason
        end
    else s.position=nil end
    -- 清线后撤同样保留穿插节奏；不能因没有英雄后撤标记而每帧重置移动间隔。
    if not t.reposition and kind~='wave' then
        local shot=s.spacingShot
        local waveTarget=(shot and shot.wave and shot.spacingTask and shot.spacingTask.target) or nil
        if not Enemy(bot,waveTarget) or Dist(bot:GetLocation(),waveTarget:GetLocation())>=1400 then s.spacingShot=nil end
    end
    if c and not c.emergency and (plan.position or (t.reposition and not bot:IsRooted())) then
        -- 中距离优先可靠远射；两发间前摇结束后短移60码，清线仍保留100码节奏。
        local stepDone=SpacingStepDone(bot,s,now)
        local weaveKind=kind=='hero' and not c.wave
        if kind=='wave' and c.wave then
            weaveKind=true
            -- 只在已离兵线至少1000时短停；近兵仍先移动，1400-1600目标带不变。
            for _,creep in ipairs(s.waveCreeps or {}) do
                if Enemy(bot,creep) and Dist(bot:GetLocation(),creep:GetLocation())<1000 then weaveKind=false;break end
            end
        end
        if plan.position and weaveKind and Ranged(c) and stepDone and Position.CanWeave(bot,s,t,c.ability,c.wave==true) then
            c.spacing=true;plan.reason=kind=='wave' and 'wave_spacing_cast' or 'spacing_cast'
        else
            plan.candidate=nil
            plan.blocked=not plan.position and 'no_safe_task' or not Ranged(c) and 'non_ranged'
                or not weaveKind and 'weave_context' or not stepDone and 'movement_step' or 'weave_safety'
            if plan.position and not t.urgent and not stepDone then
                plan.reason='spacing_step'
            end
        end
    end
    c=plan.candidate
    if not plan.position then
        if t.critical and c and not c.emergency then plan.candidate=nil;c=nil;plan.blocked='critical' end
        if c and (c.emergency or Ranged(c)) then
            plan.desire=c.emergency and 0.98 or 0.97
        elseif not t.reposition and not bot:IsRooted() and not bot:IsSilenced() then
            local r=bot:GetAbilityByName(R)
            local cooldown=r and r:GetCooldownTimeRemaining() or 99
            local canWait=r and r:GetLevel()>0 and bot:GetMana()>=r:GetManaCost()+80 and cooldown>0 and cooldown<1.8
            local heroWait=canWait and t.unit and now-(s.lastHeroCast or -90)<2.2 and not WaitR(bot,s,t.unit)
                and Magic(bot,t.unit) and Aim(bot,s,r,t.unit,Value(r,'cast_range',1800),Value(r,'speed',1200),Value(r,'radius',225))
            local waveWait=canWait and LaneContext(bot,s) and t.distance>=2100 and not t.hurt and not t.incoming
                and now-(s.lastWaveCast or -90)<2.2 and #(s.waveCreeps or {})>=3
            if heroWait or waveWait then
                local anchor=s.anchor
                if not anchor or Dist(bot:GetLocation(),anchor)>100 then anchor=Copy(bot:GetLocation()) end
                if SafePoint(bot,s,anchor,false) then
                    plan.hold=anchor;plan.desire=0.97;plan.reason='short_cast_gap'
                end
            end
        end
    end
    NoteDecision(bot,s,plan,now)
    return plan
end
function M.Run(bot)
    if not M.IsHero(bot) then return false end
    M.Observe(bot)
    if not bot:IsAlive() then return false end
    if M.Protected(bot) or Actions.Protected(bot) then return true end
    local task=Tasks.Active(bot,'evasive_maneuvers')
    if J.IsTowerEscapeActive(bot) or (bot:GetActiveMode()==BOT_MODE_EVASIVE_MANEUVERS and task and task.kind~='ellen') then
        return true
    end
    local s=State(bot)
    if DotaTime()<s.nextThink or bot:IsStunned() or bot:IsHexed() then return false end
    local plan=Decision(bot,s)
    if Issue(bot,s,plan.candidate) then return true end
    s.nextThink=DotaTime()+0.08
    return false
end
function M.GetDesire(bot)
    if not M.IsHero(bot) then return 0 end
    M.Observe(bot)
    if not bot:IsAlive() then return 0 end
    if M.Protected(bot) then return BOT_MODE_DESIRE_ABSOLUTE+0.01 end
    local s=State(bot)
    if bot:IsStunned() or bot:IsHexed() or Actions.Protected(bot) then s.position=nil;s.plan=nil;return 0 end
    return Decision(bot,s).desire
end
function M.Think(bot)
    if not M.IsHero(bot) then return end
    M.Observe(bot)
    if M.Protected(bot) or Actions.Protected(bot) then return end
    if M.Run(bot) then return end
    local s=State(bot)
    local plan=Decision(bot,s)
    if plan.desire<=0 or bot:IsRooted() or J.IsSeriouslyRetreating(bot) then return end
    local p=plan.position
    if p and p.target and not Visible(p.target) then s.position=nil;s.plan=nil;return end
    local location=p and p.location or plan.hold
    -- 短衔接也提交原地移动以结束原生残留追击；无STOP/ClearActions，不保护整段球飞行。
    if location and SafePoint(bot,s,location,false) and DotaTime()-s.lastMove>=0.16 then
        s.lastMove=DotaTime()
        Actions.Move(bot,location,65,'move',false,'ellen')
    end
end
function M.OnEnd(bot)
    if not M.IsHero(bot) then return false end
    local s=State(bot)
    s.position=nil;s.plan=nil;s.threat=nil;s.anchor=nil
    return true
end
return M
