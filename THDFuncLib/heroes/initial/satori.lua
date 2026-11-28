-- A：固定W/R控制底盘，偷技只支持这四种已核实合同；未知偷技保持不使用。
local H={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
local stolen={'ability_dota2x_reimu01','ability_thdots_marisa01','ability_thdots_rin01','ability_thdots_rin02'}
local supported={};for _,name in ipairs(stolen) do supported[name]=true end
function H.Maintain(c)
    -- 只记录眼前施法，不查询敌方冷却或游戏侧最后技能表。
    for _,u in ipairs(c.enemies) do
        local a=u:GetCurrentActiveAbility()
        if a and (u:IsUsingAbility() or u:IsChanneling()) then
            if supported[a:GetName()] then c.s.observed={unit=u,name=a:GetName(),at=c.now}
            elseif c.s.observed and c.s.observed.unit==u then c.s.observed=nil end
        end
    end
    return false
end
function H.Interrupt(c) return C.Interrupt(c,C.Ability(c,'ability_thdots_satori02'),'entity') end
local function Pets(c)
    if not c.s.petAt or c.now-c.s.petAt>0.75 then
        c.s.pets={}
        for _,u in ipairs(GetUnitList(UNIT_LIST_ALLIES)) do
            if C.Valid(u) and u:GetPlayerID()==c.bot:GetPlayerID()
            and C.Has(u,'modifier_ability_thdots_satori03_attack_bonus') then c.s.pets[#c.s.pets+1]=u end
        end
        c.s.petAt=c.now
    end
    return c.s.pets
end
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_satori01')
    local w=C.Ability(c,'ability_thdots_satori02')
    local e=C.Ability(c,'ability_thdots_satori03')
    local r=C.Ability(c,'ability_thdots_satori04_OLD')
    if C.Item(c,'item_hakurei_ticket') and E.Heal(c,Pets(c)) then return true end
    if C.Item(c,'item_bone_flute') and E.Flute(c,Pets(c)) then return true end
    local t=c.target
    if C.Enemy(t) and (c.engage or c.retreat) then
        if C.Has(t,'modifier_thdots_satori04_bonus_damage') and C.Offensive(c,w,'entity') then return true end
        if C.Ready(c,w) and C.Distance(c.bot,t)<=700 and (C.Followup(c,t) or c.retreat)
        and C.Cast(c,r,'none') then return true end
        if C.Offensive(c,w,'entity') then return true end
    end
    if E.HardControl(c,'item_pocket_watch') then return true end
    for _,name in ipairs(stolen) do
        local a=C.Ability(c,name)
        if C.Ready(c,a) and C.Enemy(t) then
            if name=='ability_thdots_marisa01' then
                local range=a:GetSpecialValueInt('cast_range')
                if c.retreat and not c.bot:IsRooted() then local p=C.Escape(c,range)
                    if p and C.Cast(c,a,'location',p,range) then return true end
                elseif c.engage and C.HP(c.bot)>0.65 and C.Followup(c,t) and C.Safe(c,t:GetLocation(),true)
                and C.Cast(c,a,'location',t:GetLocation(),range) then return true end
            elseif C.Offensive(c,a,'location',nil,0.4) then return true end
        end
    end
    local seen=c.s.observed
    if seen and c.now-seen.at>=0.12 and c.now-seen.at<1.8 and C.Enemy(seen.unit)
    and not seen.unit:IsUsingAbility() and C.Cast(c,q,'entity',seen.unit) then c.s.observed=nil;return true end
    if not C.Ready(c,e) then return false end
    local pets=Pets(c)
    for _,u in ipairs(pets) do if C.Valid(u) and C.HP(u)<0.45 and C.Cast(c,e,'entity',u) then return true end end
    if #pets<e:GetSpecialValueInt('max_num') and not c.retreat and #c.enemies==0 then
        local best=nil
        for _,u in ipairs(c.bot:GetNearbyNeutralCreeps(math.min(1599,e:GetCastRange()))) do
            if C.Valid(u) and not u:IsAncientCreep() and string.find(u:GetUnitName(),'npc_dota_neutral_',1,true)==1
            and (not best or u:GetMaxHealth()>best:GetMaxHealth()) then best=u end
        end
        if best then return C.Cast(c,e,'entity',best) end
    end
    return false
end
return H
