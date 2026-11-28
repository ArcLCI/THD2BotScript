-- A：W承接持续交战，E封区域，Q只在有效半径施放；幻象沿用统一微操。
local H={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_shinki_01')
    local w=C.Ability(c,'ability_thdots_shinki_02')
    local e=C.Ability(c,'ability_thdots_shinki_03')
    local r=C.Ability(c,'ability_thdots_shinki_ultimate')
    local tower=c.bot:GetAttackTarget()
    local siege=C.Valid(tower) and tower:IsTower() and C.Distance(c.bot,tower)<750
    if not C.Has(c.bot,'modifiery_thdots_shinki_02_buff')
    and (c.engage and (#c.enemies>=2 or C.Followup(c,c.target)) or siege)
    and C.Cast(c,w,'none') then return true end
    if c.engage and C.Ready(c,r) then
        local best,score=nil,0
        for _,group in ipairs({c.allies,c.enemies}) do for _,u in ipairs(group) do
            if C.Valid(u) and not IsPossibleIllusion(u) and not u:IsInvulnerable()
            and C.Range(c,r,u) and (u:GetAttackTarget()~=nil or u==c.bot) then
                local value=u:GetAttackDamage()/math.max(0.2,u:GetSecondsPerAttack())
                if value>score then best=u;score=value end
            end
        end end
        if best and C.Cast(c,r,'entity',best) then return true end
    end
    if C.Offensive(c,e,'location',nil,0.6) then return true end
    if C.Offensive(c,q,'none',q:GetSpecialValueInt('radius')) then return true end
    if siege and C.Cast(c,e,'location',tower:GetLocation()) then return true end
    return C.Farm(c,e,'location',e:GetSpecialValueInt('03_radius'))
end
return H
