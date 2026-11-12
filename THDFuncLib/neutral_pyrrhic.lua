-- 只估计当前可见的承伤与标记收益；动作仍由neutral_items唯一入口发出。
local Combat=require(GetScriptDirectory()..'/THDFuncLib/combat_estimation')
local P={VERSION='PYRRHIC-MECHANIC-R1'}
local function Special(item,key,fallback)
    local value=item:GetSpecialValueFloat(key)
    return value>0 and value or fallback
end
local function Visible(unit) return unit and not unit:IsNull() and unit:IsAlive() and unit:CanBeSeen() end

local function Log(c,detail,stage)
    local key=detail.reason..':'..tostring(detail.target and detail.target:GetPlayerID() or -1)
    local old=c.bot.THD_PyrrhicLog
    if stage~='order' and old and old.key==key and c.now<old.at+2 then return end
    c.bot.THD_PyrrhicLog={key=key,at=c.now}
    print(string.format('[NeutralPyrrhicUse] revision=%s stage=%s hero=%s reason=%s sources=%d focused=%d recent_sources=%d incoming=%.2f health_budget=%.2f recovery=%.2f alive_time=%.3f accepted=%.2f ratio=%.2f target=%s target_physical=%.3f target_coverage=%.3f expected_damage=%.2f minimum=50 basis=%s coverage=%s fallback=%s time=%.3f evidence=%s',
        P.VERSION,stage,c.bot:GetUnitName(),detail.reason,detail.sources or 0,detail.focused or 0,detail.recentSources or 0,
        detail.incoming or 0,detail.healthBudget or 0,detail.recovery or 0,detail.aliveTime or 0,detail.accepted or 0,
        detail.ratio or 0,detail.target and detail.target:GetUnitName() or 'none',detail.physical or 0,
        detail.targetCoverage or 0,detail.damage or 0,detail.basis or 'not_checked',detail.coverage or 'not_checked',detail.fallback or 'none',c.now,
        stage=='order' and 'action_call_returned_not_effect' or 'estimate_only'))
end

function P.Consider(c,legal)
    if c.phase=='emergency' or c.bot:HasModifier('modifier_item_pyrrhic_cloak') then return end
    local nextCheck=c.bot.THD_PyrrhicNextCheck or -1000
    if c.now<nextCheck and c.now>=nextCheck-0.25 then return end
    c.bot.THD_PyrrhicNextCheck=c.now+0.25
    local duration=Special(c.item,'damage_time',6)
    local ratio=Special(c.item,'damage_pct',60)/100
    local detail={sources=0,focused=0,recentSources=0,ratio=ratio,basis='native_potential',coverage='registered_effects'}
    local sources={}
    for _,enemy in ipairs(c.enemies) do
        -- 接收者始终是自身；来源可以是无法被斗篷标记的魔免敌人。
        if Visible(enemy) then
            local distance=GetUnitToUnitDistance(c.bot,enemy)
            local focused=enemy:GetAttackTarget()==c.bot and distance<enemy:GetAttackRange()+250
            local recent=c.bot:WasRecentlyDamagedByHero(enemy,2.5)
            local weight=focused and 1 or recent and 0.65 or 0
            if focused then detail.focused=detail.focused+1 end
            if recent then detail.recentSources=detail.recentSources+1 end
            if weight>0 then sources[#sources+1]={unit=enemy,weight=weight} end
        end
    end
    for _,tower in ipairs(c.towers) do
        if Visible(tower) and tower:GetAttackTarget()==c.bot then sources[#sources+1]={unit=tower,weight=1} end
    end
    detail.sources=#sources
    if #sources==0 then detail.reason='no_current_pressure';Log(c,detail,'hold');return end
    local native=true
    for _,source in ipairs(sources) do
        local estimate=Combat.EstimateDamage(source.unit,c.bot,{basis='potential',window=duration,damageTypes=DAMAGE_TYPE_ALL})
        if estimate.status~='ok' then native=false;detail.fallback=detail.fallback or estimate.reason
        else source.damage=estimate.damage;if estimate.coverage~='registered_effects' then detail.coverage='partial' end end
    end
    if not native then
        -- 服务不可用时整轮用可见普攻伤害下界；不把Legacy战力分当作伤害量，也不混合两种估算。
        detail.basis='visible_attack_floor';detail.coverage='spells_unknown'
        for _,source in ipairs(sources) do
            source.damage=c.bot:GetActualIncomingDamage(source.unit:GetAttackDamage()*duration/math.max(0.1,source.unit:GetSecondsPerAttack()),DAMAGE_TYPE_PHYSICAL)
        end
    end
    local incoming=0
    for _,source in ipairs(sources) do incoming=incoming+source.damage*source.weight end
    detail.incoming=incoming
    detail.healthBudget=math.max(0,c.bot:GetHealth()-c.bot:GetMaxHealth()*0.05)
    detail.recovery=math.max(0,c.bot:GetHealthRegen())*duration
    local rate=incoming/duration
    detail.aliveTime=rate>0 and math.min(duration,detail.healthBudget/math.max(0.001,rate-detail.recovery/duration)) or 0
    detail.accepted=rate*detail.aliveTime
    local best,bestDamage,bestPreferred,bestPhysical,bestCoverage
    for _,enemy in ipairs(c.enemies) do
        if Visible(enemy) and legal(enemy) and GetUnitToUnitDistance(c.bot,enemy)<=c.range then
            local physical=math.max(0,enemy:GetActualIncomingDamage(100,DAMAGE_TYPE_PHYSICAL)/100)
            local gross=detail.accepted*ratio*physical
            local coverage=gross>0 and math.min(1,enemy:GetHealth()/gross) or 0
            local damage=gross*coverage
            local preferred=enemy==c.target and 2 or enemy:GetAttackTarget()==c.bot and 1 or 0
            if not best or damage>bestDamage+0.01 or (math.abs(damage-bestDamage)<=0.01 and preferred>bestPreferred) then
                best,bestDamage,bestPreferred,bestPhysical,bestCoverage=enemy,damage,preferred,physical,coverage
            end
        end
    end
    detail.target=best;detail.damage=bestDamage or 0;detail.physical=bestPhysical or 0;detail.targetCoverage=bestCoverage or 0
    detail.reason=not best and 'no_legal_mark' or detail.damage<50 and 'low_effective_redirect' or 'effective_damage_redirect'
    Log(c,detail,best and detail.damage>=50 and 'allow' or 'hold')
    if best and detail.damage>=50 then c.pyrrhicDecision=detail;return best end
end

function P.Order(c)
    if c.pyrrhicDecision then Log(c,c.pyrrhicDecision,'order') end
end

return P
