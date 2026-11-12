local C = require(GetScriptDirectory()..'/THDFuncLib/heroes/lilywhite/lily_combat')
local Motion = require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local S = {}

-- 先用目标形态的实际费用挑动作，再发切换。不能拿当前形态的零蓝耗判断另一面。
local function CanPlan(c, a, black)
    if not a or a:GetLevel()==0 or a:IsHidden() or not a:IsCooldownReady() then return false end
    if black==c.black then
        if not a:IsActivated() or not a:IsFullyCastable() then return false end
    elseif not c.ex or not c.ex:IsActivated() or not c.ex:IsFullyCastable() then
        return false
    end
    local cost = a:GetSpecialValueFloat('spell_cost')
    if not black then return c.bot:GetMana() >= cost end
    if c.serious then return false end
    -- 黑Q直接扣血，W/E/R走纯粹自伤；尚未造成的伤害吸血不预支。
    if a~=c.q then cost=math.max(cost,c.bot:GetActualIncomingDamage(cost*(1+c.bot:GetSpellAmp()),DAMAGE_TYPE_PURE)) end
    return c.bot:GetHealth()-cost-c.fight[c.bot].incoming >= c.bot:GetMaxHealth()*0.30
end

local function LeavesManaForR(c, a)
    if not c.r or c.r:GetLevel()==0 then return true end
    -- +20/秒为最高难度基准。实测总回蓝已包含难度增益，不能再相加。
    local regen = c.bot:GetManaRegen() or 20
    local mana = c.bot:GetMana()-a:GetSpecialValueFloat('spell_cost')
    return mana + math.max(0,regen)*math.min(6,c.r:GetCooldownTimeRemaining()+1)
        >= c.r:GetSpecialValueFloat('spell_cost')
end

local function Offer(c, a, black, score, target, point, urgent)
    if c.damage then
        -- 一旦有可执行的急救，只在实际覆盖急救目标的白色技能之间比较。
        if urgent and not c.hasWhiteRescue then
            c.hasWhiteRescue,c.best=true,nil
        elseif c.hasWhiteRescue and not urgent then
            return
        end
    end
    if black~=c.black then score=score-14 end
    if black==c.damage then score=score+9 end
    if not c.best or score>c.best.score then
        c.best={ability=a,black=black,score=score,target=target,point=point}
    end
end

-- 输出位按预计承伤后的血线判断是否值得保人；原有急救条件始终优先。
local function NeedsWhite(c,u)
    local f=c.fight[u]
    return f.urgent or u:GetHealth()-f.incoming <= 0.75*u:GetMaxHealth()
end

local function Word(c, black)
    local a=c.q
    local pulse=a:GetSpecialValueFloat('healanddamage')
        + c.bot:GetAttributeValue(ATTRIBUTE_INTELLECT)*a:GetSpecialValueFloat('statscale')
    local duration=a:GetSpecialValueFloat('duration')
    if not black then
        local talent=c.bot:GetAbilityByName('special_bonus_unique_lily_1')
        if talent and talent:GetLevel()>0 then pulse=pulse*(1+talent:GetSpecialValueFloat('value')/100) end
    end
    for _,u in ipairs(black and c.enemies or c.allies) do
        if GetUnitToUnitDistance(c.bot,u)<=a:GetCastRange() and not u:HasModifier('modifier_fountain_aura_buff') then
            if black then
                if not u:IsMagicImmune() and not u:HasModifier('modifier_lily01debuff') then
                    local damage=u:GetActualIncomingDamage(pulse*(1+c.bot:GetSpellAmp()),DAMAGE_TYPE_MAGICAL)
                    local kill=u:GetHealth()<=damage*math.min(duration,3)
                    if c.damage or kill or c.focus[u] then
                        Offer(c,a,true,60+(kill and 34 or 0)+math.min(c.focus[u] or 0,2)*7+(1-C.HP(u))*12,u)
                    end
                end
            else
                local f=c.fight[u]
                local amount=math.min(pulse*duration,u:GetMaxHealth()-u:GetHealth())
                if amount>=pulse and not u:HasModifier('modifier_lily01buff')
                    and (not c.damage or not c.black or NeedsWhite(c,u))
                    and (f.urgent or f.pressured or LeavesManaForR(c,a) or f.nearest>1400) then
                    Offer(c,a,false,52+math.min(38,amount*0.08)+(f.pressured and 16 or 0)+(f.urgent and 32 or 0),u,nil,f.urgent)
                end
            end
        end
    end
end

local function CreepPriority(unit)
    local name=unit:GetUnitName()
    if name:find('siege',1,true) or name:find('flagbearer',1,true) then return 2 end
    return name:find('ranged',1,true) and 1 or 0
end

local function Wave(c, black)
    local a,bot=c.w,c.bot
    local range,radius=a:GetCastRange(),a:GetSpecialValueFloat('radius')
    if not black and c.damage and c.black and c.fight[bot].nearest<=range+radius then return end
    local friends=bot:GetNearbyLaneCreeps(math.min(1599,range+radius),false)
    if not black and not LeavesManaForR(c,a) and c.fight[bot].nearest<1400 then return end
    local units=black and bot:GetNearbyLaneCreeps(math.min(1599,range),true) or friends
    local function ConsiderCarrier(u, ownSacrifice)
        if not C.Visible(u) or u:IsInvulnerable() or u:IsMagicImmune() or GetUnitToUnitDistance(bot,u)>range then return end
        local priority=CreepPriority(u)
        if black then
            local pressure=0
            for _,enemy in ipairs(c.enemies) do
                local victim=C.Attacking(enemy)
                if victim and victim:IsHero() and not enemy:HasModifier('modifier_lily02debuff_penalty')
                    and GetUnitToUnitDistance(u,enemy)<=radius then
                    pressure=math.max(pressure,enemy:GetAttackDamage()/math.max(0.35,enemy:GetSecondsPerAttack()))
                end
            end
            if pressure>0 then
                Offer(c,a,true,83+math.min(28,pressure/7)-(ownSacrifice and 14 or 0),u)
            elseif not ownSacrifice and (c.damage or (c.black and priority==2 and c.fight[bot].nearest<850)) then
                Offer(c,a,true,18+10*priority+5*C.HP(u),u)
            end
        else
            local attackingHeroes,attackingCreeps=0,0
            for _,ally in ipairs(c.allies) do
                local target=c.fight[ally].attacking
                if target and (target:IsHero() or target:IsBuilding()) and GetUnitToUnitDistance(u,ally)<=radius then
                    attackingHeroes=attackingHeroes+1
                end
            end
            for _,creep in ipairs(friends) do
                if C.Visible(creep) and GetUnitToUnitDistance(u,creep)<=radius and C.Attacking(creep) then
                    attackingCreeps=attackingCreeps+1
                end
            end
            local useful=attackingHeroes>0 or (priority==2 and (C.HP(u)<0.6 or attackingCreeps>=3))
            if useful and not u:HasModifier('modifier_lily02buff') then
                Offer(c,a,false,32+8*math.min(3,attackingHeroes)+math.min(5,attackingCreeps)+priority*3+(1-C.HP(u))*6,u)
            end
        end
    end
    for _,u in ipairs(units) do ConsiderCarrier(u,false) end
    if black then
        -- 只有减攻确实能保护友方英雄时才考虑牺牲普通己兵。
        for _,u in ipairs(friends) do
            if C.Visible(u) and CreepPriority(u)==0 then ConsiderCarrier(u,true) end
        end
    end
end

-- 只在输出位可付血的黑阵评估中读取；E/R 同轮共用可见敌人的交战和运动样本。
local function DamageFieldTarget(c,u)
    c.fieldTargets=c.fieldTargets or {}
    if c.fieldTargets[u] then return c.fieldTargets[u] end
    local focus=c.focus[u] or 0
    local victim=C.Attacking(u)
    local attackingHero=victim and victim:IsHero()
    local slowed=u:HasModifier('modifier_item_jiao_shou_play_debuff')
        or u:HasModifier('modifier_item_zaiezhizhurenxing_play_debuff')
    local engaged=slowed or focus>0 or attackingHero
    local nearby=false
    for _,ally in ipairs(c.allies) do
        if GetUnitToUnitDistance(ally,u)<=1100 then
            nearby=true
            local f=c.fight[ally]
            if engaged or f.fighting or f.pressured or ally:WasRecentlyDamagedByHero(u,1.5) then
                engaged=true
                break
            end
        end
    end
    local held=slowed or C.Held(u)
    local pred=nearby and Motion.Predict(c.bot,u,0.45)
    local origin=u:GetLocation()
    local fact={nearby=nearby, engaged=engaged, focus=focus, held=held,
        trading=focus>0 and attackingHero, siege=victim and victim:IsBuilding(),
        point=pred and pred.point or origin}
    -- 驻留只用连续可见运动段；冷样本、重新出现或跳变不能证明敌人会停在阵里。
    if pred and pred.velocity and (pred.historySpan or 0)>=0.25 then
        fact.later=origin+pred.velocity*1.5
    end
    c.fieldTargets[u]=fact
    return fact
end

local function FieldValue(c,u,black,ultimate)
    if u:HasModifier('modifier_fountain_aura_buff') then return 0 end
    if black then
        if u:IsMagicImmune() then return 0 end
        if c.damage then
            local f=DamageFieldTarget(c,u)
            if not f.nearby then return 0 end
            if (f.held or f.siege or f.trading) and (not ultimate or f.engaged) then
                return (ultimate and 98 or 96)+math.min(f.focus,2)*3
            end
            -- 先保留几何候选；单个路过者的基础分不足以发单。
            return 24
        end
        local allies=c.focus[u] or 0
        local target=C.Attacking(u)
        local stationary=C.Held(u) or u:HasModifier('modifier_item_jiao_shou_play_debuff')
            or u:HasModifier('modifier_item_zaiezhizhurenxing_play_debuff') or target and target:IsBuilding()
        if ultimate then
            -- 黑R只支援正在进行的交战。即使只有一个敌人，队友集火也能兑现增伤。
            if allies==0 then return 0 end
            if allies==1 and not stationary and not (target and target:IsHero()) then return 0 end
            return 68+math.min(3,allies)*12+(stationary and 12 or 0)
        end
        if stationary or (allies>0 and target and target:IsHero()) then return 72+math.min(3,allies)*7 end
    else
        local f=c.fight[u]
        if c.damage and not NeedsWhite(c,u) then return 0 end
        if ultimate then
            if f.urgent then return 160 end
            if f.pressured and (f.fighting or f.retreat or C.HP(u)<0.70) then return 49 end
            if f.fighting and f.nearest<=850 then return 30 end
        elseif f.pressured or f.fighting or (f.attacking and f.attacking:IsBuilding() and C.HP(u)<0.75) then
            return (f.urgent and 105 or 55)+(1-C.HP(u))*25
        end
    end
    return 0
end

local function Field(c, black, ultimate)
    local a=ultimate and c.r or c.e
    local radius,range=a:GetAOERadius(),a:GetCastRange()
    if radius<=0 then radius=a:GetSpecialValueFloat('radius') end
    local records={}
    for _,unit in ipairs(black and c.enemies or c.allies) do
        if GetUnitToUnitDistance(c.bot,unit)<=range+radius then
            local value=FieldValue(c,unit,black,ultimate)
            if value>0 then
                local lead=0.45
                if not black and c.fight[unit].retreat then lead=1.0 end
                local fact=black and c.damage and c.fieldTargets[unit]
                local point=fact and fact.point or unit:GetExtrapolatedLocation(lead) or unit:GetLocation()
                records[#records+1]={unit=unit,point=point,value=value,fact=fact}
            end
        end
    end
    -- 单人也可成场；同一落点只累计真正参战、且在预计落点范围内的单位。
    for _,rec in ipairs(records) do
        local origin,point=c.bot:GetLocation(),rec.point
        local delta=point-origin
        if delta:Length2D()>range then point=origin+delta:Normalized()*range end
        local best,sum,count=0,0,0
        local urgent,engaged=false,false
        for _,other in ipairs(records) do
            if (other.point-point):Length2D()<=radius and GetUnitToLocationDistance(other.unit,point)<=radius then
                local value=other.value
                count=count+1
                if other.fact then
                    local f=other.fact
                    engaged=engaged or f.engaged
                    if f.engaged and f.later and (f.later-point):Length2D()<=radius*0.8 then
                        value=math.max(value,ultimate and 97 or 94)
                    end
                elseif c.damage and not black and c.fight[other.unit].urgent then
                    urgent=true
                end
                best=math.max(best,value)
                sum=sum+value
            end
        end
        -- 人数加分设上限，常规进攻法阵不能挤掉紧急救援。
        local score=best+math.min(28,0.65*(sum-best))
        -- 按同一个实际落点计数，不要求每个敌人都在被队友普攻。全图R还要有交战或三人聚集接敌。
        if c.damage and black and count>=2 and (not ultimate or engaged or count>=3) then
            score=math.max(score,(ultimate and 98 or 92)+math.min(count,4)*4)
        end
        local minimum=ultimate and (black and 90 or 75) or 50
        if score>=minimum then Offer(c,a,black,score,nil,point,urgent) end
    end
end

function S.Choose(c)
    if c.bot:IsSilenced() then return nil end
    for _,black in ipairs({false,true}) do
        -- 白色候选先评估。确有能兑现的紧急救援时，任何黑阵人数加分都不能抢走它。
        if black and c.hasWhiteRescue then break end
        if CanPlan(c,c.r,black) then Field(c,black,true) end
        if CanPlan(c,c.e,black) then Field(c,black,false) end
        if CanPlan(c,c.q,black) then Word(c,black) end
        if CanPlan(c,c.w,black) then Wave(c,black) end
    end
    return c.best
end

return S
