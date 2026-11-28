-- A：W铺垫Q/E，R只在双方能留在诅咒范围内时使用；R持续不是引导。
local H={allowRoot=false}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
function H.Maintain(c)
    -- 低血隐身用于逃生，专属技能与装备不抢先破隐。
    return c.retreat and C.Has(c.bot,'modifier_ability_thdots_parseeEx_stealth')
end
local function AtCurse(c,t)
    local curse=c.s.curse
    if not curse or curse.target~=t or c.now>curse.untilAt then return false end
    if c.retreat or C.HP(c.bot)<0.35 then return false end
    -- R会被法术抵挡；仅在拥有者正确、人偶实际出现且双方仍在圈内时为它留人。
    if not C.Valid(curse.doll) and c.now>=(curse.scanAt or -90) then
        curse.doll=nil
        for _,u in ipairs(GetUnitList(UNIT_LIST_ALLIES)) do
            if C.Valid(u) and u:GetUnitName()=='npc_ability_parsee04_dummy'
            and u:GetPlayerID()==c.bot:GetPlayerID() then curse.doll=u;break end
        end
        curse.scanAt=c.now+0.35
    end
    return C.Valid(curse.doll) and C.Distance(c.bot,curse.doll)<curse.radius and C.Distance(t,curse.doll)<curse.radius
end
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_parsee01')
    local w=C.Ability(c,'ability_thdots_parsee02')
    local e=C.Ability(c,'ability_thdots_parsee03')
    local r=C.Ability(c,'ability_thdots_parsee04')
    local t=c.target
    if C.Enemy(t) and (c.engage or c.retreat or c.lane) then
        local inCurse=AtCurse(c,t)
        if (inCurse or c.retreat) and C.ControlItems(c) then return true end
        if not t:IsRooted() and (inCurse or c.retreat or t:IsChanneling()) and E.HardControl(c,'item_yukkuri_stick') then return true end
        if C.Offensive(c,w,'location',nil,0.55) then return true end
        -- 没有队友先控时，先定住目标再建人偶。
        if not c.s.curse or c.now>c.s.curse.untilAt then
            if c.engage and (C.Ready(c,r) and C.Range(c,r,t) or C.Followup(c,t)) and C.Safe(c,c.bot:GetLocation(),true)
            and C.HP(c.bot)>0.5 and C.ControlItems(c) then return true end
            if not t:IsRooted() and E.HardControl(c,'item_yukkuri_stick') then return true end
        end
        if c.engage and C.Ready(c,r) and C.Range(c,r,t) and C.HP(c.bot)>0.5
        and C.Distance(c.bot,t)<r:GetSpecialValueInt('relive_range')-120
        and C.Safe(c,c.bot:GetLocation(),true) and (C.Followup(c,t) or t:IsRooted() or t:IsStunned())
        and C.Cast(c,r,'entity',t) then
            c.s.curse={target=t,untilAt=c.now+r:GetSpecialValueFloat('duration'),radius=r:GetSpecialValueInt('relive_range')}
            return true
        end
        if C.Offensive(c,q,'entity') then return true end
        -- E服务已发生的近距战斗，不把无射程字段解释为全图召唤。
        if c.engage and C.Distance(c.bot,t)<650 and C.Cast(c,e,'entity',t,650) then return true end
    end
    return C.Farm(c,w,'location',225)
end
return H
