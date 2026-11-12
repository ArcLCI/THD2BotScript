-- 输出莉莉白R2.3：放阵后短退与承伤自保；施法仍由原英雄入口决策。
local Profile = require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Consumables = require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local G = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Towers = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Zones = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local P = {}

local function Enabled(bot)
    return bot and bot:GetUnitName()=='npc_dota_hero_leshrac' and not bot:IsIllusion()
        and Profile.GetProfile(bot)=='damage'
end

local function State(bot)
    bot.THD_LilyPosition=bot.THD_LilyPosition or {fields={},nextAt=-90,retryAt=-90}
    return bot.THD_LilyPosition
end

local function Visible(u)
    return u and not u:IsNull() and u:CanBeSeen() and u:IsAlive()
end

local function Release(s,now,retry)
    s.plan,s.location=nil,nil
    s.retryAt=now+(retry or 0)
end

function P.Protected(bot)
    if not Enabled(bot) or not bot:IsAlive() then return false end
    -- 只为已经发单的启动/前摇/引导与消耗品确认守护，不把法阵持续期当作动作锁。
    if Actions.Protected(bot,nil,true) or Consumables.IsCastConfirmationPending(bot) then return true end
    for _,name in ipairs({'ability_thdots_lily01','ability_thdots_lily02','ability_thdots_lily03',
        'ability_thdots_lily04','ability_thdots_lily05'}) do
        local a=bot:GetAbilityByName(name)
        if a and (a:IsInAbilityPhase() or a:IsChanneling()) then return true end
    end
    return false
end

function P.OnSubmitted(c,a,point)
    if not c.damage or not c.black or not point or (a~=c.e and a~=c.r) then return end
    local s=State(c.bot)
    -- 这里只登记请求；观察到冷却且前摇结束后才启用本地站位上下文。
    s.pending={ability=a,point=point,at=DotaTime(),duration=a:GetSpecialValueFloat('duration'),radius=a:GetAOERadius()}
end

local function ObserveFields(s,now)
    local p=s.pending
    if p then
        if now-p.at>1.2 or now<p.at then
            s.pending=nil
        elseif not p.ability:IsInAbilityPhase() and not p.ability:IsCooldownReady() then
            s.fields[p.ability:GetName()]={point=p.point,radius=p.radius,expires=p.at+p.duration}
            s.pending=nil
        end
    end
    for name,f in pairs(s.fields) do if now>=f.expires then s.fields[name]=nil end end
end

local function Snapshot(bot,s,now)
    local c={origin=bot:GetLocation(),enemies={},heroZones={},nearest=math.huge,towerDepth=0,locks=0}
    local maximum=math.max(1,bot:GetMaxHealth())
    c.hp=bot:GetHealth()/maximum
    -- 短窗净掉血只作压力信号，不冒充敌方DPS；黑色技能付血也可能贡献这部分下降。
    if not s.healthAt or now-s.healthAt>=0.75 then
        s.falling=s.health and s.health-bot:GetHealth()>maximum*0.06 or false
        s.health,s.healthAt=bot:GetHealth(),now
    end
    c.heroDamage=bot:WasRecentlyDamagedByAnyHero(1.5)
    c.towerDamage=bot:WasRecentlyDamagedByTower(1.5)
    for _,u in ipairs(bot:GetNearbyHeroes(1599,true,BOT_MODE_NONE)) do
        if Visible(u) and u:GetTeam()~=bot:GetTeam() then
            local point=u:GetLocation()
            c.enemies[#c.enemies+1]=point
            c.heroZones[#c.heroZones+1]={center=point,radius=math.min(600,math.max(380,u:GetAttackRange()+100))}
            c.nearest=math.min(c.nearest,G.Distance(c.origin,point))
            for _,f in pairs(s.fields) do
                if G.Distance(c.origin,f.point)<=f.radius+700 and G.Distance(point,f.point)<=f.radius+160 then c.localField=true end
            end
        end
    end
    local obs=Towers.Observe(bot,'lily_position')
    c.available,c.towers=obs.available,obs.towers
    for _,t in ipairs(c.towers) do
        local depth=math.max(0,t.radius+128-G.Distance(c.origin,t.center))
        c.towerDepth=c.towerDepth+depth
        if depth>0 and t.locked then c.locks=c.locks+1 end
    end
    c.towerPressure=c.towerDepth>0 and (c.locks>0 or c.towerDamage)
    if c.towerPressure then s.towerSince=s.towerSince or now else s.towerSince=nil end
    local e,r=bot:GetAbilityByName('ability_thdots_lily03'),bot:GetAbilityByName('ability_thdots_lily04')
    local function Unavailable(a)
        return not a or a:GetLevel()==0 or a:GetCooldownTimeRemaining()>1.5 or bot:IsSilenced()
    end
    c.fieldsDown=Unavailable(e) and Unavailable(r)
    c.towerExit=c.towerPressure and (c.locks>=2 or c.hp<0.78
        or (s.falling and c.fieldsDown and now-s.towerSince>=1))
    c.heroExit=c.heroDamage and c.nearest<1000 and (c.hp<0.50 or (s.falling and c.fieldsDown and c.hp<0.72))
    c.zones=Zones.Get(bot)
    return c
end

local function Nearest(c,point)
    local distance=math.huge
    for _,p in ipairs(c.enemies) do distance=math.min(distance,G.Distance(point,p)) end
    return distance
end

local function TowerDepth(c,point)
    local depth=0
    for _,t in ipairs(c.towers) do depth=depth+math.max(0,t.radius+128-G.Distance(point,t.center)) end
    return depth
end

local function SafeSegment(bot,c,point)
    -- 在现有危险区内允许单调向外的短步，不能穿入另一座塔或另一名敌人的近身圈。
    return c.available and G.ValidateMovementSegment(c.origin,point,c.towers,96,true)
        and G.ValidateMovementSegment(c.origin,point,c.zones,bot:GetBoundingRadius()+32,true)
        and G.ValidateMovementSegment(c.origin,point,c.heroZones,0,true)
        and G.ValidateLocalTerrainSegment(c.origin,point,true)
end

local function PickPoint(bot,c,reason,previous)
    local function Progress(point,minimum)
        if reason=='tower' then return c.towerDepth-TowerDepth(c,point)>=minimum end
        return Nearest(c,point)>=c.nearest+minimum
    end
    if previous and G.Distance(c.origin,previous)>80 and Progress(previous,32) and SafeSegment(bot,c,previous) then return previous end
    local home=J.GetTeamFountain()
    local delta=home-c.origin
    local angle=math.atan2(delta.y,delta.x)
    local best,bestScore=nil,-math.huge
    local lengths={320,480}
    if reason=='field' then
        -- 常规拉开以约600距离重新接战，不把一次近身纠偏延长为离开战场。
        lengths={math.max(120,math.min(480,600-c.nearest)),240}
    end
    -- 固定16个短步候选，每0.25秒至多评估一次；不搜全图英雄，不发寻路任务。
    for i=0,7 do
        local heading=angle+i*math.pi/4
        for _,length in ipairs(lengths) do
            local point=c.origin+Vector(math.cos(heading)*length,math.sin(heading)*length,0)
            if Progress(point,120) and SafeSegment(bot,c,point) then
                local gain=c.nearest<math.huge and math.min(900,Nearest(c,point))-math.min(900,c.nearest) or 0
                local score=gain+2*(c.towerDepth-TowerDepth(c,point))
                    +0.15*(G.Distance(c.origin,home)-G.Distance(point,home))
                if reason=='field' then score=score-math.max(0,Nearest(c,point)-640)*3 end
                if score>bestScore then best,bestScore=point,score end
            end
        end
    end
    return best
end

function P.GetDesire(bot)
    if not Enabled(bot) then return 0 end
    local s,now=State(bot),DotaTime()
    if not bot:IsAlive() or (s.lastAt and now<s.lastAt) then
        bot.THD_LilyPosition=nil
        return 0
    end
    s.lastAt=now
    ObserveFields(s,now)
    if P.Protected(bot) then return 0 end -- 模式入口单独为施法守护取得最高优先级。
    if Actions.Protected(bot) or bot:IsRooted() or bot:IsStunned() or bot:IsHexed()
        or bot:IsNightmared() or bot:IsInvulnerable() then Release(s,now);return 0 end
    if s.plan and now>=s.plan.expires then Release(s,now,0.8);return 0 end
    if now<s.nextAt then return s.plan and s.plan.desire or 0 end
    s.nextAt=now+0.25
    local c=Snapshot(bot,s,now)
    local plan=s.plan
    if plan and plan.progressAt and now-plan.progressAt>=0.9
        and G.Distance(c.origin,plan.progressPoint)<32 then
        Release(s,now,0.8)
        return 0
    end
    if plan and plan.progressAt and G.Distance(c.origin,plan.progressPoint)>=32 then
        plan.progressAt,plan.progressPoint=now,c.origin
    end
    local reason=c.towerExit and 'tower' or c.heroExit and 'pressure'
    if not reason and plan then
        if plan.reason=='tower' and c.towerDepth>0 and (c.towerPressure or c.towerDamage) then reason='tower'
        elseif plan.reason=='pressure' and c.heroDamage and c.nearest<750 then reason='pressure'
        elseif plan.reason=='field' and c.localField and c.nearest<580 then reason='field' end
    end
    if not reason and c.localField and c.nearest<420 then reason='field' end
    -- 普通放阵站位让出严重撤退；已经提交的短退仍有明确期限和实际进展要求。
    if not reason or (reason=='field' and J.IsSeriouslyRetreating(bot)) then Release(s,now);return 0 end
    if not plan and now<s.retryAt then return 0 end
    local point=PickPoint(bot,c,reason,plan and plan.point)
    if not point then Release(s,now,0.5);return 0 end
    plan=plan or {expires=now+3.5}
    plan.reason,plan.point,plan.desire=reason,point,reason=='field' and 0.97 or 0.99
    s.plan,s.location=plan,point
    return plan.desire
end

function P.IsEscaping(bot)
    local s=Enabled(bot) and bot.THD_LilyPosition
    return s and s.plan and s.plan.reason~='field' and DotaTime()<s.plan.expires or false
end

function P.OnEnd(bot)
    if not Enabled(bot) then return end
    local s=State(bot)
    Release(s,DotaTime(),0.35)
    s.nextAt=-90
end

function P.Think(bot)
    if not Enabled(bot) or P.Protected(bot) then return end
    if P.GetDesire(bot)<=0 or Actions.Protected(bot) then return end
    local s,now=State(bot),DotaTime()
    local plan=s.plan
    if not plan then return end
    if not plan.progressAt then
        plan.progressAt,plan.progressPoint=now,bot:GetLocation()
        print(string.format('[LilyPosition] revision=R2.3 pid=%d time=%.3f reason=%s hp=%.3f',
            bot:GetPlayerID(),now,plan.reason,bot:GetHealth()/math.max(1,bot:GetMaxHealth())))
    end
    if now<(s.nextMoveAt or -90) then return end
    s.nextMoveAt=now+0.20
    bot:Action_MoveToLocation(plan.point)
    Actions.NoteIssued(bot,'move',nil,plan.point)
end

return P
