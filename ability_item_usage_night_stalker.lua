require(GetScriptDirectory()..'/thd2_item_usage')
local Items = require(GetScriptDirectory()..'/THDFuncLib/generic_items')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Profile = require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Traits = require(GetScriptDirectory()..'/THDFuncLib/hero_counterplay_traits')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Charge = require(GetScriptDirectory()..'/THDFuncLib/heroes/mystia/mystia_charge')
local Towers = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')

local function Ready(a)
    return a and a:IsFullyCastable()
end

local function Item(bot, name)
    if bot:IsMuted() then return nil end
    local a = IsItemAvailable(name)
    if Ready(a) then return a end
end

local function Radius(a, base)
    -- Q/R 打击使用游戏的 range 特殊值，不把施法距离当作作用半径。
    return math.max(a:GetSpecialValueInt('range'), a:GetAOERadius(), base)
end

local function Cast(bot, a, reason, target, point)
    local method
    if point then
        method = 'Action_UseAbilityOnLocation'
        bot:Action_UseAbilityOnLocation(a, point)
    elseif target then
        method = 'Action_UseAbilityOnEntity'
        bot:Action_UseAbilityOnEntity(a, target)
    else
        method = 'Action_UseAbility'
        bot:Action_UseAbility(a)
    end
    Actions.Protect(bot, a, math.max(0.12, a:GetCastPoint()))
    if Trace.ENABLED then
        pcall(Trace.FinalSite, bot, a, 'mystia:'..reason, method, point or target, nil, reason)
    end
    return true
end

local function CastingSpell(enemy)
    if not (enemy:IsChanneling() or enemy:IsCastingAbility()) then return false end
    local a = enemy:GetCurrentActiveAbility()
    return a ~= nil and not a:IsItem()
end

local function FollowUp(allies, target)
    for _, ally in ipairs(allies) do
        if ally ~= GetBot() and ally:IsAlive() and not ally:IsIllusion() and not ally:IsStunned()
            and not ally:IsDisarmed() and not ally:IsChanneling()
            and (ally:GetAttackTarget() == target
                or (GetUnitToUnitDistance(ally, target) <= ally:GetAttackRange()+350
                    and ally:IsFacingLocation(target:GetLocation(),55))) then return true end
    end
    return false
end

local function TowerPressure(bot, allies, wRange, rRange)
    -- W 看光环内的实际输出者，R 看塔自身是否在范围内并仍在威胁友军。
    local push, threat = false,false
    for _, tower in ipairs(bot:GetNearbyTowers(1599,true)) do
        if tower:CanBeSeen() and tower:IsAlive() and not tower:IsInvulnerable()
            and not tower:IsAttackImmune() and not tower:HasModifier('modifier_fountain_glyph') then
            local attackers = bot:GetAttackTarget() == tower
            if attackers then push = true end
            for _, ally in ipairs(allies) do
                if ally:GetAttackTarget() == tower then
                    attackers = true
                    if GetUnitToUnitDistance(bot,ally) <= wRange then push = true end
                end
            end
            if not push or not attackers then
                for _, creep in ipairs(bot:GetNearbyLaneCreeps(1599,false)) do
                    if creep:GetAttackTarget() == tower then
                        attackers = true
                        if GetUnitToUnitDistance(bot,creep) <= wRange then push = true; break end
                    end
                end
            end
            if attackers and GetUnitToUnitDistance(bot,tower) <= rRange then
                local victim = tower:GetAttackTarget()
                if victim and victim:GetTeam() == bot:GetTeam()
                    and not tower:HasModifier('modifier_mystia04_toother') then threat = true end
            end
        end
    end
    return push, threat
end

local function UnderTower(bot, point)
    for _, tower in ipairs(Towers.Observe(bot,'mystia').towers) do
        if (tower.center-point):Length2D() <= tower.attackRange+80 then return true end
    end
    return false
end

local function Jump(bot, item, target, reach, enemies, allies, escape)
    if not item or bot:IsRooted() or IsYugi04NoDisplacementActive(bot) then return false end
    local base = item:GetSpecialValueInt(item:GetName() == 'item_nb9ball' and 'AbilityCastRange' or 'distance')
    -- 跳跃物品的服务端 GetCastRange 返回哨兵值。用定长普通技能读得到的射程增量，读不到时按基础距离。
    local q = bot:GetAbilityByName('ability_thdots_mystia01')
    local range = base + math.max(0, q:GetCastRange()-600)
    local destination = escape and J.GetTeamFountain() or target:GetLocation()
    local distance = GetUnitToLocationDistance(bot,destination)
    local travel = escape and math.min(range,distance) or distance-reach
    if travel < 220 or travel > range then return false end
    local point = J.GetLocationTowardDistanceLocation(bot,destination,travel)
    if not IsLocationPassable(point) or UnderTower(bot,point) then return false end
    if escape then
        local before, after = math.huge, math.huge
        for _, enemy in ipairs(enemies) do
            before = math.min(before,GetUnitToUnitDistance(bot,enemy))
            after = math.min(after,GetUnitToLocationDistance(enemy,point))
        end
        if after < before+120 then return false end
    else
        if not IsLocationVisible(point) then return false end
        local attackers, support = 0,1
        for _, enemy in ipairs(enemies) do
            if GetUnitToLocationDistance(enemy,point) <= 650 then attackers = attackers+1 end
        end
        for _, ally in ipairs(allies) do
            if ally~=bot and not ally:IsIllusion() and GetUnitToLocationDistance(ally,point)<=650 then support=support+1 end
        end
        if attackers > support then return false end
    end
    return Cast(bot,item,escape and 'jump_escape' or 'jump_entry',nil,point)
end

local function CombatContext(bot, visible, allies, physical, exLevel, qRange, rRange)
    local c = {nearR=0, followers=false, pressured=false, rescue=false, score=-math.huge}
    local current = J.GetProperTarget(bot)
    local attackRange = bot:GetAttackRange()+75
    c.enemies = {}
    for _, enemy in ipairs(visible) do
        local distance = GetUnitToUnitDistance(bot,enemy)
        local victim = enemy:GetAttackTarget()
        local suspected = IsPossibleIllusion(enemy)
        if distance < 850 and (victim == bot or bot:WasRecentlyDamagedByHero(enemy,1.5)) then
            c.pressured = true
            if not suspected and enemy:GetLevel() > exLevel then c.outlevelled = true end
        end
        if not suspected and enemy:IsAlive() then c.enemies[#c.enemies+1] = enemy end
        if distance <= rRange and not enemy:IsMagicImmune() and not enemy:IsInvulnerable()
            and victim and victim ~= bot and victim:GetTeam() == bot:GetTeam() and victim:IsHero()
            and victim:GetHealth() < victim:GetMaxHealth()*0.52 and victim:WasRecentlyDamagedByHero(enemy,2) then
            c.rescue = true
        end
    end
    for _, enemy in ipairs(c.enemies) do
        local distance = GetUnitToUnitDistance(bot,enemy)
        if not enemy:IsInvulnerable() and not enemy:IsMagicImmune() then
            if distance <= rRange then
                c.nearR = c.nearR+1
            end
            if distance <= qRange and CastingSpell(enemy) then c.interrupt = true end
        end
        if not enemy:IsInvulnerable() and ((physical and not enemy:IsAttackImmune())
            or (not physical and not enemy:IsMagicImmune())) then
            local score = -distance + (current == enemy and 180 or 0)
            if physical then
                if distance <= attackRange then score = score+430 end
                if exLevel > enemy:GetLevel() then score = score+260 end
            else
                local traits = Traits[enemy:GetUnitName()]
                score = score+300*(traits and traits.spell or 0)
                if CastingSpell(enemy) then score = score+400 end
            end
            if score > c.score then
                c.target, c.distance, c.score = enemy, distance, score
            end
        end
    end
    if c.target then c.followers = FollowUp(allies,c.target) end
    return c
end

local function CanChainQ(bot, q, enemy)
    local damage = q:GetSpecialValueInt('damage') + bot:GetAttributeValue(ATTRIBUTE_AGILITY)*q:GetSpecialValueFloat('agility_bonus')
    return J.CanKillTarget(enemy,damage*(1+bot:GetSpellAmp()),DAMAGE_TYPE_MAGICAL)
        or Control.Evaluate(enemy,{ability=q,dimension='casting',impactDelay=q:GetCastPoint()}).decision == 'ALLOW'
end

local function TryCombat(bot)
    local q = bot:GetAbilityByName('ability_thdots_mystia01')
    local w = bot:GetAbilityByName('ability_thdots_mystia02')
    local r = bot:GetAbilityByName('ability_thdots_mystia04')
    local ex = bot:GetAbilityByName('ability_thdots_mystiaex')
    if not q or not w or not r or not ex then return false end
    local physical = (Profile.GetProfile(bot) or bot.THD_MystiaPurchaseProfile) == Profile.DAMAGE
    local silence = bot:IsSilenced()
    local canQ,canW,canR,canFly = not silence and Ready(q),not silence and Ready(w),not silence and Ready(r),not silence and Ready(ex)
    local qRange,rRange = Radius(q,600),Radius(r,800)
    local jump = Item(bot,'item_nb9ball') or Item(bot,'item_wanmeitiaoyuezhuangzhi')
    local visible = CachedGetNearbyHeroes(bot,jump and 2000 or math.max(qRange,rRange,1200),true,BOT_MODE_NONE)
    local allies = CachedGetNearbyHeroes(bot,1599,false,BOT_MODE_NONE)
    local flyLeft = GetModifierTimeLeft(bot,'modifier_mystiaEx_fly')
    local scepter = bot:HasScepter()
    local level = bot:GetLevel() + ((scepter and flyLeft > 0) and 1 or 0)
    local c = CombatContext(bot,visible,allies,physical,level,qRange,rRange)
    local enemies = c.enemies
    local target = c.target
    local retreat = J.IsRetreating(bot) or (c.outlevelled and c.pressured and not c.followers)
    local fighting = target and not retreat and (J.IsGoingOnSomeone(bot) or bot:GetAttackTarget()==target)
    local shield = Item(bot,'item_trinity') or Item(bot,'item_esdw')
    local covered = bot:HasModifier('modifier_item_trinity_active_shield') or bot:HasModifier('modifier_item_esdw_active_shield')
    local wActive = GetModifierTimeLeft(bot,'modifier_ability_thdots_mystia02_caster') > 0.45
    if canQ and c.interrupt then return Cast(bot,q,'interrupt') end
    if canR and (c.rescue or (c.nearR > 0 and retreat and c.pressured)) then return Cast(bot,r,'rescue') end
    if shield and not covered and (c.pressured or (target and c.distance <= 800 and CastingSpell(target))) then
        return Cast(bot,shield,'shield')
    end
    if retreat then
        if c.pressured and Jump(bot,jump,nil,0,visible,allies,true) then return true end
        if c.pressured and canFly and flyLeft < 0.5 and (J.IsRetreating(bot) or bot:IsFacingLocation(J.GetTeamFountain(),60)) then
            return Cast(bot,ex,'escape_flight')
        end
        if #visible > 0 and canW and not wActive then return Cast(bot,w,'escape_speed') end
    end

    if canQ then
        for _, enemy in ipairs(enemies) do
            if not enemy:IsMagicImmune() and not enemy:IsInvulnerable() and GetUnitToUnitDistance(bot,enemy)<=qRange
                and CanChainQ(bot,q,enemy) then return Cast(bot,q,'silence') end
        end
    end
    local push, towerThreat = false,false
    if not retreat and (canW or canR) then push,towerThreat = TowerPressure(bot,allies,w:GetSpecialValueInt('range'),rRange) end
    if canR and towerThreat then return Cast(bot,r,'tower_cover') end
    if canR and fighting and c.distance<=rRange and not target:IsMagicImmune() then
        local refresh = scepter and q:GetCooldownTimeRemaining()>2
            and bot:GetMana() >= r:GetManaCost()+q:GetManaCost()
        local silenceLeft = math.max(GetModifierTimeLeft(target,'modifier_mystia01'),GetModifierTimeLeft(target,'modifier_mystia02'))
        local nextSilence = refresh and c.distance <= qRange and silenceLeft > 0 and silenceLeft < 1.1
        if c.nearR >= 2 or (c.followers and c.distance>bot:GetAttackRange())
            or (nextSilence and (c.followers or (not c.outlevelled and GetHP(bot)>0.5))) then
            return Cast(bot,r,'fight_darkness')
        end
    end
    local attackTarget = bot:GetAttackTarget()
    local farming = attackTarget and attackTarget:CanBeSeen() and attackTarget:GetTeam()==TEAM_NEUTRAL
        and level > attackTarget:GetLevel()*(attackTarget:IsAncientCreep() and 2 or 1)
    if canW and not wActive and (push or (fighting and c.distance<=1000) or (not retreat and farming and #visible==0)) then
        return Cast(bot,w,push and 'push_speed' or 'attack_speed')
    end
    if fighting then
        local contact = bot:GetAttackRange()+65
        -- 多人火力下只凭正在生效的盾贴身；护盾破裂后的下一轮重新评估。
        local exposed = c.pressured and #enemies >= 2
        local canEnter = not c.outlevelled and GetHP(bot)>0.45 and (#enemies<=1 or c.followers)
            and (not exposed or covered)
        if jump and canEnter then
            local reach = physical and contact or qRange-70
            if (physical or (canQ and c.followers and not target:IsSilenced()))
                and c.distance > (physical and contact+150 or qRange)
                and Jump(bot,jump,target,reach,visible,allies,false) then return true end
        end
        -- 飞行中的槌等级 +1 只在同级门槛或实际追击收益足够时使用。
        if canFly and flyLeft<0.5 and canEnter and c.distance<=850
            and ((scepter and target:GetLevel()==bot:GetLevel()) or c.distance>contact+100)
            and not UnderTower(bot,target:GetLocation()) then return Cast(bot,ex,'attack_flight') end
        -- 只向当前攻击模式提供可持续接触的目标，普攻与移动仍由模式执行。
        if (not exposed or covered) and bot:GetActiveMode()==BOT_MODE_ATTACK and c.distance<=contact and bot:GetTarget()~=target then
            bot:SetTarget(target)
        end
    end
    local root = Item(bot,'item_morenjingjuan') or Item(bot,'item_tentacle')
    if root then
        local desire, victim = ConsiderItemRoot(root)
        if desire>0 and victim and GetUnitToUnitDistance(bot,victim)<=root:GetCastRange() then
            return Cast(bot,root,'hold_target',victim)
        end
    end
    local blade = Item(bot,'item_yuetufensuijvren')
    if blade and fighting and not bot:IsRooted() and not IsYugi04NoDisplacementActive(bot)
        and not target:IsAttackImmune() and not target:IsMagicImmune()
        and c.distance <= blade:GetCastRange() and not c.outlevelled and not UnderTower(bot,target:GetLocation())
        and (c.followers or #enemies==1) and (not c.pressured or #enemies<=1 or covered)
        and not target:IsStunned() then return Charge.Request(bot,blade,target) end
    local speed = Item(bot,'item_bone_flute') or Item(bot,'item_mystia_wings')
    if speed and (c.rescue or ConsiderItemSpeed(speed)>0) then return Cast(bot,speed,'team_speed') end
    local horse = Item(bot,'item_horse_king')
    if horse and ConsiderItemHorseKing(horse)>0 then return Cast(bot,horse,'comet_toggle') end
    local red = Item(bot,'item_horse_red')
    if red and ConsiderItemHorseRed(red)>0 then return Cast(bot,red,'recover') end
    return false
end

function AbilityUsageThink()
    local bot = GetBot()
    if not bot or not bot:IsAlive() or Actions.Protected(bot) then return end
    if ConsiderNeutralEmergencyItems(bot,nil,false) then return end
    if not IsBotAwake(bot) or J.CanNotUseAction(bot) then return end
    if TryCombat(bot) or ConsiderNeutralItems() then return end
    ConsiderSharedCounterplayItems()
end

function ItemUsageThink()
    -- 显式保留通用 TP/消耗品和紧急中立回调，只在夜雀动作已提交时让出。
    local bot = GetBot()
    if not bot or not bot:IsAlive() or Actions.Protected(bot) then return end
    Items.Think(bot)
end

function AbilityLevelUpThink()
    -- 特殊模式按出生定位负责 1–30 级加点。
end
