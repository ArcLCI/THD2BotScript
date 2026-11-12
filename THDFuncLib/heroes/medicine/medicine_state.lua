-- 梅蒂欣：一个决策入口；只保护已下单的前摇，不把毒场/反伤/狂乱持续期变成模式锁。
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Inventory=require(GetScriptDirectory()..'/THDFuncLib/heroes/medicine/medicine_inventory')
local G=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Tower=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local M={}
local Q,W,E,EX,R='ability_thdots_medicine01','ability_thdots_medicine02','ability_thdots_medicine03',
    'ability_thdots_medicineEx','ability_thdots_medicine04'
local QDOT='modifier_ability_thdots_medicine01_debuff'
local WSLOW='modifier_thdots_medicine02_debuff'
local AURA='modifier_ability_thdots_medicineEx_caster'
local EXSLOW='modifier_ability_thdots_medicineEx_target'
local REFLECT='modifier_thdots_medicine03_OnTakeDamage'
local TAUNT='modifier_ability_thdots_medicine_taunt'
local RDELAY='modifier_thdots_medicine04_delay'
local RACTIVE='modifier_thdots_medicine04_debuff'
local HORSE='modifier_item_horse_king_open'
local JUMP='modifier_item_nb9ball'
local function Now() return DotaTime() end
local function HP(u) return u:GetHealth()/math.max(1,u:GetMaxHealth()) end
local function Valid(u) return Actions.ValidTarget(u) end
local function Copy(p) return Vector(p.x,p.y,p.z) end
local function State(bot)
    bot.THD_Medicine=bot.THD_Medicine or {retry={},nextDecision=-90}
    return bot.THD_Medicine
end
function M.IsHero(bot) return bot~=nil and bot==GetBot() and bot:GetUnitName()=='npc_dota_hero_viper' end
function M.GetProfile(bot)
    local p=Profile.GetProfile(bot)
    return p=='frontline' and p or 'support'
end
local function Special(a,name,default)
    local n=a and a:GetSpecialValueFloat(name) or 0
    return n>0 and n or default
end
local function Ready(a)
    return a~=nil and not a:IsNull() and not a:IsHidden() and not a:IsPassive()
        and (a:IsItem() or a:GetLevel()>0) and a:IsFullyCastable()
end
local function Remaining(u,modifier)
    if not Valid(u) or not u:HasModifier(modifier) then return 0 end
    -- modifier索引属于当前单位；负值/无期限不当作可用的接控时间。
    local i=u:GetModifierByName(modifier)
    if i==nil or i<0 then return 0 end
    local n=u:GetModifierRemainingDuration(i)
    return type(n)=='number' and n>=0 and n or 0
end
local function Permanent(bot)
    local i=bot:GetModifierByName('modifier_item_wanbaochui')
    return i~=nil and i>=0 and bot:GetModifierStackCount(i)==99
end
local function Friendly(bot,u)
    return Valid(u) and u:IsHero() and u:GetTeam()==bot:GetTeam()
        and not u:HasModifier(RACTIVE) and not u:HasModifier(RDELAY) and not IsPossibleIllusion(u)
end
local function Enemy(bot,u)
    return Valid(u) and u:IsHero() and u:GetTeam()~=bot:GetTeam() and not IsPossibleIllusion(u)
        and not u:HasModifier(RACTIVE) and not u:IsInvulnerable()
end
local function SpellTarget(bot,u)
    return Enemy(bot,u) and not u:IsMagicImmune()
end
local function Range(a) return math.max(0,a:GetCastRange()-15) end
local function InRange(bot,a,u) return GetUnitToUnitDistance(bot,u)<=Range(a) end
local function Talent(bot,name)
    local a=bot:GetAbilityByName(name);return a~=nil and a:GetLevel()>0
end
local function Log(bot,event,kind,evidence)
    print(string.format('[BOT][Medicine] revision=R1-LANE-QW pid=%d t=%.3f event=%s kind=%s evidence=%s',
        bot:GetPlayerID(),Now(),event,kind,evidence or '-'))
end
local function ClearPending(bot,s,p)
    s.pending=nil
    if bot.THD_ActionProtection and bot.THD_ActionProtection.ability==p.handle then bot.THD_ActionProtection=nil end
end
function M.Protected(bot)
    if not M.IsHero(bot) or not bot:IsAlive() then return false end
    local p=bot.THD_Medicine and bot.THD_Medicine.pending
    if p and p.handle and not p.handle:IsNull()
    and (p.handle:IsInAbilityPhase() or p.handle:IsChanneling() or Now()<p.untilAt) then return true end
    for _,name in ipairs({Q,W,E,EX,R}) do
        local a=bot:GetAbilityByName(name)
        if a and (a:IsInAbilityPhase() or a:IsChanneling()) then return true end
    end
    return false
end
function M.Observe(bot)
    if not M.IsHero(bot) then return false end
    local s=State(bot)
    Inventory.ObserveSlots(bot)
    -- 永久槌是被动物品：游戏侧OnCreated授予并销毁成品，只观察实际99层，不发伪主动。
    if not s.permanentSeen and Permanent(bot) then s.permanentSeen=true;Log(bot,'observation','permanent','actual_stack_99') end
    local p=s.pending
    if not p then return false end
    if not bot:IsAlive() or p.handle:IsNull() then ClearPending(bot,s,p);return false end
    local a=p.handle
    local live=a:IsInAbilityPhase() or a:IsChanneling()
    p.phaseSeen=p.phaseSeen or live
    local observed=false
    if p.wanted~=nil then observed=a:GetToggleState()==p.wanted
    elseif p.kind=='jump' then
        observed=G.Distance(p.origin,bot:GetLocation())>=180 and G.Distance(p.point,bot:GetLocation())<=180
            and (not p.modifier or bot:HasModifier(p.modifier))
    elseif p.modifier then
        local u=p.target or bot
        observed=Valid(u) and u:HasModifier(p.modifier)
            and (not p.hadModifier or Remaining(u,p.modifier)>p.modifierRemaining+0.1)
    end
    -- 冷却变化只证明消耗；Q/W命中和R效果另记，不能把下单写成命中。
    local spent=a:GetCooldownTimeRemaining()>p.cooldown+0.01
    if p.field and spent then p.field.confirmed=true end
    if not live and Now()>=p.settleAt and (observed or (p.kind~='jump' and spent)) then
        Log(bot,'observation',p.kind,observed and (p.kind=='jump' and (p.modifier and 'position_and_buff' or 'position') or 'new_or_refreshed_visible_state') or 'cooldown_only_not_effect_proof')
        ClearPending(bot,s,p);return false
    end
    if not live and Now()>=p.untilAt then
        Log(bot,'unconfirmed',p.kind,'deadline_release')
        s.retry[a:GetName()]=Now()+0.5;ClearPending(bot,s,p);return false
    end
    return true
end
local function Submit(bot,s,a,kind,target,point,modifier,wanted)
    if not Ready(a) or Now()<(s.retry[a:GetName()] or -90) then return false end
    if a:IsItem() then if bot:IsMuted() then return false end
    elseif bot:IsSilenced() then return false end
    local cp=math.max(0,a:GetCastPoint())
    local p={handle=a,kind=kind,target=target,point=point,modifier=modifier,wanted=wanted,
        cooldown=a:GetCooldownTimeRemaining(),settleAt=Now()+cp+0.03,untilAt=Now()+cp+0.35}
    if modifier then
        local u=target or bot
        p.hadModifier=u:HasModifier(modifier);p.modifierRemaining=Remaining(u,modifier)
    end
    if kind=='w' or kind=='w_lane' or kind=='w_farm' then
        s.field={point=Copy(point),radius=Special(a,'radius',300),untilAt=Now()+cp+Special(a,'duration',5)}
        p.field=s.field
    end
    if kind=='jump' then p.origin=Copy(bot:GetLocation()) end
    s.pending=p
    Actions.Protect(bot,a,cp+0.35)
    bot.THD_CounterplayTailBlockAt=Now()
    if point then bot:Action_UseAbilityOnLocation(a,point)
    elseif target then bot:Action_UseAbilityOnEntity(a,target)
    else bot:Action_UseAbility(a) end
    Actions.NoteIssued(bot,'ability',target,point)
    Log(bot,'order',kind,'attempt_only')
    return true
end
local function LaneHarassContext(bot,mode)
    if mode==BOT_MODE_LANING then return true end
    -- 对线前12分钟，补刀/普攻模式仍按所在兵线消耗，不能因原生切模式就停用Q/W。
    if Now()>12*60 or (mode~=BOT_MODE_FARM and mode~=BOT_MODE_ATTACK) then return false end
    local lane=bot:GetAssignedLane()
    if lane~=LANE_TOP and lane~=LANE_MID and lane~=LANE_BOT then return false end
    return GetUnitToLocationDistance(bot,GetLaneFrontLocation(bot:GetTeam(),lane,0))<=1800
end
local function Context(bot)
    local mode=bot:GetActiveMode()
    local c={visible={},enemies={},allies={bot},retreat=mode==BOT_MODE_RETREAT,
        combat=mode==BOT_MODE_ATTACK or mode==BOT_MODE_ROAM or mode==BOT_MODE_TEAM_ROAM,
        lane=mode==BOT_MODE_LANING,nearest=math.huge,near=0}
    c.farm=mode==BOT_MODE_FARM or mode==BOT_MODE_PUSH_TOWER_TOP or mode==BOT_MODE_PUSH_TOWER_MID
        or mode==BOT_MODE_PUSH_TOWER_BOT or mode==BOT_MODE_DEFEND_TOWER_TOP
        or mode==BOT_MODE_DEFEND_TOWER_MID or mode==BOT_MODE_DEFEND_TOWER_BOT
    -- 每次决策只读一次可见英雄表；R受害者的1200范围不滥用受限的GetNearbyHeroes。
    for _,u in ipairs(GetUnitList(UNIT_LIST_ENEMY_HEROES)) do
        if Enemy(bot,u) then
            c.visible[#c.visible+1]=u
            local d=GetUnitToUnitDistance(bot,u)
            if d<1599 then c.enemies[#c.enemies+1]=u end
            c.nearest=math.min(c.nearest,d)
            if d<800 then c.near=c.near+1 end
        end
    end
    for _,u in ipairs(bot:GetNearbyHeroes(1599,false,BOT_MODE_NONE)) do
        if u~=bot and Friendly(bot,u) then c.allies[#c.allies+1]=u end
    end
    local target=bot:GetTarget()
    if not SpellTarget(bot,target) then target=bot:GetAttackTarget() end
    if SpellTarget(bot,target) then c.target=target end
    c.recent=bot:WasRecentlyDamagedByAnyHero(2)
    c.serious=(HP(bot)<0.3 and (c.recent or c.near>0))
        or (c.retreat and (HP(bot)<0.5 or bot:GetActiveModeDesire()>=0.95))
    c.laneHarass=not c.serious and not c.retreat and LaneHarassContext(bot,mode)
    return c
end
local function At(list,point,radius)
    local count,nearest=0,math.huge
    for _,u in ipairs(list) do
        local d=G.Distance(point,u:GetLocation());nearest=math.min(nearest,d)
        if d<=radius then count=count+1 end
    end
    return count,nearest
end
local function Pressure(c,u)
    -- 先守住受伤记录的同队权限；拒绝的句柄不参与压力评分。
    if u==nil or u:IsNull() or u:GetTeam()~=GetTeam() then
        return {attackers=0,dps=0,recent=false,magic=false,score=0}
    end
    local attackers,dps,casting=0,0,0
    for _,enemy in ipairs(c.enemies) do
        local d=GetUnitToUnitDistance(enemy,u)
        if enemy:GetAttackTarget()==u and d<=enemy:GetAttackRange()+200 then
            attackers=attackers+1;dps=dps+enemy:GetAttackDamage()/math.max(0.3,enemy:GetSecondsPerAttack())
        end
        if d<=900 and (enemy:IsCastingAbility() or enemy:IsChanneling()) then casting=casting+1 end
    end
    local recent=u:WasRecentlyDamagedByAnyHero(2)
    return {attackers=attackers,dps=dps,recent=recent,magic=casting>0 or (recent and attackers==0),
        score=attackers*2+(recent and 1 or 0)+(1-HP(u))*2}
end
local function Reserve(bot,a)
    local n=0
    for _,name in ipairs({E,R}) do
        local reserve=bot:GetAbilityByName(name)
        if reserve and reserve~=a and reserve:GetLevel()>0 then n=n+reserve:GetManaCost() end
    end
    return n
end
local function Budget(bot,a) return bot:GetMana()-a:GetManaCost()>=Reserve(bot,a) end
local function HeroHarassBudget(bot,a,c)
    if not c.laneHarass then return Budget(bot,a) end
    -- 双定位线上主动换血，只保留一次当前可用的E，不为普通消耗长期囤整套E+R蓝量。
    local e=bot:GetAbilityByName(E)
    local reserve=e and e:GetLevel()>0 and e:IsCooldownReady() and e:GetManaCost() or 0
    return bot:GetMana()-a:GetManaCost()>=reserve
end
local function Advice(a,u,dimension,delay,purpose)
    return Control.Evaluate(u,{ability=a,dimension=dimension,impactDelay=delay,purpose=purpose}).decision=='ALLOW'
end
local function PoisonAt(bot,s,c,u,delay)
    for _,name in ipairs({QDOT,WSLOW,EXSLOW,TAUNT}) do
        if Remaining(u,name)>delay+0.05 then return true end
    end
    local predicted=u:GetExtrapolatedLocation(delay)
    -- Aura的短linger不能当作整个光环已结束；须同时确认当前减益、载体余量和预测覆盖。
    if u:HasModifier(EXSLOW) then
        local ex=bot:GetAbilityByName(EX)
        local radius=Special(ex,'radius',350)+(Talent(bot,'special_bonus_unique_medicine_0') and 150 or 0)
        for _,carrier in ipairs(c.allies) do
            if Remaining(carrier,AURA)>delay+0.1 and GetUnitToUnitDistance(carrier,u)<radius-50
            and G.Distance(carrier:GetExtrapolatedLocation(delay),predicted)<radius-50 then return true end
        end
    end
    -- 自己已消耗W且目标当前确有减速时，预测仍在场内才计入持续刷新；不借用不可见场。
    local field=s.field
    if u:HasModifier(WSLOW) and field and field.confirmed and field.untilAt>Now()+delay+0.1
    and G.Distance(field.point,u:GetLocation())<field.radius-50
    and G.Distance(field.point,predicted)<field.radius-50 then return true end
    return false
end
local function Interrupted(u) return u:IsChanneling() or IsTeleporting(u) end
local function CastQ(bot,s,c,interruptOnly,heroesOnly)
    local a=bot:GetAbilityByName(Q)
    if not Ready(a) or bot:IsSilenced() then return false end
    local best,bestScore
    for _,u in ipairs(c.enemies) do
        if SpellTarget(bot,u) and InRange(bot,a,u) and not u:HasModifier('modifier_item_sphere_target') then
            local delay=a:GetCastPoint()+GetUnitToUnitDistance(bot,u)/1000+0.1
            local poison=PoisonAt(bot,s,c,u,delay)
            local interrupt=poison and Interrupted(u)
            local emergency=c.serious and (u:GetAttackTarget()==bot or GetUnitToUnitDistance(bot,u)<450)
            -- Q没有预先存在的梅蒂欣状态时只是上毒，不能当作即时打断。
            local useful=interrupt or emergency or (not c.retreat and (u==c.target or c.lane or c.laneHarass or c.combat))
            local purpose=interrupt and 'interrupt' or emergency and 'emergency' or nil
            local covered=not poison or Advice(a,u,'hard',delay,purpose)
            if useful and (not interruptOnly or interrupt) and covered and (purpose~=nil or HeroHarassBudget(bot,a,c)) then
                local score=(interrupt and 100 or emergency and 80 or 0)+(u==c.target and 25 or 0)
                    +(poison and 15 or 0)+(1-HP(u))*10
                -- 普通恢复只取第一段的保守价值，不假设毒必定持续三秒。
                if HP(bot)<0.65 and c.near<=1 and not c.recent then score=score+5 end
                if not bestScore or score>bestScore then best,bestScore=u,score end
            end
        end
    end
    if best then return Submit(bot,s,a,c.laneHarass and not interruptOnly and 'q_lane' or 'q',best,nil,QDOT) end
    if heroesOnly then return false end
    if not interruptOnly and HP(bot)<0.65 and bot:GetMaxHealth()-bot:GetHealth()>=90
    and c.near==0 and not c.recent and not c.retreat and Budget(bot,a) then
        local occupied=false
        for _,ally in ipairs(c.allies) do
            if ally~=bot and GetUnitToUnitDistance(bot,ally)<1000 and ally:GetAttackTarget() then occupied=true;break end
        end
        if not occupied then
            for _,creep in ipairs(bot:GetNearbyCreeps(math.min(1599,Range(a)),true)) do
                if Valid(creep) and not creep:IsMagicImmune() and creep:GetHealth()>200 and InRange(bot,a,creep) then
                    return Submit(bot,s,a,'q_recover',creep,nil,QDOT)
                end
            end
        end
    end
    return false
end
local function RLegal(bot,a,u,upgraded)
    return SpellTarget(bot,u) and InRange(bot,a,u) and not u:HasModifier(RDELAY)
        and not u:HasModifier(RACTIVE) and not u:HasModifier('modifier_ability_thdots_flandrev2_naotan')
        and (upgraded or (not u:HasModifier('modifier_item_sphere_target') and not u:HasModifier('modifier_item_dragon_star_buff')))
end
local function RInterrupt(bot,s,c)
    local a=bot:GetAbilityByName(R)
    if not Ready(a) or bot:IsSilenced() or bot:HasModifier('modifier_item_wanbaochui') then return false end
    for _,u in ipairs(c.enemies) do
        -- 未强化R只用真实前摇计打断；强化后的2.5秒延迟绝不占这个入口。
        if RLegal(bot,a,u,false) and Interrupted(u) and Advice(a,u,'hard',a:GetCastPoint(),'interrupt') then
            return Submit(bot,s,a,'r_interrupt',u,nil,RACTIVE)
        end
    end
    return false
end
local function CastR(bot,s,c,emergencyOnly)
    local a=bot:GetAbilityByName(R)
    if not Ready(a) or bot:IsSilenced() then return false end
    local upgraded=bot:HasModifier('modifier_item_wanbaochui')
    local best,bestScore
    for _,u in ipairs(c.enemies) do
        if RLegal(bot,a,u,upgraded) then
            local victim=u:GetAttackTarget()
            local threat=victim and Friendly(bot,victim) and (HP(victim)<0.55 or c.retreat)
            local isolate=not upgraded and ((c.serious and (victim==bot or GetUnitToUnitDistance(bot,u)<450)) or threat)
            local recipients,close=0,0
            for _,other in ipairs(c.visible) do
                if other~=u and other:GetTeam()==u:GetTeam() then
                    local d=GetUnitToUnitDistance(u,other)
                    if d<=1200 then recipients=recipients+1 end
                    if d<=900 then close=close+1 end
                end
            end
            local finishing=false
            if HP(u)<=0.25 then
                for _,ally in ipairs(c.allies) do if ally:GetAttackTarget()==u then finishing=true;break end end
            end
            -- 敌方受伤历史不可读，改用双方当前可见的攻击关系判断交战。
            local engaged=victim and Friendly(bot,victim)
            if not engaged then
                for _,ally in ipairs(c.allies) do
                    if Friendly(bot,ally) and ally:GetAttackTarget()==u
                    and GetUnitToUnitDistance(ally,u)<=ally:GetAttackRange()+200 then
                        engaged=true
                        break
                    end
                end
            end
            local ordinary=not c.retreat and c.combat and not finishing and recipients>0
                and (not upgraded or (close>=2 and engaged))
            local purpose=isolate and 'emergency' or nil
            local delay=a:GetCastPoint()+(upgraded and 2.5 or 0)
            if (isolate or (not emergencyOnly and ordinary)) and Advice(a,u,'hard',delay,purpose) then
                local dps=u:GetAttackDamage()/math.max(0.3,u:GetSecondsPerAttack())
                local score=(isolate and 1000 or 0)+(threat and 180 or 0)+math.min(400,dps)*0.5
                    +recipients*45+close*25-GetUnitToUnitDistance(bot,u)*0.03
                if not bestScore or score>bestScore then best,bestScore=u,score end
            end
        end
    end
    if best then return Submit(bot,s,a,'r',best,nil,upgraded and RDELAY or RACTIVE) end
    return false
end
local function ETarget(bot,c,a)
    local best,bestScore
    local taunt=Talent(bot,'special_bonus_unique_medicine_4')
    for _,u in ipairs(c.allies) do
        if Friendly(bot,u) and InRange(bot,a,u)
        and (not u:HasModifier(REFLECT) or (Remaining(u,REFLECT)>0 and Remaining(u,REFLECT)<0.25)) then
            local p=Pressure(c,u)
            local control=0
            if taunt then
                for _,enemy in ipairs(c.enemies) do
                    if SpellTarget(bot,enemy) and GetUnitToUnitDistance(u,enemy)<=450
                    and Advice(a,enemy,'hard',a:GetCastPoint(),c.serious and 'emergency' or nil) then control=control+1 end
                end
            end
            -- E是反伤及光环载体，不把低血量单独当作治疗理由。
            if p.attackers>0 or (p.recent and At(c.enemies,u:GetLocation(),700)>0) or control>0 then
                local score=p.score+control*3+(u==bot and M.GetProfile(bot)=='frontline' and p.attackers>0 and 3 or 0)
                if not bestScore or score>bestScore then best,bestScore=u,score end
            end
        end
    end
    return best
end
local function CastE(bot,s,c)
    local a=bot:GetAbilityByName(E)
    if not Ready(a) or bot:IsSilenced() then return false end
    local target=ETarget(bot,c,a)
    return target~=nil and Submit(bot,s,a,'e',target,nil,REFLECT) or false
end
local function Clamp(origin,point,radius)
    local d=G.Distance(origin,point)
    if d<=radius then return point end
    return Vector(origin.x+(point.x-origin.x)*radius/d,origin.y+(point.y-origin.y)*radius/d,origin.z)
end
local function CastW(bot,s,c,heroesOnly)
    local a=bot:GetAbilityByName(W)
    if not Ready(a) or bot:IsSilenced() then return false end
    local radius=Special(a,'radius',300)
    local best,bestScore
    for _,u in ipairs(c.enemies) do
        if SpellTarget(bot,u) then
            local wanted=c.retreat and (u:GetAttackTarget()==bot or GetUnitToUnitDistance(bot,u)<600)
                or (not c.retreat and (u==c.target or c.combat or c.lane or c.laneHarass))
            local predicted=u:GetExtrapolatedLocation(a:GetCastPoint()+0.1)
            local point=Clamp(bot:GetLocation(),predicted,Range(a))
            if wanted and G.Distance(point,predicted)<=radius-60 and (c.serious or HeroHarassBudget(bot,a,c)) then
                local count=0
                for _,other in ipairs(c.enemies) do
                    if G.Distance(other:GetExtrapolatedLocation(a:GetCastPoint()+0.1),point)<=radius-30 then count=count+1 end
                end
                local score=count*20+(u==c.target and 15 or 0)+(PoisonAt(bot,s,c,u,0.3) and 0 or 10)
                if not bestScore or score>bestScore then best,bestScore=point,score end
            end
        end
    end
    if best then return Submit(bot,s,a,c.laneHarass and 'w_lane' or 'w',nil,best) end
    if heroesOnly then return false end
    -- 持续毒场不按瞬时技能伤害算补刀；只在显式打钱/推守或无人占线时清三只以上。
    local alliedCore=false
    if c.lane then
        for _,ally in ipairs(c.allies) do
            if ally~=bot and ally:GetAttackTarget()~=nil and GetUnitToUnitDistance(bot,ally)<1000 then alliedCore=true;break end
        end
    end
    if not c.retreat and c.near==0 and (c.farm or (c.lane and not alliedCore)) and Budget(bot,a) then
        local creeps=bot:GetNearbyCreeps(math.min(1599,Range(a)+radius),true)
        for _,u in ipairs(creeps) do
            if Valid(u) and not u:IsMagicImmune() then
                local point=Clamp(bot:GetLocation(),u:GetLocation(),Range(a))
                local count=0
                for _,other in ipairs(creeps) do if Valid(other) and G.Distance(point,other:GetLocation())<radius-30 then count=count+1 end end
                if count>=3 then return Submit(bot,s,a,'w_farm',nil,point) end
            end
        end
    end
    return false
end
local function LaneHarass(bot,s,c)
    if not c.laneHarass then return false end
    -- 只选敌方英雄：W可单人起手，随后Q接毒；W不可用时Q也能直接上毒消耗。
    return CastW(bot,s,c,true) or CastQ(bot,s,c,false,true)
end
local function CastEx(bot,s,c)
    local a=bot:GetAbilityByName(EX)
    if not Ready(a) or bot:IsSilenced() or bot:HasModifier(AURA) then return false end
    local radius=Special(a,'radius',350)+(Talent(bot,'special_bonus_unique_medicine_0') and 150 or 0)
    if not (c.combat or c.retreat or c.recent) then return false end
    -- 自身E会附送同一个光环，不能在已经可用的自E之前浪费Ex。
    local e=bot:GetAbilityByName(E)
    if Ready(e) and ETarget(bot,c,e)==bot then return false end
    for _,u in ipairs(c.enemies) do
        if SpellTarget(bot,u) and GetUnitToUnitDistance(bot,u)<=radius-15 then
            return Submit(bot,s,a,'ex',nil,nil,AURA)
        end
    end
    return false
end
local function Defense(bot,s,c)
    if bot:IsMuted() then return false end
    local p=Pressure(c,bot)
    local lamp=Inventory.Item(bot,'item_tsundere')
    if Ready(lamp) and not bot:HasModifier('modifier_item_tsundere_invulnerable')
    and ((HP(bot)<0.4 and (p.recent or p.attackers>0)) or (HP(bot)<0.7 and (bot:IsRooted() or bot:IsSilenced()) and c.near>0))
    and Submit(bot,s,lamp,'lamp',nil,nil,'modifier_item_tsundere_invulnerable') then return true end
    local ticket=Inventory.Item(bot,'item_hakurei_ticket')
    if Ready(ticket) then
        local total,urgent=0,false
        for _,u in ipairs(c.allies) do
            if Friendly(bot,u) and GetUnitToUnitDistance(bot,u)<=Special(ticket,'feast_radius',900)
            and not u:HasModifier('modifier_item_hakurei_ticket_feast_buff') then
                local effective=math.min(250+u:GetMaxHealth()*0.1,u:GetMaxHealth()-u:GetHealth())
                total=total+effective
                if HP(u)<0.45 and u:WasRecentlyDamagedByAnyHero(2) and effective>150 then urgent=true end
            end
        end
        if (urgent or total>=500 or (HP(bot)<0.7 and total>=250))
        and Submit(bot,s,ticket,'heal',nil,nil,'modifier_item_hakurei_ticket_feast_buff') then return true end
    end
    local mirror=Inventory.Item(bot,'item_green_dam')
    if Ready(mirror) then
        local target,score
        for _,u in ipairs(c.allies) do
            -- 先筛选友军，再读取压力及血量，保留原护盾评分。
            if Friendly(bot,u) and InRange(bot,mirror,u) and not u:HasModifier('modifier_item_green_dam_barrier') then
                local pressure=Pressure(c,u)
                if pressure.magic and (pressure.recent or HP(u)<0.6) then
                    if not score or pressure.score>score then target,score=u,pressure.score end
                end
            end
        end
        if target and Submit(bot,s,mirror,'mirror',target,nil,'modifier_item_green_dam_barrier') then return true end
    end
    if (p.recent or p.attackers>0) and HP(bot)<0.85 then
        for _,name in ipairs({'item_trinity','item_esdw'}) do
            local shield=Inventory.Item(bot,name)
            local modifier=name=='item_trinity' and 'modifier_item_trinity_active_shield' or 'modifier_item_esdw_active_shield'
            if Ready(shield) and not bot:HasModifier('modifier_item_trinity_active_shield')
            and not bot:HasModifier('modifier_item_esdw_active_shield')
            and Submit(bot,s,shield,'shield',nil,nil,modifier) then return true end
        end
    end
    local scarf=Inventory.Item(bot,'item_xuenvdeweijin')
    if Ready(scarf) and not bot:HasModifier('modifier_item_xuenvdeweijin_shield') and p.attackers>0
    and Submit(bot,s,scarf,'scarf',nil,nil,'modifier_item_xuenvdeweijin_shield') then return true end
    return false
end
local function Root(bot,s,c)
    if bot:IsMuted() then return false end
    local a=Inventory.Item(bot,'item_morenjingjuan')
    if not Ready(a) then a=Inventory.Item(bot,'item_tentacle') end
    if not Ready(a) then return false end
    local moren=a:GetName()=='item_morenjingjuan'
    for _,u in ipairs(c.enemies) do
        if SpellTarget(bot,u) and InRange(bot,a,u) then
            local emergency=c.serious and (u:GetAttackTarget()==bot or GetUnitToUnitDistance(bot,u)<400)
            local useful=emergency or (not c.retreat and c.combat and u==c.target)
            local purpose=emergency and 'emergency' or nil
            -- 经卷是禁位移/锚定，降魔杵是定身，均不冒充通用打断；它们也不构成Q的毒状态。
            local ownCovered=Remaining(u,'modifier_item_morenjingjuan_antiblink')>a:GetCastPoint()+0.1
                or Remaining(u,'modifier_item_tentacle_root')>a:GetCastPoint()+0.1
            if useful and (emergency or not ownCovered) and not u:HasModifier('modifier_item_sphere_target')
            and Advice(a,u,'movement',a:GetCastPoint(),purpose) then
                return Submit(bot,s,a,'root',u,nil,moren and 'modifier_item_morenjingjuan_antiblink' or 'modifier_item_tentacle_root')
            end
        end
    end
    return false
end
local function Point(origin,angle,distance)
    local r=math.rad(angle);return Vector(origin.x+math.cos(r)*distance,origin.y+math.sin(r)*distance,origin.z)
end
local function Direction(origin,p) return math.deg(math.atan2(p.y-origin.y, p.x-origin.x)) end
local function Landing(bot,c,point,escape)
    local origin=bot:GetLocation()
    if not IsLocationVisible(point) or not IsRadiusVisible(point,180) or not IsLocationPassable(point)
    or GetHeightLevel(origin)~=GetHeightLevel(point) then return false end
    for _,angle in ipairs({0,90,180,270}) do if not IsLocationPassable(Point(point,angle,96)) then return false end end
    local foe=bot:GetTeam()==TEAM_RADIANT and TEAM_DIRE or TEAM_RADIANT
    if G.Distance(point,GetShopLocation(foe,SHOP_HOME))<1700 then return false end
    c.towers=c.towers or Tower.Observe(bot,'medicine').towers
    c.zones=c.zones or Zones.Get(bot)
    return G.ValidateMovementSegment(origin,point,c.towers,100) and G.ValidateMovementSegment(origin,point,c.zones,64)
end
local function Jump(bot,s,c,escape)
    if bot:IsMuted() or bot:IsRooted() then return false end
    local a=Inventory.Item(bot,'item_nb9ball')
    if not Ready(a) then a=Inventory.Item(bot,'item_wanmeitiaoyuezhuangzhi') end
    if not Ready(a) then return false end
    local nb=a:GetName()=='item_nb9ball'
    if nb and bot:HasModifier(JUMP) then return false end
    -- 服务端GetCastRange=99999不用于Bot落点；只取已核对KV基础距离并留40余量。
    local range=(nb and Special(a,'AbilityCastRange',999) or Special(a,'distance',499))-40
    local origin=bot:GetLocation()
    local landing
    if escape and ((c.retreat and (c.recent or c.near>0)) or c.serious) then
        local home=GetShopLocation(bot:GetTeam(),SHOP_HOME)
        local distance=G.Distance(origin,home)
        if distance<350 then return false end
        local best=-math.huge
        for _,offset in ipairs({0,-30,30,-60,60}) do
            local point=Point(origin,Direction(origin,home)+offset,math.min(range,distance-100))
            local count,nearest=At(c.visible,point,800)
            local progress=distance-G.Distance(point,home)
            if progress>=100 and G.Distance(origin,point)>=250 and count<=c.near
            and nearest>=550 and nearest>=c.nearest+150 and Landing(bot,c,point,true) then
                local score=math.min(1800,nearest)+progress*0.2
                if score>best then best,landing=score,point end
            end
        end
    elseif not escape and not c.retreat and not c.serious and HP(bot)>=0.65 then
        local e=bot:GetAbilityByName(E)
        if Ready(e) then
            for _,ally in ipairs(c.allies) do
                -- 先确认支援对象为有效友军，再读取压力及距离。
                if ally~=bot and Friendly(bot,ally) then
                    local p=Pressure(c,ally)
                    local distance=GetUnitToUnitDistance(bot,ally)
                    if p.attackers>0 and distance>Range(e) and distance<=Range(e)+range-100 then
                        local point=Clamp(origin,ally:GetLocation(),math.min(range,distance-Range(e)+100))
                        local count=At(c.visible,point,800)
                        if count<=At(c.allies,point,950) and count<=2 and Landing(bot,c,point,false) then landing=point;break end
                    end
                end
            end
        end
    end
    if landing then return Submit(bot,s,a,'jump',nil,landing,nb and JUMP or nil) end
    return false
end
local function Maintenance(bot,s,c)
    if bot:IsMuted() then return false end
    local flute=Inventory.Item(bot,'item_bone_flute')
    if Ready(flute) and not bot:HasModifier('modifier_item_bone_flute_play_buff')
    and ((c.combat and c.near>0) or (c.retreat and c.nearest<1000))
    and Submit(bot,s,flute,'flute',nil,nil,'modifier_item_bone_flute_play_buff') then return true end
    local horse=Inventory.Item(bot,'item_horse_king')
    if Ready(horse) and Now()>=(s.horseAt or -90) then
        local drain=bot:GetMaxMana()*Special(horse,'onopen_spend_mana_percent',3)/100
        local upgrade=Inventory.Slot(bot,'item_gap_creator',8)>=0 and Inventory.Slot(bot,'item_wanmeitiaoyuezhuangzhi',8)>=0
        local wanted=(c.combat or c.retreat) and c.nearest<1100 and bot:GetMana()>=Reserve(bot,horse)+drain*2 and not upgrade
        if horse:GetToggleState()~=wanted and Submit(bot,s,horse,'horse',nil,nil,nil,wanted) then s.horseAt=Now()+0.5;return true end
    end
    return false
end
function M.Think(bot)
    if not M.IsHero(bot) then return false end
    local s=State(bot)
    if M.Observe(bot) then return true end
    if not bot:IsAlive() then return true end
    if M.Protected(bot) or Actions.Protected(bot) or bot:IsStunned() or bot:IsHexed() then return true end
    if Now()<s.nextDecision then return false end
    s.nextDecision=Now()+0.12
    local q=bot:GetAbilityByName(Q)
    if q and q:GetAutoCastState() then q:ToggleAutoCast() end
    local c=Context(bot)
    -- 每次回调最多一个英雄动作；物品救命及可靠打断先于普通毒场连招。
    if Defense(bot,s,c) or Jump(bot,s,c,true) or CastQ(bot,s,c,true) or RInterrupt(bot,s,c)
    or CastR(bot,s,c,true) or CastE(bot,s,c) or LaneHarass(bot,s,c) or CastR(bot,s,c,false) or CastEx(bot,s,c)
    or Root(bot,s,c) or CastW(bot,s,c) or CastQ(bot,s,c,false) or Maintenance(bot,s,c)
    or Jump(bot,s,c,false) then return true end
    return false
end
return M
