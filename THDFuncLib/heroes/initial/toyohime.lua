-- A：只记录本体已确认的投影，短程自救；W不搬运队友，R只在全队条件明确时急救。
local H={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
local function Observe(c)
    c.s.coords=c.s.coords or {}
    c.s.coordsTrustedAt=c.s.coordsTrustedAt or (c.now<0 and c.now or c.now+21)
    local p=c.s.coordCast
    if p then
        local confirmed=p.ability:GetCooldownTimeRemaining()>0
        if p.teleport then confirmed=p.ability:IsHidden() and GetUnitToLocationDistance(c.bot,p.point)<180 end
        if confirmed then
            for _,point in ipairs({p.origin,p.point}) do
                c.s.coords[#c.s.coords+1]={point=point,minEnd=p.at+20,maxEnd=c.now+20.1}
            end
            c.s.coordCast=nil
        elseif c.now-p.at>1 then c.s.coordCast=nil;c.s.coordsTrustedAt=c.now+21 end
    end
    for i=#c.s.coords,1,-1 do if c.now>c.s.coords[i].maxEnd then table.remove(c.s.coords,i) end end
end
local function Project(c,a,p,teleport)
    local origin=c.bot:GetLocation()
    if C.Cast(c,a,'location',p,teleport and 700 or nil) then
        c.s.coordCast={ability=a,origin=origin,point=p,at=c.now,teleport=teleport};return true
    end
    return false
end
local function Complete(c,margin)
    if c.now<c.s.coordsTrustedAt or c.s.coordCast then return false end
    for _,v in ipairs(c.s.coords) do if c.now+margin>=v.minEnd then return false end end
    return #c.s.coords>0
end
local function Farthest(c,origin)
    local result,distance=nil,0
    for _,v in ipairs(c.s.coords) do
        local d=(v.point-origin):Length2D()
        if d>distance then result=v.point;distance=d end
    end
    return result
end
local function TeamEmergency(c)
    local distressed=0
    for i,id in ipairs(GetTeamPlayers(c.bot:GetTeam())) do
        if IsHeroAlive(id) then
            local u=GetTeamMember(i)
            if not C.Valid(u) then return false end
            -- 以友军可见标记核对保护；投影外主动进攻/引导会被R妨碍。
            if not C.Has(u,'modifier_ability_thdots_toyohimeex_mark') then
                if C.Enemy(u:GetAttackTarget()) or u:IsChanneling() or u:IsUsingAbility() then return false end
                if C.HP(u)<0.4 and u:WasRecentlyDamagedByAnyHero(1.5) then distressed=distressed+1 end
            end
        end
    end
    return distressed>=2
end
function H.Maintain(c)
    Observe(c)
    local stop=C.Ability(c,'ability_thdots_toyohime04_end')
    if stop and not stop:IsHidden() and not TeamEmergency(c) then
        c.allowSilencedAbility=stop -- KV明确IGNORE_SILENCE，普通技能仍按沉默门控。
        if C.Cast(c,stop,'none') then return true end
    end
    return false
end
function H.Lifecycle(c)
    Observe(c)
    local transit=c.s.transit
    if transit then
        if c.now>=transit.untilAt then c.s.transit=nil;c.s.holdUntil=nil
        elseif not C.Safe(c,transit.destination,false) or C.HP(c.bot)<0.3 then
            -- W延迟本身不能取消；离开等候状态，允许撤退模式退出出发圈。
            c.s.transit=nil;c.s.holdUntil=nil
        end
    end
end
function H.Emergency(c)
    local e=C.Ability(c,'ability_thdots_toyohime03')
    local back=C.Ability(c,'ability_thdots_toyohime03_back')
    if c.retreat and C.Pressured(c,c.bot) then
        local point=C.Escape(c,650)
        if point and Project(c,e,point,true) then return true end
        if Complete(c,0.5) then
            point=Farthest(c,c.bot:GetLocation())
            if point and C.Safe(c,point,false) and C.Cast(c,back,'none') then return true end
        end
    end
    -- 单体盾与许愿能救到队友时，先保留全队的输出窗口。
    if E.Mirror(c) or E.Wish(c) then return true end
    if C.HP(c.bot)<0.6 and TeamEmergency(c) then return C.Cast(c,C.Ability(c,'ability_thdots_toyohime04'),'none') end
    return false
end
function H.Interrupt(c) return C.Interrupt(c,C.Ability(c,'ability_thdots_toyohime01'),'location',680) end
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_toyohime01')
    local w=C.Ability(c,'ability_thdots_toyohime02')
    local e=C.Ability(c,'ability_thdots_toyohime03')
    local ex=C.Ability(c,'ability_thdots_toyohimeEx')
    local t=c.target
    if c.retreat and C.HP(c.bot)>0.45 and not C.Ready(c,e) and Complete(c,2.8) and #c.s.coords==2 then
        local origin=c.bot:GetLocation();local departure=nil
        for _,v in ipairs(c.s.coords) do if (v.point-origin):Length2D()<150 then departure=v.point end end
        local destination=departure and Farthest(c,departure)
        local alone=true
        for _,u in ipairs(c.allies) do if u~=c.bot and C.Valid(u) and GetUnitToLocationDistance(u,origin)<1500 then alone=false end end
        if alone and departure and destination and (destination-departure):Length2D()>450
        and C.Safe(c,destination,false) and C.Cast(c,w,'location',departure,700) then
            c.s.transit={destination=destination,untilAt=c.now+2.5};c.s.holdUntil=c.now+2.5;return true
        end
    end
    if C.Enemy(t) and (c.engage or c.lane or c.retreat) then
        if c.engage and C.Ready(c,ex) and not C.Has(t,'modifier_ability_thdots_toyohimeex_mark')
        and c.bot:GetMana()>ex:GetManaCost()+(e and e:GetManaCost() or 0)+150
        and Project(c,ex,C.Predict(t,0.3),false) then return true end
        if C.Offensive(c,q,'location',680,0.35) then return true end
    end
    return false
end
return H
