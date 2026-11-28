-- 只读取已有抓人、守塔和建筑目标。集合意向本身不取消一趟邻营。
local root=GetScriptDirectory()..'/THDFuncLib/'
local Actions=require(root..'action_intent')
local Tasks=require(root..'modes/shared/mode_task')
local Buildings=require(root..'modes/shared/building_rules')
local Teleport=require(root..'teleport')
local GankConfig=require(root..'modes/roam/roam_config')
local H={}

local function Arrival(bot,point,reach)
    return 1.2*math.max(0,GetUnitToLocationDistance(bot,point)-reach)/math.max(100,bot:GetCurrentMovementSpeed())
end

function H.CanReachBase(bot)
    local ancient=GetAncient(bot:GetTeam())
    if not ancient or ancient:IsNull() then return false end
    if Arrival(bot,ancient:GetLocation(),1200)<=GankConfig.ENGAGE_TIMEOUT then return true end
    local scroll=Teleport.Item(bot)
    if not scroll or not scroll:IsFullyCastable() or bot:IsRooted() or bot:IsMuted() then return false end
    local channel=Teleport.ChannelTime(scroll)
    return not bot:WasRecentlyDamagedByAnyHero(channel)
end

local function CanJoinGank(bot,task,now)
    if not task or task.provider~='gank' or now>=(task.deadline or -90) then return false end
    local m,t=task.mission,task.target
    if not m or not Actions.ValidTarget(t) or not t:IsHero() then return false end
    local eta=Arrival(bot,t:GetLocation(),bot:GetAttackRange())
    local window=m.kind=='lane_gank' and GankConfig.ENGAGE_TIMEOUT or GankConfig.PICKOFF_ENGAGE_TIMEOUT
    local due=math.min(task.deadline,(m.engageStartTime or now)+window)
    if now+eta>=due then return false end
    if m.phase=='engage' or eta<=1 then return true end
    for _,ally in ipairs(bot:GetNearbyHeroes(1500,false,BOT_MODE_NONE)) do
        if ally~=bot and ally:GetAttackTarget()==t and GetUnitToUnitDistance(ally,t)<=ally:GetAttackRange()+200 then return true end
    end
    return false
end

local function ReachableBuilding(bot,attacker,target,window)
    if not Actions.ValidTarget(target) or not target:IsBuilding() or target:GetTeam()==bot:GetTeam()
        or GetUnitToUnitDistance(attacker,target)>attacker:GetAttackRange()+240
        or not Buildings.CanControlledUnitAttackBuilding(bot,target) then return false end
    local eta=Arrival(bot,target:GetLocation(),bot:GetAttackRange()+120)
    local dps=target:GetActualIncomingDamage(attacker:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL)/math.max(0.2,attacker:GetSecondsPerAttack())
    return eta<=math.min(window,target:GetHealth()/math.max(1,dps))
end

function H.Mission(bot,now,allies)
    local gank=Tasks.Candidate(bot,'roam')
    if gank and now<(gank.validUntil or -90) and CanJoinGank(bot,gank,now) then return 'reachable_gank',gank.target end
    local active=bot.THD_ExecutionOwner=='roam' and Tasks.Active(bot,'roam')
    if CanJoinGank(bot,active,now) then return 'reachable_gank',active.target end
    for _,d in pairs(bot.THD_BuildingDefense or {}) do
        local o=d.objective
        if o and d.planValid and (d.offeredScore or 0)>0 and now-(d.observedAt or -90)<=1
            and d.response and d.response.picks and d.response.picks[bot:GetPlayerID()] and (o.recentLoss or (o.directPressure or 0)>0)
            and Arrival(bot,o.location,o.radius)<math.min(30,o.timeToFall or 30) then
            return 'assigned_defense',o.building
        end
    end
    -- 队友已在攻击可打建筑，按橙赶到时目标是否还在估算参推价值。
    for _,ally in pairs(allies) do
        if Actions.ValidTarget(ally) and not ally:IsIllusion() then
            local t=ally:GetAttackTarget()
            if ally~=bot and Actions.ValidTarget(t) and t:IsHero() and t:GetTeam()~=bot:GetTeam()
                and GetUnitToUnitDistance(ally,t)<=ally:GetAttackRange()+160
                and Arrival(bot,t:GetLocation(),bot:GetAttackRange())<=GankConfig.TACTICS_CHASE_BUDGET then
                return 'local_engagement',t
            end
            if ReachableBuilding(bot,ally,t,12) then return 'reachable_tower_push',t end
        end
    end
    -- 自己带线时也能拆塔：已有兵实际敲建筑，只在能马上接上的距离让位。
    for _,creep in ipairs(bot:GetNearbyLaneCreeps(1500,false)) do
        local t=creep:GetAttackTarget()
        if ReachableBuilding(bot,creep,t,3) then return 'wave_at_tower',t end
    end
end

function H.Desire(bot,task,state)
    if task.reason=='collect_wave' then return task.score end
    local mode=bot:GetActiveMode()
    if mode==BOT_MODE_FARM then
        return math.max(task.score,state.bidWave==state.waveAt and state.bid or 0,state.trip and 0.89 or 0.86)
    end
    if mode==BOT_MODE_ASSEMBLE or mode==BOT_MODE_TEAM_ROAM or mode==BOT_MODE_ROAM or mode==BOT_MODE_LANING
        or mode==BOT_MODE_PUSH_TOWER_TOP or mode==BOT_MODE_PUSH_TOWER_MID or mode==BOT_MODE_PUSH_TOWER_BOT
        or mode==BOT_MODE_DEFEND_TOWER_TOP or mode==BOT_MODE_DEFEND_TOWER_MID or mode==BOT_MODE_DEFEND_TOWER_BOT then
        -- 只给已通过收益和交接复核的动作竞争普通推线/集合。续程略留余量。
        state.bidWave=state.waveAt
        state.bid=math.min(0.97,math.max(state.trip and 0.89 or 0.86,bot:GetActiveModeDesire()+0.025))
        return state.bid
    end
    return task.score
end

return H
