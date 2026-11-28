-- A：W命中确认后倒杆；R地点/引导两段分开，Ex完整结束才向后逃生。
local H={allowRoot=false}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
function H.Lifecycle(c)
    local r=C.Ability(c,'ability_thdots_sumireko04')
    if r and r:IsChanneling() then
        local p=c.s.rPoint
        if not p or C.Count(c.enemies,p,r:GetAOERadius()+100)==0
        or C.HP(c.bot)<0.35 or C.Attackers(c,c.bot)>0 then C.Stop(c) end
    end
    -- Ex不中途清队列；中断会改为朝前位移，与完整引导的撤退方向相反。
end
function H.Emergency(c)
    local ex=C.Ability(c,'ability_thdots_sumirekoEx')
    if not (c.retreat or C.HP(c.bot)<0.35) or not C.Pressured(c,c.bot) or not C.Ready(c,ex) then return false end
    local facing=math.rad(c.bot:GetFacing());local back=Vector(-math.cos(facing),-math.sin(facing),0)
    -- Bot API没有2019版GetCastRangeBonus条目；在基础落点外再核对一段退路覆盖常规加距装备。
    for _,distance in ipairs({275,400,550,700}) do
        if not C.Safe(c,c.bot:GetLocation()+back*distance,false) then return false end
    end
    if C.Cast(c,ex,'none') then c.s.pole=nil;return true end
    return false
end
function H.Interrupt(c) return C.Interrupt(c,C.Ability(c,'ability_thdots_sumireko02'),'entity') end
function H.Priority(c)
    local e=C.Ability(c,'ability_thdots_sumireko03')
    local pole=c.s.pole
    if C.Has(c.bot,'modifier_ability_thdots_sumireko03_release') then
        if pole and C.Enemy(pole.target) and c.now-pole.at<3.8 then
            local point=C.Predict(pole.target,0.5)
            if (point-pole.point):Length2D()<e:GetSpecialValueInt('length')+100
            and C.Cast(c,e,'location',point,99999) then
                c.s.rootAfterPole={target=pole.target,untilAt=c.now+2}
                c.s.pole=nil
                return true
            end
        end
    else
        c.s.pole=nil
        local follow=c.s.rootAfterPole
        if follow and c.now<=follow.untilAt and C.Enemy(follow.target) and follow.target==c.target
        and C.Range(c,C.Item(c,'item_tentacle'),follow.target) and not follow.target:IsMagicImmune() then
            -- 杆已经定向；留出W剩余眩晕，只在控制尾部接杵。
            if C.ControlItems(c,true) then c.s.rootAfterPole=nil;return true end
            if follow.target:IsStunned() then return true end
        else c.s.rootAfterPole=nil end
    end
    return false
end
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_sumireko01')
    local w=C.Ability(c,'ability_thdots_sumireko02')
    local e=C.Ability(c,'ability_thdots_sumireko03')
    local r=C.Ability(c,'ability_thdots_sumireko04')
    local t=c.target
    if C.Offensive(c,w,'entity') then return true end
    if C.Enemy(t) and C.Has(t,'modifier_knockback') then return false end
    if not C.Has(c.bot,'modifier_ability_thdots_sumireko03_release') and C.Enemy(t)
    and C.Has(t,'modifier_ability_thdots_sumireko02_magic_amp') and (c.engage or c.lane) then
        local p=C.Predict(t,0.6)
        if C.Cast(c,e,'location',p) then c.s.pole={point=p,target=t,at=c.now};return true end
    end
    if E.Silence(c) then return true end
    if C.Has(c.bot,'modifier_ability_thdots_sumireko04') then
        if c.s.rPoint and c.engage and C.HP(c.bot)>0.6 and C.Attackers(c,c.bot)==0
        and C.Count(c.enemies,c.s.rPoint,r:GetAOERadius()+100)>0 then
            if C.PrepareChannel(c) then return true end
            if C.Cast(c,r,'none') then return true end
        end
    elseif C.Enemy(t) and c.engage and C.Stable(t) and C.Range(c,r,t) then
        if C.PrepareChannel(c) then return true end
        local p=C.Predict(t,0.3)
        if C.Cast(c,r,'location',p) then c.s.rPoint=p;return true end
    end
    if C.Offensive(c,q,'location',nil,0.65) then return true end
    return C.Farm(c,q,'location',250)
end
return H
