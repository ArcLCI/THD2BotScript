-- A：群体防护与单体护盾优先；Q限定短程救援/反开，移动期间只接受显式取消。
local H={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
local function Dash(c,u)
    local q=C.Ability(c,'ability_thdots_yorihime_01')
    if not C.Ready(c,q) or u==c.bot or not C.Valid(u) or u:IsMagicImmune() or c.bot:IsRooted()
    or C.Distance(c.bot,u)>900 or not C.Safe(c,u:GetLocation(),true) then return false end
    local middle=(u:GetLocation()+c.bot:GetLocation())*0.5
    if not C.Safe(c,middle,true) then return false end
    if C.Cast(c,q,'entity',u,900) then c.s.dash={target=u,at=c.now};return true end
    return false
end
function H.Lifecycle(c)
    local d=c.s.dash
    if not d or not C.Has(c.bot,'modifier_ability_thdots_yorihime_01_move') then return end
    if not C.Valid(d.target) or c.now-d.at>3 or C.HP(c.bot)<0.25
    or not C.Safe(c,d.target:GetLocation(),true) then
        -- 用2019 Bot API的立即停止入口申请取消；保留移动保护直到游戏侧修饰器确实消失。
        if c.now-(d.stopAt or -90)>0.3 then c.bot:Action_ClearActions(true);d.stopAt=c.now end
    end
end
local function ShieldTarget(c,e)
    if not C.Ready(c,e) then return nil end
    local best,bestPriority,bestHP=nil,0,1
    for _,u in ipairs(c.allies) do
        if C.Range(c,e,u) and not u:IsInvulnerable()
        and not C.Has(u,'modifier_ability_thdots_yorihime_02_shield_buff') then
            local hp=C.HP(u)
            local pressure=C.Pressured(c,u)
            local priority=0
            if hp<0.5 and (pressure or E.MagicIncoming(c,u)
            or (hp<0.3 and C.Count(c.enemies,u:GetLocation(),500)>0)) then priority=3
            elseif pressure then priority=2
            elseif C.Enemy(u:GetAttackTarget()) then priority=1 end
            -- 先比较救援紧迫性，同档先保低血者；自身也按同一标准参与。
            if priority>0 and (priority>bestPriority or priority==bestPriority and hp<bestHP) then
                best,bestPriority,bestHP=u,priority,hp
            end
        end
    end
    return best,bestPriority==3
end
function H.Emergency(c)
    local e=C.Ability(c,'ability_thdots_yorihime_03')
    local target,urgent=ShieldTarget(c,e)
    c.yorihimeShieldTarget=target
    if urgent and C.Cast(c,e,'entity',target) then return true end
    for _,u in ipairs(c.allies) do if C.Valid(u) and C.HP(u)<0.5 and C.Pressured(c,u) then
        if u~=c.bot and C.HP(c.bot)>0.45 then
            local q=C.Ability(c,'ability_thdots_yorihime_01')
            local travel=C.Ready(c,q) and C.Distance(c.bot,u)/math.max(1,q:GetSpecialValueInt('dash_speed'))+q:GetCastPoint() or math.huge
            if travel>=0.5 and E.Wish(c,u) then return true end
            if Dash(c,u) then return true end
        end
    end end
    return false
end
function H.Think(c)
    local w=C.Ability(c,'ability_thdots_yorihime_02')
    local e=C.Ability(c,'ability_thdots_yorihime_03')
    local r=C.Ability(c,'ability_thdots_yorihime_ultimate')
    local n=0
    for _,u in ipairs(c.allies) do if C.Valid(u) and C.Distance(c.bot,u)<=r:GetSpecialValueInt('ult_radius')
    and (C.Pressured(c,u) or C.Enemy(u:GetAttackTarget()))
    and (not C.Has(u,'modifier_ability_thdots_yorihime_02_shield_buff') or not C.Has(u,'modifier_ability_thdots_yorihime_02')) then n=n+1 end end
    if (n>=2 or C.HP(c.bot)<0.5 and C.Pressured(c,c.bot)) and C.Cast(c,r,'none') then return true end
    if c.yorihimeShieldTarget and C.Cast(c,e,'entity',c.yorihimeShieldTarget) then return true end
    for _,u in ipairs(c.allies) do if C.Valid(u) and (C.Pressured(c,u) or C.Enemy(u:GetAttackTarget())) then
        if not C.Has(u,'modifier_ability_thdots_yorihime_02') and C.Cast(c,w,'entity',u) then return true end
    end end
    if E.Flute(c) then return true end
    if c.engage and C.Followup(c,c.target) and C.HP(c.bot)>0.65 then return Dash(c,c.target) end
    return false
end
return H
