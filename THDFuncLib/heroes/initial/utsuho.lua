-- 灵乌路空：两定位共用对线预热、伤害前开W与后排先手；采购沿用共享购买进度。
local H = {allowRoot=false}
local path = GetScriptDirectory()..'/THDFuncLib/'
local C = require(path..'heroes/initial/common')
local Profile = require(path..'bot_profile')
local Actions = require(path..'action_intent')
local Inventory = require(path..'consumable_inventory')
local Motion = require(path..'movement_prediction')
local UnitScan = require(path..'unit_scan')
local Geometry = require(path..'modes/evasive/avoidance_geometry')
local Buildings = require(path..'modes/shared/building_rules')
local J = require(path..'thd_func')
local Q, W, E, R = 'ability_thdots_Utsuho01','ability_thdots_Utsuho02','ability_thdots_Utsuho03','ability_thdots_Utsuho04'
local novaBuff = 'modifier_thdots_Utsuho03_damage'
local novaLookAhead, novaCloseIn = 5, 3
local novaSetupDistance = 240
local eyeDebuff = 'modifier_item_third_eyes_debuff'
local eyeWaitTime = 0.35

-- 只在共同前缀未买完时观察己方受压。法术来向与自身失血同窗才计入魔法承压。
function H.ObservePressure(bot)
    local s = bot.THD_UtsuhoPressure or {}
    bot.THD_UtsuhoPressure = s
    local now = DotaTime()
    if s.nextAt and now < s.nextAt then return end
    s.nextAt = now + 0.45
    if not bot:IsAlive() then s.hp=nil; s.magicUntil=nil; return end
    if bot:IsSilenced() or bot:IsRooted() or bot:IsStunned() or bot:IsHexed() then s.control=true end
    local hp = bot:GetHealth()
    local lost = math.max(0,(s.hp or hp)-hp)
    s.hp = hp
    local seenMagic = false
    for _,p in pairs(bot:GetIncomingTrackingProjectiles() or {}) do
        if not p.is_attack and p.ability and not p.ability:IsNull() and p.caster and not p.caster:IsNull()
        and p.caster:GetTeam()~=bot:GetTeam() and p.ability:GetDamageType()==DAMAGE_TYPE_MAGICAL then seenMagic=true; break end
    end
    if not seenMagic then
        for _,u in ipairs(bot:GetNearbyHeroes(1300,true,BOT_MODE_NONE)) do
            if C.Valid(u) and u:IsCastingAbility() and u:IsFacingLocation(bot:GetLocation(),25) then
                local a=u:GetCurrentActiveAbility()
                if a and not a:IsNull() and a:GetDamageType()==DAMAGE_TYPE_MAGICAL
                and C.Distance(bot,u)<=math.max(a:GetCastRange(),a:GetAOERadius())+150 then seenMagic=true; break end
            end
        end
    end
    if seenMagic then s.magicUntil=now+1.2 end
    if lost>0 and bot:WasRecentlyDamagedByAnyHero(1.5) then
        s.total=(s.total or 0)+lost
        if now < (s.magicUntil or -1000) then s.magic=(s.magic or 0)+lost end
    end
end

function H.ChooseOrder(bot,build)
    local tank = Profile.IsFrontline(bot)
    local route = tank and build.frontline or build
    local items = {}
    for i=4,#route.purchase do table.insert(items,route.purchase[i]) end
    local s = bot.THD_UtsuhoPressure or {}
    if tank then
        local magicPressure=(s.magic or 0)>bot:GetMaxHealth()*0.25 and s.magic>(s.total or 0)*0.5
        if magicPressure then
            table.insert(items,3,table.remove(items,6)) -- 隙间、法轮之后，镜可提前到阳伞前。
        end
    elseif s.control then
        -- 万宝槌后固定合隙间；受控只调整之后的玉枝与龙星。
        items[2],items[3]=items[3],items[2]
    end
    return route,items
end

local function LaneCreeps(c)
    if not c.s.waveAt or c.now-c.s.waveAt>=0.25 then
        c.s.wave=c.bot:GetNearbyLaneCreeps(1450,true)
        c.s.waveAt=c.now
    end
    return c.s.wave
end

local function NovaRemaining(bot,now)
    local index=bot:GetModifierByName(novaBuff)
    if index and index>=0 then
        local remaining=bot:GetModifierRemainingDuration(index)
        if remaining>0 then return remaining end
        -- 剩余时间可能先报零。只要本体仍有读秒状态，就守到实际引爆。
        return math.max(0.03,(bot.THD_Initial.novaAt or now)-now)
    end
    return 0
end

local function SetHeat(c,w,on,inChannel,shortBurst)
    if not w or not C.Ready(c,w,inChannel) then return false end
    if on then
        local tick=w:GetSpecialValueInt('damage')
        local radius=w:GetSpecialValueInt('radius')
        for _,u in ipairs(c.allies) do
            -- Q灼烧和E临爆只短开，短窗只看空自己的血线；长时间辐射仍照顾队友。
            if (not shortBurst or u==c.bot) and C.Valid(u) and C.Distance(c.bot,u)<=radius and not u:IsInvulnerable()
            and (u:GetHealth()<=tick*2 or C.HP(u)<0.18 and C.Pressured(c,u)) then on=false; break end
        end
    end
    if w:GetToggleState()==on or c.now<(c.s.nextHeatOrder or -1000) then return false end
    if C.Cast(c,w,'none',nil,nil,inChannel) then
        c.s.nextHeatOrder=c.now+0.15
        return true
    end
    return false
end

local function SolarUnits(c,r)
    local reach=r:GetCastRange()+r:GetSpecialValueInt('radius')
    if reach<=1599 then return c.enemies,c.allies end
    if c.s.solarScanAt and c.now-c.s.solarScanAt<0.23 then return c.s.solarEnemies,c.s.solarAllies end
    -- 二三级太阳外沿超出附近单位API上限；只检查可见英雄，不扫描兵线或野怪。
    local enemies,allies={},{}
    for _,u in ipairs(GetUnitList(UNIT_LIST_ENEMY_HEROES)) do
        if C.Enemy(u) and C.Distance(c.bot,u)<=reach then enemies[#enemies+1]=u end
    end
    for _,u in ipairs(GetUnitList(UNIT_LIST_ALLIED_HEROES)) do
        if C.Valid(u) and not u:IsIllusion() and C.Distance(c.bot,u)<=reach+1000 then allies[#allies+1]=u end
    end
    c.s.solarScanAt,c.s.solarEnemies,c.s.solarAllies=c.now,enemies,allies
    return enemies,allies
end

local function SolarPoint(c,r)
    if c.retreat or C.HP(c.bot)<0.38 then return nil end
    local origin=c.bot:GetLocation()
    if C.HP(c.bot)<0.55 and C.Pressured(c,c.bot) then return nil end
    local range,radius=r:GetCastRange(),r:GetSpecialValueInt('radius')
    local targets={}
    local enemies,allies=SolarUnits(c,r)
    for _,u in ipairs(enemies) do
        if C.Enemy(u) and not u:IsMagicImmune() and C.Distance(c.bot,u)<range+radius-70 then
            targets[#targets+1]={unit=u,point=C.Predict(u,0.3)}
        end
    end
    local best, bestScore, bestStable=nil,0,false
    -- 落点可以比敌人更近；同时考虑两人的中点，射程外沿也能用牵引圈覆盖。
    local function Consider(point)
        local delta=point-origin
        if delta:Length2D()>range-12 then point=origin+delta:Normalized()*(range-12) end
        if not IsLocationVisible(point) then return end
        local count,close,score,held,follow,key=0,0,0,false,false,false
        for _,t in ipairs(targets) do
            local distance=(t.point-point):Length2D()
            if distance<=radius-65 then
                count=count+1
                score=score+1-distance/(radius*2)
                if distance<=radius*0.6 then close=close+1 end
                local u=t.unit
                held=held or u:IsStunned() or u:IsRooted()
                for _,ally in ipairs(allies) do
                    if ally~=c.bot and C.Valid(ally) and C.Distance(ally,u)<=math.max(450,ally:GetAttackRange())+ally:GetCurrentMovementSpeed()*1.6 then
                        follow=true
                        key=key or u:GetAttackTarget()==ally or ally:GetAttackTarget()==u or (u==c.target and c.engage)
                    end
                end
            end
        end
        if score>bestScore and (held or follow and (count>=2 or key)) then
            best,bestScore,bestStable=point,score,held or close>=2
        end
    end
    for i,t in ipairs(targets) do
        Consider(t.point)
        for j=i+1,#targets do
            if (t.point-targets[j].point):Length2D()<radius*1.75 then Consider((t.point+targets[j].point)*0.5) end
        end
    end
    return best,bestStable,targets
end

local solarInterrupts={
    npc_dota_hero_tidehunter='tiny_toss',
    npc_dota_hero_viper='ability_thdots_medicine04',
    npc_dota_hero_omniknight='ability_thdots_kisume01',
}

local function SolarThreatRange(bot,u)
    if u:IsStunned() or u:IsHexed() or u:IsNightmared() then return 0 end
    local reach=0
    if not u:IsSilenced() then
        -- 原生估值不一定认识自定义控制。对复盘中的三个施法者检查可见技能，萃香按抓人半径算。
        local name=solarInterrupts[u:GetUnitName()]
        local a=name and u:GetAbilityByName(name)
        if a and not a:IsNull() and not a:IsHidden() and a:IsActivated() and a:GetLevel()>0 and a:IsFullyCastable() then
            reach=name=='tiny_toss' and a:GetSpecialValueInt('grab_radius') or a:GetCastRange()
        end
        if name=='ability_thdots_medicine04' and bot:HasModifier('modifier_ability_thdots_medicine01_debuff') then
            local q=u:GetAbilityByName('ability_thdots_medicine01')
            if q and not q:IsNull() and q:GetLevel()>0 and q:IsFullyCastable() then reach=math.max(reach,q:GetCastRange()) end
        end
        if u:GetStunDuration(true)>0 or u:HasSilence(true) then reach=math.max(reach,math.min(600,math.max(300,u:GetAttackRange()))) end
    end
    if not u:IsDisarmed() and u:HasMinistunOnAttack() then reach=math.max(reach,300,u:GetAttackRange()) end
    local closing=u:IsRooted() and 0 or math.min(220,u:GetCurrentMovementSpeed()*0.65)
    return math.max(350,reach>0 and reach+closing or 0)
end

local function SolarThreat(c,point)
    local threat,overlap=nil,0
    for _,u in ipairs(c.enemies) do
        if C.Enemy(u) then
            local inside=SolarThreatRange(c.bot,u)-GetUnitToLocationDistance(u,point)
            if inside>overlap then threat,overlap=u,inside end
        end
    end
    return threat,overlap
end

local function PrepareSolarStep(c,r,center,targets,threat,overlap)
    local s,bot=c.s,c.bot
    if s.solarStep and s.solarStep.threat==threat and c.now<s.solarStep.untilAt then
        if SolarThreat(c,s.solarStep.point) then s.solarStep=nil end
        return
    end
    s.solarStep=nil
    if c.towerExit or c.holdNovaQ or c.now<=(s.burstQUntil or -1000) or c.now<(s.nextSolarStep or -1000) then return end
    local origin=bot:GetLocation()
    local delta=origin-threat:GetLocation()
    local travel=overlap+64
    if delta:Length2D()<1 or travel>math.min(320,bot:GetCurrentMovementSpeed()*0.9) then return end
    local step=origin+delta:Normalized()*travel
    if not C.Safe(c,step,true) or not Geometry.ValidateLocalTerrainSegment(origin,step,true) or SolarThreat(c,step) then return end
    local radius=r:GetSpecialValueInt('radius')
    for _,t in ipairs(targets) do
        if Geometry.Distance(t.point,center)<=radius-65 and Geometry.Distance(t.point,step)<=r:GetCastRange()+radius-70 then
            -- 退一步仍够得到原团战目标才接管；到位后重新选圈，绝不从旧落点直接开大。
            s.solarStep={threat=threat,target=t.unit,point=step,untilAt=c.now+1}
            s.nextSolarStep=c.now+1.3
            return
        end
    end
end

function H.SolarMove(bot,issue)
    local s=bot.THD_Initial
    local step=s and s.solarStep
    if not step then return false end
    if not bot:IsAlive() or DotaTime()>=step.untilAt then s.solarStep=nil; return false end
    local c=C.Context(bot)
    local r=C.Ability(c,R)
    local travel=Geometry.Distance(bot:GetLocation(),step.point)
    if c.retreat or J.IsTowerEscapeActive(bot) or bot:IsRooted()
    or not C.Ready(c,r) or not C.Enemy(step.target) or not C.Enemy(step.threat)
    or C.Distance(bot,step.threat)>=SolarThreatRange(bot,step.threat)
    or GetUnitToLocationDistance(step.target,step.point)>r:GetCastRange()+r:GetSpecialValueInt('radius')-70
    or travel<=32 or travel>320 or not C.Safe(c,step.point,true)
    or not Geometry.ValidateLocalTerrainSegment(bot:GetLocation(),step.point,true) then s.solarStep=nil; return false end
    if Inventory.IsCastConfirmationPending(bot) or Actions.Protected(bot,'initial') then return false end
    if H.TowerRetreat(bot,issue,c,step.point) then s.solarStep=nil; return false,true end
    if issue then Actions.Move(bot,step.point,32,'move',false,'utsuho_solar_step') end
    return true
end

local function RememberQ(c,q,target)
    c.s.qStep,c.s.burstTarget,c.s.windupQOnly=nil,nil,nil
    c.s.eyeWait=nil
    if c.s.eyeMark then c.s.eyeMark.qUntil=nil end
    c.s.burning=target
    -- 从发单计时，给最后一次灼烧留出结算余量。
    c.s.burnUntil=c.now+q:GetCastPoint()+q:GetSpecialValueFloat('duration')+0.30
end

local function Interrupt(c)
    local q=C.Ability(c,Q)
    if C.Interrupt(c,q,'entity') then
        RememberQ(c,q,c.s.lastCast.target)
        return true
    end
end

function H.Emergency(c)
    H.TowerRetreat(c.bot,false,c)
    local fire=c.bot.THD_UtsuhoTowerFire
    c.towerExit=fire and fire.zones~=nil
    c.novaRemaining=NovaRemaining(c.bot,c.now)
    if not c.towerExit and c.novaRemaining>0 and c.novaRemaining<=novaLookAhead then
        local moving,exiting,setup=H.NovaMove(c.bot,false,c)
        if exiting then c.towerExit=true elseif moving and not setup then c.nova=c.s.novaMove end
    end
    fire=c.bot.THD_UtsuhoTowerFire
    if c.towerExit and fire and (fire.glyphExit or fire.lockedMid) then
        c.s.solarStep=nil
        SetHeat(c,C.Ability(c,W),false,false)
        return true
    end
    -- 预留普通 Q 时仍可应急。末三秒确认追炸后，走位短暂交还也要留 Q 到爆后。
    c.holdNovaQ=c.novaRemaining>0 and c.s.burstTarget~=nil and not c.s.windupQOnly
    if not c.holdNovaQ and Interrupt(c) then return true end
    local r=C.Ability(c,R)
    if not C.Ready(c,r) then return false end
    if c.s.solarCheck and c.now<c.s.solarCheck then return false end
    c.s.solarCheck=c.now+0.15
    local point,stable,targets=SolarPoint(c,r)
    if not point then c.s.solarStep=nil; return false end
    local threat,overlap=SolarThreat(c,c.bot:GetLocation())
    if threat then
        PrepareSolarStep(c,r,point,targets,threat,overlap)
        return false
    end
    c.s.solarStep=nil
    if stable and c.now>(c.s.sunPrepared or -1000) then
        local item=C.Item(c,'item_dragon_star') or (C.Pressured(c,c.bot) and C.Item(c,'item_esdw'))
        if item and C.Cast(c,item,'none') then c.s.qStep=nil; c.s.sunPrepared=c.now+0.8; return true end
    end
    if C.Cast(c,r,'location',point) then
        local sun={point=point,radius=r:GetSpecialValueInt('radius'),targets={}}
        for _,t in ipairs(targets) do
            if (t.point-point):Length2D()<=sun.radius then sun.targets[t.unit]=t.unit:GetPlayerID() end
        end
        c.s.sun=sun
        c.s.novaMove,c.s.qStep=nil,nil
        return true
    end
    return false
end

function H.Lifecycle(c)
    local r=C.Ability(c,R)
    if not r or not r:IsChanneling() then return end
    local sun=c.s.sun
    if not sun then return end
    if C.HP(c.bot)<0.22 and C.Pressured(c,c.bot) then
        C.Stop(c); c.s.sun=nil; return
    end
    if c.now>=(sun.nextCheck or -1000) then
        sun.nextCheck=c.now+0.15
        local enemies=SolarUnits(c,r)
        for _,u in ipairs(enemies) do
            if not sun.targets[u] and C.Enemy(u) and GetUnitToLocationDistance(u,sun.point)<=sun.radius then
                sun.targets[u]=u:GetPlayerID()
            end
        end
        -- 圈内消失仍可能被牵引。只凭公开阵亡或可见的明确离圈剔除，圈边给转向留一点余地。
        for u,id in pairs(sun.targets) do
            if not u:IsNull() and u:CanBeSeen() then
                if not u:IsAlive() or (GetUnitToLocationDistance(u,sun.point)>sun.radius+65
                and (C.Predict(u,0.3)-sun.point):Length2D()>sun.radius) then sun.targets[u]=nil end
            elseif id>=0 and not IsHeroAlive(id) then
                sun.targets[u]=nil
            end
        end
        if not next(sun.targets) then C.Stop(c); c.s.sun=nil; return end
    end
    -- W 的 IGNORE_CHANNEL 允许在太阳引导中增伤。沿用原引导句柄，不清队列。
    SetHeat(c,C.Ability(c,W),true,true)
end

-- E 追英雄时允许空承受一塔；其他塔沿用浅追预算。深度从塔的攻击边沿向内计。
local innerTower={startHP=0.70,exitHP=0.50,depth=180}
local firstTowerDamage={startHP=0.60,exitHP=0.35,depth=360}
local firstTowerFrontline={startHP=0.55,exitHP=0.30,depth=450}
local towerHitGap,towerExitMargin=1.6,96
local baseTowerIds={TOWER_BASE_1,TOWER_BASE_2}

local function AttackStep(bot,origin)
    local ahead=bot:GetExtrapolatedLocation(0.75) or origin
    if Geometry.Distance(origin,ahead)>1 or bot:GetActiveMode()~=BOT_MODE_ATTACK then return ahead end
    -- 刚转入普通进攻时可能尚无位移，只看追到自身普攻射程所需的第一步。
    local target=bot:GetAttackTarget() or bot:GetTarget()
    if not C.Valid(target) or target:GetTeam()==bot:GetTeam() then return origin end
    local delta=target:GetLocation()-origin
    local gap=delta:Length2D()-bot:GetAttackRange()-bot:GetBoundingRadius()-target:GetBoundingRadius()
    if gap<=0 then return origin end
    return origin+delta:Normalized()*math.min(gap,bot:GetCurrentMovementSpeed()*0.75)
end

local function BaseEntryZones(bot,origin,step,context,now)
    -- 复用技能入口的 0.15 秒附近塔缓存；锁定和行进方向在每次决策时重新核对。
    local s=bot.THD_Initial
    local towers=context and context.towers or s and s.scanAt and now-s.scanAt<0.15 and s.towers or C.Context(bot).towers
    local mid
    for _,tower in ipairs(towers) do
        if C.Valid(tower) and tower:GetUnitName():find('_tower3_mid$',1) and tower:GetAttackTarget()==bot then mid=tower; break end
    end
    if not mid then return nil end
    step=step or AttackStep(bot,origin)
    local zones,seen={},{}
    local crossing=false
    local function AddBase(tower)
        if not tower or seen[tower] or tower:IsNull() or not tower:IsAlive() then return end
        local center=tower:GetLocation()
        if not center then return end
        -- 基地塔位固定。失去视野时按地图 KV 的 700 射程预留碰撞余量，不读不可见塔的动态属性。
        local radius=700+towerExitMargin
        if tower:CanBeSeen() then radius=tower:GetAttackRange()+tower:GetBoundingRadius()+bot:GetBoundingRadius() end
        zones[#zones+1]={tower=tower,center=center,radius=radius}
        seen[tower]=true
        if Geometry.SegmentDistanceToPoint(origin,step,center)<=radius then crossing=true end
    end
    for _,tower in ipairs(towers) do
        if C.Valid(tower) and tower:GetUnitName():find('_tower4$',1) then AddBase(tower) end
    end
    if #zones<2 then
        for _,id in ipairs(baseTowerIds) do AddBase(GetTower(GetOpposingTeam(),id)) end
    end
    if crossing then return zones,mid end
end

local function ObserveExitTowers(bot,fire,context,origin,now,continuedHits)
    -- 撤离途中可能换塔接火。只定期补充附近塔，已知塔失去视野时保留最后可见的位置。
    if now>=(fire.nextTowerScan or -1000) then
        local towers=(context or C.Context(bot)).towers
        for _,tower in ipairs(towers) do
            if not fire.known[tower] and C.Valid(tower) then
                local zone={tower=tower,center=tower:GetLocation(),radius=tower:GetAttackRange()}
                fire.known[tower]=zone
                fire.zones[#fire.zones+1]=zone
                if fire.routeZones then fire.nextPlan=now end
            end
        end
        fire.nextTowerScan=now+0.25
    end
    local depth,locked=0,false
    for i=#fire.zones,1,-1 do
        local zone=fire.zones[i]
        local tower=zone.tower
        local gone=tower:IsNull()
        local visible=not gone and tower:CanBeSeen()
        if gone or visible and not tower:IsAlive() then
            fire.known[tower]=nil
            table.remove(fire.zones,i)
        else
            local distance=Geometry.Distance(origin,zone.center)
            depth=math.max(depth,zone.radius+towerExitMargin-distance)
            if visible then
                zone.targetedBot=tower:GetAttackTarget()==bot
                locked=locked or zone.targetedBot
            end
            -- 射程只是估算。仍被该塔锁定，或丢失该塔视野后仍连续中弹，就从当前位置继续向外走。
            zone.effectiveRadius=nil
            if zone.targetedBot and (visible or continuedHits) then
                zone.effectiveRadius=math.max(zone.radius,distance)
            end
        end
    end
    return depth,locked
end

local function InFortifiedBaseRange(bot,context)
    -- 塔防分裂攻击可以打到主目标以外的英雄；只看可见基地塔的塔防和空自己的实际中弹。
    for _,tower in ipairs((context or C.Context(bot)).towers) do
        if C.Valid(tower) and tower:GetUnitName():find('_tower4$') and tower:HasModifier('modifier_fountain_glyph')
        and C.Distance(bot,tower)<=tower:GetAttackRange()+tower:GetBoundingRadius()+bot:GetBoundingRadius() then return true end
    end
    return false
end

-- 中三塔锁人且下一步要进基地塔时提前接管；其他位置沿用实际中弹和血线门槛。
function H.TowerRetreat(bot,issue,context,step)
    local fire=bot.THD_UtsuhoTowerFire
    if not bot:IsAlive() or not Profile.IsDamage(bot) then bot.THD_UtsuhoTowerFire=nil; return false end
    local now,origin=DotaTime(),bot:GetLocation()
    local baseZones,lockedMid
    if not (fire and fire.lockedMid) then baseZones,lockedMid=BaseEntryZones(bot,origin,step,context,now) end
    local age=bot:TimeSinceDamagedByTower()
    local recent=age>=0 and age<=towerHitGap
    if not (fire and fire.zones) and not recent and not baseZones then
        bot.THD_UtsuhoTowerFire=nil
        return false
    end
    if not fire then fire={hits={}}; bot.THD_UtsuhoTowerFire=fire end
    local hits=fire.hits
    if recent then
        local hitAt=now-age
        if not hits[#hits] or hitAt>hits[#hits].at+0.1 then
            if #hits==3 then table.remove(hits,1) end
            hits[#hits+1]={at=hitAt,health=bot:GetHealth()}
        end
    end
    local continuedHits=recent and #hits>=2 and hits[#hits].at-hits[#hits-1].at<=towerHitGap
    if continuedHits and not fire.glyphExit and InFortifiedBaseRange(bot,context) then
        fire.glyphExit=true
        if bot.THD_Initial then bot.THD_Initial.novaMove,bot.THD_Initial.novaSetup=nil,nil end
    end
    if baseZones then
        fire.zones,fire.known=fire.zones or {},fire.known or {}
        for _,zone in ipairs(baseZones) do
            local known=fire.known[zone.tower]
            if known then
                known.radius=zone.radius
            else
                fire.known[zone.tower]=zone
                fire.zones[#fire.zones+1]=zone
            end
        end
        fire.lockedMid,fire.point,fire.nextPlan,fire.nextTowerScan=lockedMid,nil,now,now
        if bot.THD_Initial then bot.THD_Initial.novaMove,bot.THD_Initial.novaRefreshAt=nil,nil end
    elseif not fire.zones then
        if not fire.glyphExit then
            if #hits<3 or now-hits[1].at>3 then return false end
            local losingHealth=hits[1].health-bot:GetHealth()>=bot:GetMaxHealth()*0.10
            if C.HP(bot)>firstTowerDamage.startHP and not (losingHealth and bot:WasRecentlyDamagedByAnyHero(2)) then return false end
        end
        fire.zones,fire.known={},{}
    end
    local depth,locked=ObserveExitTowers(bot,fire,context,origin,now,continuedHits)
    if not fire.bestDepth or depth<=fire.bestDepth-64 then
        fire.bestDepth,fire.deadline=depth,now+8
    end
    -- 出圈或八秒无进展只在塔火已停时交还。一次孤立的尾弹不足以单独续追。
    if not locked and not continuedHits and (depth<=0 or now>=fire.deadline
    or fire.glyphExit and not fire.lockedMid and not InFortifiedBaseRange(bot,context)) then
        bot.THD_UtsuhoTowerFire=nil
        return false
    end
    if bot.THD_Initial then bot.THD_Initial.qStep=nil end
    if bot:IsRooted() or bot:IsStunned() or bot:IsHexed() or Inventory.IsCastConfirmationPending(bot)
    or Actions.Protected(bot,'initial') then return fire.lockedMid~=nil or fire.glyphExit==true end
    -- 塔仍锁人时，走完上一段就接下一段。新增塔圈挡住旧路也立即换路，空搜索仍按间隔重试。
    if fire.point and (Geometry.Distance(origin,fire.point)<=32
    or not Geometry.ValidateMovementSegment(origin,fire.point,fire.routeZones or fire.zones,towerExitMargin,true)) then
        fire.nextPlan=now
    end
    if now>=(fire.nextPlan or -1000) then
        local fountain=J.GetTeamFountain()
        fire.routeZones=nil
        local point=Geometry.FindDirectEscapePoint(origin,fountain,fire.zones,towerExitMargin)
        if not point or not Geometry.ValidateLocalTerrainSegment(origin,point,false) then
            point=Geometry.FindRecoveryStep(origin,fountain,fire.zones,towerExitMargin,nil,true)
        end
        if not point and fire.lockedMid then
            -- 身后就是中三塔时，允许短暂靠近已在打自己的中塔绕出，基地塔和其他塔的禁入仍生效。
            local otherTowers={}
            for _,zone in ipairs(fire.zones) do
                if zone.tower~=fire.lockedMid then otherTowers[#otherTowers+1]=zone end
            end
            local stepOut=Geometry.FindRecoveryStep(origin,fountain,otherTowers,towerExitMargin,nil,true)
            if stepOut and Geometry.Distance(stepOut,fountain)<Geometry.Distance(origin,fountain) then
                point,fire.routeZones=stepOut,otherTowers
            end
        end
        fire.point,fire.nextPlan=point,now+0.25
    end
    if not fire.point then
        if not fire.lockedMid and not fire.glyphExit then return false end
        -- 正在换路时先收掉向内的旧订单，下一次规划继续找能走出的短步。
        if issue and not fire.stopped then bot:Action_ClearActions(true); fire.stopped=true end
        return true
    end
    fire.stopped=nil
    if issue then Actions.Move(bot,fire.point,64,'move',false,'utsuho_tower_exit') end
    return true
end

local function CanTankNovaTower(c,tower,depth,remaining)
    local building=Buildings.GetManagedBuildingInfo(tower)
    -- 自定义替换塔可能没有原生建筑句柄，按地图 KV 的一塔单位名补认。
    local first=building and building.tier==1 or not building and tower:GetUnitName():find('_tower1_',1,true)~=nil
    local limits=innerTower
    if first then
        limits=Profile.IsFrontline(c.bot) and firstTowerFrontline or firstTowerDamage
    elseif remaining>2.5 then
        return false
    end
    if depth>limits.depth or C.HP(c.bot)<limits.startHP then return false end
    local attack,interval=tower:GetAttackDamage(),tower:GetSecondsPerAttack()
    if not attack or attack<=0 or not interval or interval<=0 then return false end
    local exitTime=(depth+80)/math.max(1,c.bot:GetCurrentMovementSpeed())
    local shots=1+math.ceil((remaining+exitTime)/interval)
    local damage=c.bot:GetActualIncomingDamage(attack*shots,DAMAGE_TYPE_PHYSICAL)
    return c.bot:GetHealth()-damage>=c.bot:GetMaxHealth()*limits.exitHP
end

local function HeroStepSafe(c,origin,point,novaRemaining)
    if not Geometry.ValidateLocalTerrainSegment(origin,point,true)
    or C.Count(c.enemies,point,750)>C.Count(c.allies,point,850) then return false end
    local exposed=false
    for _,tower in ipairs(c.towers) do
        if C.Valid(tower) then
            local depth=tower:GetAttackRange()+32-Geometry.SegmentDistanceToPoint(origin,point,tower:GetLocation())
            if depth>=0 then
                if not novaRemaining or exposed or not CanTankNovaTower(c,tower,depth,novaRemaining) then return false end
                exposed=true
            end
        end
    end
    return true
end

local function NovaHeroMove(c,u,remaining,radius)
    if not C.Enemy(u) or u:IsMagicImmune() then return nil end
    local origin=c.bot:GetLocation()
    local current=C.Distance(c.bot,u)
    local setup=remaining>novaCloseIn
    if not setup and current>1599 then return nil end
    local delay=math.min(remaining,0.65)
    local prediction=Motion.Predict(c.bot,u,delay)
    local committed=c.s.burstTarget==u and not c.s.windupQOnly
    local aim=prediction and prediction.point or committed and u:GetLocation()
    if not aim then return nil end
    local delta=aim-origin
    local distance=delta:Length2D()
    local speed=c.bot:GetCurrentMovementSpeed()
    -- 可达性用来选人。末三秒已经开始追，就沿可见目标续跟，不因一次外撤预测交还普攻。
    local extra=setup and math.min(novaSetupDistance,speed*(remaining-novaCloseIn)) or 0
    if not committed and distance>radius+speed*math.min(remaining,novaCloseIn)+extra then return nil end
    local escaping=distance>current+math.max(3,delay*35)
    local secure=not escaping and math.max(current,distance)<=radius*0.35
    -- 以约180距离贴身，目标外撤就续跟；只在内圈站稳或到达安全边沿时停步等爆。
    local point=origin
    if not secure and distance>1 then
        local travel=math.max(0,distance-radius*0.30)
        if escaping then travel=math.max(travel,(aim-u:GetLocation()):Length2D()) end
        point=origin+delta:Normalized()*math.min(travel,distance,speed*math.min(remaining,0.75))
    end
    local safe=HeroStepSafe(c,origin,point,remaining)
    if committed and not safe and (point-origin):Length2D()>1 then
        point=origin+(point-origin)*0.5
        safe=HeroStepSafe(c,origin,point,remaining)
    end
    if not safe then
        -- 对手退入塔下时，可站在安全边沿等爆；不为追进内圈硬闯。
        local canWait=current<=radius-45 and distance<=radius-45 and HeroStepSafe(c,origin,origin,remaining)
        if not canWait then return nil end
        point=origin
    end
    return {point=point,target=u,hero=true,hold=secure or not safe}
end

local function NovaPosition(c,remaining,radius,previous)
    local focus=c.s.burstTarget or previous and previous.hero and previous.target
    if focus then
        local held=NovaHeroMove(c,focus,remaining,radius)
        if held then return held end
    end
    local best,bestScore=nil,-math.huge
    local wave=LaneCreeps(c)
    for _,u in ipairs(c.enemies) do
        local move=u~=focus and NovaHeroMove(c,u,remaining,radius)
        if move then
            local score=math.min(8,C.Count(wave,move.point,radius-30))*2-C.Distance(c.bot,u)/100
            if score>bestScore then best,bestScore=move,score end
        end
    end
    if remaining>novaCloseIn then
        -- 五秒窗内多走的一小步有时能接到附近 API 上限外的英雄，只在本地没有可追目标时补查可见名单。
        local reach=radius+c.bot:GetCurrentMovementSpeed()*novaCloseIn+novaSetupDistance
        if not best and not c.retreat and reach>1599 then
            for _,u in ipairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
                local distance=C.Distance(c.bot,u)
                if distance>1599 and distance<=reach then
                    local move=NovaHeroMove(c,u,remaining,radius)
                    if move then best,reach=move,distance end
                end
            end
        end
        return best
    end
    if best or c.retreat then return best end
    -- 炸兵只用最后三秒，沿用保守塔距，避免为了补兵进塔。
    local origin=c.bot:GetLocation()
    for _,u in ipairs(wave) do
        if C.Valid(u) and not u:IsInvulnerable() and not u:IsMagicImmune() then
            local delta=C.Predict(u,math.min(remaining,1))-origin
            local travel=math.max(0,delta:Length2D()-radius+100)
            if travel<=c.bot:GetCurrentMovementSpeed()*math.max(0,remaining-0.15) then
                local point=origin
                if travel>0 then point=origin+delta:Normalized()*travel end
                if C.Safe(c,point,true) and (travel<=180 or C.Safe(c,origin+(point-origin)*0.5,true)) then
                    local score=math.min(8,C.Count(wave,point,radius-30))*2-travel/300
                    if score>bestScore then
                        bestScore=score
                        best={point=point,target=u,attack=travel<=40 and C.Distance(c.bot,u)<=c.bot:GetAttackRange()}
                    end
                end
            end
        end
    end
    return best
end

local function NovaSetupMove(c,move,remaining,radius,issue)
    local bot,s=c.bot,c.s
    if not move or not move.hero or not C.Enemy(move.target) or move.target:IsMagicImmune()
    or c.retreat or bot:GetActiveMode()==BOT_MODE_RETREAT or C.HP(bot)<0.70 or bot:WasRecentlyDamagedByTower(2)
    or (s.qStep and c.now<=s.qStep.untilAt) or (s.solarStep and c.now<s.solarStep.untilAt) then return false end
    local origin,target=bot:GetLocation(),move.target:GetLocation()
    local distance=Geometry.Distance(origin,target)
    if distance<=radius then return false end
    local setup=s.novaSetup
    if not setup then
        local speed=bot:GetCurrentMovementSpeed()
        local ahead=bot:GetExtrapolatedLocation(0.45) or origin
        if distance<=radius+speed*(novaCloseIn-0.6) and Geometry.Distance(ahead,target)<distance+40 then return false end
        local delta=move.point-origin
        local length=delta:Length2D()
        local travel=math.min(novaSetupDistance,length,speed*(remaining-novaCloseIn))
        if travel<32 then return false end
        local point=origin+delta:Normalized()*travel
        if not HeroStepSafe(c,origin,point) then return false end
        setup={target=move.target,point=point}
        s.novaSetup=setup
    end
    if setup.done or setup.target~=move.target then return false end
    local travel=Geometry.Distance(origin,setup.point)
    if travel<=32 or travel>novaSetupDistance+1 then setup.done=true; return false end
    if Geometry.Distance(setup.point,target)>=distance or not HeroStepSafe(c,origin,setup.point) then return false end
    if H.TowerRetreat(bot,issue,c,setup.point) then return false,true end
    if issue then Actions.Move(bot,setup.point,32,'move',false,'utsuho_nova_setup') end
    return true,false,true
end

function H.NovaMove(bot,issue,context)
    local s=bot.THD_Initial
    if not s then s={}; bot.THD_Initial=s end
    local now=DotaTime()
    local alive=bot:IsAlive()
    local remaining=alive and (context and context.novaRemaining or NovaRemaining(bot,now)) or 0
    if remaining<=0 or remaining>novaLookAhead then
        s.novaMove,s.novaRefreshAt,s.novaHolding,s.novaSetup=nil,nil,nil,nil
        if not alive or remaining>0 or now>(s.burstQUntil or -1000) then s.burstTarget,s.windupQOnly=nil,nil end
        return false
    end
    local hp=C.HP(bot)
    if (bot.THD_UtsuhoTowerFire and bot.THD_UtsuhoTowerFire.zones)
    or bot:IsRooted() or bot:IsStunned() or bot:IsHexed() or bot:IsChanneling() or hp<=0.45
    or (bot:GetActiveMode()==BOT_MODE_RETREAT and hp<0.70)
    or J.IsSeriouslyRetreating(bot) or J.IsTowerEscapeActive(bot) then
        s.novaMove,s.novaRefreshAt,s.novaHolding=nil,nil,nil
        return false
    end
    if Inventory.IsCastConfirmationPending(bot) or Actions.Protected(bot,'initial') then return false end
    -- 走位由模式自行刷新，不依赖技能 Think 是否因开 W、出 Q 或装备提前返回。
    if now>=(s.novaRefreshAt or -1000) then
        context=context or C.Context(bot)
        local radius=bot:GetAbilityByName(E):GetSpecialValueInt('radius')
        s.novaMove=NovaPosition(context,remaining,radius,s.novaMove)
        s.novaRefreshAt=now+0.14
        if remaining>novaCloseIn then s.novaRefreshAt=math.min(s.novaRefreshAt,now+remaining-novaCloseIn) end
    end
    local move=s.novaMove
    -- 爆前五至三秒最多向安全落点补一步，不登记追炸或提前锁 Q。
    if remaining>novaCloseIn then
        if not move then return false end
        return NovaSetupMove(context or C.Context(bot),move,remaining,bot:GetAbilityByName(E):GetSpecialValueInt('radius'),issue)
    end
    if not move or not C.Valid(move.target) or move.target:IsInvulnerable() or move.target:IsMagicImmune()
    or move.hero and (not C.Enemy(move.target) or C.Distance(bot,move.target)>1599) then
        s.novaHolding=nil
        return false
    end
    -- 直接检查这次 E 真要走的线段，转向首帧不依赖上一帧的速度预测。
    if not move.hold and H.TowerRetreat(bot,issue,context,move.point) then return false,true end
    -- 记住本次已承诺的追炸；退让、炸兵或短暂失去目标不会释放 Q。
    if move.hero then
        s.burstTarget,s.burstQUntil,s.qStep,s.windupQOnly=move.target,now+remaining+1.2,nil,nil
    end
    if issue and now>=(s.nextNovaOrder or -1000) then
        s.nextNovaOrder=now+0.14
        if move.hold then
            if not s.novaHolding then bot:Action_MoveToLocation(bot:GetLocation()) end
        elseif move.attack and C.Distance(bot,move.target)<=bot:GetAttackRange() then
            if bot:GetAttackTarget()~=move.target or bot:GetCurrentActionType()~=BOT_ACTION_TYPE_ATTACK then
                bot:Action_AttackUnit(move.target,true)
            end
        else
            bot:Action_MoveToLocation(move.point)
        end
        s.novaHolding=move.hold
    end
    return true
end

local function ManaReserve(c,r)
    if #c.enemies>0 and r and r:GetLevel()>0 and r:GetCooldownTimeRemaining()<=3 then return r:GetManaCost() end
    return 0
end

local function QInRange(c,q,preferred,scan)
    if C.Enemy(preferred) and not preferred:IsMagicImmune() and C.Range(c,q,preferred) then return preferred end
    if scan then
        local best,nearest=nil,q:GetCastRange()
        for _,u in ipairs(c.enemies) do
            if C.Enemy(u) and not u:IsMagicImmune() then
                local distance=C.Distance(c.bot,u)
                if distance<=nearest then best,nearest=u,distance end
            end
        end
        return best
    end
end

local function QLeavingRange(c,q,target)
    local distance=C.Distance(c.bot,target)
    local delay=q:GetCastPoint()+0.15
    if distance+target:GetCurrentMovementSpeed()*delay<q:GetCastRange()-10 then return false end
    local prediction=Motion.Predict(c.bot,target,delay)
    if not prediction then return false end
    local future=GetUnitToLocationDistance(c.bot,prediction.point)
    return future>distance+3 and future>=q:GetCastRange()-10
end

local function QUrgency(c,q,target)
    if not target then return false,false end
    local lethal=target:GetHealth()<=target:GetActualIncomingDamage(q:GetAbilityDamage(),DAMAGE_TYPE_MAGICAL)
    return lethal,lethal or c.retreat or QLeavingRange(c,q,target)
end

local function CanStepForQ(c)
    return not c.retreat and not c.bot:IsRooted()
        and C.HP(c.bot)>=0.60 and not c.bot:WasRecentlyDamagedByTower(2)
        and not J.IsSeriouslyRetreating(c.bot) and not J.IsTowerEscapeActive(c.bot)
end

local function CastEye(c,eye,target,setupQ)
    if not C.Cast(c,eye,'entity',target) then return false end
    c.s.eyeWait=nil
    c.s.eyeMark={target=target,player=target:GetPlayerID(),confirmBy=c.now+0.6,baseUntil=c.now+eye:GetSpecialValueFloat('duration'),
        limit=c.now+eye:GetSpecialValueFloat('max_duration'),
        qUntil=setupQ and c.now+1 or nil}
    return true
end

-- 普通 Q 只在原地短等正在进圈的英雄，每次复核都使用第一次决定的截止时间。
local function WaitForEye(c,eye,target,q)
    local wait=c.s.eyeWait
    local deadline=wait and wait.untilAt or c.now+eyeWaitTime
    if (wait and wait.target~=target) or c.now>=deadline or not CanStepForQ(c)
    or not C.Safe(c,c.bot:GetLocation(),true) then return false end
    local eyeRange=math.min(600,eye:GetCastRange())
    local distance=C.Distance(c.bot,target)
    if distance<=eyeRange or distance>math.min(700,q:GetCastRange()) then return false end
    local prediction=Motion.Predict(c.bot,target,deadline-c.now)
    if not prediction or GetUnitToLocationDistance(c.bot,prediction.point)>eyeRange then return false end
    if not wait then c.s.eyeWait={target=target,untilAt=deadline} end
    return true
end

-- 只为自己实际挂上的心眼续 W。丢视野后最多覆盖最后确认的剩余时间，不发追击订单。
local function ActiveEye(c)
    local mark=c.s.eyeMark
    if not mark then return false end
    local target=mark.target
    if not target:IsNull() and c.now<mark.limit then
        if target:CanBeSeen() then
            if target:IsAlive() then
                local index=target:GetModifierByName(eyeDebuff)
                local indexed=index and index>=0
                if indexed or target:HasModifier(eyeDebuff) then
                    local left=indexed and target:GetModifierRemainingDuration(index)
                    -- 减益本身已确认时，即使余时暂不可读也照顾当前一跳；续时只采用实际读到的数值。
                    local expiry=left and left>0 and c.now+left or math.max(mark.untilAt or mark.baseUntil,c.now+0.2)
                    mark.untilAt,mark.seenAt=math.min(mark.limit,expiry),c.now
                    return true
                end
                -- 单帧读空不反复切 W；连续看不到减益（如驱散）就及时释放。
                if mark.seenAt and c.now-mark.seenAt<=0.25 and c.now<mark.untilAt then return true end
                if not mark.untilAt and c.now<mark.confirmBy then return false end
            end
        elseif c.now<(mark.untilAt or mark.confirmBy) and (mark.player<0 or IsHeroAlive(mark.player)) then
            return mark.untilAt~=nil
        end
    end
    c.s.eyeMark=nil
    return false
end

local function EyeHeatSafe(c,w)
    if not w or w:GetLevel()==0 or C.HP(c.bot)<0.60 or c.bot:WasRecentlyDamagedByTower(2) or c.retreat and C.Pressured(c,c.bot)
    or J.IsSeriouslyRetreating(c.bot) or J.IsTowerEscapeActive(c.bot) then return false end
    local radius=w:GetSpecialValueInt('radius')
    for _,ally in ipairs(c.allies) do
        if ally~=c.bot and C.Valid(ally) and not ally:IsInvulnerable() and C.Distance(c.bot,ally)<=radius then
            local hp=C.HP(ally)
            if hp<0.35 or hp<0.55 and C.Pressured(c,ally) then return false end
        end
    end
    return true
end

local function InQLane(c)
    if c.lane then return true end
    if not c.engage or c.bot:GetActiveMode()~=BOT_MODE_ATTACK or not J.IsInLaningPhase() then return false end
    local lane=c.bot:GetAssignedLane()
    return (lane==LANE_TOP or lane==LANE_MID or lane==LANE_BOT)
        and GetAmountAlongLane(lane,c.bot:GetLocation()).distance<=700
end

local function PlanQStep(c,q)
    -- 对线只补一个固定落点。按敌人的短时走向验算能否够到，不能用反复更新落点追成长追。
    c.s.nextQStep=c.now+0.15
    local origin=c.bot:GetLocation()
    local range,speed=q:GetCastRange(),c.bot:GetCurrentMovementSpeed()
    if speed<=0 then return end
    local budget=math.min(200,speed*0.8)
    local best,shortest=nil,math.huge
    for _,u in ipairs(c.enemies) do
        if C.Enemy(u) and not u:IsMagicImmune() then
            local distance=C.Distance(c.bot,u)
            if distance>range and distance<=range+200 then
                local forecast=Motion.Predict(c.bot,u,budget/speed)
                if forecast then
                    local delta=forecast.point-origin
                    local gap=delta:Length2D()-range
                    if gap>0 and gap<=budget then
                        local travel=math.min(budget,gap+16)
                        local point=origin+delta:Normalized()*travel
                        if travel<shortest and HeroStepSafe(c,origin,point) then
                            best,shortest={target=u,point=point,reachAt=c.now+budget/speed,untilAt=c.now+1.5},travel
                        end
                    end
                end
            end
        end
    end
    if best then c.s.qStep=best; c.s.nextQStep=c.now+2.5 end
end

function H.LaneQMove(bot,issue)
    local s=bot.THD_Initial
    local step=s and s.qStep
    if not step then return false end
    local now=DotaTime()
    local mode=bot:GetActiveMode()
    if not bot:IsAlive() or now>step.untilAt or (mode~=BOT_MODE_LANING and mode~=BOT_MODE_ROAM and mode~=BOT_MODE_ATTACK)
    or not C.Enemy(step.target) or step.target:IsMagicImmune() then s.qStep=nil; return false end
    local c=C.Context(bot)
    local q=C.Ability(c,Q)
    -- ROAM 已先询问 E，有实际追炸走位时不会派发这一步。
    if not C.Ready(c,q) or not CanStepForQ(c)
    or bot:GetMana()<q:GetManaCost()+ManaReserve(c,C.Ability(c,R)) then s.qStep=nil; return false end
    if Inventory.IsCastConfirmationPending(bot) or Actions.Protected(bot,'initial') then return false end
    if QInRange(c,q,step.target,true) then return true end -- 由技能入口复核R先手、W和最终Q目标。
    local travel=GetUnitToLocationDistance(bot,step.point)
    local delay=math.min(math.max(step.reachAt-now,travel/math.max(1,bot:GetCurrentMovementSpeed())),0.8)
    local forecast=Motion.Predict(bot,step.target,delay)
    if not forecast or (forecast.point-step.point):Length2D()>q:GetCastRange()
    or not HeroStepSafe(c,bot:GetLocation(),step.point) then s.qStep=nil; return false end
    if issue and not step.issued and travel>=2 then
        bot:Action_MoveToLocation(step.point)
        step.issued=true
    end
    return true
end

function H.Think(c)
    if c.towerExit then
        c.s.eyeWait=nil
        SetHeat(c,C.Ability(c,W),false,false)
        return true
    end
    local q,w,e,r=C.Ability(c,Q),C.Ability(c,W),C.Ability(c,E),C.Ability(c,R)
    local remaining=c.novaRemaining
    local nova=c.nova
    local novaTarget=nova and nova.hero and nova.target
    local plan=remaining>novaCloseIn and remaining<=novaLookAhead and c.s.novaMove
    local preparing=not c.retreat and plan and plan.hero and C.Enemy(plan.target)
    local follow=remaining==0 and c.now<=(c.s.burstQUntil or -1000) and c.s.burstTarget
    local radius=e and e:GetSpecialValueInt('radius') or 600
    local damageProfile=c.build.profile=='damage'
    local eyeActive=ActiveEye(c)
    local wave
    if not c.retreat and (c.farm or remaining>0 and remaining<=1.15) then wave=LaneCreeps(c) end
    local reserve=ManaReserve(c,r)
    local mana=c.bot:GetMana()
    -- 一级 E 爆后很快又能预热。Q 即将转好且原目标仍在射程内时，保住这次补 Q 和 W。
    local qCooldown=follow and q and q:GetCooldownTimeRemaining()
    local waitingQ=qCooldown and qCooldown>0 and qCooldown<=c.s.burstQUntil-c.now
        and q:GetLevel()>0 and not c.retreat and not c.bot:IsSilenced()
        and mana>=q:GetManaCost()+reserve and QInRange(c,q,follow,false)~=nil
    local target=c.target
    local step=c.s.qStep
    local finishingStep=step and c.now<=step.untilAt and c.bot:GetActiveMode()==BOT_MODE_ROAM
    local lethal=false
    local directQ=false
    local qTarget
    local laneQ=false
    if not c.holdNovaQ and C.Ready(c,q) then
        local hero
        laneQ=#c.enemies>0 and InQLane(c)
        if follow then hero=QInRange(c,q,follow,false) end
        if not hero then
            if finishingStep then
                hero=QInRange(c,q,step.target,true)
            elseif #c.enemies>0 and not nova and not c.retreat
            and (c.bot:GetActiveMode()==BOT_MODE_ROAM or J.IsDefending(c.bot)) and not J.IsTowerEscapeActive(c.bot) then
                -- 守塔和游走只在原地接 Q：优先普攻中的英雄，再选射程内最近的有效英雄。
                hero=QInRange(c,q,c.bot:GetAttackTarget(),true)
            elseif c.engage or c.retreat or c.lane then
                hero=QInRange(c,q,target,laneQ)
            end
        end
        lethal,directQ=QUrgency(c,q,hero)
        if not directQ and not follow and not c.retreat and not preparing and not nova then
            local mark,wait=c.s.eyeMark,c.s.eyeWait
            local setup=(wait and c.now<=wait.untilAt and wait) or (mark and mark.qUntil and c.now<mark.qUntil and mark)
            if setup and setup.target~=hero and QInRange(c,q,setup.target,false) then
                hero=setup.target
                lethal,directQ=QUrgency(c,q,hero)
            end
        end
        -- 五秒观察窗已有可追对象时，把普通消耗 Q 留给爆后；真正开始贴人前仍可抓住临界 Q。
        if hero and (directQ or not preparing) and (lethal or c.retreat or mana>=q:GetManaCost()+reserve) then qTarget=hero
        elseif wave and c.farm and #c.enemies==0 and mana>=q:GetManaCost()+150 then
            for _,u in ipairs(wave) do
                if C.Range(c,q,u) and C.Count(wave,u:GetLocation(),200)>=3 then qTarget=u; break end
            end
        end
        -- 半肉已有安全落点时，按 Q 实际前摇预留普通消耗。紧急打断仍走原入口。
        if damageProfile and preparing and not lethal and not c.s.windupQOnly and remaining-q:GetCastPoint()<=novaCloseIn
        and NovaHeroMove(c,plan.target,remaining,radius) then
            c.s.burstTarget,c.s.burstQUntil,c.s.windupQOnly=plan.target,c.now+remaining+1.2,true
        end
        if remaining>0 and c.s.windupQOnly and not lethal then
            c.s.qStep=nil
            qTarget,directQ,laneQ=nil,false,false
        end
    end
    if preparing and not qTarget then c.s.qStep=nil end
    local explosion=remaining>0 and remaining<=1.15 and
        (C.Count(c.enemies,c.bot:GetLocation(),radius)>0 or wave and C.Count(wave,c.bot:GetLocation(),radius)>0)
    local chasing=remaining>0 and not c.retreat and w and (c.engage or novaTarget)
        and C.Count(c.enemies,c.bot:GetLocation(),w:GetSpecialValueInt('radius'))>0
    local burning=c.s.burnUntil and c.now<c.s.burnUntil and C.Valid(c.s.burning)
    local wait=c.s.eyeWait
    if wait and wait.target==qTarget and c.now>=wait.untilAt then directQ=true end
    local eyeCanStart=not (preparing and remaining<=novaCloseIn+0.2)
    -- 心眼零前摇，先挂再开 W 仍赶得上首跳。最后三秒追炸、爆后补 Q、紧急 Q 都不插心眼。
    if eyeCanStart and not c.retreat and not directQ and not follow and not novaTarget and not c.holdNovaQ then
        local eyeTarget
        if C.Enemy(qTarget) then
            eyeTarget=qTarget
        elseif preparing then
            eyeTarget=plan.target
        elseif burning then
            eyeTarget=c.s.burning
        elseif chasing and w:GetToggleState() and C.Range(c,w,target,w:GetSpecialValueInt('radius')) then
            eyeTarget=target
        end
        if C.Enemy(eyeTarget) and not eyeTarget:IsMagicImmune() and not C.Has(eyeTarget,eyeDebuff) then
            local eye=C.Item(c,'item_third_eyes')
            if eye then
                local setupQ=eyeTarget==qTarget
                if C.Range(c,eye,eyeTarget,math.min(600,eye:GetCastRange())) then
                    if CastEye(c,eye,eyeTarget,setupQ) then return true end
                elseif setupQ and not nova and not preparing and WaitForEye(c,eye,eyeTarget,q) then
                    return true
                end
            end
        end
    end
    if c.s.eyeWait and c.s.eyeWait.target==qTarget then directQ=true end
    c.s.eyeWait=nil
    if not qTarget and not novaTarget and not follow and (not damageProfile or c.retreat)
    and C.ControlItems(c) then return true end
    local eyeHeat=eyeActive and EyeHeatSafe(c,w) and (w:GetToggleState() or not novaTarget and not follow)
    local heat=qTarget~=nil or waitingQ or chasing or burning
    local shortBurst=qTarget or waitingQ or explosion or burning or novaTarget
    -- 安全的心眼余跳不占走位：普通拉扯也能维持 W，真正撤塔或血线危险仍由安全判断关掉。
    if not (qTarget and directQ) and SetHeat(c,w,explosion or eyeHeat or heat and not c.retreat or false,false,shortBurst) then return true end
    if qTarget and C.Cast(c,q,'entity',qTarget) then
        RememberQ(c,q,qTarget)
        return true
    end
    if novaTarget then return true end
    -- 长倒计时先启动，临爆再选位置。遇敌时给 Q 和即将可用的 R 留蓝。
    local qReserve=#c.enemies>0 and q and q:GetLevel()>0 and q:GetManaCost() or 0
    if not c.retreat and not waitingQ and remaining<=0 and C.Ready(c,e) and mana>=e:GetManaCost()+reserve+qReserve then
        if C.Cast(c,e,'none') then
            c.s.novaMove,c.s.novaRefreshAt,c.s.novaSetup,c.s.burstTarget,c.s.windupQOnly=nil,nil,nil,nil,nil
            c.s.novaAt=c.now+e:GetSpecialValueFloat('ability_duration')
            return true
        end
    end
    if laneQ and not nova and not preparing and not follow and not qTarget and not c.s.qStep and c.now>=(c.s.nextQStep or -1000)
    and mana>=q:GetManaCost()+reserve and CanStepForQ(c) then
        PlanQStep(c,q)
    end
    return damageProfile and remaining<=0 and not c.retreat and C.ControlItems(c)
end
return H
