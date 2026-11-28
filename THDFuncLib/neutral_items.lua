local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
-- 处理器只返回动作建议；英雄扩展、普通与紧急入口共用此处的合法性检查和唯一发单点。
local N = {PASS='PASS',HOLD='HOLD',ACTION='ACTION'}
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Lifecycle=require(GetScriptDirectory()..'/THDFuncLib/neutral_lifecycle')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Consumables=require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local Trace=require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local CombatEstimation=require(GetScriptDirectory()..'/THDFuncLib/combat_estimation')
local Mobility=require(GetScriptDirectory()..'/THDFuncLib/displacement_role')
local Pyrrhic=require(GetScriptDirectory()..'/THDFuncLib/neutral_pyrrhic')
local policies={}
N.Handlers={}
-- 固定7.38已核对factory注册及scorer/executor。仅在本英雄确有原生物品入口时让出。
N.Native={item_trusty_shovel=true,item_spider_legs=true,item_ninja_gear=true,
    item_essence_ring=true,item_minotaur_horn=true}
N.Passives={item_occult_bracelet=true,item_spark_of_courage=true,item_orb_of_destruction=true,
    item_gossamer_cape=true,item_searing_signet=true,item_misericorde=true,item_serrated_shiv=true,
    item_nemesis_curse=true,item_gunpowder_gauntlets=true,item_whisper_of_the_dread=true,
    item_ceremonial_robe=true,item_mind_breaker=true,item_panic_button=true,item_desolator_2=true,
    item_pirate_hat=true,item_unrelenting_eye=true}
local displacement={item_pogo_stick=true,item_ogre_seal_totem=true,item_fallen_sky=true}
local emergency={item_unstable_wand=true,item_essence_ring=true,item_gale_guard=true,
    item_pogo_stick=true,item_ogre_seal_totem=true,item_fallen_sky=true,item_minotaur_horn=true,
    item_spider_legs=true,item_outworld_staff=true,item_psychic_headband=true}

local function Valid(unit) return unit~=nil and not unit:IsNull() and unit:IsAlive() end
local function Visible(unit) return Valid(unit) and unit:CanBeSeen() end
local function MovementEnemy(bot,unit)
    -- 位移接敌不要求物品魔法伤害生效；魔免的减伤由统一估伤处理。
    return Visible(unit) and unit:GetTeam()~=bot:GetTeam() and not unit:IsInvulnerable()
        and not J.IsSuspiciousIllusion(unit)
end
local function Enemy(bot,unit)
    -- 敌方幻象只用已有观察封装筛选；未知身份保留，不调用仅限同队的原生接口。
    return Visible(unit) and unit:GetTeam()~=bot:GetTeam() and not unit:IsInvulnerable()
        and not unit:IsMagicImmune() and not J.IsSuspiciousIllusion(unit)
end
local function Special(item,key,fallback)
    local value=item:GetSpecialValueFloat(key)
    return value~=0 and value or (fallback or 0)
end
local function Intent(kind,target,reason)
    return {kind=kind,target=target,reason=reason}
end

function N.Register(slot,profile,evaluate,items)
    assert(type(slot)=='string' and type(profile)=='string' and type(evaluate)=='function')
    policies[slot]=policies[slot] or {}
    -- 限定物品后在创建上下文前筛选，避免无关被动和紧急入口因英雄钩子额外扫描。
    policies[slot][profile]={evaluate=evaluate,items=items}
end

local function Context(bot,item,phase,services)
    local enemies=services.nearby(bot,1599,true,BOT_MODE_NONE)
    local visible={}
    for _,enemy in pairs(enemies) do
        if Visible(enemy) and enemy:GetTeam()~=bot:GetTeam() and enemy:IsHero() and not J.IsSuspiciousIllusion(enemy) then visible[#visible+1]=enemy end
    end
    local mode=bot:GetActiveMode()
    local target=J.GetProperTarget(bot)
    local targetAllowed=displacement[item:GetName()] and MovementEnemy or Enemy
    if not targetAllowed(bot,target) or not target:IsHero() then target=nil end
    local retreat=mode==BOT_MODE_RETREAT and #visible>0
    local recent=bot:TimeSinceDamagedByAnyHero()
    local hp=bot:GetHealth()/math.max(1,bot:GetMaxHealth())
    return {bot=bot,item=item,name=item:GetName(),phase=phase,now=DotaTime(),profile=Profile.GetProfile(bot),
        mode=mode,enemies=visible,target=target,retreat=retreat,recent=recent,hp=hp,
        danger=(recent<2.5 and (#visible>0 or hp<0.4)) or retreat,
        range=math.max(0,item:GetCastRange()),services=services,
        towers=bot:GetNearbyTowers(1599,true),location=bot:GetLocation()}
end

local function Danger(c,location)
    local danger=0
    for _,enemy in ipairs(c.enemies) do
        if GetUnitToLocationDistance(enemy,location)<650 then danger=danger+1 end
    end
    for _,tower in pairs(c.towers) do
        if Visible(tower) and GetUnitToLocationDistance(tower,location)<tower:GetAttackRange()+150 then danger=danger+2 end
    end
    return danger
end

local function Nearest(c,location)
    local distance=math.huge
    for _,enemy in ipairs(c.enemies) do distance=math.min(distance,GetUnitToLocationDistance(enemy,location)) end
    return distance
end

local function SafePoint(c,location,escape)
    if not location or not IsLocationPassable(location) then return false end
    if Danger(c,location)>Danger(c,c.location) then return false end
    if escape and #c.enemies>0 and Nearest(c,location)<Nearest(c,c.location)+100 then return false end
    return true
end

local function EscapePoint(c,distance,accept)
    local home=GetShopLocation(c.bot:GetTeam(),SHOP_HOME)
    local vector=home-c.location
    local length=math.sqrt(vector.x*vector.x+vector.y*vector.y)
    if length<distance+100 then return nil end
    for _,angle in ipairs({0,math.pi/6,-math.pi/6}) do
        local x,y=vector.x/length,vector.y/length
        local point=c.location+Vector(x*math.cos(angle)-y*math.sin(angle),x*math.sin(angle)+y*math.cos(angle),0)*distance
        if (accept and accept(point)) or (not accept and SafePoint(c,point,true)) then return point end
    end
end

local FacingDisplacement
N.Handlers.item_pogo_stick=function(c) return FacingDisplacement(c) end
N.Handlers.item_ogre_seal_totem=N.Handlers.item_pogo_stick

N.Handlers.item_unstable_wand=function(c)
    if c.retreat and c.danger then return Intent('none',nil,'retreat_speed') end
    if c.phase~='emergency' and c.target and GetUnitToUnitDistance(c.bot,c.target)>c.bot:GetAttackRange()+150 then return Intent('none',nil,'pursuit_speed') end
end
N.Handlers.item_spider_legs=N.Handlers.item_unstable_wand

N.Handlers.item_essence_ring=function(c)
    local gain=Special(c.item,'health_gain',240)
    if c.danger and c.hp<0.55 and c.bot:GetMaxHealth()-c.bot:GetHealth()>gain*0.7 then return Intent('none',nil,'emergency_health') end
end
N.Handlers.item_gale_guard=function(c)
    if c.danger and (c.hp<0.65 or #c.enemies>=2) and not c.bot:HasModifier('modifier_item_gale_guard') then return Intent('none',nil,'incoming_damage_barrier') end
end
N.Handlers.item_minotaur_horn=function(c)
    if c.danger and (c.hp<0.55 or c.retreat or #c.enemies>=2) then return Intent('none',nil,'combat_immunity') end
end

local function RecoveryTarget(c,mana)
    local allies=c.services.nearby(c.bot,math.min(1599,c.range),false,BOT_MODE_NONE)
    local candidates={c.bot}
    for _,ally in pairs(allies) do if ally~=c.bot then candidates[#candidates+1]=ally end end
    local best,bestScore
    local amount=mana and (Special(c.item,'mana_restore',60)+c.bot:GetMaxMana()*Special(c.item,'mana_restore_pct',2)/100)
        or Special(c.item,'regen_boost',8)*Special(c.item,'duration',10)
    for _,ally in ipairs(candidates) do
        -- 同队检查必须先于原生幻象查询，避免服务输入变化时越界。
        if Visible(ally) and ally:GetTeam()==c.bot:GetTeam() and ally:IsHero() and not ally:IsIllusion()
            and not ally:IsInvulnerable() and GetUnitToUnitDistance(c.bot,ally)<=c.range then
            local missing=mana and ally:GetMaxMana()-ally:GetMana() or ally:GetMaxHealth()-ally:GetHealth()
            local regeneration=mana and ally:GetManaRegen() or ally:GetHealthRegen()
            local duration=mana and Special(c.item,'heal_duration',6) or Special(c.item,'duration',10)
            local effective=math.min(amount,math.max(0,missing-regeneration*duration))
            local buff=mana and 'modifier_mana_draught_regeneration' or 'modifier_item_polliwog_charm_buff'
            local safe=not mana or ally:TimeSinceDamagedByAnyHero()>3
            if mana then
                for _,enemy in ipairs(c.enemies) do if GetUnitToUnitDistance(ally,enemy)<650 then safe=false end end
            end
            if safe and not ally:HasModifier(buff) and effective>=amount*0.65 then
                local ratio=mana and ally:GetMana()/math.max(1,ally:GetMaxMana()) or ally:GetHealth()/math.max(1,ally:GetMaxHealth())
                local score=effective*(2-ratio)
                if not bestScore or score>bestScore then best,bestScore=ally,score end
            end
        end
    end
    return best
end

N.Handlers.item_mana_draught=function(c)
    local target=RecoveryTarget(c,true)
    if target then return Intent('entity',target,'effective_mana_restore') end
end
N.Handlers.item_polliwog_charm=function(c)
    local target=RecoveryTarget(c,false)
    if target then return Intent('entity',target,'effective_health_regen') end
end

local function CombatTarget(c)
    if c.target and GetUnitToUnitDistance(c.bot,c.target)<=c.range then return c.target end
    if c.retreat then
        local best,distance
        for _,enemy in ipairs(c.enemies) do
            local d=GetUnitToUnitDistance(c.bot,enemy)
            if d<=c.range and c.bot:WasRecentlyDamagedByHero(enemy,3) and (not distance or d<distance) then best,distance=enemy,d end
        end
        return best
    end
end

N.Handlers.item_rippers_lash=function(c)
    local target=CombatTarget(c)
    if not target then return end
    local radius=Special(c.item,'thorn_area',200)
    local location=target:GetLocation()
    local aoe=c.services.aoe(c.bot,60005,true,true,location,c.range,radius,0,0)
    if aoe and aoe.count>1 and GetUnitToLocationDistance(target,aoe.targetloc)<=radius
        and GetUnitToLocationDistance(c.bot,aoe.targetloc)<=c.range then location=aoe.targetloc end
    if GetUnitToLocationDistance(c.bot,location)<=c.range then return Intent('location',location,'engaged_thorns') end
end
N.Handlers.item_crippling_crossbow=function(c)
    local target=CombatTarget(c)
    if target then return Intent('entity',target,c.retreat and 'slow_pursuer' or 'combat_heal_reduction') end
end

local function MovementEnemies(c)
    if not c.movementEnemies then
        c.movementEnemies={}
        for _,enemy in pairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
            if Visible(enemy) and enemy:GetTeam()~=c.bot:GetTeam() and enemy:IsHero()
                and not J.IsSuspiciousIllusion(enemy) then c.movementEnemies[#c.movementEnemies+1]=enemy end
        end
    end
    return c.movementEnemies
end

local function MovementRole(c)
    c.movementRole=c.movementRole or Mobility.Describe(c.bot,c.item:GetManaCost())
    return c.movementRole
end

local function EntryMode(c)
    return c.mode==BOT_MODE_ATTACK or c.mode==BOT_MODE_ROAM or c.mode==BOT_MODE_TEAM_ROAM
        or c.mode==BOT_MODE_PUSH_TOWER_TOP or c.mode==BOT_MODE_PUSH_TOWER_MID or c.mode==BOT_MODE_PUSH_TOWER_BOT
        or c.mode==BOT_MODE_DEFEND_TOWER_TOP or c.mode==BOT_MODE_DEFEND_TOWER_MID or c.mode==BOT_MODE_DEFEND_TOWER_BOT
        or c.mode==BOT_MODE_DEFEND_ALLY
end

local function MovementTarget(c,travel)
    local reach=travel+MovementRole(c).reach
    if MovementEnemy(c.bot,c.target) and GetUnitToUnitDistance(c.bot,c.target)<=reach then return c.target end
    local best,score
    for _,enemy in ipairs(MovementEnemies(c)) do
        local distance=GetUnitToUnitDistance(c.bot,enemy)
        if MovementEnemy(c.bot,enemy) and distance<=reach then
            local victim=enemy:GetAttackTarget()
            local protecting=Valid(victim) and victim:GetTeam()==c.bot:GetTeam() and victim:IsHero()
            local value=(1-enemy:GetHealth()/math.max(1,enemy:GetMaxHealth()))*2-distance/math.max(1,reach)
                +(protecting and 1 or 0)
            if not score or value>score then best,score=enemy,value end
        end
    end
    return best
end

local function PowerAt(c,point,target)
    local previous=c.movementPowerPoint
    if not previous or previous.x~=point.x or previous.y~=point.y or previous.z~=point.z or c.movementPowerTarget~=target then
        c.movementAllies=c.movementAllies or UnitScan.Units(UNIT_LIST_ALLIED_HEROES)
        c.movementBuildings=c.movementBuildings or UnitScan.Units(UNIT_LIST_ENEMY_BUILDINGS)
        c.movementPower=CombatEstimation.CompareAt(c.bot,point,target,c.movementAllies,MovementEnemies(c),c.movementBuildings)
        c.movementPowerPoint=point;c.movementPowerTarget=target
    end
    return c.movementPower
end

local function MovementLog(c,allowed,reason,point,power,intent)
    local role=MovementRole(c)
    local basis=power and power.basis or 'not_checked'
    local key=table.concat({c.name,role.kind,allowed and 'allow' or 'hold',reason,basis},':')
    local last=c.bot.THD_NeutralMovementLog
    if last and last.key==key and c.now-last.time<2 then return end
    c.bot.THD_NeutralMovementLog={key=key,time=c.now}
    local tag=c.name=='item_fallen_sky' and 'NeutralFallenDecision' or 'NeutralMoveDecision'
    print(string.format('[%s] revision=%s hero=%s item=%s profile=%s role=%s role_reason=%s key_ability=%s close_weight=%.1f far_weight=%.1f verdict=%s intent=%s reason=%s preferred=%.1f distance=%.1f ratio=%s threshold=0.900 our_power=%.2f enemy_power=%.2f tower_power=%.2f basis=%s coverage=%s fallback=%s hp=%.3f time=%.3f',
        tag,c.name=='item_fallen_sky' and 'FALLEN-ENTRY-R5-ROLE' or Mobility.Version,c.bot:GetUnitName(),c.name,
        role.profile,role.kind,role.reason,role.keyAbility,role.closeWeight,role.farWeight,allowed and 'allow' or 'hold',
        intent or 'none',reason,role.preferred,point and GetUnitToLocationDistance(c.bot,point) or 0,
        power and string.format('%.3f',power.ratio) or 'not_checked',power and power.ourPower or 0,
        power and power.enemyPower or 0,power and power.towerPower or 0,basis,power and power.coverage or 'not_checked',
        power and (power.fallbackReason or 'none') or 'none',c.hp,c.now))
end

local function SetMovement(c,intent,reason,point,target,power,contacts)
    local role=MovementRole(c)
    c.movementDecision={intent=intent,reason=reason,point=point,role=role.kind,profile=role.profile,
        keyAbility=role.keyAbility,reach=role.reach,distance=GetUnitToLocationDistance(c.bot,point),
        targetHealth=target and target:GetHealth()/math.max(1,target:GetMaxHealth()) or 0,
        enemies=power and power.enemies or c.movementPressure or 0,allies=power and power.allies or 0,
        contacts=contacts or 0,power=power}
    if c.name=='item_fallen_sky' then c.fallenDecision=c.movementDecision end
    MovementLog(c,true,reason,point,power,intent)
    return true
end

local function CanMovementOffense(c,point,stops,travel)
    if c.phase=='emergency' or c.retreat or not EntryMode(c) then return false end
    c.movementDecision=nil
    if c.hp<0.25 then MovementLog(c,false,'entry_health',point);return false end
    local minimum=c.name=='item_fallen_sky' and 250 or 150
    if not point or GetUnitToLocationDistance(c.bot,point)<minimum or GetUnitToLocationDistance(c.bot,point)>travel+1 then return false end
    for _,landing in ipairs(stops or {point}) do
        if not IsLocationPassable(landing) then MovementLog(c,false,'unpassable_landing',point);return false end
    end
    local target=MovementTarget(c,travel)
    if not target then MovementLog(c,false,'no_visible_target',point);return false end
    local intent,reason=Mobility.Landing(c.bot,target,point,MovementRole(c),MovementEnemies(c),stops)
    if not intent then MovementLog(c,false,reason,point);return false end
    -- 秦心中立追击与Q共用落点门槛，防止TP后图腾绕过英雄自身的塔圈/人数/血量检查。
    if c.bot:GetUnitName()=='npc_dota_hero_legion_commander' then
        local Kokoro=require(GetScriptDirectory()..'/THDFuncLib/heroes/kokoro/kokoro_common')
        local context=Kokoro.Context(c.bot)
        for _,landing in ipairs(stops or {point}) do
            if not Kokoro.SafePoint(c.bot,context,landing,false) then
                MovementLog(c,false,'kokoro_unsafe_entry',point);return false
            end
        end
    end
    -- 三件装备共用一个战术门槛；后排站位是用途要求，不再叠加进攻人数或塔禁入。
    local power=PowerAt(c,point,target)
    if power.ratio<0.90 then MovementLog(c,false,'power_ratio',point,power,intent);return false end
    local contacts=0
    local radius=c.name=='item_ogre_seal_totem' and Special(c.item,'radius',275)
        or c.name=='item_fallen_sky' and Special(c.item,'impact_radius',315) or 0
    for _,landing in ipairs(stops or {point}) do
        for _,enemy in ipairs(MovementEnemies(c)) do
            if radius>0 and Enemy(c.bot,enemy) and GetUnitToLocationDistance(enemy,landing)<=radius then contacts=contacts+1 end
        end
    end
    return SetMovement(c,intent,reason,point,target,power,contacts)
end

local function MovementNearest(c,point)
    local distance=math.huge
    for _,enemy in ipairs(MovementEnemies(c)) do distance=math.min(distance,GetUnitToLocationDistance(enemy,point)) end
    return distance
end

local function MovementDanger(c,point)
    local danger=0
    for _,enemy in ipairs(MovementEnemies(c)) do
        if GetUnitToLocationDistance(enemy,point)<650 then danger=danger+1 end
    end
    c.movementBuildings=c.movementBuildings or UnitScan.Units(UNIT_LIST_ENEMY_BUILDINGS)
    for _,tower in pairs(c.movementBuildings) do
        if Visible(tower) and tower:IsTower() and GetUnitToLocationDistance(tower,point)<tower:GetAttackRange()+150 then danger=danger+2 end
    end
    return danger
end

local function MovementEscapeReason(c)
    if c.movementEscapeChecked then return c.movementEscapeReason end
    c.movementEscapeChecked=true
    if not c.retreat or c.bot:GetActiveModeDesire()<=BOT_MODE_DESIRE_MODERATE then return nil end
    local role=MovementRole(c)
    -- 先手/爆发的海豹与天崩保留进攻窗口；后排不套10%血线。杂技需在受击锁定前脱身。
    if role.entry and c.name~='item_pogo_stick' and c.hp>0.1 then
        MovementLog(c,false,'entry_reserved',nil,nil,'escape');return nil
    end
    if c.name=='item_fallen_sky' and c.bot:DistanceFromFountain()<=900 then return nil end
    local pressure,focused=0,0
    for _,enemy in ipairs(MovementEnemies(c)) do
        local distance=GetUnitToUnitDistance(c.bot,enemy)
        local attacking=enemy:GetAttackTarget()==c.bot and distance<math.max(650,enemy:GetAttackRange()+150)
        if attacking then focused=focused+1 end
        if distance<900 and (attacking or c.bot:WasRecentlyDamagedByHero(enemy,2)) then pressure=pressure+1 end
    end
    if pressure==0 then MovementLog(c,false,'no_pursuit_pressure',nil,nil,'escape');return nil end
    if focused==0 and J.Utils.IsTruelyInvisible(c.bot) then return nil end
    c.movementPressure=pressure;c.movementFocused=focused
    c.fallenPressure=pressure;c.fallenFocused=focused
    c.movementEscapeReason=role.entry and c.name~='item_pogo_stick' and 'escape_critical' or 'escape_pressure'
    return c.movementEscapeReason
end

local function CanMovementEscape(c,point,stops)
    local reason=MovementEscapeReason(c)
    if not reason or not point then return false end
    local before=MovementNearest(c,c.location)
    local danger=MovementDanger(c,c.location)
    for _,landing in ipairs(stops or {point}) do
        if not IsLocationPassable(landing) or MovementDanger(c,landing)>danger then return false end
    end
    local gain=c.name=='item_fallen_sky' and 450 or c.name=='item_ogre_seal_totem' and 250 or 100
    if MovementNearest(c,point)<before+gain then MovementLog(c,false,'insufficient_escape_gain',point,nil,'escape');return false end
    if c.name=='item_fallen_sky' and MovementNearest(c,point)<650 and MovementDanger(c,point)>=danger then return false end
    return SetMovement(c,'escape',reason,point,nil)
end

FacingDisplacement=function(c)
    if c.facingMovementChecked then return c.facingMovementAction end
    c.facingMovementChecked=true
    local segment=Special(c.item,'leap_distance',300)
    local bounces=c.name=='item_ogre_seal_totem' and math.max(1,Special(c.item,'max_bounces',2)) or 1
    local facing=c.bot:GetFacing()*math.pi/180
    local direction=Vector(math.cos(facing),math.sin(facing),0)
    local stops={}
    for index=1,bounces do stops[index]=c.location+direction*(segment*index) end
    local point=stops[#stops]
    -- 不额外发转身指令；专属连招和原有移动继续持有动作，按当前可达落点评估。
    local allowed=c.retreat and CanMovementEscape(c,point,stops)
        or (not c.retreat and CanMovementOffense(c,point,stops,segment*bounces))
    if allowed then c.facingMovementAction=Intent('none',nil,c.movementDecision.reason) end
    return c.facingMovementAction
end

local function CanFallenEntry(c,point)
    return CanMovementOffense(c,point,{point},c.range)
end

local function CanFallenEscape(c,point)
    return CanMovementEscape(c,point,{point})
end

N.Handlers.item_fallen_sky=function(c)
    if c.retreat then
        if MovementEscapeReason(c) then
            local home=GetShopLocation(c.bot:GetTeam(),SHOP_HOME)
            local distance=math.min(c.range,GetUnitToLocationDistance(c.bot,home)-150)
            local point=distance>=450 and EscapePoint(c,distance,function(candidate) return CanFallenEscape(c,candidate) end) or nil
            if point then return Intent('location',point,c.movementDecision.reason) end
        end
    elseif c.phase~='emergency' and EntryMode(c) then
        local target=MovementTarget(c,c.range)
        if not target then MovementLog(c,false,'no_visible_target');return end
        local role=MovementRole(c)
        local preferred=target:GetLocation()
        if role.entry then
            local radius=Special(c.item,'impact_radius',315)
            local aoe=c.services.aoe(c.bot,60006,true,true,preferred,c.range,radius,1,0)
            if aoe and aoe.count>=2 and GetUnitToLocationDistance(target,aoe.targetloc)<=role.reach then preferred=aoe.targetloc end
        else
            -- 近战落在接战边缘，后排停在实际输出/施法距离；不为了物品冲击强制贴脸。
            local distance=GetUnitToUnitDistance(c.bot,target)
            if distance>0 then preferred=preferred+(c.location-preferred)*(role.preferred/distance) end
        end
        local length=GetUnitToLocationDistance(c.bot,preferred)
        if length>c.range then preferred=c.location+(preferred-c.location)*(c.range/length) end
        local point=c.services.fallenSafe(c.bot,preferred,MovementEnemies(c),c.range)
        if point and CanFallenEntry(c,point) then return Intent('location',point,c.movementDecision.reason) end
        -- 群控中心不可用时仍可评估当前目标，不把AOE建议失败变成额外禁用条件。
        if role.entry then
            point=c.services.fallenSafe(c.bot,target:GetLocation(),MovementEnemies(c),c.range)
            if point and CanFallenEntry(c,point) then return Intent('location',point,c.movementDecision.reason) end
        end
    end
end

N.Handlers.item_pyrrhic_cloak=function(c)
    -- 承伤来源与标记目标分开估计；处理器只建议目标，不接管动作或英雄连招。
    local target=Pyrrhic.Consider(c,function(enemy)
        return Enemy(c.bot,enemy) and enemy:IsHero() and J.CanCastAbilityOnTarget(enemy,false)
    end)
    if target then return Intent('entity',target,'effective_damage_redirect') end
end

N.Handlers.item_ninja_gear=function(c)
    if c.bot:HasModifier('modifier_smoke_of_deceit') or c.bot:HasModifier('modifier_item_ninja_gear') then return end
    local radius=Special(c.item,'visibility_radius',1025)+150
    if Nearest(c,c.location)<radius or Danger(c,c.location)>0 then return end
    local travel=c.retreat or c.mode==BOT_MODE_RETREAT or c.mode==BOT_MODE_ROAM or c.mode==BOT_MODE_TEAM_ROAM or c.mode==BOT_MODE_GANK
    if travel and GetUnitToLocationDistance(c.bot,GetShopLocation(c.bot:GetTeam(),SHOP_HOME))>1500 then return Intent('none',nil,'safe_smoke_travel') end
end

N.Handlers.item_trusty_shovel=function(c)
    if #c.enemies>0 or c.recent<6 or #c.towers>0 or c.target or c.bot:GetAttackTarget()~=nil then return end
    if c.mode~=BOT_MODE_NONE and c.mode~=BOT_MODE_FARM and c.mode~=BOT_MODE_LANING then return end
    if #c.bot:GetNearbyLaneCreeps(500,true)>0 or #c.bot:GetNearbyNeutralCreeps(500)>0 then return end
    local point=c.location
    if IsLocationPassable(point) then return Intent('location',point,'safe_idle_dig') end
end

N.Handlers.item_iron_talon=function(c)
    if c.retreat or c.danger or c.target then return end
    local creeps=c.bot:GetNearbyNeutralCreeps(math.min(1599,c.range))
    for _,creep in pairs(c.bot:GetNearbyLaneCreeps(math.min(1599,c.range),true)) do creeps[#creeps+1]=creep end
    local best,health
    for _,creep in pairs(creeps) do
        if Enemy(c.bot,creep) and not creep:IsHero() and not creep:IsAncientCreep()
            and not string.find(creep:GetUnitName(),'roshan',1,true) and not creep:IsAttackImmune()
            and GetUnitToUnitDistance(c.bot,creep)<=c.range and creep:GetHealth()>c.bot:GetAttackDamage()*2
            and (not health or creep:GetHealth()>health) then best,health=creep,creep:GetHealth() end
    end
    if best then return Intent('entity',best,'valuable_creep_chop') end
end

-- 保留当前池之外原有通用中立的使用能力，玩家赠送或未来换池时仍走相同执行入口。
N.Handlers.item_psychic_headband=function(c)
    local target=c.retreat and CombatTarget(c)
    if target then return Intent('entity',target,'push_pursuer') end
end
N.Handlers.item_outworld_staff=function(c)
    for _,projectile in pairs(c.bot:GetIncomingTrackingProjectiles()) do
        if projectile.ability and Visible(projectile.caster) and projectile.caster:IsHero()
            and (Special(projectile.ability,'stun_duration')>0 or Special(projectile.ability,'rocket_stun_duration')>0) then
            return Intent('none',nil,'incoming_disable')
        end
    end
end
N.Handlers.item_kobold_cup=function(c)
    if c.services.speedMulti(c.item)>0 then return Intent('none',nil,'team_speed') end
end
N.Handlers.item_jidi_pollen_bag=function(c)
    if c.services.heal(c.item)>0 then return Intent('none',nil,'team_recovery') end
end
N.Handlers.item_demonicon=function(c)
    if c.target and not c.retreat then return Intent('none',nil,'combat_summon') end
end

local function Allowed(c,action)
    local item=c.item
    local behavior=item:GetBehavior()
    -- Bot API使用ABILITY_*常量；保留缺失标记保护，避免位运算中断后续技能判断。
    local function Has(flag) return flag~=nil and bit.band(behavior,flag)~=0 end
    if displacement[c.name] and (c.bot:IsRooted() or c.services.noDisplacement(c.bot)) then return false end
    if action.kind=='none' then
        return Has(ABILITY_BEHAVIOR_NO_TARGET) and (not displacement[c.name] or FacingDisplacement(c)~=nil)
    end
    if action.kind=='entity' then
        if not Has(ABILITY_BEHAVIOR_UNIT_TARGET) and not Has(ABILITY_BEHAVIOR_OPTIONAL_UNIT_TARGET) then return false end
        local target=action.target
        if not Visible(target) or target:IsInvulnerable() or GetUnitToUnitDistance(c.bot,target)>c.range then return false end
        local same=target:GetTeam()==c.bot:GetTeam()
        -- 原生寒铁钢爪使用自定义目标过滤；不依赖游戏侧CUSTOM常量，只放行其合法敌方小兵。
        local customCreep=c.name=='item_iron_talon' and not same and target:IsCreep() and not target:IsAncientCreep()
            and not string.find(target:GetUnitName(),'roshan',1,true) and not target:IsAttackImmune()
        local team=item:GetTargetTeam()
        if same and bit.band(team,ABILITY_TARGET_TEAM_FRIENDLY)==0 then return false end
        if not same and bit.band(team,ABILITY_TARGET_TEAM_ENEMY)==0 and not customCreep then return false end
        local types=item:GetTargetType()
        if target:IsHero() and bit.band(types,ABILITY_TARGET_TYPE_HERO)==0 then return false end
        if not target:IsHero() and bit.band(types,ABILITY_TARGET_TYPE_BASIC)==0 and not customCreep then return false end
        return same or Enemy(c.bot,target)
    end
    if action.kind=='location' then
        local point=action.target
        if c.name=='item_fallen_sky' then
            -- 英雄专属ACTION也必须通过同一落点合法性和入场准入，不能靠建议字段绕过。
            return Has(ABILITY_BEHAVIOR_POINT) and point~=nil and type(point.x)=='number' and type(point.y)=='number'
                and point.x==point.x and point.y==point.y and GetUnitToLocationDistance(c.bot,point)<=c.range
                and IsLocationPassable(point) and ((c.retreat and CanFallenEscape(c,point))
                    or (not c.retreat and CanFallenEntry(c,point)))
        end
        return Has(ABILITY_BEHAVIOR_POINT) and point~=nil and type(point.x)=='number' and type(point.y)=='number'
            and point.x==point.x and point.y==point.y and GetUnitToLocationDistance(c.bot,point)<=c.range
            and (not displacement[c.name] or SafePoint(c,point,c.retreat))
    end
    return false
end

function N.Think(bot,phase,blacklist,services)
    if not Valid(bot) or not bot:IsHero() or bot:IsIllusion() then return false end
    if Lifecycle.Protected(bot) then return true,'neutral_pending' end
    if bot.THD_NeutralIssuedAt==DotaTime() then return true,'issued_this_tick' end
    if bot:IsMuted() or bot:IsHexed() or J.CanNotUseAction(bot) or Consumables.IsCastConfirmationPending(bot) then return false end
    local item=bot:GetItemInSlot(16)
    if not item then return false end
    local name=item:GetName()
    for _,blocked in pairs(blacklist or {}) do if name==blocked then return false end end
    local slotPolicies=policies[bot:GetUnitName()]
    local policy=slotPolicies and (slotPolicies[Profile.GetProfile(bot)] or slotPolicies['*'])
    local evaluate=policy and (not policy.items or policy.items[name]) and policy.evaluate
    -- 原生选择器无法由Lua按物品拦截；英雄hook必须先在其真实物品入口取得所有权。
    if N.Native[name] and bot.THD_NeutralNativeAvailable~=false then return false,'native_owner' end
    if (N.Passives[name] and not evaluate) or not item:IsFullyCastable() then return false end
    if phase=='emergency' and not emergency[name] and not evaluate then return false end
    local checked=bot.THD_NeutralChecked
    local now=DotaTime()
    if not checked or checked.at~=now then checked={at=now};bot.THD_NeutralChecked=checked end
    if checked[phase] or checked.hold then return false end
    checked[phase]=true
    local c=Context(bot,item,phase,services)
    local status,action=N.PASS,nil
    if evaluate then status,action=evaluate(c) end
    if status==N.HOLD then checked.hold=true;return false,'hero_hold' end
    if status==nil or status==N.PASS then
        local handler=N.Handlers[name]
        action=handler and handler(c) or nil
    elseif status~=N.ACTION then return false,'invalid_hero_result' end
    if not action or not Allowed(c,action) then return false end
    local cooldownBefore=item:GetCooldownTimeRemaining()
    if action.kind=='none' then bot:Action_UseAbility(item)
    elseif action.kind=='entity' then bot:Action_UseAbilityOnEntity(item,action.target)
    else bot:Action_UseAbilityOnLocation(item,action.target) end
    bot.THD_NeutralIssuedAt=now
    bot.THD_CounterplayTailBlockAt=now
    Lifecycle.Record(bot,item,action.reason,cooldownBefore)
    Actions.Protect(bot,item,math.max(0.2,item:GetCastPoint()+0.15))
    local targetLabel=action.kind=='entity' and action.target:GetUnitName()
        or action.kind=='location' and string.format('%.0f,%.0f',action.target.x,action.target.y) or 'self'
    print(string.format('[NeutralUse] order hero=%s item=%s phase=%s kind=%s reason=%s time=%.3f target=%s',
        bot:GetUnitName(),name,phase,action.kind,tostring(action.reason),now,targetLabel))
    if c.pyrrhicDecision then Pyrrhic.Order(c) end
    if c.movementDecision then
        local decision=c.movementDecision
        print(string.format('[NeutralMove] revision=%s hero=%s item=%s profile=%s role=%s intent=%s reason=%s key_ability=%s x=%.1f y=%.1f distance=%.1f potential_contacts=%d time=%.3f',
            Mobility.Version,bot:GetUnitName(),name,decision.profile,decision.role,decision.intent,decision.reason,
            decision.keyAbility,decision.point.x,decision.point.y,decision.distance,decision.contacts,now))
    end
    if c.name=='item_fallen_sky' and c.fallenDecision then
        local decision=c.fallenDecision
        print(string.format('[NeutralFallen] revision=FALLEN-ENTRY-R5-ROLE hero=%s intent=%s reason=%s hp=%.3f recent_damage=%.2f enemies=%d allies=%d pressure=%s focused=%s distance=%.1f followup_range=%.1f target_hp=%.3f time=%.3f power_ratio=%s basis=%s',
            bot:GetUnitName(),decision.intent,decision.reason,c.hp,c.recent,decision.enemies,decision.allies,
            tostring(c.fallenPressure or 'not_checked'),tostring(c.fallenFocused or 'not_checked'),decision.distance,decision.reach,decision.targetHealth,now,
            decision.power and string.format('%.3f',decision.power.ratio) or 'not_checked',decision.power and decision.power.basis or 'not_checked'))
    end
    if Trace.ENABLED then pcall(Trace.FinalSite,bot,item,'neutral_items.lua:execute',
        action.kind=='none' and 'Action_UseAbility' or action.kind=='entity' and 'Action_UseAbilityOnEntity' or 'Action_UseAbilityOnLocation',action.target,nil,action.reason) end
    return true,'issued'
end

return N
