-- A：孤独只读自身modifier；强化先留给保命E，不为孤独主动脱队。
local H={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
local function HealOrGuard(c)
    local e=C.Ability(c,'ability_thdots_kagerou03')
    if not C.Ready(c,e) then return false end
    local ex=C.Ability(c,'ability_thdots_kagerouEx')
    if C.HP(c.bot)<0.65 and C.Has(c.bot,'modifier_kagerou_lonely')
    and not C.Has(c.bot,'modifier_kagerou_lonely2') and C.Cast(c,ex,'none') then return true end
    return C.Cast(c,e,'none')
end
function H.Emergency(c)
    if C.Pressured(c,c.bot) and C.HP(c.bot)<0.55 and HealOrGuard(c) then return true end
    local q=C.Ability(c,'ability_thdots_kagerou01')
    if c.retreat and not c.bot:IsRooted() and C.Ready(c,q) then
        local p=C.Escape(c,400);if p then return C.Cast(c,q,'location',p,400) end
    end
    return false
end
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_kagerou01')
    local w=C.Ability(c,'ability_thdots_kagerou02')
    local r=C.Ability(c,'ability_thdots_kagerou06')
    local t=c.target;local empowered=C.Has(c.bot,'modifier_kagerou_lonely2')
    if E.GreenBroom(c,c.bot:GetAttackRange()) then return true end
    if c.engage and C.Enemy(t) and C.Distance(c.bot,t)<400 and HealOrGuard(c) then return true end
    local length=empowered and 1200 or 800
    if C.Offensive(c,w,'location',length,0.35) then return true end
    if c.engage and C.Enemy(t) and not c.bot:IsRooted() then
        local point=C.Predict(t,0.25);local distance=GetUnitToLocationDistance(c.bot,point)
        if distance>200 and distance<=400 and C.Safe(c,point,true) and C.Cast(c,q,'location',point,400) then return true end
        local reach=empowered and 1000 or 500
        -- 冲锋即使落空仍走完整长度，检查穿过目标后的终点。
        local endPoint=c.bot:GetLocation()+(point-c.bot:GetLocation()):Normalized()*reach
        if distance>200 and distance<=reach and C.Stable(t) and C.Safe(c,endPoint,true)
        and C.ClearLine(c,t,point,150,true) then return C.Cast(c,r,'location',point,reach) end
    end
    return C.Farm(c,w,'location',160,800)
end
return H
