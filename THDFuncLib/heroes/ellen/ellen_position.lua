-- 爱莲私有威胁/点位评估；只读可见信息，不发单、不拥有模式或另起thinker。
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local M={}
local function Dist(a,b) local x,y=a.x-b.x,a.y-b.y;return math.sqrt(x*x+y*y) end
local function Unit(a,b) local d=Dist(a,b);return d>1 and (b-a)/d or Vector(0,0,0) end
local function Visible(u) return u and not u:IsNull() and u:CanBeSeen() and u:IsAlive() end
local function Enemy(bot,u) return Visible(u) and u:GetTeam()~=bot:GetTeam() end
local function HP(u) return u:GetHealth()/math.max(1,u:GetMaxHealth()) end
local function Dot(a,b) return a.x*b.x+a.y*b.y end

function M.Evaluate(bot,s)
    local now,origin=DotaTime(),bot:GetLocation()
    -- 多个入口共用有限快照；明显位移后立即重算，敌人失去视野时不复用句柄数据。
    local old=s.threat
    if old and now<old.expires and Dist(origin,old.origin)<60
        and (not old.unit or Enemy(bot,old.unit)) then return old end
    local t={unit=nil,distance=math.huge,projected=math.huge,count=0,near=0,mid=0,far=0,
        focused=0,approaching=0,incoming=false,front=0,origin=origin,expires=now+0.12}
    for _,u in ipairs(s.enemies or {}) do
        if Enemy(bot,u) then
            local pos=u:GetLocation()
            local distance=Dist(origin,pos)
            local projected=Dist(origin,u:GetExtrapolatedLocation(0.7))
            if distance<1800 then
                local control=Control.Query(u).movement
                if control and control.active and not control.unknown and control.remaining>=0.8 then projected=distance end
            end
            if distance<t.distance then t.unit,t.distance=u,distance end
            t.projected=math.min(t.projected,projected)
            if distance<1050 then t.count=t.count+1 end
            if distance<950 then t.near=t.near+1
            elseif distance<1400 then t.mid=t.mid+1 else t.far=t.far+1 end
            if distance-projected>70 and projected<1650 then t.approaching=t.approaching+1 end
            if distance<math.max(1200,u:GetAttackRange()+250) and u:GetAttackTarget()==bot then t.focused=t.focused+1 end
        end
    end
    for _,p in pairs(bot:GetIncomingTrackingProjectiles()) do
        -- 来弹本身是Bot可见事实；不要求读取隐藏施法者的状态。
        if not p.is_attack then t.incoming=true;break end
    end
    if t.unit then
        local direction=Unit(origin,t.unit:GetLocation())
        for _,ally in ipairs(s.allies or {}) do
            if ally~=bot and Visible(ally) and HP(ally)>0.35 then
                local offset=ally:GetLocation()-origin
                local along=Dot(offset,direction)
                local side=Dist(origin+direction*along,ally:GetLocation())
                if along>200 and along<t.distance and side<600 then t.front=t.front+1 end
            end
        end
    end
    t.hurt=bot:WasRecentlyDamagedByAnyHero(1.2)
    t.nativeRetreat=J.IsSeriouslyRetreating(bot)
    t.critical=t.nativeRetreat or (HP(bot)<0.28 and (t.hurt or t.incoming or t.distance<1400))
        or (t.near>=2 and t.distance<750)
    t.urgent=t.critical or t.distance<950 or t.projected<900 or (t.focused>0 and t.hurt)
    local r,e=bot:GetAbilityByName('ability_thdots_ellen04'),bot:GetAbilityByName('ability_thdots_ellen03')
    t.ranged=(r and r:GetLevel()>0) or (e and e:GetLevel()>=3)
    t.ideal=1550
    if t.near+t.mid>=2 or (t.front==0 and t.approaching>=2) then t.ideal=t.ideal+150 end
    if HP(bot)<0.45 or (t.hurt and t.incoming) then t.ideal=t.ideal+100 end
    local continuing=s.position and s.position.kind=='hero' and t.unit~=nil
    -- 1400触发、1490+释放；前排不降低安全底线，复杂压力只增加所需空间。
    t.reposition=t.urgent or (t.ranged and t.unit and
        (t.distance<1400 or t.projected<1325 or (t.approaching>0 and t.projected<1450)
        or (t.hurt and t.distance<t.ideal) or (continuing and t.distance<t.ideal-60)))
    t.reason=t.critical and 'critical' or t.urgent and 'near_pressure'
        or t.approaching>0 and t.reposition and 'closing'
        or t.reposition and 'restore_range' or t.distance<=1750 and 'ranged_band' or 'far_or_clear'
    s.threat=t
    return t
end

function M.CanWeave(bot,s,t,ability,wave)
    -- R2.5中距离以输出为先，单人锁定/近期受伤不再一律禁放；真正近身与严重危险仍先脱离。
    if wave then
        if t.urgent or HP(bot)<0.45 or t.focused>=2 or (t.hurt and t.incoming)
            or (t.front==0 and t.approaching>=2) then return false end
    else
        if t.critical or t.distance<950 or t.projected<900 or HP(bot)<0.35 then return false end
        if t.focused>=2 and (t.hurt or t.incoming) then return false end
        if t.hurt and t.incoming and (HP(bot)<0.55 or t.distance<1150) then return false end
        if t.front==0 and t.approaching>=2 and t.projected<1100 then return false end
    end
    local origin=bot:GetLocation()
    local pause=ability:GetCastPoint()+(wave and 0.35 or 0.25) -- 给转身和启动留余量，不等待弹道飞行。
    for _,u in ipairs(s.enemies or {}) do
        if Enemy(bot,u) then
            local pos=u:GetLocation()
            local future=u:GetExtrapolatedLocation(pause)
            local control=Control.Query(u).movement
            if control and control.active and not control.unknown and control.remaining>=pause then future=pos end
            if math.min(Dist(origin,pos),Dist(origin,future))<(wave and 1000 or 950) then return false end
        end
    end
    for _,tower in ipairs(s.towers or {}) do
        if Dist(origin,tower.center)<(tower.attackRange or tower.radius)+100 then return false end
    end
    for _,zone in ipairs(s.zones or {}) do
        if Dist(origin,zone.center)<zone.radius+90 then return false end
    end
    return true
end

function M.SafePoint(bot,s,point,jump)
    local origin=bot:GetLocation()
    if not IsLocationPassable(point) or (not jump and not IsLocationPassable(origin+(point-origin)*0.5)) then return false end
    local direction,length=Unit(origin,point),Dist(origin,point)
    local function Segment(center)
        local along=math.max(0,math.min(length,Dot(center-origin,direction)))
        return Dist(origin+direction*along,center)
    end
    for _,tower in ipairs(s.towers or {}) do
        local radius=(tower.attackRange or tower.radius)+100
        local before,after=Dist(origin,tower.center),Dist(point,tower.center)
        if after<radius and (before>=radius or after<before+60) then return false end
        if not jump and before>=radius and Segment(tower.center)<radius then return false end
    end
    for _,zone in ipairs(s.zones or {}) do
        local radius=zone.radius+90
        local before,after=Dist(origin,zone.center),Dist(point,zone.center)
        if after<radius and (before>=radius or after<before+60) then return false end
        if not jump and before>=radius and Segment(zone.center)<radius then return false end
    end
    for _,u in ipairs(s.enemies or {}) do
        if Enemy(bot,u) then
            local predicted=u:GetExtrapolatedLocation(0.5)
            local before=math.min(Dist(origin,u:GetLocation()),Dist(origin,predicted))
            -- 退向某一敌人之外时，不能同时闯入另一敌人的近身区。
            if math.min(Dist(point,u:GetLocation()),Dist(point,predicted))<math.min(1350,before+50) then return false end
        end
    end
    return true
end

function M.RetreatPoint(bot,s,t,length,jump)
    local origin=bot:GetLocation()
    local home=Unit(origin,J.GetTeamFountain())
    local away=Vector(0,0,0)
    for _,u in ipairs(s.enemies or {}) do
        if Enemy(bot,u) then
            local pos=u:GetExtrapolatedLocation(0.5)
            local d=Dist(origin,pos)
            if d<2200 then away=away+Unit(pos,origin)*math.max(0.1,(2200-d)/1000) end
        end
    end
    if Dist(Vector(0,0,0),away)<0.1 then away=home else away=Unit(Vector(0,0,0),away) end
    local best,score=nil,-math.huge
    for _,angle in ipairs({0,35,-35,70,-70,110,-110}) do
        local rad=angle*math.pi/180
        local dir=Vector(away.x*math.cos(rad)-away.y*math.sin(rad),away.x*math.sin(rad)+away.y*math.cos(rad),0)
        local homeward=Dot(dir,home)
        local point=origin+dir*length
        if homeward>=-0.2 and M.SafePoint(bot,s,point,jump) then
            local clearance=2200
            for _,u in ipairs(s.enemies or {}) do
                if Enemy(bot,u) then clearance=math.min(clearance,Dist(point,u:GetExtrapolatedLocation(0.5))) end
            end
            local value=clearance+homeward*150
            if value>score then best,score=point,value end
        end
    end
    return best
end

function M.WavePoint(bot,s,creep)
    if not Enemy(bot,creep) then return nil end
    local origin,center=bot:GetLocation(),creep:GetLocation()
    local distance=Dist(origin,center)
    if distance>=1400 then return nil end
    -- 只为眼前可执行的远程清线短退；波次消失/技能不可用即交回原生推进。
    local desired=center+Unit(center,J.GetTeamFountain())*1530
    local point=origin+Unit(origin,desired)*math.min(400,Dist(origin,desired))
    if Dist(point,center)>distance+80 and M.SafePoint(bot,s,point,false) then return point end
end
return M
