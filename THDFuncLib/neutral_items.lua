-- 处理器只返回动作建议；英雄扩展、普通与紧急入口共用此处的合法性检查和唯一发单点。
local N = {PASS='PASS',HOLD='HOLD',ACTION='ACTION'}
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Lifecycle=require(GetScriptDirectory()..'/THDFuncLib/neutral_lifecycle')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Consumables=require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local Trace=require(GetScriptDirectory()..'/THDFuncLib/control_trace')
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

function N.Register(slot,profile,evaluate)
    assert(type(slot)=='string' and type(profile)=='string' and type(evaluate)=='function')
    policies[slot]=policies[slot] or {};policies[slot][profile]=evaluate
end

local function Context(bot,item,phase,services)
    local enemies=services.nearby(bot,1599,true,BOT_MODE_NONE)
    local visible={}
    for _,enemy in pairs(enemies) do
        if Visible(enemy) and enemy:GetTeam()~=bot:GetTeam() and enemy:IsHero() and not J.IsSuspiciousIllusion(enemy) then visible[#visible+1]=enemy end
    end
    local mode=bot:GetActiveMode()
    local target=J.GetProperTarget(bot)
    if not Enemy(bot,target) or not target:IsHero() then target=nil end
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

local function EscapePoint(c,distance)
    local home=GetShopLocation(c.bot:GetTeam(),SHOP_HOME)
    local vector=home-c.location
    local length=math.sqrt(vector.x*vector.x+vector.y*vector.y)
    if length<distance+100 then return nil end
    for _,angle in ipairs({0,math.pi/6,-math.pi/6}) do
        local x,y=vector.x/length,vector.y/length
        local point=c.location+Vector(x*math.cos(angle)-y*math.sin(angle),x*math.sin(angle)+y*math.cos(angle),0)*distance
        if SafePoint(c,point,true) then return point end
    end
end

local function Jump(c)
    local distance=Special(c.item,'leap_distance',300)
    if c.name=='item_ogre_seal_totem' then distance=distance*math.max(1,Special(c.item,'max_bounces',2)) end
    -- 两种扑跳都向当前朝向前进；只在已朝向安全逃生方向时使用，不发转身/移动来抢动作。
    local facing=c.bot:GetFacing()*math.pi/180
    local point=c.location+Vector(math.cos(facing),math.sin(facing),0)*distance
    if c.retreat and c.danger and SafePoint(c,point,true) then return Intent('none',nil,'escape_facing') end
    if c.phase~='emergency' and c.target and not c.retreat then
        local before=GetUnitToUnitDistance(c.bot,c.target)
        if before>c.bot:GetAttackRange()+150 and GetUnitToLocationDistance(c.target,point)<before-150
            and SafePoint(c,point,false) then return Intent('none',nil,'pursuit_facing') end
    end
end

N.Handlers.item_pogo_stick=Jump
N.Handlers.item_ogre_seal_totem=Jump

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

local function FallenEnemies(c)
    if not c.fallenEnemies then
        c.fallenEnemies={}
        for _,enemy in pairs(GetUnitList(UNIT_LIST_ENEMY_HEROES)) do
            -- 覆盖落点周围当前可见英雄；交战人数另由Enemy筛选，不查询隐藏单位。
            if Visible(enemy) and enemy:IsHero() then c.fallenEnemies[#c.fallenEnemies+1]=enemy end
        end
    end
    return c.fallenEnemies
end

local function FallenPointPassable(point)
    return point~=nil and IsLocationPassable(point)
end

local function EntryReach(c)
    if not c.bot:IsRangedAttacker() then return c.bot:GetAttackRange() end
    if c.fallenReachChecked then return c.fallenReach end
    c.fallenReachChecked=true
    -- 仅在天崩可用、已有合法交战目标时，检查自己的短程范围技能；不看敌方冷却。
    for slot=0,23 do
        local ability=c.bot:GetAbilityInSlot(slot)
        if ability and not ability:IsPassive() and not ability:IsHidden() and ability:IsFullyCastable() then
            local damage=ability:GetDamageType()
            local radius=math.max(ability:GetAOERadius(),Special(ability,'radius'),Special(ability,'damage_radius'))
            local range=ability:GetCastRange()
            local noTarget=bit.band(ability:GetBehavior(),ABILITY_BEHAVIOR_NO_TARGET)~=0
            if (damage==DAMAGE_TYPE_PHYSICAL or damage==DAMAGE_TYPE_MAGICAL or damage==DAMAGE_TYPE_PURE)
                and radius>=150 and radius<=650 and (noTarget or (range>0 and range<=600)) then
                c.fallenReach=noTarget and radius or range
                return c.fallenReach
            end
        end
    end
end

local function CanFallenEntry(c,point)
    if c.phase=='emergency' or c.retreat or not c.target or not Enemy(c.bot,c.target) or c.hp<0.65
        or (c.recent<2.5 and c.hp<0.8) or not FallenPointPassable(point)
        or GetUnitToLocationDistance(c.bot,point)>c.range then return false end
    if c.mode~=BOT_MODE_ATTACK and c.mode~=BOT_MODE_ROAM and c.mode~=BOT_MODE_TEAM_ROAM and c.mode~=BOT_MODE_GANK then return false end
    if GetUnitToLocationDistance(c.target,point)>Special(c.item,'impact_radius',315) then return false end
    local reach=EntryReach(c)
    if not reach or GetUnitToUnitDistance(c.bot,c.target)<=math.max(350,reach+150) then return false end
    c.fallenBuildings=c.fallenBuildings or GetUnitList(UNIT_LIST_ENEMY_BUILDINGS)
    for _,tower in pairs(c.fallenBuildings) do
        if Visible(tower) and tower:IsTower() and GetUnitToLocationDistance(tower,point)<tower:GetAttackRange()+200 then return false end
    end
    local enemies,allies=0,0
    for _,enemy in ipairs(FallenEnemies(c)) do
        if Enemy(c.bot,enemy) and GetUnitToLocationDistance(enemy,point)<750 then enemies=enemies+1 end
    end
    c.fallenAllies=c.fallenAllies or GetUnitList(UNIT_LIST_ALLIED_HEROES)
    for _,ally in pairs(c.fallenAllies) do
        if ally~=c.bot and Visible(ally) and not ally:IsIllusion()
            and ally:GetHealth()/math.max(1,ally:GetMaxHealth())>=0.45
            and GetUnitToLocationDistance(ally,point)<900 then allies=allies+1 end
    end
    -- 单挑只为明显残血目标入场；进入多人阵形必须有相应友军支援，不把近战当作无条件强跳。
    if enemies==1 and allies==0 then return c.hp>=0.8 and c.target:GetHealth()/math.max(1,c.target:GetMaxHealth())<0.45 end
    return enemies>0 and allies>0 and enemies<=allies+1
end

N.Handlers.item_fallen_sky=function(c)
    if c.retreat and c.danger then
        local point=EscapePoint(c,c.range)
        if point then return Intent('location',point,'escape_landing') end
    elseif c.phase~='emergency' and c.target and GetUnitToUnitDistance(c.bot,c.target)<=c.range then
        local radius=Special(c.item,'impact_radius',315)
        local preferred=c.target:GetLocation()
        local aoe=c.services.aoe(c.bot,60006,true,true,preferred,c.range,radius,1,0)
        if aoe and aoe.count>=2 and GetUnitToLocationDistance(c.target,aoe.targetloc)<=radius
            and GetUnitToLocationDistance(c.bot,aoe.targetloc)<=c.range then preferred=aoe.targetloc end
        -- 允许直接落在目标脚下；只保留通行、范围和已有战斗准入，碰撞由原生修复处理。
        local point=c.services.fallenSafe(c.bot,preferred,FallenEnemies(c),c.range)
        if point and GetUnitToLocationDistance(c.target,point)<=radius and FallenPointPassable(point) then
            if SafePoint(c,point,false) then return Intent('location',point,'combat_landing') end
            if CanFallenEntry(c,point) then return Intent('location',point,'supported_burst_entry') end
        end
    end
end

N.Handlers.item_pyrrhic_cloak=function(c)
    -- 皮洛士不会减免输入伤害，保留在普通阶段；实际承压时才标记有效物理转伤目标。
    if c.phase=='emergency' or c.bot:HasModifier('modifier_item_pyrrhic_cloak') then return end
    local pressure=c.recent<2.5
    local best,bestScore
    for _,enemy in ipairs(c.enemies) do
        local attacking=enemy:GetAttackTarget()==c.bot or c.bot:WasRecentlyDamagedByHero(enemy,2.5)
        if attacking then pressure=true end
        if Enemy(c.bot,enemy) and enemy:IsHero() and J.CanCastAbilityOnTarget(enemy,false)
            and GetUnitToUnitDistance(c.bot,enemy)<=c.range then
            local physical=enemy:GetActualIncomingDamage(100,DAMAGE_TYPE_PHYSICAL)
            if physical>0 then
                -- 用公开减免估计同量物理转伤的收益，偏好交战目标与追兵，不读取隐藏装备/冷却。
                local ratio=enemy:GetHealth()/math.max(1,enemy:GetMaxHealth())
                local score=physical*(1.5-0.5*ratio)+(enemy==c.target and 35 or 0)+(attacking and 20 or 0)
                if not bestScore or score>bestScore then best,bestScore=enemy,score end
            end
        end
    end
    if pressure and best then return Intent('entity',best,c.retreat and 'pursuer_damage_redirect' or 'incoming_damage_redirect') end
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
    if action.kind=='none' then return Has(ABILITY_BEHAVIOR_NO_TARGET) end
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
                and FallenPointPassable(point) and (SafePoint(c,point,c.retreat) or CanFallenEntry(c,point))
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
    local evaluate=slotPolicies and (slotPolicies[Profile.GetProfile(bot)] or slotPolicies['*'])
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
    if Trace.ENABLED then pcall(Trace.FinalSite,bot,item,'neutral_items.lua:execute',
        action.kind=='none' and 'Action_UseAbility' or action.kind=='entity' and 'Action_UseAbilityOnEntity' or 'Action_UseAbilityOnLocation',action.target,nil,action.reason) end
    return true,'issued'
end

return N
