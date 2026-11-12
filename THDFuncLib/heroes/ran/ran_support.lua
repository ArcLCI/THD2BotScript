-- 八云蓝R1.3：早槌辅助；旗帜只认本机可见句柄，短换位链与普通阵地分开持有。
require(GetScriptDirectory()..'/thd2_item_usage')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Rescue=require(GetScriptDirectory()..'/THDFuncLib/item_rescue')
local RescueTrace=require(GetScriptDirectory()..'/THDFuncLib/item_counterplay_trace')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local G=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local Towers=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local S={}
local Q,W,E,R,EX='ability_thdots_ran01','ability_thdots_ran02','ability_thdots_ran03',
    'ability_thdots_ran04','ability_thdots_RanEx'
local FLAG='npc_thdots_unit_ran01_flag'
local RBUFF,WBUFF,EXBUFF='aura_thdots_ran04_buff','aura_thdots_ran02_debuff','modifier_thdots_ranex_buff'
local function Copy(p) return Vector(p.x,p.y,p.z) end
local function Distance(a,b) return G.Distance(a,b) end
local function HP(u) return u:GetHealth()/math.max(1,u:GetMaxHealth()) end
local function Visible(u) return u~=nil and not u:IsNull() and u:IsAlive() and u:CanBeSeen() end
function S.IsHero(bot)
    return bot~=nil and not bot:IsNull() and bot==GetBot() and bot:GetUnitName()=='npc_dota_hero_puck'
        and bot:IsHero() and not bot:IsIllusion()
end
local function State(bot)
    bot.THD_Ran=bot.THD_Ran or {nextScan=-90,nextFlagScan=-90,nextPlant=-90,retryAt=-90,serial=0,health={}}
    return bot.THD_Ran
end
local function Log(bot,event,reason,detail)
    local s,now=State(bot),DotaTime()
    if event=='flag_unobserved' and now<(s.nextFlagLog or -90) then return end
    if event=='flag_unobserved' then s.nextFlagLog=now+10 end
    print(string.format('[BOT][Ran] revision=R1.3 pid=%d time=%.3f event=%s reason=%s %s',
        bot:GetPlayerID(),now,event,reason or 'none',detail or ''))
end
function S.BlockForExternalControl(bot)
    if not S.IsHero(bot) then return false end
    local s,controlled=State(bot),Actions.RanControlled(bot)
    if controlled and not s.controlled then
        -- 受控时只撤销本模块意图，不清动作、不与游戏侧强制攻击争夺命令。
        Log(bot,'control_hold','medicine_r',string.format('team=%d pending=%s chain=%s',
            bot:GetTeam(),s.pending and s.pending.kind or 'none',tostring(s.chain~=nil)))
        s.pending,s.chain,s.plan,s.lease,s.completedKey=nil,nil,nil,nil,nil
        s.context,s.flag,s.rescueRetry,s.flagUnavailable=nil,nil,nil,nil
        s.health={};s.nextScan=-90;s.nextFlagScan=-90;s.nextDecision=-90
        local active=Tasks.Active(bot,'roam')
        if active and active.provider=='ran_support' then
            Tasks.ReleaseExecution(bot,'roam','ran_medicine_control')
        end
        s.controlled=true
    elseif not controlled and s.controlled then
        s.controlled=nil
        Log(bot,'control_release','medicine_r','team='..bot:GetTeam())
    end
    return controlled
end
local function Friendly(bot,u)
    return Visible(u) and u:IsHero() and u:GetTeam()==bot:GetTeam() and not u:IsIllusion()
end
local function Enemy(bot,u)
    return Visible(u) and u:GetTeam()~=bot:GetTeam() and not u:IsInvulnerable()
end
local function EnemyHero(bot,u)
    return Enemy(bot,u) and u:IsHero() and IsEnemyHeroCandidate(u,bot)
end
local function Ready(a)
    -- 无后续技能时允许nil/false；物品可用性不依赖技能训练等级。
    return a and not a:IsNull() and (a:IsItem() or a:GetLevel()>0) and a:IsFullyCastable()
end
local function Special(a,key,fallback)
    local v=a and a:GetSpecialValueFloat(key) or 0
    return v>0 and v or fallback
end
local function Range(a) return math.max(0,a:GetCastRange()-20) end
local function Item(bot,name)
    for i=0,5 do local a=bot:GetItemInSlot(i);if a and a:GetName()==name then return a end end
end
local function Toward(origin,point,length)
    local d=point-origin
    if d:Length2D()<1 then return Copy(origin) end
    return origin+d/d:Length2D()*math.min(length,d:Length2D())
end
local function OwnFlag(bot,u)
    return Visible(u) and u:GetUnitName()==FLAG and u:GetTeam()==bot:GetTeam() and u:GetPlayerID()==bot:GetPlayerID()
end
local function Flag(bot)
    local s,now=State(bot),DotaTime()
    if OwnFlag(bot,s.flag) then s.flagUnavailable=nil;return s.flag end
    s.flag=nil
    if now<s.nextFlagScan then return nil end
    s.nextFlagScan=now+0.5
    for _,u in pairs(GetUnitList(UNIT_LIST_ALLIES)) do
        if OwnFlag(bot,u) then s.flag=u;s.flagUnavailable=nil;return u end
    end
end
local function Context(bot)
    local s,now=State(bot),DotaTime()
    if s.context and now<s.nextScan then
        -- 复用0.2秒扫描预算时剔除已失效/不可见句柄，不把旧列表当作当前视野。
        for _,list in ipairs({s.context.allies,s.context.enemies,s.context.creeps}) do
            for i=#list,1,-1 do
                if not Visible(list[i]) then
                    s.context.pressure[list[i]]=nil;table.remove(list,i)
                end
            end
        end
        return s.context
    end
    s.nextScan=now+0.2
    local c={allies={bot},enemies={},creeps={},pressure={},retreat=J.IsRetreating(bot)}
    for _,u in pairs(bot:GetNearbyHeroes(1500,false,BOT_MODE_NONE)) do
        if u~=bot and Friendly(bot,u) then c.allies[#c.allies+1]=u end
    end
    for _,u in pairs(bot:GetNearbyHeroes(1500,true,BOT_MODE_NONE)) do
        if EnemyHero(bot,u) then c.enemies[#c.enemies+1]=u end
    end
    for _,u in pairs(bot:GetNearbyCreeps(1500,true)) do
        if Enemy(bot,u) then c.creeps[#c.creeps+1]=u end
    end
    for _,ally in ipairs(c.allies) do
        local p={attackers=0,magic=false,projectile=false,nearProjectile=false,recent=ally:WasRecentlyDamagedByAnyHero(1.5)}
        local previous=s.health[ally]
        p.loss=previous and now>previous.at and math.max(0,(previous.hp-ally:GetHealth())/(now-previous.at)) or 0
        for _,enemy in ipairs(c.enemies) do
            local d=GetUnitToUnitDistance(enemy,ally)
            if enemy:GetAttackTarget()==ally and d<=enemy:GetAttackRange()+150 and not enemy:IsDisarmed()
                and not enemy:IsStunned() then p.attackers=p.attackers+1 end
            if d<=900 and enemy:IsCastingAbility() then p.magic=true end
        end
        for _,projectile in pairs(ally:GetIncomingTrackingProjectiles() or {}) do
            if Visible(projectile.caster) and projectile.caster:GetTeam()~=bot:GetTeam() then
                p.projectile=true
                local close=projectile.location and Distance(projectile.location,ally:GetLocation())<=300
                if close and (not projectile.is_attack or HP(ally)<0.45) then p.nearProjectile=true end
                p.magic=p.magic or not projectile.is_attack
            end
        end
        p.active=p.attackers>0 or p.magic or p.projectile or p.recent
        c.pressure[ally]=p
    end
    s.health={};for _,ally in ipairs(c.allies) do s.health[ally]={hp=ally:GetHealth(),at=now} end
    c.serious=c.pressure[bot].active and (HP(bot)<0.40 or J.IsSeriouslyRetreating(bot))
    local towers=Towers.Observe(bot,'ran_support')
    c.towers,c.safetyAvailable,c.zones=towers.towers,towers.available,Zones.Get(bot)
    s.context=c
    return c
end
local function NearestEnemy(c,point)
    local best=math.huge
    for _,u in ipairs(c.enemies) do
        if Visible(u) then best=math.min(best,Distance(point,u:GetLocation())) end
    end
    return best
end
local function SafePoint(bot,c,point,blink,escape)
    if not point or not c.safetyAvailable or not IsLocationPassable(point) or not IsLocationVisible(point) then return false end
    local origin=bot:GetLocation()
    if blink then
        for _,list in ipairs({c.towers,c.zones}) do
            for _,zone in ipairs(list) do if G.PointInCircle(point,zone,64) then return false end end
        end
    elseif not G.ValidateLocalTerrainSegment(origin,point,true)
        or not G.ValidateMovementSegment(origin,point,c.towers,96,true)
        or not G.ValidateMovementSegment(origin,point,c.zones,64,true) then return false end
    local current,nextDistance=NearestEnemy(c,origin),NearestEnemy(c,point)
    if escape then return nextDistance>=current+150 and Distance(origin,point)>=250 end
    return nextDistance>=500 and (nextDistance>=current-100 or current>800)
end
local function EscapePoint(bot,c,range)
    local origin=bot:GetLocation()
    local ancient=GetAncient(bot:GetTeam())
    if not ancient then return nil end
    local direction=ancient:GetLocation()-origin
    if direction:Length2D()<1 then return nil end
    direction=direction/direction:Length2D()
    local best,value
    for _,angle in ipairs({0,0.5,-0.5,1.0,-1.0}) do
        local x=direction.x*math.cos(angle)-direction.y*math.sin(angle)
        local y=direction.x*math.sin(angle)+direction.y*math.cos(angle)
        local point=origin+Vector(x,y,0)*range
        if SafePoint(bot,c,point,true,true) then
            local score=math.min(1600,NearestEnemy(c,point))-math.abs(angle)*100
            if not value or score>value then best,value=point,score end
        end
    end
    return best
end
local function CanSpend(bot,a,urgent)
    if Actions.RanControlled(bot) or not Ready(a) then return false end
    if a:IsItem() then return not bot:IsMuted() end
    if bot:IsSilenced() then return false end
    if urgent then return true end
    local r,q=bot:GetAbilityByName(R),bot:GetAbilityByName(Q)
    local reserve=(Ready(r) and not bot:HasModifier(RBUFF)) and r:GetManaCost() or 0
    if q and q:GetLevel()>0 then reserve=reserve+2*q:GetManaCost() end
    return bot:GetMana()-a:GetManaCost()>=reserve
end
local function FinishChain(bot,success,reason)
    local s=State(bot)
    if not s.chain then return end
    s.completedKey=success and s.chain.key or nil
    Log(bot,success and 'swap_complete' or 'swap_abort',reason)
    s.chain=nil;s.plan=nil;s.retryAt=DotaTime()+(success and 0.6 or 2)
end
local function Observe(bot)
    local s,now=State(bot),DotaTime()
    local p=s.pending
    if not p then return false end
    local a=p.ability
    local live=a and not a:IsNull() and (a:IsInAbilityPhase() or a:IsChanneling())
    local confirmed=false
    if p.kind=='flag_plant' or p.kind=='swap_place' then
        local flag=Flag(bot)
        confirmed=flag~=nil and Distance(flag:GetLocation(),p.point)<=100
    elseif p.kind=='swap_cast' then
        local flag=Flag(bot)
        confirmed=flag~=nil and Distance(bot:GetLocation(),p.point)<=150 and Distance(flag:GetLocation(),p.origin)<=150
    elseif p.rescue then
        -- 两件救援物品均零魔耗；受敌人削蓝不能冒充物品成功，效果另交共享观察器。
        confirmed=a and not a:IsNull() and a:GetCooldownTimeRemaining()>p.cooldown+0.05
    else
        confirmed=a and not a:IsNull() and (a:GetCooldownTimeRemaining()>p.cooldown+0.05
            or bot:GetMana()<p.mana-0.5 or p.toggle~=nil and a:GetToggleState()==p.toggle)
        confirmed=confirmed or p.modifier~=nil and bot:HasModifier(p.modifier)
    end
    if not live and (confirmed or now>=p.untilAt) then
        s.pending=nil
        if p.kind=='swap_place' then
            if confirmed and s.chain then s.chain.phase='swap'
            else s.flagUnavailable=true;FinishChain(bot,false,'flag_not_confirmed') end
        elseif p.kind=='swap_cast' then
            if confirmed then s.lastPlant=Copy(p.origin) end
            FinishChain(bot,confirmed,confirmed and 'both_positions_observed' or 'swap_not_confirmed')
        elseif not confirmed and p.kind=='flag_plant' then
            s.flagUnavailable=true;Log(bot,'flag_unobserved','plant_issued_without_flag_handle')
        else
            if p.rescue and not confirmed then
                -- 失败只退避这件物品1秒，不延长动作保护、不阻塞其它技能或移动。
                s.rescueRetry={ability=a,untilAt=now+1}
            end
            local cooldown=a and not a:IsNull() and a:GetCooldownTimeRemaining() or -1
            local failure=''
            if p.rescue and not confirmed then
                local seen=Visible(p.target)
                failure=string.format(' action=%d muted=%s stunned=%s hexed=%s target_visible=%s target_invulnerable=%s target_magic_immune=%s',
                    bot:GetCurrentActionType(),tostring(bot:IsMuted()),tostring(bot:IsStunned()),tostring(bot:IsHexed()),
                    tostring(seen),seen and tostring(p.target:IsInvulnerable()) or 'unknown',
                    seen and tostring(p.target:IsMagicImmune()) or 'unknown')
            end
            Log(bot,confirmed and 'cast_observed' or 'cast_timeout',p.kind,
                string.format('ability=%s target=%s age=%.3f cooldown=%.3f cooldown_before=%.3f evidence=%s%s',
                    p.name,p.targetRef,now-p.issuedAt,cooldown,p.cooldown,
                    p.rescue and (confirmed and 'item_cooldown_not_heal' or 'item_not_confirmed') or 'cast_state_not_hit',failure))
        end
    end
    return live or s.pending~=nil
end
local function Submit(bot,a,kind,target,point,urgent,modifier,toggle)
    local s,now=State(bot),DotaTime()
    if s.lastCastAt==now or s.pending or Actions.Protected(bot,'ran') or not CanSpend(bot,a,urgent)
        or bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() then return false end
    local rescue=Rescue.Supports(a)
    if rescue and (J.CanNotUseAction(bot) or s.rescueRetry and s.rescueRetry.ability==a
        and now<s.rescueRetry.untilAt) then return false end
    if target and (not Visible(target) or GetUnitToUnitDistance(bot,target)>Range(a)) then return false end
    if rescue and (not Friendly(bot,target) or target:IsInvulnerable()) then return false end
    if point then
        local limit=a:GetName()=='item_nb9ball' and Special(a,'AbilityCastRange',999)
            or a:GetName()=='item_wanmeitiaoyuezhuangzhi' and Special(a,'distance',499) or Range(a)
        if GetUnitToLocationDistance(bot,point)>limit then return false end
    end
    local margin=math.max(rescue and 0.6 or 0.30,a:GetCastPoint()+0.15)
    s.pending={ability=a,kind=kind,point=point and Copy(point),origin=Copy(bot:GetLocation()),
        mana=bot:GetMana(),cooldown=a:GetCooldownTimeRemaining(),modifier=modifier,toggle=toggle,
        rescue=rescue,name=a:GetName(),target=target,
        targetRef=target and target:GetUnitName()..':'..target:GetPlayerID() or 'self_or_location',
        issuedAt=now,
        untilAt=now+((kind=='swap_place' or kind=='flag_plant') and 0.65 or margin)}
    s.lastCastAt=now
    Actions.Protect(bot,a,margin)
    if target then bot:Action_UseAbilityOnEntity(a,target)
    elseif point then bot:Action_UseAbilityOnLocation(a,point)
    else bot:Action_UseAbility(a) end
    Actions.NoteIssued(bot,'ability',target,point)
    if rescue then pcall(RescueTrace.Order,bot,a,target,'ran_support.lua:Submit') end
    if kind=='flag_plant' or kind=='swap_place' then
        s.nextPlant=now+3;s.lastPlant=Copy(point);s.flag=nil
    end
    Log(bot,'cast',kind,string.format('ability=%s target=%s cooldown_before=%.3f evidence=order_only',
        s.pending.name,s.pending.targetRef,s.pending.cooldown))
    return true
end
local function UseEx(bot,c)
    local a,p=bot:GetAbilityByName(EX),c.pressure[bot]
    if bot:HasModifier(EXBUFF) or not p.active then return false end
    local urgent=p.nearProjectile or p.loss>bot:GetHealth()*0.5
        or HP(bot)<0.45 and (p.attackers>0 or p.recent and p.magic)
    return urgent and Submit(bot,a,'ex_emergency',nil,nil,true,EXBUFF)
end
local function RescueItems(bot,c)
    local retry=State(bot).rescueRetry
    for _,name in ipairs({'item_tuzhushen','item_qijizhixing'}) do
        local a=Item(bot,name)
        if Ready(a) and not (retry and retry.ability==a and DotaTime()<retry.untilAt) then
            -- 复用共享救援的施法者门槛与当前可见候选；本英雄仍决定救援优先级。
            local desire,target,reason=ConsiderItemRescue(a)
            if desire>0 and target and Submit(bot,a,'rescue_'..reason,target,nil,true) then return true end
        end
    end
    local a=Item(bot,'item_bone_flute')
    if Ready(a) then
        local count,urgent=0,false
        for _,ally in ipairs(c.allies) do
            if GetUnitToUnitDistance(bot,ally)<=Special(a,'effect_radius',1000) and c.pressure[ally].active
                and not ally:HasModifier('modifier_item_bone_flute_play_buff') then
                count=count+1;urgent=urgent or HP(ally)<0.45
            end
        end
        if (count>=2 or urgent) and Submit(bot,a,'team_reduction',nil,nil,true,'modifier_item_bone_flute_play_buff') then return true end
    end
    a=Item(bot,'item_zun_glasses')
    if c.pressure[bot].magic and not bot:HasModifier('modifier_item_zun_glasses_active')
        and Submit(bot,a,'magic_shield',nil,nil,true,'modifier_item_zun_glasses_active') then return true end
    a=Item(bot,'item_trinity') or Item(bot,'item_esdw')
    if a and c.pressure[bot].active and (HP(bot)<0.65 or c.pressure[bot].attackers>=2)
        and not bot:HasModifier('modifier_item_esdw_active_shield') and not bot:HasModifier('modifier_item_trinity_active_shield')
        and Submit(bot,a,'self_shield',nil,nil,true,'modifier_'..a:GetName()..'_active_shield') then return true end
    return false
end
local function UseR(bot,c)
    local a=bot:GetAbilityByName(R)
    if not Ready(a) or bot:HasModifier(RBUFF) then return false end
    local count,missing,urgent=0,0,false
    for _,ally in ipairs(c.allies) do
        if GetUnitToUnitDistance(bot,ally)<=Special(a,'radius',700)-25 and c.pressure[ally].active then
            count=count+1;missing=missing+ally:GetMaxHealth()-ally:GetHealth()
            urgent=urgent or HP(ally)<0.45
        end
    end
    return (urgent or count>=2 and missing>=300) and Submit(bot,a,'team_ultimate',nil,nil,true,RBUFF)
end
local function UseW(bot,c)
    local a=bot:GetAbilityByName(W)
    if not Ready(a) or bot:HasModifier(WBUFF) then return false end
    for _,enemy in ipairs(c.enemies) do
        if GetUnitToUnitDistance(bot,enemy)<=Special(a,'radius',600)-60 and CanCastStunOnTarget(enemy)
            and not enemy:HasModifier('modifier_thdots_ran02_debuff') and not enemy:IsStunned() and not enemy:IsRooted()
            and enemy:GetCurrentMovementSpeed()>160
            -- 只用可见移动外推排除即将脱离的目标；W是减速，不作为打断。
            and Distance(bot:GetExtrapolatedLocation(a:GetCastPoint()+0.2),enemy:GetExtrapolatedLocation(a:GetCastPoint()+0.2))
                <=Special(a,'radius',600)-30 then
            local victim=enemy:GetAttackTarget()
            local peel=c.retreat or Friendly(bot,victim) and c.pressure[victim] and c.pressure[victim].active
            local follow=false
            for _,ally in ipairs(c.allies) do
                if ally~=bot and (ally:GetAttackTarget()==enemy or GetUnitToUnitDistance(ally,enemy)<450) then follow=true;break end
            end
            if (peel or follow) and Submit(bot,a,peel and 'slow_peel' or 'slow_follow',nil,nil,peel,WBUFF) then return true end
        end
    end
    return false
end
local function UseHex(bot,c,urgentOnly)
    local a=Item(bot,'item_yukkuri_stick')
    if not Ready(a) then return false end
    for _,enemy in ipairs(c.enemies) do
        if GetUnitToUnitDistance(bot,enemy)<=Range(a) and CanCastStunOnTarget(enemy) then
            local victim=enemy:GetAttackTarget()
            local urgent=enemy:IsChanneling() or Friendly(bot,victim) and HP(victim)<0.45
            local follow=bot:GetTarget()==enemy and not c.retreat
            local advice=Control.Evaluate(enemy,{ability=a,dimension='hard',impactDelay=a:GetCastPoint(),margin=0.15})
            if (urgent or not urgentOnly and follow) and advice.decision=='ALLOW'
                and Submit(bot,a,urgent and 'hex_peel_interrupt' or 'hex_follow',enemy,nil,true) then return true end
        end
    end
    return false
end
local function UseLaser(bot,c,killOnly)
    local a=bot:GetAbilityByName(E)
    if not Ready(a) then return false end
    -- 对线可主动用E压制范围内英雄；弹射是加分项，不等交战或满蓝，仍由Submit保留Q/R魔法。
    local lanePressure=not killOnly and not c.retreat and not c.serious
        and J.IsInLaningPhase() and bot:GetActiveMode()==BOT_MODE_LANING
    local best,score
    for _,enemy in ipairs(c.enemies) do
        if GetUnitToUnitDistance(bot,enemy)<=Range(a) and CanCastStunOnTarget(enemy) then
            -- 斩杀只计首击；弹射和削蓝均不虚构成当前目标的保底伤害。
            local damage=enemy:GetActualIncomingDamage(a:GetAbilityDamage()*(1+bot:GetSpellAmp()),DAMAGE_TYPE_MAGICAL)
            local kill=enemy:GetHealth()+enemy:GetHealthRegen()*(a:GetCastPoint()+0.2)<damage
                and not enemy:HasModifier('modifier_dazzle_shallow_grave') and not enemy:HasModifier('modifier_oracle_false_promise')
            local neighbors=0
            for _,list in ipairs({c.enemies,c.creeps}) do
                for _,u in ipairs(list) do
                    if u~=enemy and Visible(u) and not u:IsMagicImmune()
                        and GetUnitToUnitDistance(enemy,u)<=Special(a,'jump_radius',700)-50 then neighbors=neighbors+1 end
                end
            end
            local fighting=bot:GetTarget()==enemy or c.pressure[bot].active
            for _,ally in ipairs(c.allies) do if ally:GetAttackTarget()==enemy then fighting=true;break end end
            if (kill or not killOnly and not c.serious
                and (lanePressure or fighting and (neighbors>0 or bot:GetMana()/bot:GetMaxMana()>0.8))) then
                local value=(kill and 10000 or 0)+math.min(4,neighbors)*100+(1-HP(enemy))*100
                if not score or value>score then best,score=enemy,value end
            end
        end
    end
    if best then
        local reason=killOnly and 'laser_first_hit_kill' or lanePressure and 'laser_lane_pressure' or 'laser_harass'
        return Submit(bot,a,reason,best,nil,killOnly)
    end
    if killOnly or c.retreat or #c.enemies>0 or #c.allies>1 or #c.creeps<3 then return false end
    local mode=bot:GetActiveMode()
    if mode~=BOT_MODE_DEFEND_TOWER_TOP and mode~=BOT_MODE_DEFEND_TOWER_MID and mode~=BOT_MODE_DEFEND_TOWER_BOT
        and mode~=BOT_MODE_PUSH_TOWER_TOP and mode~=BOT_MODE_PUSH_TOWER_MID and mode~=BOT_MODE_PUSH_TOWER_BOT then return false end
    for _,u in ipairs(c.creeps) do
        if GetUnitToUnitDistance(bot,u)<=Range(a) and not u:IsMagicImmune()
            and Submit(bot,a,'laser_solo_wave',u,nil,false) then return true end
    end
    return false
end
local function FlagValue(bot,c,point,radius)
    local score=0
    for _,ally in ipairs(c.allies) do
        local target=ally:GetAttackTarget()
        if target and Visible(target) and target:GetTeam()~=bot:GetTeam() and Distance(point,ally:GetLocation())<=radius then
            score=score+(Profile.GetProfile(ally)=='damage' and 4 or 2)
        end
    end
    for _,enemy in ipairs(c.enemies) do
        if Friendly(bot,enemy:GetAttackTarget()) and Distance(point,enemy:GetLocation())<=radius then score=score+3 end
    end
    return score
end
local function PlantFlag(bot,c)
    local s,a=State(bot),bot:GetAbilityByName(Q)
    if DotaTime()<s.nextPlant or not CanSpend(bot,a,false) or c.serious then return false end
    local flag=Flag(bot)
    local old=flag and flag:GetLocation() or s.lastPlant
    local radius=Special(a,'aura_radius',700)-50
    local oldValue=old and FlagValue(bot,c,old,radius) or 0
    local best,value
    for _,list in ipairs({c.allies,c.enemies}) do
        for _,u in ipairs(list) do
            local point=Toward(bot:GetLocation(),u:GetLocation(),Range(a))
            if IsLocationPassable(point) and IsLocationVisible(point)
                and (not old or Distance(point,old)>Special(a,'blink_select_range',150)+60) then
                local v=FlagValue(bot,c,point,radius)
                if v>=2 and v>=oldValue+2 and (not value or v>value) then best,value=point,v end
            end
        end
    end
    return best~=nil and Submit(bot,a,'flag_plant',nil,best,false)
end
local function MobilityItems(bot,c)
    local s=State(bot)
    local retreat=c.retreat and c.pressure[bot].active
    local a=Item(bot,'item_horse_king')
    if Ready(a) then
        if a:GetToggleState() and (not retreat or DotaTime()>=(s.cometUntil or -90) or bot:GetMana()<bot:GetMaxMana()*0.65) then
            return Submit(bot,a,'comet_off',nil,nil,true,nil,false)
        elseif not a:GetToggleState() and retreat and bot:GetMana()>bot:GetMaxMana()*0.75 then
            if Submit(bot,a,'comet_escape',nil,nil,true,nil,true) then s.cometUntil=DotaTime()+2;return true end
        end
    end
    a=Item(bot,'item_horse_red')
    if Ready(a) and ((retreat and HP(bot)<0.8) or HP(bot)<0.65 and not c.pressure[bot].active)
        and Submit(bot,a,'transition_recovery',nil,nil,true) then return true end
    a=Item(bot,'item_mystia_wings')
    if retreat and Submit(bot,a,'transition_escape',nil,nil,true) then return true end
    a=Item(bot,'item_nb9ball') or Item(bot,'item_wanmeitiaoyuezhuangzhi')
    if c.serious and Ready(a) and not bot:IsRooted() then
        local range=a:GetName()=='item_nb9ball' and Special(a,'AbilityCastRange',999) or Special(a,'distance',499)
        local point=EscapePoint(bot,c,range-25)
        if point and Submit(bot,a,'item_escape',nil,point,true) then return true end
    end
    return false
end
local function SwapCandidate(bot,c)
    local s,a=State(bot),bot:GetAbilityByName(Q)
    if DotaTime()<s.retryAt or not CanSpend(bot,a,true) or bot:IsRooted() then return nil end
    local flag=Flag(bot)
    -- 无法观察到旗帜时停止重试换位链；普通插旗仍可用，重新看到本人旗帜才恢复。
    if not flag and s.flagUnavailable then return nil end
    local point,ally,reason
    local escape=c.pressure[bot].active and (c.retreat or HP(bot)<0.40)
    if escape then
        if flag and GetUnitToUnitDistance(bot,flag)<=Range(a) and SafePoint(bot,c,flag:GetLocation(),true,true) then
            point=Copy(flag:GetLocation())
        else point=EscapePoint(bot,c,Range(a)) end
        reason='escape'
    elseif not c.serious and not c.retreat then
        local r,w=bot:GetAbilityByName(R),bot:GetAbilityByName(W)
        for _,friend in ipairs(c.allies) do
            if friend~=bot and c.pressure[friend].active and HP(friend)<0.55 then
                local d=GetUnitToUnitDistance(bot,friend)
                if d>650 and d<1400 and (Ready(r) or Ready(w)) then
                    local enemy=c.enemies[1]
                    if enemy then
                        local away=friend:GetLocation()-enemy:GetLocation()
                        if away:Length2D()>1 then
                            local desired=friend:GetLocation()+away/away:Length2D()*400
                            if GetUnitToLocationDistance(bot,desired)<=Range(a) and SafePoint(bot,c,desired,true,false) then
                                point,ally,reason=desired,friend,'rescue';break
                            end
                        end
                    end
                end
            end
        end
        -- 进攻只利用已有安全旗，不为先手临时插旗深入敌阵。
        if not point and flag and Ready(w) and GetUnitToUnitDistance(bot,flag)<=Range(a)
            and GetUnitToUnitDistance(bot,flag)>250 and SafePoint(bot,c,flag:GetLocation(),true,false) then
            for _,enemy in ipairs(c.enemies) do
                if GetUnitToUnitDistance(flag,enemy)<=Special(w,'radius',600)-60 then
                    for _,friend in ipairs(c.allies) do
                        if friend~=bot and friend:GetAttackTarget()==enemy and GetUnitToUnitDistance(friend,enemy)<550 then
                            point,ally,reason=Copy(flag:GetLocation()),friend,'follow';break
                        end
                    end
                end
                if point then break end
            end
        end
    end
    if not point or GetUnitToLocationDistance(bot,point)<250 then return nil end
    local direct=flag~=nil and Distance(flag:GetLocation(),point)<=Special(a,'blink_select_range',150)
    if direct then point=Copy(flag:GetLocation()) end
    -- 撤退换位没有后续技能，显式留空，不能把条件表达式的false当技能句柄。
    local follow
    if reason=='rescue' then
        follow=bot:GetAbilityByName(R)
        if not Ready(follow) then follow=bot:GetAbilityByName(W) end
    elseif reason=='follow' then follow=bot:GetAbilityByName(W) end
    local reserve=Ready(follow) and follow:GetManaCost() or 0
    if bot:GetMana()<a:GetManaCost()*(direct and 1 or 2)+reserve then return nil end
    if not direct and (DotaTime()<s.nextPlant or s.lastPlant and Distance(point,s.lastPlant)<=Special(a,'blink_select_range',150)+60) then return nil end
    return {kind='swap',location=point,positionTarget=ally,reason=reason,escape=escape,direct=direct,
        followAbility=follow and follow:GetName(),score=0.98}
end
local function SwapPurposeValid(bot,c,plan,needsPlant)
    local a=bot:GetAbilityByName(Q)
    if not CanSpend(bot,a,true) or bot:IsRooted() then return false end
    local target=plan.positionTarget
    if plan.escape then
        if not c.pressure[bot].active or not (c.retreat or HP(bot)<0.40) then return false end
    else
        if c.serious or c.retreat or not Friendly(bot,target) then return false end
        local follow=plan.followAbility and bot:GetAbilityByName(plan.followAbility)
        if not Ready(follow) or bot:IsSilenced() then return false end
        if plan.reason=='rescue' then
            if not c.pressure[target] or not c.pressure[target].active or HP(target)>=0.65
                or Distance(plan.location,target:GetLocation())>Special(follow,'radius',600)-50 then return false end
        else
            local enemy=target:GetAttackTarget()
            if not EnemyHero(bot,enemy) or Distance(plan.location,enemy:GetLocation())>Special(follow,'radius',600)-60
                or GetUnitToUnitDistance(target,enemy)>550 then return false end
        end
        if bot:GetMana()<a:GetManaCost()*(needsPlant and 2 or 1)+follow:GetManaCost() then return false end
    end
    if bot:GetMana()<a:GetManaCost()*(needsPlant and 2 or 1) then return false end
    return GetUnitToLocationDistance(bot,plan.location)<=Range(a) and SafePoint(bot,c,plan.location,true,plan.escape)
end
local function AdvanceChain(bot)
    local s,now=State(bot),DotaTime()
    if Observe(bot) then return true end
    local chain=s.chain
    if not chain then return false end
    if now>=chain.deadline then FinishChain(bot,false,'deadline');return false end
    if Actions.Protected(bot,'ran') then return true end
    local c,a=Context(bot),bot:GetAbilityByName(Q)
    if not SwapPurposeValid(bot,c,chain,chain.phase=='place') then FinishChain(bot,false,'conditions_changed');return false end
    if chain.phase=='place' then
        if Submit(bot,a,'swap_place',nil,chain.location,true) then chain.started=true;chain.phase='observe_flag' end
    elseif chain.phase=='swap' then
        local flag=Flag(bot)
        if not flag or Distance(flag:GetLocation(),chain.location)>100 or GetUnitToUnitDistance(bot,flag)>Range(a) then
            FinishChain(bot,false,'flag_lost');return false
        end
        if Submit(bot,a,'swap_cast',nil,flag:GetLocation(),true) then chain.started=true;chain.phase='observe_swap' end
    end
    return s.chain~=nil
end
local function BeginSwap(bot,plan)
    local s,now=State(bot),DotaTime()
    if s.chain or not plan then return false end
    -- ROAM可仍持有失败前的候选；发单前再次执行重试/插旗节流，不能复活同一短链。
    if now<s.retryAt or not plan.direct and now<s.nextPlant then return false end
    if s.flagUnavailable and not Flag(bot) then return false end
    if not SwapPurposeValid(bot,Context(bot),plan,not plan.direct) then return false end
    s.chain={key=plan.key,location=Copy(plan.location),positionTarget=plan.positionTarget,escape=plan.escape,
        reason=plan.reason,followAbility=plan.followAbility,phase=plan.direct and 'swap' or 'place',
        deadline=math.min(now+1.2,plan.deadline or now+1.2),started=false}
    AdvanceChain(bot)
    if s.chain and not s.chain.started then s.chain=nil;return false end
    return true
end
function S.Protected(bot) return S.IsHero(bot) and Actions.RanProtected(bot) end
function S.Think(bot,roamTask)
    if not S.IsHero(bot) then return false end
    if S.BlockForExternalControl(bot) then return true end
    pcall(RescueTrace.Poll,bot)
    local s=State(bot)
    if not bot:IsAlive() then
        s.pending,s.chain,s.plan,s.lease,s.context,s.flag=nil,nil,nil,nil,nil,nil
        s.health={};s.rescueRetry=nil;return false
    end
    if AdvanceChain(bot) then return true end
    if s.lastCastAt==DotaTime() or Actions.Protected(bot) then return true end
    if bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() then return false end
    -- 快速入口只收确认；候选、弹射邻居与落点计算每0.2秒共用一次预算。
    if DotaTime()<(s.nextDecision or -90) then return false end
    s.nextDecision=DotaTime()+0.2
    local c=Context(bot)
    if UseEx(bot,c) or RescueItems(bot,c) or UseR(bot,c) then return true end
    if MobilityItems(bot,c) then return true end
    if roamTask and roamTask.kind=='swap' and BeginSwap(bot,roamTask) then return true end
    local swap=not roamTask and SwapCandidate(bot,c)
    if swap and swap.escape and BeginSwap(bot,swap) then return true end
    if UseW(bot,c) or UseHex(bot,c,true) or UseLaser(bot,c,true) then return true end
    if ConsiderNeutralEmergencyItems(bot,nil,false) then return true end
    if roamTask then return false end
    if PlantFlag(bot,c) or UseHex(bot,c,false) or UseLaser(bot,c,false) then return true end
    return false
end
local function AuraAtRisk(bot,target)
    if not bot:HasModifier(RBUFF) then return false end
    local radius=Special(bot:GetAbilityByName(R),'radius',700)
    return GetUnitToUnitDistance(bot,target)>radius-100
        or Distance(bot:GetExtrapolatedLocation(0.5),target:GetExtrapolatedLocation(0.5))>radius-45
end
local function PlanValid(bot,c,task)
    if not task or task.actor~=bot or DotaTime()>=task.deadline or not bot:IsAlive() then return false end
    if task.positionTarget and not Friendly(bot,task.positionTarget) then return false end
    if task.kind=='swap' then
        return SwapPurposeValid(bot,c,task,not task.direct)
    end
    if task.score>0.9 and not AuraAtRisk(bot,task.positionTarget)
        and NearestEnemy(c,bot:GetLocation())>=500 then return false end
    return not c.serious and not c.retreat and not bot:IsRooted()
        and c.pressure[task.positionTarget] and c.pressure[task.positionTarget].active
        and Distance(task.location,task.positionTarget:GetLocation())<=650
        and SafePoint(bot,c,task.location,false,false)
end
local function PositionCandidate(bot,c)
    if c.serious or c.retreat then return nil end
    local anchor,value
    for _,ally in ipairs(c.allies) do
        if ally~=bot and Friendly(bot,ally) and c.pressure[ally] and c.pressure[ally].active then
            local score=(1-HP(ally))*100+(Profile.GetProfile(ally)=='damage' and 30 or 0)
            if not value or score>value then anchor,value=ally,score end
        end
    end
    if not anchor then return nil end
    local enemy,nearest
    for _,u in ipairs(c.enemies) do
        if EnemyHero(bot,u) then
            local d=GetUnitToUnitDistance(anchor,u)
            if not nearest or d<nearest then enemy,nearest=u,d end
        end
    end
    if not Friendly(bot,anchor) or not EnemyHero(bot,enemy) then return nil end
    local distance=GetUnitToUnitDistance(bot,anchor)
    local defensive=NearestEnemy(c,bot:GetLocation())<500
    local auraRisk=AuraAtRisk(bot,anchor)
    if distance>=350 and distance<=550 and not defensive and not auraRisk then return nil end
    local away=anchor:GetLocation()-enemy:GetLocation()
    if away:Length2D()<1 then return nil end
    local desired=anchor:GetLocation()+away/away:Length2D()*450
    local point=Toward(bot:GetLocation(),desired,250)
    if GetUnitToLocationDistance(bot,point)<60 or not SafePoint(bot,c,point,false,false) then return nil end
    local urgent=auraRisk or defensive
    return {kind='position',location=point,positionTarget=anchor,positionDefensive=defensive,
        reason=urgent and 'aura_or_safety' or 'ally_band',score=urgent and 0.98 or 0.72}
end
function S.Prepare(bot)
    if not S.IsHero(bot) or S.BlockForExternalControl(bot) or not bot:IsAlive()
        or Actions.Protected(bot) or bot:IsRooted() then return nil,0 end
    local s,now,c=State(bot),DotaTime(),Context(bot)
    if now<s.retryAt then return nil,0 end
    if s.plan and not PlanValid(bot,c,s.plan) then s.plan=nil end
    if not s.plan then
        local p=SwapCandidate(bot,c) or PositionCandidate(bot,c)
        if not p then return nil,0 end
        s.serial=s.serial+1
        p.key='ran_support:'..s.serial;p.provider='ran_support';p.actor=bot;p.executionVersion=2
        p.intent=p.kind=='swap' and 'wait' or 'move';p.mode=BOT_MODE_ROAM;p.preparedAt=now
        p.deadline=now+(p.kind=='swap' and 1.2 or 0.9);p.stallSeconds=0.4;p.tolerance=48;p.arrivalRadius=48
        p.externalProgress=p.kind=='swap';p.progressPolicy='distance';p.rescueAbility=p.kind=='swap' and Q or nil
        s.plan=p
    end
    local task={};for k,v in pairs(s.plan) do task[k]=v end
    task.validUntil=math.min(now+0.25,task.deadline)
    return task,task.score
end
function S.Start(bot,task)
    if not S.IsHero(bot) or S.BlockForExternalControl(bot) or not PlanValid(bot,Context(bot),task) then return false end
    local s=State(bot)
    if not s.plan or task.key~=s.plan.key then return false end
    s.lease=task;return true
end
function S.Execute(bot,task)
    if not S.IsHero(bot) then return {status='INVALID',reason='ran_actor'} end
    if S.BlockForExternalControl(bot) then return {status='PROTECTED',reason='ran_medicine_control'} end
    local s=State(bot)
    if s.completedKey==task.key then s.completedKey=nil;return {status='COMPLETE',reason='ran_swap_observed'} end
    if not s.lease or s.lease.key~=task.key then return {status='INVALID',reason='ran_lease'} end
    if S.Protected(bot) then S.Think(bot);return {status='PROTECTED',reason='ran_cast_lifecycle'} end
    if not PlanValid(bot,Context(bot),task) then return {status='INVALID',reason='ran_plan_invalid'} end
    local before=Tasks.Capture(bot)
    if S.Think(bot,task) then return Tasks.ResultAfter(bot,task,before) end
    if task.kind=='swap' then
        if BeginSwap(bot,task) then return {status='PROTECTED',reason='ran_swap_started'} end
        return {status='BLOCKED',reason='ran_swap_not_started'}
    end
    if GetUnitToLocationDistance(bot,task.location)<=48 then return {status='COMPLETE',reason='ran_position_arrived'} end
    Actions.Move(bot,task.location,48,'move',false,'roam')
    return Tasks.ResultAfter(bot,task,before)
end
function S.End(bot,task,reason)
    if not S.IsHero(bot) then return end
    local s=State(bot)
    if s.lease and (not task or s.lease.key==task.key) then s.lease=nil end
    if s.plan and (not task or s.plan.key==task.key) then s.plan=nil end
    s.retryAt=math.max(s.retryAt,DotaTime()+0.6)
    -- 已提交Q的观察仍由同一英雄模块收尾，模式结束不清动作或延长原1.2秒期限。
end
return S
