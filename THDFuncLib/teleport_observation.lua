-- 落地后最多8秒的只读观察：攻击执行/关键技能冷却消耗不是命中或伤害证明。
local O = {}
local function Valid(unit) return unit~=nil and not unit:IsNull() and unit:IsAlive() end
local function Token(value) return tostring(value or 'none'):gsub('%s','_') end
local function Flush(bot,s,reason)
    if bot.THD_TPOutcome~=s then return end
    bot.THD_TPOutcome=nil
    print(string.format('[BOT][TPOutcome] revision=%s pid=%d issued=%.3f landed=%.3f time=%.3f reason=%s purpose=%s planned_kind=%s expected_approach=%.3f expected_action=%.3f first_in_range=%.3f first_attack=%.3f first_key_cast=%.3f key_ability=%s cast_evidence=%s start_hp=%.0f min_hp=%.0f sampled_hp_drop=%.0f hero_damage_seen=%s mission=%s mission_phase=%s mission_end=%s mode=%d samples=%d max_gap=%.3f',
        s.revision,bot:GetPlayerID(),s.issued,s.at,DotaTime(),reason,s.purpose,s.kind,s.approach,s.postLanding,
        s.inRange or -1,s.attack or -1,s.cast or -1,s.keyAbility,s.castEvidence or 'none',s.health,s.minHealth,
        s.healthDrop,tostring(s.heroDamage),Token(s.mission and s.mission.missionID),
        Token(s.mission and s.mission.phase),Token(s.missionEnd),bot:GetActiveMode(),s.samples,s.maxGap))
end

function O.Start(bot,state)
    local plan=state.plan
    if not plan.role or plan.action=='travel' then return end
    if bot.THD_TPOutcome then Flush(bot,bot.THD_TPOutcome,'next_arrival') end
    local ability=plan.role.keyAbility and plan.role.keyAbility~='attack' and plan.role.keyAbility~='none'
        and bot:GetAbilityByName(plan.role.keyAbility) or nil
    if ability and ability:IsNull() then ability=nil end
    local now,health=DotaTime(),bot:GetHealth()
    bot.THD_TPOutcome={revision=state.revision,issued=state.issuedAt,at=now,nextAt=now,lastAt=now,
        purpose=plan.purpose,kind=plan.kind,approach=plan.approachTime or -1,postLanding=plan.postLandingTime or -1,
        focus=plan.focusTarget,range=plan.actionRange or 0,mission=plan.context.mission,
        keyAbility=plan.role.keyAbility,ability=ability,cooldown=ability and ability:GetCooldownTimeRemaining() or 0,
        attackClock=bot:GetLastAttackTime(),attackTarget=bot:GetAttackTarget(),
        health=health,minHealth=health,lastHealth=health,healthDrop=0,
        samples=0,maxGap=0,heroDamage=false}
end

function O.MissionEnded(bot,mission,reason)
    local s=bot and bot.THD_TPOutcome
    if s and mission and s.mission==mission and DotaTime()<=s.at+8 then s.missionEnd=reason end
end

function O.Pump(bot)
    if not bot or bot~=GetBot() or bot:IsNull() then return end
    local s=bot.THD_TPOutcome
    if not s then return end
    local now=DotaTime()
    if now<s.at then bot.THD_TPOutcome=nil;return end
    if now<s.nextAt then return end
    s.nextAt=now+0.2
    s.maxGap=math.max(s.maxGap,now-s.lastAt);s.lastAt=now
    -- 回调迟到时不把窗口外的动作/死亡归入8秒结果，保留采样缺口供复盘判断。
    if now>s.at+8 then Flush(bot,s,now<=s.at+8.4 and 'window_complete' or 'sampling_gap');return end
    s.samples=s.samples+1
    local health=bot:GetHealth()
    s.minHealth=math.min(s.minHealth,health)
    s.healthDrop=s.healthDrop+math.max(0,s.lastHealth-health);s.lastHealth=health
    if not bot:IsAlive() then Flush(bot,s,'owner_dead');return end
    s.heroDamage=s.heroDamage or bot:WasRecentlyDamagedByAnyHero(0.3)
    local elapsed=now-s.at
    local focus=s.focus
    local inRange=Valid(focus) and focus:CanBeSeen() and GetUnitToUnitDistance(bot,focus)<=s.range+75
    if inRange and not s.inRange then s.inRange=elapsed end
    local attackClock=bot:GetLastAttackTime()
    local target=bot:GetAttackTarget()
    -- 目标在相邻采样中一致才关联攻击时钟，避免把刚切换目标前的攻击记到新目标上。
    if attackClock>s.attackClock and target==s.attackTarget and not s.attack and Valid(target) and target:CanBeSeen()
        and target:IsHero() and target:GetTeam()~=bot:GetTeam() then s.attack=elapsed end
    s.attackClock,s.attackTarget=attackClock,target
    local ability=s.ability
    if ability and not ability:IsNull() then
        local cooldown=ability:GetCooldownTimeRemaining()
        if not s.cast and inRange and cooldown>s.cooldown+0.05 then
            s.cast=elapsed;s.castEvidence='key_cooldown_consumed_in_range'
        end
        s.cooldown=cooldown
    end
    if elapsed>=8 then Flush(bot,s,'window_complete') end
end

return O
