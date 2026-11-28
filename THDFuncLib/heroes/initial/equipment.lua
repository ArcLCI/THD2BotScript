-- R2装备只用Bot可见的信息。具体连招、紧急技能与装备之间的取舍留在英雄入口。
local E={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')

local function CanProtect(c,item,u)
    return C.Range(c,item,u) and not u:IsInvulnerable()
        and not C.Has(u,'modifier_ability_thdots_keine02_invincible')
end

function E.MagicIncoming(c,u)
    for _,p in pairs(u:GetIncomingTrackingProjectiles() or {}) do
        if not p.is_attack and p.ability and C.Valid(p.caster) and p.caster:GetTeam()~=u:GetTeam()
        and not p.ability:IsNull() and p.ability:GetDamageType()==DAMAGE_TYPE_MAGICAL then return true end
    end
    for _,enemy in ipairs(c.enemies) do
        if C.Enemy(enemy) and enemy:IsCastingAbility() and enemy:IsFacingLocation(u:GetLocation(),20) then
            local a=enemy:GetCurrentActiveAbility()
            if a and a:GetDamageType()==DAMAGE_TYPE_MAGICAL and a:GetAbilityDamage()>0
            and C.Distance(enemy,u)<=math.max(a:GetCastRange(),a:GetAOERadius())+100 then return true end
        end
    end
    return false
end

function E.Mirror(c,only)
    local item=C.Item(c,'item_green_dam')
    if not item then return false end
    local best=nil
    for _,u in ipairs(c.allies) do
        if (not only or only==u) and CanProtect(c,item,u) and not u:IsMagicImmune() and not C.Has(u,'modifier_item_green_dam_barrier')
        and (not best or C.HP(u)<C.HP(best)) and E.MagicIncoming(c,u) then best=u end
    end
    return best~=nil and C.Cast(c,item,'entity',best)
end

-- 紧急技能和后续装备阶段共用本次决策的救援候选，下一次Think重新评分。
local function RescueTarget(c,item)
    c.rescue=c.rescue or {}
    if c.rescue[item]==nil then
        local desire,u=ConsiderItemRescue(item)
        c.rescue[item]=desire>0 and u or false
    end
    return c.rescue[item]
end

function E.Wish(c,only)
    local item=C.Item(c,'item_qijizhixing')
    if not item then return false end
    local u=RescueTarget(c,item)
    if not u or (only and only~=u) or not CanProtect(c,item,u) then return false end
    -- 许愿延迟半秒。眼前已经足以致死的一轮普攻应交给即时技能。
    local incoming=0
    for _,enemy in ipairs(c.enemies) do
        if C.Enemy(enemy) and enemy:GetAttackTarget()==u and C.Distance(enemy,u)<=enemy:GetAttackRange()+100 then
            incoming=incoming+u:GetActualIncomingDamage(enemy:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL)
        end
    end
    return u:GetHealth()>incoming and C.Cast(c,item,'entity',u)
end

function E.Balloon(c,only)
    local item=C.Item(c,'item_ghost_balloon')
    if not item then return false end
    local u=RescueTarget(c,item)
    return u and (not only or u==only) and CanProtect(c,item,u)
        and not C.Has(u,'modifier_item_flower_umbrella_spellstart_buff') and C.Cast(c,item,'entity',u)
end

local function HealValue(c,item,u)
    if not C.Valid(u) or C.Distance(c.bot,u)>item:GetSpecialValueInt('feast_radius')
    or C.Has(u,'modifier_item_hakurei_ticket_feast_buff') then return 0 end
    local save=u:GetModifierByName('modifier_ability_thdots_keine01')
    if save and save>=0 and u:GetModifierRemainingDuration(save)<1 and C.HP(u)>0.25 then return 0 end
    local cap=item:GetSpecialValueInt('feast_heal_amount')+u:GetMaxHealth()*0.1
    return math.min(1,(u:GetMaxHealth()-u:GetHealth())/math.max(1,cap))
end

function E.Heal(c,pets)
    local item=C.Item(c,'item_hakurei_ticket')
    if not item then return false end
    local value=0
    for _,u in ipairs(c.allies) do
        local gain=HealValue(c,item,u)
        if gain>=0.65 and C.HP(u)<0.48 then return C.Cast(c,item,'none') end
        value=value+gain
    end
    for _,u in ipairs(pets or {}) do value=value+0.65*HealValue(c,item,u) end
    return value>=1.15 and C.Cast(c,item,'none')
end

function E.Flute(c,group)
    local item=C.Item(c,'item_bone_flute')
    if not item then return false end
    local range=item:GetSpecialValueInt('effect_radius')
    local movingTogether=0
    for _,u in ipairs(c.allies) do
        if C.Valid(u) and C.Distance(c.bot,u)<=range and not C.Has(u,'modifier_item_bone_flute_play_buff')
        and (C.Pressured(c,u) or c.engage and u:GetAttackTarget()==c.target) then
            movingTogether=movingTogether+1
        end
    end
    if movingTogether>=2 then return C.Cast(c,item,'none') end
    -- 人偶、宠物和同路兵线也能吃到笛声，至少有一个专属单位实际在场。
    for _,u in ipairs(group or {}) do
        if C.Valid(u) and C.Distance(c.bot,u)<=range and not C.Has(u,'modifier_item_bone_flute_play_buff')
        and (movingTogether>0 or c.retreat or c.farm and #c.bot:GetNearbyLaneCreeps(math.min(1599,range),false)>=2) then
            return C.Cast(c,item,'none')
        end
    end
    return false
end

function E.Cloth(c)
    local item=C.Item(c,'item_shanbibu')
    if not item then return false end
    for _,u in ipairs(c.allies) do
        if CanProtect(c,item,u) and not u:IsInvisible() and not C.Has(u,'modifier_item_shanbibu_active_delay')
        and (E.MagicIncoming(c,u) or C.HP(u)<0.55 and C.Attackers(c,u)>0) then
            return C.Cast(c,item,'entity',u)
        end
    end
    return false
end

function E.Components(c)
    -- 合成途中可使用不会毁掉材料的主动；便当只消耗充能，食材不提前吃掉。
    local lunch=C.Item(c,'item_best_lunchbox') or C.Item(c,'item_better_lunchbox') or C.Item(c,'item_good_lunchbox')
    if lunch then
        local healing=lunch:GetCurrentCharges()*lunch:GetSpecialValueInt('restore_per_charge')
        if healing>0 and c.bot:GetMaxHealth()-c.bot:GetHealth()>=healing
        and (C.HP(c.bot)<0.45 or healing>=150) then return C.Cast(c,lunch,'none') end
    end
    local doll=C.Item(c,'item_doctor_doll')
    if doll and ConsiderItemDoctorDoll(doll)>0 and C.Pressured(c,c.bot) then return C.Cast(c,doll,'none') end
    local wings=C.Item(c,'item_mystia_wings')
    return wings and c.retreat and C.Pressured(c,c.bot) and C.Cast(c,wings,'none')
end

function E.GreenBroom(c,reach)
    local item=C.Item(c,'item_horse_green')
    return item and c.engage and C.Enemy(c.target) and C.Distance(c.bot,c.target)<=reach
        and not c.bot:IsDisarmed() and C.Cast(c,item,'none')
end

function E.RedBroom(c)
    local item=C.Item(c,'item_horse_red')
    return item and #c.enemies==0 and not c.bot:WasRecentlyDamagedByAnyHero(3)
        and C.Attackers(c,c.bot)==0 and C.HP(c.bot)<0.83 and C.Cast(c,item,'none')
end

function E.HardControl(c,id)
    local item=C.Item(c,id)
    local t=c.target
    if not item or not C.Enemy(t) or t:IsMagicImmune() or not C.Range(c,item,t) then return false end
    if C.Has(t,'modifier_thdots_satori04') or C.Has(t,'modifier_thdots_satori04_think') then return false end
    if not (t:IsChanneling() or c.retreat or c.engage and (C.Followup(c,t) or t:IsUsingAbility() or t:GetAttackTarget()==c.bot))
    then return false end
    return Control.Evaluate(t,{ability=item,dimension='hard',impactDelay=item:GetCastPoint()}).decision=='ALLOW'
        and C.Cast(c,item,'entity',t)
end

function E.Silence(c)
    local item=C.Item(c,'item_pomojinlingli')
    if not item then return false end
    local desire,t=ConsiderItemCounterplay(item)
    return desire>0 and C.Enemy(t) and not t:IsSilenced() and C.Cast(c,item,'entity',t)
end

function E.Bow(c)
    local item=C.Item(c,'item_moon_bow')
    if not item or c.retreat then return false end
    local function Aim(t)
        if not C.Enemy(t) or t:IsMagicImmune() or not C.Stable(t) then return false end
        local distance=C.Distance(c.bot,t)
        if distance>item:GetCastRange() then return false end
        local point=C.Predict(t,distance/math.max(1,item:GetSpecialValueInt('arrow_speed')))
        return C.Cast(c,item,'location',point,item:GetCastRange())
    end
    if Aim(c.target) then return true end
    -- 2000射程超过原生附近查询上限；只在弓已就绪时低频查看可见敌方英雄。
    if c.now-(c.s.bowScanAt or -90)<0.4 then return false end
    c.s.bowScanAt=c.now
    for _,t in ipairs(GetUnitList(UNIT_LIST_ENEMY_HEROES)) do if Aim(t) then return true end end
    return false
end

function E.Reposition(c)
    local jump=C.Item(c,'item_nb9ball') or C.Item(c,'item_wanmeitiaoyuezhuangzhi')
    if not jump or c.bot:IsRooted() then return false end
    local range=C.JumpRange(jump)
    -- 只向有队友接应的交战位置补距离，落在目标外侧，保留施法间距。
    if not c.engage or not C.Enemy(c.target) or not C.Followup(c,c.target) or C.HP(c.bot)<0.65 then return false end
    local distance=C.Distance(c.bot,c.target)
    if distance<850 or distance>range+500 then return false end
    local point=c.target:GetLocation()+(c.bot:GetLocation()-c.target:GetLocation()):Normalized()*500
    return C.Safe(c,point,true) and C.Cast(c,jump,'location',point,range)
end
return E
