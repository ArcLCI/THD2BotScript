-- 秦心R1.7：保留R1.6连段与爆发，危险斩击后撤离，孤身Q检查后续退路。
local S=require(GetScriptDirectory()..'/THDFuncLib/heroes/kokoro/kokoro_common')
local Items=require(GetScriptDirectory()..'/THDFuncLib/heroes/kokoro/kokoro_items')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local G=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local K={IsHero=S.IsHero}
function K.Protected(bot) return Actions.KokoroProtected(bot) end
function K.LifecycleDesire(bot)
    if not K.IsHero(bot) then return 0 end
    S.Observe(bot)
    S.DisengagePoint(bot)
    return K.Protected(bot) and 1.01 or 0
end
local function QRange(a,c) return S.Special(a,'cast_range',500)+(c.mask.rage and S.Special(a,'xi_cast_range',400) or 0) end
local function ReservedMana(bot,a)
    local q=bot:GetAbilityByName(S.Q)
    return bot:GetMana()>=a:GetManaCost()+(q and q:GetManaCost() or 80)
end
local function FollowAfterQ(bot,c,a,target)
    if c.damage and target then
        -- 只保留落地后的W候选，不锁模式、不排队；失败或目标离开时正常重新决策。
        S.State(bot).wFollow={target=target,ability=a,untilAt=S.Now()+a:GetCastPoint()+0.8}
    end
end
local function NormalRKill(bot,c,target,a)
    a=a or bot:GetAbilityByName(S.R)
    if not a or a:GetLevel()<1 or a:IsHidden() then return false,0 end
    local health=math.min(target:GetMaxHealth(),target:GetHealth()+math.max(0,target:GetHealthRegen())*0.9)
    local raw=S.Special(a,'damage',0.5)*(target:GetMaxHealth()-health)
        +(c.mask.rage and S.Special(a,'xi_damage',100) or 0)
    local damage=S.Damage(bot,target,raw,DAMAGE_TYPE_MAGICAL)
    return damage>=health+math.max(50,target:GetMaxHealth()*0.06),raw,damage
end
local function EFollow(bot,c)
    local s=S.State(bot)
    local target=s.eTarget
    if target==nil then return false end
    if not S.HeroEnemy(bot,target) or c.retreat or c.serious or target:IsAttackImmune() then
        s.eTarget=nil;return false
    end
    local a=bot:GetAbilityByName(S.E)
    if not S.SafeSkillPoint(bot,c,target:GetLocation(),false,a) then
        if not c.damage then s.eTarget=nil end
        return false
    end
    -- 先让0.5秒击退完成，再在真实二段窗口内跟进；窗口本身不锁模式。
    if S.Now()-(s.eAt or S.Now())<0.5 or S.Remaining(bot,S.FOLLOW)<0.25
        or GetUnitToUnitDistance(bot,target)<bot:GetAttackRange()+40 or not S.MobilityAllowed(bot) then return false end
    if not S.Cast(bot,a,'e_follow') then return false end
    return true
end
local function E(bot,c,urgent)
    local a=bot:GetAbilityByName(S.E)
    if not S.CanCast(bot,a) or bot:HasModifier(S.FOLLOW) then return false end
    local range=math.max(0,a:GetCastRange()-10)
    for _,u in ipairs(c.enemies) do
        if S.HeroEnemy(bot,u) and not u:IsMagicImmune() and not IsMagicBlocking(u)
            and GetUnitToUnitDistance(bot,u)<=range then
            local victim=u:GetAttackTarget()
            local peel=victim and S.Visible(victim) and victim:GetTeam()==bot:GetTeam() and victim:IsHero()
                and (S.HP(victim)<0.45 or victim==bot and c.retreat)
            local interrupt=u:IsChanneling()
            local held=Control.Query(u)
            local distance=S.Special(a,'knockback_distance',300)+(c.mask.rage and 400 or 0)
            local direction=u:GetLocation()-bot:GetLocation()
            local landing=direction:Length2D()>1 and u:GetLocation()+direction/direction:Length2D()*distance or u:GetLocation()
            local collective=false
            for _,ally in ipairs(c.allies) do
                if ally~=bot and S.Visible(ally) and ally:GetAttackTarget()==u
                    and S.Distance(ally:GetLocation(),landing)>ally:GetAttackRange()+150 then collective=true end
            end
            local follow=S.State(bot).wFollow
            local focus=u==c.target or c.damage and follow and S.Now()<follow.untilAt and u==follow.target
            -- QW后接E，也允许Q/W均不可用时用E续攻；仅给当前可施放的斩杀R让路。
            local qwDone=follow and follow.wDone and S.Now()<follow.untilAt and u==follow.target
            local qwSpent=not S.Ready(bot:GetAbilityByName(S.Q)) and not S.Ready(bot:GetAbilityByName(S.W))
            local r=bot:GetAbilityByName(S.R)
            local finish=S.CanCast(bot,r) and NormalRKill(bot,c,u,r)
            local chase=c.damage and focus and (qwDone or qwSpent) and not finish
            local offensive=not urgent and not c.retreat and not c.serious and not c.keepJoy and focus and not collective
                and not held.hard.active and S.SafeSkillPoint(bot,c,landing,false,a)
                and (c.damage and chase or not c.damage and (c.mask.joy or c.mask.sorrow or S.HP(u)<0.35))
            if interrupt or peel or offensive then return S.Cast(bot,a,'e',u) end
        end
    end
    return false
end
local function QLine(bot,c,point)
    local origin=bot:GetLocation()
    local count,nearest,nearestDistance=0,nil,math.huge
    for _,u in ipairs(c.enemies) do
        if S.HeroEnemy(bot,u) then
            local future=u:GetExtrapolatedLocation(0.3)
            if G.SegmentDistanceToPoint(origin,point,future)<=85 then
                count=count+1
                local d=S.Distance(origin,future)
                if d<nearestDistance then nearest,nearestDistance=u,d end
            end
        end
    end
    return count,nearest
end
local function CastQ(bot,c,point,kind,target)
    local a,s=bot:GetAbilityByName(S.Q),S.State(bot)
    if not S.CanCast(bot,a) or not S.MobilityAllowed(bot) or not S.SafeSkillPoint(bot,c,point,kind=='q_escape',a) then return false end
    if kind~='q_escape' and not S.SoloQAllowed(bot,c,point,target) then return false end
    if bot:IsFacingLocation(point,8) then
        if not S.Cast(bot,a,kind,nil,point) then return false end
        FollowAfterQ(bot,c,a,target)
        return true
    end
    if s.aim then return false end
    -- Q按实时朝向位移：先提交安全短步转向，最多保留0.45秒，绝不无限追着目标走。
    local step=S.Toward(bot:GetLocation(),point,55)
    if not IsLocationPassable(step) then return false end
    local accepted=Actions.Move(bot,step,12,'move',true,'kokoro')
    if not accepted then return false end
    s.aim={point=S.Copy(point),kind=kind,target=target,untilAt=S.Now()+0.45}
    s.issuedAt=S.Now()
    return true
end
local function Aim(bot,c)
    local s=S.State(bot)
    local aim=s.aim
    if not aim then return false end
    local escape=aim.kind=='q_escape'
    local a=bot:GetAbilityByName(S.Q)
    if not S.CanCast(bot,a) or not S.MobilityAllowed(bot) or not escape and (c.retreat or c.serious)
        or aim.target and not S.HeroEnemy(bot,aim.target) then s.aim=nil;return false end
    local desired=aim.point
    if c.damage and aim.target then
        -- 转向期间按目标当前位置刷新预测，避免继续冲向已过时的追击落点。
        local future=aim.target:GetExtrapolatedLocation(math.max(0.3,a:GetCastPoint()))
        local direction=future-bot:GetLocation()
        desired=direction:Length2D()>1 and future+direction/direction:Length2D()*35 or future
    end
    local point=S.Toward(bot:GetLocation(),desired,QRange(a,c)-25)
    if not S.SafeSkillPoint(bot,c,point,escape,a) then s.aim=nil;return false end
    if not escape and not S.SoloQAllowed(bot,c,point,aim.target) then s.aim=nil;return false end
    if aim.kind=='q_interrupt' then
        local _,nearest=QLine(bot,c,point)
        if not c.mask.sorrow or nearest~=aim.target or not aim.target:IsChanneling() then s.aim=nil;return false end
    end
    if bot:IsFacingLocation(point,8) then
        s.aim=nil
        if not S.Cast(bot,a,aim.kind,nil,point) then return false end
        FollowAfterQ(bot,c,a,aim.target)
        return true
    end
    return true
end
local function Q(bot,c,escape,interruptOnly)
    local a=bot:GetAbilityByName(S.Q)
    if not S.CanCast(bot,a) or not S.MobilityAllowed(bot) then return false end
    local range=QRange(a,c)-25
    if escape then
        local point=S.EscapePoint(bot,c,range)
        return point~=nil and CastQ(bot,c,point,'q_escape')
    end
    if c.retreat or c.serious then return false end
    local w=bot:GetAbilityByName(S.W)
    local comboReady=S.Ready(w) and bot:GetMana()>=a:GetManaCost()+w:GetManaCost()
    for _,u in ipairs(c.enemies) do
        if S.HeroEnemy(bot,u) and not u:IsMagicImmune() then
            local point=u:GetExtrapolatedLocation(math.max(0.3,a:GetCastPoint()))
            local distance=S.Distance(bot:GetLocation(),point)
            if distance<=range then
                local _,nearest=QLine(bot,c,point)
                local interrupt=c.mask.sorrow and u:IsChanneling() and nearest==u
                local raw=S.Special(a,'damage',50)*(c.mask.rage and 2 or 1)
                local lethal=S.Damage(bot,u,raw,DAMAGE_TYPE_MAGICAL)>u:GetHealth()+35
                -- 全阶段可主动找QW窗口；Q本身会切怒面，不必预先处于怒面才衔接双倍W。
                local focus=u==c.target or c.target==nil and comboReady
                local engage=focus and distance>bot:GetAttackRange()+(c.damage and 40 or 100)
                    and (not c.damage or not S.Ready(w) or comboReady)
                local burst=c.damage and focus and comboReady
                local joy=not c.damage and c.mask.joy and u==c.target and not bot:IsDisarmed()
                    and not bot:HasModifier('modifier_ability_thdots_kokoro01_movespeed_buff')
                if interrupt or not interruptOnly and (lethal or not c.keepJoy and (engage or joy or burst)) then
                    -- 落在敌人近侧仍须让线段穿过目标，否则只位移却拿不到伤害/锁闭。
                    local direction=point-bot:GetLocation()
                    local landing=distance>1 and point+direction/distance*35 or point
                    landing=S.Toward(bot:GetLocation(),landing,range)
                    if CastQ(bot,c,landing,interrupt and 'q_interrupt' or 'q_engage',u) then return true end
                end
            end
        end
    end
    return false
end
local function W(bot,c)
    local a=bot:GetAbilityByName(S.W)
    if not S.CanCast(bot,a) then return false end
    local radius=S.Special(a,'radius',400)-20
    local heroes,creeps=0,0
    local raw=S.Special(a,'damage',65)*(c.mask.rage and 2 or 1)+bot:GetAttributeValue(ATTRIBUTE_INTELLECT)
    local lethal=false
    for _,u in ipairs(c.enemies) do
        if S.HeroEnemy(bot,u) and not u:IsMagicImmune() and GetUnitToUnitDistance(bot,u)<=radius then
            heroes=heroes+1
            lethal=lethal or S.Damage(bot,u,raw,DAMAGE_TYPE_MAGICAL)>u:GetHealth()+25
        end
    end
    for _,u in ipairs(c.creeps) do
        if S.Enemy(bot,u) and not u:IsMagicImmune() and GetUnitToUnitDistance(bot,u)<=radius then creeps=creeps+1 end
    end
    local heal=c.mask.joy and S.Special(a,'heal',30)*(creeps+heroes*2) or 0
    local needHeal=heal>=60 and bot:GetMaxHealth()-bot:GetHealth()>=heal*0.7
    -- 输出对线不为清兵/普通续航推线；野怪、打英雄和严重危险急救仍可使用W。
    if c.damage and c.laning and heroes==0 and not (c.serious and needHeal)
        and #bot:GetNearbyLaneCreeps(radius,true)>0 then return false end
    if lethal or needHeal or heroes>0 and (not c.retreat or c.mask.sorrow)
        or not c.retreat and creeps>=3 and ReservedMana(bot,a) then
        return S.Cast(bot,a,needHeal and 'w_heal' or c.mask.sorrow and 'w_slow' or 'w_damage')
    end
    return false
end
local function FollowW(bot,c)
    local s=S.State(bot)
    local follow=s.wFollow
    if not c.damage or not follow then return false end
    if S.Now()>=follow.untilAt or c.retreat or c.serious or not S.HeroEnemy(bot,follow.target) then
        s.wFollow=nil;return false
    end
    if follow.wIssued and not follow.wDone and follow.w:GetCooldownTimeRemaining()>0 then
        -- W实际进入冷却才开放追击E；发单失败不能冒充已经完成QW。
        follow.wDone=true;follow.untilAt=S.Now()+3
    end
    if follow.wDone or follow.ability:IsNull() or follow.ability:GetCooldownTimeRemaining()<=0 then return false end
    if not c.mask.rage then return false end
    local w=bot:GetAbilityByName(S.W)
    if GetUnitToUnitDistance(bot,follow.target)>S.Special(w,'radius',400)-20 then return false end
    if W(bot,c) then follow.w=w;follow.wIssued=true;return true end
    return false
end
local function F(bot,c,defensive)
    local a=bot:GetAbilityByName(S.F)
    if bot:HasModifier('modifier_ability_thdots_kokoroEx_2_active') then return false end
    local strength=bot:GetAttributeValue(ATTRIBUTE_STRENGTH)
    local agility=bot:GetAttributeValue(ATTRIBUTE_AGILITY)
    local intellect=bot:GetAttributeValue(ATTRIBUTE_INTELLECT)
    local primary=bot:GetPrimaryAttribute()
    if defensive then
        return c.pressured and S.HP(bot)<0.5 and primary==ATTRIBUTE_STRENGTH
            and strength>=math.max(agility,intellect) and S.Cast(bot,a,'f_survival')
    end
    return c.target~=nil and not c.retreat and not c.serious and GetUnitToUnitDistance(bot,c.target)<=700
        and S.Cast(bot,a,'f_combat')
end
local function D(bot,c,slashTarget)
    local a=bot:GetAbilityByName(S.D)
    local target=slashTarget or c.target
    if not target or not S.HeroEnemy(bot,target) or target:IsMagicImmune() or target:IsAttackImmune()
        or target:HasModifier('modifier_ability_thdots_kokoroEx') or bot:IsDisarmed() then return false end
    local range=S.Special(a,'radius',600)-20
    local distance=GetUnitToUnitDistance(bot,target)
    if distance>range or not slashTarget and (c.retreat or distance>bot:GetAttackRange()+100) then return false end
    return S.Cast(bot,a,'d_attack_window')
end
local function R(bot,c,emergency)
    local rw=bot:GetAbilityByName(S.RW)
    local slash=rw and not rw:IsHidden() and rw:IsActivated() and rw:GetLevel()>0
    local a=slash and rw or bot:GetAbilityByName(S.R)
    if not S.CanCast(bot,a) then return false end
    local best,score=nil,-math.huge
    for _,u in ipairs(c.enemies) do
        if S.HeroEnemy(bot,u) and not u:IsMagicImmune() and not IsMagicBlocking(u)
            and GetUnitToUnitDistance(bot,u)<=a:GetCastRange()-20 then
            local origin,point=bot:GetLocation(),u:GetLocation()
            local delta=point-origin
            local landing=slash and point or delta:Length2D()>1 and point+delta/delta:Length2D()*300 or point
            local kill,raw,damage=false,0,0
            if not slash and not emergency then kill,raw,damage=NormalRKill(bot,c,u,a) end
            local safe=S.SafeSkillPoint(bot,c,landing,emergency and slash,a,kill and u or nil)
            local value
            if slash and not u:IsAttackImmune() then
                local diversion=S.Count(bot,c.creeps,point,600)
                local heroCount=S.Count(bot,c.enemies,point,600)
                if safe and ((not c.retreat and not c.serious and diversion<=2) or emergency and c.pressured) then
                    value=200-diversion*35-math.max(0,heroCount-1)*25+(u==c.target and 40 or 0)+(1-S.HP(u))*20
                end
            elseif not slash and safe and not emergency then
                local heal=c.mask.joy and math.min(raw,u:GetMaxHealth()) or 0
                local sustain=c.front and S.HP(bot)<0.65 and heal>=bot:GetMaxHealth()*0.18
                    and c.pressured and not c.serious
                -- 普通R也用于有分量的爆发：先扣魔抗，至少打当前血量45%且达到绝对/最大血量门槛。
                local burst=not c.retreat and not c.serious and (c.damage or c.pressured)
                    and damage>=math.max(220,u:GetMaxHealth()*0.18) and damage>=u:GetHealth()*0.45
                if kill or burst or sustain then
                    value=(kill and 500 or burst and 250 or 100)+math.min(heal,bot:GetMaxHealth()-bot:GetHealth())*0.1
                end
            end
            if value and value>score then best,score=u,value end
        end
    end
    if not best then return false end
    if slash and not emergency then
        if F(bot,c,false) or D(bot,c,best) or Items.Comet(bot,c) then return true end
    end
    return S.Cast(bot,a,slash and 'slash' or 'r',best)
end
function K.Think(bot)
    if not K.IsHero(bot) then return false end
    S.Observe(bot)
    Items.ObserveProgression(bot)
    if not bot:IsAlive() then return true end
    local s=S.State(bot)
    -- 外部控制与TP拥有命令时不接管；真实R状态始终优先于普通决策。
    if bot:HasModifier('modifier_thdots_medicine04_debuff') then s.aim=nil;s.eTarget=nil;return true end
    if bot:HasModifier(S.RCAST) or bot:HasModifier(S.SLASH) or s.pending then return true end
    if s.issuedAt==S.Now() then return true end
    if Actions.Protected(bot,'kokoro') or bot.THD_TP or bot:NumQueuedActions()>0 then s.aim=nil;return true end
    if S.Now()<(bot.THD_CounterplayItemUntil or -90) then return true end
    local c=S.Context(bot)
    local exitPoint=S.DisengagePoint(bot,c)
    if s.aim and Aim(bot,c) then return true end
    -- 技能/物品入口同帧只评估一次；下一原生回调即可重新决策，不另加计时间隔。
    if s.decidedAt==S.Now() then return exitPoint~=nil end
    s.decidedAt=S.Now()
    if Items.Defensive(bot,c) or F(bot,c,true) then return true end
    if exitPoint then
        s.eTarget=nil;s.wFollow=nil
        local retreat={}
        for key,value in pairs(c) do retreat[key]=value end
        retreat.retreat=true
        if Items.Mobility(bot,retreat) or Q(bot,retreat,true) or E(bot,retreat,true)
            or W(bot,retreat) or Items.Comet(bot,retreat) then return true end
        -- 有安全撤离点才持有高优先级；用移动替换原生追击，不依赖SetTarget清空内部目标。
        local accepted,issued=Actions.Move(bot,exitPoint,80,'move',false,'kokoro')
        if issued then S.Log(bot,'order','post_slash_exit') end
        if not accepted then s.disengage=nil;s.postSlash=nil end
        return accepted
    end
    if Items.Progression(bot,c) then return true end
    if c.serious or c.retreat and c.pressured then
        s.eTarget=nil
        s.wFollow=nil
        if Items.Mobility(bot,c) or Q(bot,c,true) or E(bot,c,true) or R(bot,c,true) or W(bot,c) then return true end
        return Items.Comet(bot,c)
    end
    if EFollow(bot,c) or E(bot,c,true) or Q(bot,c,false,true) then return true end
    if FollowW(bot,c) then return true end
    if R(bot,c,false) then return true end
    -- Q接怒W后优先R斩杀/爆发，再由E续攻；不为常规起手先把目标踢远。
    if c.damage and (Q(bot,c,false,false) or W(bot,c) or E(bot,c,false)) then return true end
    if c.keepJoy and W(bot,c) then return true end
    if Items.Comet(bot,c) or F(bot,c,false) then return true end
    if Items.Mobility(bot,c) or Q(bot,c,false,false) then return true end
    if W(bot,c) or D(bot,c) or Items.Combat(bot,c) or E(bot,c,false) then return true end
    return Items.Recovery(bot,c)
end
return K
