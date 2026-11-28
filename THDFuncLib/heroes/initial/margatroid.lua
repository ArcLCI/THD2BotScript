-- A：读取自身公开库存，布置小人偶后再R，不读游戏侧私有库存表。
local H={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
function H.MinionThink(unit)
    local bot=GetBot()
    if not C.Valid(unit) or unit:GetUnitName()~='ability_margatroid03_doll'
    or unit:GetPlayerID()~=bot:GetPlayerID() or not unit:IsMinion() then return false end
    local now=DotaTime()
    unit.THD_InitialDollBorn=unit.THD_InitialDollBorn or now
    -- E本身的冲刺与到达自动施法先完成，再补已解锁技能，避免覆盖游戏侧移动。
    if now-unit.THD_InitialDollBorn<0.8 or now<(unit.THD_InitialDollUntil or -90)
    or unit:IsUsingAbility() or unit:IsChanneling() then return true end
    if unit:IsStunned() or unit:IsHexed() or unit:IsSilenced() then return false end
    local t=bot:GetTarget();if not C.Enemy(t) then t=bot:GetAttackTarget() end
    if not C.Enemy(t) or t:IsMagicImmune() then return false end
    local distance=GetUnitToUnitDistance(unit,t)
    for _,choice in ipairs({{'ability_thdots_Margatroid32','entity'},
        {'ability_thdots_Margatroid33','location'},{'ability_thdots_Margatroid34','none'}}) do
        local a=unit:GetAbilityByName(choice[1]);local kind=choice[2]
        if a and a:IsActivated() and not a:IsHidden() and a:GetLevel()>0 and a:IsFullyCastable()
        and (kind~='none' and distance<=a:GetCastRange() or kind=='none' and distance<250 and C.HP(unit)<0.3) then
            if kind=='entity' then unit:Action_UseAbilityOnEntity(a,t)
            elseif kind=='location' then unit:Action_UseAbilityOnLocation(a,C.Predict(t,0.3))
            else unit:Action_UseAbility(a) end
            unit.THD_InitialDollUntil=now+a:GetCastPoint()+0.25;return true
        end
    end
    return false
end
local function Dolls(c)
    if not c.s.dollAt or c.now-c.s.dollAt>0.5 then
        c.s.dolls={}
        c.s.movingDolls={}
        for _,u in ipairs(GetUnitList(UNIT_LIST_ALLIES)) do
            local name=C.Valid(u) and u:GetUnitName()
            if (name=='ability_margatroidex_doll' or name=='ability_margatroid03_doll')
            and u:GetPlayerID()==c.bot:GetPlayerID() and C.Distance(c.bot,u)<1600 then
                local group=name=='ability_margatroid03_doll' and c.s.movingDolls or c.s.dolls
                group[#group+1]=u
            end
        end
        c.s.dollAt=c.now
    end
    return c.s.dolls
end
function H.Interrupt(c)
    if C.Stack(c.bot,'modifier_thdots_margatroidex_doll_count')<=0 then return false end
    return C.Interrupt(c,C.Ability(c,'ability_thdots_Margatroid01'),'location',700,0.3)
end
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_Margatroid01')
    local w=C.Ability(c,'ability_thdots_Margatroid02')
    local e=C.Ability(c,'ability_thdots_Margatroid03')
    local r=C.Ability(c,'ability_thdots_Margatroid04')
    local ex=C.Ability(c,'ability_thdots_MargatroidEx')
    local stock=C.Stack(c.bot,'modifier_thdots_margatroidex_doll_count')
    local dolls=Dolls(c);local t=c.target
    -- 只有E的大人偶能随队转移；Ex的小人偶只参与原来的阵地判断。
    if E.Flute(c,c.s.movingDolls) then return true end
    if c.engage and C.Enemy(t) then
        if #dolls>=3 and C.Count(dolls,t:GetLocation(),900)>=3 and C.Stable(t)
        and C.Cast(c,r,'location',C.Predict(t,0.5)) then return true end
        if stock>1 and C.Stable(t) and C.Offensive(c,w,'location',nil,0.4) then return true end
        if stock>1 and C.Offensive(c,q,'location',nil,0.4) then return true end
        if C.Distance(c.bot,t)<800 and C.Safe(c,c.bot:GetLocation(),true)
        and C.Cast(c,e,'location',t:GetLocation(),800) then return true end
    end
    if c.retreat and stock>0 and C.Offensive(c,q,'location',nil,0.3) then return true end
    if stock>1 and C.Farm(c,w,'location',250) then return true end
    if #c.enemies==0 and #dolls>0 and stock<2 and c.now-(c.s.recallAt or -90)>3 then
        if C.Cast(c,ex,'none') then c.s.recallAt=c.now;return true end
    end
    return false
end
return H
