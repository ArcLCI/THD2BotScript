-- A：钩线/漩涡建立接触再开菠菜；船运按设计保持研究，不盲目生成船。
local H={allowRoot=false}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
function H.Emergency(c)
    local q=C.Ability(c,'ability_thdots_minamitsu01')
    if not C.Ready(c,q) or not C.Safe(c,c.bot:GetLocation(),true) then return false end
    for _,ally in ipairs(c.allies) do
        if ally~=c.bot and C.Valid(ally) and C.HP(ally)<0.3 and C.Pressured(c,ally)
        and C.Range(c,q,ally) and C.Distance(c.bot,ally)>350
        and C.ClearLine(c,ally,ally:GetLocation(),q:GetSpecialValueInt('hitbox_radius'),C.Has(c.bot,'modifier_item_wanbaochui')) then
            return C.Cast(c,q,'location',ally:GetLocation())
        end
    end
    return false
end
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_minamitsu01')
    local w=C.Ability(c,'ability_thdots_minamitsu02')
    local e=C.Ability(c,'ability_thdots_minamitsu03')
    local t=c.target
    if C.Enemy(t) and not t:IsMagicImmune() and (c.engage or c.retreat or c.lane) then
        if C.Ready(c,q) and C.Range(c,q,t) and C.Distance(c.bot,t)>300 and C.Stable(t) then
            local point=C.Predict(t,0.2+C.Distance(c.bot,t)/2400)
            if C.ClearLine(c,t,point,q:GetSpecialValueInt('hitbox_radius'),C.Has(c.bot,'modifier_item_wanbaochui'))
            and C.Cast(c,q,'location',point) then return true end
        end
        if C.Ready(c,w) and (t:IsStunned() or t:IsRooted() or C.Distance(c.bot,t)<500)
        and C.Cast(c,w,'location',C.Predict(t,1.5)) then return true end
        if c.engage and C.Distance(c.bot,t)<=c.bot:GetAttackRange()+150
        and not C.Has(c.bot,'modifier_thdots_minamitsu03_bonus') and C.Cast(c,e,'none') then return true end
    end
    if E.GreenBroom(c,c.bot:GetAttackRange()) then return true end
    if c.farm and #c.enemies==0 and #c.bot:GetNearbyLaneCreeps(350,true)>=3
    and not C.Has(c.bot,'modifier_thdots_minamitsu03_bonus') then return C.Cast(c,e,'none') end
    return false
end
return H
