local S=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka_common')
local Rescue=require(GetScriptDirectory()..'/THDFuncLib/item_rescue')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local I={}
local function Use(bot,a,reason,target,point) return S.Cast(bot,a,reason,target,point,true) end
function I.Defensive(bot,c,preRain)
    if bot:IsMuted() then return false end
    for _,name in ipairs({'item_qijizhixing','item_tuzhushen'}) do
        local a=S.Item(bot,name)
        if S.Ready(a) then
            local desire,target=Rescue.Select(bot,a,c.allies,c.enemies)
            if desire>0 and target and Use(bot,a,'item_rescue',target) then return true end
        end
    end
    local p=c.pressure[bot]
    local dragon=S.Item(bot,'item_dragon_star')
    if S.Ready(dragon) and not bot:HasModifier('modifier_item_dragon_star_buff')
        and (p.active and (S.HP(bot)<0.65 or bot:IsSilenced() or bot:IsRooted())
            or preRain and #c.enemies>0) then
        if Use(bot,dragon,'continuous_dispel') then return true end
    end
    for _,name in ipairs({'item_trinity','item_esdw','item_bone_flute','item_zun_glasses'}) do
        local a=S.Item(bot,name)
        local need=p.active and S.HP(bot)<0.65
        if name=='item_bone_flute' or name=='item_zun_glasses' then
            for _,ally in ipairs(c.allies) do
                if S.Friendly(bot,ally) and c.pressure[ally].active and S.HP(ally)<0.75
                    and GetUnitToUnitDistance(bot,ally)<600 then need=true end
            end
        end
        if S.Ready(a) and (need or preRain and #c.enemies>=2) and Use(bot,a,'prevention') then return true end
    end
    -- 群疗前关闭耗蓝彗星；读条期间完全不发物品订单。
    local comet=S.Item(bot,'item_horse_king')
    if preRain and S.Ready(comet) and bot:HasModifier('modifier_item_horse_king_open') then
        return Use(bot,comet,'comet_close_before_rain')
    end
    return false
end
function I.Control(bot,c,urgent)
    local a=S.Item(bot,'item_yukkuri_stick')
    if not S.Ready(a) or bot:IsMuted() then return false end
    for _,enemy in ipairs(c.enemies) do
        if S.EnemyHero(bot,enemy) and not enemy:IsMagicImmune() and GetUnitToUnitDistance(bot,enemy)<=S.Range(a)
            and CanCastStunOnTarget(enemy) then
            local state=Control.Query(enemy)
            local emergency=enemy:IsChanneling() or c.retreat and enemy:GetAttackTarget()==bot
            if (emergency or not urgent and enemy==c.target) and state.hard.remaining<0.3 then
                if Use(bot,a,emergency and 'hex_rescue_interrupt' or 'hex_chain',enemy) then return true end
            end
        end
    end
    return false
end
function I.Mobility(bot,c)
    -- 所有位移等待阵法消失；跨区TP继续由公共入口规划。
    -- 冰精跳跃装置随机方向/距离，不作为定向逃生；仅保留为完美跳的组件。
    if S.Arena(bot) or bot:IsRooted() then return false end
    local a=S.Item(bot,'item_nb9ball') or S.Item(bot,'item_wanmeitiaoyuezhuangzhi')
    if not S.Ready(a) then return false end
    local range=S.Range(a)
    if c.serious or c.retreat and c.pressure[bot].active then
        local ancient=GetAncient(bot:GetTeam())
        if not ancient then return false end
        local point=S.Toward(bot:GetLocation(),ancient:GetLocation(),range)
        if S.SafePoint(bot,c,point) then return Use(bot,a,'jump_escape',nil,point) end
    elseif c.target and not c.retreat and S.HP(bot)>0.65 and #c.allies>=#c.enemies then
        local distance=GetUnitToUnitDistance(bot,c.target)
        local reach=math.max(450,bot:GetAttackRange()-50)
        if distance>reach+150 and distance<reach+range then
            local point=S.Toward(bot:GetLocation(),c.target:GetLocation(),distance-reach)
            if S.SafePoint(bot,c,point) then return Use(bot,a,'jump_attack_range',nil,point) end
        end
    end
    return false
end
function I.Offensive(bot,c)
    local comet=S.Item(bot,'item_horse_king')
    local target=c.target or bot:GetAttackTarget()
    local fighting=S.EnemyHero(bot,target) and GetUnitToUnitDistance(bot,target)<=bot:GetAttackRange()+80
    if S.Ready(comet) then
        local open=bot:HasModifier('modifier_item_horse_king_open')
        local want=(fighting or c.retreat and c.pressure[bot].active) and bot:GetMana()>bot:GetMaxMana()*0.25
        if open~=want then return Use(bot,comet,want and 'comet_open' or 'comet_close') end
    end
    for _,name in ipairs({'item_horse_red','item_mystia_wings'}) do
        local boots=S.Item(bot,name)
        if S.Ready(boots) and (fighting or c.retreat and c.pressure[bot].active) then return Use(bot,boots,'boots_or_wings_active') end
    end
    -- 红魔挂件/魔力灵符是后续配方底件，不施放会消耗装备的永久属性主动。
    local trinity=S.Item(bot,'item_trinity')
    if S.Ready(trinity) and fighting and #c.enemies>=2 then return Use(bot,trinity,'trinity_combat') end
    return false
end
return I
