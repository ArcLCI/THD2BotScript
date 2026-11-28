local S=require(GetScriptDirectory()..'/THDFuncLib/heroes/kokoro/kokoro_common')
local Consumables=require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local I={}
local PROGRESSION_OWNER='kokoro_progression'
local function Use(bot,name,reason,target,point)
    return S.Cast(bot,S.Item(bot,name),reason,target,point)
end
function I.ObserveProgression(bot)
    local state=Consumables.GetState(bot)
    if not state or state.requester~=PROGRESSION_OWNER then return end
    -- 死亡/施法保护期间也先收已发生的消费回执，避免丢掉挂件计数而卡住后续配方。
    if Consumables.PollCastConfirmation(bot,PROGRESSION_OWNER)=='cast_confirmed' then
        local s=S.State(bot)
        if state.itemName=='item_mushroom_kebab' then s.kebabsConsumed=(s.kebabsConsumed or 0)+1 end
        S.Log(bot,'consumed',state.itemName)
        Consumables.Release(bot,PROGRESSION_OWNER,'cast_issued')
    end
end
function I.Progression(bot,c)
    local state=Consumables.GetState(bot)
    if state and state.requester~=PROGRESSION_OWNER then return false end
    local s=S.State(bot)
    if state then
        local status=Consumables.PollCastConfirmation(bot,PROGRESSION_OWNER)
        if state.restorePending then Consumables.Think(bot);return false end
        if status=='cast_unconfirmed' then
            Consumables.Release(bot,PROGRESSION_OWNER,'cast_unconfirmed');return false
        end
        if status=='cast_confirm_wait' then return false end
    end
    -- 腾格操作只在脱离战斗时进行；危险时交还共享租约，不挡逃生和防御。
    if not c.damage or c.retreat or c.serious or c.pressured or c.nearest<1200 then
        if state then Consumables.Release(bot,PROGRESSION_OWNER,'combat') end
        return false
    end
    if state then
        if S.BuildInventory(bot)<6 then
            Consumables.Release(bot,PROGRESSION_OWNER,'no_longer_full');return false
        end
        local owned=Consumables.Think(bot)
        local item=Consumables.GetReadyItem(bot,state.itemName,PROGRESSION_OWNER)
        if item and S.CanCast(bot,item) and Consumables.MarkCastIssued(bot,PROGRESSION_OWNER) then
            if not S.Cast(bot,item,'consume_'..state.itemName,bot) then
                Consumables.Release(bot,PROGRESSION_OWNER,'cast_blocked')
            end
        end
        return owned
    end
    local count,kebabs=S.BuildInventory(bot)
    local name
    -- 第一次六件成装吃一枚；下一件成装到手再次满六件时再吃另一枚，散件不计数。
    if kebabs>0 and count>=6 and S.Now()>=300 and (s.kebabsConsumed or 0)<2 then
        name='item_mushroom_kebab'
    elseif count>=6 and kebabs==0 and (s.kebabsConsumed or 0)>=2 then
        -- 永久槌先腾出一格，补回六件成装后才吸收UFO，保留其持有攻速到最后。
        local index=bot:GetModifierByName('modifier_item_wanbaochui')
        if index and index>=0 and bot:GetModifierStackCount(index)==99
            and not bot:HasModifier('modifier_item_UFO_attack_speed_bonus')
            and Consumables.FindItem(bot,'item_UFO') then name='item_UFO' end
    end
    if name then
        return Consumables.Request(bot,name,PROGRESSION_OWNER,10,S.Now()+18,{kind='entity',target=bot})
    end
    return false
end
function I.Defensive(bot,c)
    if not c.pressured then return false end
    if S.HP(bot)<0.3 and not bot:HasModifier('modifier_item_tsundere_invulnerable')
        and Use(bot,'item_tsundere','lantern_save') then return true end
    if not bot:HasModifier('modifier_item_dragon_star_buff')
        and (bot:IsSilenced() or bot:IsRooted() or S.HP(bot)<0.55 and c.attackers>=1)
        and Use(bot,'item_dragon_star','dispel_pressure') then return true end
    if S.HP(bot)<0.7 and not bot:HasModifier('modifier_item_trinity_active_shield')
        and not bot:HasModifier('modifier_item_esdw_active_shield') then
        if Use(bot,'item_trinity','trinity_shield') or Use(bot,'item_esdw','wheel_shield') then return true end
    end
    return false
end
function I.Mobility(bot,c)
    if not S.MobilityAllowed(bot) then return false end
    local a=S.Item(bot,'item_nb9ball') or S.Item(bot,'item_wanmeitiaoyuezhuangzhi')
    if not S.CanCast(bot,a) then return false end
    -- 服务端牛逼跳GetCastRange可返回99999；按KV基础距离保守选点，不猜测额外施法距离。
    local range=a:GetName()=='item_nb9ball' and S.Special(a,'AbilityCastRange',999) or S.Special(a,'distance',499)
    local point
    if c.serious or c.retreat and c.pressured then
        point=S.EscapePoint(bot,c,range-35)
    elseif c.target and not c.retreat then
        local distance=GetUnitToUnitDistance(bot,c.target)
        if distance>450 and distance<range+220 then
            point=S.Toward(bot:GetLocation(),c.target:GetLocation(),math.min(range-25,distance-180))
            if not S.SafePoint(bot,c,point,false) then point=nil end
        end
    end
    return point~=nil and S.Cast(bot,a,c.retreat and 'jump_escape' or 'jump_position',nil,point)
end
function I.Combat(bot,c)
    local target=c.target
    local close=target and GetUnitToUnitDistance(bot,target)<=bot:GetAttackRange()+100 and not bot:IsDisarmed()
    if target and not c.retreat and not target:IsMagicImmune()
        and not target:HasModifier('modifier_item_third_eyes_debuff') then
        local eye=S.Item(bot,'item_third_eyes')
        if S.Ready(eye) and GetUnitToUnitDistance(bot,target)<=eye:GetCastRange()-20
            and not IsMagicBlocking(target) and S.Cast(bot,eye,'eye_focus',target) then return true end
    end
    if close and Use(bot,'item_horse_green','green_attack') then return true end
    if c.front and (close or c.retreat and c.pressured) and bot:GetMaxHealth()-bot:GetHealth()>180
        and Use(bot,'item_horse_red','red_recovery') then return true end
    return false
end
function I.Comet(bot,c)
    local a=S.Item(bot,'item_horse_king')
    if not S.Ready(a) then return false end
    local w,q=bot:GetAbilityByName(S.W),bot:GetAbilityByName(S.Q)
    local reserve=(q and q:GetManaCost() or 80)+(w and w:GetManaCost() or 110)
    local active=a:GetToggleState()
    local s,now=S.State(bot),S.Now()
    s.comet=s.comet or {lastNeed=-90,lastEscape=-90,lastChange=-90}
    local state=s.comet
    if (c.retreat or c.serious) and c.pressured then state.lastEscape=now end
    local fighting=c.target and GetUnitToUnitDistance(bot,c.target)<(active and 800 or 650)
    -- 自己的前摇锁会短暂切到ROAM；保留逃生意图，目标短暂丢失也不立即关开。
    local need=(fighting and not c.serious) or c.pressured and now-state.lastEscape<1.5
    if need then state.lastNeed=now end
    local want
    if active then
        want=bot:GetMana()>reserve+bot:GetMaxMana()*0.15
            and (need or now-state.lastNeed<1.5 or now-state.lastChange<2)
    else
        want=need and bot:GetMana()>reserve+bot:GetMaxMana()*0.30 and now-state.lastChange>=1.5
    end
    if active~=want and S.Cast(bot,a,want and 'comet_on' or 'comet_off') then
        state.lastChange=now
        return true
    end
    return false
end
function I.Recovery(bot,c)
    -- 输出路线在对线换血间隙开格斗扫把；被英雄打断的回复不拿来贴脸连招。
    local distance=c.damage and 650 or 1000
    local missing=c.damage and 120 or 220
    if not c.pressured and c.nearest>distance and bot:GetMaxHealth()-bot:GetHealth()>missing
        and not bot:HasModifier('modifier_item_horse_red_active') then
        return Use(bot,'item_horse_red','red_idle_recovery')
    end
    return false
end
return I
