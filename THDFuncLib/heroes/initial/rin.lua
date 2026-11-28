-- A：W→有层Ex→确认怨灵到位→Q；E优先退出，R只在短寿命内能到场时召唤。
local H={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
function H.Emergency(c)
    local e=C.Ability(c,'ability_thdots_rin03')
    if c.retreat and C.Pressured(c,c.bot) and C.Ready(c,e) and not c.bot:IsRooted() then
        local point=C.Escape(c,e:GetCastRange())
        if point and C.Cast(c,e,'location',point) then c.s.spirit=nil;return true end
    end
    return false
end
local function Arrived(c,point)
    if not c.s.spiritScanAt or c.now-c.s.spiritScanAt>0.25 then
        c.s.spiritScanAt=c.now;c.s.arrived=false
        for _,u in ipairs(GetUnitList(UNIT_LIST_ALLIED_OTHER)) do
            if C.Valid(u) and u:GetUnitName()=='npc_rinEx_unit' and u:GetPlayerID()==c.bot:GetPlayerID()
            and GetUnitToLocationDistance(u,point)<160 and not C.Has(u,'modifier_ability_thdots_rinEx_move') then
                c.s.arrived=true;break
            end
        end
    end
    return c.s.arrived
end
local function MarkRecovery(c,t)
    local eye=C.Item(c,'item_third_eyes')
    return eye and C.Enemy(t) and not t:IsMagicImmune() and C.HP(t)<0.85
        and (t:GetHealthRegen()>=15 or C.Has(t,'modifier_item_horse_red_active'))
        and not C.Has(t,'modifier_item_third_eyes_debuff') and C.Cast(c,eye,'entity',t)
end
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_rin01')
    local w=C.Ability(c,'ability_thdots_rin02')
    local ex=C.Ability(c,'ability_thdots_rinEx')
    local r=C.Ability(c,'ability_thdots_rin04')
    local t=c.target;local spirit=c.s.spirit
    if spirit then
        if c.now>spirit.untilAt or not C.Enemy(spirit.target) or GetUnitToLocationDistance(spirit.target,spirit.point)>350 then
            c.s.spirit=nil
        elseif Arrived(c,spirit.point) then
            if c.now+0.35<spirit.untilAt and MarkRecovery(c,spirit.target) then return true end
            if C.Cast(c,q,'location',spirit.point) then c.s.spirit=nil;return true end
            return false
        else return false end
    end
    if c.engage and C.Enemy(t) then
        if C.Ready(c,w) and C.Range(c,w,t) and C.Count(c.enemies,c.bot:GetLocation(),700)>=2 then
            local star=C.Item(c,'item_dragon_star')
            if star and not C.Has(c.bot,'modifier_item_dragon_star_buff') and C.Cast(c,star,'none') then return true end
        end
        if C.Offensive(c,w,'location',nil,0.4) then return true end
        if C.Has(t,'modifier_ability_thdots_rin02') and C.Ready(c,q) and MarkRecovery(c,t) then return true end
        local layers=C.Stack(c.bot,'modifier_ability_thdots_rinEx_buff')
        if layers>1 and C.Ready(c,q) and (C.Has(t,'modifier_ability_thdots_rin02') or t:IsStunned() or t:IsRooted()) then
            local point=C.Predict(t,0.5)
            if C.Cast(c,ex,'location',point) then
                c.s.spirit={point=point,target=t,untilAt=c.now+1.8};c.s.spiritScanAt=nil;return true
            end
        end
        if C.Distance(c.bot,t)<650 and C.Followup(c,t) and C.Cast(c,r,'none') then return true end
    end
    if C.Offensive(c,q,'location',nil,0.4) then return true end
    return C.Farm(c,q,'location',180)
end
return H
