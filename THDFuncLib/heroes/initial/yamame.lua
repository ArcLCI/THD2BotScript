-- A：感染确认后毒爆，局部织网；拉索只走可见、无阻挡的单位路径。
local H={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local function Hook(c,u)
    local r=C.Ability(c,'ability_thdots_yamame04')
    if not C.Ready(c,r) or c.bot:IsRooted() or not C.Valid(u) then return false end
    local p=C.Predict(u,0.3)
    if C.Distance(c.bot,u)<350 or not C.Range(c,r,u) or not C.Safe(c,p,u:GetTeam()~=c.bot:GetTeam())
    or not C.ClearLine(c,u,p,r:GetSpecialValueInt('latch_radius'),false) then return false end
    if r:GetAutoCastState() then r:ToggleAutoCast() end -- 首版关闭钩树，避免途中树木改变第一碰撞点。
    return C.Cast(c,r,'entity',u)
end
function H.Emergency(c)
    if not c.retreat then return false end
    for _,u in ipairs(c.allies) do if u~=c.bot and Hook(c,u) then return true end end
    return false
end
function H.Think(c)
    local q=C.Ability(c,'broodmother_spin_web')
    local w=C.Ability(c,'ability_thdots_yamame02')
    local e=C.Ability(c,'ability_thdots_yamame03')
    local t=c.target
    if C.Enemy(t) and (c.engage or c.retreat or c.lane) then
        if not C.Has(t,'modifier_ability_thdots_yamame03_debuff') and C.Offensive(c,e,'entity') then return true end
        if C.Distance(c.bot,t)<=w:GetSpecialValueInt('radius')
        and (C.Has(t,'modifier_ability_thdots_yamame03_debuff') or C.Has(t,'modifier_ability_thdots_yamameEx_debuff'))
        and C.Cast(c,w,'none') then return true end
        if c.engage and C.Followup(c,t) and C.HP(c.bot)>0.6 and Hook(c,t) then return true end
    end
    if C.Ready(c,q) and (c.engage or c.retreat) and not C.Has(c.bot,'modifier_broodmother_spin_web') then
        local p=c.bot:GetLocation()
        if not c.s.webPoint or (p-c.s.webPoint):Length2D()>900 or c.now-(c.s.webAt or 0)>90 then
            if C.Cast(c,q,'location',p) then c.s.webPoint=p;c.s.webAt=c.now;return true end
        end
    end
    return false
end
return H
