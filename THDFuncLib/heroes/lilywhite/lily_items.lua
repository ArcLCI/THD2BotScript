local C = require(GetScriptDirectory()..'/THDFuncLib/heroes/lilywhite/lily_combat')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local G = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Towers = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Zones = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local I = {}

local function Offer(c,item,score,target,point)
    if not c.best or score>c.best.score then
        c.best={ability=item,score=score,target=target,point=point}
    end
end

local function NearestEnemy(enemies,point)
    local distance=math.huge
    for _,enemy in ipairs(enemies) do distance=math.min(distance,GetUnitToLocationDistance(enemy,point)) end
    return distance
end

local function SafeJump(c, point, escape)
    local bot,origin=c.bot,c.bot:GetLocation()
    if not G.ValidateLocalTerrainSegment(origin,point,true) then return false end
    local obs=Towers.Observe(bot,'lily_jump')
    if not obs.available or not G.ValidateMovementSegment(origin,point,obs.towers,96)
        or not G.ValidateMovementSegment(origin,point,Zones.Get(bot),bot:GetBoundingRadius()+32) then return false end
    local clearance=NearestEnemy(c.threats,point)
    if escape then return clearance>=c.fight[bot].nearest+120 end
    return clearance>=600
end

local function Mobility(c,items)
    local bot=c.bot
    local jump=items.item_nb9ball or items.item_wanmeitiaoyuezhuangzhi
    if not jump or bot:IsRooted() or IsYugi04NoDisplacementActive(bot) then return end
    local key=jump:GetName()=='item_nb9ball' and 'AbilityCastRange' or 'distance'
    local range=jump:GetSpecialValueFloat(key)-15
    if range<100 then return end
    local origin=bot:GetLocation()
    if c.serious and c.fight[bot].pressured then
        local home=J.GetTeamFountain()
        local delta=home-origin
        local point=origin+delta:Normalized()*math.min(range,delta:Length2D())
        if SafeJump(c,point,true) then Offer(c,jump,205,nil,point) end
        return
    end
    -- 跳救必须有已就绪的近身后续。只跳到后排施法距离边缘，全图R不触发位移。
    local reach=0
    local rescue=items.item_tuzhushen or items.item_qijizhixing
    if not c.black and not bot:IsSilenced() and c.q and c.q:IsFullyCastable() then reach=c.q:GetCastRange() end
    if rescue then reach=math.max(reach,rescue:GetCastRange()) end
    if items.item_shanbibu then reach=math.max(reach,items.item_shanbibu:GetCastRange()) end
    if reach<=0 or c.serious then return end
    for _,ally in ipairs(c.allies) do
        local f=c.fight[ally]
        local distance=GetUnitToUnitDistance(bot,ally)
        if f.urgent and ally~=bot and distance>reach and distance<reach+range-64 then
            local point=origin+(ally:GetLocation()-origin):Normalized()*(distance-reach+64)
            if SafeJump(c,point,false) then Offer(c,jump,120+(1-C.HP(ally))*20,nil,point) end
        end
    end
end

function I.Choose(c)
    local bot=c.bot
    if bot:IsMuted() then return end
    local items={}
    for slot=0,5 do
        local item=bot:GetItemInSlot(slot)
        if item and item:IsFullyCastable() then items[item:GetName()]=item end
    end
    local rescue=items.item_tuzhushen or items.item_qijizhixing
    if rescue then
        local desire,target,reason=ConsiderItemRescue(rescue)
        if desire>0 and C.Visible(target) then
            local urgent=c.fight[target] and c.fight[target].urgent
            local score=(urgent or reason:find('cleanse',1,true)) and 190 or 94
            Offer(c,rescue,score,target)
        end
    end
    local cloth=items.item_shanbibu
    if cloth then
        for _,ally in ipairs(c.allies) do
            if c.fight[ally].urgent and GetUnitToUnitDistance(bot,ally)<=cloth:GetCastRange()
                and not ally:IsInvisible() and not ally:HasModifier('modifier_item_shanbibu_active_delay') then
                Offer(c,cloth,150+(1-C.HP(ally))*18,ally)
            end
        end
    end
    local f=c.fight[bot]
    local shield=items.item_trinity or items.item_esdw
    if shield and f.pressured and (C.HP(bot)<0.7 or f.incoming>160)
        and not bot:HasModifier('modifier_item_trinity_active_shield')
        and not bot:HasModifier('modifier_item_esdw_active_shield') then
        Offer(c,shield,f.urgent and 181 or 101)
    end
    if items.item_zun_glasses and f.magic and not bot:HasModifier('modifier_item_zun_glasses_active') then
        Offer(c,items.item_zun_glasses,f.urgent and 178 or 100)
    end
    Mobility(c,items)
    local hex=items.item_yukkuri_stick
    if hex then
        local desire,target=ConsiderItemYukkuriStick(hex)
        if desire>0 and C.Visible(target) and GetUnitToUnitDistance(bot,target)<=hex:GetCastRange() then
            Offer(c,hex,(c.serious or target:IsChanneling()) and 152 or 105,target)
        end
    end
    local slow=items.item_zaiezhizhurenxing or items.item_jiao_shou
    if slow then
        for _,enemy in ipairs(c.enemies) do
            if not enemy:IsMagicImmune() and GetUnitToUnitDistance(bot,enemy)<=slow:GetCastRange()
                and (c.focus[enemy] or enemy:GetAttackTarget()==bot)
                and not C.Held(enemy) and not enemy:HasModifier('modifier_item_jiao_shou_play_debuff')
                and not enemy:HasModifier('modifier_item_zaiezhizhurenxing_play_debuff') then
                Offer(c,slow,102+(c.focus[enemy] or 0),nil,enemy:GetLocation())
            end
        end
    end
    local comet=items.item_horse_king
    if comet then
        local active=comet:GetToggleState()
        local need=c.serious or (f.fighting and c.damage)
        if active and (not need or bot:GetMana()<bot:GetMaxMana()*0.35) then Offer(c,comet,82) end
        if not active and need and bot:GetMana()>bot:GetMaxMana()*0.60 then Offer(c,comet,68) end
    end
    if items.item_horse_red and f.nearest>850 and not bot:WasRecentlyDamagedByAnyHero(2.5)
        and bot:GetMaxHealth()-bot:GetHealth()>=130 then Offer(c,items.item_horse_red,54) end
    if items.item_doctor_doll and C.HP(bot)<0.35 and f.pressured then Offer(c,items.item_doctor_doll,155) end
end

return I
