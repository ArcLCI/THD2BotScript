-- 位移用途只给建议：从自身已学技设判断接战距离，不发动作、不接管英雄连招。
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local R={Version='MOBILITY-ROLE-R1'}
local policies={}
local kinds={initiate=true,burst=true,melee=true,backline=true}

local function Has(value,flag) return flag~=nil and bit.band(value,flag)~=0 end
local function Maximum(ability,keys)
    local value=0
    for _,key in ipairs(keys) do value=math.max(value,ability:GetSpecialValueFloat(key)) end
    return value
end
local damageKeys={'damage','min_damage','damage_per_second','damage_per_tick','explosion_damage','light_damage'}
local controlKeys={'stun_duration','stun_time','end_stun_time','root_duration','silence_duration'}
local radiusKeys={'radius','damage_radius','effect_radius','aoe_radius','stun_radius'}

function R.Register(slot,profile,describe)
    assert(type(slot)=='string' and type(profile)=='string' and type(describe)=='function')
    policies[slot]=policies[slot] or {};policies[slot][profile]=describe
end

local function Mechanisms(bot,profile)
    local now=DotaTime()
    local cache=bot.THD_DisplacementMechanisms
    if cache and cache.level==bot:GetLevel() and cache.profile==profile and now>=cache.at and now-cache.at<0.5 then
        return cache.entries
    end
    local entries={}
    -- 只在三件位移中立可用时由调用方进入；半秒缓存技设，冷却/蓝量仍在本轮实时检查。
    for slot=0,23 do
        local ability=bot:GetAbilityInSlot(slot)
        if ability and ability:GetLevel()>0 and not ability:IsPassive() and not ability:IsHidden() then
            local behavior=ability:GetBehavior()
            local noTarget=Has(behavior,ABILITY_BEHAVIOR_NO_TARGET)
            local enemy=Has(ability:GetTargetTeam(),ABILITY_TARGET_TEAM_ENEMY)
            local friendly=Has(ability:GetTargetTeam(),ABILITY_TARGET_TEAM_FRIENDLY)
            local damage=math.max(ability:GetAbilityDamage(),Maximum(ability,damageKeys))
            local control=Maximum(ability,controlKeys)
            -- 伤害类型字段本身不证明有伤害；友方治疗、纯增益和被动不提供入场资格。
            local harmful=(enemy or (noTarget and not friendly)) and (damage>0 or control>0)
            local radius=math.max(ability:GetAOERadius(),Maximum(ability,radiusKeys))
            local range=math.max(0,ability:GetCastRange())
            local close=harmful and radius>=150 and radius<=650 and (noTarget or (range>0 and range<=600))
            entries[#entries+1]={ability=ability,name=ability:GetName(),harmful=harmful,friendly=friendly,
                close=close,reach=noTarget and radius or range,range=range,control=control,
                weight=1+(control>0 and 1 or 0),toggle=Has(behavior,ABILITY_BEHAVIOR_TOGGLE)}
        end
    end
    bot.THD_DisplacementMechanisms={at=now,level=bot:GetLevel(),profile=profile,entries=entries}
    return entries
end

function R.Describe(bot,manaCost)
    local profile=Profile.GetProfile(bot)
    local attackRange=math.max(100,bot:GetAttackRange())
    local closeWeight,farWeight=0,(attackRange>450 and not bot:IsDisarmed()) and 1 or 0
    local reach=attackRange
    local rangeAbility=not bot:IsDisarmed() and 'attack' or 'none'
    local best
    local mana=bot:GetMana()-(manaCost or 0)
    for _,entry in ipairs(Mechanisms(bot,profile)) do
        local ability=entry.ability
        if not ability:IsNull() and not bot:IsSilenced() and not ability:IsHidden() and ability:GetLevel()>0
            and ability:IsFullyCastable() and ability:GetManaCost()<=mana
            and not (entry.toggle and ability:GetToggleState()) then
            if entry.close then
                closeWeight=closeWeight+entry.weight
                if not best or entry.weight>best.weight or (entry.weight==best.weight and entry.reach<best.reach) then best=entry end
            elseif entry.harmful then
                farWeight=farWeight+entry.weight
            end
            if (entry.harmful and not entry.close) or (profile=='support' and entry.friendly) then
                local range=math.min(1200,entry.range)
                if range>reach then reach=range;rangeAbility=entry.name end
            end
        end
    end
    local center=best and (closeWeight>farWeight or (closeWeight==farWeight and profile=='frontline'))
    local result={profile=profile or 'unknown',kind=attackRange<=330 and 'melee' or 'backline',
        reach=reach,reason='attack_and_ready_cast_range',keyAbility=rangeAbility,closeWeight=closeWeight,farWeight=farWeight}
    if center then
        result.kind=best.control>0 and 'initiate' or 'burst'
        result.reach=best.reach;result.keyAbility=best.name;result.reason='ready_close_area_effects'
    end
    -- profile只用于同分倾向；未来专属描述按原版槽位+实际profile注册，不增加隐藏标记。
    local slot=policies[bot:GetUnitName()]
    local describe=slot and (slot[profile] or slot['*'])
    local override=describe and describe(bot,result)
    if override then
        if kinds[override.kind] then result.kind=override.kind end
        if type(override.reach)=='number' and override.reach==override.reach then result.reach=math.max(100,math.min(1200,override.reach)) end
        result.reason=override.reason or 'hero_policy';result.keyAbility=override.keyAbility or result.keyAbility
    end
    result.entry=result.kind=='initiate' or result.kind=='burst'
    result.preferred=result.entry and math.max(100,result.reach*0.7)
        or result.kind=='melee' and math.max(100,attackRange-25) or math.max(350,result.reach*0.85)
    result.minimum=result.kind=='backline' and math.min(450,result.reach*0.6) or 0
    return result
end

function R.Landing(bot,target,point,role,enemies,stops)
    local before=GetUnitToUnitDistance(bot,target)
    local after=GetUnitToLocationDistance(target,point)
    if role.entry then
        if after>role.reach+75 then return nil,'outside_close_effect' end
        return 'entry',role.kind=='initiate' and 'entry_control' or 'entry_burst'
    end
    if before<=role.preferred+150 or after>before-150 then return nil,'no_approach_gain' end
    if role.kind=='backline' then
        -- 后排的进攻位移用于进射程；海豹的两次落地均不能把它送进近身区。
        for _,landing in ipairs(stops or {point}) do
            for _,enemy in ipairs(enemies) do
                if GetUnitToLocationDistance(enemy,landing)<role.minimum then return nil,'backline_spacing' end
            end
        end
        return 'position','position_ranged'
    end
    return 'pursuit','pursuit_melee'
end

return R
