-- 永琳W修正R5/R2装备：持续观察、治疗箭路风险及Gank交接识别；急救与施法保护优先。
-- ROAM也可独立进入本模块，显式加载共享物品入口，不依赖英雄脚本的加载顺序。
require(GetScriptDirectory()..'/thd2_item_usage')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Prediction=require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local CombatPower=require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Coordinator=require(GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_coordinator')
local G=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local Towers=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Rescue=require(GetScriptDirectory()..'/THDFuncLib/item_rescue')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local S={}
local Q,W,E,R,EX='disruptor_kinetic_field','ability_thdots_eirin02','ability_thdots_eirin03',
    'ability_thdots_eirin04','ability_thdots_eirinex'
local VEIL,POTION,INJECTION='modifier_ability_thdots_eirin03_effect',
    'modifier_ability_thdots_eirin04_effect','modifier_ability_thdots_eirinex'
local HEAL_LOCK,MIRROR='modifier_item_hakurei_ticket_feast_buff','modifier_item_green_dam_barrier'
local SCAN_INTERVAL,ARROW_INTERVAL,MOVE_INTERVAL=0.10,0.20,0.20
local WARM_LIMIT,GANK_OFFER_TTL,GANK_HANDOFF_TTL=16,0.45,0.50
local CONTROL_MODIFIERS={'modifier_stunned','modifier_bashed','modifier_hexed','modifier_rooted',
    'modifier_bane_nightmare','modifier_item_yukkuri_stick_debuff'}

local function Copy(p) return Vector(p.x,p.y,p.z) end
local function Distance(a,b) return G.Distance(a,b) end
local function HP(u) return u:GetHealth()/math.max(1,u:GetMaxHealth()) end
local function Visible(u) return u~=nil and not u:IsNull() and u:IsAlive() and u:CanBeSeen() end
function S.IsHero(bot)
    return bot~=nil and bot==GetBot() and not bot:IsNull() and bot:GetTeam()==GetTeam()
        and bot:GetUnitName()=='npc_dota_hero_silencer' and not bot:IsIllusion()
        and bot:GetAbilityByName(W)~=nil
end
local function State(bot)
    bot.THD_Eirin=bot.THD_Eirin or {nextScan=-math.huge,nextArrow=-math.huge,nextThink=-math.huge,
        nextMove=-math.huge,nextGankCheck=-math.huge,retryAt=-math.huge,lastCastAt=-math.huge,
        serial=0,health={},channels={}}
    return bot.THD_Eirin
end
local function Log(bot,event,reason,detail)
    print(string.format('[BOT][Eirin] revision=R5 pid=%d t=%.3f event=%s reason=%s %s',
        bot:GetPlayerID(),DotaTime(),event,reason or 'none',detail or ''))
end
local function Friendly(bot,u)
    -- IsIllusion及受伤记录只作用于已经确认同队的单位；敌方幻象仍可能挡箭。
    return Visible(u) and u:IsHero() and u:GetTeam()==GetTeam() and u:GetTeam()==bot:GetTeam()
        and not u:IsIllusion() and not u:IsInvulnerable()
end
local function Enemy(bot,u)
    return Visible(u) and u:IsHero() and u:GetTeam()~=bot:GetTeam() and not u:IsInvulnerable()
end
local function RealEnemy(bot,u) return Enemy(bot,u) and not J.IsSuspiciousIllusion(u) end
local function Ready(a)
    return a~=nil and not a:IsNull() and not a:IsHidden() and a:IsActivated()
        and (a:IsItem() or a:GetLevel()>0) and a:IsFullyCastable()
end
local function Special(a,key,fallback)
    local value=a and a:GetSpecialValueFloat(key) or 0
    return type(value)=='number' and value>0 and value or fallback
end
local function Item(bot,name)
    for slot=0,5 do local item=bot:GetItemInSlot(slot);if item and item:GetName()==name then return item end end
end
local function Range(a) return math.max(0,a:GetCastRange()-15) end
local function InRange(bot,a,u) return GetUnitToUnitDistance(bot,u)<=Range(a) end
local function Talent(bot,name)
    local ability=bot:GetAbilityByName(name)
    return ability~=nil and ability:GetLevel()>0
end
local function Remaining(u,name)
    if not Visible(u) or not u:HasModifier(name) then return 0 end
    local index=u:GetModifierByName(name)
    return index~=nil and index>=0 and math.max(0,u:GetModifierRemainingDuration(index)) or 0
end
local function ControlRemaining(u)
    local value=0
    for _,name in ipairs(CONTROL_MODIFIERS) do value=math.max(value,Remaining(u,name)) end
    return value
end
local function HardDisabled(u) return u:IsStunned() or u:IsHexed() or u:IsNightmared() or u:IsRooted() end
local function Hurt(bot,u,seconds) return Friendly(bot,u) and u:WasRecentlyDamagedByAnyHero(seconds) end
local function Fighting(bot,u)
    local target=u:GetAttackTarget()
    return Enemy(bot,target) and GetUnitToUnitDistance(u,target)<=u:GetAttackRange()+200
end
local function Attacking(u)
    local target=u:GetAttackTarget()
    return Visible(target) and target:GetTeam()~=u:GetTeam() and not u:IsDisarmed()
        and GetUnitToUnitDistance(u,target)<=u:GetAttackRange()+200
end
local function Toward(origin,point,length)
    local distance=Distance(origin,point)
    if distance<1 then return Copy(origin) end
    return origin+(point-origin)*(math.min(distance,length)/distance)
end
local function CanSpend(bot,a,urgent)
    if not Ready(a) then return false end
    if a:IsItem() then return not bot:IsMuted() end
    if bot:IsSilenced() then return false end
    if urgent then return true end
    local reserve=0
    for _,name in ipairs({R,Q}) do
        local reserved=bot:GetAbilityByName(name)
        -- 留蓝看技能是否已学且冷却结束，不因当前蓝量不足而反过来取消R预算。
        if reserved~=a and reserved and not reserved:IsNull() and reserved:GetLevel()>0
            and reserved:IsActivated() and not reserved:IsHidden() and reserved:GetCooldownTimeRemaining()<=0 then
            reserve=reserve+reserved:GetManaCost()
        end
    end
    return bot:GetMana()-a:GetManaCost()>=reserve
end

local function MagicSource(bot,enemy,ability)
    return Enemy(bot,enemy) and ability~=nil and not ability:IsNull()
        and ability:GetDamageType()==DAMAGE_TYPE_MAGICAL
        and not enemy:HasModifier('modifier_item_pomojinlingli')
end
local function Pressure(bot,c,ally,lossRate)
    local p={near=0,attackers=0,magic=false,lossRate=lossRate or 0,score=0}
    local point=ally:GetLocation()
    for _,enemy in ipairs(c.enemies) do
        if Enemy(bot,enemy) then
            local distance=Distance(point,enemy:GetLocation())
            if distance<=900 then p.near=p.near+1 end
            if enemy:GetAttackTarget()==ally and distance<=enemy:GetAttackRange()+180
                and not enemy:IsDisarmed() and not enemy:IsStunned() then p.attackers=p.attackers+1 end
            local active=enemy:GetCurrentActiveAbility()
            if MagicSource(bot,enemy,active) and (enemy:IsUsingAbility() or enemy:IsChanneling())
                and distance<=math.max(300,active:GetCastRange()+200)
                and enemy:IsFacingLocation(point,40) then p.magic=true end
        end
    end
    if GetUnitToUnitDistance(bot,ally)<=1200 then
        for _,projectile in pairs(ally:GetIncomingTrackingProjectiles() or {}) do
            if not projectile.is_attack and MagicSource(bot,projectile.caster,projectile.ability) then p.magic=true end
        end
    end
    p.recent=Hurt(bot,ally,2)
    p.active=p.attackers>0 or p.magic or (p.near>0 and p.recent)
    p.focus=p.attackers>=2 or (p.recent and (p.attackers>0 or p.magic))
    p.score=p.attackers*110+(p.magic and 120 or 0)+(p.recent and p.near>0 and 60 or 0)
    p.life=p.lossRate>1 and ally:GetHealth()/p.lossRate or math.huge
    return p
end
local function GankContext(bot,now)
    local s,task=State(bot),Tasks.Active(bot,'roam')
    local mission=Coordinator.GetMission(bot)
    local hint=s.gankHint
    -- validUntil只约束候选提交；已提交使命沿用执行器的归属、期限和进展判断。
    local owned=bot:GetActiveMode()==BOT_MODE_ROAM and task and task.provider=='gank'
        and now<(task.deadline or math.huge) and Tasks.IsExecutionActive(bot,'roam')
    -- Start可能把待提交使命换成当前使命；仅在同key/generation的短交接窗桥接引用。
    local bridged=owned and mission and hint and hint.stage=='handoff' and now<hint.untilAt
        and hint.mission==mission and hint.key==task.key and hint.generation==task.generation
        and hint.target==mission.target
    if mission and owned and (task.mission==mission or bridged) then
        local hold=mission.phase~='approach' and mission.phase~='engage'
        if hold then return nil,true,nil,'committed' end
        local target=mission.target
        if Coordinator.IsMissionTargetValid(bot,mission,target)
            and (not task.target or task.target==target) then
            return target,false,mission.missionID,bridged and 'handoff' or 'committed'
        end
    end
    -- 只读已准入的短报价，不申请模式、延长使命或在集结阶段提前开战。
    if hint and hint.stage=='offered' and now<hint.untilAt
        and hint.mission==Coordinator.GetExecutionCandidate(bot)
        and hint.target==hint.mission.target
        and (hint.mission.phase=='approach' or hint.mission.phase=='engage')
        and not J.IsRetreating(bot) and not J.IsSeriouslyRetreating(bot)
        and Coordinator.IsMissionTargetValid(bot,hint.mission,hint.mission.target) then
        return hint.mission.target,false,hint.mission.missionID,'offered'
    end
    return nil,false,nil,'none'
end
local function Context(bot,force)
    local s,now=State(bot),DotaTime()
    local target,hold,mission,stage=GankContext(bot,now)
    local origin=bot:GetLocation()
    local changed=s.context and (s.context.gankTarget~=target or s.context.gankHold~=hold
        or s.context.gankMission~=mission or s.context.gankStage~=stage
        or (s.context.origin and Distance(origin,s.context.origin)>400))
    if not force and s.context and not changed and now<s.nextScan then return s.context end
    -- 使命切换只失效本Bot的箭候选，避免同帧接手Gank时沿用普通战斗的旧射线。
    if changed then s.arrows=nil;s.nextArrow=-math.huge end
    local c={at=now,origin=Copy(origin),allies={},enemies={},blockers={},pressure={},channelRemaining={}}
    c.gankTarget,c.gankHold,c.gankMission,c.gankStage=target,hold,mission,stage
    local seen={}
    for _,list in ipairs({GetUnitList(UNIT_LIST_ALLIED_HEROES),GetUnitList(UNIT_LIST_ENEMY_HEROES)}) do
        for _,u in pairs(list or {}) do
            if not seen[u] and Visible(u) and u:IsHero() and GetUnitToUnitDistance(bot,u)<=3500 then
                seen[u]=true
                if u~=bot and not u:IsInvulnerable() then c.blockers[#c.blockers+1]=u end
                if Friendly(bot,u) then c.allies[#c.allies+1]=u
                elseif Enemy(bot,u) then c.enemies[#c.enemies+1]=u end
            end
        end
    end
    if not seen[bot] then c.allies[#c.allies+1]=bot end
    local health,channels={},{}
    for _,ally in ipairs(c.allies) do
        local previous=s.health[ally]
        local elapsed=previous and now-previous.at or 0
        local loss=elapsed>=0.05 and elapsed<=0.8 and math.max(0,(previous.health-ally:GetHealth())/elapsed) or 0
        health[ally]={at=now,health=ally:GetHealth()}
        c.pressure[ally]=Pressure(bot,c,ally,loss)
    end
    for _,enemy in ipairs(c.enemies) do
        local active=enemy:GetCurrentActiveAbility()
        local channeling=enemy:IsChanneling() and active~=nil and not active:IsNull()
        local previous=s.channels[enemy]
        local since
        if channeling and previous and now-previous.at<=0.25 then
            if previous.channeling and previous.ability==active then since=previous.since
            elseif not previous.channeling then since=previous.at end
        end
        channels[enemy]={at=now,channeling=channeling,ability=active,since=since}
        -- 只对实际观察到的读条起点估算余时，首次见到一个已在读条的敌人不猜起点。
        if channeling and since then c.channelRemaining[enemy]=math.max(0,active:GetChannelTime()-(now-since)) end
    end
    s.health,s.channels,s.context,s.nextScan=health,channels,c,now+SCAN_INTERVAL
    return c
end

local function WarmArrowPrediction(bot)
    local s,now=State(bot),DotaTime()
    if now<(s.nextWarm or -math.huge) then return end
    s.nextWarm=now+SCAN_INTERVAL
    local c=Context(bot)
    local seen,count={},0
    local function Sample(u)
        if count<WARM_LIMIT and u~=bot and not seen[u] and Visible(u) and u:IsHero() then
            seen[u],count=true,count+1
            Prediction.Predict(bot,u,0) -- 只续期可见位置历史，不做远期预测或发单。
        end
    end
    if c.gankTarget then Sample(c.gankTarget) end
    for _,u in ipairs(c.allies) do if count>=WARM_LIMIT then break end;Sample(u) end
    for _,u in ipairs(c.enemies) do
        if count>=WARM_LIMIT then break end
        if RealEnemy(bot,u) then Sample(u) end
    end
    -- 幻象仍是几何障碍；优先续期真实目标后，在固定预算内补充障碍历史。
    for _,u in ipairs(c.blockers) do if count>=WARM_LIMIT then break end;Sample(u) end
end

function S.WarmArrowPrediction(bot)
    if S.IsHero(bot) and bot:IsAlive() then WarmArrowPrediction(bot) end
end

local function Observe(bot)
    local s,now=State(bot),DotaTime()
    local pending=s.pending
    if not pending then return false end
    local ability=pending.ability
    local live=ability and not ability:IsNull() and (ability:IsInAbilityPhase() or ability:IsChanneling())
    local effect=pending.target and Visible(pending.target) and pending.modifier
        and pending.target:HasModifier(pending.modifier)
    local toggled=pending.toggle~=nil and ability and not ability:IsNull()
        and ability:GetToggleState()==pending.toggle
    local resources=ability and not ability:IsNull() and (ability:GetCooldownTimeRemaining()>pending.cooldown+0.05
        or bot:GetMana()<pending.mana-0.5)
    if effect or resources or toggled then
        Log(bot,'observed',pending.kind,'evidence='..(toggled and 'toggle_state'
            or effect and 'recipient_modifier' or 'cooldown_or_mana_not_hit_proof'))
        s.pending=nil
    elseif not live and now>=pending.untilAt then
        Log(bot,'confirmation_timeout',pending.kind,'effect_not_confirmed=1')
        s.pending=nil
    end
    return live or s.pending~=nil
end
local function Submit(bot,a,kind,target,point,modifier,urgent,detail,options)
    options=options or {}
    local s,now=State(bot),DotaTime()
    if s.lastCastAt==now or s.pending or Actions.Protected(bot) or J.CanNotUseAction(bot)
        or not CanSpend(bot,a,urgent) then return false end
    if target then
        local valid=options.hostile and RealEnemy(bot,target) and CanCastStunOnTarget(target)
            or not options.hostile and Friendly(bot,target)
        if not valid or not InRange(bot,a,target) then return false end
    end
    if point and GetUnitToLocationDistance(bot,point)>(options.castRange or Range(a)) then return false end
    s.pending={ability=a,kind=kind,target=target,modifier=modifier,cooldown=a:GetCooldownTimeRemaining(),
        mana=bot:GetMana(),toggle=options.toggle,untilAt=now+math.max(0.25,a:GetCastPoint()+0.15)}
    s.lastCastAt=now
    Actions.Protect(bot,a,math.max(0.12,a:GetCastPoint()+0.10))
    if target then bot:Action_UseAbilityOnEntity(a,target)
    elseif point then bot:Action_UseAbilityOnLocation(a,point)
    else bot:Action_UseAbility(a) end
    Actions.NoteIssued(bot,'ability',target,point)
    Log(bot,'cast',kind,string.format('ability=%s target=%s %s',a:GetName(),
        target and target:GetUnitName() or 'location_or_self',detail or ''))
    return true
end

local function PotionCandidate(bot,c,outside)
    local a=bot:GetAbilityByName(R)
    if not CanSpend(bot,a,true) then return nil end
    local best
    for _,ally in ipairs(c.allies) do
        if Friendly(bot,ally) and not ally:HasModifier(POTION) then
            local p=c.pressure[ally]
            local distance=GetUnitToUnitDistance(bot,ally)
            local control=p.focus and HardDisabled(ally)
            local urgent=p.active and (HP(ally)<=0.30 or p.life<=1)
            if p.active and (urgent or control or HP(ally)<=0.45) and distance<=Range(a)+(outside and 230 or 0) then
                local score=(urgent and 1000 or control and 850 or 600)+(1-HP(ally))*180
                    +math.min(180,p.score*0.25)-distance*0.04
                if not best or score>best.score then
                    best={ability=a,target=ally,score=score,urgent=urgent or control,reason=control and 'r_dispel' or 'r_rescue'}
                end
            end
        end
    end
    return best
end
local function VeilCandidate(bot,c,rescue,outside)
    local a=bot:GetAbilityByName(E)
    if not CanSpend(bot,a,rescue) then return nil end
    local best
    for _,ally in ipairs(c.allies) do
        if Friendly(bot,ally) and not ally:HasModifier(VEIL) and not ally:IsInvisible()
            and GetUnitToUnitDistance(bot,ally)<=Range(a)+(outside and 230 or 0) then
            local p=c.pressure[ally]
            local escaping=J.IsRetreating(ally)
            local useful=rescue and escaping and p.active
                or not rescue and ally~=bot and Fighting(bot,ally)
            if useful then
                local score=(rescue and 500 or 100)+(1-HP(ally))*80+p.score*0.15
                    -GetUnitToUnitDistance(bot,ally)*0.03
                if not best or score>best.score then best={ability=a,target=ally,score=score,
                    urgent=rescue,reason=rescue and 'e_escape' or 'e_output'} end
            end
        end
    end
    return best
end
local function UseVeil(bot,c,rescue)
    local candidate=VeilCandidate(bot,c,rescue,false)
    if not candidate then return false end
    if Submit(bot,candidate.ability,candidate.reason,candidate.target,nil,VEIL,rescue) then
        if rescue and candidate.target==bot then State(bot).stealthUntil=DotaTime()+Special(candidate.ability,'ability_duration',10.5) end
        return true
    end
    return false
end
local function StealthRetreat(bot)
    return DotaTime()<(State(bot).stealthUntil or -math.huge) and bot:IsInvisible() and J.IsRetreating(bot)
end
local function RescueItems(bot,c)
    if bot:IsMuted() then return false end
    -- 奇迹之星过渡及土著神成品复用共享救援评分，强驱散例外也由同一评分器排除。
    for _,name in ipairs({'item_tuzhushen','item_qijizhixing'}) do
        local a=Item(bot,name)
        if Ready(a) then
            local desire,target,reason=Rescue.Select(bot,a,c.allies,c.enemies)
            local p=target and c.pressure[target]
            if desire>0 and target and (not StealthRetreat(bot) or p and p.active)
                and Submit(bot,a,'rescue_'..reason,target,nil,nil,true) then return true end
        end
    end
    local flute=Item(bot,'item_bone_flute')
    if Ready(flute) then
        local exposed,score,urgent=0,0,false
        for _,ally in ipairs(c.allies) do
            local p=c.pressure[ally]
            if Friendly(bot,ally) and GetUnitToUnitDistance(bot,ally)<=Special(flute,'effect_radius',1000)
                and not ally:HasModifier('modifier_item_bone_flute_play_buff') and p.active then
                exposed=exposed+1;score=score+p.score
                urgent=urgent or HP(ally)<0.45 and (p.attackers>0 or p.magic or p.recent)
            end
        end
        if (urgent or exposed>=2 or score>=140) and (not StealthRetreat(bot) or urgent)
            and Submit(bot,flute,'team_damage_reduction',nil,nil,nil,true) then return true end
    end
    local cloak=Item(bot,'item_zun_glasses')
    if Ready(cloak) and c.pressure[bot] and c.pressure[bot].magic
        and (not StealthRetreat(bot) or HP(bot)<0.40)
        and not bot:HasModifier('modifier_item_zun_glasses_active')
        and Submit(bot,cloak,'transition_magic_shield',nil,nil,nil,true) then return true end
    local mirror=Item(bot,'item_green_dam')
    if Ready(mirror) then
        local best,value
        for _,ally in ipairs(c.allies) do
            local p=c.pressure[ally]
            if Friendly(bot,ally) and InRange(bot,mirror,ally) and not ally:HasModifier(MIRROR)
                and p.magic and (HP(ally)<0.65 or p.recent) then
                local score=p.score+(1-HP(ally))*200
                if not value or score>value then best,value=ally,score end
            end
        end
        if best and Submit(bot,mirror,'mirror',best,nil,MIRROR,true) then return true end
    end
    local heal=Item(bot,'item_hakurei_ticket')
    if Ready(heal) then
        local total,urgent=0,false
        for _,ally in ipairs(c.allies) do
            if Friendly(bot,ally) and GetUnitToUnitDistance(bot,ally)<=Special(heal,'feast_radius',750)
                and not ally:HasModifier(HEAL_LOCK) then
                total=total+math.min(ally:GetMaxHealth()-ally:GetHealth(),Special(heal,'feast_heal_amount',250)+ally:GetMaxHealth()*0.1)
                urgent=urgent or (HP(ally)<0.40 and c.pressure[ally].active)
            end
        end
        if (total>=400 or urgent) and (not StealthRetreat(bot) or urgent) and Submit(bot,heal,'team_heal',nil,nil,nil,true,
            string.format('predicted_effective_heal=%.1f',total)) then return true end
    end
    return false
end

local function UseHex(bot,c,urgentOnly)
    local a=Item(bot,'item_yukkuri_stick')
    if not CanSpend(bot,a,true) then return false end
    if urgentOnly then
        for _,enemy in ipairs(c.enemies) do
            if RealEnemy(bot,enemy) and InRange(bot,a,enemy) and CanCastStunOnTarget(enemy) then
                local ally=enemy:GetAttackTarget()
                local p=ally and c.pressure[ally]
                local peel=Friendly(bot,ally) and p and p.active and HP(ally)<0.45
                    and GetUnitToUnitDistance(enemy,ally)<=enemy:GetAttackRange()+180
                local interrupt=enemy:IsChanneling()
                if StealthRetreat(bot) and not peel then interrupt=false end
                local advice=Control.Evaluate(enemy,{ability=a,dimension='hard',impactDelay=a:GetCastPoint(),margin=0.15})
                if (peel or interrupt) and advice.decision=='ALLOW'
                    and Submit(bot,a,interrupt and 'hex_interrupt' or 'hex_peel',enemy,nil,
                        'modifier_item_yukkuri_stick_debuff',true,nil,{hostile=true}) then return true end
            end
        end
        return false
    end
    if J.IsRetreating(bot) then return false end
    -- 普通变羊沿用共享控制衔接窗口；不靠物品自带的+200候选范围追入敌阵。
    local desire,target,reason=ConsiderItemYukkuriStick(a)
    return desire>0 and target~=nil and Submit(bot,a,'hex_control',target,nil,
        'modifier_item_yukkuri_stick_debuff',false,reason,{hostile=true})
end

local function ArrowEligible(bot,u)
    -- 当前弹道只碰英雄，双方魔免/无敌候选均不作为可命中的挡箭者。
    return u~=bot and Visible(u) and u:IsHero() and not u:IsInvulnerable() and not u:IsMagicImmune()
end
local function PredictedPoint(bot,u,delay)
    local value=Prediction.Predict(bot,u,delay)
    return value and value.point or nil
end
local function FirstHit(bot,c,aim,a)
    local origin=bot:GetLocation()
    local dx,dy=aim.x-origin.x,aim.y-origin.y
    local distance=math.sqrt(dx*dx+dy*dy)
    if distance<20 then return nil end
    dx,dy=dx/distance,dy/distance
    local length,speed=Special(a,'length',3000),Special(a,'move_speed',1250)
    local castPoint=a:GetCastPoint()+0.08
    local best,rivals=nil,{}
    for _,u in ipairs(c.blockers) do
        if ArrowEligible(bot,u) then
            local current=u:GetLocation()
            local along=(current.x-origin.x)*dx+(current.y-origin.y)*dy
            local rival
            if Enemy(bot,u) then
                rival={unit=u,current=Copy(current)}
                rivals[#rivals+1]=rival
            end
            if along>=-u:GetBoundingRadius() and along<=length+u:GetBoundingRadius() then
                local delay=castPoint+math.max(0,along)/speed
                -- 有界复算一次抵达时间；保留预测质量，不能把复核同一条射线当成命中证明。
                for step=1,2 do
                    local prediction=Prediction.Predict(bot,u,delay)
                    local point=prediction and prediction.point
                    if not point then break end
                    if rival then rival.prediction=prediction end
                    along=(point.x-origin.x)*dx+(point.y-origin.y)*dy
                    local radius=Special(a,'collision_radius',80)+u:GetBoundingRadius()
                    local perpendicular=(point.x-origin.x)^2+(point.y-origin.y)^2-along*along
                    if along>=0 and perpendicular<=radius*radius then
                        local entry=math.max(0,along-math.sqrt(math.max(0,radius*radius-perpendicular)))
                        if entry>length then break end
                        delay=castPoint+entry/speed
                        if step==2 and (not best or entry<best.distance) then
                            best={unit=u,point=point,distance=entry,eta=delay,prediction=prediction,
                                radius=radius,lateral=math.sqrt(math.max(0,perpendicular)),
                                aim=Vector(origin.x+dx*math.min(distance,Range(a)),origin.y+dy*math.min(distance,Range(a)),origin.z)}
                        end
                    else break end
                end
            end
        end
    end
    if best then best.ray={origin=Copy(origin),dx=dx,dy=dy,speed=speed,castPoint=castPoint,rivals=rivals} end
    return best
end

local function HealingRayRisk(hit,a)
    local ray=hit.ray
    if not ray then return 0,'clear','none' end
    local risk,reason,blocker=0,'clear','none'
    local front=math.max(0,hit.distance-24)
    local function Project(point)
        local x,y=point.x-ray.origin.x,point.y-ray.origin.y
        return x*ray.dx+y*ray.dy,x*ray.dy-y*ray.dx
    end
    for _,rival in ipairs(ray.rivals) do
        local unit,p=rival.unit,rival.prediction or {}
        local a0,l0=Project(rival.current)
        local a1,l1=Project(p.point or rival.current)
        if math.max(a0,a1)>=0 and math.min(a0,a1)<=front then
            -- 将可见运动段裁到收件人之前；扫过箭路表示风险，不冒充实际碰撞。
            local lo,hi=0,1
            if math.abs(a1-a0)>0.01 then
                local x,y=-a0/(a1-a0),(front-a0)/(a1-a0)
                lo,hi=math.max(0,math.min(x,y)),math.min(1,math.max(x,y))
            end
            if lo<=hi then
                local left,right=l0+(l1-l0)*lo,l0+(l1-l0)*hi
                local lateral=left*right<=0 and 0 or math.min(math.abs(left),math.abs(right))
                local width=Special(a,'collision_radius',80)+unit:GetBoundingRadius()
                local eta=ray.castPoint+math.max(0,math.min(front,a0,a1))/ray.speed
                local held=ControlRemaining(unit)>=eta+0.10 and p.model~='controlled_moving'
                    and unit:GetVelocity():Length2D()<=20
                -- 只用可见位置、速度与已有误差，给尚未开始的转向/位移留有限余量。
                local reach=held and 24 or math.min(650,math.max(p.errorRadius or 0,
                    unit:GetCurrentMovementSpeed()*eta*0.75))
                local value,why=0,'clear'
                if a0>=0 and a0<=front and math.abs(l0)<=width then
                    value,why=0.90,'front_current'
                elseif lateral<=width then value,why=0.75,'front_sweep'
                elseif lateral<=width+reach then
                    value,why=0.45+0.25*(1-(lateral-width)/math.max(1,reach)),'front_reach'
                end
                if value>risk then risk,reason,blocker=value,why,unit:GetUnitName() end
            end
        end
    end
    return risk,reason,blocker
end
local function DirectAmount(bot,a,distance)
    local base,bonus=math.max(0,a:GetAbilityDamage()),0
    if bot:HasModifier('modifier_item_wanbaochui') then
        bonus=math.max(0,bot:GetAttributeValue(ATTRIBUTE_INTELLECT))*(distance/1000+1.75)
    end
    return base+bonus,base,bonus
end
local function PureDamage(bot,target,amount)
    if not Enemy(bot,target) or target:IsMagicImmune()
        or target:HasModifier('modifier_system_nodamage') then return 0 end
    -- 固定7.38原生GetActualIncomingDamage会把纯伤清零；复用本地纯伤分支，不扣护甲/魔抗。
    local damage=CombatPower.ApplyResistance(amount,DAMAGE_TYPE_PURE,0,0) or 0
    damage=damage*math.max(0,1+bot:GetSpellAmp())
    -- 已核实碎骨笛为25%总减伤；土著神/绿坝的魔法屏障不抵扣本技能纯伤。
    if target:HasModifier('modifier_item_bone_flute_play_buff') then damage=damage*0.75 end
    return damage
end
local function ArrowReliability(hit)
    local target,p=hit.unit,hit.prediction or {}
    local model=p.model or 'missing'
    local remaining=ControlRemaining(target)
    local controlled=remaining>=hit.eta+0.10 and model~='controlled_moving'
        and target:GetVelocity():Length2D()<=20
    local sampled=(p.samples or 0)>=3 and (p.historySpan or p.span or 0)>=0.15
    local steady=model=='linear' or model=='stopped' or model=='controlled_still'
    local stable=target:GetMovementDirectionStability()>=0.8 or model=='stopped'
    local clearance=math.max(0,hit.radius-hit.lateral)
    local budget=clearance+math.max(80,target:GetCurrentMovementSpeed()*hit.eta*0.75)
    local bounded=(p.errorRadius or math.huge)<=budget
    local reliable=controlled or (sampled and steady and stable and bounded)
    local reason=controlled and 'control_window' or not sampled and 'short_history'
        or not steady and 'motion_change' or not stable and 'unstable_direction'
        or not bounded and 'wide_error' or 'stable_motion'
    -- 几何误差和质量分都是启发式；低质量不能靠使命身份加分换取远射资格。
    return reliable,controlled and 1 or reliable and 0.95 or 0.65,reason,remaining
end
local function KillProtected(u)
    return u:HasModifier('modifier_abaddon_borrowed_time') or u:HasModifier('modifier_dazzle_shallow_grave')
        or u:HasModifier('modifier_oracle_false_promise_timer') or u:HasModifier(POTION)
end
local function ArrowValue(bot,c,hit,a)
    local target=hit.unit
    if not ArrowEligible(bot,target) then return nil end
    local amount,base,bonus=DirectAmount(bot,a,hit.distance)
    local radius,perSecond=Special(a,'radius',300),Special(a,'damage',30)
    local score,urgent,interrupt,kill=0,false,false,false
    local damage,stun,controlGain,quality,rangeBonus=0,0,0,1,0
    local reliable,predictionReason=true,'support'
    local offensive,gank,peel=false,false,false
    local healing=Friendly(bot,target)
    local healRisk,riskReason,riskBlocker=0,'clear','none'
    if healing then
        reliable,quality,predictionReason=ArrowReliability(hit)
        -- 近身低位移治疗保留；冷样本远射不再默认可靠。
        if not reliable and hit.distance<=450 and hit.eta<=0.75
            and Distance(target:GetLocation(),hit.point)<=hit.radius*0.75 then
            reliable,quality,predictionReason=true,0.80,'close_support'
        end
        healRisk,riskReason,riskBlocker=HealingRayRisk(hit,a)
        local effective=math.min(target:GetMaxHealth()-target:GetHealth(),amount)
        score=effective
        urgent=c.pressure[target].active and HP(target)<=0.45 and effective>=40
        if urgent then score=score+220 end
    elseif RealEnemy(bot,target) then
        offensive=true
        local remaining
        reliable,quality,predictionReason,remaining=ArrowReliability(hit)
        damage=PureDamage(bot,target,amount)
        stun=math.min(2,math.floor(hit.distance/150)*Special(a,'stun_duration',0.1))
        if Talent(bot,'special_bonus_unique_eirin_2') then stun=stun*2 end
        controlGain=math.max(0,stun-math.max(0,remaining-hit.eta))
        interrupt=reliable and hit.distance>=150 and stun>=0.09
            and (c.channelRemaining[target] or 0)>hit.eta+0.10
        kill=not KillProtected(target) and (reliable or hit.distance<=600)
            and damage>=target:GetHealth()+math.max(0,target:GetHealthRegen())*hit.eta+30
        if bot:HasModifier('modifier_item_wanbaochui') then
            rangeBonus=math.min(90,math.max(0,hit.distance-600)*0.09)
        end
        -- 只有可靠且能增加控制窗口的射线才算Gank先手；近身伤害用途走普通候选。
        gank=c.gankTarget==target and reliable and controlGain>=0.30
        local victim=target:GetAttackTarget()
        local engaged=Friendly(bot,victim) or J.GetProperTarget(bot)==target
        peel=Friendly(bot,victim) and GetUnitToUnitDistance(target,victim)<=target:GetAttackRange()+180
            and (victim==bot or J.IsRetreating(victim))
        score=(damage*1.05+controlGain*90+rangeBonus+(gank and 180 or 0)+(engaged and 80 or 0))*quality
            +(interrupt and 450 or 0)+(kill and 300 or 0)
    end
    -- 药雾固定在首个命中者附近，只按有限预计停留计收益；施法者治疗仅计一次。
    for _,ally in ipairs(c.allies) do
        if Friendly(bot,ally) then
            local point=PredictedPoint(bot,ally,hit.eta)
            if point then
                local distance=Distance(point,hit.point)
                if distance<radius then
                    local dwell=math.min(1.5,(radius-distance)/math.max(1,ally:GetVelocity():Length2D()))
                    local missing=math.max(0,ally:GetMaxHealth()-ally:GetHealth()-(ally==target and amount or 0))
                    local effective=math.min(missing,perSecond*dwell)
                    score=score+effective
                    if not urgent and effective>=40 and c.pressure[ally].active and HP(ally)<=0.45 then
                        urgent=true;score=score+220
                    end
                end
            end
        end
    end
    for _,enemy in ipairs(c.enemies) do
        if RealEnemy(bot,enemy) and not enemy:IsMagicImmune() then
            local point=PredictedPoint(bot,enemy,hit.eta)
            if point then
                local distance=Distance(point,hit.point)
                if distance<radius then
                    local dwell=math.min(1.5,(radius-distance)/math.max(1,enemy:GetVelocity():Length2D()))
                    score=score+PureDamage(bot,enemy,perSecond*dwell)*0.5
                end
            end
        end
    end
    if healing then
        -- 先让药雾中的真实急救标记形成；只拒绝普通风险箭，急救仍可折减收益后尝试。
        if not urgent and (not reliable or healRisk>=0.35) then return nil end
        local rescueBonus=urgent and 220 or 0
        score=(score-rescueBonus)*(urgent and 1 or quality)*(1-healRisk)+rescueBonus
    end
    -- 紧急治疗保留原有首碰重评；普通低质量远射让出，近身仍可凭直伤/收割/反手获选。
    local closeUseful=hit.distance<=600 and (damage>=40 or (peel and stun>=0.09))
    if offensive and not (urgent or interrupt or kill or reliable or closeUseful) then return nil end
    if c.gankHold and not (urgent or interrupt or kill) then return nil end
    hit.score,hit.urgent,hit.interrupt,hit.kill=score,urgent,interrupt,kill
    hit.offensive,hit.gank,hit.peel=offensive,gank,peel
    hit.damage,hit.stun,hit.controlGain,hit.quality,hit.rangeBonus=damage,stun,controlGain,quality,rangeBonus
    hit.raw,hit.base,hit.hammer=amount,base,bonus
    hit.reliable,hit.predictionReason,hit.gankTarget=reliable,predictionReason,c.gankTarget==target
    hit.healRisk,hit.riskReason,hit.riskBlocker=healRisk,riskReason,riskBlocker
    hit.healing=healing
    return hit
end
local function Arrows(bot,c,a)
    local s,now=State(bot),DotaTime()
    if s.arrows and now<s.nextArrow then return s.arrows end
    local choices={}
    for _,target in ipairs(c.blockers) do
        if ArrowEligible(bot,target) and (Friendly(bot,target) or RealEnemy(bot,target)) then
            local delay=a:GetCastPoint()+0.08+GetUnitToUnitDistance(bot,target)/Special(a,'move_speed',1250)
            local aim=PredictedPoint(bot,target,delay)
            -- 缓存只保留方向；本轮普通治疗被拒，不能让下一轮急救丢失同一条射线。
            if aim then choices[#choices+1]={aim=aim} end
        end
    end
    s.arrows,s.nextArrow=choices,now+ARROW_INTERVAL
    return choices
end
local function GankArrowSkip(bot,c,a,reason)
    if not c.gankTarget then return end
    local s,now=State(bot),DotaTime()
    if now<(s.nextGankLog or -math.huge) then return end
    s.nextGankLog=now+2
    Log(bot,'gank_skip',reason,string.format('mission=%s gank_stage=%s cooldown=%.2f mana=%.1f mana_cost=%.1f evidence=decision_not_cast',
        tostring(c.gankMission),c.gankStage or 'none',a and a:GetCooldownTimeRemaining() or -1,
        bot:GetMana(),a and a:GetManaCost() or 0))
end
local function UseArrow(bot,c,urgentOnly,openerOnly)
    local a=bot:GetAbilityByName(W)
    if not CanSpend(bot,a,urgentOnly) then
        if not urgentOnly then GankArrowSkip(bot,c,a,'unavailable_or_reserved_mana') end
        return false
    end
    local retreat=J.IsRetreating(bot) or J.IsSeriouslyRetreating(bot)
    local best,opener
    for _,choice in ipairs(Arrows(bot,c,a)) do
        -- 缓存只省候选枚举，真正发单前重新复核第一碰撞者和当前收益。
        local hit=FirstHit(bot,c,choice.aim,a)
        local value=hit and ArrowValue(bot,c,hit,a)
        if value and (not StealthRetreat(bot) or value.urgent)
            and (not retreat or not value.offensive or value.urgent or value.interrupt or value.kill or value.peel)
            and (not urgentOnly or value.urgent or value.interrupt)
            and (not openerOnly or value.gank) and value.score>=120 then
            if not best or value.score>best.score then best=value end
            if value.gank and (not opener or value.score>opener.score) then opener=value end
        end
    end
    -- 技能Think先执行时也先兑现同一合格使命射线，紧急治疗/打断仍优先。
    if not urgentOnly and opener and not (best and (best.urgent or best.interrupt)) then best=opener end
    if not best then
        if not urgentOnly then GankArrowSkip(bot,c,a,'no_qualified_arrow') end
        return false
    end
    local reason=best.interrupt and 'w_interrupt' or best.urgent and 'w_rescue'
        or best.gank and 'w_gank_open' or best.offensive and 'w_offense'
        or Friendly(bot,best.unit) and 'w_heal' or 'w_mist_value'
    local s=State(bot)
    local serial=(s.arrowSerial or 0)+1
    local issued=Submit(bot,a,reason,nil,best.aim,nil,best.urgent or best.interrupt,
        string.format('predicted_first=%s distance=%.1f eta=%.2f score=%.1f kill=%s damage=%.1f stun=%.2f quality_score=%.2f range_bonus=%.1f mission=%s base=%.1f hammer=%.1f raw=%.1f control_gain=%.2f reliable=%s prediction=%s model=%s error_radius=%.1f gank_target=%s entry=%s cast_x=%.1f cast_y=%.1f hit_x=%.1f hit_y=%.1f evidence=prediction_not_hit',
            best.unit:GetUnitName(),best.distance,best.eta,best.score,tostring(best.kill),best.damage,best.stun,
            best.quality,best.rangeBonus,tostring(best.gankTarget and c.gankMission or 'none'),
            best.base,best.hammer,best.raw,best.controlGain,tostring(best.reliable),best.predictionReason,
            best.prediction.model or 'missing',best.prediction.errorRadius or -1,tostring(best.gankTarget),
            openerOnly and 'roam_before_action' or 'hero_or_rescue',best.aim.x,best.aim.y,best.point.x,best.point.y)
        ..string.format(' arrow_seq=%d gank_stage=%s samples=%d history_span=%.3f healing_first=%s heal_risk=%.2f risk_reason=%s risk_blocker=%s',
            serial,c.gankStage or 'none',best.prediction.samples or 0,
            best.prediction.historySpan or best.prediction.span or 0,tostring(best.healing),
            best.healRisk,best.riskReason,best.riskBlocker))
    if issued then
        s.arrowSerial=serial
        s.recentArrow={at=DotaTime(),unit=best.unit,serial=serial,reason=reason,offensive=best.offensive,
            reliable=best.reliable,controlGain=best.controlGain,kill=best.kill,interrupt=best.interrupt,urgent=best.urgent,peel=best.peel,
            mission=c.gankMission,stage=c.gankStage}
    end
    return issued
end

local function UseField(bot,c)
    local a=bot:GetAbilityByName(Q)
    if not CanSpend(bot,a,false) then return false end
    local best,value
    local delay=a:GetCastPoint()+Special(a,'formation_time',0.5)
    local radius=Special(a,'radius',340)-35
    for _,target in ipairs(c.enemies) do
        if RealEnemy(bot,target) and not target:IsMagicImmune() then
            local point=PredictedPoint(bot,target,delay)
            if point and GetUnitToLocationDistance(bot,point)<=Range(a) then
                local count,engaged,peel=0,false,false
                for _,enemy in ipairs(c.enemies) do
                    if RealEnemy(bot,enemy) and not enemy:IsMagicImmune() then
                        local predicted=PredictedPoint(bot,enemy,delay)
                        if predicted and Distance(point,predicted)<=radius then count=count+1 end
                    end
                end
                for _,ally in ipairs(c.allies) do
                    if Friendly(bot,ally) and Distance(point,ally:GetLocation())<=900 then
                        engaged=engaged or Fighting(bot,ally) or c.pressure[ally].active
                        peel=peel or (J.IsRetreating(ally) and target:GetAttackTarget()==ally)
                    end
                end
                if engaged or peel then
                    local score=count*90+(peel and 180 or 0)
                    if score>=90 and (not value or score>value) then best,value=point,score end
                end
            end
        end
    end
    return best~=nil and Submit(bot,a,'q_field',nil,best,nil,false,'formation_delay='..tostring(delay))
end
local function UseInjection(bot,c)
    local a=bot:GetAbilityByName(EX)
    if not CanSpend(bot,a,false) then return false end
    local combatTalent=Talent(bot,'special_bonus_unique_eirin_4')
    local best,value
    for _,ally in ipairs(c.allies) do
        if Friendly(bot,ally) and InRange(bot,a,ally) and not ally:HasModifier(INJECTION) then
            local p=c.pressure[ally]
            local missing=ally:GetMaxHealth()-ally:GetHealth()
            local safe=not p.recent and p.near==0
            -- 满血增益也可帮助安全补刀/推塔；不为此接近300范围外的队友。
            local attacking=Attacking(ally)
            local useful=(missing>=90 and (combatTalent or safe))
                or (attacking and (combatTalent or HP(ally)>=0.999 and not p.active))
            if useful then
                local score=math.min(missing,Special(a,'bonus_health_regen',45)*Special(a,'ability_duration',5))
                    +(attacking and 100 or 0)+(combatTalent and p.active and 100 or 0)
                if not value or score>value then best,value=ally,score end
            end
        end
    end
    return best~=nil and Submit(bot,a,'ex_injection',best,nil,INJECTION,false)
end
local UseMobility

local function UseEmergency(bot,c)
    -- 两个动作入口共用原紧急顺序，Gank先手不能越过R、救命物品和撤离保护。
    local potion=PotionCandidate(bot,c,false)
    if potion and Submit(bot,potion.ability,potion.reason,potion.target,nil,POTION,true) then return true end
    if RescueItems(bot,c) then return true end
    if ConsiderNeutralEmergencyItems(bot,nil,type(ItemUsageThink)~='function') then return true end
    if UseVeil(bot,c,true) then return true end
    if UseHex(bot,c,true) then return true end
    if UseMobility(bot,c,true) then return true end
    return UseArrow(bot,c,true)
end

function S.NoteGankOffer(bot,plan,score)
    if not S.IsHero(bot) then return end
    local s,now=State(bot),DotaTime()
    if not bot:IsAlive() or not plan or plan.provider~='gank' or not score or score<=0
        or now>=(plan.validUntil or -math.huge) or now>=(plan.deadline or -math.huge) then
        s.gankHint=nil;return
    end
    local mission=plan.mission
    local hint=s.gankHint
    if hint and hint.stage=='handoff' and now<hint.untilAt and hint.key==plan.key
        and hint.mission==Coordinator.GetMission(bot) then return end
    if not mission or mission~=Coordinator.GetExecutionCandidate(bot)
        or (mission.phase~='approach' and mission.phase~='engage')
        or not Coordinator.IsMissionTargetValid(bot,mission,mission.target)
        or (plan.target and plan.target~=mission.target) then s.gankHint=nil;return end
    -- 报价只是技能上下文，不代表模式已接管；失效后不保留旧进攻加分。
    s.gankHint={mission=mission,target=mission.target,key=plan.key,stage='offered',
        untilAt=math.min(now+GANK_OFFER_TTL,plan.validUntil,plan.deadline)}
end

function S.NoteGankCommit(bot,task)
    if not S.IsHero(bot) then return end
    local s,now=State(bot),DotaTime()
    local mission=Coordinator.GetMission(bot)
    if not task or task.provider~='gank' or not mission
        or not Coordinator.IsMissionTargetValid(bot,mission,mission.target) then s.gankHint=nil;return end
    local previous=s.gankCommit
    if not previous or previous.key~=task.key or previous.generation~=task.generation or previous.mission~=mission then
        s.gankCommit={key=task.key,generation=task.generation,mission=mission,at=now}
        s.gankHint={mission=mission,target=mission.target,key=task.key,generation=task.generation,stage='handoff',
            untilAt=math.min(now+GANK_HANDOFF_TTL,task.deadline or now)}
    end
    local order=s.recentArrow
    local commit=s.gankCommit
    if order and order.offensive and order.unit==mission.target and now-order.at<=0.75
        and order.at<=commit.at+0.05 and now-commit.at<=0.75
        and order.associatedMission~=mission.missionID then
        order.associatedMission=mission.missionID
        -- 仅关联交接窗已有订单；收割/反手与可靠先手分开，不补发、不等待或宣称命中。
        local qualified=order.reliable and order.controlGain>=0.30
            and not order.kill and not order.interrupt and not order.urgent and not order.peel
        Log(bot,'gank_handoff','recent_w',string.format('mission=%s arrow_seq=%d age=%.3f original_reason=%s original_stage=%s opener_qualified=%s evidence=order_association_not_hit',
            tostring(mission.missionID),order.serial,now-order.at,order.reason,order.stage or 'none',tostring(qualified)))
    end
end

function S.TryGankOpener(bot,mission,combatTarget)
    if not S.IsHero(bot) or not bot:IsAlive() or not mission or mission~=Coordinator.GetMission(bot)
        or (mission.phase~='approach' and mission.phase~='engage') then return false end
    local s,now=State(bot),DotaTime()
    WarmArrowPrediction(bot)
    if Observe(bot) or s.lastCastAt==now or Actions.Protected(bot) or J.CanNotUseAction(bot) then return true end
    if now<(s.nextGankCheck or -math.huge) then return false end
    s.nextGankCheck=now+SCAN_INTERVAL
    local c=Context(bot)
    if UseEmergency(bot,c) then return true end
    if StealthRetreat(bot) or J.IsRetreating(bot) or J.IsSeriouslyRetreating(bot)
        or c.gankTarget~=mission.target or (combatTarget and combatTarget~=mission.target) then return false end
    -- 只提交此刻可执行的控制射线，不等待飞行/冷却，也不申请新的模式欲望。
    return UseArrow(bot,c,false,true)
end
function S.Think(bot)
    if not S.IsHero(bot) then return false end
    local s,now=State(bot),DotaTime()
    if not bot:IsAlive() then
        s.pending,s.plan,s.lease,s.gankHint,s.gankCommit,s.recentArrow=nil,nil,nil,nil,nil,nil
        s.nextWarm=-math.huge
        return true
    end
    -- 保护窗口内只观察；不依赖W就绪后才开始登记周边目标。
    WarmArrowPrediction(bot)
    if not s.loaded then
        s.loaded=true
        -- 单一辅助策略不依赖标记存在，也不因残留的其他标记切换购买或施法路线。
        Log(bot,'profile','support','marker='..tostring(Profile.GetProfile(bot) or 'missing_support_fallback'))
    end
    if Observe(bot) or s.lastCastAt==now or Actions.Protected(bot) or J.CanNotUseAction(bot) then return true end
    if now<s.nextThink then return StealthRetreat(bot) end
    s.nextThink=now+SCAN_INTERVAL
    local c=Context(bot)
    if UseEmergency(bot,c) then return true end
    -- 只在本机已经撤离时保留E隐身；不持整个增益期的动作锁，也不接管原生撤退。
    if StealthRetreat(bot) then return true end
    -- 可靠W先手先于Q成形和普通变羊；没有合格射线才用Q建立后续窗口，不排盲连招。
    if UseArrow(bot,c,false) then return true end
    if UseHex(bot,c,false) then return true end
    if UseField(bot,c) then return true end
    if UseVeil(bot,c,false) then return true end
    if UseInjection(bot,c) then return true end
    return UseMobility(bot,c,false)
end

local function MoveEligible(bot)
    return S.IsHero(bot) and bot:IsAlive() and not bot:IsRooted() and not bot:IsSilenced()
        and not J.IsRetreating(bot) and not J.IsSeriouslyRetreating(bot)
        and not Actions.Protected(bot) and not J.CanNotUseAction(bot)
end
local function SupportReady(bot)
    return CanSpend(bot,bot:GetAbilityByName(R),true) or CanSpend(bot,bot:GetAbilityByName(E),false)
        or CanSpend(bot,bot:GetAbilityByName(W),false) or CanSpend(bot,bot:GetAbilityByName(Q),false)
end
local function NearestEnemy(bot,c,point)
    local nearest=math.huge
    for _,enemy in ipairs(c.enemies) do
        if Enemy(bot,enemy) then nearest=math.min(nearest,Distance(point,enemy:GetLocation())) end
    end
    return nearest
end
local function PathSafe(bot,c,point)
    local origin=bot:GetLocation()
    if not G.ValidateLocalTerrainSegment(origin,point,true) then return false end
    local s,now=State(bot),DotaTime()
    if not s.safety or now>=s.safety.untilAt then
        local observation=Towers.Observe(bot,'eirin_support')
        s.safety={available=observation.available,towers=observation.towers,zones=Zones.Get(bot),untilAt=now+MOVE_INTERVAL}
    end
    if not s.safety.available then return false end
    local margin=math.max(24,bot:GetBoundingRadius())+32
    if not G.ValidateMovementSegment(origin,point,s.safety.zones,margin,true)
        or not G.ValidateMovementSegment(origin,point,s.safety.towers,96,true) then return false end
    local danger={}
    for _,enemy in ipairs(c.enemies) do
        if Enemy(bot,enemy) then danger[#danger+1]={center=enemy:GetLocation(),radius=450} end
    end
    if not G.ValidateMovementSegment(origin,point,danger,0,true) then return false end
    local current,nextDistance=NearestEnemy(bot,c,origin),NearestEnemy(bot,c,point)
    return nextDistance>=600 or nextDistance>=current+80
end
UseMobility=function(bot,c,urgentOnly)
    local s,now=State(bot),DotaTime()
    local p=c.pressure[bot]
    if not p then return false end
    local retreat=J.IsRetreating(bot) and p.active
    local horse=Item(bot,'item_horse_king')
    -- 炽热彗星只是跳跃升级过渡：撤离最多短开两秒，使命失效或低蓝立即关闭。
    if Ready(horse) and horse:GetToggleState() and (not retreat
        or now>=(s.cometUntil or -math.huge) or bot:GetMana()<bot:GetMaxMana()*0.65) then
        return Submit(bot,horse,'comet_off',nil,nil,nil,true,nil,{toggle=false})
    end
    if urgentOnly then
        if not retreat or StealthRetreat(bot) and HP(bot)>=0.35 then return false end
        local jump=Item(bot,'item_nb9ball') or Item(bot,'item_wanmeitiaoyuezhuangzhi')
        if Ready(jump) and not bot:IsRooted() and J.IsSeriouslyRetreating(bot) then
            -- 牛逼跳的服务端GetCastRange可为99999，只按实际技能值规划；冰精随机跳不自动使用。
            local range=jump:GetName()=='item_nb9ball' and Special(jump,'AbilityCastRange',999)
                or Special(jump,'distance',499)
            local desire,point=ConsiderItemJump(jump,100,600,range-25)
            if desire>0 and point and GetUnitToLocationDistance(bot,point)<=range
                and NearestEnemy(bot,c,point)>=NearestEnemy(bot,c,bot:GetLocation())+100
                and PathSafe(bot,c,point) and Submit(bot,jump,'support_jump_escape',nil,point,nil,true,
                    nil,{castRange=range}) then
                s.plan,s.lease=nil,nil;return true
            end
        end
        local wings=Item(bot,'item_mystia_wings')
        if Ready(wings) and not bot:HasModifier('modifier_item_mystia_wings_fly')
            and Submit(bot,wings,'transition_escape_speed',nil,nil,nil,true) then return true end
        if Ready(horse) and not horse:GetToggleState() and bot:GetMana()>bot:GetMaxMana()*0.75
            and Submit(bot,horse,'comet_escape',nil,nil,nil,true,nil,{toggle=true}) then
            s.cometUntil=now+2;return true
        end
        return false
    end
    local red=Item(bot,'item_horse_red')
    return Ready(red) and bot:GetMaxHealth()-bot:GetHealth()>=120
        and not bot:HasModifier('modifier_item_horse_red_active')
        and Submit(bot,red,'transition_self_regen',nil,nil,nil,false)
end
local function Anchor(bot,c)
    local best,value
    for _,ally in ipairs(c.allies) do
        if ally~=bot and Friendly(bot,ally) and HP(ally)>=0.45 and GetUnitToUnitDistance(bot,ally)<=1200
            and not J.IsRetreating(ally) and (Fighting(bot,ally) or c.pressure[ally].active) then
            local profile=Profile.GetProfile(ally)
            local score=(profile==Profile.FRONTLINE and 80 or profile==Profile.DAMAGE and 60 or 0)
                +c.pressure[ally].score*0.2-GetUnitToUnitDistance(bot,ally)*0.05
            if not value or score>value then best,value=ally,score end
        end
    end
    return best
end
local function PlanValid(bot,c,task)
    if not task or task.actor~=bot or not MoveEligible(bot) or DotaTime()>=task.deadline
        or not Friendly(bot,task.positionTarget) or Distance(task.origin,bot:GetLocation())>298 then return false end
    if task.rescueAbility then
        local candidate
        if task.rescueAbility==R then candidate=PotionCandidate(bot,c,true)
        else candidate=VeilCandidate(bot,c,true,true) end
        if not candidate or candidate.target~=task.positionTarget then return false end
    elseif not SupportReady(bot) or c.pressure[task.positionTarget]==nil
        or J.IsRetreating(task.positionTarget) or HP(task.positionTarget)<0.45
        or not (Fighting(bot,task.positionTarget) or c.pressure[task.positionTarget].active) then return false end
    return PathSafe(bot,c,task.location)
end
local function BuildPlan(bot,c)
    local s,now=State(bot),DotaTime()
    local origin=bot:GetLocation()
    local candidate=PotionCandidate(bot,c,true)
    if candidate and InRange(bot,candidate.ability,candidate.target) then candidate=nil end
    if not candidate then
        candidate=VeilCandidate(bot,c,true,true)
        if candidate and InRange(bot,candidate.ability,candidate.target) then candidate=nil end
    end
    local point,target,reason,score,rescueAbility
    if candidate then
        target=candidate.target
        local step=GetUnitToUnitDistance(bot,target)-Range(candidate.ability)+25
        if step<=48 or step>250 then return nil end
        local seconds=step/math.max(1,bot:GetCurrentMovementSpeed())+candidate.ability:GetCastPoint()+0.10
        if c.pressure[target].life<=seconds then return nil end
        point=Toward(origin,target:GetLocation(),step)
        reason,score,rescueAbility='eirin_'..candidate.reason..'_approach',0.98,candidate.ability:GetName()
    else
        if not SupportReady(bot) then return nil end
        target=Anchor(bot,c)
        if not target then return nil end
        local enemyPoint,nearest
        for _,enemy in ipairs(c.enemies) do
            if RealEnemy(bot,enemy) then
                local distance=GetUnitToUnitDistance(target,enemy)
                if distance<=1000 and (not nearest or distance<nearest) then enemyPoint,nearest=enemy:GetLocation(),distance end
            end
        end
        if not enemyPoint then return nil end
        local anchor=target:GetLocation()
        local away=anchor-enemyPoint
        if away:Length2D()<1 then return nil end
        local desired=anchor+away/away:Length2D()*500
        local distance=GetUnitToUnitDistance(bot,target)
        local defensive=NearestEnemy(bot,c,origin)<650
        if distance>=350 and distance<=650 and not defensive then return nil end
        point=Toward(origin,desired,250)
        if GetUnitToLocationDistance(bot,point)<64 then return nil end
        local safer=defensive and NearestEnemy(bot,c,point)>=NearestEnemy(bot,c,origin)+100
        reason,score=safer and 'eirin_backline_safety' or 'eirin_ally_band',safer and 0.98 or 0.72
    end
    if not point or not PathSafe(bot,c,point) then return nil end
    local seconds=GetUnitToLocationDistance(bot,point)/math.max(1,bot:GetCurrentMovementSpeed())+0.10
    if seconds>0.9 then return nil end
    s.serial=s.serial+1
    return {executionVersion=2,key='eirin_support:'..s.serial,provider='eirin_support',actor=bot,
        intent='move',positionTarget=target,rescueAbility=rescueAbility,location=Copy(point),origin=Copy(origin),
        score=score,positionDefensive=reason=='eirin_backline_safety',preparedAt=now,
        deadline=now+math.min(0.9,seconds+0.05),stallSeconds=0.40,tolerance=48,arrivalRadius=48,
        progressPolicy='distance',mode=BOT_MODE_ROAM,reason=reason}
end
function S.Prepare(bot)
    if not MoveEligible(bot) then return nil,0 end
    local s,now=State(bot),DotaTime()
    if now<s.retryAt then return nil,0 end
    local c=Context(bot)
    if s.plan and not PlanValid(bot,c,s.plan) then
        s.plan=nil;s.retryAt=now+0.6;return nil,0
    end
    if not s.plan and now<s.nextMove then return nil,0 end
    if not s.plan then s.nextMove=now+MOVE_INTERVAL;s.plan=BuildPlan(bot,c) end
    if not s.plan then return nil,0 end
    local task={};for key,value in pairs(s.plan) do task[key]=value end
    task.validUntil=math.min(now+0.30,task.deadline)
    return task,task.score
end
function S.Start(bot,task)
    if not S.IsHero(bot) then return false end
    local s=State(bot)
    if not s.plan or task.key~=s.plan.key or not PlanValid(bot,Context(bot),task) then return false end
    if s.lease and s.lease.key==task.key then task.deadline=math.min(task.deadline,s.lease.deadline);return true end
    s.lease=task
    Log(bot,'support_start',task.reason,string.format('key=%s deadline=%.3f',task.key,task.deadline))
    return true
end
function S.Execute(bot,task)
    if not S.IsHero(bot) then return {status='INVALID',reason='eirin_actor_mismatch'} end
    local s=State(bot)
    if Actions.Protected(bot) or J.CanNotUseAction(bot) then return {status='PROTECTED',reason='protected_lifecycle'} end
    if not s.lease or s.lease.key~=task.key or not PlanValid(bot,Context(bot),task) then
        return {status='INVALID',reason='eirin_support_invalid'}
    end
    -- 移动与英雄技能入口调用同一决策；pending与lastCastAt阻止同帧重复发单。
    local before=Tasks.Capture(bot)
    if S.Think(bot) then return Tasks.ResultAfter(bot,task,before) end
    if GetUnitToLocationDistance(bot,task.location)<=48 then return {status='COMPLETE',reason='eirin_support_arrived'} end
    Actions.Move(bot,task.location,48,'move',false,'roam')
    return Tasks.ResultAfter(bot,task,before)
end
function S.End(bot,task,reason)
    if not S.IsHero(bot) then return end
    local s=State(bot)
    if s.lease and (not task or s.lease.key==task.key) then s.lease=nil end
    if s.plan and (not task or s.plan.key==task.key) then s.plan=nil end
    s.retryAt=DotaTime()+0.6
    Log(bot,'support_end',reason,'cast_and_buff_state_preserved=1')
end
return S
