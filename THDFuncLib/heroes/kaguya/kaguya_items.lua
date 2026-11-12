local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/kaguya/kaguya_common')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Rescue=require(GetScriptDirectory()..'/THDFuncLib/item_rescue')
local I={}

local function Ready(bot,name)
    local a=C.Item(bot,name)
    local retry=C.Data(bot).retry
    if C.Ready(a) and not bot:IsMuted() and (not retry or DotaTime()>=(retry[name] or -90)) then return a end
end
local function QReady(bot)
    return C.Ready(bot:GetAbilityByName(C.Q)) and not bot:IsSilenced() and not bot:HasModifier(C.ACTIVE)
end
local function Mana(bot,c,forQ)
    local a=Ready(bot,'item_yueyaomishi') or Ready(bot,'item_yatagarasu')
    if not a then return nil end
    local moon=a:GetName()=='item_yueyaomishi'
    local modifier=moon and 'modifier_item_yueyaomishi_radiate_regen_mana_aura' or 'modifier_item_yatagarasu_radiate_regen_mana'
    if bot:HasModifier(modifier) then return nil end
    local missing=bot:GetMaxMana()-bot:GetMana()
    local amount=C.Value(a,'radiate_regen_mana',250)
    local useful=missing>=math.min(amount*0.6,250) and (C.MP(bot)<(forQ and 0.78 or 0.60))
    if not forQ and not useful then
        local count=0
        for _,ally in ipairs(c.friends) do
            if C.Valid(ally) and C.Distance(bot:GetLocation(),ally:GetLocation())<=C.Value(a,'radiate_radius',600)
                and C.MP(ally)<0.35 then count=count+1 end
        end
        useful=count>=2
    end
    if useful then return {handle=a,kind='mana_stone',modifier=modifier} end
end
local function CometOff(bot,forQ)
    local a=C.Item(bot,'item_horse_king')
    if not a or not a:GetToggleState() then return nil end
    local d=C.Data(bot)
    if forQ or C.MP(bot)<0.65 or C.HP(bot)<0.45 or DotaTime()>=(d.cometUntil or -90) then
        if Ready(bot,'item_horse_king') then return {handle=a,kind='comet_off',toggle=false} end
    end
end
function I.BlocksQ(bot,target)
    local a=C.Item(bot,'item_horse_king')
    return target~=nil and QReady(bot) and a~=nil and a:GetToggleState()
end

local function JumpItem(bot)
    if bot:IsRooted() then return nil end
    local a=Ready(bot,'item_nb9ball') or Ready(bot,'item_wanmeitiaoyuezhuangzhi')
    if not a then return nil end
    -- 两件Lua物品服务端分别返回99999/0；实际落点按技能值截断，保守不预支施法距离加成。
    local range=a:GetName()=='item_nb9ball' and C.Value(a,'AbilityCastRange',999) or C.Value(a,'distance',499)
    return a,range
end
local function EnemyCount(bot,c,point)
    local count=0
    for _,enemy in ipairs(c.enemies) do
        if C.Enemy(bot,enemy) and C.Distance(point,enemy:GetLocation())<550 then count=count+1 end
    end
    return count
end
local function JumpChoice(bot,a,range,point,kind)
    return {handle=a,kind=kind,point=point,range=range,jump=true,
        modifier=a:GetName()=='item_nb9ball' and 'modifier_item_nb9ball' or nil}
end
local function Escape(bot,c)
    if not (J.IsSeriouslyRetreating(bot) or J.IsTowerEscapeActive(bot) or (C.HP(bot)<0.45 and c.pressure>0)) then return nil end
    local a,range=JumpItem(bot)
    if not a then return nil end
    local origin=bot:GetLocation()
    local heading=C.Angle(J.GetTeamFountain(),origin)
    local before=EnemyCount(bot,c,origin)
    local best,score
    for _,offset in ipairs({0,25,-25,50,-50}) do
        local point=origin+C.Direction(heading+offset)*(range-35)
        if C.LandingSafe(bot,c,point) then
            local count=EnemyCount(bot,c,point)
            local value=(before-count)*1000-C.Distance(point,J.GetTeamFountain())/100
            if count<=before and (not score or value>score) then best,score=point,value end
        end
    end
    if best then return JumpChoice(bot,a,range,best,'jump_escape') end
end
local function RescueChoice(bot,c)
    for _,name in ipairs({'item_tuzhushen','item_qijizhixing'}) do
        local a=Ready(bot,name)
        if a then
            local desire,target=Rescue.Select(bot,a,c.friends,c.enemies)
            if desire>0 and target then return {handle=a,kind='rescue',target=target,friendly=true} end
        end
    end
end
local function SafeSelfCleanse(bot,c,a)
    -- 与共享救援同一已知例外：艾莲毒在移除时引爆，Q前群体盾也不能强驱散它。
    for _,ally in ipairs(c.friends) do
        if C.Valid(ally) and C.Distance(bot:GetLocation(),ally:GetLocation())<=C.Value(a,'target_radius',400)
            and ally:HasModifier('modifier_ability_thdots_ellen04_debuff') then return false end
    end
    return true
end
local function Interrupt(bot,c)
    local a=Ready(bot,'item_yukkuri_stick')
    if not a then return nil end
    for _,enemy in ipairs(c.enemies) do
        if C.Enemy(bot,enemy) and C.Distance(bot:GetLocation(),enemy:GetLocation())<=a:GetCastRange()
            and (enemy:IsChanneling() or (J.IsSeriouslyRetreating(bot) and enemy:GetAttackTarget()==bot))
            and not enemy:IsHexed() and not enemy:IsStunned() then
            return {handle=a,kind='hex',target=enemy,modifier='modifier_item_yukkuri_stick_debuff'}
        end
    end
end
function I.Emergency(bot,c)
    local rescue=RescueChoice(bot,c)
    if rescue then return rescue end
    if C.HP(bot)<0.5 and C.MP(bot)<0.25 then
        local mana=Mana(bot,c,false)
        if mana then return mana end
    end
    local escape=Escape(bot,c)
    if escape then return escape end
    local interrupt=Interrupt(bot,c)
    if interrupt then return interrupt end
    return CometOff(bot,false)
end

local function JumpForQ(bot,c)
    if not QReady(bot) or not J.IsGoingOnSomeone(bot) or C.HP(bot)<0.65 or C.MP(bot)<0.40
        or #c.enemies>#c.friends+1 then return nil end
    local a,range=JumpItem(bot)
    if not a then return nil end
    local target=J.GetProperTarget(bot)
    if not C.Enemy(bot,target) then return nil end
    local distance=C.Distance(bot:GetLocation(),target:GetLocation())
    if distance<650 or distance>range+400 then return nil end
    local q=bot:GetAbilityByName(C.Q)
    if not C.CanPay(bot,7*C.Value(q,'health_cost',4)/100,C.Value(q,'duration',2.15),c,C.Value(q,'health_cost',4)/100) then return nil end
    local prediction=C.Forecast(bot,target,0.15)
    if not prediction then return nil end
    local direction=(bot:GetLocation()-prediction.point):Normalized()
    local point=prediction.point+direction*350
    if C.Distance(bot:GetLocation(),point)>range-25 or not C.LandingSafe(bot,c,point)
        or EnemyCount(bot,c,point)>#c.friends+1 then return nil end
    return JumpChoice(bot,a,range,point,'jump_q')
end
function I.Prepare(bot,c,target)
    local off=CometOff(bot,target~=nil and QReady(bot))
    if off then return off end
    if target and QReady(bot) then
        local mana=Mana(bot,c,true)
        if mana then return mana end
    end
    local shield=Ready(bot,'item_tuzhushen') or Ready(bot,'item_zun_glasses')
    if shield and (c.pressure>0 or (target and QReady(bot))) then
        local upgraded=shield:GetName()=='item_tuzhushen'
        local modifier=upgraded and 'modifier_item_tuzhushen_onspell_add' or 'modifier_item_zun_glasses_active'
        if not bot:HasModifier(modifier) and (not upgraded or SafeSelfCleanse(bot,c,shield)) then
            return {handle=shield,kind='shield',modifier=modifier,target=upgraded and bot or nil,friendly=upgraded}
        end
    end
    return JumpForQ(bot,c)
end
function I.Ordinary(bot,c,target)
    local mana=Mana(bot,c,false)
    if mana then return mana end
    local a=Ready(bot,'item_horse_king')
    local pursuit=target or J.GetProperTarget(bot)
    local hex=Ready(bot,'item_yukkuri_stick')
    if hex and J.IsGoingOnSomeone(bot) and C.Enemy(bot,pursuit) and not pursuit:IsStunned() and not pursuit:IsHexed()
        and not pursuit:IsRooted() and C.Distance(bot:GetLocation(),pursuit:GetLocation())<=hex:GetCastRange()
        and C.MP(bot)>0.45 and bot:GetMana()-hex:GetManaCost()>bot:GetMaxMana()*0.30 then
        return {handle=hex,kind='hex',target=pursuit,modifier='modifier_item_yukkuri_stick_debuff'}
    end
    if a and not a:GetToggleState() and not bot:HasModifier(C.ACTIVE) and not (target and QReady(bot))
        and C.MP(bot)>0.80 and C.HP(bot)>0.5
        and (J.IsSeriouslyRetreating(bot) or (J.IsGoingOnSomeone(bot) and C.Enemy(bot,pursuit)
            and C.Distance(bot:GetLocation(),pursuit:GetLocation())>650)) then
        -- 至多短开两秒，低蓝或Q准备提前关闭，不能套普通核心的20%蓝开启阈值。
        return {handle=a,kind='comet_on',toggle=true,ttl=2.0}
    end
    local boots=Ready(bot,'item_horse_blue')
    local d=C.Data(bot)
    if boots and C.MP(bot)<0.75 and #c.enemies==0 and not bot:WasRecentlyDamagedByAnyHero(3)
        and not bot:HasModifier(C.ACTIVE) and (not d.rField or DotaTime()>d.rField.untilAt)
        and not bot:HasModifier('modifier_item_horse_blue_active') then
        return {handle=boots,kind='mana',modifier='modifier_item_horse_blue_active'}
    end
end
return I
