-- TP只负责路线、发单和本次读条；原模式继续拥有抵达/取消后的战斗与撤退。
local T = {REVISION='TP-POLICY-R1.5'}
local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local Role = require(GetScriptDirectory()..'/THDFuncLib/displacement_role')
local Engagement = require(GetScriptDirectory()..'/THDFuncLib/teleport_engagement')
local Outcome = require(GetScriptDirectory()..'/THDFuncLib/teleport_observation')
local Effects = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_effects')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local J, Actions, Zones
local function Dependencies()
    -- 延迟引用，避免 thd_func / action_intent / 物品入口之间形成加载环。
    J = J or require(GetScriptDirectory()..'/THDFuncLib/thd_func')
    Actions = Actions or require(GetScriptDirectory()..'/THDFuncLib/action_intent')
    Zones = Zones or require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
end
local function Valid(u) return u~=nil and not u:IsNull() and u:IsAlive() end
local function Copy(p) return Vector(p.x,p.y,p.z) end
local function Distance(a,b)
    local x,y=a.x-b.x,a.y-b.y
    return math.sqrt(x*x+y*y)
end
local function HP(u) return u:GetHealth()/math.max(1,u:GetMaxHealth()) end
local function Home() return J.GetTeamFountain() end
local function PointFrom(origin,toward,distance)
    local length=Distance(origin,toward)
    if length<1 then return Copy(origin) end
    return origin+(toward-origin)*(distance/length)
end
local function Log(bot,event,state,reason)
    local plan=state and state.plan
    local point=plan and plan.landing
    local requested=plan and plan.location
    local location=bot:GetLocation()
    local receipt=state and state.receiptLocation
    print(string.format('[BOT][TP] revision=%s event=%s pid=%d purpose=%s owner=%s planned_kind=%s reason=%s time=%.3f x=%.0f y=%.0f role=%s destination_source=%s request_x=%.0f request_y=%.0f channel_time=%.3f channel_source=%s remaining=%.3f remaining_source=%s bot_x=%.0f bot_y=%.0f origin_distance=%.0f receipt_x=%.0f receipt_y=%.0f receipt_motion=%.0f location_trusted=%s detail=%s',
        T.REVISION,event,bot:GetPlayerID(),state and state.purpose or 'none',state and state.owner or 'none',
        state and state.kind or 'none',reason or 'none',DotaTime(),point and point.x or 0,point and point.y or 0,
        plan and plan.role and plan.role.kind or 'recovery',
        state and state.arrivalObserved and 'arrival_position' or state and state.destinationObservedAt and 'incoming_teleport' or 'estimate',
        requested and requested.x or 0,requested and requested.y or 0,
        plan and plan.channelTime or -1,plan and plan.channelTimeSource or 'none',
        state and state.remainingTime or -1,state and state.remainingSource or 'none',location.x,location.y,
        state and state.origin and Distance(location,state.origin) or 0,receipt and receipt.x or 0,receipt and receipt.y or 0,
        state and state.receiptMotion or 0,
        tostring(state and state.locationTrusted==true),state and state.detail or 'none'))
end

local function ReceiptDiagnostic(bot,state,rows,reason)
    local parts,count,prefix= {},0,0
    for _ in ipairs(rows) do prefix=prefix+1 end
    for key,row in pairs(rows) do
        count=count+1
        if #parts<16 then
            if type(row)=='table' then
                local point=row.location
                parts[#parts+1]=string.format('%s:%s:%s:%s:%.0f:%.0f',tostring(key),tostring(row.playerid),
                    type(row.playerid),tostring(row.time_remaining),point and point.x or 0,point and point.y or 0)
            else parts[#parts+1]=tostring(key)..':'..type(row) end
        end
    end
    table.sort(parts)
    print(string.format('[BOT][TPReceipt] revision=%s pid=%d team=%d time=%.3f reason=%s total=%d ipairs_prefix=%d matched_key=%s snapshot_age=%.3f rows=%s',
        T.REVISION,bot:GetPlayerID(),bot:GetTeam(),DotaTime(),reason,count,prefix,tostring(state.receiptKey or 'none'),
        DotaTime()-(state.incomingAt or DotaTime()),#parts>0 and table.concat(parts,'|') or 'empty'))
end

local function LogPlan(bot,plan)
    local role,runner=plan.role,plan.runner
    if not role then return end
    local rejects={}
    for reason,count in pairs(plan.rejects or {}) do rejects[#rejects+1]=reason..':'..count end
    table.sort(rejects)
    print(string.format('[BOT][TPPlan] revision=%s pid=%d time=%.3f purpose=%s role=%s profile=%s focus_pid=%d focus_source=%s focus_x=%.0f focus_y=%.0f action=%s key_ability=%s action_range=%.0f action_band=%d approach_time=%.3f score=%.3f spacing=%.3f candidates=%d selected_x=%.0f selected_y=%.0f runner_x=%.0f runner_y=%.0f runner_band=%d runner_score=%.3f rejects=%s',
        T.REVISION,bot:GetPlayerID(),DotaTime(),plan.purpose,role.kind,role.profile,plan.focusPlayerID or -1,
        plan.focusSource,plan.focus.x,plan.focus.y,plan.action,role.keyAbility,plan.actionRange,plan.actionBand,
        plan.approachTime,plan.score,plan.spacing,plan.candidateCount,plan.landing.x,plan.landing.y,
        runner and runner.landing.x or 0,runner and runner.landing.y or 0,runner and runner.actionBand or -1,
        runner and runner.score or -1,#rejects>0 and table.concat(rejects,',') or 'none'))
    if plan.engagement then
        print(string.format('[BOT][TPEngagement] revision=%s pid=%d time=%.3f purpose=%s total=%.3f post_landing=%.3f walk_total=%.3f budget=%.3f deadline=%.3f motion=%s engaged=%s action_delay=%.3f delay_source=%s',
            T.REVISION,bot:GetPlayerID(),DotaTime(),plan.purpose,plan.engageTime,plan.postLandingTime,
            plan.walkEngageTime,Engagement.Budget(plan.purpose,plan.engagement) or -1,plan.context.engageDeadline or -1,
            plan.engagement.motion,tostring(plan.engagement.engaged),plan.engagement.actionDelay,plan.engagement.delaySource))
    end
end

local function LogLatePlan(bot,purpose,reason,rejects)
    if bot~=GetBot() then return end
    local now,old=DotaTime(),bot.THD_TPLatePlanLog
    if old and old.reason==reason and old.purpose==purpose and now>=old.at and now-old.at<2 then return end
    bot.THD_TPLatePlanLog={at=now,reason=reason,purpose=purpose}
    print(string.format('[BOT][TPReject] revision=%s pid=%d time=%.3f purpose=%s reason=%s too_late=%d deadline=%d no_gain=%d',
        T.REVISION,bot:GetPlayerID(),now,purpose,reason,rejects.engagement_too_late or 0,
        rejects.mission_window_expired or 0,rejects.no_engagement_time_saving or 0))
end

function T.ChannelTime(item)
    local duration=item:GetChannelTime()
    if duration>0 then return duration,'ability_getter' end
    -- 7.38的TP在发单前可返回非正值；仅此物品回退到npc_abilities_override.txt的3秒基础配置。
    if item:GetName()=='item_tpscroll' then return 3.0,'tp_base_estimate' end
    return duration,'ability_getter'
end

function T.Item(bot)
    for _,slot in ipairs({5,4,3,2,1,0,15,16}) do
        local item=bot:GetItemInSlot(slot)
        if item and not item:IsNull() and item:GetName()=='item_tpscroll' then return item end
    end
end

function T.HasCreepTravel(bot)
    -- 隙间是被动增强，只认主栏持有；不把配方、背包或后续合成物当作飞鞋。
    local slot=bot:FindItemSlot('item_gap_creator')
    return slot>=0 and slot<=5
end

function T.Context(bot,purpose,lane)
    Dependencies()
    local context={purpose=purpose,owner='generic',lane=lane}
    if purpose=='defend' and lane then
        local states=bot.THD_BuildingDefense
        local state=states and states[lane]
        local objective=state and state.objective
        if objective and Valid(objective.building) then context.objective=objective.building end
        if state and Valid(state.target) then context.target=state.target end
    end
    return context
end

local function World(bot,fresh)
    local now=DotaTime()
    local cache=bot.THD_TPWorld
    if not fresh and cache and cache.team==bot:GetTeam() and now>=cache.at and now-cache.at<0.3 then return cache end
    local w={at=now,team=bot:GetTeam(),enemies={},allies={},allyIDs={},towers={},recent={},zones=Zones.Get(bot)}
    local seen={}
    for _,enemy in ipairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
        if Valid(enemy) and enemy:CanBeSeen() then
            -- 不对敌人查询IsIllusion；未知目标保留为威胁。
            local id=enemy:GetPlayerID()
            if id>=0 then seen[id]=true end
            w.enemies[#w.enemies+1]={unit=enemy,playerID=id,location=Copy(enemy:GetLocation()),
                range=math.max(150,enemy:GetAttackRange()),speed=enemy:GetCurrentMovementSpeed()}
        end
    end
    for _,id in ipairs(GetTeamPlayers(GetOpposingTeam())) do
        if not seen[id] and IsHeroAlive(id) then
            local last=(GetHeroLastSeenInfo(id) or {})[1]
            if last and last.location and last.time_since_seen>=0 and last.time_since_seen<=3 then
                w.recent[#w.recent+1]={location=Copy(last.location),age=last.time_since_seen}
            end
        end
    end
    for _,ally in ipairs(UnitScan.Units(UNIT_LIST_ALLIED_HEROES)) do
        if Valid(ally) and not ally:IsIllusion() then
            w.allyIDs[ally:GetPlayerID()]=true
            if ally~=bot and HP(ally)>=0.35 and (not ally:IsBot() or ally:GetActiveMode()~=BOT_MODE_RETREAT) then
                w.allies[#w.allies+1]=ally
            end
        end
    end
    for index=0,10 do
        local tower=GetTower(GetOpposingTeam(),index)
        if Valid(tower) and tower:CanBeSeen() then w.towers[#w.towers+1]=tower end
    end
    bot.THD_TPWorld=w
    return w
end

local function Future(unit,seconds)
    -- 长读条期间只使用有稳定方向的有限预测；读条复查仍用目标的实时位置。
    if unit:GetMovementDirectionStability()>=0.65 then return unit:GetExtrapolatedLocation(math.min(2,seconds)) end
    return unit:GetLocation()
end

local function ZoneDanger(point,world,eta,hull)
    local arrival=DotaTime()+eta
    for _,zone in ipairs(world.zones) do
        local profile=Effects.Get(zone.abilityId)
        if profile and zone.expiresAt>arrival and Distance(point,zone.center)<zone.radius+hull then
            if profile.kind~='delayed_burst'
                or (zone.impactAt and zone.impactAt>=arrival-0.2 and zone.impactAt<=arrival+1.0) then return true end
        end
    end
    return false
end

local function Safety(bot,point,role,world,eta)
    if not IsLocationPassable(point) then return nil,'unpassable' end
    if ZoneDanger(point,world,eta,bot:GetBoundingRadius()) then return nil,'arrival_skill_zone' end
    local support,close,risk,nearest=0,0,0,math.huge
    for _,ally in ipairs(world.allies) do
        if Valid(ally) and Distance(point,Future(ally,math.min(eta,1)))<=1000 then support=support+1 end
    end
    for _,enemy in ipairs(world.enemies) do
        local distance=Distance(point,enemy.location)
        nearest=math.min(nearest,distance)
        -- 不是断言敌人会沿直线走到此处，而是给到达窗口留出可接近范围。
        local reach=enemy.range+100+math.min(350,enemy.speed*math.min(eta,1.0)*0.5)
        if distance<reach then
            close=close+1;risk=risk+1
            if role.kind=='backline' or role.profile=='support' and not role.entry then
                local screened=false
                for _,ally in ipairs(world.allies) do
                    if Valid(ally) and GetUnitToLocationDistance(ally,point)<900
                        and GetUnitToLocationDistance(ally,enemy.location)+150<distance then screened=true;break end
                end
                if not screened then return nil,'no_frontline_cover' end
            end
        elseif distance<reach+400 then risk=risk+0.35 end
    end
    for _,last in ipairs(world.recent) do
        if Distance(point,last.location)<650+math.min(650,550*(last.age+eta)*0.35) then risk=risk+0.8 end
    end
    for _,tower in ipairs(world.towers) do
        if Valid(tower) and GetUnitToLocationDistance(tower,point)<=tower:GetAttackRange()+120 then
            return nil,'enemy_tower_landing'
        end
    end
    local backline=role.kind=='backline' or role.profile=='support' and not role.entry
    if backline and (nearest<350 or close>=2 or close>support) then return nil,'backline_exposed' end
    if close>support+1 or risk>support+(backline and 0.8 or 1.6) then return nil,'outnumbered_landing' end
    if HP(bot)<0.45 and risk>0.5 then return nil,'low_health_landing' end
    -- 有威胁时必须有可走的后侧出口；不把塔中心或悬崖视作安全后排。
    if risk>0 then
        local exit=PointFrom(point,Home(bot),450)
        if not IsLocationPassable(exit) or ZoneDanger(exit,world,eta+0.5,bot:GetBoundingRadius()) then
            return nil,'no_landing_exit'
        end
        for _,enemy in ipairs(world.enemies) do
            if Distance(exit,enemy.location)+100<Distance(point,enemy.location)
                and Distance(exit,enemy.location)<enemy.range+150 then return nil,'exit_toward_enemy' end
        end
    end
    return {risk=risk,support=support,nearest=nearest,close=close}
end

local function CreepLegal(bot,unit)
    return Valid(unit) and unit:GetTeam()==bot:GetTeam() and unit:CanBeSeen()
        and unit:IsCreep() and not unit:IsHero() and not unit:IsBuilding()
        and not unit:IsIllusion() and not unit:IsInvulnerable() and unit:GetMaxHealth()>=200
end

local function AnchorSurvives(bot,unit,world,eta,creep)
    if not Valid(unit) or unit:GetTeam()~=bot:GetTeam() then return false end
    if creep and (not CreepLegal(bot,unit) or HP(unit)<0.55) then return false end
    if not creep and unit:IsInvulnerable() then return true end
    if not world.attackers then
        -- 只在确有传送锚点时建立一次按目标分组的受击表，不为每个落点重扫小兵。
        world.attackers={}
        local function Add(attacker)
            if not Valid(attacker) or not attacker:CanBeSeen() then return end
            local target=attacker:GetAttackTarget()
            if Valid(target) and target:GetTeam()==bot:GetTeam()
                and GetUnitToUnitDistance(attacker,target)<=attacker:GetAttackRange()+250 then
                local rows=world.attackers[target] or {};world.attackers[target]=rows
                rows[#rows+1]={damage=attacker:GetAttackDamage(),period=math.max(0.3,attacker:GetSecondsPerAttack())}
            end
        end
        for _,enemy in ipairs(world.enemies) do Add(enemy.unit) end
        for _,tower in ipairs(world.towers) do Add(tower) end
        for _,enemy in ipairs(UnitScan.Units(UNIT_LIST_ENEMY_CREEPS)) do Add(enemy) end
    end
    local damage=0
    for _,attacker in ipairs(world.attackers[unit] or {}) do
        damage=damage+unit:GetActualIncomingDamage(attacker.damage,DAMAGE_TYPE_PHYSICAL)*(1+eta/attacker.period)
    end
    local reserve=math.max(creep and 120 or 80,unit:GetMaxHealth()*(creep and 0.25 or 0.08))
    return unit:GetHealth()>damage+reserve
end

local function Rejected(bot,kind,anchor,point)
    local rejected=bot.THD_TPRejected
    if not rejected or DotaTime()>=rejected.untilAt then return false end
    return rejected.kind==kind and (anchor and rejected.anchor==anchor or Distance(point,rejected.point)<700)
end

local function Structures(bot)
    local result,seen={},{}
    local function Add(unit)
        if Valid(unit) and unit:GetTeam()==bot:GetTeam() and not seen[unit] then
            seen[unit]=true;result[#result+1]=unit
        end
    end
    for index=0,10 do Add(GetTower(bot:GetTeam(),index)) end
    for index=0,5 do Add(GetBarracks(bot:GetTeam(),index)) end
    Add(GetAncient(bot:GetTeam()))
    for _,outpost in pairs(J.Site.GetAllWatchTower()) do Add(outpost) end
    return result
end

local function Focus(bot,goal,context,world,eta)
    local function Relevant(unit)
        return Valid(unit) and unit:CanBeSeen() and unit:GetTeam()~=bot:GetTeam() and unit:IsHero()
            and GetUnitToLocationDistance(unit,goal)<1800
    end
    -- 复用任务已选目标；不在TP模块设目标或接管落地后的施法。
    local target,source=context.target,'mission_target'
    if not Relevant(target) then target=bot:GetAttackTarget();source='attack_target' end
    if not Relevant(target) then target=bot:GetTarget();source='assigned_target' end
    if not Relevant(target) then
        target=nil
        local best
        for _,enemy in ipairs(world.enemies) do
            local distance=Distance(enemy.location,goal)
            -- 感知缓存保存的位置仍可评分，但单位句柄可能已失效；读取动作/预测前重新确认。
            if distance<1800 and Relevant(enemy.unit) then
                local attacking=context.objective and enemy.unit:GetAttackTarget()==context.objective
                local score=distance-(attacking and 1800 or 0)
                if not best or score<best then
                    best=score;target=enemy.unit;source=attacking and 'objective_attacker' or 'near_objective'
                end
            end
        end
    end
    if Relevant(target) then return Future(target,math.min(eta,1)),target:GetPlayerID(),source,true,target end
    return Copy(goal),-1,'mission_location',false
end

local function ActionFit(bot,point,focus,role,speed,combat,snapshot,eta)
    if not combat then return 0,0,0,0,'travel' end
    local distance=Distance(point,focus)
    local backline=role.kind=='backline' or role.profile=='support' and not role.entry
    local range,preferred,action
    if role.entry then
        range=math.max(100,role.reach-25);preferred=range*0.8;action='ready_close_skill'
    elseif backline then
        range=math.max(350,role.reach);preferred=math.max(350,role.preferred);action='backline_range'
    else
        range=math.max(100,bot:GetAttackRange()-25);preferred=range;action='melee_attack'
    end
    local approach=math.max(0,distance-range)/speed
    if backline then approach=approach+math.max(0,350-distance)/speed end
    local estimate=snapshot and Engagement.Estimate(snapshot,point,eta,range,speed,backline)
    if estimate then approach=estimate.approach;distance=Distance(point,estimate.focus) end
    -- 同一安全门槛内，优先可立即/短步执行的落点；没有近点时仍允许安全的步行接战。
    local immediate=role.entry and 0.35 or 0.75
    local band=approach<=immediate and 0 or approach<=2 and 1 or 2
    return band,approach,range,math.abs(distance-preferred)/1000,action,estimate
end

local function AlliedTeleports(bot,world,eta)
    local result={}
    -- 只复用可见TP回执，不增加全图单位扫描或跨Bot预约状态。
    for _,row in pairs(GetIncomingTeleports()) do
        if row.playerid~=bot:GetPlayerID() and world.allyIDs[row.playerid] and row.location
            and row.time_remaining>=0 and row.time_remaining<=eta+1 then result[#result+1]=row.location end
    end
    return result
end

local function Spacing(point,incoming)
    local cost=0
    for _,other in ipairs(incoming) do cost=cost+math.max(0,1-Distance(point,other)/350)*0.25 end
    return math.min(0.25,cost) -- 仅打破收益相近的同档落点，不为分散而牺牲动作可达性。
end

function T.Plan(bot,item,goal,context)
    Dependencies()
    context=context or {}
    if not Valid(bot) or not item or item:IsNull() or not goal then return nil,'invalid_request' end
    if bot.THD_TP or DotaTime()<(bot.THD_TPYieldUntil or -90) then return nil,'tp_owned' end
    local purpose=context.purpose or 'support'
    if Valid(context.objective) then goal=context.objective:GetLocation() end
    local duration,durationSource=T.ChannelTime(item)
    if duration<=0 then return nil,'no_channel_time' end
    local eta=duration+math.max(0,item:GetCastPoint())+0.4
    local base={purpose=purpose,owner=context.owner or 'generic',goal=Copy(goal),context=context,
        channelTime=duration,channelTimeSource=durationSource,eta=eta,item=item,team=bot:GetTeam(),at=DotaTime()}
    if purpose=='home' or purpose=='unstuck' then
        base.kind='fountain';base.location=Copy(Home(bot));base.landing=Copy(base.location)
        if Rejected(bot,base.kind,nil,base.location) then return nil,'recent_cancel' end
        base.landingDistance=0;base.travelTime=eta
        return base
    end
    local role=Role.Describe(bot,item:GetManaCost())
    -- 先手必须有技能且资源足够；没有就退回普通接战距离，不凭近战身份冒险。
    if role.entry and HP(bot)<0.55 then role.entry=false;role.kind='melee' end
    local world=World(bot,context.fresh)
    local focus,focusPlayerID,focusSource,combat,focusTarget=Focus(bot,goal,context,world,eta)
    base.focus,base.focusPlayerID,base.focusSource=focus,focusPlayerID,focusSource
    base.focusTarget=focusTarget
    local engagement=combat and Engagement.Snapshot(bot,focusTarget,role,world.allies)
    base.engagement=engagement
    base.combatIDs={}
    for _,enemy in ipairs(world.enemies) do
        local distance=Distance(enemy.location,goal)
        if distance<1800 and enemy.playerID>=0 then base.combatIDs[enemy.playerID]=true end
    end
    local speed=math.max(100,bot:GetCurrentMovementSpeed())
    local walkTime=GetUnitToLocationDistance(bot,goal)/speed
    local incoming=AlliedTeleports(bot,world,eta)
    local best,runner
    local rejects,count={},0
    local function Reject(reason) rejects[reason]=(rejects[reason] or 0)+1 end
    local function Better(a,b)
        return not b or a.actionBand<b.actionBand or a.actionBand==b.actionBand and a.score<b.score
    end
    local function Candidate(kind,anchor,point)
        count=count+1
        if Rejected(bot,kind,anchor,point) then Reject('recent_cancel');return end
        local landingDistance=Distance(point,goal)
        if landingDistance>(context.maxLandingDistance or 3000) then Reject('too_far_from_mission');return end
        if GetUnitToLocationDistance(bot,point)<(context.minDistance or 1600) then Reject('too_near_origin');return end
        local travel=eta+landingDistance/speed
        if not engagement and travel+(context.minTimeSaving or 1.5)>=walkTime then Reject('no_time_saving');return end
        local safe,unsafe=Safety(bot,point,role,world,eta)
        if not safe then Reject(unsafe);return end
        if role.entry and safe.support==0 and safe.nearest<700 then Reject('entry_without_support');return end
        local band,approach,range,fit,action,estimate=ActionFit(bot,point,focus,role,speed,combat,engagement,eta)
        local walking
        if estimate then
            local late=Engagement.Reject(purpose,engagement,estimate,context.engageDeadline,DotaTime())
            if late then Reject(late);return end
            -- TP和步行都比较到同一有效动作范围的时间，不拿落点到中心的距离与攻击距离混比。
            local backline=role.kind=='backline' or role.profile=='support' and not role.entry
            walking=Engagement.Estimate(engagement,bot:GetLocation(),0,range,speed,backline)
            if estimate.total+(context.minTimeSaving or 1.5)>=walking.total then Reject('no_engagement_time_saving');return end
        end
        local spacing=Spacing(point,incoming)
        local score=(estimate and estimate.total or combat and eta+approach or travel)+safe.risk*3+fit+spacing
        if kind=='creep' then score=score+0.4 end -- 同收益优先稳定建筑。
        -- anchor只是路线评估对象；地面请求由原生解析，不能当作已确认的传送目标。
        local candidate={kind=kind,anchor=anchor,location=Copy(point),landing=Copy(point),landingDistance=landingDistance,
            travelTime=travel,risk=safe.risk,role=role,actionBand=band,approachTime=approach,actionRange=range,
            action=action,score=score,spacing=spacing,engageTime=estimate and estimate.total,
            postLandingTime=estimate and estimate.postLanding,walkEngageTime=walking and walking.total}
        if Better(candidate,best) then runner=best;best=candidate
        elseif Better(candidate,runner) then runner=candidate end
    end
    local maximum=item:GetSpecialValueInt('maximum_distance')
    local radius=maximum>100 and math.min(530,maximum-40) or 500
    local structures=Structures(bot)
    table.sort(structures,function(a,b) return GetUnitToLocationDistance(a,goal)<GetUnitToLocationDistance(b,goal) end)
    -- 最多六个建筑、每处八点；其余模式复用0.3秒感知，不增加永久全图扫描器。
    for index=1,math.min(6,#structures) do
        local building=structures[index]
        local origin=building:GetLocation()
        if Distance(origin,goal)<(context.maxLandingDistance or 3000)+radius
            and AnchorSurvives(bot,building,world,eta,false) then
            local direction=PointFrom(origin,focus,1)-origin
            if Distance(origin,focus)<1 then direction=PointFrom(origin,Home(bot),1)-origin end
            for _,angle in ipairs({0,math.pi,math.pi/2,-math.pi/2,math.pi/4,-math.pi/4,3*math.pi/4,-3*math.pi/4}) do
                local x=direction.x*math.cos(angle)-direction.y*math.sin(angle)
                local y=direction.x*math.sin(angle)+direction.y*math.cos(angle)
                Candidate('building',building,origin+Vector(x*radius,y*radius,0))
            end
        end
    end
    if T.HasCreepTravel(bot) then
        local shortlist={}
        if not world.creeps then world.creeps=UnitScan.Units(UNIT_LIST_ALLIED_CREEPS) end
        for _,unit in ipairs(world.creeps) do
            if CreepLegal(bot,unit) then
                local distance=GetUnitToLocationDistance(unit,goal)
                if distance<(context.maxLandingDistance or 3000) then
                    shortlist[#shortlist+1]={unit=unit,distance=distance}
                end
            end
        end
        table.sort(shortlist,function(a,b) return a.distance<b.distance end)
        for index=1,math.min(6,#shortlist) do
            local unit=shortlist[index].unit
            if AnchorSurvives(bot,unit,world,eta,true) then Candidate('creep',unit,Future(unit,eta)) end
        end
    end
    if not best then
        local reason=rejects.mission_window_expired and 'mission_window_expired'
            or rejects.engagement_too_late and 'no_timely_landing'
            or rejects.no_engagement_time_saving and 'no_engagement_time_saving' or 'no_safe_landing'
        if reason~='no_safe_landing' then LogLatePlan(bot,purpose,reason,rejects) end
        return nil,reason
    end
    best.runner,best.rejects,best.candidateCount=runner,rejects,count
    for key,value in pairs(base) do best[key]=value end
    return best
end

function T.Issue(bot,item,plan)
    Dependencies()
    if bot~=GetBot() or not Valid(bot) or not plan or plan.team~=bot:GetTeam() then return nil,'owner_changed' end
    -- 阵法内只请求退阵，不提交会被600边界拉回的TP；下一轮由原调用者重算路线。
    if bot:GetUnitName()=='npc_dota_hero_zuus' and bot:HasModifier('modifier_thdots_yasaka04_buff') then
        bot.THD_YasakaExitRequest={at=DotaTime(),reason='tp'}
        return nil,'yasaka_arena_exit_required'
    end
    if bot.THD_TP or Actions.Protected(bot) or bot:NumQueuedActions()>0 or bot:IsRooted()
        or bot:IsMuted() or bot:IsStunned() or bot:IsHexed() or not J.CanCastAbility(item) then return nil,'action_protected' end
    if item~=plan.item or DotaTime()-plan.at>0.75 then return nil,'plan_expired' end
    local world=plan.kind~='fountain' and World(bot,true) or nil
    if plan.kind=='creep' then
        if not T.HasCreepTravel(bot) or not AnchorSurvives(bot,plan.anchor,world,plan.eta,true) then return nil,'creep_unavailable' end
        plan.landing=Copy(Future(plan.anchor,plan.eta))
        -- 点击小兵当前所在处，预测位置只用于估计抵达收益，不用于寻找另一只原生目标。
        plan.location=Copy(plan.anchor:GetLocation())
    elseif plan.kind=='building' and not AnchorSurvives(bot,plan.anchor,world,plan.eta,false) then
        return nil,'building_unavailable'
    end
    if world and not Safety(bot,plan.landing,plan.role,world,plan.eta) then return nil,'landing_changed' end
    -- 小兵在发单前会重新预测，任务窗口也可能缩短；只复核当前可见目标，不把旧快照当实况。
    local engagement=world and plan.role and Engagement.Snapshot(bot,plan.focusTarget,plan.role,world.allies)
    if engagement then
        local speed=math.max(100,bot:GetCurrentMovementSpeed())
        local band,approach,range,_,action,estimate=ActionFit(bot,plan.landing,plan.focus,plan.role,
            speed,true,engagement,plan.eta)
        local reason=Engagement.Reject(plan.purpose,engagement,estimate,plan.context.engageDeadline,DotaTime())
        if reason then return nil,reason end
        local backline=plan.role.kind=='backline' or plan.role.profile=='support' and not plan.role.entry
        local walking=Engagement.Estimate(engagement,bot:GetLocation(),0,range,speed,backline)
        if estimate.total+(plan.context.minTimeSaving or 1.5)>=walking.total then return nil,'no_engagement_time_saving' end
        plan.engagement,plan.approachTime,plan.actionRange=engagement,approach,range
        plan.actionBand,plan.action,plan.walkEngageTime=band,action,walking.total
        plan.engageTime,plan.postLandingTime=estimate.total,estimate.postLanding
    end
    local state={plan=plan,item=item,purpose=plan.purpose,owner=plan.owner,kind=plan.kind,origin=Copy(bot:GetLocation()),
        revision=T.REVISION,issuedAt=DotaTime(),lastHealth=bot:GetHealth(),lastHealthAt=DotaTime(),nextCheck=-90,status='pending'}
    bot.THD_TP=state -- 先登记，避免同一发单调用链重入时出现第二个TP拥有者。
    -- 普通TP和隙间增强TP统一使用地面请求，让原生选择合法建筑/小兵。
    bot:Action_UseAbilityOnLocation(item,plan.location)
    Actions.Protect(bot,item,0.4)
    Actions.NoteIssued(bot,'ability',nil,plan.location)
    if Trace.ENABLED then pcall(Trace.FinalSite,bot,item,'THDFuncLib/teleport.lua:T.Issue',
        'Action_UseAbilityOnLocation',plan.location,nil,plan.purpose) end
    LogPlan(bot,plan)
    Log(bot,'issued',state,plan.kind)
    return state
end

local function Finish(bot,state,status,reason)
    state.status= status;state.reason=reason;state.endedAt=DotaTime()
    if bot.THD_TP==state then bot.THD_TP=nil end
    local protection=bot.THD_ActionProtection
    if protection and protection.ability==state.item then bot.THD_ActionProtection=nil end
    if state.observed and not state.destinationObservedAt then
        ReceiptDiagnostic(bot,state,state.incomingRows or {},'ended_without_receipt')
    end
    Log(bot,status,state,reason)
    if status=='landed' then pcall(Outcome.Start,bot,state) end
end

local function ObserveArrivalMovement(bot,state,now)
    local point=bot:GetLocation()
    local previous=state.lastOwnedLocation or state.origin
    local elapsed=math.max(0.01,now-(state.lastOwnedAt or state.issuedAt))
    local endAt=state.channelEndAt or (state.channelAt or state.issuedAt)+state.plan.channelTime
    -- 仅在预计结束窗口内采信超过普通移动上界的位移；不把计划小兵句柄当作原生目标。
    if now>=endAt-0.4 and Distance(point,state.origin)>=1200
        and Distance(point,previous)>math.max(900,bot:GetCurrentMovementSpeed()*elapsed+250) then
        state.arrivalJumpAt=now
    end
    return state.arrivalJumpAt and now-state.arrivalJumpAt<=0.4,point
end

local function EscapeFromOrigin(bot,state,world,remaining)
    if remaining<0.8 or not bot:WasRecentlyDamagedByAnyHero(1) then return nil end
    if (state.lossRate or 0)<=0 or bot:GetHealth()>state.lossRate*(remaining+0.15) then return nil end
    if bot:IsRooted() or bot:IsStunned() or bot:IsHexed() then return nil end
    local nearest,distance=nil,math.huge
    for _,enemy in ipairs(world.enemies) do
        local d=GetUnitToLocationDistance(bot,enemy.location)
        if d<distance then nearest=enemy;distance=d end
    end
    if not nearest then return nil end
    local origin=bot:GetLocation()
    local step=math.max(150,math.min(450,nearest.range+180-distance))
    local escapeTime=step/math.max(100,bot:GetCurrentMovementSpeed())
    if bot:GetHealth()/state.lossRate<=escapeTime+0.15 then return nil end
    local goal=origin+(origin-nearest.location)*(step/math.max(1,distance))
    if not IsLocationPassable(goal) or not IsLocationPassable((origin+goal)*0.5)
        or ZoneDanger(goal,world,escapeTime,bot:GetBoundingRadius()) then return nil end
    for _,enemy in ipairs(world.enemies) do
        if Distance(goal,enemy.location)<enemy.range+100 then return nil end
    end
    return goal
end

local function SupportFightEnded(plan,world)
    if plan.purpose~='support' or next(plan.combatIDs or {})==nil then return false end
    local visible={}
    for _,enemy in ipairs(world.enemies) do
        if enemy.playerID>=0 then visible[enemy.playerID]=true end
        if Distance(enemy.location,plan.goal)<2200 then return false end
    end
    -- 失去视野不等于团战结束；只有原有敌人已死或明确走远才撤销支援。
    for id in pairs(plan.combatIDs) do if IsHeroAlive(id) and not visible[id] then return false end end
    for _,last in ipairs(world.recent) do if Distance(last.location,plan.goal)<2200 then return false end end
    return true
end

function T.Pump(bot)
    if bot==nil or bot~=GetBot() or bot:IsNull() then return false end
    pcall(Outcome.Pump,bot)
    local state=bot.THD_TP
    local now=DotaTime()
    if not state then return now<(bot.THD_TPYieldUntil or -90) end
    Dependencies()
    if not bot:IsAlive() then Finish(bot,state,'ended','owner_dead');return false end
    local item=state.item
    if not item or item:IsNull() then Finish(bot,state,'ended','item_gone');return false end
    local active=bot:GetCurrentActiveAbility()
    local owned=active==item and (item:IsInAbilityPhase() or item:IsChanneling() or bot:HasModifier('modifier_teleporting'))
    if owned then
        if not state.observed then state.observed=true;state.channelAt=now;Log(bot,'channel',state,'observed') end
        if state.lastOwnedAt~=now then
            local _,point=ObserveArrivalMovement(bot,state,now)
            state.lastOwnedLocation,state.lastOwnedAt=Copy(point),now
        end
    elseif state.observed then
        local jumped=ObserveArrivalMovement(bot,state,now)
        local near=GetUnitToLocationDistance(bot,state.plan.landing)<=700
        local landed=near or jumped
        local status=landed and 'landed' or state.destinationObservedAt and 'interrupted' or 'ended'
        local reason=landed and (near and 'arrival_observed' or 'arrival_displacement')
            or state.destinationObservedAt and 'channel_ended_elsewhere' or 'destination_unobserved'
        if landed then
            -- 落地后交给原任务真实的位置，避免Gank继续使用小兵出发时的回执坐标。
            state.plan.landing=Copy(bot:GetLocation());state.arrivalObserved=true;state.locationTrusted=true
        end
        Finish(bot,state,status,reason)
        return false
    elseif active and active~=item and (active:IsInAbilityPhase() or active:IsChanneling()) then
        Finish(bot,state,'ended','superseded_by_other_cast');return false
    elseif now-state.issuedAt>1.2 then
        Finish(bot,state,'failed','cast_not_started')
        bot.THD_TPRejected={kind=state.kind,anchor=state.plan.anchor,point=Copy(state.plan.landing),untilAt=now+5}
        return false
    end
    -- 保护发单到读条建立的窗口；只有确认当前激活物品仍是本次TP，才允许停止。
    if not owned or now<state.nextCheck then return true end
    state.nextCheck=now+0.2
    local healthElapsed=now-state.lastHealthAt
    if healthElapsed>=0.15 then
        state.lossRate=math.max(0,state.lastHealth-bot:GetHealth())/healthElapsed
        state.lastHealth,state.lastHealthAt=bot:GetHealth(),now
    end
    local plan=state.plan
    -- 没有实时回执时沿用最近回执的结束时刻；从未观测到回执才使用本次规划时长。
    -- 估计归零不释放动作保护，仍以当前TP的前摇/引导状态决定生命周期。
    local endAt=state.channelEndAt or (state.channelAt or state.issuedAt)+plan.channelTime
    local remaining=math.max(0,endAt-now)
    state.remainingTime=remaining
    state.remainingSource=state.channelEndAt and 'incoming_extrapolated' or 'plan_estimate'
    local destinationVisible=false
    local incomingRows=GetIncomingTeleports()
    state.incomingRows,state.incomingAt=incomingRows,now
    -- 主参考未约定数组键；pairs保留零键/非连续键，缺失回执时记录真实键和playerid。
    for key,incoming in pairs(incomingRows) do
        if type(incoming)=='table' and incoming.playerid==bot:GetPlayerID() and incoming.location and incoming.time_remaining>=0 then
            remaining=incoming.time_remaining
            state.channelEndAt=now+remaining
            state.remainingTime=remaining
            state.remainingSource='incoming_teleport'
            destinationVisible=true
            local first=state.destinationObservedAt==nil
            local shifted=not first and Distance(incoming.location,plan.landing)>300
            local previouslyTrusted=state.locationTrusted
            state.receiptKey=key
            state.firstReceiptLocation=state.firstReceiptLocation or Copy(incoming.location)
            state.receiptMotion=math.max(state.receiptMotion or 0,Distance(incoming.location,state.firstReceiptLocation))
            if state.receiptLocation and Distance(incoming.location,state.receiptLocation)>=8 then state.receiptChangedAt=now end
            state.receiptLocation=Copy(incoming.location)
            -- 实机小兵回执可停在起始坐标；未观察到随动时不据此取消，原地致命风险/任务失效仍可处理。
            state.locationTrusted=plan.kind~='creep' or state.receiptMotion>=64 and now-(state.receiptChangedAt or -90)<=0.4
            plan.landing=Copy(incoming.location)
            state.destinationObservedAt=now
            -- API只给落点和剩余时间，不返回目标单位；不从相邻小兵反推目标身份。
            if first or shifted or state.locationTrusted and not previouslyTrusted then
                Log(bot,'destination',state,first and 'first_observed' or shifted and 'resolved_point_changed' or 'tracking_observed')
            end
            if first and not state.locationTrusted then Log(bot,'destination_uncertain',state,'creep_receipt_not_tracking') end
            if first and bot:GetPlayerID()==10 then ReceiptDiagnostic(bot,state,incomingRows,'self_found') end
            break
        end
    end
    if not state.destinationObservedAt and now-(state.channelAt or state.issuedAt)>=0.6 and not state.missingReceiptLogged then
        state.missingReceiptLogged=true;ReceiptDiagnostic(bot,state,incomingRows,'missing_after_start')
    end
    local world=World(bot,true)
    local reason,escape
    if plan.team~=bot:GetTeam() then reason='team_changed'
    elseif plan.context.objective and not Valid(plan.context.objective) then reason='objective_lost'
    elseif plan.purpose=='gank' and plan.context.targetPlayerID and not IsHeroAlive(plan.context.targetPlayerID) then reason='gank_target_gone'
    elseif SupportFightEnded(plan,world) then reason='support_fight_ended'
    end
    -- 取消依据本次可见的实际落点；计划中的建筑/小兵死亡不证明原生TP目标失效。
    -- 缺少当前落点回执时仍保护读条，只处理已独立确认的任务失效或原地致命压力。
    state.detail=nil
    if not reason and destinationVisible and state.locationTrusted then
        if plan.role then
            local safe,unsafe=Safety(bot,plan.landing,plan.role,world,remaining)
            if not safe then reason='landing_became_unsafe';state.detail=unsafe end
        end
        local target=plan.context.target
        if not reason and remaining>0.75 and plan.purpose=='gank' and target and not target:IsNull() and target:CanBeSeen() and target:IsAlive()
            and GetUnitToLocationDistance(target,plan.landing)>(plan.context.maxLandingDistance or 2600)+500 then
            reason='gank_target_left'
        end
        if not reason and plan.role and (plan.purpose=='gank' or plan.purpose=='support') then
            local role=Role.Describe(bot,0) -- TP蓝耗已支付，只读当前还能执行的接战动作。
            local snapshot=Engagement.Snapshot(bot,plan.focusTarget,role,world.allies)
            if snapshot then
                local _,_,_,_,_,estimate=ActionFit(bot,plan.landing,plan.focus,role,
                    math.max(100,bot:GetCurrentMovementSpeed()),true,snapshot,remaining)
                local late=Engagement.Reject(plan.purpose,snapshot,estimate,plan.context.engageDeadline,now,remaining)
                if late then reason='engagement_lost';state.detail=late end
            end
        end
    end
    if not reason then
        escape=EscapeFromOrigin(bot,state,world,remaining)
        if escape then reason='origin_lethal_with_exit' end
    end
    if not reason then state.badSince=nil;state.badReason=nil;return true end
    -- 目的地短时波动不立即停；确证目标消失/出发处致命威胁可立即处理。
    if reason=='landing_became_unsafe' or reason=='gank_target_left' or reason=='support_fight_ended' or reason=='engagement_lost' then
        if state.badReason~=reason then state.badReason=reason;state.badSince=now;return true end
        if now-state.badSince<0.35 then return true end
    end
    if bot:GetCurrentActiveAbility()~=item then return true end
    bot:Action_ClearActions(true)
    Actions.Forget(bot)
    Finish(bot,state,'cancelled',reason)
    bot.THD_TPYieldUntil=now+0.15
    bot.THD_TPRejected={kind=plan.kind,anchor=plan.anchor,point=Copy(plan.landing),untilAt=now+8}
    if escape then
        bot:Action_MoveToLocation(escape)
        Actions.NoteIssued(bot,'move',nil,escape)
    end
    return true
end

return T
