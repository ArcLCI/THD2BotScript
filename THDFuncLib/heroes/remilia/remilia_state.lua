-- 双定位共用动作入口；普通决策低频扫描，W蓄力/往返与物品确认使用自然回调推进。
local Profile = require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Illusions = require(GetScriptDirectory()..'/THDFuncLib/illusion')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local G = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Zones = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local Tower = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Inventory = require(GetScriptDirectory()..'/THDFuncLib/heroes/remilia/remilia_inventory')
local LaneTrace = require(GetScriptDirectory()..'/THDFuncLib/heroes/remilia/remilia_lane_trace')
local ShardTrace = require(GetScriptDirectory()..'/THDFuncLib/heroes/remilia/remilia_shard_trace')
local M = {}
local Q,W,E,R='ability_thdots_remilia01','ability_thdots_remilia02','ability_thdots_remilia03','ability_thdots_remilia04'
local OUT,RETURN='modifier_thdots_Remilia02_action','modifier_thdots_Remilia02_action_stage2'
local BAT='modifier_thdots_Remilia03_think_interval'
local SHIELDS={item_trinity='modifier_item_trinity_active_shield',item_esdw='modifier_item_esdw_active_shield'}
local LAMP='modifier_item_tsundere_invulnerable'
local HORSE='modifier_item_horse_king_open'
local JUMP='modifier_item_nb9ball'
local SHARD='ability_thdots_remilia_shard'
local SHARD_PUSH='modifier_ability_thdots_remilia_shard_knockback_both'
local RBeforeAction
local WMovePlan,WMoveLanding,WMoveThreats
local function Now() return DotaTime() end
local function HP(bot) return bot:GetHealth()/math.max(1,bot:GetMaxHealth()) end
local function Valid(unit) return Actions.ValidTarget(unit) end
local function Special(a,key,fallback)
    local value=a and a:GetSpecialValueFloat(key) or 0
    return value>0 and value or fallback
end
local function Ready(a)
    return a and not a:IsNull() and (string.sub(a:GetName(),1,5)=='item_' or a:GetLevel()>0)
        and not a:IsHidden() and a:IsFullyCastable()
end
local function Disabled(bot) return bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() end
local function Busy(bot)
    local a=bot:GetCurrentActiveAbility()
    return bot:IsUsingAbility() or bot:IsCastingAbility() or bot:IsChanneling()
        or (a and (a:IsInAbilityPhase() or a:IsChanneling()))
end
local function Copy(p) return Vector(p.x,p.y,p.z) end
local function Angle(origin,point) return math.deg(math.atan2(point.y-origin.y,point.x-origin.x))%360 end
local function AngleError(a,b) return math.abs((a-b+540)%360-180) end
local function Point(origin,angle,distance)
    local r=math.rad(angle)
    return Vector(origin.x+math.cos(r)*distance,origin.y+math.sin(r)*distance,origin.z)
end
function M.IsHero(bot)
    return bot~=nil and not bot:IsNull() and bot:GetUnitName()=='npc_dota_hero_warlock' and bot:IsHero() and not bot:IsIllusion()
end
local function State(bot)
    if not bot.THD_Remilia then
        bot.THD_Remilia={generation=0,nextScan=-90,retryAt=-90,lastR=-90,lastHorse=-90,shortFailures=0,
            itemSlots=setmetatable({}, {__mode='k'}),itemRetry=setmetatable({}, {__mode='k'})}
    end
    return bot.THD_Remilia
end
local function Log(bot,event,reason,extra)
    local s=State(bot)
    local lifecycle=event=='channel_observed' or event=='release_order' or event=='w_distance'
        or event=='w_motion' or event=='w_return'
        or event=='short_charge_disabled' or event=='w_mobility' or (event=='order' and reason=='w')
    local preparation=event=='candidate' or event=='release' or event=='w_scan'
    local ultimate=event=='r_policy' or ((event=='order' or event=='cast_observed' or event=='unconfirmed')
        and (reason=='r_on' or reason=='r_off'))
    local shard=event=='shard_plan' or event=='shard_effect'
        or ((event=='order' or event=='cast_observed' or event=='unconfirmed') and string.sub(reason or '',1,6)=='shard_')
    local q=reason=='q' or reason=='q_window'
    local e=string.sub(reason or '',1,2)=='e_'
    local decision=event=='w_release_decision'
    local dropped=0
    if lifecycle or preparation or ultimate or shard or q or e or decision then
        -- Q/E各留每60秒预算，后半场仍可观察；不占用W/R/魔晶原有独立预算。
        local key=decision and 'wDecisionLog' or q and 'qLog' or e and 'eLog' or ultimate and 'rLog' or shard and 'shardLog' or lifecycle and 'wLifeLog' or 'wPrepLog'
        local budget=s[key]
        if not budget or Now()-budget.at>=60 then budget={at=Now(),count=0,dropped=budget and budget.dropped or 0};s[key]=budget end
        if budget.count>=(decision and 96 or (lifecycle or ultimate or shard or q or e) and 64 or 48) then budget.dropped=(budget.dropped or 0)+1;return end
        budget.count=budget.count+1
        dropped=budget.dropped or 0;budget.dropped=0
    else
        if (s.logCount or 0)>=240 then return end
        s.logCount=(s.logCount or 0)+1
    end
    print(string.format('[BOT][Remilia] revision=R14 diag=R14-SHARD-TRACE pid=%d t=%.3f profile=%s generation=%d phase=%s event=%s reason=%s log_dropped=%d %s',
        bot:GetPlayerID(),Now(),s.profile or 'frontline',s.generation,s.phase or 'idle',event,reason or '-',dropped,extra or ''))
end
local function ProfileFor(bot,s)
    if s.phase or s.pending then return s.profile or 'frontline' end
    local profile=Profile.GetProfile(bot)
    s.profile=profile=='damage' and 'damage' or 'frontline'
    return s.profile
end
local function WChanneling(bot,w)
    return w and (w:IsChanneling() or (bot:IsChanneling() and bot:GetCurrentActiveAbility()==w))
end
local function RealW(bot)
    local w=bot:GetAbilityByName(W)
    return (w and w:IsInAbilityPhase()) or WChanneling(bot,w)
        or bot:HasModifier(OUT) or bot:HasModifier(RETURN)
end
function M.Protected(bot) return Actions.RemiliaProtected(bot) end
function M.IsActive(bot)
    if not M.IsHero(bot) then return false end
    local s=State(bot)
    return s.phase~=nil or M.Protected(bot) or Inventory.Active(bot)
end
local function Item(bot,name)
    local s=State(bot)
    local ready=bot.THD_RemiliaItemReady or {}
    for slot=0,5 do
        local a=bot:GetItemInSlot(slot)
        if a and a:GetName()==name and Now()>=(ready[a] or -90) and Now()>=(s.itemRetry[a] or -90) then return a end
    end
end
local function ObserveItems(bot,s)
    bot.THD_RemiliaItemReady=bot.THD_RemiliaItemReady or setmetatable({}, {__mode='k'})
    for slot=0,8 do
        local a=bot:GetItemInSlot(slot)
        if a then
            local old=s.itemSlots[a]
            if slot<=5 and old and old>=6 then bot.THD_RemiliaItemReady[a]=Now()+6.1 end
            s.itemSlots[a]=slot
        end
    end
end
local function SpellTarget(bot,u)
    return Illusions.IsEnemyHeroCandidate(bot,u,false) and not u:IsInvulnerable() and not u:IsMagicImmune()
end
local function Controlled(u)
    if not Valid(u) then return 0 end
    local snapshot=Control.Query(u)
    return snapshot.valid and snapshot.movement.active and snapshot.movement.remaining or 0
end
local function WTargetSample(s,target)
    s.wTargetMotion=s.wTargetMotion or setmetatable({}, {__mode='k'})
    local now=Now()
    local previous=s.wTargetMotion[target]
    if previous and previous.at==now then return previous end
    local snapshot=Control.Query(target)
    local movement=snapshot.valid and snapshot.movement or nil
    local known=movement and movement.active and not movement.unknown and movement.remaining>0
    local location=Copy(target:GetLocation())
    local gap=previous and now-previous.at or 0
    local delta=previous and G.Distance(location,previous.location) or -1
    local observed=previous and gap>0 and gap<=0.25
    local forcedUntil=previous and previous.forcedUntil or -90
    if known and observed and delta>6 then forcedUntil=now+0.15 end
    -- 只冻结有剩余时长、且连续坐标证实静止的眩晕/缠绕；变羊和受控强制位移不能按原地处理。
    local sample={at=now,location=location,control=known and movement.remaining or 0,known=known==true,
        fixed=known==true and observed and previous.known and delta<=6 and now>=forcedUntil,
        forcedUntil=forcedUntil,observedMove=delta,
        stability=math.max(0,math.min(1,target:GetMovementDirectionStability())),
        immune=target:HasModifier('modifier_thdots_yasaka04_buff')}
    s.wTargetMotion[target]=sample
    return sample
end
local function WPredict(target,eta,sample)
    if sample and sample.fixed then
        -- 控制覆盖到达时刻则使用当前点；控制先结束时只外推剩余自由移动时间，避免沿旧速度虚构位移。
        local free=math.max(0,eta-sample.control)
        if free<=0 then return Copy(sample.location),'controlled_fixed' end
        return target:GetExtrapolatedLocation(free),'controlled_then_free'
    end
    return target:GetExtrapolatedLocation(eta),sample and sample.known and 'control_motion_unconfirmed' or 'moving'
end
-- 2019 API只承诺GetCastPoint是前摇；物品修正是否已计入没有说明，按实际前摇边沿记录，不重复乘修正。
local function QGeometry(bot,q)
    local talent=bot:HasModifier('modifier_ability_thdots_remilia_talent_1')
    return Special(q,'length',1500)*(talent and 2 or 1), Special(q,'move_speed',1250)*(talent and 2 or 1)
end
local function Context(bot,s)
    if s.context and Now()<s.nextScan then return s.context end
    s.nextScan=Now()+0.2
    ObserveItems(bot,s)
    local profile=ProfileFor(bot,s)
    local q=bot:GetAbilityByName(Q)
    local range=QGeometry(bot,q)
    local c={at=Now(),profile=profile,enemies={},targets={},allies={},creeps={},near=0,close=0,attackers=0,nearest=math.huge}
    c.retreat=bot:GetActiveMode()==BOT_MODE_RETREAT
    c.seriousRetreat=c.retreat and (bot:GetActiveModeDesire()>=0.95 or HP(bot)<0.4)
    c.combat=bot:GetActiveMode()==BOT_MODE_ATTACK or bot:GetActiveMode()==BOT_MODE_ROAM
    c.recent=bot:WasRecentlyDamagedByAnyHero(2) or bot:WasRecentlyDamagedByTower(2)
    -- 大于1600的神枪距离不能交给GetNearbyHeroes；全列表仍只保留Bot可见单位。
    for _,u in ipairs(GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}) do
        if Valid(u) and GetUnitToUnitDistance(bot,u)<=math.max(1600,range+200) then
            c.enemies[#c.enemies+1]=u
            local d=GetUnitToUnitDistance(bot,u)
            c.nearest=math.min(c.nearest,d)
            if d<=900 then c.near=c.near+1 end
            if d<=300 then c.close=c.close+1 end
            if d<=700 and u:GetAttackTarget()==bot then c.attackers=c.attackers+1 end
            if SpellTarget(bot,u) then c.targets[#c.targets+1]=u end
        end
    end
    for _,u in ipairs(bot:GetNearbyHeroes(1500,false,BOT_MODE_NONE)) do
        if u~=bot and Valid(u) and not u:IsIllusion() then c.allies[#c.allies+1]=u end
    end
    for _,u in ipairs(bot:GetNearbyLaneCreeps(500,true)) do if Valid(u) then c.creeps[#c.creeps+1]=u end end
    for _,u in ipairs(bot:GetNearbyNeutralCreeps(500)) do if Valid(u) then c.creeps[#c.creeps+1]=u end end
    c.farming=not c.retreat and c.near==0 and not c.recent
    s.context=c
    return c
end
local function SafePath(bot,c,origin,landing)
    if type(IsLocationPassable)=='function' and not IsLocationPassable(landing) then return false end
    if not c.towers then c.towers=Tower.Observe(bot,'remilia').towers end
    for _,tower in ipairs(c.towers) do
        if G.SegmentIntersectsCircle(origin,landing,tower,100) then return false end
    end
    if not c.zones then c.zones=Zones.Get(bot) end
    for _,zone in ipairs(c.zones) do
        if G.SegmentIntersectsCircle(origin,landing,zone,64) then return false end
    end
    return true
end
local function AllyCount(c,point,radius)
    local count=0
    for _,u in ipairs(c.allies) do if Valid(u) and G.Distance(u:GetLocation(),point)<=radius then count=count+1 end end
    return count
end
local function HasShield(bot)
    for _,modifier in pairs(SHIELDS) do if bot:HasModifier(modifier) then return true end end
    return false
end
local function WStep(s)
    -- 新局150距离步进约0.067秒；只用本机合格轨迹逐步校准，不将0.05定时器当作实际到达时间。
    return math.max(0.05,math.min(0.09,s.wStepDt or 1/15))
end
local function FriendlyTowerAt(bot,c,origin)
    -- 己方塔仅作为可见、仍有生命的掩护；不能把它的存在当作已经转火敌方英雄。
    if not c.friendlyTowers then c.friendlyTowers=bot:GetNearbyTowers(900,false) end
    local best
    for _,tower in ipairs(c.friendlyTowers) do
        if Valid(tower) and tower:GetHealth()>=tower:GetMaxHealth()*0.3 then
            local center=tower:GetLocation()
            local distance=G.Distance(origin,center)
            local range=tower:GetAttackRange()
            if distance<=range-160 and (not best or distance<best.distance) then
                best={unit=tower,center=Copy(center),range=range,distance=distance}
            end
        end
    end
    return best
end
local function WEscapeNeed(bot,s,c,preparing)
    local health=HP(bot)
    local hit=bot:WasRecentlyDamagedByAnyHero(1.5)
    local latched=preparing and s.plan and s.plan.mobility=='escape'
    if not c.retreat and not latched and not (health<0.3 and hit) then return false,'no_urgent_retreat',0 end
    local origin=bot:GetLocation()
    local pursuers=0
    for _,u in ipairs(c.enemies) do
        if Valid(u) and not Disabled(u) then
            local distance=G.Distance(origin,u:GetLocation())
            local targeting=distance<=800 and u:GetAttackTarget()==bot
            local closing=distance<=650 and not u:IsRooted() and bot:WasRecentlyDamagedByHero(u,1.5)
                and G.Distance(origin,u:GetExtrapolatedLocation(0.35))<=distance-40
            if targeting or closing then pursuers=pursuers+1 end
        end
    end
    if pursuers==0 then return false,'no_visible_pursuit',0 end
    local outnumbered=pursuers>=3 and pursuers>AllyCount(c,origin,700)+1
    if not (health<0.4 or (pursuers>=2 and hit and health<0.65) or (outnumbered and hit)) then
        return false,'pressure_manageable',pursuers
    end
    if FriendlyTowerAt(bot,c,origin) and not (health<0.28 or (pursuers>=2 and hit and health<0.5) or outnumbered) then
        return false,'allied_tower_cover',pursuers
    end
    return true,'visible_pursuit_danger',pursuers
end
local function WOpportunity(bot,s,c,target,origin)
    local help=0
    for _,ally in ipairs(c.allies) do
        if Valid(ally) and ally:GetHealth()>=ally:GetMaxHealth()*0.35 and not Disabled(ally) then
            local reach=math.min(800,ally:GetAttackRange()+ally:GetCurrentMovementSpeed()+200)
            if G.Distance(ally:GetLocation(),origin)<=reach then help=help+1 end
        end
    end
    local tower=FriendlyTowerAt(bot,c,origin)
    local towerHelp=tower~=nil and G.Distance(target:GetLocation(),tower.center)>=tower.distance+250
    local enemies=0
    for _,u in ipairs(c.enemies) do
        if Valid(u) and (G.Distance(u:GetLocation(),origin)<=900 or GetUnitToUnitDistance(u,target)<=900) then
            enemies=enemies+1
        end
    end
    -- 单挑只估计眼前可支付的Q/E、三秒实际普攻接触与受击余量，不使用原版Warlock技能估值。
    local w,q,e=bot:GetAbilityByName(W),bot:GetAbilityByName(Q),bot:GetAbilityByName(E)
    local mana=math.max(0,bot:GetMana()-w:GetManaCost())
    local burst=bot:HasModifier('modifier_item_wanbaochui') and target:GetActualIncomingDamage(400,DAMAGE_TYPE_MAGICAL) or 0
    if Ready(q) and mana>=q:GetManaCost() then
        burst=burst+target:GetActualIncomingDamage(Special(q,'damage',100),DAMAGE_TYPE_PURE);mana=mana-q:GetManaCost()
    end
    if Ready(e) and mana>=e:GetManaCost() then
        burst=burst+target:GetActualIncomingDamage(Special(e,'damage_per_sec',40)*1.2,DAMAGE_TYPE_MAGICAL)
    end
    local output=burst+target:GetActualIncomingDamage(bot:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL)
        *3/math.max(0.1,bot:GetSecondsPerAttack())*0.65
    local exposure=3+math.min(1.5,G.Distance(origin,target:GetLocation())/150*WStep(s)+0.3)
    local pressure=bot:GetActualIncomingDamage(target:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL)
        *exposure/math.max(0.1,target:GetSecondsPerAttack())+bot:GetMaxHealth()*0.25
    local duel=enemies==1 and HP(bot)>=0.65 and bot:GetHealth()>=target:GetHealth()*1.15
        and bot:GetHealth()-pressure>=bot:GetMaxHealth()*0.3
        and output>=(target:GetHealth()+target:GetHealthRegen()*3)*0.8
    return {help=help,tower=towerHelp,duel=duel,output=output,pressure=pressure,good=help>0 or towerHelp or duel}
end
local function WGuard(w,plan)
    -- 动态释放可延至远端，R预算必须覆盖实时最大蓄力和完整往返，而非最初候选距离。
    local maxGrid=math.ceil(w:GetChannelTime()*3000/150)
    return math.max(0,w:GetCastPoint())+w:GetChannelTime()+(maxGrid*2+2)*plan.step+0.4
end
local function WGeometry(w,s,c,target,origin,radius,preparing,allowMoving)
    local channel=math.max(0,w:GetChannelTime())
    local maxGrid=math.floor(channel*3000/150+0.001)
    if maxGrid<1 then return nil,'channel_unavailable' end
    -- 普通扫描不增加频率；仅在已取得的短准备窗口内复核当前目标，最多枚举十个实际位移档。
    local full=s.shortDisabled or (preparing and (s.prepSamples or 0)>=2 and (s.prepGap or 0)>0.035)
    local sample=WTargetSample(s,target)
    local control,stability=sample.control,sample.stability
    local current=sample.location
    local best,reason=nil,'predicted_grid_miss'
    for grid=full and maxGrid or 1,maxGrid do
        local nominal=(grid-0.5)*0.05
        local charge=full and channel or math.max(0.01,math.min(channel,nominal+(s.wReleaseBias or 0)))
        local step=WStep(s)
        local impact=math.max(0,w:GetCastPoint())+(s.wStartMargin or 0.05)+charge+(grid+1)*step+0.1
            +(preparing and 0 or 0.15)
        local predicted,prediction=WPredict(target,impact,sample)
        local angle=Angle(origin,predicted)
        local endpoint=Point(origin,angle,grid*150)
        local error=G.Distance(predicted,endpoint)
        local locked=sample.fixed and control>=impact+0.08
        local movement=G.Distance(current,predicted)
        local free=math.max(0,impact-(sample.fixed and control or 0))/math.max(0.01,impact)
        -- 前排允许移动预判；方向越不稳、自由移动越久，抓取圆中预留的误差就越大。
        local margin=locked and 60 or 30+math.min(55,(1-stability)*movement*free*0.35)
        if error<=radius-margin then
            if c.profile=='damage' and not locked and not allowMoving then reason='control_window'
            elseif not locked and stability<0.35 and movement*free>100 then reason='movement_unstable'
            else
                local quality=radius-margin-error-impact*12
                if not best or quality>best.quality then
                    best={target=target,location=endpoint,predicted=predicted,origin=Copy(origin),angle=angle,
                        grid=grid,charge=charge,nominal=nominal,full=full,channel=channel,impact=impact,radius=radius,step=step,
                        controlled=locked,control=control,stability=stability,error=error,margin=margin,quality=quality,
                        prediction=prediction}
                end
            end
        end
    end
    return best,reason
end
local function WPlan(bot,s,c,target,preparing)
    local w,e=bot:GetAbilityByName(W),bot:GetAbilityByName(E)
    if not Ready(w) then return nil,'w_unavailable' end
    if bot:IsSilenced() or bot:IsRooted() or c.seriousRetreat then return nil,'self_control_or_retreat' end
    if HP(bot)<0.65 and c.attackers>=2 then return nil,'incoming_pressure' end
    if HP(bot)<(c.profile=='damage' and 0.65 or 0.55) then return nil,'health' end
    if not SpellTarget(bot,target) then return nil,'target_invalid' end
    -- 游戏抓取循环明确跳过此保护状态；只能在Bot当前可见时读取，不把它列为可抓对象。
    if target:HasModifier('modifier_thdots_yasaka04_buff') then return nil,'capture_immunity' end
    local origin=bot:GetLocation()
    local distance=GetUnitToUnitDistance(bot,target)
    if distance<320 then return nil,'already_close' end
    local radius=bot:HasModifier('modifier_item_wanbaochui') and 230 or 140
    local opportunity=WOpportunity(bot,s,c,target,origin)
    local plan,reason=WGeometry(w,s,c,target,origin,radius,preparing,opportunity.good)
    if not plan then return nil,reason end
    local endpoint,impact=plan.location,plan.impact
    local enemies=0
    for _,u in ipairs(c.enemies) do
        if Valid(u) then
            local p=WPredict(u,impact,WTargetSample(s,u))
            if G.Distance(p,endpoint)<=radius+60 and u~=target then return nil,'capture_ambiguous' end
            if G.Distance(p,endpoint)<700 then enemies=enemies+1 end
        end
    end
    local allies=AllyCount(c,origin,800)
    if enemies>allies+1 or enemies>2 then return nil,'landing_outnumbered' end
    if not SafePath(bot,c,origin,endpoint) then return nil,'unsafe_path' end
    local eReady=Ready(e)
    -- E未就绪不禁止W，但不能把不可施放的E虚算成击杀伤害或落地保护。
    local damage=(bot:HasModifier('modifier_item_wanbaochui') and target:GetActualIncomingDamage(400,DAMAGE_TYPE_MAGICAL) or 0)
        +(eReady and target:GetActualIncomingDamage(Special(e,'damage_per_sec',40)*1.2,DAMAGE_TYPE_MAGICAL) or 0)
    local kill=damage>target:GetHealth()+target:GetHealthRegen()*impact
    local shot=s.qShot
    local valuable=kill or opportunity.good or (shot and shot.target==target and (shot.reason=='interrupt' or shot.reason=='kill'))
    if not valuable then return nil,'no_capture_advantage' end
    -- 前排可在安全单挑中主动抓回；E冷却且承压时要求接应或先确认实际护盾。
    local exposed=not eReady and not kill and ((enemies>=2 and allies<enemies)
        or (allies==0 and not opportunity.tower and c.recent and HP(bot)<0.65))
    plan.needsShield=exposed and not HasShield(bot)
    if plan.needsShield and (bot:IsMuted() or not (Ready(Item(bot,'item_trinity')) or Ready(Item(bot,'item_esdw')))) then
        return nil,'e_unavailable_pressure'
    end
    plan.kill=kill;plan.enemyCount=enemies;plan.allies=allies;plan.eReady=eReady
    plan.opportunity=opportunity;plan.allowMoving=opportunity.good
    -- 接应、优势单挑或己方塔的回拉收益使一级W也能优先于普通消耗；安全/歧义条件保持。
    plan.priority=valuable
    plan.score=(kill and 1000 or 0)+(plan.controlled and 180 or 0)+plan.quality+allies*20-distance*0.03
        -(eReady and 0 or 60)+opportunity.help*120+(opportunity.tower and 220 or 0)+(opportunity.duel and 100 or 0)
    return plan
end
local function WDetail(plan)
    local opportunity=plan.opportunity or {}
    return string.format('target=%s grid=%d charge=%.3f full=%s impact=%.3f control=%.3f stability=%.2f e_ready=%s shield_required=%s origin=%.1f,%.1f predicted=%.1f,%.1f landing=%.1f,%.1f error=%.1f margin=%.1f step=%.3f priority=%s prediction=%s purpose=%s support_allies=%d tower_support=%s duel_advantage=%s duel_output=%.1f duel_pressure=%.1f escape_reason=%s pursuers=%d',
        plan.target and plan.target:GetUnitName() or 'none',plan.grid,plan.charge,tostring(plan.full),plan.impact,plan.control,plan.stability,
        tostring(plan.eReady),tostring(plan.needsShield),plan.origin.x,plan.origin.y,plan.predicted.x,plan.predicted.y,
        plan.location.x,plan.location.y,plan.error,plan.margin,plan.step,tostring(plan.priority),plan.prediction or 'unknown',plan.mobility or 'capture',
        opportunity.help or 0,tostring(opportunity.tower==true),tostring(opportunity.duel==true),opportunity.output or 0,opportunity.pressure or 0,
        plan.escapeReason or 'none',plan.escapePursuers or 0)
end
local function WChargeGrid(s,elapsed,maxGrid)
    -- 用现有单格校准换算实际150格点；指示器额外前置60不能当作落点。
    return math.max(1,math.min(maxGrid,math.ceil((elapsed-(s.wReleaseBias or 0))/0.05-0.0001)))
end
local function BeginWDecision(bot,s,c)
    local plan,f=s.plan,s.wMotion
    local maxGrid=f.maxGrid
    if plan.mobility then
        -- 突进/撤退只执行起手选定距离，不借抓取窗口扫描追踪目标或改变用途。
        s.wDecision={initialGrid=plan.grid,initialCharge=plan.charge,targetName=plan.target and plan.target:GetUnitName() or 'none',
            nearGrid=plan.grid,farGrid=plan.grid,anchor=plan.grid*150,logs=0,nextLog=-90}
        return
    end
    local p=plan.target:GetLocation()
    local along=(p.x-plan.origin.x)*f.x+(p.y-plan.origin.y)*f.y
    local total=math.max(0,bot:GetAbilityByName(W):GetCastPoint())+(s.wStartMargin or 0.05)
        +plan.channel+(maxGrid+1)*plan.step+0.1
    local reach=plan.target:GetCurrentMovementSpeed()*total+plan.radius
    local farGrid=math.min(maxGrid,math.max(plan.grid,math.ceil((along+reach)/150)))
    -- 空抓兜底也不能主动延伸至已知危险落点；沿原朝向收回到已确认安全的远端。
    while farGrid>plan.grid and not SafePath(bot,c,plan.origin,
        Vector(plan.origin.x+f.x*farGrid*150,plan.origin.y+f.y*farGrid*150,plan.origin.z)) do farGrid=farGrid-1 end
    s.wDecision={initialGrid=plan.grid,initialCharge=plan.charge,targetName=plan.target:GetUnitName(),anchor=along,
        nearGrid=math.max(1,math.min(plan.grid,math.floor((along-reach)/150))),
        farGrid=farGrid,
        context={enemies=c.enemies,allies=c.allies,towers=c.towers,zones=c.zones},nextHeroes=Now()+0.1,nextSafety=Now()+0.2,
        logs=0,nextLog=-90}
end
local function WChargeContext(bot,s,now)
    local d,plan=s.wDecision,s.plan
    local c=d.context
    -- 只在本次至多0.5秒的蓄力内刷新可见英雄；不逐帧重跑普通技能/兵线候选。
    if now>=d.nextHeroes then
        c.enemies={}
        for _,u in ipairs(GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}) do
            if Valid(u) and G.Distance(u:GetLocation(),plan.origin)<=s.wMotion.maxGrid*150+plan.radius+700 then
                c.enemies[#c.enemies+1]=u
            end
        end
        d.nextHeroes=now+0.1
    end
    if now>=d.nextSafety then
        c.towers=Tower.Observe(bot,'remilia_w').towers;c.zones=Zones.Get(bot);d.nextSafety=now+0.2
    end
    return c
end
local function WReleaseWindow(bot,s,c,sample,lower,upper,wait,gap,projectionOnly)
    local plan,d,f=s.plan,s.wDecision,s.wMotion
    local middle=(lower+upper)*0.5
    local grid=WChargeGrid(s,middle,f.maxGrid)
    local lowGrid=WChargeGrid(s,lower,f.maxGrid)
    local highGrid=WChargeGrid(s,upper,f.maxGrid)
    local function Landing(g) return Vector(plan.origin.x+f.x*g*150,plan.origin.y+f.y*g*150,plan.origin.z) end
    local location,low,high=Landing(grid),Landing(lowGrid),Landing(highGrid)
    local nominal=(grid-0.5)*0.05
    local charge=math.max(0.01,math.min(plan.channel,nominal+(s.wReleaseBias or 0)))
    -- 预测从当前样本到抓取的剩余时间；下一回调要加等待，已过去的蓄力/前摇不再重复计入。
    local eta=wait+(grid+1)*plan.step+0.1
    local result={grid=grid,lowGrid=lowGrid,highGrid=highGrid,location=location,nominal=nominal,charge=charge,eta=eta,
        ready=middle>=charge-gap*0.5,error=-1,worst=-1,margin=0,slack=-9999,reason='target_lost'}
    result.safe=SafePath(bot,c,plan.origin,location)
        and (lowGrid==grid or SafePath(bot,c,plan.origin,low)) and (highGrid==grid or SafePath(bot,c,plan.origin,high))
    local lowEta=wait+(lowGrid+1)*plan.step+0.1
    local highEta=wait+(highGrid+1)*plan.step+0.1
    local inRange=grid>=d.nearGrid and grid<=d.farGrid
    result.fallbackSafe=result.safe and inRange
    -- 空抓收尾也要复核人数和歧义；不能因覆盖先失败，就绕过这些释放安全条件。
    if not projectionOnly then
        local count=0
        for _,u in ipairs(c.enemies) do
            if Valid(u) then
                local other=u==plan.target and sample or WTargetSample(s,u)
                local p=WPredict(u,eta,other)
                local lp=lowGrid==grid and p or WPredict(u,lowEta,other)
                local hp=highGrid==grid and p or WPredict(u,highEta,other)
                local distance=math.min(G.Distance(p,location),G.Distance(lp,low),G.Distance(hp,high))
                if u~=plan.target and distance<=plan.radius+60 then result.hazard='capture_ambiguous' end
                if distance<700 then count=count+1 end
            end
        end
        if not result.hazard and (count>AllyCount(c,plan.origin,800)+1 or count>2) then result.hazard='landing_outnumbered' end
        result.fallbackSafe=result.fallbackSafe and result.hazard==nil
    end
    if not sample then
        result.reason=not result.safe and 'unsafe_path' or result.hazard or 'target_lost'
        return result
    end
    local predicted,prediction=WPredict(plan.target,eta,sample)
    local lowPredicted=lowGrid==grid and predicted or WPredict(plan.target,lowEta,sample)
    local highPredicted=highGrid==grid and predicted or WPredict(plan.target,highEta,sample)
    local locked=sample.fixed and sample.control>=math.max(eta,lowEta,highEta)+0.08
    local movement=G.Distance(sample.location,predicted)
    local free=math.max(0,eta-(sample.fixed and sample.control or 0))/math.max(0.01,eta)
    local margin=locked and 60 or 30+math.min(55,(1-sample.stability)*movement*free*0.35)
    result.predicted=predicted;result.prediction=prediction;result.controlled=locked;result.margin=margin
    result.error=G.Distance(predicted,location)
    -- 起点区间跨格时按可能落点的最差覆盖评估，不能只用中点掩盖一次150误差。
    result.worst=math.max(result.error,G.Distance(lowPredicted,low),G.Distance(highPredicted,high))
    result.slack=plan.radius-margin-result.worst
    if not inRange then result.reason='outside_range'
    elseif not result.safe then result.reason='unsafe_path'
    elseif result.hazard then result.reason=result.hazard
    elseif sample.immune then result.reason='capture_immunity'
    elseif result.slack<0 then result.reason='no_coverage'
    elseif s.profile=='damage' and not locked and not plan.allowMoving then result.reason='control_window'
    elseif not locked and sample.stability<0.35 and movement*free>100 then result.reason='movement_unstable'
    else result.viable=true;result.reason='covered' end
    return result
end
local function WClosestWindow(bot,s,c,sample,current,lower,upper,gap,now)
    local d=s.wDecision
    if now<(d.nextFallback or -90) and (not d.fallbackGrid or current.grid<=d.fallbackGrid)
    and d.fallbackFixed==sample.fixed then return end
    d.nextFallback=now+0.1;d.fallbackFixed=sample.fixed;d.fallbackGrid=nil;d.fallbackScore=nil
    local middle=(lower+upper)*0.5
    -- 当前/下窗均不覆盖时，低频寻找余下格点里最贴近目标的安全路径；不按最大移速盲推至满距离。
    -- 这里只比较固定目标几何，实际释放仍必须通过本回调人数、歧义和路径检查。
    for grid=math.max(current.grid,d.nearGrid),d.farGrid do
        local center=math.max(0.01,math.min(s.plan.channel,(grid-0.5)*0.05+(s.wReleaseBias or 0)))
        local wait=math.max(0,center-middle)
        local window=WReleaseWindow(bot,s,c,sample,lower+wait,upper+wait,wait,gap,true)
        if window.fallbackSafe then
            local score=window.worst+wait*15
            if not d.fallbackScore or score<d.fallbackScore then d.fallbackScore=score;d.fallbackGrid=window.grid end
        end
    end
end
local function WDecisionLog(bot,s,current,nextWindow,reason,releasing,lower,upper,gap,sample)
    local d=s.wDecision
    -- 每次W至多7条观察加1条最终决策，独立分钟预算不挤掉往返/单格诊断。
    if not releasing and (d.logs>=7 or Now()<d.nextLog) then return end
    d.logs=d.logs+1;d.nextLog=Now()+0.075
    local function Window(prefix,v)
        return string.format('%s_grid=%d %s_grids=%d:%d %s_eta=%.3f %s_error=%.1f %s_worst=%.1f %s_margin=%.1f %s_slack=%.1f %s_ready=%s %s_safe=%s %s_reason=%s %s_landing=%.1f,%.1f %s_pred=%.1f,%.1f %s_prediction=%s %s_fallback_safe=%s',
            prefix,v.grid,prefix,v.lowGrid,v.highGrid,prefix,v.eta,prefix,v.error,prefix,v.worst,prefix,v.margin,
            prefix,v.slack,prefix,tostring(v.ready),prefix,tostring(v.safe),prefix,v.reason,prefix,v.location.x,v.location.y,
            prefix,v.predicted and v.predicted.x or -9999,v.predicted and v.predicted.y or -9999,
            prefix,v.prediction or 'unavailable',prefix,tostring(v.fallbackSafe))
    end
    Log(bot,'w_release_decision',reason,string.format('action=%s target=%s initial_grid=%d range=%d:%d anchor=%.1f elapsed_low=%.3f elapsed_high=%.3f gap=%.3f bias=%.3f target_now=%.1f,%.1f control=%.3f stability=%.2f fixed=%s observed_move=%.1f fallback_grid=%d fallback_score=%.1f %s %s',
        releasing and 'release' or 'hold',d.targetName,d.initialGrid,d.nearGrid,d.farGrid,d.anchor,lower,upper,gap,s.wReleaseBias or 0,
        sample and sample.location.x or -9999,sample and sample.location.y or -9999,sample and sample.control or 0,
        sample and sample.stability or -1,tostring(sample and sample.fixed==true),sample and sample.observedMove or -1,
        d.fallbackGrid or -1,d.fallbackScore or -1,Window('current',current),Window('next',nextWindow)))
end
local function ReleaseWWindow(bot,s,now,gap,lower,upper,current,reason)
    local plan,d=s.plan,s.wDecision
    -- 同一持有者仅释放一次；两种移动用途也回写实际选定格点供往返降级诊断。
    plan.grid=current.grid;plan.location=current.location;plan.nominal=current.nominal;plan.charge=current.charge
    plan.predicted=current.predicted or plan.predicted;plan.error=current.error;plan.margin=current.margin
    plan.impact=now-s.wIssuedAt+current.eta
    s.releaseIssued=true;s.releaseAt=now;s.phase='w_release';d.finished=true
    bot:Action_ClearActions(true);Actions.NoteIssued(bot,'w_release')
    local middle=(lower+upper)*0.5
    local missed=math.abs(middle-plan.charge)>0.025 or upper-lower>0.05 or gap>0.05
    Log(bot,'release_order',missed and 'missed_bucket' or 'nearest_bucket',
        string.format('elapsed_low=%.3f elapsed_high=%.3f center=%.3f nominal=%.3f gap=%.3f bias=%.3f decision=%s initial_grid=%d chosen_grid=%d expected=%.1f impact=%.3f',
            lower,upper,plan.charge,plan.nominal,gap,s.wReleaseBias or 0,reason,d.initialGrid,plan.grid,plan.grid*150,plan.impact))
end
local function WChargeDecision(bot,s,now,gap)
    local plan,d=s.plan,s.wDecision
    local lower,upper=now-s.channelAt,now-s.channelLower
    local nextGap=math.max(0.015,math.min(0.05,gap))
    -- 连续失配/准备稀疏后的自然满蓄力保持原降级，不再进行短窗扫描或发停止指令。
    if plan.full then
        if not d.fullLogged then
            d.fullLogged=true;d.logs=d.logs+1
            Log(bot,'w_release_decision','full_charge_fallback',string.format('action=wait_full target=%s initial_grid=%d max_grid=%d channel=%.3f',
                d.targetName,d.initialGrid,s.wMotion.maxGrid,plan.channel))
        end
        return
    end
    if plan.mobility then
        local middle=(lower+upper)*0.5
        local release=middle>=d.initialCharge-nextGap*0.5
        local grid=WChargeGrid(s,middle,s.wMotion.maxGrid)
        d.reason='mobility_distance'
        if release or (d.logs<7 and now>=d.nextLog) then
            d.logs=d.logs+1;d.nextLog=now+0.075
            Log(bot,'w_release_decision','mobility_distance',string.format('action=%s purpose=%s initial_grid=%d current_grid=%d elapsed_low=%.3f elapsed_high=%.3f gap=%.3f',
                release and 'release' or 'hold',plan.mobility,d.initialGrid,grid,lower,upper,gap))
        end
        if release then
            local nominal=(grid-0.5)*0.05
            ReleaseWWindow(bot,s,now,gap,lower,upper,{grid=grid,
                location=Vector(plan.origin.x+s.wMotion.x*grid*150,plan.origin.y+s.wMotion.y*grid*150,plan.origin.z),
                nominal=nominal,charge=math.max(0.01,math.min(plan.channel,nominal+(s.wReleaseBias or 0))),
                error=0,margin=0,eta=(grid+1)*plan.step+0.1},d.reason)
        end
        return
    end
    local c=WChargeContext(bot,s,now)
    local sample
    if SpellTarget(bot,plan.target) then
        sample=WTargetSample(s,plan.target)
    end
    local current=WReleaseWindow(bot,s,c,sample,lower,upper,0,nextGap)
    local following=WReleaseWindow(bot,s,c,sample,lower+nextGap,upper+nextGap,nextGap,nextGap)
    local release,reason=false,'no_coverage'
    if not current.ready then reason='wait_bucket_center'
    elseif not sample or sample.immune then
        -- 已启动不能原地取消：失去目标时仍在原冻结的安全距离结束，不读隐藏位置或换人。
        release=(lower+upper)*0.5>=d.initialCharge-nextGap*0.5 and current.fallbackSafe
        reason=current.fallbackSafe and (sample and 'capture_immunity' or 'target_lost') or 'no_safe_release_window'
    elseif current.viable then
        if following.viable and following.ready and following.slack>current.slack+15 then reason='next_window_better'
        else release=true;reason='current_window_best' end
    elseif following.viable then reason='wait_next_coverage'
    else
        WClosestWindow(bot,s,c,sample,current,lower,upper,nextGap,now)
        if d.fallbackGrid and current.grid>=d.fallbackGrid and current.fallbackSafe then
            release=true;reason='closest_safe_fallback'
        else reason=current.fallbackSafe and 'wait_closest_window' or 'no_safe_release_window' end
    end
    WDecisionLog(bot,s,current,following,reason,release,lower,upper,gap,sample)
    d.current=current;d.following=following;d.reason=reason
    if not release then return end
    ReleaseWWindow(bot,s,now,gap,lower,upper,current,reason)
end
local function EndWDecision(bot,s,now)
    local d,plan=s.wDecision,s.plan
    if d.finished or not s.channelAt then return end
    d.finished=true
    local lower,upper=now-s.channelAt,now-s.channelLower
    -- 仅观察引导结束，不能把自然结束/外部打断伪记为本执行器发出了释放。
    local fullObserved=lower>=plan.channel
    if fullObserved then
        plan.grid=s.wMotion.maxGrid;plan.full=true;plan.charge=plan.channel;plan.nominal=(plan.grid-0.5)*0.05
        plan.location=Vector(plan.origin.x+s.wMotion.x*plan.grid*150,plan.origin.y+s.wMotion.y*plan.grid*150,plan.origin.z)
        plan.impact=(s.channelAt+s.channelLower)*0.5-s.wIssuedAt+plan.channel+(plan.grid+1)*plan.step+0.1
    end
    Log(bot,'w_release_decision','channel_ended_without_order',
        string.format('action=observe_end target=%s initial_grid=%d expected_grid=%d full_observed=%s elapsed_low=%.3f elapsed_high=%.3f last_current_grid=%d last_next_grid=%d last_reason=%s',
            d.targetName,d.initialGrid,plan.grid,tostring(fullObserved),lower,upper,d.current and d.current.grid or -1,
            d.following and d.following.grid or -1,d.reason or (plan.full and 'full_charge_fallback' or 'unknown')))
end
local function Release(bot,s,reason)
    if s.phase then Log(bot,'release',reason) end
    if s.committed then s.wMotion=nil;s.wFlightUntil=nil;s.wDecision=nil end
    s.phase=nil;s.committed=false;s.plan=nil;s.target=nil;s.prepAt=nil;s.stoppedAt=nil;s.turnIssued=nil
    s.lastTurnAt=nil;s.turnOrders=nil
    s.retryAt=Now()+0.5;s.nextScan=-90
end
local function Begin(bot,s,plan)
    s.generation=s.generation+1;s.plan=plan;s.target=plan.target;s.phase='await_mode'
    s.deadline=Now()+4;s.acquireUntil=Now()+0.6;s.committed=false
    local opportunity=plan.opportunity or {}
    local reason=plan.mobility and 'mobility_'..plan.mobility or opportunity.tower and 'tower_grab'
        or (opportunity.help or 0)>0 and 'assisted_grab' or opportunity.duel and 'duel_grab'
        or plan.controlled and 'controlled_grab' or 'predicted_grab'
    Log(bot,'candidate',reason,WDetail(plan))
end
local function Submit(bot,s,a,kind,location,modifier,wanted)
    if not a or Busy(bot) or Disabled(bot) or s.pending then return false end
    local item=string.find(a:GetName(),'item_',1,true)==1
    if item and bot:IsMuted() or not item and bot:IsSilenced() then return false end
    -- 关闭开关不要求再次支付启动费用；开启/普通施法仍只用实时可施放状态。
    if wanted~=false and not Ready(a) then return false end
    if wanted==false and not a:IsCooldownReady() then return false end
    local before=a:GetCooldownTimeRemaining()
    s.pending={handle=a,kind=kind,modifier=modifier,wanted=wanted,before=before,
        issuedAt=Now(),untilAt=Now()+math.max(0.3,a:GetCastPoint()+0.45),item=item}
    if location then bot:Action_UseAbilityOnLocation(a,location) else bot:Action_UseAbility(a) end
    Actions.NoteIssued(bot,'ability',nil,location)
    Log(bot,'order',kind)
    return true
end
local function ObservePending(bot,s)
    local p=s.pending
    if not p then return false end
    local a=p.handle
    if a:IsNull() then s.pending=nil;return true end
    local observed=p.modifier and bot:HasModifier(p.modifier)
    if p.wanted~=nil then observed=a:GetToggleState()==p.wanted end
    if not p.modifier and p.wanted==nil then observed=a:GetCooldownTimeRemaining()>p.before+0.01 end
    if p.jump then
        -- NB须同时看到实际位移与新增益；完美跳跃无落地modifier，只记录位置证据。
        p.jump.moved=G.Distance(bot:GetLocation(),p.jump.origin)
        p.jump.error=G.Distance(bot:GetLocation(),p.jump.location)
        observed=p.jump.moved>=180 and p.jump.error<=160
            and (not p.modifier or (bot:HasModifier(p.modifier) and not p.jump.hadModifier))
    end
    if a:IsInAbilityPhase() then p.phaseSeen=true end
    if observed then
        if p.kind=='q' or string.sub(p.kind,1,2)=='e_' then
            -- 2019仅提供剩余CD；施放边沿采本机实际CD，后续资源档位纳入核棒/天赋带来的周转。
            local cycle=a:GetCooldownTimeRemaining()
            if cycle>0 then s[p.kind=='q' and 'qCycle' or 'eCycle']=math.max(1,math.min(10,cycle+0.05)) end
        end
        if p.kind=='q' and s.qShot then
            local _,speed=QGeometry(bot,a)
            s.qShot.impactAt=Now()+G.Distance(bot:GetLocation(),s.qShot.point)/speed
            s.qShot.expires=s.qShot.impactAt+0.45
        end
        if p.jump then
            Log(bot,'jump_arrived',p.kind,string.format('moved=%.1f error=%.1f modifier=%s',
                p.jump.moved,p.jump.error,tostring(p.modifier and bot:HasModifier(p.modifier) or false)))
            s.context=nil;s.nextScan=-90;s.jumpRetryAt=Now()+0.5
        else
            Log(bot,'cast_observed',p.kind,string.format('phase_seen=%s elapsed=%.3f',tostring(p.phaseSeen==true),Now()-p.issuedAt))
        end
        if p.shard then
            ShardTrace.Result(bot,'cast_observed')
            s.shardObserve={targets=p.shard.targets,untilAt=Now()+1.35,reason=p.kind}
            s.context=nil;s.nextScan=-90
        end
        s.pending=nil
    elseif Now()>=p.untilAt and not a:IsInAbilityPhase() and not a:IsChanneling() then
        Log(bot,'unconfirmed',p.kind)
        if p.shard then ShardTrace.Result(bot,'unconfirmed') end
        s.itemRetry[a]=Now()+0.75;s.pending=nil
        if p.jump then s.jumpRetryAt=Now()+2;s.context=nil;s.nextScan=-90 end
        if p.kind=='q' then s.qShot=nil end
    end
    return true
end
local function Shield(bot,s)
    if HasShield(bot) or bot:HasModifier(LAMP) then return false end
    for _,name in ipairs({'item_trinity','item_esdw'}) do
        local item=Item(bot,name)
        if Ready(item) and Submit(bot,s,item,'shield',nil,SHIELDS[name]) then return true end
    end
    return false
end
local function WScanLog(bot,s,c,reasons,accepted)
    if #c.targets==0 then return end
    s.wRejects=s.wRejects or {}
    s.wScanCount=(s.wScanCount or 0)+1;s.wAccepted=(s.wAccepted or 0)+accepted
    for reason,count in pairs(reasons) do s.wRejects[reason]=(s.wRejects[reason] or 0)+count end
    if Now()<(s.nextWScanLog or -90) then return end
    -- 只汇总真正进入普通候选扫描的窗口；不是对不可见目标或受保护阶段的机会计数。
    local fields={}
    for reason,count in pairs(s.wRejects) do fields[#fields+1]=reason..':'..count end
    table.sort(fields)
    Log(bot,'w_scan','summary',string.format('scans=%d accepted=%d visible_targets=%d w_ready=%s e_ready=%s rejects=%s',
        s.wScanCount,s.wAccepted,#c.targets,tostring(Ready(bot:GetAbilityByName(W))),
        tostring(Ready(bot:GetAbilityByName(E))),#fields>0 and table.concat(fields,',') or 'none'))
    s.nextWScanLog=Now()+10;s.wRejects={};s.wScanCount=0;s.wAccepted=0
end
local function ScanW(bot,s,c,preferQ)
    if s.phase or s.pending or Now()<s.retryAt or Actions.Protected(bot) or Disabled(bot) then return false end
    if s.wScannedAt==c.at then return false end
    s.wScannedAt=c.at
    local best,reasons,accepted=nil,{},0
    for _,target in ipairs(c.targets) do
        local plan,reason=WPlan(bot,s,c,target,false)
        if plan and preferQ and not plan.priority then plan=nil;reason='prefer_q' end
        if plan then
            accepted=accepted+1
            if not best or plan.score>best.score then best=plan end
        else reasons[reason or 'unknown']=(reasons[reason or 'unknown'] or 0)+1 end
    end
    WScanLog(bot,s,c,reasons,accepted)
    if best then
        -- R开关只在W提交前协调，预算跨过完整蓄力/往返，途中不插入关R动作。
        local guard=WGuard(bot:GetAbilityByName(W),best)
        if RBeforeAction(bot,s,c,bot:GetAbilityByName(W),guard) then return true end
        Begin(bot,s,best);return true
    end
    return false
end
function M.GetDesire(bot)
    if not M.IsHero(bot) or not bot:IsAlive() then return 0 end
    local s=State(bot)
    LaneTrace.Observe(bot,s)
    if Inventory.Active(bot) and Inventory.Update(bot) then return 1.01 end
    if M.Protected(bot) then return 1.01 end
    -- 已提交任务的截止也交给Think收尾，保留返程快照；这里不直接丢弃生命周期记录。
    if s.phase and s.committed then return 1.01 end
    if s.phase and (Now()>s.deadline or (s.phase=='await_mode' and Now()>s.acquireUntil)) then Release(bot,s,'lease_expired') end
    local c=Context(bot,s)
    local escape=s.phase and s.plan and s.plan.mobility=='escape'
    if s.phase and c.seriousRetreat and not escape then Release(bot,s,'serious_retreat') end
    -- 新候选由同一Think按Q/E/W优先级产生；评分入口只维持已有任务，不能抢先占有普通消耗窗口。
    return s.phase and (escape and 1.01 or 0.98) or 0
end
local function FinishW(bot,s,reason,confirmed)
    local plan=s.plan
    local f=s.wMotion
    if plan then
        local peak=f and f.peakAlong or 0
        local measured=f and f.positionOut==true
        local grid=math.floor(peak/150+0.5)
        local delta=peak-plan.grid*150
        -- 抓取半径不参与蓄力格点判错；只用可靠出程端点，不能把漏采、未启动或未确认返程算成成功/失败。
        local sampled=measured and f.returnAt~=nil and f.endpointStable and (f.outMaxGap or 0)<=0.075
            and (f.outEndGap or math.huge)<=0.075 and math.abs(f.peakSide or 0)<=30
            and math.abs(peak-grid*150)<=30
        local eligible=confirmed==true and s.channelAt~=nil and s.releaseIssued==true and not plan.full and sampled==true
            and s.channelAt-(s.channelLower or s.channelAt)<=0.05 and (s.wChannelGap or 0)<=0.075
        local mismatch=measured==true and grid~=plan.grid and math.abs(delta)>=75
        if eligible then
            s.shortFailures=mismatch and s.shortFailures+1 or 0
            -- 每次只按半格时间小幅校准；连续两次合格失配仍停用短蓄力，不扩大到不可靠样本。
            if mismatch then s.wReleaseBias=math.max(-0.04,math.min(0.04,(s.wReleaseBias or 0)-(grid-plan.grid)*0.025)) end
        end
        if confirmed and sampled and (f.stepSamples or 0)>=2 then
            local observed=f.stepTotal/f.stepSamples
            s.wStepDt=math.max(0.05,math.min(0.09,WStep(s)*0.5+observed*0.5))
        end
        if confirmed and s.channelAt and s.channelAt-(s.channelLower or s.channelAt)<=0.05 then
            local lag=(s.channelAt+(s.channelLower or s.channelAt))*0.5-s.wIssuedAt-math.max(0,bot:GetAbilityByName(W):GetCastPoint())
            s.wStartMargin=math.max(0.02,math.min(0.12,(s.wStartMargin or 0.05)*0.5+math.max(0,lag)*0.5))
        end
        local detail=string.format('expected=%.1f peak=%.1f along=%.1f measured=%s delta=%s grid_delta=%s lateral=%.1f full=%s mismatch=%s eligible=%s endpoint=%s failures=%d max_gap=%.3f out_gap=%.3f out_end_gap=%.3f endpoint_hold=%.3f step=%.3f step_samples=%d release_bias=%.3f',
            plan.grid*150,s.peakDistance or 0,peak,tostring(measured==true),measured and string.format('%+.1f',delta) or 'unknown',
            measured and string.format('%+d',grid-plan.grid) or 'unknown',f and f.peakSide or 0,
            tostring(plan.full),tostring(mismatch),tostring(eligible),tostring(sampled==true),s.shortFailures,s.wMaxGap or 0,
            f and f.outMaxGap or 0,f and f.outEndGap or -1,f and f.endpointHold or 0,WStep(s),f and f.stepSamples or 0,s.wReleaseBias or 0)
        detail=detail..string.format(' initial_expected=%.1f decision=%s release_issued=%s',
            (s.wDecision and s.wDecision.initialGrid or plan.grid)*150,s.wDecision and s.wDecision.reason or 'unknown',tostring(s.releaseIssued==true))
        Log(bot,'w_distance',reason,detail)
        if s.shortFailures>=2 and not s.shortDisabled then s.shortDisabled=true;Log(bot,'short_charge_disabled','two_distance_mismatches',detail) end
    end
    if s.committed then
        local observedStep=f and (f.stepSamples or 0)>=2 and f.stepTotal/f.stepSamples or plan and plan.step or WStep(s)
        Log(bot,'w_return',reason,string.format('confirmed=%s residual=%.1f height_delta=%.1f ground_z=%.1f ground_delta=%.1f ground_samples=%d out_seen=%s return_seen=%s position_out=%s position_return=%s nearest_home=%.1f inward=%.1f quiet=%.3f observe=%.3f real_w=%s capture_est=%.3f predicted=%.3f',
            tostring(confirmed==true),plan and plan.origin and G.Distance(bot:GetLocation(),plan.origin) or -1,
            plan and plan.origin and bot:GetLocation().z-plan.origin.z or 0,
            f and f.groundZ or -9999,f and f.groundZ and bot:GetLocation().z-f.groundZ or -9999,f and f.groundSamples or 0,
            tostring(f and f.outSeen==true),tostring(f and f.returnSeen==true),tostring(f and f.positionOut==true),
            tostring(f and f.returnAt~=nil),f and f.nearestReturn or -1,f and f.inward or 0,
            f and f.quietAt and Now()-f.quietAt or 0,f and f.observeAt and Now()-f.observeAt or 0,tostring(RealW(bot)),
            f and f.returnAt and f.returnAt-s.wIssuedAt-observedStep or -1,plan and plan.impact or -1))
    end
    -- 未确认只退出观察，不授予“已完整返回”的后续E/R连招窗口。
    s.followUntil=confirmed and not (plan and plan.mobility) and Now()+0.7 or nil
    s.releaseIssued=nil;s.releaseAt=nil;s.channelAt=nil;s.channelLower=nil;s.peakDistance=nil;s.sawMovement=nil;s.wLastAt=nil;s.wMotion=nil;s.wFlightUntil=nil
    Release(bot,s,reason)
end
local function ObserveWMotion(bot,s,now)
    local f,plan=s.wMotion,s.plan
    local p=bot:GetLocation()
    local dx,dy=p.x-plan.origin.x,p.y-plan.origin.y
    local along=dx*f.x+dy*f.y
    local side=dx*f.y-dy*f.x
    local out,back=bot:HasModifier(OUT),bot:HasModifier(RETURN)
    local gap=f.lastAt and now-f.lastAt or 0
    local change=f.lastAlong and along-f.lastAlong or 0
    local lateralChange=f.lastSide and side-f.lastSide or 0
    local function Edge(reason)
        Log(bot,'w_motion',reason,string.format('along=%.1f lateral=%.1f residual=%.1f x=%.1f y=%.1f out=%s back=%s stunned=%s gap=%.3f',
            along,side,G.Distance(p,plan.origin),p.x,p.y,tostring(out),tostring(back),tostring(bot:IsStunned()),gap))
    end
    if out and not f.outSeen then f.outSeen=true;Edge('out_observed') end
    if not out and f.wasOut then f.outEndedAt=now;Edge('out_ended') end
    if back and not f.returnSeen then f.returnSeen=true;Edge('return_observed') end
    if not back and f.wasReturn then f.returnEndedAt=now;Edge('return_ended') end
    -- 隐藏自锁在Bot侧可能不可见：无条件采集本机坐标，沿提交时真实朝向识别出程、顶点和回撤。
    s.peakDistance=math.max(s.peakDistance or 0,G.Distance(p,plan.origin))
    if not f.returnAt then
        if along>f.peakAlong+5 then
            f.peakAlong=along;f.peakSide=side;f.peakAt=now;f.endpointStable=false
        elseif f.peakAt and math.abs(along-f.peakAlong)<=5 and math.abs(side-f.peakSide)<=5
            and now-f.peakAt>=0.08 then f.endpointStable=true end
        f.endpointHold=f.peakAt and now-f.peakAt or 0
        if along>=75 and not f.positionOut then f.positionOut=true;Edge('position_out') end
        if f.positionOut then
            f.outMaxGap=math.max(f.outMaxGap or 0,gap)
            if f.peakAlong-along>=75 and change<=-60 then
                f.returnAt=now;f.outEndGap=gap;Edge('position_return')
            end
        end
    end
    if f.returnAt then
        f.inward=math.max(f.inward or 0,f.peakAlong-along)
        f.nearestReturn=math.min(f.nearestReturn or math.huge,G.Distance(p,plan.origin))
    end
    local grids=math.floor(math.abs(change)/150+0.5)
    if grids>=1 and math.abs(math.abs(change)-grids*150)<=30 and math.abs(lateralChange)<=30 then
        local direction=change>0 and 1 or -1
        -- 只用连续同向格点估计移动tick，排除首次移动、顶点停留和落地碰撞整理。
        if f.stepDirection==direction and f.lastStepAt then
            local interval=(now-f.lastStepAt)/grids
            if interval>=0.045 and interval<=0.105 then
                f.stepTotal=(f.stepTotal or 0)+interval;f.stepSamples=(f.stepSamples or 0)+1
            end
        end
        f.stepDirection=direction;f.lastStepAt=now
        if direction<0 and f.returnAt then f.lastReturnStepAt=now end
        -- 普通4秒预算之外，仅真实格点位移续短保护；不靠普通静止或R开关无限续租。
        s.wFlightUntil=now+0.25
    end
    f.lastAt=now;f.lastAlong=along;f.lastSide=side
    f.wasOut=out;f.wasReturn=back
    return f,out,back
end
local function FinishWMove(bot,s,reason,confirmed)
    local plan,f=s.plan,s.wMotion
    Log(bot,'w_mobility',reason,string.format('purpose=%s confirmed=%s e_seen=%s moved=%.1f landing_error=%.1f peak=%.1f expected=%.1f ground_samples=%d',
        plan.mobility,tostring(confirmed==true),tostring(f.move.eSeen==true),G.Distance(bot:GetLocation(),plan.origin),
        G.Distance(bot:GetLocation(),plan.location),f.peakAlong,plan.grid*150,f.groundSamples or 0))
    -- 主动截返不属于完整返程样本，不重置/增加单格失败数，也不校准步进或起步延迟。
    s.followUntil=confirmed and plan.mobility=='chase' and Now()+0.7 or nil
    s.releaseIssued=nil;s.releaseAt=nil;s.channelAt=nil;s.channelLower=nil;s.peakDistance=nil;s.sawMovement=nil;s.wLastAt=nil
    s.context=nil;s.nextOrdinary=-90
    Release(bot,s,reason)
end
local function UpdateWMove(bot,s,now,out,back)
    local plan,f=s.plan,s.wMotion
    if not plan.mobility then return nil end
    local move=f.move
    local e,w=bot:GetAbilityByName(E),bot:GetAbilityByName(W)
    if not e or e:IsNull() then
        if not move.failed then move.failed=true;Log(bot,'w_mobility','e_handle_lost_full_return','purpose='..plan.mobility) end
        return nil
    end
    if move.eIssued then
        if bot:HasModifier(BAT) and not move.eSeen then
            move.eSeen=true
            s.eCycle=math.max(1,math.min(10,e:GetCooldownTimeRemaining()+0.05))
            Log(bot,'w_mobility','e_observed',string.format('purpose=%s elapsed=%.3f x=%.1f y=%.1f',
                plan.mobility,now-move.eIssued,bot:GetLocation().x,bot:GetLocation().y))
        end
        if e:IsInAbilityPhase() or e:IsChanneling() then return 'hold' end
        if not move.eSeen then
            if now<move.eUntil then return 'hold' end
            if not move.failed then move.failed=true;Log(bot,'w_mobility','e_unconfirmed_full_return','purpose='..plan.mobility) end
            return nil
        end
        -- E效果与W物理结束分别确认，不能凭发单/冷却把返程算作已截断。
        if RealW(bot) then return nil end
        local p=bot:GetLocation()
        if not move.quietLocation or G.Distance(p,move.quietLocation)>12 or math.abs(p.z-move.quietLocation.z)>8 then
            move.quietAt=now;move.quietLocation=Copy(p)
        end
        if now-move.quietAt>=0.1 and now>=move.eIssued+math.max(0,e:GetCastPoint())+0.15
        and (f.groundSamples or 0)<4 and now>=(f.nextGroundAt or -90) then
            f.groundZ=bot:GetGroundHeight();f.groundLocation=Copy(p)
            f.groundSamples=(f.groundSamples or 0)+1;f.nextGroundAt=now+0.15
        end
        local grounded=f.groundZ~=nil and G.Distance(p,f.groundLocation)<=12 and math.abs(p.z-f.groundZ)<=24
        if grounded and now-move.quietAt>=0.1 then
            local arrived=G.Distance(p,plan.origin)>=300 and G.Distance(p,plan.location)<=300
                and G.Distance(p,move.eLocation)<=300
            FinishWMove(bot,s,arrived and 'landed' or 'landed_off_goal',arrived);return 'done'
        end
        if now>=move.eIssued+1.6 and now-move.quietAt>=0.35 and now>(s.wFlightUntil or -90) then
            FinishWMove(bot,s,'landing_unconfirmed');return 'done'
        end
        return 'hold'
    end
    if move.failed then return nil end
    if back or f.returnSeen or (f.returnAt and now-f.returnAt>=0.2) then
        move.failed=true
        Log(bot,'w_mobility','e_window_missed_full_return',string.format('purpose=%s stunned=%s out=%s back=%s',
            plan.mobility,tostring(bot:IsStunned()),tostring(out),tostring(back)))
        return nil
    end
    -- E不带无视眩晕标记，且游戏只在返程轮询BAT；只抢出程结束后可施法的首窗，不在蓄力/出程强行施放。
    if out or back or w:IsInAbilityPhase() or WChanneling(bot,w) or Disabled(bot) or bot:IsSilenced() then return nil end
    if not f.positionOut or not (f.outEndedAt or f.endpointStable or f.returnAt)
    or f.peakAlong<plan.grid*150-180 or G.Distance(bot:GetLocation(),plan.origin)<300 then return nil end
    local active=bot:GetCurrentActiveAbility()
    if active and active~=w and (bot:IsUsingAbility() or active:IsInAbilityPhase() or active:IsChanneling()) then return nil end
    if not Ready(e) then
        move.failed=true;Log(bot,'w_mobility','e_unavailable_full_return','purpose='..plan.mobility);return nil
    end
    local c=Context(bot,s)
    local point=bot:GetLocation()
    local count,nearest=WMoveThreats(s,c,point,math.max(0,e:GetCastPoint()))
    local escape=plan.mobility=='escape'
    local safe=WMoveLanding(bot,c,plan.origin,point,escape) and G.Distance(point,plan.location)<=300
    if escape then
        safe=safe and G.Distance(point,plan.home)<=plan.homeDistance-200
            and (nearest==math.huge or (nearest>=500 and nearest>=plan.startNearest+200))
    else
        safe=safe and SpellTarget(bot,plan.target) and count<=2 and count<=AllyCount(c,point,900)+1
        if safe then
            local predicted=WPredict(plan.target,math.max(0,e:GetCastPoint()),WTargetSample(s,plan.target))
            safe=G.Distance(point,predicted)<=(c.profile=='damage' and 700 or 450)
        end
    end
    if not safe then
        move.failed=true;Log(bot,'w_mobility','landing_unsafe_full_return','purpose='..plan.mobility);return nil
    end
    move.eIssued=now;move.eLocation=Copy(point);move.eUntil=now+math.max(0,e:GetCastPoint())+0.45
    s.phase='w_move_e'
    bot:Action_UseAbility(e);Actions.NoteIssued(bot,'ability')
    Log(bot,'w_mobility','e_order',string.format('purpose=%s x=%.1f y=%.1f peak=%.1f return_seen=%s cast_point=%.3f',
        plan.mobility,point.x,point.y,f.peakAlong,tostring(f.returnAt~=nil),e:GetCastPoint()))
    return 'hold'
end
local function UpdateW(bot,s)
    local w=bot:GetAbilityByName(W)
    local now=Now()
    if not w or w:IsNull() then FinishW(bot,s,'w_handle_lost');return false end
    if s.phase=='await_mode' then
        if bot:GetActiveMode()~=BOT_MODE_EVASIVE_MANEUVERS then return true end
        s.phase='turn';s.prepAt=now;s.turnIssued=nil;s.lastTurnAt=nil;s.turnOrders=0
        s.prepSampleAt=now;s.prepSamples=0;s.prepGap=0
    end
    if not s.committed then
        if s.phase=='shield' then
            if s.pending then return true end
            if not HasShield(bot) then Release(bot,s,'shield_unconfirmed');return false end
            s.phase='turn';s.prepAt=now;s.turnIssued=nil;s.stoppedAt=nil
            s.lastTurnAt=nil;s.turnOrders=0
            s.prepSampleAt=now;s.prepSamples=0;s.prepGap=0
        end
        if s.prepSampleAt and now>s.prepSampleAt then
            s.prepGap=math.max(s.prepGap or 0,now-s.prepSampleAt)
            s.prepSamples=(s.prepSamples or 0)+1;s.prepSampleAt=now
        end
        local c=Context(bot,s)
        local escape=s.plan.mobility=='escape'
        if (c.seriousRetreat and not escape) or Disabled(bot) or now>s.deadline then Release(bot,s,'precast_safety');return false end
        local plan,reason
        if s.plan.mobility then plan,reason=WMovePlan(bot,s,c,s.plan.mobility,s.target,true)
        else plan,reason=WPlan(bot,s,c,s.target,true) end
        if not plan then Release(bot,s,'precast_'..(reason or 'unknown'));return false end
        if plan.needsShield or (not s.turnIssued and (c.recent or plan.enemyCount>=2)) then
            if Shield(bot,s) then s.phase='shield';return true end
            if plan.needsShield then Release(bot,s,'precast_shield_unavailable');return false end
        end
        if now-(s.prepAt or now)>0.45 then Release(bot,s,'turn_stop_timeout');return false end
        local error=AngleError(bot:GetFacing(),plan.angle)
        if s.stoppedAt and G.Distance(bot:GetLocation(),s.stopLocation)>6 then
            Release(bot,s,'stop_position_changed');return false
        end
        if error>2 then
            s.stoppedAt=nil
            -- 移动目标仅在提交前允许有限修正方向，避免一次旧朝向使全部预判候选超时。
            if (s.turnOrders or 0)<3 and (not s.turnIssued or now-(s.lastTurnAt or now)>=0.08) then
                bot:Action_MoveToLocation(Point(bot:GetLocation(),plan.angle,200))
                Actions.NoteIssued(bot,'move',nil,plan.location)
                s.turnIssued=true;s.lastTurnAt=now;s.turnOrders=(s.turnOrders or 0)+1
            end
            return true
        end
        if not s.stoppedAt then
            -- 只在本次准备任务中停车；W发单前不留旧移动队列，蓄力阶段不重复停车。
            if Busy(bot) then return true end
            bot:Action_ClearActions(true);Actions.NoteIssued(bot,'stop')
            s.stoppedAt=now;s.stopLocation=Copy(bot:GetLocation());return true
        end
        if now-s.stoppedAt<0.035 then return true end
        if not plan.full and ((s.prepSamples or 0)<2 or (s.prepGap or 0)>0.035) then return true end
        local landing=Point(bot:GetLocation(),bot:GetFacing(),plan.grid*150)
        local landingSafe=plan.mobility and WMoveLanding(bot,c,bot:GetLocation(),landing,escape)
            or (not plan.mobility and SafePath(bot,c,bot:GetLocation(),landing))
        if (not plan.mobility and G.Distance(plan.predicted,landing)>plan.radius-plan.margin) or not landingSafe then
            Release(bot,s,'precast_facing_grid_miss');return false
        end
        local guard=WGuard(w,plan)
        if RBeforeAction(bot,s,c,w,guard,false,plan.mobility and bot:GetAbilityByName(E):GetManaCost() or 0) then
            Release(bot,s,'r_budget_before_w');return true
        end
        -- 停稳后冻结用途/目标/起点/朝向；抓回复核预测窗口，移动任务只按选定距离释放，不临时换人或转向。
        s.plan=plan;s.plan.origin=Copy(bot:GetLocation());s.plan.location=landing;s.committed=true;s.phase='w_start'
        s.wIssuedAt=now;s.wLastNonChannel=now;s.wLastAt=now;s.wMaxGap=0;s.releaseIssued=false
        s.wBeforeCooldown=w:GetCooldownTimeRemaining()
        s.releaseAt=nil;s.channelAt=nil;s.channelLower=nil;s.peakDistance=0;s.sawMovement=false;s.wChannelGap=0;s.wFlightUntil=nil
        -- 游戏W冻结的是自身实际朝向；距离诊断沿同一方向，避免把允许的2度瞄准误差算进侧移。
        local angle=math.rad(bot:GetFacing())
        s.wMotion={x=math.cos(angle),y=math.sin(angle),peakAlong=0,peakSide=0,lastAt=now,lastAlong=0,lastSide=0,
            maxGrid=math.max(plan.grid,math.ceil(w:GetChannelTime()*3000/150))}
        if plan.mobility then s.wMotion.move={} end
        BeginWDecision(bot,s,c)
        bot:Action_UseAbility(w);Actions.NoteIssued(bot,'ability')
        Log(bot,'order','w',WDetail(plan)..string.format(' cast_point=%.3f turn_orders=%d facing=%.1f',w:GetCastPoint(),s.turnOrders or 0,bot:GetFacing()))
        return true
    end
    local plan=s.plan
    if not plan then return RealW(bot) end
    local distance=G.Distance(bot:GetLocation(),plan.origin)
    local f,out,back=ObserveWMotion(bot,s,now)
    if distance>40 or out or back then s.sawMovement=true end
    local callbackGap=s.wLastAt and now-s.wLastAt or 0
    if callbackGap>0 then s.wMaxGap=math.max(s.wMaxGap or 0,callbackGap) end
    s.wLastAt=now
    if WChanneling(bot,w) then
        s.wChannelGap=math.max(s.wChannelGap or 0,callbackGap)
        if not s.channelAt then
            s.channelAt=now;s.channelLower=s.wLastNonChannel or now;s.phase='w_charge'
            Log(bot,'channel_observed','w',string.format('start_uncertainty=%.3f',now-s.channelLower))
        end
        if not s.releaseIssued then WChargeDecision(bot,s,now,callbackGap) end
        return true
    end
    EndWDecision(bot,s,now)
    if not s.channelAt and not s.sawMovement then
        s.wLastNonChannel=now
        if w:IsInAbilityPhase() then return true end
        -- 稀疏回调可能漏掉整段引导；冷却已变化时继续观察冻结的完整往返，不能判未启动后提前E。
        if w:GetCooldownTimeRemaining()<=(s.wBeforeCooldown or 0)+0.01 then
            if now-s.wIssuedAt>math.max(0.4,w:GetCastPoint()+0.45) then FinishW(bot,s,'w_not_started');return false end
            return true
        end
    end
    s.releaseAt=s.releaseAt or now
    local movement=UpdateWMove(bot,s,now,out,back)
    if movement then return movement=='hold' end
    if back or f.returnAt then s.phase='w_return'
    elseif out or f.positionOut then s.phase='w_out'
    else s.phase='w_observe_return' end
    -- 观察到回撤后仍跨过迟发RETURN和最后一次清障回调；顶点静止不能当作返程完成。
    local grid=math.max(1,math.floor(f.peakAlong/150+0.5))
    local step=(f.stepSamples or 0)>=2 and f.stepTotal/f.stepSamples or plan.step
    local earliest=f.returnAt and math.max(f.returnAt+math.max(0.2,grid*step),
        (f.lastReturnStepAt or f.returnAt)+math.max(0.09,step)+0.02) or math.huge
    if RealW(bot) then f.quietAt=nil;f.quietLocation=nil;return true end
    if not f.quietLocation or G.Distance(bot:GetLocation(),f.quietLocation)>12
    or math.abs(bot:GetLocation().z-f.quietLocation.z)>8 then
        f.quietAt=now;f.quietLocation=Copy(bot:GetLocation())
    end
    local returnCandidate=f.positionOut and f.returnAt and (f.inward or 0)>=75
    local nearHome=(f.nearestReturn or math.huge)<=75 or f.returnEndedAt~=nil
    -- 曾路过起点不代表最终返回；仅接受150内的有限碰撞偏移，大偏移单独记为未确认。
    local returned=returnCandidate and (distance<=75 or (distance<=150 and nearHome))
    local uncertainEndpoint=not f.endpointStable or math.abs(f.peakSide or 0)>30
    local physicalEnd=s.releaseAt+(math.max(plan.grid,grid)*2+2)*math.max(0.09,step)+0.1
    if returnCandidate and (uncertainEndpoint or distance>150) then earliest=math.max(earliest,physicalEnd) end
    if returnCandidate and distance>150 and now>=earliest and now-f.quietAt>=0.1 and not f.offsetLogged then
        f.offsetLogged=true
        Log(bot,'w_motion','return_large_offset',string.format('residual=%.1f expected_grid=%d observed_grid=%d endpoint=%s nearest_home=%.1f physical_wait=%.3f',
            distance,plan.grid,grid,tostring(f.endpointStable==true),f.nearestReturn or -1,math.max(0,physicalEnd-now)))
    end
    -- 只在回撤、末步余量和稳定窗口均成立后读当前落点地面；旧起点高度不能代表坡面落地。
    -- 2019文档说明GetGroundHeight昂贵：每次W至多4次，相隔至少0.15秒，不在逐帧飞行中调用。
    if returnCandidate and now>=earliest and now-f.quietAt>=0.1
    and (f.groundSamples or 0)<4 and now>=(f.nextGroundAt or -90) then
        f.groundZ=bot:GetGroundHeight();f.groundLocation=Copy(bot:GetLocation())
        f.groundSamples=(f.groundSamples or 0)+1;f.nextGroundAt=now+0.15
    end
    local grounded=f.groundZ~=nil and G.Distance(bot:GetLocation(),f.groundLocation)<=12
        and math.abs(bot:GetLocation().z-f.groundZ)<=24
    if returned and grounded and now>=earliest and now-f.quietAt>=0.1 then
        FinishW(bot,s,distance<=75 and 'return_position_observed' or 'return_offset_observed',true);return false
    end
    if returnCandidate and distance>150 and grounded and now>=earliest and now-f.quietAt>=0.35 then
        -- 已等完保守往返且落地稳定才结束观察；不授予连招窗口，也不把异常轨迹送入单格校准。
        FinishW(bot,s,'return_offset_unconfirmed');return false
    end
    local unknownEnd=f.returnAt and f.returnAt+(grid+1)*math.max(0.09,step)+0.25
        or s.releaseAt+(f.maxGrid*2+2)*0.09+0.35
    if uncertainEndpoint or distance>150 then unknownEnd=math.max(unknownEnd,physicalEnd) end
    if now>=unknownEnd then f.observeAt=f.observeAt or now end
    -- 缺证据时等保守物理上限与落地稳定后退出；实际格点仍在走则保留短保护，不发停止或提前E。
    if now>=unknownEnd and now-f.quietAt>=0.35 then FinishW(bot,s,'return_unconfirmed_timeout');return false end
    if now>s.deadline and now>(s.wFlightUntil or -90) then FinishW(bot,s,'task_deadline');return false end
    return true
end
local function Cross(bot,u,r,delay)
    if not Valid(u) or u:IsInvulnerable() or u:IsMagicImmune() then return false end
    local p,o=u:GetLocation(),bot:GetLocation()
    if delay and delay>0 then p=u:GetExtrapolatedLocation(delay);o=bot:GetExtrapolatedLocation(delay) end
    local width=Special(r,'cross_width',300)*0.5
    return G.Distance(p,o)<=Special(r,'cross_radius',350) and (math.abs(p.x-o.x)<=width or math.abs(p.y-o.y)<=width)
end
local function RUpcoming(bot,c,window)
    local cost=0
    local q,e=bot:GetAbilityByName(Q),bot:GetAbilityByName(E)
    -- 只留眼前即将可用的一次最高技能费用，不按整段R续航永久扣留Q+E。
    if q and q:GetLevel()>0 and not q:IsHidden() and q:GetCooldownTimeRemaining()<=window
    and #c.targets>0 and (c.combat or c.recent or c.retreat) then cost=math.max(cost,q:GetManaCost()) end
    if e and e:GetLevel()>0 and not e:IsHidden() and e:GetCooldownTimeRemaining()<=window
    and (c.close>0 or (c.farming and #c.creeps>=3)) then cost=math.max(cost,e:GetManaCost()) end
    return cost
end
local function REconomy(bot,s,c,r,horse)
    local drain=Special(r,'mana_cost_per_sec',35)
    local regen=math.max(0,bot:GetManaRegen())
    local horseCost=0
    if bot:HasModifier(HORSE) or (horse and horse:GetToggleState()) then
        horseCost=bot:GetMaxMana()*Special(horse,'onopen_spend_mana_percent',3)/100
    end
    local now=Now()
    s.rRegenSamples=s.rRegenSamples or {}
    s.rRegenSince=s.rRegenSince or now
    if now>=(s.nextRegenSample or -90) then
        s.rRegenSamples[#s.rRegenSamples+1]={at=now,value=regen};s.nextRegenSample=now+0.5
    end
    local stable=regen
    for index=#s.rRegenSamples,1,-1 do
        local sample=s.rRegenSamples[index]
        if now-sample.at>6 then table.remove(s.rRegenSamples,index)
        else stable=math.min(stable,sample.value) end
    end
    -- 短促回蓝不等于持续恢复；观察不足时只折掉恢复预测，真实蓝池仍能支持短时作战。
    if now-s.rRegenSince<3 or bot:HasModifier('modifier_item_yatagarasu_radiate_regen_mana') then stable=0 end
    local kit=0
    local q,e=bot:GetAbilityByName(Q),bot:GetAbilityByName(E)
    local fighting=c.near>0 and (c.combat or c.retreat or c.recent or c.close>0)
    -- 当前自定义Q/E基础CD均为10秒，已观察实际施放CD时替代；只计眼前交战/清线任务。
    if fighting and q and q:GetLevel()>0 then kit=kit+q:GetManaCost()/(s.qCycle or 10) end
    if (fighting or (c.farming and #c.creeps>0)) and e and e:GetLevel()>0 then kit=kit+e:GetManaCost()/(s.eCycle or 10) end
    local immediate=RUpcoming(bot,c,0.35)
    local floor=math.max(drain*0.5+horseCost,immediate)
    local active=r:GetToggleState()
    local startup=active and 0 or r:GetManaCost()
    local net=math.max(0,drain+horseCost+kit-stable)
    local liquid=math.max(0,bot:GetMana()-startup-floor)
    local runway=0
    if bot:GetMana()>=startup+floor+drain*0.05 then runway=net>0.01 and math.min(60,liquid/net) or 60 end
    local previous=active and (s.rEconomyTier or 0) or 0
    local tier=0
    -- 蓝池可覆盖净消耗的时间决定档位；升档12/6/2秒，降档9/4/1.2秒，避免边界来回开关。
    if runway>=12 or (previous>=3 and runway>=9) then tier=3
    elseif runway>=6 or (previous>=2 and runway>=4) then tier=2
    elseif runway>=2 or (previous>=1 and runway>=1.2) then tier=1 end
    s.rEconomyTier=tier
    return tier,drain,regen,horseCost,stable,kit,{runway=runway,net=net,floor=floor,startup=startup,
        immediate=immediate,sustainable=stable>=drain+horseCost+kit}
end
local function RStop(bot,s,r,reason,tier)
    if Now()-s.lastR<0.5 then return false end
    if not Submit(bot,s,r,'r_off',nil,nil,false) then return false end
    s.lastR=Now();s.rOnAt=nil;s.rBurstUntil=nil
    s.rRestartAt=Now()+0.5
    Log(bot,'r_policy',reason)
    return true
end
RBeforeAction=function(bot,s,c,a,guard,clear,extraCost)
    local r=bot:GetAbilityByName(R)
    if not r or r:GetLevel()<=0 or not r:GetToggleState() or bot:IsSilenced() then return false end
    local tier,drain,_,horseCost,stable=REconomy(bot,s,c,r,Item(bot,'item_horse_king'))
    local need=a:GetManaCost()+(extraCost or 0)+math.max(0,drain+horseCost-stable)*guard+drain*0.05
    if clear or bot:GetMana()<need then
        if RStop(bot,s,r,clear and 'e_clear_first' or 'protected_action_budget',tier) then return true end
        -- 普通任务最多等现有0.5秒开关间隔；实际施法/往返一旦提交就不再插入R开关。
        return true
    end
    return false
end
local function MaintainToggles(bot,s,c,onlyR,offOnly,intent)
    local r=bot:GetAbilityByName(R)
    local horse=Item(bot,'item_horse_king')
    if r and r:GetLevel()>0 then
        local tier,drain,regen,horseCost,stable,kit,resource=REconomy(bot,s,c,r,horse)
        local heroes,creeps=0,0
        local finisher=false
        for _,u in ipairs(c.enemies) do
            if Cross(bot,u,r) then
                heroes=heroes+1
                if tier==1 and u:GetActualIncomingDamage(Special(r,'damage_per_sec',130)*0.5,DAMAGE_TYPE_MAGICAL)
                >u:GetHealth()+u:GetHealthRegen()*0.5 then finisher=true end
            end
        end
        for _,u in ipairs(c.creeps) do if Cross(bot,u,r) then creeps=creeps+1 end end
        local required=tier>=3 and 1 or tier==2 and 2 or 3
        local e=bot:GetAbilityByName(E)
        local eSoon=e and e:GetLevel()>0 and not e:IsHidden() and e:GetCooldownTimeRemaining()<=1
        local farm=tier>=2 and c.farming and not eSoon and creeps>=required and SafePath(bot,c,bot:GetLocation(),bot:GetLocation())
        local anticipated=false
        -- 只在已有战斗/追退任务中预热，不新增追人或跳入任务；双方预测仍按真实十字相交。
        if tier>=2 and heroes==0 and (c.combat or c.retreat or Now()<(s.followUntil or -90)) then
            for _,u in ipairs(c.enemies) do
                if Valid(u) and GetUnitToUnitDistance(bot,u)<=600
                and (u:GetMovementDirectionStability()>=0.5 or Controlled(u)>=0.4) and Cross(bot,u,r,0.4) then
                    anticipated=true;break
                end
            end
        end
        -- 资源够时单英雄覆盖即可持续；低档只为多人、收割或确有承伤恢复收益短打，不用于普通清线/预热。
        local heroValue=heroes>0 and (tier>=2 or heroes>=2 or finisher or (HP(bot)<0.7 and c.recent))
        local useful=heroValue or farm or anticipated
        local hold=0.35
        if useful then s.rEmptyAt=nil else s.rEmptyAt=s.rEmptyAt or Now() end
        local active=r:GetToggleState()
        if active then s.rOnAt=s.rOnAt or Now() end
        s.rBurstUntil=nil
        local net=math.max(0,drain+horseCost-stable)
        local need=resource.startup+resource.floor+drain*0.05
        -- 只对已经提出的E等眼前动作增加实际费用与保护时间，不重复按整段续航预留技能费。
        if intent then need=math.max(need,resource.startup+(intent.cost or 0)+net*(intent.guard or 0)+drain*0.05) end
        local budget=tier>0 and bot:GetMana()>=need
        local key=string.format('%d:%d:%d:%s:%s:%s',tier,heroes,creeps,tostring(anticipated),tostring(active),tostring(heroValue))
        if (active or useful) and (Now()>=(s.nextRPolicyLog or -90)
        or (key~=s.rPolicyKey and Now()-(s.lastRPolicyLog or -90)>=5)) then
            Log(bot,'r_policy',useful and 'coverage' or 'gap',string.format('tier=%d regen=%.2f stable_regen=%.2f kit_load=%.2f drain=%.2f horse_drain=%.2f net_drain=%.2f forecast_drain=%.2f runway=%.2f sustainable=%s heroes=%d creeps=%d required=%d hero_value=%s finisher=%s anticipated=%s hold=%.2f mana=%.1f budget=%.1f floor=%.1f immediate=%.1f startup=%.1f e_soon=%s',
                tier,regen,stable,kit,drain,horseCost,net,resource.net,resource.runway,tostring(resource.sustainable),heroes,creeps,required,
                tostring(heroValue),tostring(finisher),tostring(anticipated),hold,bot:GetMana(),need,resource.floor,resource.immediate,resource.startup,tostring(eSoon==true)))
            s.rPolicyKey=key;s.lastRPolicyLog=Now();s.nextRPolicyLog=Now()+15
        end
        if Now()-s.lastR>=0.5 then
            -- 游戏每0.05秒实际扣费；持续时不再误用一次启动费用作为关R线。
            local empty=bot:GetMana()<drain*0.05
            if active and (empty or not budget or (not useful and Now()-(s.rEmptyAt or Now())>=hold)) then
                if RStop(bot,s,r,not budget and 'resource_low' or 'no_coverage',tier) then return true end
            elseif not offOnly and not active and useful and budget and Now()>=(s.rRestartAt or -90)
            and Submit(bot,s,r,'r_on',nil,nil,true) then
                s.lastR=Now();s.rOnAt=Now();s.rBurstUntil=nil;return true
            end
        end
    end
    if not onlyR and horse and Now()-s.lastHorse>=0.5 then
        local active=horse:GetToggleState()
        local task=(c.combat or c.retreat or c.close>0 or s.phase~=nil or Now()<(s.followUntil or -90)) and c.nearest<=1100
        -- 这里只核对当前一秒实际耗蓝，不设置额外蓝量比例或Q/E长期费用预留。
        local cost=bot:GetMaxMana()*Special(horse,'onopen_spend_mana_percent',3)/100
        local wanted=task and bot:GetMana()>=cost
        if active~=wanted and Submit(bot,s,horse,'horse_toggle',nil,wanted and HORSE or nil,wanted) then s.lastHorse=Now();return true end
    end
    return false
end
local function Defensive(bot,s,c,urgentOnly)
    local e=bot:GetAbilityByName(E)
    local emergency=(HP(bot)<0.4 and (c.near>0 or c.recent)) or (HP(bot)<0.65 and c.attackers>=2)
    if emergency and not bot:HasModifier(LAMP) and Ready(e) and Submit(bot,s,e,'e_defense',nil,BAT) then return true end
    if emergency and (not Ready(e) or bot:IsSilenced()) and not bot:HasModifier(LAMP) then
        local lamp=Item(bot,'item_tsundere')
        if Ready(lamp) and Submit(bot,s,lamp,'lamp',nil,LAMP) then return true end
    end
    if urgentOnly then return false end
    if c.recent and c.near>0 and HP(bot)<0.85 and Shield(bot,s) then return true end
    local scarf=Item(bot,'item_xuenvdeweijin')
    if Ready(scarf) and not bot:HasModifier('modifier_item_xuenvdeweijin_shield')
    and ((c.combat and c.nearest<650) or c.attackers>0 or (c.retreat and c.nearest<800))
    and Submit(bot,s,scarf,'scarf',nil,'modifier_item_xuenvdeweijin_shield') then return true end
    local broom=Item(bot,'item_horse_red')
    if Ready(broom) and HP(bot)<0.85 and c.near==0 and not bot:WasRecentlyDamagedByAnyHero(4)
    and not bot:HasModifier('modifier_item_horse_red_active') and Submit(bot,s,broom,'broom_recover',nil,'modifier_item_horse_red_active') then return true end
    return false
end
local function QCandidate(bot,s,c)
    local q=bot:GetAbilityByName(Q)
    if not Ready(q) then return nil end
    local range,speed=QGeometry(bot,q)
    local best
    for _,u in ipairs(c.targets) do
        if SpellTarget(bot,u) then
        local distance=GetUnitToUnitDistance(bot,u)
        local delay=math.max(0,q:GetCastPoint())+distance/speed
        local point=u:GetExtrapolatedLocation(delay)
        local kill=u:GetActualIncomingDamage(Special(q,'damage',100),DAMAGE_TYPE_PURE)>u:GetHealth()+u:GetHealthRegen()*delay
        local interrupt=u:IsChanneling()
        local emergency=c.retreat and (u:GetAttackTarget()==bot or distance<500)
        local reason=interrupt and 'interrupt' or kill and 'kill' or emergency and 'emergency' or 'poke'
        local priority=interrupt and 4 or kill and 3 or emergency and 2 or 1
        if G.Distance(bot:GetLocation(),point)<=range-40 and (Controlled(u)>=delay or u:GetMovementDirectionStability()>=0.65 or distance<650) then
            local blocked=false
            for _,other in ipairs(c.enemies) do
                if other~=u and Valid(other) then
                    local p=other:GetExtrapolatedLocation(delay)
                    if G.Distance(bot:GetLocation(),p)<G.Distance(bot:GetLocation(),point)
                    and G.SegmentDistanceToPoint(bot:GetLocation(),point,p)<Special(q,'collision_radius',80)+35 then blocked=true;break end
                end
            end
            local advice=Control.Evaluate(u,{ability=q,impactDelay=delay,purpose=reason~='poke' and reason or nil})
            if not blocked and advice.decision=='ALLOW' and (not best or priority>best.priority or (priority==best.priority and distance<best.distance)) then
                best={target=u,point=point,reason=reason,priority=priority,distance=distance,delay=delay}
            end
        end
        end
    end
    return best
end
local function CastQ(bot,s,candidate)
    if not candidate or not SpellTarget(bot,candidate.target) then return false end
    if Submit(bot,s,bot:GetAbilityByName(Q),'q',candidate.point) then
        s.qShot={target=candidate.target,point=candidate.point,reason=candidate.reason,
            impactAt=Now()+candidate.delay,expires=Now()+candidate.delay+0.45,controlledBefore=Controlled(candidate.target)>0}
        return true
    end
    return false
end
local function EReason(bot,s,c)
    local e=bot:GetAbilityByName(E)
    if not Ready(e) or bot:HasModifier(LAMP) then return nil end
    local contacts,free,kill=0,false,false
    for _,u in ipairs(c.targets) do
        if SpellTarget(bot,u) and GetUnitToUnitDistance(bot,u)<=300 then
            contacts=contacts+1
            free=free or Controlled(u)<0.8
            kill=kill or u:GetActualIncomingDamage(Special(e,'damage_per_sec',40)*1.2,DAMAGE_TYPE_MAGICAL)
                >u:GetHealth()+u:GetHealthRegen()
        end
    end
    if contacts>0 and (c.combat or c.recent or Now()<(s.followUntil or -90)) then
        if kill then return 'e_kill',true end
        if c.recent or c.attackers>0 then return 'e_pressure',true end
        if contacts>=2 then return 'e_multi',true end
        -- 无承伤需求且单体仍有较长控制时，让普通攻击利用窗口，不立即用1秒消失替代输出。
        if free then return 'e_contact',false end
    end
    if c.farming and SafePath(bot,c,bot:GetLocation(),bot:GetLocation()) then
        local near=0
        for _,u in ipairs(c.creeps) do if Valid(u) and GetUnitToUnitDistance(bot,u)<=300 then near=near+1 end end
        if near>=3 then return 'e_farm',false end
    end
    return nil
end
local function CastE(bot,s,c,reason)
    local e=bot:GetAbilityByName(E)
    -- 紧急承伤/收割仍直接E；普通E先协调整段消失的R预算，清线绝不为E预热R。
    if reason~='e_pressure' and reason~='e_kill' then
        if RBeforeAction(bot,s,c,e,1.15,reason=='e_farm') then return true end
        local r=bot:GetAbilityByName(R)
        if reason~='e_farm' and r and r:GetLevel()>0 then
            local tier=REconomy(bot,s,c,r,Item(bot,'item_horse_king'))
            if tier>0 and MaintainToggles(bot,s,c,true,false,{cost=e:GetManaCost(),guard=1.15}) then return true end
        end
    end
    return Submit(bot,s,e,reason,nil,BAT)
end
local function JumpLanding(bot,c,origin,landing,escape)
    -- IsLocationPassable可能把孤立高台也判为可通行；保守限定同层且四周有落脚净空。
    if not IsLocationVisible(landing) or not IsRadiusVisible(landing,180)
    or not IsLocationPassable(landing) or GetHeightLevel(landing)~=GetHeightLevel(origin) then return false end
    for _,angle in ipairs({0,90,180,270}) do
        local edge=Point(landing,angle,96)
        if not IsLocationPassable(edge) or GetHeightLevel(edge)~=GetHeightLevel(landing) then return false end
    end
    if not c.towers then c.towers=Tower.Observe(bot,'remilia').towers end
    if not c.zones then c.zones=Zones.Get(bot) end
    if escape then
        -- 起点已在塔区/危险区时只允许向外脱离，不能因起点在区内而堵死逃生。
        return G.ValidateMovementSegment(origin,landing,c.towers,100)
            and G.ValidateMovementSegment(origin,landing,c.zones,64)
    end
    return SafePath(bot,c,origin,landing)
end
local function EnemiesAt(c,point,radius)
    local count,nearest=0,math.huge
    for _,u in ipairs(c.enemies) do
        if Valid(u) then
            local d=G.Distance(u:GetLocation(),point)
            nearest=math.min(nearest,d)
            if d<=radius then count=count+1 end
        end
    end
    return count,nearest
end
WMoveLanding=JumpLanding
WMoveThreats=function(s,c,point,eta)
    local count,nearest=0,math.huge
    for _,u in ipairs(c.enemies) do
        if Valid(u) then
            local predicted=WPredict(u,eta,WTargetSample(s,u))
            local distance=math.min(G.Distance(u:GetLocation(),point),G.Distance(predicted,point))
            nearest=math.min(nearest,distance)
            if distance<=700 then count=count+1 end
        end
    end
    return count,nearest
end
WMovePlan=function(bot,s,c,purpose,target,preparing)
    local w,e=bot:GetAbilityByName(W),bot:GetAbilityByName(E)
    if not Ready(w) or not Ready(e) then return nil,'move_abilities_unavailable' end
    if bot:IsRooted() or bot:IsSilenced() or Disabled(bot) then return nil,'move_self_control' end
    -- 这是眼前W+E动作的实时费用检查，不长期扣留Q/E费用或设置额外蓝量百分比。
    if bot:GetMana()<w:GetManaCost()+e:GetManaCost() then return nil,'move_combo_mana' end
    local escape=purpose=='escape'
    local origin=Copy(bot:GetLocation())
    local _,startNearest=EnemiesAt(c,origin,700)
    local home,homeDistance,escapeReason,escapePursuers
    if escape then
        local needed
        needed,escapeReason,escapePursuers=WEscapeNeed(bot,s,c,preparing)
        if not needed then
            -- 只记录原宽条件附近的拒绝，每10秒一条，不为无战斗的普通扫描制造日志。
            if not preparing and (c.retreat or (HP(bot)<0.4 and c.recent)) and Now()>=(s.nextEscapeRejectLog or -90) then
                s.nextEscapeRejectLog=Now()+10
                Log(bot,'w_mobility','escape_reject',string.format('purpose=escape gate=%s hp=%.2f pursuers=%d hero_hit=%s',
                    escapeReason,HP(bot),escapePursuers,tostring(bot:WasRecentlyDamagedByAnyHero(1.5))))
            end
            return nil,'move_'..escapeReason
        end
        if HP(bot)<0.28 and startNearest<450 then return nil,'move_need_immediate_e' end
        home=GetShopLocation(bot:GetTeam(),SHOP_HOME);homeDistance=G.Distance(origin,home)
        if homeDistance<550 then return nil,'move_already_home' end
    else
        if (not preparing and not c.combat) or c.retreat or c.seriousRetreat
        or HP(bot)<(c.profile=='damage' and 0.65 or 0.55) then return nil,'move_chase_safety' end
        if not SpellTarget(bot,target) then return nil,'move_target_invalid' end
    end
    local channel=math.max(0,w:GetChannelTime())
    local maxGrid=math.floor(channel/0.05+0.001)
    if maxGrid<3 then return nil,'move_channel_unavailable' end
    local full=s.shortDisabled or (preparing and (s.prepSamples or 0)>=2 and (s.prepGap or 0)>0.035)
    local first,last=full and maxGrid or 3,maxGrid
    local offsets=escape and not preparing and {0,-30,30,-60,60,-90,90} or {0}
    if escape and preparing and not full then
        first=math.max(3,math.min(maxGrid,math.floor(G.Distance(origin,s.plan.goal)/150+0.5)));last=first
    end
    local step=WStep(s)
    local best
    for grid=last,first,-1 do
        local nominal=(grid-0.5)*0.05
        local charge=full and channel or math.max(0.01,math.min(channel,nominal+(s.wReleaseBias or 0)))
        local impact=math.max(0,w:GetCastPoint())+(s.wStartMargin or 0.05)+charge+(grid+1)*step+0.1
            +math.max(0,e:GetCastPoint())+(preparing and 0 or 0.15)
        local predicted=not escape and WPredict(target,impact,WTargetSample(s,target)) or nil
        local angle=Angle(origin,escape and (preparing and s.plan.goal or home) or predicted)
        for _,offset in ipairs(offsets) do
            local point=Point(origin,angle+offset,grid*150)
            local count,nearest=WMoveThreats(s,c,point,impact)
            local allies=AllyCount(c,point,900)
            local valid,score,priority
            if escape then
                local progress=homeDistance-G.Distance(point,home)
                valid=progress>=300 and count<=1 and (nearest==math.huge or (nearest>=600 and nearest>=startNearest+250))
                score=progress+(nearest==math.huge and 1800 or math.min(1800,nearest))*0.25-impact*60
                priority=true
            else
                local gap=c.profile=='damage' and 500 or 180
                local remaining=G.Distance(origin,predicted)-grid*150
                local valuable=target:GetHealth()/math.max(1,target:GetMaxHealth())<0.45
                valid=math.abs(remaining-gap)<=100 and count<=2 and count<=allies+1
                    and (allies>0 or valuable) and (c.profile~='damage' or valuable)
                score=grid*150-math.abs(remaining-gap)-impact*60
                priority=allies>0 and allies>AllyCount(c,origin,800) and G.Distance(origin,predicted)>=800
            end
            if valid and (not best or score>best.score)
            and WMoveLanding(bot,c,origin,point,escape) then
                -- 单格计时误差或E起手前的一步回拉仍需可落脚；不靠飞越孤立高台完成任务。
                local before=Point(origin,angle+offset,(grid-1)*150)
                local after=Point(origin,angle+offset,math.min(maxGrid,grid+1)*150)
                if WMoveLanding(bot,c,origin,before,escape) and WMoveLanding(bot,c,origin,after,escape) then
                    best={mobility=purpose,target=target,goal=Copy(point),location=point,predicted=point,origin=origin,
                        angle=(angle+offset)%360,grid=grid,nominal=nominal,charge=charge,full=full,channel=channel,
                        step=step,impact=impact,radius=140,margin=0,error=0,control=0,stability=1,controlled=false,
                        eReady=true,needsShield=false,enemyCount=count,allies=allies,priority=priority,score=score,
                        prediction='mobility_fixed_goal',home=home,homeDistance=homeDistance,startNearest=startNearest,
                        escapeReason=escapeReason,escapePursuers=escapePursuers}
                end
            end
        end
    end
    return best,not best and 'move_no_safe_landing' or nil
end
local function TryWMove(bot,s,c,purpose,advanceOnly)
    if s.phase or s.pending or Now()<s.retryAt or Actions.Protected(bot) or Disabled(bot) then return false end
    local key=purpose=='escape' and 'wEscapeCandidate' or 'wChaseCandidate'
    local cached=s[key]
    if not cached or cached.at~=c.at then
        local target
        if purpose=='chase' then
            target=bot:GetTarget()
            if not SpellTarget(bot,target) then target=bot:GetAttackTarget() end
        end
        cached={at=c.at,plan=WMovePlan(bot,s,c,purpose,target,false)};s[key]=cached
    end
    local plan=cached.plan
    if not plan or (advanceOnly and not plan.priority) then return false end
    local w,e=bot:GetAbilityByName(W),bot:GetAbilityByName(E)
    if RBeforeAction(bot,s,c,w,WGuard(w,plan),false,e:GetManaCost()) then return true end
    Begin(bot,s,plan);return true
end
local function Jump(bot,s,c,escape)
    if s.phase or s.pending or bot:IsRooted() or bot:IsMuted() or Now()<(s.jumpRetryAt or -90) then return false end
    local item=Item(bot,'item_nb9ball')
    if not Ready(item) then item=Item(bot,'item_wanmeitiaoyuezhuangzhi') end
    if not Ready(item) then return false end
    local nb=item:GetName()=='item_nb9ball'
    if nb and bot:HasModifier(JUMP) then return false end
    -- Bot文档未给出GetCastRangeBonus；仅使用KV基础999/499，不读服务端99999虚假范围。
    local range=(nb and Special(item,'AbilityCastRange',999) or Special(item,'distance',499))-40
    local origin=Copy(bot:GetLocation())
    local landing
    if escape then
        if not ((c.retreat and (c.nearest<1200 or c.recent)) or (HP(bot)<0.4 and c.recent)) then return false end
        local home=GetShopLocation(bot:GetTeam(),SHOP_HOME)
        local homeDistance=G.Distance(origin,home)
        if homeDistance<350 then return false end
        local _,nearest=EnemiesAt(c,origin,700)
        local best=-math.huge
        local angle=Angle(origin,home)
        for _,offset in ipairs({0,-30,30,-60,60,-90,90}) do
            local point=Point(origin,angle+offset,math.min(range,homeDistance-100))
            local count,newNearest=EnemiesAt(c,point,700)
            local progress=homeDistance-G.Distance(point,home)
            if G.Distance(origin,point)>=250 and progress>=100 and count<=c.near
            and (nearest==math.huge or (newNearest>=600 and newNearest>=nearest+250))
            and JumpLanding(bot,c,origin,point,true) then
                local score=(newNearest==math.huge and 1800 or math.min(1800,newNearest))+progress*0.2
                if score>best then best=score;landing=point end
            end
        end
    else
        if c.retreat or not c.combat or HP(bot)<(c.profile=='damage' and 0.65 or 0.55) then return false end
        local target=bot:GetTarget()
        if not SpellTarget(bot,target) then target=bot:GetAttackTarget() end
        if not SpellTarget(bot,target) then return false end
        -- 输出保留约500距离继续Q消耗；前排才贴近至约280，不新增强制跳入RE。
        local gap=c.profile=='damage' and 500 or 280
        local predicted=target:GetExtrapolatedLocation(math.max(0,item:GetCastPoint())+0.1)
        local distance=G.Distance(origin,predicted)
        if distance<gap+250 then return false end
        local point=Point(origin,Angle(origin,predicted),math.min(range,distance-gap))
        local enemies=EnemiesAt(c,point,800)
        local allies=AllyCount(c,point,900)
        local valuable=target:GetHealth()/math.max(1,target:GetMaxHealth())<0.45 or Controlled(target)>=0.25
        if enemies<=2 and enemies<=allies+1 and (allies>0 or valuable)
        and JumpLanding(bot,c,origin,point,false) then landing=point end
    end
    if not landing then return false end
    local kind=escape and 'jump_escape' or 'jump_chase'
    if not Submit(bot,s,item,kind,landing,nb and JUMP or nil) then return false end
    s.pending.jump={origin=origin,location=Copy(landing),hadModifier=nb and bot:HasModifier(JUMP) or false}
    s.pending.untilAt=Now()+math.min(1.2,math.max(0.6,item:GetCastPoint()+0.6))
    return true
end
local function ShardCandidate(bot,s,c)
    local shard=bot:GetAbilityByName(SHARD)
    if not Inventory.ShardGranted(bot) or not Ready(shard) then return nil end
    -- 服务端GetCastRange为0；按KV的200范围选圆心，不让引擎行走到施法点，也不假设施法距离加成。
    local range=Special(shard,'AbilityCastRange',200)-10
    local radius=Special(shard,'radius',150)
    local delay=math.max(0,shard:GetCastPoint())+0.05
    local origin=bot:GetLocation()
    local best
    for _,u in ipairs(c.targets) do
        if SpellTarget(bot,u) and GetUnitToUnitDistance(bot,u)<=range+radius then
            local predicted=u:GetExtrapolatedLocation(delay)
            local distance=G.Distance(origin,predicted)
            local point=Point(origin,Angle(origin,predicted),math.min(range,math.max(20,distance)))
            local kill=u:GetActualIncomingDamage(Special(shard,'bone_damage',450),DAMAGE_TYPE_PHYSICAL)
                >u:GetHealth()+u:GetHealthRegen()*delay
            local control=Controlled(u)
            local reason,priority
            local selfPeel=(c.retreat or (c.recent and HP(bot)<0.55))
                and (u:GetAttackTarget()==bot or GetUnitToUnitDistance(bot,u)<=220)
            local allyPeel,peelAlly=false,nil
            for _,ally in ipairs(c.allies) do
                if Valid(ally) and u:GetAttackTarget()==ally and GetUnitToUnitDistance(u,ally)<=300
                and ally:GetHealth()/math.max(1,ally:GetMaxHealth())<0.6 then allyPeel=true;peelAlly=ally;break end
            end
            if u:IsChanneling() then reason='interrupt';priority=4
            elseif kill then reason='kill';priority=3
            elseif selfPeel then reason='peel_self';priority=2
            elseif allyPeel then reason='peel_ally';priority=1 end
            local safeControl=control>delay+0.15 or Now()<(s.followUntil or -90)
            local covered=G.Distance(point,predicted)<=radius-25
                and (control>=delay or u:GetMovementDirectionStability()>=0.5 or distance<=200)
            if reason and covered and (kill or reason=='interrupt' or not safeControl) then
                -- 范围内还会推走其他英雄；已有安全控制目标时不为普通解围破坏该窗口。
                local disrupt=false
                if not selfPeel then
                    for _,other in ipairs(c.targets) do
                        if other~=u and SpellTarget(bot,other) and Controlled(other)>delay+0.3
                        and G.Distance(other:GetExtrapolatedLocation(delay),point)<=radius then disrupt=true;break end
                    end
                end
                local advice=Control.Evaluate(u,{ability=shard,impactDelay=delay,purpose=reason=='interrupt' and 'interrupt' or kill and 'kill' or 'emergency'})
                if not disrupt and advice.decision=='ALLOW' and (not best or priority>best.priority) then
                    best={target=u,point=point,reason=reason,priority=priority,delay=delay,kill=kill,
                        tracePrediction=Copy(predicted),traceTarget=Copy(u:GetLocation()),traceAt=Now(),
                        traceAlly=reason=='peel_ally' and peelAlly or nil}
                end
            end
        end
    end
    return best
end
local function CastShard(bot,s,c,candidate)
    if not candidate or not SpellTarget(bot,candidate.target) then return false end
    local shard=bot:GetAbilityByName(SHARD)
    if RBeforeAction(bot,s,c,shard,candidate.delay+0.1) then return true end
    local traceBefore=ShardTrace.Prepare(bot,shard,candidate)
    if not Submit(bot,s,shard,'shard_'..candidate.reason,candidate.point) then return false end
    ShardTrace.Begin(bot,shard,candidate,traceBefore)
    local targets={}
    for _,u in ipairs(c.targets) do
        if SpellTarget(bot,u) and G.Distance(u:GetExtrapolatedLocation(candidate.delay),candidate.point)<=Special(shard,'radius',150) then
            targets[#targets+1]=u
        end
    end
    s.pending.shard={targets=targets}
    Log(bot,'shard_plan',candidate.reason,string.format('target=%s point=%.1f,%.1f delay=%.3f physical_kill=%s',
        candidate.target:GetUnitName(),candidate.point.x,candidate.point.y,candidate.delay,tostring(candidate.kill)))
    return true
end
local function ObserveShard(bot,s)
    local observation=s.shardObserve
    if not observation then return end
    for _,u in ipairs(observation.targets) do
        if Valid(u) and u:HasModifier(SHARD_PUSH) then
            ShardTrace.Effect(bot,'visible_push_modifier',u)
            Log(bot,'shard_effect','visible_push_modifier',string.format('target=%s cast=%s',u:GetUnitName(),observation.reason))
            s.shardObserve=nil;return
        end
    end
    if Now()>=observation.untilAt then
        ShardTrace.Effect(bot,'effect_unobserved')
        Log(bot,'shard_effect','effect_unobserved','visibility_or_modifier_not_confirmed')
        s.shardObserve=nil
    end
end
local function Urgent(bot,s,c,candidate)
    if Jump(bot,s,c,true) then return true end
    if Defensive(bot,s,c,true) then return true end
    -- 生命紧急保护之后先处理打断/击杀/撤退控制，普通开关和进攻防具不能挤占这个窗口。
    if candidate and candidate.reason~='poke' and CastQ(bot,s,candidate) then return true end
    if TryWMove(bot,s,c,'escape') then return true end
    local eReason,highE=EReason(bot,s,c)
    if highE and CastE(bot,s,c,eReason) then return true end
    -- Q没有可执行高价值候选时，魔晶才承担备用打断/物理收割/解围；不常规推走安全抓回目标。
    if CastShard(bot,s,c,ShardCandidate(bot,s,c)) then return true end
    return false
end
local function Ordinary(bot,s,c)
    local candidate=QCandidate(bot,s,c)
    if Urgent(bot,s,c,candidate) then return true end
    local eReason=EReason(bot,s,c)
    -- 关闭到期或预算不足的R先于普通消耗/新W；紧急E、Q打断/收割已在上方处理。
    if MaintainToggles(bot,s,c,true,true) then return true end
    -- 先评估接应/优势单挑/己方塔的完整抓回，再考虑向前落地，避免移动用途抢走一级W机会。
    if ScanW(bot,s,c,candidate~=nil) then return true end
    if TryWMove(bot,s,c,'chase',true) then return true end
    if candidate and not c.retreat and CastQ(bot,s,candidate) then return true end
    if eReason and CastE(bot,s,c,eReason) then return true end
    if Defensive(bot,s,c) then return true end
    if MaintainToggles(bot,s,c) then return true end
    if Jump(bot,s,c,false) then return true end
    if TryWMove(bot,s,c,'chase') then return true end
    return false
end
function M.Think(bot)
    if not M.IsHero(bot) then return false end
    local s=State(bot)
    LaneTrace.Observe(bot,s)
    -- 诊断先于pending/死亡早退采边沿；没有动作或保护权，不改变原入口返回值。
    ShardTrace.Poll(bot)
    if not bot:IsAlive() then
        if Inventory.Active(bot) then Inventory.Update(bot) end
        if s.phase then Release(bot,s,'death') end
        s.pending=nil;s.qShot=nil;s.shardObserve=nil;s.rOnAt=nil;s.rBurstUntil=nil;return true
    end
    -- 三个自然入口共用同一时刻的结果，不能因专属入口绕过通用节流而重复下单。
    if s.lastThink==Now() then return s.lastHandled==true end
    s.lastThink=Now();s.lastHandled=true
    if Inventory.Active(bot) and Inventory.Think(bot) then return true end
    if ObservePending(bot,s) then return true end
    ObserveShard(bot,s)
    ProfileFor(bot,s)
    local shot=s.qShot
    if shot and Now()>=shot.impactAt and Now()<=shot.expires and SpellTarget(bot,shot.target) and Controlled(shot.target)>0
    and not shot.controlObserved then
        shot.controlObserved=true
        Log(bot,'control_observed','q_window','source=visible_control_not_hit_proof')
    end
    if s.phase then
        -- 已提交任务不让出；安全撤退准备也保留短期优先级，其他准备仍让紧急保护/Q打断收割抢占。
        if not s.committed and not s.pending and not Busy(bot) and not Disabled(bot) and not Actions.Protected(bot) then
            local c=Context(bot,s)
            local escape=s.plan and s.plan.mobility=='escape'
            if c.seriousRetreat and not escape then Release(bot,s,'yield_retreat')
            elseif not escape and Urgent(bot,s,c,QCandidate(bot,s,c)) then Release(bot,s,'yield_urgent');return true end
        end
    end
    if s.phase then
        if UpdateW(bot,s) then return true end
    end
    -- 孤立的真实W、回程自锁和E消失期间保持观察；不能用IsInvulnerable提前跳过整个入口。
    if RealW(bot) or bot:HasModifier(BAT) or Busy(bot) or Disabled(bot) or Actions.Protected(bot) then return true end
    local c=Context(bot,s)
    if s.qShot and Now()>s.qShot.expires+1.5 then s.qShot=nil end
    if Now()<(s.nextOrdinary or -90) then s.lastHandled=false;return false end
    s.nextOrdinary=Now()+0.2
    if Ordinary(bot,s,c) then return true end
    s.lastHandled=false
    return false
end
function M.OnEnd(bot)
    if not M.IsHero(bot) then return false end
    local s=State(bot)
    if s.phase and not s.committed and not s.pending then Release(bot,s,'mode_end') end
    -- 已提交施法与W间隙由同一状态推进；模式切换不清动作，是否E截返只由冻结用途决定。
    return s.phase~=nil or M.Protected(bot) or Inventory.Active(bot)
end
return M
