-- 鵺的全图抓人只读取本队视野。起飞前算首轮，击杀后由真实冷却决定能否再飞。
local G = {}
local C = require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local Motion = require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local Aoe = require(GetScriptDirectory()..'/THDFuncLib/hero_aoe')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local SelfFlight = require(GetScriptDirectory()..'/THDFuncLib/self_control_flight')
local Base = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/base_threat')
local nightmare = 'modifier_nue_01_extradamage'
local ghost = 'modifier_item_three_dimension_debuff'
local rockets = {'item_rocket_5','item_rocket_4','item_rocket_3','item_rocket_2','item_rocket'}
local baseRadius = {300,350,400}

local function RRadius(r)
    -- 游戏侧以 %radius 落地找人。7.38 通用 AOE getter 在本技能上实测为零。
    local radius=r:GetSpecialValueFloat('radius')
    return radius and radius>0 and radius or baseRadius[r:GetLevel()] or 0
end

local function Targetable(t)
    return C.Enemy(t) and not t:IsMagicImmune()
        and not C.Has(t,'modifier_ability_thdots_keine02_invincible')
end

local function RocketWillFinish(c,t)
    local shot=c.s.finishingRocket
    return shot and shot.target==t and c.now<shot.untilAt
        and shot.damage>=t:GetHealth()+math.max(0,t:GetHealthRegen())*(shot.untilAt-c.now)
end

local function Spells(c)
    local kit = {
        q=C.Ability(c,'ability_thdots_nue01'), w=C.Ability(c,'ability_thdots_nue02'),
        ex=C.Ability(c,'ability_thdots_nueEx'), r=C.Ability(c,'ability_thdots_nue04'),
        stick=C.Item(c,'item_yukkuri_stick'),
    }
    for _,id in ipairs(rockets) do
        kit.rocket=C.Item(c,id)
        if kit.rocket then break end
    end
    local talent=C.Ability(c,'special_bonus_unique_nue_1')
    kit.base=kit.q:GetLevel()>0 and kit.q:GetSpecialValueFloat('damage') or 0
    if talent and talent:GetLevel()>0 then kit.base=kit.base+talent:GetSpecialValueInt('value') end
    kit.stacks=C.Stack(c.bot,nightmare)
    kit.amp=1+c.bot:GetSpellAmp()
    return kit
end

local function InRange(c,ability,t,afterJump,landingDistance)
    if not C.Ready(c,ability) then return false end
    if landingDistance then return landingDistance<=ability:GetCastRange() end
    return afterJump or C.Range(c,ability,t)
end

-- 冷却就绪仍需逐项扣蓝。护符优先用 Ex 消耗，火箭不会被算成穿盾的必中伤害。
local function Burst(c,k,t,jump,withQ,landingDistance,arrival)
    local mana=c.bot:GetMana()
    local stacks=k.stacks
    local delay=arrival or (jump and k.r:GetCastPoint()+1.5 or 0)
    if stacks>0 and GetModifierTimeLeft(c.bot,nightmare)<=delay+0.15 then stacks=0 end
    if withQ then
        mana=mana-k.q:GetManaCost()
        stacks=k.stacks+1
    end
    local extra=k.base*(1+stacks)
    local raw=0
    if jump then
        mana=mana-k.r:GetManaCost()
        if mana<0 then return 0 end
        if not landingDistance then raw=k.r:GetAbilityDamage()+extra*4 end
    end
    local shield=C.Has(t,'modifier_item_sphere_target')
    if InRange(c,k.ex,t,jump,landingDistance) and mana>=k.ex:GetManaCost() then
        mana=mana-k.ex:GetManaCost()
        if shield then shield=false else raw=raw+45+extra*2 end
    end
    local rocket=not shield and InRange(c,k.rocket,t,jump,landingDistance)
    if rocket then raw=raw+k.rocket:GetSpecialValueInt('rocket_damage') end
    local stick=landingDistance and not shield and InRange(c,k.stick,t,true,landingDistance)
    if landingDistance and not (stick or rocket) then return 0 end
    if InRange(c,k.w,t,jump,landingDistance) and mana>=k.w:GetManaCost() then
        local canAim
        if landingDistance then
            -- 变形无伤害；只有控制能覆盖 W 起手与弹道时，才计入这支箭。
            local arrowTime=k.w:GetCastPoint()+landingDistance/3000
            canAim=landingDistance<=k.w:GetSpecialValueInt('max_lenth') and
                ((stick and k.stick:GetSpecialValueFloat('debuff_duration')>=arrowTime)
                or (rocket and k.rocket:GetSpecialValueFloat('rocket_stun_duration')>=arrowTime))
        else
            canAim=jump or (C.Distance(c.bot,t)<=k.w:GetSpecialValueInt('max_lenth') and (C.Stable(t) or t:GetAttackTarget()~=nil))
        end
        if canAim then raw=raw+k.w:GetAbilityDamage()+extra*3 end
    end
    return t:GetActualIncomingDamage(raw*k.amp,DAMAGE_TYPE_MAGICAL)
end

local function BestBurst(c,k,t,jump)
    local base=Burst(c,k,t,jump,false)
    if C.Ready(c,k.q) then
        local boosted=Burst(c,k,t,jump,true)
        if boosted>base then return boosted,true end
    end
    return base,false
end

local function Landing(c,r,t,delay)
    local p=Motion.Predict(c.bot,t,delay)
    if not p then return nil end
    local point
    if t:IsStunned() or t:IsRooted() then
        local hold=Control.Query(t).movement
        if hold and hold.remaining>=delay and p.model~='controlled_moving' then point=p.origin end
    elseif (p.historySpan or 0)>=0.35 then
        -- 有攻击目标也可能在追人。连续停步才压原地；直行时比较实测速率和原生外推的落点。
        if p.model=='stopped' then point=p.origin
        elseif p.model=='linear' and t:GetMovementDirectionStability()>=0.85 then
            local observed=p.origin+p.velocity*delay
            if (observed-p.native):Length2D()<=RRadius(r) then point=(observed+p.native)*0.5 end
        end
    end
    if point and IsLocationVisible(point) and IsLocationPassable(point) then return point,p end
    return nil,p
end

local function SpellHit(t,ally,a)
    if not a or a:IsNull() then return 0 end
    local kind=a:GetDamageType()
    local raw=a:GetAbilityDamage()
    if a:IsItem() and (a:GetName()=='item_rocket' or a:GetName():match('^item_rocket_[2-5]$')) then
        raw=a:GetSpecialValueInt('rocket_damage')
    end
    if raw<=0 or (kind~=DAMAGE_TYPE_MAGICAL and kind~=DAMAGE_TYPE_PURE and kind~=DAMAGE_TYPE_PHYSICAL)
        or (kind==DAMAGE_TYPE_PHYSICAL and t:IsAttackImmune()) then return 0 end
    return t:GetActualIncomingDamage(raw*(1+ally:GetSpellAmp()),kind)
end

-- 只计友方已指向此人的施法与逼近目标的技能弹道。同一施法者取较高值，避免前摇与弹道重复。
local function AlliedPressure(c,t,point,world,arrival)
    local spells={}
    local shield=C.Has(t,'modifier_item_sphere_target')
    for _,shot in pairs(t:GetIncomingTrackingProjectiles() or {}) do
        local ally=shot.caster
        if not shot.is_attack and shot.location and C.Valid(ally) and ally~=c.bot and ally:IsHero()
            and ally:GetTeam()==c.bot:GetTeam() and not ally:IsIllusion() and not shield
            and GetUnitToLocationDistance(t,shot.location)<=300 then
            spells[ally]=math.max(spells[ally] or 0,SpellHit(t,ally,shot.ability))
        end
    end
    local allies,damage,pressing=0,0,false
    for _,ally in ipairs(world.allies) do
        if ally~=c.bot and C.Valid(ally) and not ally:IsIllusion() then
            if GetUnitToLocationDistance(ally,point)<900 then allies=allies+1 end
            if ally:IsCastingAbility() and ally:GetAbilityTarget()==t then
                local a=ally:GetCurrentActiveAbility()
                if not shield and a and not a:IsNull() and a:IsInAbilityPhase() and a:GetCastPoint()<=arrival then
                    spells[ally]=math.max(spells[ally] or 0,SpellHit(t,ally,a))
                    pressing=true
                end
            elseif ally:GetAttackTarget()==t and not ally:IsDisarmed() and not t:IsAttackImmune()
                and C.Distance(ally,t)<=ally:GetAttackRange()+75 then
                local hits=math.floor(arrival/math.max(0.25,ally:GetSecondsPerAttack()))
                damage=damage+t:GetActualIncomingDamage(ally:GetAttackDamage()*hits,DAMAGE_TYPE_PHYSICAL)
                pressing=true
            end
        end
    end
    for _,hit in pairs(spells) do damage=damage+hit end
    -- 自定义范围技能可能没有可读的基础伤害。队友在场且血线连续两段下降，仅外推最近一秒。
    local sample=world.health[t]
    if sample and c.now-world.at<=0.65 and allies>0 and (pressing or C.Distance(c.bot,t)>900) then
        damage=math.max(damage,sample.sustained*math.min(1,arrival))
    end
    return allies,damage
end

local function CanFollow(c,ally)
    return ally~=c.bot and C.Valid(ally) and ally:GetTeam()==c.bot:GetTeam()
        and not ally:IsIllusion() and C.HP(ally)>=0.3 and not ally:IsStunned() and not ally:IsHexed()
end

local function AlliesFightingUnderTower(c,world,tower,point)
    local allies,engaged=0,false
    for _,ally in ipairs(world.allies) do
        if CanFollow(c,ally) and GetUnitToLocationDistance(ally,point)<=650
            and C.Distance(ally,tower)<=tower:GetAttackRange() then
            allies=allies+1
            local enemy=ally:GetAttackTarget()
            if ally:IsCastingAbility() and not C.Enemy(enemy) then enemy=ally:GetAbilityTarget() end
            engaged=engaged or (C.Enemy(enemy) and GetUnitToLocationDistance(enemy,point)<=850)
                or (ally:IsBot() and ally:WasRecentlyDamagedByAnyHero(2))
        end
    end
    return engaged and allies or 0
end

local function SafeLanding(c,r,point,world,team)
    if not point or GetUnitToLocationDistance(c.bot,point)>r:GetCastRange()
        or not IsLocationVisible(point) or not IsLocationPassable(point) then return false end
    if world.defend and GetUnitToLocationDistance(world.ancient,point)>3000 then return false end
    local towerAllies
    for _,tower in ipairs(world.towers) do
        if C.Valid(tower) and GetUnitToLocationDistance(tower,point)<tower:GetAttackRange()+180 then
            -- 单抓仍避塔。团控逐塔确认已有队友在塔内交战，重叠塔区也要有人接应。
            if not team or c.retreat or C.HP(c.bot)<0.60 or tower:GetAttackTarget()==c.bot then
                return false,nil,'tower_danger'
            end
            local allies=AlliesFightingUnderTower(c,world,tower,point)
            if allies<2 then return false,nil,'tower_support' end
            towerAllies=math.min(towerAllies or allies,allies)
        end
    end
    return true,towerAllies
end

local function SoloSupport(c,t,point,world,arrival,hp)
    local enemies=0
    for _,other in ipairs(world.enemies) do
        if other~=t and C.Enemy(other) and GetUnitToLocationDistance(other,point)<850 then enemies=enemies+1 end
    end
    local allies,allyDamage=AlliedPressure(c,t,point,world,arrival)
    if enemies>allies or allyDamage>=hp then return end
    return math.min(allies,2)*0.1-enemies*0.25
end

local function ItemKillScore(c,k,t,aim,point,world,arrival,canPrepareQ)
    -- 停步、继续移动与原生外推均按同一落点核对射程。只有确实缺伤害时才先开 Q。
    local distance=math.max((aim.origin-point):Length2D(),(aim.point-point):Length2D(),(aim.native-point):Length2D())
    local regen=math.max(0,t:GetHealthRegen())
    local arrivalHP=t:GetHealth()+regen*arrival
    local hp=arrivalHP+regen*2
    local damage=Burst(c,k,t,true,false,distance,arrival)
    local withQ=damage<hp and canPrepareQ and C.Ready(c,k.q)
    if withQ then damage=Burst(c,k,t,true,true,distance,arrival) end
    if damage<hp then return end
    local support=SoloSupport(c,t,point,world,arrival,arrivalHP)
    if support then return damage/math.max(1,hp)+support,withQ end
end

local function Score(c,k,t,world)
    if not Targetable(t) or RocketWillFinish(c,t) then return end
    local arrival=k.r:GetCastPoint()+1.5
    local hp=t:GetHealth()+math.max(0,t:GetHealthRegen())*(arrival+1)
    local point,aim=Landing(c,k.r,t,arrival)
    if SafeLanding(c,k.r,point,world) then
        local damage,withQ=BestBurst(c,k,t,true)
        if damage>=hp then
            local support=SoloSupport(c,t,point,world,arrival,hp)
            if support then return damage/math.max(1,hp)+support,point,withQ,false end
        end
    end
    if not aim or not (k.rocket or k.stick) then return end
    -- R 只负责送达，选停步与继续移动都能接到人的位置。前摇期间只能复核这个固定落点。
    point=(aim.origin+aim.point)*0.5
    if not SafeLanding(c,k.r,point,world) then
        if SafeLanding(c,k.r,aim.origin,world) then point=aim.origin
        elseif SafeLanding(c,k.r,aim.point,world) then point=aim.point
        else return end
    end
    local score,withQ=ItemKillScore(c,k,t,aim,point,world,arrival,true)
    if score then return score,point,withQ,true end
end

local function TeamNumbers(hits,enemies,allies)
    -- 把可见敌人全部控住至少三人时，允许少一人接团。
    return hits>=2 and (enemies<=allies+1 or (hits>=3 and enemies==hits and enemies<=allies+2))
end

local function TeamAt(c,r,plan,delay,recheckThree)
    local world,point=c.s.world,plan.point
    local safe,towerAllies,reason=SafeLanding(c,r,point,world,true)
    plan.followCount,plan.towerCount,plan.controlAtCheck=nil,towerAllies,nil
    if not safe then plan.rejectReason=reason or 'unsafe_landing';return end
    local allies,hits=0,0
    for _,ally in ipairs(world.allies) do
        if CanFollow(c,ally) and GetUnitToLocationDistance(ally,point)<=950 then allies=allies+1 end
    end
    plan.followCount=allies
    if allies==0 then plan.rejectReason='no_follow';return end
    local radius=RRadius(r)
    local caught,possible,extraApproaching={},0,0
    local distances,controlled,insideNow={},{},0
    plan.controlAtCheck=controlled
    local followTarget,possibleTarget
    for _,unit in ipairs(plan.members) do
        if Targetable(unit) and not RocketWillFinish(c,unit) then
            local aim=Motion.Predict(c.bot,unit,delay)
            local distance=aim and (aim.point-point):Length2D()
            if aim and aim.controlled and aim.model~='controlled_moving' then controlled[unit]=true end
            if distance and distance<=radius then
                hits=hits+1
                distances[hits]=distance*distance
                caught[unit]=true
                if GetUnitToLocationDistance(unit,point)<=radius then insideNow=insideNow+1 end
                if not followTarget or unit:GetHealth()<followTarget:GetHealth() then followTarget=unit end
            end
            if recheckThree then
                local distance=GetUnitToLocationDistance(unit,point)
                -- 已在圈内，或上一轮确认为命中且仍来得及进圈。此数只作短时容错，不计作预计命中。
                if distance<=radius or (plan.quality.caught[unit] and not unit:IsRooted() and not unit:IsStunned()
                    and distance-radius<=unit:GetCurrentMovementSpeed()*delay) then
                    possible=possible+1
                    if distance>850 and not caught[unit] then extraApproaching=extraApproaching+1 end
                    if not possibleTarget or unit:GetHealth()<possibleTarget:GetHealth() then possibleTarget=unit end
                end
            end
        end
    end
    if hits<2 and possible<2 then plan.rejectReason='hits';return end
    local enemies=hits
    for _,enemy in ipairs(world.enemies) do
        if not caught[enemy] and C.Enemy(enemy) and GetUnitToLocationDistance(enemy,point)<=850 then enemies=enemies+1 end
    end
    if TeamNumbers(hits,enemies,allies) then
        plan.hits=hits
        plan.radius=radius
        plan.underTower=towerAllies~=nil
        local second,third=Aoe.CircleDepths(radius,distances)
        plan.quality={hits=hits,second=second,third=third,allies=allies,towerAllies=towerAllies or 0,
            enemies=enemies,caught=caught,controlled=controlled,insideNow=insideNow,primary=followTarget}
        return hits,followTarget
    end
    plan.rejectReason=hits<2 and 'hits' or 'outnumbered'
    if recheckThree and TeamNumbers(possible,enemies+extraApproaching,allies) then return nil,nil,possibleTarget end
end

local function SameLanding(old,point,radius,caught)
    if (old.point-point):Length2D()>radius*0.5 then return false end
    for unit in pairs(caught) do
        if not old.opening.caught[unit] then return false end
    end
    return true
end

-- 选点与塔外重试用同一排序：先人数，再比较第二、第三人的圈内余量。
local function BetterLanding(a,b)
    if a.hits~=b.hits then return a.hits>b.hits end
    if a.second~=b.second then return a.second>b.second end
    return a.third>b.third
end

-- 塔外只在撤单或原点变差时查看可见目标的硬控；绝对结束时间能区分自然倒计时和队友续控。
local function FieldControlEnd(c,unit)
    if not C.Valid(unit) or not (unit:IsStunned() or unit:IsRooted() or unit:IsHexed()) then return end
    c.fieldControlEnds=c.fieldControlEnds or {}
    if c.fieldControlEnds[unit]==nil then
        local state=Control.Query(unit)
        local ends=false
        if state.valid and (state.movement.active or state.kinds.hex.active) then
            local remaining=math.max(state.movement.remaining,state.kinds.hex.remaining)
            ends=remaining>0 and c.now+remaining or 0
        end
        c.fieldControlEnds[unit]=ends
    end
    return c.fieldControlEnds[unit]
end

local function FieldRetryBlocked(c,plan)
    local old=c.s.fieldCancel
    if not old then return false end
    if c.now-old.at>=1.5 then c.s.fieldCancel=nil;return false end
    local q,prev=plan.quality,old.opening
    if q.primary~=prev.primary or not BetterLanding(prev,q)
        or not SameLanding(old,plan.point,plan.radius,q.caught) then return false end
    for unit in pairs(q.caught) do
        local ends=FieldControlEnd(c,unit)
        local before=old.controlEnds[unit]
        if not ends then
            old.controlEnds[unit]=nil
        elseif not before or (before>0 and ends>before+0.1) then
            return false
        end
    end
    if not old.logged then
        old.logged=true
        print(string.format('[BOT][NueR] event=field_retry_hold time=%.2f start=%.2f target_pid=%d x=%.0f y=%.0f expected=%d prev_expected=%d depth2=%.1f prev_depth2=%.1f depth3=%.1f prev_depth3=%.1f',
            c.now,old.start,q.primary:GetPlayerID(),plan.point.x,plan.point.y,q.hits,prev.hits,q.second,prev.second,q.third,prev.third))
    end
    return true
end

-- 同一区域、同一批目标仍在反复出现时记住塔下撤单。
local function RecentTowerCancel(c,point,radius,caught)
    local records=c.s.towerCancels or {}
    for i=#records,1,-1 do
        local old=records[i]
        if c.now-old.seenAt>1.5 then
            table.remove(records,i)
        elseif SameLanding(old,point,radius,caught) then
            return old
        end
    end
end

local function TeamRetryBlocked(c,r,plan)
    if not plan.underTower then return FieldRetryBlocked(c,plan) end
    if not c.s.towerCancels then return false end
    local q=plan.quality
    local old=RecentTowerCancel(c,plan.point,plan.radius,q.caught)
    if not old then return false end
    old.seenAt=c.now
    -- 塔下接应或安全条件消失时，必须在原落点恢复。轻微移点不能伪造接应恢复。
    if old.reason=='tower_support' or old.reason=='tower_danger' or old.reason=='unsafe_landing' then
        if SafeLanding(c,r,old.point,c.s.world,true) then return false end
    end
    local prev=old.opening
    if q.hits>prev.hits or q.insideNow>prev.insideNow or q.towerAllies>old.towerCount or q.allies>old.followCount
        or q.enemies-q.hits<prev.enemies-prev.hits then return false end
    for unit in pairs(q.controlled) do
        if q.caught[unit] and not old.controlled[unit] then return false end
    end
    -- 以发单时的余量为基准；回到刚刚失败的边缘预测不算改善。
    local gain=plan.radius*0.1
    return not (q.second>=prev.second+gain or (q.second>=prev.second and q.third>=prev.third+gain))
end

local function TeamLanding(c,r,world)
    local delay,radius=r:GetCastPoint()+1.5,RRadius(r)
    local best,bestTarget,deferred
    for _,ally in ipairs(world.allies) do
        if CanFollow(c,ally) then
            local nearby=0
            for _,enemy in ipairs(world.enemies) do
                if Targetable(enemy) and C.Distance(ally,enemy)<=950+radius+600 then nearby=nearby+1 end
                if nearby>=2 then break end
            end
            if nearby>=2 then
                local area=Aoe.Find(c.bot,'nue_team_r_'..ally:GetPlayerID(),ally:GetLocation(),950,radius,delay,0,
                    {filter=Targetable,preferCore=true})
                if area.count>=2 then
                    local plan={point=area.targetloc,members={}}
                    for _,record in ipairs(area.prediction.records) do
                        plan.members[#plan.members+1]=record.unit
                    end
                    local hits,target=TeamAt(c,r,plan,delay)
                    if hits and TeamRetryBlocked(c,r,plan) then
                        -- 全图候选限频刷新，锁点本身仍可在两次刷新之间观察接应恢复。
                        if not deferred or hits>deferred.hits then deferred=plan end
                    elseif hits and (not best or BetterLanding(plan.quality,best.quality)) then
                        best,bestTarget=plan,target
                    end
                end
            end
        end
    end
    return best,bestTarget,deferred
end

local function GlobalTarget(c,k)
    if c.retreat or C.HP(c.bot)<0.45 or c.bot:IsRooted() or IsYugi04NoDisplacementActive(c.bot)
        or not C.Ready(c,k.r) then return end
    if not c.s.worldAt or c.now>=c.s.worldAt then
        c.s.worldAt=c.now+0.45
        local threat=Base.GetBaseThreatSnapshot(nil,c.bot)
        local previous=c.s.world
        local world={enemies=GetUnitList(UNIT_LIST_ENEMY_HEROES),allies=GetUnitList(UNIT_LIST_ALLIED_HEROES),
            towers={},ancient=GetAncient(c.bot:GetTeam()),at=c.now,health={}}
        world.defend=world.ancient and threat and threat.hardEmergency
        for _,building in pairs(GetUnitList(UNIT_LIST_ENEMY_BUILDINGS)) do
            if C.Valid(building) and building:IsTower() then table.insert(world.towers,building) end
        end
        local best,bestPoint,bestWithQ,bestItemEntry
        c.s.world=world
        c.s.globalTarget=nil
        for _,t in pairs(world.enemies) do
            if Targetable(t) then
                local hp=t:GetHealth()
                local last=previous and previous.health[t]
                local rate=0
                if last and c.now-previous.at<=0.8 then rate=math.max(0,(last.hp-hp)/(c.now-previous.at)) end
                world.health[t]={hp=hp,rate=rate,sustained=math.min(rate,last and last.rate or 0)}
                local score,point,withQ,itemEntry=Score(c,k,t,world)
                -- 能靠 R 命中完成的抓单优先；同类目标再比首轮斩杀余量。
                if score and (not best or (bestItemEntry and not itemEntry) or (bestItemEntry==itemEntry and score>best)) then
                    best,bestPoint,bestWithQ=score,point,withQ
                    bestItemEntry=itemEntry
                    c.s.globalTarget=t
                end
            end
        end
        local team,teamTarget,deferred=TeamLanding(c,k.r,world)
        world.team=team or deferred
        if team then return teamTarget,team.point,false,team end
        return c.s.globalTarget,bestPoint,bestWithQ,nil,bestItemEntry
    end
    local team=c.s.world.team
    if team then
        local _,target=TeamAt(c,k.r,team,k.r:GetCastPoint()+1.5)
        if target and not TeamRetryBlocked(c,k.r,team) then return target,team.point,false,team end
    end
    local t=c.s.globalTarget
    if t then
        local score,point,withQ,itemEntry=Score(c,k,t,c.s.world)
        if score then return t,point,withQ,nil,itemEntry end
    end
end

-- 这里只由 R 的可取消前摇调用；团控、单抓命中和纯切入都复核原先锁定的位置。
function G.AbortWindup(c,r,flight)
    if flight.checkedAt==c.now then return false end
    flight.checkedAt=c.now
    local arrival=1.5+math.max(0,r:GetCastPoint()-(c.now-flight.start))
    if flight.team then
        -- 前摇只能取消。用已锁定的圈重新计数，原目标死亡时可改由圈内其他人承接落地连招。
        local _,target,possibleTarget=TeamAt(c,r,flight.team,arrival,flight.expected>=3)
        local follow=target or possibleTarget
        if follow and follow~=flight.target then
            flight.target,flight.targetPid=follow,follow:GetPlayerID()
        end
        if target then
            flight.unstableAt=nil
            return false
        end
        if possibleTarget then
            -- 预计人数持续不足才撤；同一帧的多个回调不算多次确认。
            flight.unstableAt=flight.unstableAt or c.now
            if not flight.loggedGrace then
                flight.loggedGrace=true
                print(string.format('[BOT][NueR] event=team_grace time=%.2f start=%.2f',c.now,flight.start))
            end
            if c.now-flight.unstableAt<0.25 then return false end
        end
        flight.cancelReason=flight.team.rejectReason
        if flight.opening.towerAllies>0 then
            c.s.towerCancels=c.s.towerCancels or {}
            local old=RecentTowerCancel(c,flight.point,flight.team.radius,flight.opening.caught)
            if not old then old={};table.insert(c.s.towerCancels,old) end
            old.point,old.opening,old.reason,old.seenAt=flight.point,flight.opening,flight.cancelReason,c.now
            old.controlled=flight.team.controlAtCheck or flight.opening.controlled
            old.followCount=flight.team.followCount or flight.opening.allies
            old.towerCount=flight.team.towerCount or flight.opening.towerAllies
        else
            -- 固定上次发单的质量和撤单当刻的控制状态，复查失败不能延长等待。
            local controlEnds={}
            for unit in pairs(flight.opening.caught) do controlEnds[unit]=FieldControlEnd(c,unit) end
            c.s.fieldCancel={point=flight.point,opening=flight.opening,at=c.now,start=flight.start,controlEnds=controlEnds}
        end
        return true
    end
    local t=flight.target
    if not Targetable(t) then return true end
    local point,aim=Landing(c,r,t,arrival)
    local expected=point or (aim and aim.point) or t:GetLocation()
    if flight.itemEntry or (expected-flight.point):Length2D()>RRadius(r) then
        if not aim or RocketWillFinish(c,t)
            or not SafeLanding(c,r,flight.point,c.s.world) then return true end
        -- 前摇不能再补 Q；目标跑出 R 圈也只有道具仍能从原落点完成斩杀才继续飞。
        if not ItemKillScore(c,Spells(c),t,aim,flight.point,c.s.world,arrival,false) then return true end
        if not flight.itemEntry then
            flight.itemEntry=true
            print(string.format('[BOT][NueR] event=item_entry_keep time=%.2f target_pid=%d',c.now,t:GetPlayerID()))
        end
        return false
    end
    local _,damage=AlliedPressure(c,t,flight.point,c.s.world,arrival)
    return damage>=t:GetHealth()+math.max(0,t:GetHealthRegen())*arrival
end

local function PhysicalFollow(c,t)
    local attackers=0
    for _,ally in ipairs(c.allies) do
        if ally~=c.bot and C.Valid(ally) and not ally:IsDisarmed() and ally:GetAttackTarget()==t
            and C.Distance(ally,t)<=ally:GetAttackRange()+100 then attackers=attackers+1 end
    end
    return attackers>0
end

local function FireRocket(c,rocket,t)
    local shot=SelfFlight.Prepare(c.bot,rocket,t)
    if not C.Cast(c,rocket,'entity',t) then return false end
    SelfFlight.Record(c.bot,shot)
    return true
end

local function Hex(c,k,t)
    if not k.stick or not Targetable(t) or not C.Range(c,k.stick,t) or RocketWillFinish(c,t)
        or C.Has(t,'modifier_item_sphere_target') then return false end
    -- R、队友硬控和自己的火箭都算覆盖；真正开始持续施法的敌人可以立即打断。
    local advice=Control.Evaluate(t,{ability=k.stick,dimension='hard',impactDelay=k.stick:GetCastPoint(),
        selfFlight=true,purpose=t:IsChanneling() and 'interrupt' or nil})
    return advice.decision=='ALLOW' and C.Cast(c,k.stick,'entity',t)
end

local function RocketEstimate(rocket,t,amp,distance)
    local hit=t:GetActualIncomingDamage(rocket:GetSpecialValueInt('rocket_damage')*amp,DAMAGE_TYPE_MAGICAL)
    local flight=distance/800+0.1
    return hit,t:GetHealth()+math.max(0,t:GetHealthRegen())*flight,flight
end

local function FinishRocket(c,rocket,t,hit,required,flight)
    if hit<required or not FireRocket(c,rocket,t) then return false end
    c.s.finishingRocket={target=t,damage=hit,untilAt=c.now+flight}
    return true
end

function G.LandingRocket(c,flight)
    local t=flight.target
    local visible=t~=nil and not t:IsNull() and t:CanBeSeen()
    local slot=c.bot:FindItemSlot('item_rocket_5') or -1
    local rocket=slot>=0 and slot<=5 and c.bot:GetItemInSlot(slot) or nil
    local ready=C.Ready(c,rocket)
    local hp,distance,hit,required,travel=-1,-1,-1,-1,0
    local inRange
    if visible then
        hp=t:GetHealth()
        distance=C.Distance(c.bot,t)
        if rocket then
            inRange=distance<=rocket:GetCastRange()
            if t:IsAlive() then hit,required,travel=RocketEstimate(rocket,t,1+c.bot:GetSpellAmp(),distance) end
        end
    end
    local fired,reason=false,'issued'
    if not visible then reason='not_visible'
    elseif not t:IsAlive() then reason='dead'
    elseif not Targetable(t) then reason='not_targetable'
    elseif RocketWillFinish(c,t) then reason='rocket_in_flight'
    elseif C.Has(t,'modifier_item_sphere_target') then reason='spell_block'
    elseif not rocket then reason=slot>=0 and 'not_in_main_slots' or 'no_rocket_5'
    elseif not ready then reason='not_ready'
    elseif not inRange then reason='out_of_range'
    elseif hit<required then reason='not_lethal'
    else
        fired=FinishRocket(c,rocket,t,hit,required,travel)
        if not fired then reason='order_blocked' end
    end
    -- 只在已确认落地的回调记一次。不可观测的数值为 -1，已发单仍须与弹道和死亡回执对齐。
    print(string.format('[BOT][NueR] event=%s time=%.2f start=%.2f target_pid=%d visible=%s ready=%s in_range=%s distance=%.1f hp=%.1f damage=%.1f required_hp=%.1f fired=%s reason=%s',
        fired and 'landing_rocket' or 'landing_rocket_check',c.now,flight.start,flight.targetPid,
        tostring(visible),tostring(ready),inRange==nil and 'unknown' or tostring(inRange),
        distance,hp,hit,required,tostring(fired),reason))
    return fired
end

local function Finish(c,k,t)
    if not Targetable(t) or RocketWillFinish(c,t) or C.Has(t,'modifier_item_sphere_target') then return false end
    if C.Range(c,k.rocket,t) then
        local hit,required,travel=RocketEstimate(k.rocket,t,k.amp,C.Distance(c.bot,t))
        if FinishRocket(c,k.rocket,t,hit,required,travel) then return true end
    end
    if InRange(c,k.ex,t,false) then
        local hit=t:GetActualIncomingDamage((45+2*k.base*(1+k.stacks))*k.amp,DAMAGE_TYPE_MAGICAL)
        if hit>=t:GetHealth()+math.max(0,t:GetHealthRegen())*k.ex:GetCastPoint() then
            return C.Cast(c,k.ex,'entity',t)
        end
    end
    return false
end

local function LocalBurst(c,k,t,committed)
    if not Targetable(t) or RocketWillFinish(c,t) then return false end
    local rocket,shield=k.rocket,C.Has(t,'modifier_item_sphere_target')
    if shield and InRange(c,k.ex,t,false) then return C.Cast(c,k.ex,'entity',t) end
    if (committed or t:IsChanneling()) and Hex(c,k,t) then return true end
    if C.Ready(c,k.q) and (C.Range(c,k.ex,t) or InRange(c,k.w,t,false)) then
        local _,withQ=BestBurst(c,k,t,false)
        if withQ then return C.Cast(c,k.q,'none') end
    end
    local book=C.Item(c,'item_three_dimension')
    if committed and book and not shield and not C.Has(t,ghost) then
        if c.s.bookTarget==t and c.now<(c.s.bookUntil or 0) then return true end
        -- 书只给能立即接火箭或 W、Ex 双技能的爆发窗口，避免封住队友普攻却没有后手。
        local follow=InRange(c,rocket,t,false) or (InRange(c,k.ex,t,false) and InRange(c,k.w,t,false)
            and c.bot:GetMana()>=book:GetManaCost()+k.ex:GetManaCost()+k.w:GetManaCost()
            and C.Distance(c.bot,t)<=k.w:GetSpecialValueInt('max_lenth') and (C.Stable(t) or t:GetAttackTarget()~=nil))
        if follow and C.Ready(c,book) and C.Range(c,book,t) and not PhysicalFollow(c,t) and C.Cast(c,book,'entity',t) then
            c.s.bookTarget=t
            c.s.bookUntil=c.now+C.Distance(c.bot,t)/1275+0.15
            return true
        end
    end
    if k.hammerArrow and C.Ready(c,k.w) then
        local primary=BestBurst(c,k,t,false)>=t:GetHealth() and t or k.hammerPrimary
        local point=k.hammerArrow(c,k.w,primary)
        if point and C.Cast(c,k.w,'location',point) then return true end
    end
    if InRange(c,k.w,t,false) and (C.Stable(t) or t:IsHexed() or t:GetAttackTarget()~=nil) then
        local aim=Motion.Predict(c.bot,t,k.w:GetCastPoint()+C.Distance(c.bot,t)/3000)
        local reach=math.min(k.w:GetCastRange(),k.w:GetSpecialValueInt('max_lenth'))
        if aim and C.Cast(c,k.w,'location',aim.point,reach) then return true end
    end
    if InRange(c,k.ex,t,false) then return C.Cast(c,k.ex,'entity',t) end
    if InRange(c,rocket,t,false) and not shield and (committed or c.retreat or t:IsChanneling()) then
        -- 能斩杀的火箭已在 Finish 先交；其余火箭尽量在变形尾段命中。
        if C.Has(t,'modifier_item_yukkuri_stick_debuff') and not t:IsChanneling() then
            local impact=rocket:GetCastPoint()+C.Distance(c.bot,t)/800
            if Control.Evaluate(t,{ability=rocket,dimension='hard',impactDelay=impact}).decision~='ALLOW' then return false end
        end
        return FireRocket(c,rocket,t)
    end
    return false
end

local function CloseTarget(c,k)
    if not c.s.closeAt or c.now>=c.s.closeAt then
        c.s.closeAt=c.now+0.15
        c.s.closeTarget=nil
        local best
        for _,enemy in ipairs(c.enemies) do
            if Targetable(enemy) and not RocketWillFinish(c,enemy) then
                local surplus=BestBurst(c,k,enemy,false)-enemy:GetHealth()
                if surplus>=0 and (not best or surplus>best) then best=surplus;c.s.closeTarget=enemy end
            end
        end
    end
    local t=c.s.closeTarget
    if Targetable(t) and not RocketWillFinish(c,t) and BestBurst(c,k,t,false)>=t:GetHealth() then return t end
end

function G.Think(c,launch,hammerArrow)
    local k=Spells(c)
    if not c.retreat and C.Has(c.bot,'modifier_item_wanbaochui') then k.hammerArrow=hammerArrow end
    local t=c.s.landedTarget
    local landingWindow=c.now<(c.s.landedUntil or 0)
    local landed=landingWindow and Targetable(t) and C.Distance(c.bot,t)<=1100
    local best=CloseTarget(c,k)
    k.hammerPrimary=best
    local target,point,withQ,team,itemEntry=GlobalTarget(c,k)
    -- 先兑现首杀与刷新，多人 R 就绪时仍可优先发起下一次团控。
    if landed and Finish(c,k,t) then return true end
    if best and (not landed or best~=t) and Finish(c,k,best) then return true end
    if not team then
        if landingWindow and k.stick and (not landed or not C.Range(c,k.stick,t)
            or t:IsStunned() or t:IsHexed() or RocketWillFinish(c,t)) then
            -- 主目标已被控住或脱离时，可把杖交给正在施法、引导或攻击友方英雄的第二人。
            for _,enemy in ipairs(c.enemies) do
                if enemy~=t and Targetable(enemy) and C.Range(c,k.stick,enemy) then
                    local victim=enemy:GetAttackTarget()
                    if (enemy:IsChanneling() or enemy:IsCastingAbility() or C.Valid(victim) and victim:IsHero()
                        and victim:GetTeam()==c.bot:GetTeam()) and Hex(c,k,enemy) then return true end
                end
            end
        end
        if landed and LocalBurst(c,k,t,true) then return true end
        if best and (not landed or best~=t) and LocalBurst(c,k,best,true) then return true end
    end
    if target then
        if withQ and C.Cast(c,k.q,'none') then return true end
        -- 已见落点反控时先开持续驱散；飞行期间不再插入物品动作。
        local dragon=C.Item(c,'item_dragon_star')
        if dragon and not C.Has(c.bot,'modifier_item_dragon_star_buff') then
            for _,enemy in ipairs(c.s.world.enemies) do
                if enemy~=target and Targetable(enemy) and GetUnitToLocationDistance(enemy,point)<850
                    and (enemy:IsCastingAbility() or (c.s.controlLandings or 0)>=2) then
                    if C.Cast(c,dragon,'none') then return true end
                end
            end
        end
        if launch(c,k.r,target,point,team,itemEntry) then c.s.globalTarget=nil;return true end
    end
    if (c.engage or c.lane or c.retreat) and (Finish(c,k,c.target) or LocalBurst(c,k,c.target,c.engage)) then return true end
    -- 尚无收头目标时也可利用一条已经成形的多人箭线，先于闲置续 Q 和清兵。
    if k.hammerArrow and not landed and not best and C.Ready(c,k.w) then
        local point=k.hammerArrow(c,k.w,nil)
        if point and C.Cast(c,k.w,'location',point) then return true end
    end
    -- 无需等到出现敌人再开 Q。周转蓝充足时在走线、刷钱期间也续上；已能收头的动作优先。
    if C.Ready(c,k.q) then
        local reserve=0
        for _,a in ipairs({k.ex,k.w,k.r}) do
            if a:GetLevel()>0 then reserve=reserve+a:GetManaCost() end
        end
        if c.bot:GetMana()>=k.q:GetManaCost()+reserve and C.Cast(c,k.q,'none') then return true end
    end
    return C.Farm(c,k.w,'location',140,math.min(k.w:GetCastRange(),k.w:GetSpecialValueInt('max_lenth')))
end

return G
