local Illusions = require(GetScriptDirectory()..'/THDFuncLib/illusion')
local Profile = require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local C = {}

function C.Visible(unit)
    return unit ~= nil and not unit:IsNull() and unit:CanBeSeen() and unit:IsAlive()
end

function C.HP(unit)
    return unit:GetHealth() / math.max(1, unit:GetMaxHealth())
end

function C.Held(unit)
    return unit:IsStunned() or unit:IsHexed() or unit:IsRooted() or unit:IsChanneling()
end

function C.Attacking(unit)
    local target = unit:GetAttackTarget()
    if C.Visible(target) and target:GetTeam() ~= unit:GetTeam() and not unit:IsDisarmed()
        and GetUnitToUnitDistance(unit, target) <= unit:GetAttackRange() + 160 then
        return target
    end
end

local function HeroLists(bot, global)
    if not global then
        return CachedGetNearbyHeroes(bot,1599,false,BOT_MODE_NONE), CachedGetNearbyHeroes(bot,1599,true,BOT_MODE_NONE)
    end
    -- 远程支援只缓存句柄，血线、位置、视野和交战状态在本轮重新读取。
    local now, cache = GameTime(), bot.lilyMapHeroes
    if not cache or now < cache.at or now - cache.at >= 0.5 then
        cache = {at=now, allies=GetUnitList(UNIT_LIST_ALLIED_HEROES), enemies=GetUnitList(UNIT_LIST_ENEMY_HEROES)}
        bot.lilyMapHeroes = cache
    end
    return cache.allies, cache.enemies
end

local function AllyFight(ally, enemies)
    local nearest, incoming, magic = math.huge, 0, false
    local recent = ally:WasRecentlyDamagedByAnyHero(2.0)
    for _,enemy in ipairs(enemies) do
        local distance = GetUnitToUnitDistance(ally, enemy)
        nearest = math.min(nearest, distance)
        if distance <= enemy:GetAttackRange()+160 and enemy:GetAttackTarget() == ally and not enemy:IsDisarmed() then
            incoming = incoming + ally:GetActualIncomingDamage(enemy:GetAttackDamage(), DAMAGE_TYPE_PHYSICAL)
                * math.max(1, 1.5 / math.max(0.3,enemy:GetSecondsPerAttack()))
        end
    end
    local towerShot = false
    for _,p in ipairs(ally:GetIncomingTrackingProjectiles() or {}) do
        if C.Visible(p.caster) and p.caster:GetTeam() ~= ally:GetTeam() then
            if not p.is_attack then
                magic = true
                local raw = p.ability and type(p.ability.GetAbilityDamage)=='function' and p.ability:GetAbilityDamage() or 0
                incoming = incoming + math.max(70,raw or 0)
            elseif p.caster:IsTower() then
                -- 已经飞出的塔弹计入救援与付血预算，附近没有敌方英雄时也成立。
                towerShot = true
                incoming = incoming + ally:GetActualIncomingDamage(p.caster:GetAttackDamage(), DAMAGE_TYPE_PHYSICAL)
            end
        end
    end
    if recent then incoming = math.max(incoming, ally:GetMaxHealth()*0.10) end
    local target = C.Attacking(ally)
    local fighting = target and target:IsHero() or false
    local pressured = incoming > 0 and (nearest <= 1050 or magic or towerShot)
    -- 全图选点只读队友的当前模式，避免替每名队友运行完整撤退决策。
    local mode = pressured and IsPlayerBot(ally:GetPlayerID()) and ally:GetActiveMode()
    return {nearest=nearest, incoming=incoming, magic=magic, pressured=pressured,
        fighting=fighting, attacking=target, retreat=mode==BOT_MODE_RETREAT or mode==BOT_MODE_EVASIVE_MANEUVERS,
        urgent=pressured and (C.HP(ally)<0.50 or ally:GetHealth()-incoming<0.35*ally:GetMaxHealth())}
end

function C.Read(bot)
    local c = {bot=bot, allies={}, enemies={}, threats={}, fight={}, focus={},
        black=bot:HasModifier('modifier_lily_black'), damage=Profile.GetProfile(bot)=='damage'}
    c.q = bot:GetAbilityByName('ability_thdots_lily01')
    c.w = bot:GetAbilityByName('ability_thdots_lily02')
    c.e = bot:GetAbilityByName('ability_thdots_lily03')
    c.r = bot:GetAbilityByName('ability_thdots_lily04')
    c.ex = bot:GetAbilityByName('ability_thdots_lily05')
    local map = c.r and c.r:GetLevel()>0 and c.r:IsCooldownReady() and not bot:IsSilenced()
    if map then
        local cost=c.r:GetSpecialValueFloat('spell_cost')
        local switch=c.ex and c.ex:IsActivated() and c.ex:IsFullyCastable()
        map=(bot:GetMana()>=cost and (not c.black or switch))
            or (bot:GetHealth()-cost>=bot:GetMaxHealth()*0.30 and (c.black or switch))
    end
    local allies,enemies = HeroLists(bot,map)
    for _,enemy in ipairs(enemies or {}) do
        if C.Visible(enemy) and enemy:IsHero() and enemy:GetTeam()==GetOpposingTeam() then
            c.threats[#c.threats+1] = enemy
            if not enemy:IsInvulnerable() and not Illusions.IsSuspected(enemy) then
                c.enemies[#c.enemies+1] = enemy
            end
        end
    end
    c.allies[1] = bot
    for _,ally in ipairs(allies or {}) do
        if ally~=bot and C.Visible(ally) and ally:GetTeam()==bot:GetTeam() and ally:IsHero()
            and not ally:IsIllusion() and not ally:IsInvulnerable() then
            c.allies[#c.allies+1] = ally
        end
    end
    for _,ally in ipairs(c.allies) do
        local f = AllyFight(ally,c.threats)
        c.fight[ally] = f
        if f.fighting then c.focus[f.attacking]=(c.focus[f.attacking] or 0)+1 end
    end
    c.serious = J.IsSeriouslyRetreating(bot)
    return c
end

return C
