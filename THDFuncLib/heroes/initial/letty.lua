-- A：W/R限制移动后铺Q；只有KV明确支持的W/Ex允许在Q引导中发单。
local H={allowRoot=false}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
function H.Maintain(c)
    local ex=C.Ability(c,'ability_thdots_lettyEx')
    if C.Ready(c,ex) and ex:GetToggleState() then return C.Cast(c,ex,'none') end
    return false
end
function H.Interrupt(c)
    local w=C.Ability(c,'ability_thdots_letty02')
    for _,t in ipairs(c.enemies) do if t:IsChanneling() and C.Distance(c.bot,t)<900 then return C.Cast(c,w,'none') end end
    return false
end
function H.Lifecycle(c)
    local q=C.Ability(c,'ability_thdots_letty01');local field=c.s.snow
    if not q or not q:IsChanneling() or not field then return end
    local useful=C.Count(c.enemies,field.point,q:GetSpecialValueInt('radius'))>0
    if field.farm and #c.enemies==0 then
        useful=C.Count(c.bot:GetNearbyLaneCreeps(1599,true),field.point,q:GetSpecialValueInt('radius'))>0
    end
    if useful then field.lastUseful=c.now end
    if c.now-field.lastUseful>1.1 or C.HP(c.bot)<0.35 and C.Pressured(c,c.bot)
    or C.Count(c.enemies,c.bot:GetLocation(),300)>=2 then C.Stop(c);c.s.snow=nil;return end
    local ex=C.Ability(c,'ability_thdots_lettyEx')
    if C.Ready(c,ex,true) and not ex:GetToggleState() and C.Cast(c,ex,'none',nil,nil,true) then return end
    if C.Count(c.enemies,c.bot:GetLocation(),850)>0 then C.Cast(c,C.Ability(c,'ability_thdots_letty02'),'none',nil,nil,true) end
end
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_letty01')
    local w=C.Ability(c,'ability_thdots_letty02')
    local r=C.Ability(c,'ability_thdots_letty04')
    if E.Cloth(c) then return true end
    if C.Enemy(c.target) and (c.engage or c.retreat or c.lane) then
        if C.Offensive(c,w,'none',900) then return true end
        if (c.retreat or C.Count(c.enemies,c.bot:GetLocation(),r:GetSpecialValueInt('radius'))>=2)
        and C.Offensive(c,r,'none',r:GetSpecialValueInt('radius')) then return true end
        -- W冻结先到；冻结接近结束才用杵，不在暴风雪引导内补装备。
        if C.ControlItems(c) then return true end
        if c.engage and C.Ready(c,q) and C.Range(c,q,c.target) and C.HP(c.bot)>0.5
        and C.Count(c.enemies,c.bot:GetLocation(),350)==0 then
            if C.PrepareChannel(c) then return true end
            local p=C.Predict(c.target,0.4)
            if C.Cast(c,q,'location',p) then c.s.snow={point=p,lastUseful=c.now};return true end
        end
    end
    if C.Farm(c,q,'location',q:GetSpecialValueInt('radius')) then
        c.s.snow={point=c.s.lastCast.target,lastUseful=c.now,farm=true};return true
    end
    return false
end
return H
