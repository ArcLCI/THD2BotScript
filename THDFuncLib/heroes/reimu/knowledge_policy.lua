-- 灵梦知识候选执行器。只接收已生成参数；没有在线检索、采购进度或全局信息访问。
local P = {}
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Inventory = require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local names = {
    q='ability_dota2x_reimu01', w='ability_dota2x_reimu02', e='ability_dota2x_reimu03',
    r='ability_dota2x_reimu04', ex='ability_dota2x_reimuEx',
}
local handlers = {}

local function Valid(unit)
    return unit~=nil and not unit:IsNull() and unit:IsAlive() and unit:CanBeSeen()
end

local function Enemy(unit)
    return Valid(unit) and unit:IsHero() and unit:GetTeam()~=GetTeam()
        and not IsPossibleIllusion(unit) and not unit:IsInvulnerable()
end

local function HP(unit) return unit:GetHealth()/math.max(1,unit:GetMaxHealth()) end
local function Range(bot, ability, target)
    return Valid(target) and GetUnitToUnitDistance(bot,target)<=ability:GetCastRange()
end

local function Ready(bot, ability)
    if ability==nil or ability:IsNull() or ability:IsHidden() or not ability:IsActivated() or not ability:IsFullyCastable()
    or bot:IsStunned() or bot:IsHexed() or bot:IsChanneling() then return false end
    if ability:IsItem() then return not bot:IsMuted() and Inventory.IsBackpackReady(bot,ability) end
    return not bot:IsSilenced() and ability:GetLevel()>0
end

local function Item(c, name)
    -- 只观察物品，不移背包、不出售、不创建第二套物品调度。
    for slot=0,5 do
        local item=c.bot:GetItemInSlot(slot)
        if item and item:GetName()==name and Ready(c.bot,item) then return item end
    end
    return nil
end

local function Candidate(ability, kind, target)
    return {ability=ability,kind=kind,target=target}
end

local function Has(unit, modifier)
    return Valid(unit) and SafeHasModifier(unit,modifier)
end

local function PhysicalAttackers(c, ally)
    local n=0
    for _,enemy in ipairs(c.enemies) do
        if Valid(enemy) and enemy:GetAttackTarget()==ally
        and GetUnitToUnitDistance(enemy,ally)<=enemy:GetAttackRange()+c.params.attack_reach_margin then n=n+1 end
    end
    for _,tower in ipairs(c.towers) do
        if Valid(tower) and tower:GetAttackTarget()==ally
        and GetUnitToUnitDistance(tower,ally)<=tower:GetAttackRange()+c.params.attack_reach_margin then n=n+1 end
    end
    return n
end

local function MagicThreat(c, ally)
    -- 只读可见正在施法者的技能类型；不查敌方冷却，不把受伤历史当成魔法伤害证据。
    for _,enemy in ipairs(c.enemies) do
        if Enemy(enemy) and (enemy:IsUsingAbility() or enemy:IsChanneling()) then
            local ability=enemy:GetCurrentActiveAbility()
            if ability and ability:GetDamageType()==DAMAGE_TYPE_MAGICAL
            and GetUnitToUnitDistance(enemy,ally)<=math.max(ability:GetCastRange(),ability:GetAOERadius())+c.params.magic_reach_margin then
                return true
            end
        end
    end
    return false
end

local function ECast(c, target)
    local e=c.abilities.e
    if not Ready(c.bot,e) or not Range(c.bot,e,target) then return nil end
    if c.bot:HasScepter() then return Candidate(e,'location',target:GetLocation()) end
    return Candidate(e,'entity',target)
end

local function OffensiveTarget(c, ability)
    local t=c.target
    if not Enemy(t) or not Range(c.bot,ability,t) or t:IsMagicImmune() then return nil end
    return t
end

local function CanSpend(c, ability)
    -- 普通输出保留一次E；额外保留R由路线决定，急救和打断不走此预算。
    local e,r=c.abilities.e,c.abilities.r
    local reserve=0
    if e and e:GetLevel()>0 and e~=ability and e:IsCooldownReady() then reserve=reserve+e:GetManaCost() end
    if c.params.reserve_ultimate and r and r:GetLevel()>0 and r~=ability and r:IsCooldownReady() then reserve=reserve+r:GetManaCost() end
    return c.bot:GetMana()-ability:GetManaCost()>=reserve
end

local function Followup(c)
    for _,ally in ipairs(c.allies) do
        if ally~=c.bot and Valid(ally) and GetUnitToUnitDistance(ally,c.target)<=c.params.followup_radius
        and ally:GetAttackTarget()==c.target then return true end
    end
    return c.params.solo_offense
end

local function ReserveE(c)
    -- 有可见物理压力时提前留E；不把敌方未暴露的技能/CD当作已知威胁。
    for _,ally in ipairs(c.allies) do
        if Valid(ally) and not ally:IsIllusion() and HP(ally)<=c.params.reserve_e_hp
        and PhysicalAttackers(c,ally)>0 and not Has(ally,'modifier_ability_dota2x_reimu03_ally') then return true end
    end
    return false
end

local function StableTarget(c,target)
    return target:IsStunned() or target:IsRooted()
        or Has(target,'modifier_item_morenjingjuan_antiblink')
        or target:GetMovementDirectionStability()>=c.params.prediction_stability
end

handlers.dispel_self = function(c)
    local a=Item(c,'item_dragon_star')
    if a and not Has(c.bot,'modifier_item_dragon_star_buff')
    and (c.bot:IsSilenced() or c.bot:IsRooted() or
        (PhysicalAttackers(c,c.bot)>0 and HP(c.bot)<c.params.self_defense_hp)) then
        return Candidate(a,'none')
    end
end

handlers.shield_self = function(c)
    if not c.bot:WasRecentlyDamagedByAnyHero(c.params.recent_damage_seconds)
    and PhysicalAttackers(c,c.bot)==0 then return nil end
    if HP(c.bot)>c.params.self_defense_hp then return nil end
    local a=Item(c,'item_trinity') or Item(c,'item_esdw')
    if a and not Has(c.bot,'modifier_item_esdw_active_shield')
    and not Has(c.bot,'modifier_item_trinity_active_shield') then return Candidate(a,'none') end
end

handlers.component_rescue = function(c)
    -- 中间组件也有明确用途；护士人偶会在稍后扣血，只用于眼前致命压力。
    local a=Item(c,'item_ghost_balloon')
    if a then
        for _,ally in ipairs(c.allies) do
            if Valid(ally) and not ally:IsIllusion() and Range(c.bot,a,ally)
            and HP(ally)<=c.params.save_hp and PhysicalAttackers(c,ally)>0
            and not Has(ally,'modifier_item_ghost_balloon_active')
            and not Has(ally,'modifier_ability_dota2x_reimu03_ally') then return Candidate(a,'entity',ally) end
        end
    end
    a=Item(c,'item_doctor_doll')
    if a and HP(c.bot)<=c.params.component_emergency_hp
    and c.bot:WasRecentlyDamagedByAnyHero(c.params.recent_damage_seconds)
    and not Has(c.bot,'modifier_item_doctor_doll_aid_decline_health_delay')
    and not Has(c.bot,'modifier_item_doctor_doll_aid_decline_health') then return Candidate(a,'none') end
end

handlers.save_physical = function(c)
    local e=c.abilities.e
    if not Ready(c.bot,e) then return nil end
    local best,score=nil,-1
    for _,ally in ipairs(c.allies) do
        if Valid(ally) and not ally:IsIllusion() and Range(c.bot,e,ally)
        and not Has(ally,'modifier_ability_dota2x_reimu03_ally') then
            local attackers=PhysicalAttackers(c,ally)
            if attackers>0 and (HP(ally)<=c.params.save_hp or attackers>=c.params.save_attackers) then
                local value=attackers+(1-HP(ally))
                if value>score then best,score=ally,value end
            end
        end
    end
    if best then return ECast(c,best) end
end

handlers.interrupt = function(c)
    local e=c.abilities.e
    if not Ready(c.bot,e) then return nil end
    for _,enemy in ipairs(c.enemies) do
        if Enemy(enemy) and enemy:IsChanneling() and not enemy:IsMagicImmune()
        and Range(c.bot,e,enemy) and not enemy:IsSilenced() then return ECast(c,enemy) end
    end
end

handlers.save_magic = function(c)
    local r=c.abilities.r
    if not Ready(c.bot,r) then return nil end
    local radius=r:GetSpecialValueInt('radius')
    for _,ally in ipairs(c.allies) do
        if Valid(ally) and not ally:IsMagicImmune() and HP(ally)<=c.params.magic_save_hp
        and GetUnitToUnitDistance(c.bot,ally)<=radius and MagicThreat(c,ally) then
            return Candidate(r,'none')
        end
    end
end

handlers.team_umbrella = function(c)
    local a=Item(c,'item_flower_umbrella')
    if not a then return nil end
    local count=0
    for _,ally in ipairs(c.allies) do
        if Valid(ally) and GetUnitToUnitDistance(c.bot,ally)<=a:GetSpecialValueInt('aura_radius')
        and PhysicalAttackers(c,ally)>0 and not Has(ally,'modifier_ability_dota2x_reimu03_ally')
        and not Has(ally,'modifier_item_flower_umbrella_spellstart_buff') then count=count+1 end
    end
    if count>=c.params.umbrella_targets then return Candidate(a,'none') end
end

handlers.retreat_control = function(c)
    if not c.retreat then return nil end
    local e=c.abilities.e
    if not Ready(c.bot,e) then return nil end
    for _,enemy in ipairs(c.enemies) do
        if Enemy(enemy) and Range(c.bot,e,enemy) and not enemy:IsMagicImmune() and not enemy:IsSilenced()
        and c.bot:WasRecentlyDamagedByHero(enemy,c.params.recent_damage_seconds) then return ECast(c,enemy) end
    end
end

handlers.root_setup = function(c)
    if not c.engage or not Enemy(c.target) or not Followup(c) then return nil end
    local a=Item(c,'item_morenjingjuan') or Item(c,'item_tentacle')
    if not a then return nil end
    local target=OffensiveTarget(c,a)
    if not target or Has(target,'modifier_item_morenjingjuan_antiblink') then return nil end
    -- 经卷当前Lua未钳制负法力差，不能为了攻速对更高蓝上限的目标强开。
    if a:GetName()=='item_morenjingjuan' and c.bot:GetMaxMana()<target:GetMaxMana() then return nil end
    local delay=a:GetCastPoint()
    if a:GetName()=='item_tentacle' then delay=delay+GetUnitToUnitDistance(c.bot,target)/1200 end
    if Control.Evaluate(target,{ability=a,dimension='movement',impactDelay=delay}).decision=='ALLOW' then
        return Candidate(a,'entity',target)
    end
end

handlers.enemy_seal = function(c)
    local e=c.abilities.e
    if not c.engage or not Ready(c.bot,e) or not CanSpend(c,e) or ReserveE(c) then return nil end
    local target=OffensiveTarget(c,e)
    if not target or not Followup(c) or Has(target,'modifier_ability_dota2x_reimu03_enemy') then return nil end
    if c.params.e_for_damage then
        -- 转伤必须有可立即跟进的Q；沉默不限制移动，也不保证W六弹命中。
        local q=c.abilities.q
        if not Ready(c.bot,q) or not Range(c.bot,q,target) or not StableTarget(c,target)
        or c.bot:GetMana()<e:GetManaCost()+q:GetManaCost() then return nil end
    elseif not target:IsUsingAbility() then
        -- 支援路线普通进攻只为眼前施法威胁用E；持续施法打断另有高优先级规则。
        return nil
    end
    if Control.Evaluate(target,{ability=e,dimension='casting',impactDelay=e:GetCastPoint()}).decision=='ALLOW' then
        return ECast(c,target)
    end
end

handlers.damage_field = function(c)
    local a=Item(c,'item_zaiezhizhurenxing') or Item(c,'item_jiao_shou')
    if not c.engage or not a or not Enemy(c.target) then return nil end
    local target=OffensiveTarget(c,a)
    if target and not Has(target,'modifier_item_zaiezhizhurenxing_play_debuff')
    and not Has(target,'modifier_item_jiao_shou_play_debuff') then
        return Candidate(a,'location',target:GetLocation())
    end
end

handlers.team_field = function(c)
    local r=c.abilities.r
    if not c.engage or not Ready(c.bot,r) or not CanSpend(c,r) then return nil end
    local n=0
    for _,enemy in ipairs(c.enemies) do
        if Enemy(enemy) and GetUnitToUnitDistance(c.bot,enemy)<=r:GetSpecialValueInt('radius') then n=n+1 end
    end
    if n>=c.params.ultimate_targets then return Candidate(r,'none') end
end

handlers.q_combat = function(c)
    local q=c.abilities.q
    if not Ready(c.bot,q) or not CanSpend(c,q) or (not c.engage and not c.retreat) then return nil end
    local target=OffensiveTarget(c,q)
    if not target then return nil end
    if not c.retreat and not StableTarget(c,target) then return nil end
    local location=target:GetLocation()
    if not target:IsStunned() and not target:IsRooted() and target:GetMovementDirectionStability()>=c.params.prediction_stability then
        location=target:GetExtrapolatedLocation(c.params.q_first_impact)
    end
    if GetUnitToLocationDistance(c.bot,location)<=q:GetCastRange() then return Candidate(q,'location',location) end
end

handlers.lane_harass = function(c)
    local q=c.abilities.q
    if not c.lane or c.retreat or not Ready(c.bot,q) or not CanSpend(c,q)
    or HP(c.bot)<c.params.lane_hp or #c.enemies>#c.allies then return nil end
    local target=OffensiveTarget(c,q)
    -- 不为消耗发移动/追击命令；只用当前射程内的稳定或受控目标。
    if target and (target:IsStunned() or target:IsRooted()
    or target:GetMovementDirectionStability()>=c.params.prediction_stability) then
        local location=target:GetExtrapolatedLocation(c.params.q_first_impact)
        if GetUnitToLocationDistance(c.bot,location)<=q:GetCastRange() then return Candidate(q,'location',location) end
    end
end

handlers.w_combat = function(c)
    local w=c.abilities.w
    if not Ready(c.bot,w) or not CanSpend(c,w) or (not c.engage and not c.retreat) then return nil end
    if not Enemy(c.target) or GetUnitToUnitDistance(c.bot,c.target)>w:GetSpecialValueInt('follow_radius') then return nil end
    local creeps=c.bot:GetNearbyCreeps(w:GetSpecialValueInt('follow_radius'),true)
    for _,creep in ipairs(creeps) do
        if Valid(creep) and GetUnitToUnitDistance(c.bot,creep)<GetUnitToUnitDistance(c.bot,c.target)
        and not c.retreat then return nil end
    end
    return Candidate(w,'none')
end

handlers.e_window = function(c)
    -- 已观察到E后先兑现伤害；不再插入控制/易伤物品，不创建跨模式长锁。
    if not c.params.e_for_damage or not c.engage or not Enemy(c.target)
    or not Has(c.target,'modifier_ability_dota2x_reimu03_enemy') then return nil end
    local index=c.target:GetModifierByName('modifier_ability_dota2x_reimu03_enemy')
    if index==nil or index<0 then return nil end
    local remaining=c.target:GetModifierRemainingDuration(index)
    if remaining==nil or remaining<c.params.q_first_impact then return nil end
    return handlers.q_combat(c) or handlers.w_combat(c) or handlers.team_field(c)
end

handlers.ex_window = function(c)
    local ex=c.abilities.ex
    if not Ready(c.bot,ex) or (not c.engage and not c.retreat) then return nil end
    local index=c.bot:GetModifierByName('modifier_ability_dota2x_reimuEx_buff')
    if index>=0 and c.bot:GetModifierStackCount(index)==20 then return Candidate(ex,'none') end
end

handlers.farm_q = function(c)
    local q=c.abilities.q
    if not Ready(c.bot,q) or not CanSpend(c,q) or c.retreat or #c.enemies>0 then return nil end
    local mode=c.bot:GetActiveMode()
    if mode~=BOT_MODE_FARM and mode~=BOT_MODE_PUSH_TOWER_TOP and mode~=BOT_MODE_PUSH_TOWER_MID
    and mode~=BOT_MODE_PUSH_TOWER_BOT and mode~=BOT_MODE_DEFEND_TOWER_TOP
    and mode~=BOT_MODE_DEFEND_TOWER_MID and mode~=BOT_MODE_DEFEND_TOWER_BOT then return nil end
    local creeps=c.bot:GetNearbyLaneCreeps(math.min(1599,q:GetCastRange()),true)
    if #creeps<c.params.farm_creeps then return nil end
    if c.params.yield_farm then
        for _,ally in ipairs(c.allies) do
            if ally~=c.bot and Valid(ally) and GetUnitToUnitDistance(ally,creeps[1])<c.params.farm_ally_radius then return nil end
        end
    end
    local location=creeps[1]:GetLocation()
    local count=0
    for _,creep in ipairs(creeps) do
        if GetUnitToLocationDistance(creep,location)<=q:GetSpecialValueInt('radius') then count=count+1 end
    end
    if count>=c.params.farm_creeps then return Candidate(q,'location',location) end
end

function P.Protected(bot)
    if Actions.Protected(bot,'reimu_knowledge') then return true end
    return Inventory.IsCastConfirmationPending(bot) or DotaTime()<(bot.THD_CounterplayItemUntil or -90)
end

function P.Think(bot,policy)
    if P.Protected(bot) then return true end
    Inventory.ObserveInventory(bot)
    local c={bot=bot,params=policy.params,abilities={},enemies=CachedGetNearbyHeroes(bot,1599,true,BOT_MODE_NONE),
        allies={},towers=bot:GetNearbyTowers(1599,true)}
    local containsSelf=false
    -- 不向共享邻近缓存插入自身；本轮单独保留友军列表。
    for _,ally in ipairs(CachedGetNearbyHeroes(bot,1599,false,BOT_MODE_NONE)) do
        table.insert(c.allies,ally)
        if ally==bot then containsSelf=true end
    end
    if not containsSelf then table.insert(c.allies,bot) end
    for key,name in pairs(names) do c.abilities[key]=bot:GetAbilityByName(name) end
    c.target=bot:GetTarget()
    c.retreat=IsRetreating(bot,'reimu_knowledge')
    c.lane=bot:GetActiveMode()==BOT_MODE_LANING
    if c.lane and not Enemy(c.target) then c.target=bot:GetAttackTarget() end
    c.engage=not c.retreat and bot:GetActiveMode()==BOT_MODE_ATTACK and Enemy(c.target)
    for _,rule in ipairs(policy.rules) do
        local candidate=handlers[rule.action](c)
        if candidate then
            -- 一轮仅发一条命令；短启动保护复用现有模式保护入口，不锁住结界持续期。
            local a=candidate.ability
            Actions.Protect(bot,a,a:GetCastPoint()+c.params.cast_start_margin)
            local method
            if candidate.kind=='entity' then method='Action_UseAbilityOnEntity';bot:Action_UseAbilityOnEntity(a,candidate.target)
            elseif candidate.kind=='location' then method='Action_UseAbilityOnLocation';bot:Action_UseAbilityOnLocation(a,candidate.target)
            else method='Action_UseAbility';bot:Action_UseAbility(a) end
            -- 保留原入口的控制发单证据；规则标识区分辅助与输出，不把发单记录当成命中。
            if Trace.ENABLED then pcall(Trace.FinalSite,bot,a,'reimu_knowledge:'..rule.id,method,candidate.target) end
            Actions.NoteIssued(bot,'reimu_knowledge:'..rule.id,candidate.kind=='entity' and candidate.target or nil,
                candidate.kind=='location' and candidate.target or nil)
            return true
        end
    end
    return false
end

return P
