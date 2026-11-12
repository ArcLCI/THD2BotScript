local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/kaguya/kaguya_common')
local Q=require(GetScriptDirectory()..'/THDFuncLib/heroes/kaguya/kaguya_q')
local Items=require(GetScriptDirectory()..'/THDFuncLib/heroes/kaguya/kaguya_items')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local K={IsHero=C.IsHero,IsActive=Q.IsActive,UpdateQ=Q.Update}
local TREASURES={'modifier_thdots_kaguya02_Brilliant_Dragon_Bullet',
    'modifier_thdots_kaguya02_Buddhist_Diamond','modifier_thdots_kaguya02_Salamander_Shield',
    'modifier_thdots_kaguya02_Life_Spring_Infinity'}

local function Talent(bot,name)
    local a=bot:GetAbilityByName(name)
    return a~=nil and a:GetLevel()>0
end
local function Night() local time=GetTimeOfDay();return time<0.25 or time>=0.75 end
local function Treasure(bot)
    local marker=bot:GetAbilityByName(C.TREASURE)
    local level=marker and marker:GetLevel() or 0
    if level>=1 and level<=6 then
        local current=level-1
        return current,current==5 and 4 or (current>0 and 1 or 0),'own_state_marker'
    end
    local current,count=0,0
    for index,name in ipairs(TREASURES) do
        if bot:HasModifier(name) then current,count=index,count+1 end
    end
    if count>0 then return count==4 and 5 or current,count,'visible_modifier' end
    -- 隐藏modifier读不到不等于空模式；旧运行配置缺少标记时跳过W，不能盲转阻塞Q。
    return nil,0,'unknown'
end
local function Stored(bot) return math.max(0,C.Stacks(bot,C.STORE) or 0) end
local function ClearPending(bot,d,p)
    d.pending=nil
    if bot.THD_ActionProtection and bot.THD_ActionProtection.ability==p.handle then bot.THD_ActionProtection=nil end
end

function K.Observe(bot)
    if not C.IsHero(bot) then return false end
    local d,now=C.Data(bot),DotaTime()
    local p=d.pending
    if not p then return false end
    if not bot:IsAlive() or p.handle:IsNull() then ClearPending(bot,d,p);return false end
    local live=p.handle:IsInAbilityPhase() or p.handle:IsChanneling()
    local spent=p.handle:GetCooldownTimeRemaining()>p.cooldown+0.01
    local observed=false
    local treasure,treasureSource
    if p.toggle~=nil then
        observed=p.handle:GetToggleState()==p.toggle
    elseif p.jump then
        -- 冷却变化只证明用掉物品，必须同时看到实际位移/到达；不凭订单假定Q站位已就绪。
        observed=spent and C.Distance(bot:GetLocation(),p.point)<120
            and C.Distance(bot:GetLocation(),p.origin)>100
    elseif p.treasure then
        local current,count,source=Treasure(bot)
        treasure,treasureSource=current,source
        -- 死亡会移除效果但保留游戏侧循环游标；确认实际新模式，不能假定空模式必从1开始。
        observed=treasure~=nil and treasure>0
            and (treasure==p.treasure or treasure~=p.beforeTreasure)
    elseif p.modifier then
        local target=p.target or bot
        if C.Valid(target) then
            local remaining=C.Remaining(target,p.modifier)
            observed=remaining~=nil and (not p.hadModifier or remaining>(p.remaining or 0)+0.05)
        end
    elseif p.kind=='night' then observed=Night() end
    if not live and now>=p.settleAt and (observed or (spent and not p.treasure and p.toggle==nil and not p.jump)) then
        if p.kind=='r' then
            -- 储能随回血/满血衰减而变化；该值只估计持续时间，不冒充目标命中或全程被控。
            local store=math.max(0,math.min(700,Stored(bot))-bot:GetMaxMana()*0.04*2.2)
            local ticks=math.floor((math.min(1000,300+store)-100)/35)+1
            d.rField={point=C.Copy(p.point),untilAt=now+ticks*0.1,
                controlUntil=now+(ticks-1)*0.1+C.Value(p.handle,'stun_duration',0.2)}
        elseif p.kind=='treasure' then d.wSwitchAt=now
        elseif p.kind=='comet_on' then d.cometUntil=now+(p.ttl or 2)
        elseif p.kind=='comet_off' then d.cometUntil=nil end
        local detail=p.treasure and (' mode='..tostring(treasure)..' expected='..p.treasure..' source='..treasureSource) or ''
        local evidence=p.jump and 'position_and_cooldown' or (observed and 'visible_state' or 'cooldown_only_not_hit_proof')
        C.Log(bot,'cast_observed','kind='..p.kind..detail..' evidence='..evidence)
        ClearPending(bot,d,p);return false
    end
    if not live and now>=p.untilAt then
        d.retry=d.retry or {};d.retry[p.handle:GetName()]=now+0.7
        local detail=p.treasure and (' mode='..tostring(treasure)..' source='..treasureSource..' cooldown_spent='..tostring(spent)) or ''
        C.Log(bot,'cast_unconfirmed','kind='..p.kind..detail..' reason=confirmation_deadline')
        ClearPending(bot,d,p);return false
    end
    return true
end
function K.Protected(bot) return C.IsHero(bot) and Actions.KaguyaProtected(bot) end

local function Submit(bot,choice)
    local d,a,now=C.Data(bot),choice.handle,DotaTime()
    if not C.Ready(a) or C.OtherProtection(bot) or C.Busy(bot) then return false end
    if (a:IsItem() and bot:IsMuted()) or (not a:IsItem() and bot:IsSilenced()) then return false end
    if d.retry and now<(d.retry[a:GetName()] or -90) then return false end
    if choice.target then
        local valid=choice.friendly and C.Valid(choice.target) and choice.target:GetTeam()==bot:GetTeam()
            or (not choice.friendly and C.Enemy(bot,choice.target))
        if not valid or C.Distance(bot:GetLocation(),choice.target:GetLocation())>a:GetCastRange() then return false end
    end
    if choice.point and C.Distance(bot:GetLocation(),choice.point)>(choice.range or a:GetCastRange()) then return false end
    local cp=math.max(0,a:GetCastPoint())
    local confirmation=choice.treasure and 0.8 or 0.40
    local p={handle=a,kind=choice.kind,target=choice.target,point=choice.point,modifier=choice.modifier,
        treasure=choice.treasure,toggle=choice.toggle,ttl=choice.ttl,jump=choice.jump,origin=C.Copy(bot:GetLocation()),
        cooldown=a:GetCooldownTimeRemaining(),settleAt=now+cp+0.03,untilAt=now+cp+confirmation}
    if p.treasure then p.beforeTreasure=Treasure(bot) end
    if p.modifier then
        local target=p.target or bot
        p.hadModifier=target:HasModifier(p.modifier);p.remaining=C.Remaining(target,p.modifier)
    end
    d.pending=p
    Actions.Protect(bot,a,cp+confirmation)
    bot.THD_CounterplayTailBlockAt=now
    if choice.target then bot:Action_UseAbilityOnEntity(a,choice.target)
    elseif choice.point then bot:Action_UseAbilityOnLocation(a,choice.point)
    else bot:Action_UseAbility(a) end
    Actions.NoteIssued(bot,'kaguya_'..choice.kind,choice.target,choice.point)
    if a:IsItem() then C.Log(bot,'item_start','kind='..choice.kind..' item='..a:GetName()..' evidence=order_only') end
    return true
end

local function ChooseTarget(bot,c)
    local preferred=J.GetProperTarget(bot)
    local radius=C.Value(bot:GetAbilityByName(C.Q),'damage_radius',250)
    local best,score
    for _,u in ipairs(c.enemies) do
        if C.Enemy(bot,u) then
            local distance=C.Distance(bot:GetLocation(),u:GetLocation())
            if distance>=350-radius+25 and distance<=350+radius-20 then
                -- 主目标优先，再考虑受控与较易维持环带的目标，不在七波中途追求多人总命中。
                local value=(u==preferred and 4 or 0)+((u:IsStunned() or u:IsRooted() or u:IsHexed()) and 2 or 0)
                    -math.abs(distance-350)/200
                if not score or value>score then best,score=u,value end
            end
        end
    end
    return best
end
local function RawQ(bot,a)
    local bonus=bot:GetAbilityByName('special_bonus_unique_kaguya_2')
    local talent=bonus and bonus:GetLevel()>0 and C.Value(bonus,'value',0) or 0
    return 7*(a:GetAbilityDamage()+talent)+21*C.Value(a,'ex_damage',30)
end
local function RChoice(bot,c,target,harass)
    local a=bot:GetAbilityByName(C.R)
    if not C.Ready(a) or bot:IsSilenced() then return nil end
    local remaining=C.Remaining(bot,C.ACTIVE) or 0
    -- 放弃转向并不会取消已启动Q；再放R时仍预留那次Q的剩余自伤。
    local q=bot:GetAbilityByName(C.Q)
    local outstanding=math.ceil(remaining/C.Value(q,'damage_interval',0.3))*C.Value(q,'health_cost',4)/100
    if not C.CanPay(bot,0.08+outstanding,math.max(0.6,remaining),c,0.08) then return nil end
    local best,point,count=nil,nil,0
    for _,u in ipairs(c.enemies) do
        if C.Enemy(bot,u) then
            local prediction=C.Forecast(bot,u,a:GetCastPoint()+0.10)
            local p=prediction and prediction.point
            if p and C.Distance(bot:GetLocation(),p)<=a:GetCastRange() then
                local nearby=0
                for _,other in ipairs(c.enemies) do
                    if C.Enemy(bot,other) and C.Distance(p,other:GetLocation())<=230 then nearby=nearby+1 end
                end
                if nearby>count or (nearby==count and u==target) then best,point,count=u,p,nearby end
            end
        end
    end
    local emergency=c.pressure>0 and (C.HP(bot)<0.48 or J.IsRetreating(bot))
    local durableTarget=not harass and best~=nil and best==target and q and q:GetLevel()>0
        and best:GetHealth()>best:GetActualIncomingDamage(RawQ(bot,q),DAMAGE_TYPE_MAGICAL)*0.65
    if not best or (count<2 and not emergency and not (durableTarget and Stored(bot)>=400)) then return nil end
    return {handle=a,kind='r',point=point}
end
local function SetupChoice(bot,c,target)
    local harass=target~=nil and bot:GetActiveMode()==BOT_MODE_LANING
    local prepare=Items.Prepare(bot,c,target)
    if prepare then return prepare end
    local r=RChoice(bot,c,target,harass)
    if r then return r end
    local hex=C.Item(bot,'item_yukkuri_stick')
    if not harass and target and C.Enemy(bot,target) and C.Ready(hex) and not bot:IsMuted()
        and C.Distance(bot:GetLocation(),target:GetLocation())<=math.min(530,hex:GetCastRange())
        and not target:IsStunned() and not target:IsHexed() and not target:IsRooted()
        and C.Ready(bot:GetAbilityByName(C.Q)) then
        return {handle=hex,kind='hex',target=target,modifier='modifier_item_yukkuri_stick_debuff'}
    end
    local e=bot:GetAbilityByName(C.E)
    if not harass and C.Ready(e) and not bot:IsSilenced() and not Night()
        and not Talent(bot,'special_bonus_unique_kaguya_5') and C.MP(bot)<0.60
        and c.pressure==0 and (not target or C.HP(bot)>0.60) then return {handle=e,kind='night'} end
    -- W初始化也走维护分支；已有安全Q消耗窗口不等待切宝具、开夜或单体控制铺垫。
    return nil
end

function K.GetDesire(bot)
    if not C.IsHero(bot) then return 0 end
    if not bot:IsAlive() then Q.Release(bot,'dead');K.Observe(bot);return 0 end
    if K.Observe(bot) then return BOT_MODE_DESIRE_ABSOLUTE+0.01 end
    if Q.IsActive(bot) then return Q.Desire(bot) end
    local d,a,now=C.Data(bot),bot:GetAbilityByName(C.Q),DotaTime()
    if now<d.retryAt or bot:HasModifier(C.ACTIVE) or not C.Ready(a) or bot:IsSilenced()
        or C.OtherProtection(bot) or C.Busy(bot) or C.Disabled(bot) then return 0 end
    local c=C.Context(bot)
    if not C.Safe(bot,c,bot:GetLocation()) then return 0 end
    local mode=bot:GetActiveMode()
    -- 对线主动从可见英雄与安全点位中选窗口，不要求先有普攻目标或等敌人自己进入环带。
    local lanePlan=mode==BOT_MODE_LANING and Q.PlanHarass(bot,c,J.GetProperTarget(bot)) or nil
    local target=lanePlan and lanePlan.target or ChooseTarget(bot,c)
    if Items.BlocksQ(bot,target) then return 0 end
    if SetupChoice(bot,c,target) then return 0 end
    local farm=false
    local pushing=mode==BOT_MODE_PUSH_TOWER_TOP or mode==BOT_MODE_PUSH_TOWER_MID or mode==BOT_MODE_PUSH_TOWER_BOT
    -- 主动以小兵起手只服务明确推线；对线/打钱均把Q留给英雄，余下自动波次仍可死亡转火。
    if not target and #c.enemies==0 and pushing
        and #c.creeps>=3 and C.HP(bot)>=0.75 and C.MP(bot)>=0.65 then
        for _,u in ipairs(c.creeps) do
            local distance=C.Distance(bot:GetLocation(),u:GetLocation())
            if C.Enemy(bot,u) and distance>=200 and distance<=450 then target,farm=u,true;break end
        end
    end
    if not target or not C.CanPay(bot,7*C.Value(a,'health_cost',4)/100,C.Value(a,'duration',2.15),c,
        C.Value(a,'health_cost',4)/100) then return 0 end
    if not farm then
        local fighting=J.IsGoingOnSomeone(bot) or mode==BOT_MODE_LANING
            or mode==BOT_MODE_EVASIVE_MANEUVERS or bot:WasRecentlyDamagedByHero(target,2)
        if not fighting then return 0 end
    end
    Q.Create(bot,target,farm,not farm and mode==BOT_MODE_LANING and 'lane_harass' or (farm and 'push_clear' or 'combat'),lanePlan)
    return 0.99
end
function K.Think(bot)
    if K.Observe(bot) then return end
    Q.Think(bot)
end
function K.OnEnd(bot)
    if Q.OnEnd(bot) then return true end
    return C.IsHero(bot) and C.Data(bot).pending~=nil
end

local function TreasureChoice(bot,c)
    local w=bot:GetAbilityByName(C.W)
    if not C.Ready(w) or bot:IsSilenced() then return nil end
    local d,now=C.Data(bot),DotaTime()
    local current,count=Treasure(bot)
    if current==nil then return nil end
    if Talent(bot,'special_bonus_unique_kaguya_4') then
        if count<4 then return {handle=w,kind='treasure',treasure=5} end
        return nil
    end
    local battle=false
    for _,u in ipairs(c.enemies) do
        if C.Enemy(bot,u) and C.Distance(bot:GetLocation(),u:GetLocation())<850 then battle=true;break end
    end
    if not battle then
        for _,u in ipairs(c.creeps) do
            if C.Enemy(bot,u) and C.Distance(bot:GetLocation(),u:GetLocation())<650 then battle=true;break end
        end
    end
    if battle then d.wCombatUntil=now+6 end
    if c.physicalPressure then d.wPhysicalUntil=now+3 end
    local physical=now<(d.wPhysicalUntil or -90)
    local urgent=physical and (C.HP(bot)<0.65 or c.physicalDPS>100)
    -- 到达目标后保持；健康时清线空档不切恢复，避免每波兵都绕一整圈。
    if d.wGoal and current==d.wGoal then
        C.Log(bot,'w_settled','mode='..current..' reason='..(d.wReason or 'unknown'))
        d.wGoal=nil;d.wHoldUntil=now+8;d.wCandidate=nil
    end
    if d.wGoal and now>(d.wGoalUntil or -90) then d.wGoal=nil end
    local desired,reason=current,'keep'
    if physical then desired,reason=2,'physical_pressure'
    elseif battle or now<(d.wCombatUntil or -90) then desired,reason=3,'combat_memory'
    elseif C.HP(bot)<(current==4 and 0.90 or 0.72) and not bot:WasRecentlyDamagedByAnyHero(3) then
        desired,reason=4,'recover_missing_health'
    elseif Night() and J.IsGoingOnSomeone(bot) and C.HP(bot)>0.85 then desired,reason=1,'night_scout'
    elseif current==0 then desired,reason=3,'initial_combat_treasure' end
    if urgent and d.wGoal~=2 then d.wGoal=nil end
    if not d.wGoal then
        if current==desired then d.wCandidate=nil;return nil end
        if not urgent and current~=0 and now<(d.wHoldUntil or -90) then return nil end
        if d.wCandidate~=desired then d.wCandidate,d.wCandidateAt=desired,now end
        if current~=0 and now-(d.wCandidateAt or now)<(urgent and 0.20 or 1.0) then return nil end
        d.wGoal,d.wGoalUntil,d.wReason=desired,now+2.5,reason
        C.Log(bot,'w_plan','from='..current..' goal='..desired..' reason='..reason)
    end
    -- 一个有界循环完成既定目标；中间态不重选，紧急物理压力才可改为护甲。
    return {handle=w,kind='treasure',treasure=current%4+1}
end
function K.Ordinary(bot)
    if not C.IsHero(bot) or not bot:IsAlive() then return false end
    if K.Observe(bot) or Q.IsActive(bot) then return true end
    if C.OtherProtection(bot) or C.Busy(bot) or C.Disabled(bot) then return false end
    local d,now=C.Data(bot),DotaTime()
    if now<d.nextOrdinary then return false end
    d.nextOrdinary=now+0.20
    local c=C.Context(bot)
    local target=ChooseTarget(bot,c)
    local emergency=Items.Emergency(bot,c)
    if emergency and Submit(bot,emergency) then return true end
    local choice=SetupChoice(bot,c,target)
    if choice and Submit(bot,choice) then return true end
    choice=Items.Ordinary(bot,c,target)
    if choice and Submit(bot,choice) then return true end
    choice=TreasureChoice(bot,c)
    if choice and Submit(bot,choice) then return true end
    return false
end
return K
