-- 拉尔瓦R4：补齐禁位移状态，撤退降落统一收益门槛；远落点仅容忍短暂失视。
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local G=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Tower=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local Trace=require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local L={}
local Q,STOP,W,E,R='ability_thdots_larva01_1','ability_thdots_larva01_2',
    'ability_thdots_larva02','ability_thdots_larva03','ability_thdots_larva04'
local DASH,POWDER,PROTECT='modifier_ability_larva01_dash','modifier_ability_larva02_debuff','modifier_ability_larva03_buff'
local CAUGHT,SLEEP='modifier_ability_larva04_caught','modifier_ability_larva04_stun'
local function Now() return DotaTime() end
local function Copy(p) return Vector(p.x,p.y,p.z) end
local function HP(u) return u:GetHealth()/math.max(1,u:GetMaxHealth()) end
local function Valid(u) return Actions.ValidTarget(u) end
function L.IsHero(bot)
    return bot~=nil and bot==GetBot() and bot:GetUnitName()=='npc_dota_hero_dark_willow' and not bot:IsIllusion()
end
local function State(bot)
    bot.THD_Larva=bot.THD_Larva or {retry={},nextScan=-90,nextMotion=-90,slots={},items={}}
    return bot.THD_Larva
end
local function Log(bot,event,reason,detail)
    local s=State(bot)
    print(string.format('[BOT][Larva] revision=R4 pid=%d t=%.3f event=%s phase=%s reason=%s %s',
        bot:GetPlayerID(),Now(),event,s.flight and s.flight.purpose or s.follow and 'follow' or 'ordinary',reason or 'none',detail or ''))
end
local function Special(a,key,fallback)
    local n=a and a:GetSpecialValueFloat(key) or 0
    return type(n)=='number' and n>0 and n or fallback
end
local function QLength(bot,a)
    local length=Special(a,'length',1200)
    local talent=bot:GetAbilityByName('special_bonus_unique_larva_2')
    -- KV明确1200+800；兼容Bot特殊值getter仅给基值的情况，不按英雄等级推测天赋。
    if talent and talent:GetLevel()>0 then length=math.max(length,2000) end
    return length
end
local function AbilityGate(a)
    if a==nil or a:IsNull() then return 'ability_missing' end
    if a:IsHidden() then return 'ability_hidden' end
    if not a:IsActivated() then return 'ability_inactive' end
    if a:IsPassive() then return 'ability_passive' end
    if not a:IsItem() and a:GetLevel()<=0 then return 'ability_unlearned' end
    if not a:IsFullyCastable() then return 'cooldown_or_mana' end
end
local function Ready(a) return AbilityGate(a)==nil end
local function Live(a) return a and not a:IsNull() and (a:IsInAbilityPhase() or a:IsChanneling()) end
local function Remaining(u,name)
    if not Valid(u) or not u:HasModifier(name) then return 0 end
    local i=u:GetModifierByName(name)
    if i==nil or i<0 then return 0 end
    return math.max(0,u:GetModifierRemainingDuration(i))
end
local function Enemy(bot,u)
    return Valid(u) and u:IsHero() and u:GetTeam()~=bot:GetTeam() and not u:IsInvulnerable() and not IsPossibleIllusion(u)
end
local function SpellTarget(bot,u) return Enemy(bot,u) and not u:IsMagicImmune() end
local function Friendly(bot,u)
    return Valid(u) and u:IsHero() and u:GetTeam()==bot:GetTeam() and not u:IsIllusion() and not u:IsInvulnerable()
end
local function Count(bot,units,point,radius,enemy)
    local n=0
    for _,u in ipairs(units) do
        if (enemy and Enemy(bot,u) or not enemy and Friendly(bot,u)) and G.Distance(point,u:GetLocation())<=radius then n=n+1 end
    end
    return n
end
local function Toward(origin,point,length)
    local d=G.Distance(origin,point)
    if d<1 then return Copy(origin) end
    return origin+(point-origin)*(math.min(d,length)/d)
end
local function Context(bot)
    local s=State(bot)
    if s.context and Now()-s.context.at<0.20 then return s.context end
    local mode=bot:GetActiveMode()
    local c={at=Now(),enemies={},allies={bot},retreat=mode==BOT_MODE_RETREAT,
        combat=mode==BOT_MODE_ATTACK or mode==BOT_MODE_ROAM or mode==BOT_MODE_TEAM_ROAM,
        lane=mode==BOT_MODE_LANING,nearest=math.huge}
    c.defend=mode==BOT_MODE_DEFEND_TOWER_TOP or mode==BOT_MODE_DEFEND_TOWER_MID or mode==BOT_MODE_DEFEND_TOWER_BOT
    if Now()<720 and (mode==BOT_MODE_ATTACK or mode==BOT_MODE_FARM) then
        local lane=bot:GetAssignedLane()
        c.lane=(lane==LANE_TOP or lane==LANE_MID or lane==LANE_BOT)
            and GetUnitToLocationDistance(bot,GetLaneFrontLocation(bot:GetTeam(),lane,0))<=1800
    end
    -- 搜索半径遵守2019 API上限；长度天赋不授权读取更远的隐藏敌人。
    for _,u in ipairs(bot:GetNearbyHeroes(1599,true,BOT_MODE_NONE)) do
        if Enemy(bot,u) then c.enemies[#c.enemies+1]=u;c.nearest=math.min(c.nearest,GetUnitToUnitDistance(bot,u)) end
    end
    for _,u in ipairs(bot:GetNearbyHeroes(1599,false,BOT_MODE_NONE)) do
        if u~=bot and Friendly(bot,u) then c.allies[#c.allies+1]=u end
    end
    -- 近期受伤只读取本次生命的时间窗，避免复活后把旧伤害当作逃生证据。
    local recentWindow=s.respawnAt and math.min(2,math.max(0,Now()-s.respawnAt)) or 2
    c.recent=bot:WasRecentlyDamagedByAnyHero(recentWindow)
    c.serious=(HP(bot)<0.30 and (c.recent or c.nearest<900))
        or (c.retreat and (HP(bot)<0.5 or bot:GetActiveModeDesire()>=0.95))
    c.towers=Tower.Observe(bot,'larva').towers
    c.zones=Zones.Get(bot)
    s.context=c
    return c
end
local function PointSafe(bot,c,point,reference,allowHidden)
    if not allowHidden and not IsLocationVisible(point) then return false,'point_hidden' end
    if not allowHidden and not IsRadiusVisible(point,160) then return false,'radius_hidden' end
    if not IsLocationPassable(point) then return false,'unpassable' end
    -- 飞行维持使用起点地形，不能因当前运动位置改变而更换高度比较基准。
    if GetHeightLevel(reference or bot:GetLocation())~=GetHeightLevel(point) then return false,'height_mismatch' end
    local foe=bot:GetTeam()==TEAM_RADIANT and TEAM_DIRE or TEAM_RADIANT
    if G.Distance(point,GetShopLocation(foe,SHOP_HOME))<1700 then return false,'enemy_fountain' end
    if not G.ValidateMovementSegment(point,point,c.towers,120) then return false,'tower_zone' end
    if not G.ValidateMovementSegment(point,point,c.zones,80) then return false,'skill_zone' end
    return true,'safe'
end
local function SegmentSafe(bot,c,origin,point,reference)
    return PointSafe(bot,c,point,reference) and G.ValidateMovementSegment(origin,point,c.towers,100)
        and G.ValidateMovementSegment(origin,point,c.zones,64)
end
local function Pressure(bot,c,ally)
    local score,attackers,magic,witness=0,0,false,nil
    for _,u in ipairs(c.enemies) do
        if Enemy(bot,u) then
            local d=GetUnitToUnitDistance(u,ally)
            if u:GetAttackTarget()==ally and not u:IsDisarmed() and not u:IsStunned()
                and d<=u:GetAttackRange()+180 and ally:GetActualIncomingDamage(u:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL)>50 then
                attackers=attackers+1;score=score+110;witness=u
            end
            local a=u:GetCurrentActiveAbility()
            if d<900 and a and (a:IsInAbilityPhase() or a:IsChanneling()) and a:GetDamageType()==DAMAGE_TYPE_MAGICAL then
                magic=true
                if ally:WasRecentlyDamagedByAnyHero(1) then score=score+45;witness=witness or u end
            end
        end
    end
    for _,p in ipairs(ally:GetIncomingTrackingProjectiles() or {}) do
        if Enemy(bot,p.caster) then
            if p.is_attack and ally:GetActualIncomingDamage(p.caster:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL)>50 then
                score=math.max(score,160);witness=p.caster
            elseif not p.is_attack then
                magic=true
                if HP(ally)<0.7 then score=math.max(score,100);witness=p.caster end
            end
        end
    end
    return {score=score,attackers=attackers,magic=magic,witness=witness}
end
local function ObserveItems(bot)
    local s=State(bot);local slots,items={},{}
    for slot=0,8 do
        local item=bot:GetItemInSlot(slot)
        if item then
            local old=s.slots[item]
            local readyAt=old and old.readyAt or Now()
            if slot<6 and old and old.slot>=6 then readyAt=Now()+6.1 end
            slots[item]={slot=slot,readyAt=readyAt}
            if slot<6 then items[item:GetName()]={handle=item,slot=slot,readyAt=readyAt} end
        end
    end
    s.slots,s.items=slots,items
end
local function Item(bot,name)
    local entry=State(bot).items[name]
    if entry and Now()>=entry.readyAt and bot:GetItemInSlot(entry.slot)==entry.handle then return entry.handle end
end
local function Reserve(bot,a,harass)
    local n=0
    local e=bot:GetAbilityByName(E)
    if e~=a and Ready(e) then n=n+e:GetManaCost() end
    local q=bot:GetAbilityByName(Q)
    if q~=a and Ready(q) and (harass or a:GetName()==R) then n=n+q:GetManaCost() end
    return n
end
local function Budget(bot,a,harass) return bot:GetMana()>=a:GetManaCost()+Reserve(bot,a,harass) end
local function ClearPending(bot,s,p)
    if bot.THD_ActionProtection and bot.THD_ActionProtection.ability==p.handle then bot.THD_ActionProtection=nil end
    s.pending=nil
end
local function DisplacementRestriction(bot)
    if bot:IsRooted() then return 'rooted' end
    -- 2019 Bot API未提供TETHERED查询；经卷施加该状态而非ROOTED，须读取自身可见标记。
    if bot:HasModifier('modifier_item_morenjingjuan_antiblink') then return 'tethered_moren' end
    if IsYugi04NoDisplacementActive(bot) then return 'displacement_locked' end
end
local function CastRestriction(bot,a)
    if not bot:IsAlive() then return 'dead' end
    if bot:IsStunned() then return 'stunned' end
    if bot:IsHexed() then return 'hexed' end
    if bot:IsNightmared() then return 'nightmared' end
    if bot:IsChanneling() then return 'channeling' end
    if a and not a:IsNull() then
        if a:IsItem() and bot:IsMuted() then return 'muted' end
        if not a:IsItem() and bot:IsSilenced() then return 'silenced' end
        if a:GetName()==Q or a:GetName()=='item_wanmeitiaoyuezhuangzhi' then
            return DisplacementRestriction(bot)
        end
    end
end
local function CastDetail(bot,a)
    local s=State(bot)
    local valid=a~=nil and not a:IsNull()
    local active=bot:GetCurrentActiveAbility()
    local protection=bot.THD_ActionProtection
    return string.format('ability=%s alive=%s stunned=%s hexed=%s nightmared=%s channeling=%s silenced=%s muted=%s rooted=%s tethered_moren=%s displacement_locked=%s hidden=%s activated=%s fully_castable=%s cooldown=%.3f mana=%.1f mana_cost=%.1f pending=%s pending_age=%.3f retry_remaining=%.3f same_frame=%s casting=%s using=%s active=%s active_phase=%s action=%d queued=%d protection_remaining=%.3f',
        valid and a:GetName() or 'missing',tostring(bot:IsAlive()),tostring(bot:IsStunned()),tostring(bot:IsHexed()),
        tostring(bot:IsNightmared()),tostring(bot:IsChanneling()),tostring(bot:IsSilenced()),tostring(bot:IsMuted()),tostring(bot:IsRooted()),
        tostring(bot:HasModifier('modifier_item_morenjingjuan_antiblink')),tostring(IsYugi04NoDisplacementActive(bot)),
        tostring(valid and a:IsHidden()),tostring(valid and a:IsActivated()),tostring(valid and a:IsFullyCastable()),
        valid and a:GetCooldownTimeRemaining() or -1,bot:GetMana(),valid and a:GetManaCost() or -1,
        s.pending and s.pending.kind or 'none',s.pending and Now()-s.pending.at or -1,
        valid and math.max(0,(s.retry[a:GetName()] or -90)-Now()) or 0,tostring(s.issuedAt==Now()),
        tostring(bot:IsCastingAbility()),tostring(bot:IsUsingAbility()),active and not active:IsNull() and active:GetName() or 'none',
        tostring(Live(active)==true),bot:GetCurrentActionType(),bot:NumQueuedActions(),
        protection and math.max(0,protection.untilTime-Now()) or 0)
end
local function CanCast(bot,a,kind)
    if not Ready(a) then return false end
    -- FullyCastable只保证蓝量和冷却；先挡沉默等限制，避免生成不会提交的技能候选。物品仍可独立救援。
    local gate=CastRestriction(bot,a)
    if not gate then return true end
    local s=State(bot)
    s.castBlocks=s.castBlocks or {}
    local old=s.castBlocks[kind]
    if not old or old.gate~=gate or Now()-old.at>=0.5 then
        Log(bot,'admission_block','cast_'..gate,'kind='..kind..' '..CastDetail(bot,a))
        s.castBlocks[kind]={gate=gate,at=Now()}
    end
    return false
end
local function Submit(bot,a,kind,target,point,modifier,plan)
    local s=State(bot)
    local gate=s.pending and 'pending' or AbilityGate(a)
    if not gate and Now()<(s.retry[a:GetName()] or -90) then gate='retry' end
    if not gate and s.issuedAt==Now() then gate='same_frame' end
    gate=gate or CastRestriction(bot,a)
    if not gate and target and not Valid(target) then gate='target_invalid' end
    if gate then
        if s.flight then s.flight.lastSubmitGate=gate;s.flight.lastSubmitKind=kind end
        Log(bot,'submit_reject',gate,'kind='..kind..' target_valid='..tostring(target==nil or Valid(target))..' '..CastDetail(bot,a))
        return false
    end
    local cp=math.max(0,a:GetCastPoint())
    s.pending={handle=a,kind=kind,target=target,point=point and Copy(point),modifier=modifier,plan=plan,
        origin=Copy(bot:GetLocation()),cooldown=a:GetCooldownTimeRemaining(),at=Now(),settleAt=Now()+cp+0.03,untilAt=Now()+cp+0.40}
    if modifier then
        local watched=target or bot
        s.pending.hadModifier=watched:HasModifier(modifier)
        s.pending.modifierRemaining=Remaining(watched,modifier)
    end
    s.issuedAt=Now();s.nextScan=math.max(s.nextScan,Now()+0.10)
    Actions.Protect(bot,a,cp+0.40)
    bot.THD_CounterplayTailBlockAt=Now()
    if point then bot:Action_UseAbilityOnLocation(a,point)
    elseif target and kind~='w' then bot:Action_UseAbilityOnEntity(a,target)
    else bot:Action_UseAbility(a) end
    Actions.NoteIssued(bot,'ability',target,point)
    if Trace.ENABLED then
        pcall(Trace.FinalSite,bot,a,'larva_state.lua:'..kind,
            point and 'Action_UseAbilityOnLocation' or (target and kind~='w') and 'Action_UseAbilityOnEntity' or 'Action_UseAbility',point or target,nil,kind)
    end
    Log(bot,'order',kind,string.format('seq=%s target=%s x=%.1f y=%.1f evidence=attempt_only',
        tostring(bot.THD_ActionSequence or -1),target and target:GetUnitName() or 'point_or_self',
        point and point.x or bot:GetLocation().x,point and point.y or bot:GetLocation().y))
    return true
end
local function CastE(bot,c)
    local a=bot:GetAbilityByName(E)
    if not CanCast(bot,a,'e_rescue') then return false end
    local best,value=nil,0
    for _,ally in ipairs(c.allies) do
        if Friendly(bot,ally) and GetUnitToUnitDistance(bot,ally)<=a:GetCastRange()-15 and not ally:HasModifier(PROTECT) then
            local p=Pressure(bot,c,ally)
            local score=p.score*(1+(1-HP(ally))*2)
            -- 每名友军使用自己的modifier索引；艾莲只补充候选，不排斥普通救援。
            local i=ally:GetModifierByName('modifier_ability_thdots_ellen04_debuff')
            if i and i>=0 and ally:GetModifierStackCount(i)>=5 then
                local remaining=ally:GetModifierRemainingDuration(i)
                if remaining>0 and remaining<=0.6 then score=math.max(score,200) end
            end
            if score>value then best,value=ally,score end
        end
    end
    return best~=nil and value>=100 and Submit(bot,a,'e_rescue',best,nil,PROTECT)
end
local function RescueItems(bot,c)
    if bot:IsMuted() then return false end
    local mirror=Item(bot,'item_green_dam')
    if Ready(mirror) then
        for _,ally in ipairs(c.allies) do
            if Friendly(bot,ally) and GetUnitToUnitDistance(bot,ally)<=mirror:GetCastRange()-15
                and not ally:HasModifier('modifier_item_green_dam_barrier') then
                local p=Pressure(bot,c,ally)
                if p.magic and (HP(ally)<0.65 or ally:WasRecentlyDamagedByAnyHero(1))
                    and Submit(bot,mirror,'mirror',ally,nil,'modifier_item_green_dam_barrier') then return true end
            end
        end
    end
    local heal=Item(bot,'item_hakurei_ticket')
    if Ready(heal) then
        local amount,urgent=0,false
        local radius=Special(heal,'feast_radius',750)
        for _,ally in ipairs(c.allies) do
            if Friendly(bot,ally) and GetUnitToUnitDistance(bot,ally)<=radius
                and not ally:HasModifier('modifier_item_hakurei_ticket_feast_buff') then
                local effective=math.min(ally:GetMaxHealth()-ally:GetHealth(),Special(heal,'feast_heal_amount',250)+ally:GetMaxHealth()*0.1)
                amount=amount+effective
                urgent=urgent or (HP(ally)<0.4 and Pressure(bot,c,ally).score>0)
            end
        end
        if (amount>=400 or urgent) and Submit(bot,heal,'team_heal') then return true end
    end
    local flute=Item(bot,'item_bone_flute')
    if Ready(flute) and not bot:HasModifier('modifier_item_bone_flute_play_buff') then
        for _,ally in ipairs(c.allies) do
            if Friendly(bot,ally) and GetUnitToUnitDistance(bot,ally)<=Special(flute,'effect_radius',1000)
                and Pressure(bot,c,ally).score>=100
                and Submit(bot,flute,'team_cover',nil,nil,'modifier_item_bone_flute_play_buff') then return true end
        end
    end
    return false
end
local function RPoint(bot,c,origin,single)
    local a=bot:GetAbilityByName(R)
    if not Ready(a) then return nil end
    local radius=Special(a,'radius',525)-35
    local range=math.max(0,a:GetCastRange()-20)
    local points={}
    for i,u in ipairs(c.enemies) do
        if SpellTarget(bot,u) then
            points[#points+1]=Toward(origin,u:GetLocation(),range)
            for j=i+1,#c.enemies do
                local v=c.enemies[j]
                if SpellTarget(bot,v) then points[#points+1]=Toward(origin,(u:GetLocation()+v:GetLocation())*0.5,range) end
            end
        end
    end
    local best
    for _,point in ipairs(points) do
        local count,target=0,nil
        for _,u in ipairs(c.enemies) do
            if SpellTarget(bot,u) and G.Distance(point,u:GetLocation())<=radius and not u:HasModifier(CAUGHT) and not u:HasModifier(SLEEP) then
                count=count+1;target=target or u
            end
        end
        local usefulSingle=false
        if single and count==1 then
            for _,ally in ipairs(c.allies) do
                if Friendly(bot,ally) and GetUnitToUnitDistance(target,ally)<=target:GetAttackRange()+180
                    and target:GetAttackTarget()==ally and not target:IsDisarmed() then usefulSingle=true;break end
            end
        end
        if (count>=2 or usefulSingle) and (not best or count>best.count) then best={point=point,count=count,target=target} end
    end
    return best
end
local function CastR(bot,c,forced)
    local a=bot:GetAbilityByName(R)
    if not CanCast(bot,a,'r') or not Budget(bot,a,false) or (not forced and not c.combat and not c.lane and not c.retreat and not c.defend) then return false end
    local candidate=RPoint(bot,c,bot:GetLocation(),true)
    if candidate then
        Log(bot,'candidate','r',string.format('count=%d value=attack_speed_and_conditional_control',candidate.count))
        return Submit(bot,a,'r',candidate.target,candidate.point,CAUGHT)
    end
    return false
end
local function CastW(bot,c,forced)
    local a=bot:GetAbilityByName(W)
    if not CanCast(bot,a,'w') or not Budget(bot,a,true) then return false end
    if not forced and (c.serious or c.retreat or not (c.lane or c.combat or c.defend)) then return false end
    for _,u in ipairs(c.enemies) do
        if SpellTarget(bot,u) and GetUnitToUnitDistance(bot,u)<=Special(a,'radius',425)-20
            and not u:HasModifier(POWDER) and not u:IsNightmared() then return Submit(bot,a,'w',u,nil,POWDER) end
    end
    return false
end
local function ControlItems(bot,c)
    if bot:IsMuted() or not (c.combat or c.lane or c.retreat or c.defend) then return false end
    local a=Item(bot,'item_morenjingjuan')
    if not Ready(a) then a=Item(bot,'item_tentacle') end
    if not Ready(a) then return false end
    for _,u in ipairs(c.enemies) do
        if SpellTarget(bot,u) and GetUnitToUnitDistance(bot,u)<=a:GetCastRange()-20
            and not u:HasModifier('modifier_item_morenjingjuan_antiblink') then
            local chase=not c.retreat or u:GetAttackTarget()==bot or GetUnitToUnitDistance(bot,u)<600
            local advice=Control.Evaluate(u,{ability=a,dimension='movement',impactDelay=a:GetCastPoint(),purpose=c.retreat and 'escape' or 'engage'})
            if chase and advice.decision=='ALLOW' and Submit(bot,a,'root',u) then return true end
        end
    end
    return false
end
local function EscapePoint(bot,c,length)
    local origin=bot:GetLocation()
    local options={GetShopLocation(bot:GetTeam(),SHOP_HOME)}
    for _,ally in ipairs(c.allies) do if ally~=bot and Friendly(bot,ally) then options[#options+1]=ally:GetLocation() end end
    for _,point in ipairs(options) do
        for _,distance in ipairs({length,length*0.7,length*0.45}) do
            local goal=Toward(origin,point,distance)
            if G.Distance(origin,goal)>220 and SegmentSafe(bot,c,origin,goal)
                and Count(bot,c.enemies,goal,650,true)<=Count(bot,c.enemies,origin,650,true) then return goal end
        end
    end
end
local function EscapeRequired(bot,c,report)
    local s=State(bot)
    local pressure=Pressure(bot,c,bot).score
    local home=G.Distance(bot:GetLocation(),GetShopLocation(bot:GetTeam(),SHOP_HOME))
    local age=s.respawnAt and Now()-s.respawnAt or math.huge
    local reason
    -- 模式可跨死亡保留；出生地/刚复活必须有当前敌人或弹道，不能拿上一条Retreat当威胁。
    if home<1400 and c.nearest>900 and pressure<100 then reason='home_without_threat'
    elseif age<1 and c.nearest>650 and pressure<100 then reason='respawn_without_threat'
    elseif not c.recent and c.nearest>650 and pressure<100 then reason='no_observed_threat' end
    if reason and report and s.escapeReject~=reason then
        Log(bot,'admission_block','escape_'..reason,string.format('mode=%d hp=%.3f home_distance=%.1f respawn_age=%.3f nearest=%.1f pressure=%.1f',
            bot:GetActiveMode(),HP(bot),home,age,c.nearest,pressure))
    end
    if report or reason==nil then s.escapeReject=reason end
    return reason==nil,pressure>=100 or c.nearest<500 or (HP(bot)<0.3 and c.recent)
end
local function JumpEscape(bot,c)
    local a=Item(bot,'item_wanmeitiaoyuezhuangzhi')
    if not CanCast(bot,a,'jump_escape') or not EscapeRequired(bot,c,false) then return false end
    local point=EscapePoint(bot,c,Special(a,'distance',499)-25)
    return point~=nil and Submit(bot,a,'jump_escape',nil,point)
end
local function QPoint(plan,progress)
    local length=G.Distance(plan.origin,plan.castPoint)
    local offset=plan.castPoint-plan.origin
    local axis=Vector(offset.x/math.max(1,length),offset.y/math.max(1,length),0)
    local right=Vector(axis.y,-axis.x,0)
    local theta=2*math.pi*progress
    return plan.origin+axis*(length*(1-math.cos(theta))*0.5)-right*(math.sin(theta)*plan.width*0.5)
end
local function EscapeGain(plan,point)
    local length=G.Distance(plan.origin,plan.castPoint)
    local offset,travel=plan.castPoint-plan.origin,point-plan.origin
    return (travel.x*offset.x+travel.y*offset.y)/math.max(1,length),math.min(350,length*0.8)
end
local function QPlan(bot,a,castPoint,purpose,target,progress)
    local plan={origin=Copy(bot:GetLocation()),castPoint=Copy(castPoint),purpose=purpose,target=target,
        duration=Special(a,'duration',2),width=Special(a,'width',400),landProgress=progress}
    if Valid(target) then plan.targetName=target:GetUnitName();plan.targetPID=target:GetPlayerID() end
    plan.goal=progress and QPoint(plan,progress) or Copy(castPoint)
    return plan
end
local function QPath(bot,c,plan)
    if G.Distance(plan.origin,plan.castPoint)<220 then return false end
    local previous=plan.origin
    -- 游戏侧固定宽度、固定总时长；按真实方向检查整条往返轨迹，放弃降落后仍能安全返回。
    for i=1,16 do
        local point=QPoint(plan,i/16)
        if not SegmentSafe(bot,c,previous,point,plan.origin) then return false end
        previous=point
    end
    return true
end
local function LandingReach(bot)
    local w=bot:GetAbilityByName(W)
    return math.max(220,bot:GetAttackRange()-60,w and w:GetLevel()>0 and Special(w,'radius',425)-60 or 0)
end
local function EntryFlight(f) return f and (f.purpose=='entry' or f.purpose=='chase') end
local function EntrySafety(bot,c,goal,target,origin,admitting,allowHidden)
    local d={hp=HP(bot),retreat=c.retreat,serious=c.serious,mode=bot:GetActiveMode(),friends=1,support=0,
        enemies=Count(bot,c.enemies,goal,900,true),engaged=false,w=Ready(bot:GetAbilityByName(W)),r=Ready(bot:GetAbilityByName(R)),
        targetValid=SpellTarget(bot,target),targetDistance=Valid(target) and G.Distance(goal,target:GetLocation()) or -1}
    d.pointSafe,d.pointGate=PointSafe(bot,c,goal,origin,allowHidden)
    d.exit=(Ready(Item(bot,'item_wanmeitiaoyuezhuangzhi')) and DisplacementRestriction(bot)==nil)
        or (G.Distance(origin,goal)>220 and SegmentSafe(bot,c,goal,origin,origin))
    for _,ally in ipairs(c.allies) do
        if ally~=bot and Friendly(bot,ally) and G.Distance(goal,ally:GetLocation())<=(admitting and 900 or 1000)
            and HP(ally)>(admitting and 0.3 or 0.25)
            and (not admitting or (not ally:IsStunned() and not ally:IsHexed() and not ally:IsNightmared()
                and ally:GetActiveMode()~=BOT_MODE_RETREAT)) then
            d.friends=d.friends+1;d.support=d.support+1
            if not d.exit and SegmentSafe(bot,c,goal,ally:GetLocation(),origin) then d.exit=true end
            if d.targetValid and (ally:GetAttackTarget()==target or target:GetAttackTarget()==ally) then d.engaged=true end
        end
    end
    local gate='safe'
    if not d.targetValid then gate='target_invalid'
    elseif d.hp<(admitting and 0.65 or 0.45) then gate='health'
    elseif admitting and (c.retreat or c.serious) then gate='entry_mode'
    elseif not admitting and c.serious and d.hp<0.6 and (c.recent or c.nearest<700) then gate='serious_danger'
    elseif not d.pointSafe then gate=d.pointGate
    elseif d.support==0 then gate='no_support'
    elseif not d.exit then gate='no_exit'
    elseif d.enemies>d.friends then gate='outnumbered' end
    return gate=='safe',gate,d
end
local function EntryAdmission(bot,c,plan)
    local ok,gate,d=EntrySafety(bot,c,plan.goal,plan.target,plan.origin,true)
    if not ok then return false,gate,d end
    local r=RPoint(bot,c,plan.goal,false)
    if r and r.count>=2 then plan.purpose='entry';d.benefit='multi_r'
    elseif plan.gain>=0.15 and (d.engaged or (c.combat and bot:GetAttackTarget()==plan.target)) then
        plan.purpose='chase';d.benefit=d.w and 'w_or_attack_chase' or 'attack_chase'
    else return false,'no_entry_benefit',d end
    plan.admission=d
    plan.visibleGoal={point=Copy(plan.goal),at=Now()}
    return true,'admitted',d
end
local function EntryMaintain(bot,c,f,point)
    -- 不重做准入收益：途中W/R已消耗、队友换普攻目标或短暂受控均不能单独取消既定降落。
    local goal=point or f.goal
    local remote=point==nil and bot:HasModifier(DASH)
    local pointVisible,radiusVisible=IsLocationVisible(goal),IsRadiusVisible(goal,160)
    if remote and pointVisible and radiusVisible then f.visibleGoal={point=Copy(goal),at=Now()} end
    local memo=f.visibleGoal
    local matched=memo~=nil and G.Distance(memo.point,goal)<=1
    local age=matched and Now()-memo.at or -1
    -- 只维持近期已验证的远落点，最多0.65秒；新落点、近点和实际降落一律重新要求视野。
    local grace=remote and not (pointVisible and radiusVisible) and matched and age<0.65
        and G.Distance(bot:GetLocation(),goal)>300
    local ok,gate,d=EntrySafety(bot,c,goal,f.target,f.origin,false,grace)
    d.visibilityGrace=grace;d.visibilityAge=age;d.visibilityUntil=matched and memo.at+0.65 or Now()
    d.pointVisible,d.radiusVisible=pointVisible,radiusVisible
    if grace and d.pointSafe then d.pointGate='vision_grace' end
    if remote then
        local state=pointVisible and radiusVisible and 'visible' or grace and 'tolerated'
            or not matched and 'new_goal_hidden' or age>=0.65 and 'grace_expired' or 'near_hidden'
        if state~=f.visionState then
            Log(bot,'entry_visibility',state,string.format('point_visible=%s radius_visible=%s age=%.3f grace_remaining=%.3f distance=%.1f landing_x=%.1f landing_y=%.1f safety_gate=%s',
                tostring(pointVisible),tostring(radiusVisible),age,math.max(0,d.visibilityUntil-Now()),
                G.Distance(bot:GetLocation(),goal),goal.x,goal.y,gate))
            f.visionState=state
        end
    end
    return ok,gate,d
end
local function EntryDetail(bot,f,gate,d)
    local old=f.admission or {}
    local point=bot:GetLocation()
    return string.format('gate=%s target=%s target_pid=%d hp=%.3f mode=%d retreat=%s serious=%s friends=%d enemies=%d support=%d exit=%s point_gate=%s w_ready=%s r_ready=%s engaged=%s admitted_hp=%s admitted_friends=%s admitted_enemies=%s admitted_support=%s admitted_exit=%s admitted_engaged=%s admitted_w=%s admitted_r=%s target_distance=%.1f elapsed=%.3f cast_x=%.1f cast_y=%.1f landing_x=%.1f landing_y=%.1f actual_x=%.1f actual_y=%.1f',
        gate,f.targetName or 'invalid',f.targetPID or -1,
        d.hp,d.mode,tostring(d.retreat),tostring(d.serious),d.friends,d.enemies,d.support,tostring(d.exit),d.pointGate,
        tostring(d.w),tostring(d.r),tostring(d.engaged),tostring(old.hp),tostring(old.friends),tostring(old.enemies),
        tostring(old.support),tostring(old.exit),tostring(old.engaged),tostring(old.w),tostring(old.r),d.targetDistance,Now()-(f.started or Now()),
        f.castPoint.x,f.castPoint.y,f.goal.x,f.goal.y,point.x,point.y)
        ..string.format(' visibility_grace=%s visibility_age=%.3f point_visible=%s radius_visible=%s',
            tostring(d.visibilityGrace==true),d.visibilityAge or -1,tostring(d.pointVisible),tostring(d.radiusVisible))
end
local function QDamage(bot,a,target)
    local bonus=0
    local ok,value=pcall(function()
        local own,other=0,0
        for _,attribute in ipairs({ATTRIBUTE_STRENGTH,ATTRIBUTE_AGILITY,ATTRIBUTE_INTELLECT}) do
            local x,y=bot:GetAttributeValue(attribute),target:GetAttributeValue(attribute)
            if x<0 or y<0 then return 0 end
            own,other=own+x,other+y
        end
        return math.abs(own-other)*Special(a,'damage_mul_bonus',2)
    end)
    if ok then bonus=value end
    return target:GetActualIncomingDamage(Special(a,'damage',100)+bonus,DAMAGE_TYPE_MAGICAL)
end
local function CastQ(bot,c,escape)
    local a=bot:GetAbilityByName(Q)
    if not CanCast(bot,a,escape and 'q_escape' or 'q') then return false end
    local length=QLength(bot,a)
    if escape then
        local needed,urgent=EscapeRequired(bot,c,false)
        if not needed then return false end
        local castPoint=EscapePoint(bot,c,length)
        if not castPoint then return false end
        local distance=G.Distance(bot:GetLocation(),castPoint)
        -- 近点Q会变成慢圆周；只为真实紧迫的逃生保留短距离例外。
        if distance<700 and not urgent then return false end
        for _,progress in ipairs({0.30,0.40,0.50}) do
            local plan=QPlan(bot,a,castPoint,'escape',nil,progress)
            local gain,minGain=EscapeGain(plan,plan.goal)
            if gain>=minGain
                and SegmentSafe(bot,c,plan.origin,plan.goal,plan.origin)
                and Count(bot,c.enemies,plan.goal,650,true)<=Count(bot,c.enemies,plan.origin,650,true)
                and QPath(bot,c,plan) then
                Log(bot,'candidate','q_escape',string.format('cast_distance=%.1f landing_distance=%.1f forward=%.1f min_gain=%.1f short_emergency=%s',
                    distance,G.Distance(plan.origin,plan.goal),gain,minGain,tostring(distance<700)))
                return Submit(bot,a,'q_escape',nil,plan.castPoint,nil,plan)
            end
        end
        return false
    end
    if c.retreat or c.serious or not Budget(bot,a,true) or not (c.lane or c.combat or c.defend) then return false end
    local origin=bot:GetLocation()
    if not PointSafe(bot,c,origin) then return false end
    local duration,width=Special(a,'duration',2),Special(a,'width',400)
    local cp,reach=a:GetCastPoint(),LandingReach(bot)
    local speed=math.max(1,bot:GetCurrentMovementSpeed())
    local progressList={0.18,0.24,0.30,0.36,0.42,0.48,0.50}
    local landings,passes={},{}
    for _,u in ipairs(c.enemies) do
        if SpellTarget(bot,u) and not u:IsNightmared() and GetUnitToUnitDistance(bot,u)>300 then
            -- 每目标预测七个时刻；方向/长度组合只做向量运算，不增加单位扫描频率。
            local predicted={}
            for i,progress in ipairs(progressList) do predicted[i]=u:GetExtrapolatedLocation(cp+duration*progress) end
            local direction=predicted[4]-origin
            local distance=direction:Length2D()
            if distance>1 then
                local axis=direction/distance
                local bestLanding,bestPass
                local lengths={length,math.max(700,length*0.65),math.min(length,math.max(700,distance+180))}
                for _,routeLength in ipairs(lengths) do
                    for _,angle in ipairs({0,0.35,-0.35}) do
                        local direction2=Vector(axis.x*math.cos(angle)-axis.y*math.sin(angle),axis.x*math.sin(angle)+axis.y*math.cos(angle),0)
                        local castPoint=origin+direction2*routeLength
                        local route={origin=origin,castPoint=castPoint,width=width}
                        for i,progress in ipairs(progressList) do
                            local point=QPoint(route,progress)
                            local hitDistance=G.Distance(point,predicted[i])
                            local eta=cp+duration*progress
                            local walk=math.max(0,G.Distance(origin,predicted[i])-reach)/speed
                            local gain=walk-eta
                            local score=gain*100+G.Distance(origin,point)*0.03-hitDistance*0.1
                            if hitDistance<=reach and G.Distance(origin,point)>=300 and (not bestLanding or score>bestLanding.score) then
                                bestLanding={origin=Copy(origin),castPoint=Copy(castPoint),goal=point,purpose='entry',target=u,
                                    duration=duration,width=width,landProgress=progress,score=score,gain=gain,eta=eta,walk=walk}
                            end
                            local passScore=hitDistance+eta*30
                            if hitDistance<=160 and (not bestPass or passScore<bestPass.score) then
                                bestPass={origin=Copy(origin),castPoint=Copy(castPoint),goal=Copy(castPoint),purpose='harass',target=u,
                                    duration=duration,width=width,score=passScore,eta=eta}
                            end
                        end
                    end
                end
                if bestLanding then
                    bestLanding.targetName=u:GetUnitName();bestLanding.targetPID=u:GetPlayerID();landings[#landings+1]=bestLanding
                end
                if bestPass then
                    bestPass.targetName=u:GetUnitName();bestPass.targetPID=u:GetPlayerID();passes[#passes+1]=bestPass
                end
            end
        end
    end
    table.sort(landings,function(x,y) return x.score>y.score end)
    table.sort(passes,function(x,y) return x.score<y.score end)
    for _,plan in ipairs(landings) do
        local admitted=EntryAdmission(bot,c,plan)
        if admitted then
            local w,r=bot:GetAbilityByName(W),bot:GetAbilityByName(R)
            local mana=a:GetManaCost()+Reserve(bot,a,false)
            if Ready(w) then mana=mana+w:GetManaCost() end
            if plan.admission.benefit=='multi_r' and Ready(r) then mana=mana+r:GetManaCost() end
            if bot:GetMana()>=mana and QPath(bot,c,plan) then
                Log(bot,'candidate','q_'..plan.purpose,string.format('target=%s target_pid=%d cast_distance=%.1f landing_x=%.1f landing_y=%.1f eta=%.3f walk_eta=%.3f benefit=%s w_ready=%s r_ready=%s evidence=trajectory_estimate',
                    plan.target:GetUnitName(),plan.target:GetPlayerID(),G.Distance(plan.origin,plan.castPoint),plan.goal.x,plan.goal.y,
                    plan.eta,plan.walk,plan.admission.benefit,tostring(plan.admission.w),tostring(plan.admission.r)))
                return Submit(bot,a,'q_'..plan.purpose,nil,plan.castPoint,nil,plan)
            end
        end
    end
    for _,plan in ipairs(passes) do
        if QPath(bot,c,plan) then
            Log(bot,'candidate','q_harass',string.format('target=%s cast_distance=%.1f damage_estimate=%.1f evidence=static_estimate',
                plan.target:GetUnitName(),G.Distance(plan.origin,plan.castPoint),QDamage(bot,a,plan.target)))
            return Submit(bot,a,'q_harass',nil,plan.castPoint,nil,plan)
        end
    end
    return false
end
local function TrackLanding(bot,f)
    if not SpellTarget(bot,f.target) then return false,'target_invalid' end
    local elapsed=Now()-f.started
    local reach=LandingReach(bot)
    local remaining=f.landProgress*f.duration-elapsed
    if remaining>=-0.15 and G.Distance(f.goal,f.target:GetExtrapolatedLocation(math.max(0,remaining)))<=reach+70 then return true end
    local actual=bot:GetLocation()
    if elapsed<=f.duration*0.65 and G.Distance(actual,f.target:GetLocation())<=reach
        and G.Distance(f.origin,actual)>=300 then return true end
    -- 只在0.20秒复核时调整既定椭圆上的降落点；不会重发Q或追着目标改变施法轴。
    local best
    for _,progress in ipairs({0.18,0.24,0.30,0.36,0.42,0.48,0.50}) do
        local eta=f.duration*progress-elapsed
        if eta>=0.06 then
            local point=QPoint(f,progress)
            local distance=G.Distance(point,f.target:GetExtrapolatedLocation(eta))
            if distance<=reach and G.Distance(f.origin,point)>=300 and (not best or eta<best.eta) then
                best={point=point,progress=progress,eta=eta}
            end
        end
    end
    if not best then return false,'target_out_of_route' end
    local changed=G.Distance(f.goal,best.point)>100
    f.goal,f.landProgress=best.point,best.progress
    if changed then
        Log(bot,'landing_plan','chase_adjustment',string.format('landing_x=%.1f landing_y=%.1f remaining=%.3f cast_axis_unchanged=true',f.goal.x,f.goal.y,best.eta))
    end
    return true
end
local function LandingStatus(bot,c,f,actual,elapsed,protected)
    local s=State(bot)
    local gain,minGain=EscapeGain(f,actual)
    local d={near=G.Distance(actual,f.goal)<=140,distance=G.Distance(actual,f.goal),
        plannedAt=f.duration*f.landProgress,latest=f.duration*(f.purpose=='escape' and 1 or 0.65),
        forward=gain,minGain=minGain,
        protected=protected,originEnemies=0,actualEnemies=0}
    d.chase=EntryFlight(f) and SpellTarget(bot,f.target) and elapsed<=f.duration*0.65
        and G.Distance(f.origin,actual)>=300 and G.Distance(actual,f.target:GetLocation())<=LandingReach(bot)
        and (f.purpose=='chase' or d.near)
    -- 撤退不再只等140范围的瞬时窗口：过了计划时刻后，仍有足够轴向逃生收益就复核当前落点。
    -- 保留真实施法保护、地形/塔区和人数检查；沉默等限制解除后可在返程尚未丢失收益前补降。
    d.catchup=f.purpose=='escape' and elapsed>=d.plannedAt and d.forward>=d.minGain
    if f.purpose=='escape' then
        d.latest=f.duration-0.12
        d.originEnemies=Count(bot,c.enemies,f.origin,650,true)
        d.actualEnemies=Count(bot,c.enemies,actual,650,true)
    end
    d.pointSafe,d.pointGate=PointSafe(bot,c,actual,f.origin)
    local stop=bot:GetAbilityByName(STOP)
    d.abilityGate=AbilityGate(stop) or 'ready'
    d.restriction=CastRestriction(bot,stop) or 'free'
    d.retry=math.max(f.stopRetry or -90,s.retry[STOP] or -90)
    local gate='ready'
    if elapsed<f.duration*0.12 then gate='too_early'
    elseif elapsed>d.latest then gate='landing_deadline'
    -- near与补降共用轴向收益下限，不能用140落点容差绕过有效撤退距离。
    elseif f.purpose=='escape' and d.forward<d.minGain then gate='escape_gain_insufficient'
    elseif not (d.near or d.chase or d.catchup) then gate='await_goal'
    elseif not d.pointSafe then gate=d.pointGate
    elseif f.purpose=='escape' and d.actualEnemies>d.originEnemies then gate='escape_more_enemies'
    elseif s.pending then gate='pending'
    elseif protected then gate='action_protected'
    elseif d.restriction~='free' then gate=d.restriction
    elseif d.abilityGate~='ready' then gate=d.abilityGate
    elseif f.stops>=2 then gate='stop_attempt_limit'
    elseif Now()<d.retry then gate='stop_retry'
    elseif s.issuedAt==Now() then gate='same_frame' end
    if gate=='ready' and EntryFlight(f) then
        local safe,entryGate=EntryMaintain(bot,c,f,actual)
        if not safe then gate='entry_'..entryGate end
    end
    d.gate=gate
    return d,stop
end
local function LogLanding(bot,c,f,d,stop,elapsed,gap,gate)
    gate=gate or d.gate
    f.lastLandGate=gate
    local signature=gate..':'..tostring(d.near)..':'..tostring(d.catchup)..':'..d.pointGate..':'..d.abilityGate..':'..d.restriction
    if signature==f.landLogKey and Now()<(f.nextLandLog or -90) then return end
    f.landLogKey=signature;f.nextLandLog=Now()+0.25
    local actual=bot:GetLocation()
    Log(bot,'landing_gate',gate,string.format('elapsed=%.3f planned_at=%.3f latest=%.3f check_gap=%.3f max_gap=%.3f checks=%d distance=%.1f near=%s chase=%s catchup=%s forward=%.1f min_gain=%.1f point_gate=%s origin_enemies=%d actual_enemies=%d protected=%s stop_gate=%s cast_gate=%s stops=%d retry_remaining=%.3f context_age=%.3f actual_x=%.1f actual_y=%.1f landing_x=%.1f landing_y=%.1f ',
        elapsed,d.plannedAt,d.latest,gap,f.maxMotionGap,f.motionChecks,d.distance,tostring(d.near),tostring(d.chase),tostring(d.catchup),
        d.forward,d.minGain,d.pointGate,d.originEnemies,d.actualEnemies,tostring(d.protected),d.abilityGate,d.restriction,f.stops,
        math.max(0,d.retry-Now()),Now()-c.at,actual.x,actual.y,f.goal.x,f.goal.y)..CastDetail(bot,stop))
end
function L.Observe(bot)
    if not L.IsHero(bot) then return end
    local s=State(bot)
    if not bot:IsAlive() then
        if s.pending then ClearPending(bot,s,s.pending) end
        s.flight,s.follow,s.context,s.wasAlive=nil,nil,nil,false
        return
    end
    if s.wasAlive==false then
        s.respawnAt=Now();s.context=nil;s.nextScan=-90;s.nextMotion=-90;s.retry={};s.escapeReject=nil;s.castBlocks=nil
        Log(bot,'respawn','clear_previous_life_context',string.format('mode=%d x=%.1f y=%.1f',bot:GetActiveMode(),bot:GetLocation().x,bot:GetLocation().y))
    end
    s.wasAlive=true
    local motion=bot:HasModifier(DASH)
    local p=s.pending
    if p and p.handle:IsNull() then ClearPending(bot,s,p);p=nil end
    if p then
        local live=Live(p.handle)
        if live and not p.phaseSeen then p.phaseSeen=true;Log(bot,'phase',p.kind,'evidence=ability_phase_or_channel') end
        if p.plan and motion then
            local f={}
            for key,value in pairs(p.plan) do f[key]=value end
            local remaining=Remaining(bot,DASH)
            f.origin=p.origin;f.started=Now()-(remaining>0 and math.max(0,f.duration-remaining) or 0);f.stops=0
            f.lastMotionAt=f.started;f.motionChecks=0;f.maxMotionGap=0
            s.flight=f
            s.follow=nil
            Log(bot,'flight_seen',p.kind,string.format('origin_x=%.1f origin_y=%.1f cast_x=%.1f cast_y=%.1f landing_x=%.1f landing_y=%.1f land_progress=%s target=%s evidence=self_motion_modifier',
                f.origin.x,f.origin.y,f.castPoint.x,f.castPoint.y,f.goal.x,f.goal.y,tostring(f.landProgress),
                Valid(f.target) and f.target:GetUnitName() or 'none'))
            ClearPending(bot,s,p)
        elseif not live and Now()>=p.settleAt then
            local effect=false
            if p.kind=='jump_escape' then effect=G.Distance(bot:GetLocation(),p.origin)>=180 and G.Distance(bot:GetLocation(),p.point)<=180
            elseif p.modifier then
                local watched=p.target or bot
                effect=Valid(watched) and watched:HasModifier(p.modifier)
                    and (not p.hadModifier or Remaining(watched,p.modifier)>p.modifierRemaining+0.1)
            end
            local spent=p.handle:GetCooldownTimeRemaining()>p.cooldown+0.01
            if not p.plan and (effect or spent) then
                Log(bot,'observation',p.kind,effect and 'evidence=visible_state_or_position' or 'evidence=cooldown_only_not_effect_proof')
                ClearPending(bot,s,p)
            elseif Now()>=p.untilAt then
                s.retry[p.handle:GetName()]=Now()+0.5
                Log(bot,'unconfirmed',p.kind,string.format('mode=%d hp=%.3f phase_seen=%s respawn_age=%.3f evidence=deadline_release_not_engine_reject_reason',
                    bot:GetActiveMode(),HP(bot),tostring(p.phaseSeen==true),s.respawnAt and Now()-s.respawnAt or -1))
                ClearPending(bot,s,p)
            end
        end
    end
    local f=s.flight
    if motion and not f then
        -- 只接管本机已存在的Q飞行；没有自身订单时不猜测进场意图。
        s.flight={purpose='harass',origin=Copy(bot:GetLocation()),goal=Copy(bot:GetLocation()),castPoint=Copy(bot:GetLocation()),
            duration=Special(bot:GetAbilityByName(Q),'duration',2),started=Now(),stops=0,adopted=true}
        f=s.flight
    end
    if f and not motion then
        local point=Copy(bot:GetLocation())
        local error=f.stopPoint and G.Distance(point,f.stopPoint) or -1
        local landed=f.stopIssued and error>=0 and error<=180
        local gain,minGain=EscapeGain(f,point)
        Log(bot,'flight_end',landed and 'landing_confirmed' or 'returned_or_interrupted',
            string.format('x=%.1f y=%.1f observed_duration=%.3f expected_duration=%.3f early_end=%s stop_orders=%d landing_error=%.1f planned_goal_error=%.1f origin_distance=%.1f forward=%.1f min_gain=%.1f motion_checks=%d max_motion_gap=%.3f last_motion_age=%.3f last_land_gate=%s last_submit_kind=%s last_submit_gate=%s end_stunned=%s end_hexed=%s end_nightmared=%s end_silenced=%s evidence=motion_ended_and_position_not_destroy_reason',
                point.x,point.y,Now()-f.started,f.duration,tostring(not landed and Now()-f.started<f.duration-0.1),f.stops,error,
                G.Distance(point,f.goal),G.Distance(point,f.origin),gain,minGain,
                f.motionChecks or 0,f.maxMotionGap or 0,Now()-(f.lastMotionAt or f.started),f.lastLandGate or 'not_checked',
                f.lastSubmitKind or 'none',f.lastSubmitGate or 'none',tostring(bot:IsStunned()),tostring(bot:IsHexed()),tostring(bot:IsNightmared()),tostring(bot:IsSilenced())))
        s.flight=nil
        if landed and EntryFlight(f) and SpellTarget(bot,f.target) then
            f.goal=point;f.expires=Now()+0.9;f.step='r';s.follow=f
        else s.follow=nil end
    end
    if s.follow and (Now()>s.follow.expires or not SpellTarget(bot,s.follow.target)) then s.follow=nil end
end
function L.Protected(bot) return Actions.LarvaProtected(bot) end
function L.GetDesire(bot)
    if not L.IsHero(bot) then return BOT_MODE_DESIRE_NONE end
    L.Observe(bot)
    return L.Protected(bot) and BOT_MODE_DESIRE_ABSOLUTE+0.01 or BOT_MODE_DESIRE_NONE
end
function L.Think(bot)
    if not L.IsHero(bot) then return false end
    L.Observe(bot)
    local s=State(bot)
    if s.flight then
        if Now()<s.nextMotion then return true end
        s.nextMotion=Now()+0.05
        local f=s.flight
        local gap=Now()-(f.lastMotionAt or f.started)
        f.lastMotionAt=Now();f.motionChecks=(f.motionChecks or 0)+1;f.maxMotionGap=math.max(f.maxMotionGap or 0,gap)
        -- 0.05秒只推进运动/落地窗口；单位、塔、区域及技能候选仍按0.20秒刷新。
        local c=Context(bot)
        local actual=bot:GetLocation()
        local elapsed=Now()-f.started
        if EntryFlight(f) and Now()>=(f.nextReview or -90) then
            f.nextReview=Now()+0.20
            local tracked,trackGate=TrackLanding(bot,f)
            local safe,gate,detail=EntryMaintain(bot,c,f)
            if detail.visibilityGrace then f.nextReview=math.min(f.nextReview,detail.visibilityUntil) end
            if not tracked or not safe then
                Log(bot,'cancel','entry_invalid',EntryDetail(bot,f,not tracked and trackGate or gate,detail))
                f.purpose='harass'
            end
        end
        local protected=Actions.Protected(bot,'larva')
        local landing,stop
        if not f.adopted and f.purpose~='harass' then landing,stop=LandingStatus(bot,c,f,actual,elapsed,protected) end
        -- 途中技能的真实前摇/确认仍受保护；维持检查不会用STOP截断它们。
        if s.pending or protected then
            if landing then LogLanding(bot,c,f,landing,stop,elapsed,gap) end
            return true
        end
        local scan=Now()>=(f.nextCast or -90)
        if scan then
            f.nextCast=Now()+0.20
            if CastE(bot,c) then
                if landing then LogLanding(bot,c,f,landing,stop,elapsed,gap,'rescue_e_priority') end
                return true
            end
        end
        if landing and landing.gate=='ready' then
            if Submit(bot,stop,'q_land') then
                f.stopIssued=true;f.stopPoint=Copy(actual);f.stops=f.stops+1;f.stopRetry=Now()+0.35
                f.lastSubmitKind='q_land';f.lastSubmitGate='issued'
                LogLanding(bot,c,f,landing,stop,elapsed,gap,'submitted')
                local reason=landing.chase and 'chase_in_range' or landing.near and 'planned_point' or 'escape_catchup'
                Log(bot,'landing_order',reason,string.format('x=%.1f y=%.1f elapsed=%.3f evidence=attempt_only',actual.x,actual.y,elapsed))
                return true
            end
            LogLanding(bot,c,f,landing,stop,elapsed,gap,'submit_'..f.lastSubmitGate)
        elseif landing then LogLanding(bot,c,f,landing,stop,elapsed,gap) end
        if scan then
            local remaining=f.purpose=='harass' and f.duration-elapsed or f.landProgress*f.duration-elapsed
            local r,w=bot:GetAbilityByName(R),bot:GetAbilityByName(W)
            -- 给计划降落留出前摇及确认余量；紧急E优先，普通W/R不挤占即将到达的落地窗口。
            if r and remaining>=r:GetCastPoint()+0.15 and CastR(bot,c,true) then return true end
            if w and remaining>=w:GetCastPoint()+0.15 and CastW(bot,c,true) then return true end
        end
        return true
    end
    if s.pending then return true end
    if s.follow then
        local c=Context(bot);local follow=s.follow
        local safe,gate,detail=EntryMaintain(bot,c,follow,bot:GetLocation())
        if not safe or G.Distance(bot:GetLocation(),follow.goal)>180 then
            Log(bot,'cancel','landing_recheck_failed',EntryDetail(bot,follow,not safe and gate or 'landing_mismatch',detail))
            s.follow=nil
            if c.retreat or c.serious then return JumpEscape(bot,c) or CastQ(bot,c,true) end
            return true
        end
        if Actions.Protected(bot,'larva') then return true end
        if CastE(bot,c) then return true end
        if follow.step=='r' then
            follow.step='w'
            if CastR(bot,c,true) then return true end
        end
        if CastW(bot,c,true) then return true end
        s.follow=nil
        Log(bot,'release','entry_complete')
        return true
    end
    return false
end
function L.Ordinary(bot)
    if not L.IsHero(bot) then return false end
    L.Observe(bot)
    if L.Protected(bot) then return L.Think(bot) end
    if not bot:IsAlive() or Actions.Protected(bot) or bot:IsStunned() or bot:IsHexed() then return true end
    local s=State(bot)
    if Now()<s.nextScan then return false end
    s.nextScan=Now()+0.20
    ObserveItems(bot)
    if not s.loaded then
        s.loaded=true
        Log(bot,'loaded','support',string.format('observed_profile=%s evidence=source_entry_loaded',tostring(Profile.GetProfileOrDefault(bot,Profile.SUPPORT))))
    end
    local c=Context(bot)
    if CastE(bot,c) or RescueItems(bot,c) then return true end
    if c.retreat or c.serious then
        if EscapeRequired(bot,c,true) and (JumpEscape(bot,c) or CastQ(bot,c,true)) then return true end
    else s.escapeReject=nil end
    if CastR(bot,c,false) or ControlItems(bot,c) or CastW(bot,c,false) or CastQ(bot,c,false) then return true end
    return false
end
return L
