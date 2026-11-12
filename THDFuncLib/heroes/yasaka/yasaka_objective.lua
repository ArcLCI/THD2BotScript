-- 神奈子推进和守塔的团战位置、短时承伤与阵内动作评估。
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka_config')
local S=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka_common')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Prediction=require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local ExecutionConfig=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local Buildings=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/building_rules')
local Geometry=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local O={}
local PUSH_LANE={[BOT_MODE_PUSH_TOWER_TOP]=LANE_TOP,[BOT_MODE_PUSH_TOWER_MID]=LANE_MID,[BOT_MODE_PUSH_TOWER_BOT]=LANE_BOT}

local function LaneCreeps(bot,c)
    if not c.objectiveCreeps then c.objectiveCreeps=bot:GetNearbyLaneCreeps(1599,false) end
    return c.objectiveCreeps
end
local function TowerTarget(bot,c,tower)
    c.objectiveTowerTargets=c.objectiveTowerTargets or {}
    local saved=c.objectiveTowerTargets[tower]
    if saved then return saved end
    local target=S.Visible(tower) and tower:GetAttackTarget() or nil
    local kind='unknown'
    if target==bot then kind='self'
    elseif S.Friendly(bot,target) then kind='ally_hero'
    elseif S.Visible(target) and target:GetTeam()==bot:GetTeam() and target:IsCreep() then
        kind='ally_creep'
        for _,creep in ipairs(LaneCreeps(bot,c)) do
            if creep==target then kind='lane_creep';break end
        end
    end
    c.objectiveTowerTargets[tower]=kind
    return kind
end
local function TowerSite(kind,tower,source,lane)
    return {kind=kind,tower=tower,point=S.Copy(tower:GetLocation()),source=source,lane=lane}
end
local function NearSite(site,unit)
    return GetUnitToLocationDistance(unit,site.point)<=C.OBJECTIVE_RADIUS
end
local function PushEvidence(bot,c,tower)
    local target=TowerTarget(bot,c,tower)
    if target=='lane_creep' or target=='ally_hero' or target=='self' then return target end
    for _,ally in ipairs(c.allies) do
        if S.Attacking(ally,tower) then return 'ally_attacking_tower' end
    end
    local waveNear=false
    for _,creep in ipairs(LaneCreeps(bot,c)) do
        if S.Attacking(creep,tower) then return 'wave_attacking_tower' end
        if S.Visible(creep) and GetUnitToUnitDistance(creep,tower)<=C.OBJECTIVE_RADIUS then waveNear=true end
    end
    -- 高地塔目标不可读时，仍可用同一塔附近的可见兵线加英雄接触来认推进。
    if waveNear and (c.mode==BOT_MODE_ATTACK or c.mode==BOT_MODE_ROAM) then return 'wave_at_tower' end
end

function O.ObserveSite(bot,c)
    if c.objectiveSiteObserved then return end
    c.objectiveSiteObserved=true
    local s,mode=S.State(bot),c.mode
    local lane=PUSH_LANE[mode]
    local remembered=s.objectiveSite
    if c.retreat or c.defend or mode==BOT_MODE_RETREAT or (lane and remembered and remembered.lane and lane~=remembered.lane)
        or (remembered and (c.at>=remembered.untilAt or not NearSite(remembered,bot)
            or remembered.tower and not S.Visible(remembered.tower))) then
        s.objectiveSite=nil;remembered=nil
    end
    if c.retreat or c.defend or mode==BOT_MODE_RETREAT then return end
    -- 记录具体塔或同路兵线。R 冷却、普通施法与切进 Attack 都能保有场景。
    local site
    for _,tower in ipairs(c.towers) do
        if S.Visible(tower) and GetUnitToUnitDistance(bot,tower)<=C.OBJECTIVE_RADIUS then
            local info=Buildings.GetManagedBuildingInfo(tower,tower:GetTeam())
            if not lane or not info or not info.lane or info.lane==lane then
                local evidence=PushEvidence(bot,c,tower)
                if evidence or lane and info and info.lane==lane then
                    site=TowerSite('push',tower,evidence or 'push_mode',info and info.lane or lane)
                    break
                end
            end
        end
    end
    if not site and lane then
        for _,creep in ipairs(LaneCreeps(bot,c)) do
            if S.Visible(creep) and GetUnitToUnitDistance(bot,creep)<=900 then
                local point=creep:GetLocation()
                local laneInfo=GetAmountAlongLane(lane,point)
                if type(laneInfo)=='table' and laneInfo.distance and laneInfo.distance<=450 then
                    site={kind='lane',lane=lane,point=S.Copy(point),source='push_mode_wave'}
                    break
                end
            end
        end
    end
    if site then
        site.untilAt=c.at+C.OBJECTIVE_MEMORY;s.objectiveSite=site
    elseif remembered and (mode==BOT_MODE_ATTACK or mode==BOT_MODE_ROAM or lane) then
        site=remembered
    else
        s.objectiveSite=nil
    end
    c.objectiveSite=site
end

local function FindSite(bot,c)
    if #c.enemies<2 or #c.allies<2 then return nil end
    if c.defend then
        local Defend=require(GetScriptDirectory()..'/THDFuncLib/modes/defend/aba_defend')
        local mission=Defend.GetPositionMission(bot)
        local tower=mission and mission.building
        if S.Visible(tower) and GetUnitToUnitDistance(bot,tower)<=C.OBJECTIVE_RADIUS then
            return TowerSite('defend',tower,'defend_mission')
        end
    end
    for _,tower in ipairs(c.buildings) do
        if S.Visible(tower) and tower:IsTower() and c.pressure[tower].active
            and GetUnitToUnitDistance(bot,tower)<=C.OBJECTIVE_RADIUS then
            return TowerSite('defend',tower,'building_pressure')
        end
    end
    if c.defend then
        for _,creep in ipairs(bot:GetNearbyLaneCreeps(900,true)) do
            if S.Visible(creep) then return {kind='lane',point=S.Copy(creep:GetLocation()),source='defend_wave'} end
        end
    end
    O.ObserveSite(bot,c)
    return c.objectiveSite
end

local function Leaving(c,ally,enemy)
    local motion=c.motion[ally]
    if not motion or not motion.velocity then return false end
    local point=enemy:GetLocation()
    return S.Distance(motion.point+motion.velocity*0.6,point)>S.Distance(motion.point,point)+80
end
local function FindFight(bot,c,site,minimum)
    if not site or not NearSite(site,bot) then return nil end
    local involved,links,seeds={},{},{}
    local age=DotaTime()-c.at
    local defend=site.kind=='defend' or site.source=='defend_wave'
    for _,enemy in ipairs(c.enemies) do
        local visible=S.EnemyHero(bot,enemy)
        local enemyNear=visible and NearSite(site,enemy)
        if visible and (not defend or enemyNear) then
            local sources=c.controls[enemy] and c.controls[enemy].movementSources
            local active=S.Attacking(bot,enemy) or S.Attacking(enemy,bot)
                or site.kind=='defend' and S.Attacking(enemy,site.tower)
                or c.pressure[bot].sources and c.pressure[bot].sources[enemy]
            local nearest=math.huge
            for _,ally in ipairs(c.allies) do
                local eligible=ally~=bot and S.Friendly(bot,ally) and S.HP(ally)>0.35 and not ally:IsStunned()
                local allyNear=eligible and NearSite(site,ally)
                if eligible and (not defend or allyNear) and GetUnitToUnitDistance(bot,ally)<=C.OBJECTIVE_RADIUS then
                    local from=c.pressure[ally].sources
                    local connected=S.Attacking(ally,enemy) or S.Attacking(enemy,ally)
                        or sources and (sources[ally] or 0)>age or from and from[enemy]
                    if connected and not Leaving(c,ally,enemy) then
                        active=true
                        local distance=GetUnitToUnitDistance(bot,ally)
                        if distance<nearest then links[enemy]=ally;nearest=distance end
                        if enemyNear or allyNear then
                            seeds[#seeds+1]={enemy=enemy,partner=ally,distance=distance}
                        end
                    end
                end
            end
            if active then involved[#involved+1]=enemy end
        end
    end
    -- 塔和兵线用于确认接触属于该推进。其余参战者按与接触的距离组成团战。
    local best,bestDistance
    for _,seed in ipairs(seeds) do
        if not bestDistance or seed.distance<bestDistance then
            local center,near=Vector(0,0,0),{}
            for _,enemy in ipairs(involved) do
                if GetUnitToUnitDistance(seed.enemy,enemy)<=C.OBJECTIVE_RADIUS then
                    near[#near+1]=enemy;center=center+enemy:GetLocation()
                end
            end
            if #near>=minimum then
                best={site=site,enemies=near,links=links,partner=seed.partner,contact=seed.enemy,center=center/#near}
                bestDistance=seed.distance
            end
        end
    end
    return best
end

local function ReadyAbility(bot,id,opening,emergency)
    local a=bot:GetAbilityByName(id)
    if not opening then return S.CanSpend(bot,a,emergency) and a or nil end
    -- 阵内技能在阵外隐藏，按等级、冷却和开阵后的可用魔量估算。
    if a and not a:IsNull() and a:GetLevel()>0 and a:IsCooldownReady()
        and S.SpendableMana(bot,emergency)>=opening:GetManaCost()+a:GetManaCost() then return a end
end
local function Forecasts(bot,enemies,delay)
    local points={}
    for _,enemy in ipairs(enemies) do
        local forecast=Prediction.Predict(bot,enemy,delay)
        if forecast then points[enemy]=forecast.point end
    end
    return points
end
local function BlindValue(bot,fight,point,ability,delay)
    local enemies=fight.enemies
    local impact=delay+ability:GetCastPoint()+C.SCAN_INTERVAL
    local points=Forecasts(bot,enemies,impact)
    local radius=S.Special(ability,'effect_radius',375)-20
    local attacking={}
    for _,enemy in ipairs(enemies) do
        local target=enemy:GetAttackTarget()
        if not enemy:IsMagicImmune() and S.Friendly(bot,target) and S.Attacking(enemy,target) then
            attacking[enemy]=S.HP(target)<C.SUPPORT_RAIN_SINGLE and 2 or 1
        end
    end
    local best,score=nil,-1
    for _,enemy in ipairs(enemies) do
        local center=points[enemy]
        if center and S.Distance(center,point)<=S.Range(ability) then
            local covered,threat=0,0
            for other,location in pairs(points) do
                if S.Distance(location,center)<radius and not other:IsMagicImmune() then
                    covered=covered+1;threat=threat+(attacking[other] or 0)
                end
            end
            local value=threat*10+covered
            if (covered>=2 and threat>0 or threat>=2) and value>score then
                best,score={kind='blind',point=center,count=covered,urgent=threat>=2,impact=impact},value
            end
        end
    end
    return best
end
local function AttackValue(bot,c,fight,point,opening,delay,travel)
    if bot:IsDisarmed() or not ExecutionConfig.RoamEnabled() then return nil end
    if opening and S.Distance(point,fight.center)>C.OBJECTIVE_CENTER_RANGE then return nil end
    local reach=bot:GetAttackRange()+(opening and S.Special(opening,'attack_range_bonus',450) or 0)
    reach=reach-(opening and 80 or 25)
    local windup,period=S.AttackTiming(bot,opening)
    local first=math.max(delay,S.AttackWait(bot,windup,period))+windup
    -- 接近耗时计入预测和承伤，首击时限从到达开阵点开始算。
    if first-travel>2.6 then return nil end
    local points=Forecasts(bot,fight.enemies,first)
    local radius=S.Special(opening or bot:GetAbilityByName(C.R),'damage_radius',200)-20
    local s=S.State(bot)
    local firstTarget=not opening and s.arenaStats and s.arenaStats.executed==0 and s.arenaPrimary
    local best,score,splash,impact=nil,-1,0,nil
    local speed=bot:GetAttackProjectileSpeed() or 0
    for _,enemy in ipairs(fight.enemies) do
        if not enemy:IsAttackImmune() and not enemy:HasModifier('modifier_fountain_glyph')
            and GetUnitToLocationDistance(enemy,point)<reach then
            local nextAttack=points[enemy]
            local flight=speed>0 and nextAttack and S.Distance(point,nextAttack)/speed or 0
            local later=opening and Prediction.Predict(bot,enemy,first+math.max(period,0.5,flight))
            local supported=fight.links[enemy]~=nil
            if nextAttack and S.Distance(nextAttack,point)<reach and (not opening
                or supported and later and S.Distance(later.point,point)<reach) then
                local neighbors=0
                for other,location in pairs(points) do
                    if other~=enemy and S.Distance(nextAttack,location)<radius then neighbors=neighbors+1 end
                end
                local n=(supported and 100 or 0)+(enemy==c.target and 50 or 0)+(1-S.HP(enemy))*25+neighbors*75
                    +(enemy==firstTarget and 125 or 0)
                if n>score then best,score,splash,impact=enemy,n,neighbors,first+flight end
            end
        end
    end
    if best then return {kind='attack',target=best,count=1+splash,impact=impact} end
end
local function Value(bot,c,fight,point,opening,travel,first)
    local delay=opening and opening:GetCastPoint()+C.CAST_MARGIN+travel or 0
    local ae=c.profile=='support' and ReadyAbility(bot,C.AE,opening,true)
    if ae then
        local rain=S.RainValue(bot,c,GetUnitToLocationDistance(bot,point)>1 and point or nil)
        if rain.start and rain.pressuredAllies>=2
            and bot:GetMana()-(opening and opening:GetManaCost() or 0)>S.Special(ae,'mana_spend',30) then
            return {kind='rain',rain=rain,count=rain.pressuredAllies,impact=delay+ae:GetCastPoint()+C.SCAN_INTERVAL}
        end
    end
    local aw=ReadyAbility(bot,C.AW,opening,false)
    local blind=aw and BlindValue(bot,fight,point,aw,delay)
    local stats=not opening and S.State(bot).arenaStats
    if blind and (blind.urgent or stats and stats.executed>0) then return blind end
    if first=='attack' then
        local attack=AttackValue(bot,c,fight,point,opening,delay,travel)
        if attack then return attack end
    end
    if first=='blind' and blind then return blind end
    local aq=ReadyAbility(bot,C.AQ,opening,false)
    if aq then
        local radius=S.Special(aq,'radius',550)-60
        local count=0
        local impact=delay+aq:GetCastPoint()+C.SCAN_INTERVAL
        for enemy,location in pairs(Forecasts(bot,fight.enemies,impact)) do
            if not enemy:IsMagicImmune() and S.Distance(location,point)<radius then count=count+1 end
        end
        if count>=2 then return {kind='area_control',count=count,impact=impact} end
    end
    if first~='attack' and (not opening or c.profile=='damage') then
        return AttackValue(bot,c,fight,point,opening,delay,travel) or blind
    end
    return blind
end

local function PhysicalHit(bot,attacker)
    local damage=attacker:GetAttackDamage()
    if type(damage)~='number' or damage<=0 then return math.huge end
    return bot:GetActualIncomingDamage(damage,DAMAGE_TYPE_PHYSICAL)
end
local function TowerZones(c)
    if not c.objectiveTowerZones then
        local zones={}
        for _,tower in ipairs(c.towers) do
            if S.Visible(tower) then
                zones[#zones+1]={tower=tower,center=S.Copy(tower:GetLocation()),radius=tower:GetAttackRange()+80}
            end
        end
        c.objectiveTowerZones=zones
    end
    return c.objectiveTowerZones
end
local function TowerFire(bot,c)
    if c.objectiveTowerFire then return c.objectiveTowerFire end
    local fire={locked=false,incoming=0,recent=bot:WasRecentlyDamagedByTower(0.8)}
    for _,zone in ipairs(TowerZones(c)) do
        if TowerTarget(bot,c,zone.tower)=='self' then fire.locked=true;break end
    end
    for _,projectile in pairs(c.incoming) do
        local caster=projectile.caster
        if projectile.is_attack and caster and not caster:IsNull() and caster:IsTower() then
            fire.incoming=fire.incoming+1
        end
    end
    fire.active=fire.locked or fire.incoming>0 or fire.recent
    c.objectiveTowerFire=fire
    return fire
end
local function EscapeZones(bot,c,point)
    local zones={}
    for _,zone in ipairs(TowerZones(c)) do zones[#zones+1]=zone end
    local sources=c.pressure[bot].sources or {}
    for _,enemy in ipairs(c.enemies) do
        if S.EnemyHero(bot,enemy) and (sources[enemy] or S.Attacking(enemy,bot)
            or not enemy:IsStunned() and not enemy:IsDisarmed() and GetUnitToLocationDistance(enemy,point)<300) then
            zones[#zones+1]={center=S.Copy(enemy:GetLocation()),radius=math.max(350,enemy:GetAttackRange()+100)}
        end
    end
    return zones
end
local function EscapePoint(origin,partner,zones,previous,allowPartial)
    local fountain=J.GetTeamFountain()
    local toward=partner and partner:GetLocation() or fountain
    if S.Distance(toward,fountain)>=S.Distance(origin,fountain) then toward=fountain end
    local preferred=S.Toward(origin,toward,C.OBJECTIVE_ESCAPE_RANGE)
    if previous and S.Distance(origin,previous)>40 and Geometry.ValidateMovementSegment(origin,previous,zones,0)
        and Geometry.ValidateLocalTerrainSegment(origin,previous,false) then return previous end
    local point=Geometry.FindDirectEscapePoint(origin,preferred,zones,0)
    if point and S.Distance(origin,point)<=C.OBJECTIVE_ESCAPE_RANGE
        and Geometry.ValidateLocalTerrainSegment(origin,point,false) then return point end
    point=Geometry.FindRecoveryPoint(origin,preferred,zones,0,C.OBJECTIVE_ESCAPE_RANGE)
    if point or not allowPartial then return point end
    return Geometry.FindRecoveryStep(origin,preferred,zones,0,nil,true)
end
local function ControlDelay(bot,c)
    if not (bot:IsRooted() or bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() or bot:IsSilenced()) then return 0 end
    if c.objectiveControlDelay then return c.objectiveControlDelay end
    local control=Control.Query(bot)
    local silence=control.valid and control.kinds.silence
    local delay=control.valid and math.max(control.hard.remaining,control.movement.remaining,silence and silence.remaining or 0) or 0
    -- Getter 无法给出剩余时间时，保留一次受控等待的承伤余量。
    c.objectiveControlDelay=delay>0 and delay or 1
    return c.objectiveControlDelay
end
local function TowerForecast(bot,c,seconds)
    local horizon=math.ceil(seconds*2)/2
    c.objectiveTowerForecasts=c.objectiveTowerForecasts or {}
    local forecast=c.objectiveTowerForecasts[horizon]
    if not forecast then
        forecast=J.Retreat.GetTowerThreat(bot,horizon,nil,true)
        c.objectiveTowerForecasts[horizon]=forecast
    end
    return forecast
end
local function Crosses(origin,point,via,zone)
    return Geometry.SegmentIntersectsCircle(origin,via or point,zone,0)
        or via~=nil and Geometry.SegmentIntersectsCircle(via,point,zone,0)
end
local function Pressure(bot,c,point,impact,partner,via)
    local origin=bot:GetLocation()
    local fire=TowerFire(bot,c)
    local zones=EscapeZones(bot,c,point)
    local exposed,towerRange=false,false
    for _,zone in ipairs(zones) do
        if Crosses(origin,point,via,zone) then exposed=true end
        if zone.tower and Geometry.PointInCircle(point,zone,0) then towerRange=true end
    end
    local needsExit=exposed or fire.active or c.pressure[bot].attackers>0
    local escape=needsExit and EscapePoint(point,S.Friendly(bot,partner) and partner or nil,zones,nil,false) or nil
    local walk=escape and S.Distance(point,escape)/math.max(1,bot:GetCurrentMovementSpeed()) or 0
    local quit=bot:GetAbilityByName(C.QUIT)
    local seconds=math.max(C.SCAN_INTERVAL,impact+(quit and quit:GetCastPoint() or 0.2)+C.CAST_MARGIN+walk+ControlDelay(bot,c))
    local tower=needsExit and (#c.towers>0 or fire.active) and TowerForecast(bot,c,seconds) or nil
    local locked={}
    if tower then
        for _,detail in ipairs(tower.details) do if detail.locked then locked[detail.tower]=true end end
    end
    local towerDamage,otherTarget,targetKind=tower and tower.predictedDamage or 0,false,'none'
    for _,zone in ipairs(TowerZones(c)) do
        if Crosses(origin,point,via,zone) or locked[zone.tower] then
            local kind=TowerTarget(bot,c,zone.tower)
            if targetKind=='none' or kind=='self' then targetKind=kind end
            otherTarget=otherTarget or kind=='ally_hero' or kind=='lane_creep' or kind=='ally_creep'
            -- 已发弹由共享模型负责。即使塔正打线兵，也为可能转火后的连击留出余量。
            if not locked[zone.tower] then
                local hits=math.ceil(seconds/math.max(0.35,zone.tower:GetSecondsPerAttack()))
                towerDamage=towerDamage+PhysicalHit(bot,zone.tower)*hits
            end
        end
    end
    local hits,unknown={},0
    for _,projectile in pairs(c.incoming) do
        local caster=projectile.caster
        if S.Visible(caster) and caster:GetTeam()~=bot:GetTeam() and not caster:IsTower() then
            if projectile.is_attack then hits[caster]=(hits[caster] or 0)+1 else unknown=unknown+1 end
        end
    end
    for _,enemy in ipairs(c.enemies) do
        if S.EnemyHero(bot,enemy) then
            if S.Attacking(enemy,bot) then
                hits[enemy]=math.max(hits[enemy] or 0,math.ceil(seconds/math.max(0.3,enemy:GetSecondsPerAttack())))
            elseif not enemy:IsDisarmed() and not enemy:IsStunned() and GetUnitToLocationDistance(enemy,point)<300 then
                hits[enemy]=math.max(hits[enemy] or 0,1)
            end
        end
    end
    local heroDamage=0
    for attacker,count in pairs(hits) do heroDamage=heroDamage+PhysicalHit(bot,attacker)*count end
    local maxHP=math.max(1,bot:GetMaxHealth())
    -- 掉血斜率和同一批来弹取较高者，避免把已经反映在采样里的伤害重复相加。
    local loss=math.max(c.lossRate*seconds,towerDamage+heroDamage)+math.min(unknown,3)*maxHP*0.08
    local remaining=(bot:GetHealth()-loss)/maxHP
    local known=not (tower and tower.unseenIncoming)
    return {loss=loss,remaining=remaining,towerDamage=towerDamage,heroDamage=heroDamage,lockedTower=fire.locked or tower and tower.locked,
        otherTarget=otherTarget,towerRange=towerRange,known=known,targetKind=targetKind,incoming=fire.incoming,recentTower=fire.recent,
        seconds=seconds,escape=escape,walk=walk,underFire=fire.active or c.pressure[bot].active,
        safe=known and remaining>=C.OBJECTIVE_RESERVE and (not needsExit or escape~=nil)}
end

function O.Escape(bot,c,egress,checkOnly)
    local origin=bot:GetLocation()
    local zones=EscapeZones(bot,c,origin)
    local towerRange,inside=false,false
    for _,zone in ipairs(zones) do
        if Geometry.PointInCircle(origin,zone,0) then inside=true;towerRange=towerRange or zone.tower~=nil end
    end
    local fire=TowerFire(bot,c)
    local moved=S.Distance(egress.origin,origin)
    -- 在途弹道可以继续命中，离塔以位置和持续锁定为准。
    local clear=not inside and not fire.locked and c.pressure[bot].attackers==0
        and (moved>=64 or egress.towerRisk and #c.towers==0 and not fire.active)
    local point
    if not clear and not checkOnly then
        point=EscapePoint(origin,S.Friendly(bot,egress.partner) and egress.partner or nil,zones,egress.point,true)
    end
    return point,clear,moved,towerRange,fire.locked
end

local function Reachable(bot,point,partner)
    return IsLocationPassable(point) and S.Friendly(bot,partner)
        and IsLocationPassable(S.Toward(point,partner:GetLocation(),180))
end
local function EvaluateStep(bot,c,fight,ability,point,landing,deadline)
    local position=bot:GetLocation()
    local speed=math.max(1,bot:GetCurrentMovementSpeed())
    local firstDistance,secondDistance=S.Distance(position,point),S.Distance(point,landing)
    local travel=(firstDistance+secondDistance)/speed
    if firstDistance>C.OBJECTIVE_STEP+1 or secondDistance>C.OBJECTIVE_STEP+1
        or math.max(firstDistance,secondDistance)/speed>C.OBJECTIVE_STEP_SECONDS or DotaTime()+travel>deadline
        or not Reachable(bot,landing,fight.partner) or not Geometry.ValidateLocalTerrainSegment(position,point,false)
        or (secondDistance>1 and not Geometry.ValidateLocalTerrainSegment(point,landing,false)) then return nil end
    local value=Value(bot,c,fight,landing,ability,travel)
    local pressure=value and Pressure(bot,c,landing,value.impact,fight.partner,secondDistance>1 and point or nil)
    if value and pressure.safe then return value,pressure end
end
function O.SameSite(a,b)
    return a and b and a.kind==b.kind and a.tower==b.tower and a.lane==b.lane
        and (a.tower~=nil or S.Distance(a.point,b.point)<350)
end
function O.SameFight(a,b)
    if not a or not b or not O.SameSite(a.site,b.site) then return false end
    for _,enemy in ipairs(a.enemies) do
        if a.links[enemy] and b.links[enemy] then
            for _,other in ipairs(b.enemies) do if other==enemy then return true end end
        end
    end
    return false
end
function O.CanStep(bot,c,plan,ability,task)
    local distance=S.Distance(plan.move,task.location)
    if distance>=40 then return false end
    if distance<1 and S.Distance(plan.landing,task.objectiveLanding)<1 then return true end
    return EvaluateStep(bot,c,plan.fight,ability,task.location,task.objectiveLanding,plan.deadline)~=nil
end
function O.Opening(bot,c,ability)
    local s=S.State(bot)
    local position,now=bot:GetLocation(),DotaTime()
    local lease=s.lease
    local active=lease and lease.objectiveStep and now<lease.deadline and S.Distance(position,lease.location)>40 and lease
    local leaseKey=active and active.key
    local steps=s.objectiveApproach and s.objectiveApproach.steps or 0
    if c.objectiveEvaluatedAt and S.Distance(c.objectiveEvaluatedAt,position)<40 and c.objectiveLeaseKey==leaseKey
        and c.objectiveSteps==steps then
        return c.objectiveOpening
    end
    c.objectiveEvaluatedAt,c.objectiveLeaseKey,c.objectiveSteps=S.Copy(position),leaseKey,steps
    c.objectiveOpening,c.objectiveMissing=nil,nil
    local site=FindSite(bot,c)
    local fight=FindFight(bot,c,site,2)
    local approach=s.objectiveApproach
    if approach and (site and not O.SameSite(site,approach.fight.site)
        or not O.SameFight(fight,approach.fight) and now-approach.seenAt>=C.OBJECTIVE_MEMORY) then
        s.objectiveApproach=nil;approach=nil
    end
    if not fight then
        if #c.enemies>=2 and #c.allies>=2 and (site or #c.towers>0 or PUSH_LANE[c.mode] or c.defend) then
            c.objectiveMissing=site and 'no_contact' or 'no_site'
            c.objectiveSiteChecked=site
        end
        return nil
    end
    if approach and O.SameFight(fight,approach.fight) then approach.seenAt=now end
    local deadline=approach and approach.deadline or now+C.OBJECTIVE_STEPS*C.OBJECTIVE_STEP_SECONDS
    local value=Value(bot,c,fight,position,ability,0)
    local pressure=Pressure(bot,c,position,value and value.impact or 0,fight.partner)
    local result={fight=fight,pressure=pressure,reason='no_action',deadline=deadline}
    if value and Reachable(bot,position,fight.partner) and pressure.safe then
        result.value=value
    elseif not pressure.safe then result.reason='pressure'
    elseif not bot:IsRooted() and now<deadline then
        local remaining=C.OBJECTIVE_STEPS-(approach and approach.steps or 0)
        local toward=S.Toward(fight.center,fight.partner:GetLocation(),160)
        local point,landing
        if active and O.SameFight(active.objectiveFight,fight) then
            point,landing=active.location,active.objectiveLanding
        elseif not active and remaining>0 then
            point=S.Toward(position,toward,C.OBJECTIVE_STEP)
            if S.Distance(position,point)>=70 then landing=point end
        end
        if landing then
            local moved,movedPressure=EvaluateStep(bot,c,fight,ability,point,landing,deadline)
            if not moved and not active and remaining>1 and S.Distance(point,toward)>=70 then
                -- 第一段的许可来自可兑现的第二段落点，整次站位共用一个截止时间。
                landing=S.Toward(point,toward,C.OBJECTIVE_STEP)
                moved,movedPressure=EvaluateStep(bot,c,fight,ability,point,landing,deadline)
            end
            if moved then
                result.move,result.landing,result.value,result.pressure=point,landing,moved,movedPressure
            else result.reason='position' end
        end
    end
    c.objectiveOpening=result
    return result
end
function O.Live(bot,c,arena)
    if c.objectiveLive then return c.objectiveLive end
    local fight=FindFight(bot,c,arena.site,1)
    local position=bot:GetLocation()
    local partner=fight and fight.partner or arena.partner
    local value=fight and Value(bot,c,fight,position,nil,0,arena.first)
    local s=S.State(bot)
    if s.rain and c.profile=='support' then
        local rain=S.RainValue(bot,c)
        if rain.injured>=2 and S.Friendly(bot,arena.partner)
            and GetUnitToUnitDistance(bot,arena.partner)<S.Special(bot:GetAbilityByName(C.AE),'regen_radius',600)-20 then
            value={kind='rain_channel',count=rain.injured}
        end
    end
    local pressure=Pressure(bot,c,position,value and value.impact or 0,partner)
    local lostPartner=not S.Friendly(bot,partner) or GetUnitToUnitDistance(bot,partner)>C.OBJECTIVE_RADIUS
        or not fight and arena.contact and S.EnemyHero(bot,arena.contact) and Leaving(c,partner,arena.contact)
    c.objectiveLive={fight=fight,pressure=pressure,value=value,lostPartner=lostPartner,partner=partner}
    return c.objectiveLive
end
function O.LogMissing(bot,c)
    local site=c.objectiveSiteChecked
    S.Log(bot,'arena_objective_reject',c.objectiveMissing,string.format(
        'site=%s source=%s mode=%d enemies=%d allies=%d',
        site and site.kind or 'none',site and site.source or 'none',c.mode,#c.enemies,#c.allies-1))
end
function O.Log(bot,event,reason,plan)
    local fight,pressure,value=plan.fight,plan.pressure,plan.value
    S.Log(bot,event,reason,string.format(
        'site=%s source=%s enemies=%d partner=%d center_dist=%.1f action=%s target=%d coverage=%d step=%.1f tower_range=%d tower_lock=%d tower_other=%d tower_target=%s tower_incoming=%d recent_tower=%d tower_known=%d tower_loss=%.0f hero_loss=%.0f loss=%.0f projected_hp=%.3f horizon=%.2f escape_time=%.2f',
        fight and fight.site.kind or 'none',fight and fight.site.source or 'none',fight and #fight.enemies or 0,
        fight and fight.partner:GetPlayerID() or -1,fight and GetUnitToLocationDistance(bot,fight.center) or -1,
        value and value.kind or 'none',value and value.target and value.target:GetPlayerID() or -1,
        value and value.count or 0,plan.move and GetUnitToLocationDistance(bot,plan.move) or 0,
        pressure.towerRange and 1 or 0,pressure.lockedTower and 1 or 0,
        pressure.otherTarget and 1 or 0,pressure.targetKind,pressure.incoming,pressure.recentTower and 1 or 0,
        pressure.known and 1 or 0,pressure.towerDamage,pressure.heroDamage,
        pressure.loss,pressure.remaining,pressure.seconds,pressure.walk))
end
return O
