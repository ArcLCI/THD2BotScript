-- 对线方向反转的旁路观察：不发单、不评分、不设置目标，也不向行为模块回传游戏侧信息。
local O={}
local histories=setmetatable({}, {__mode='k'})
local identities=setmetatable({}, {__mode='k'})
local function Valid(u) return u~=nil and not u:IsNull() and u:IsAlive() and u:CanBeSeen() end
local function Token(v) return tostring(v):gsub('%s','_') end
local function ID(u)
    if not u or u:IsNull() then return 'none' end
    if identities[u] then return identities[u] end
    -- 2019未定义实体索引getter；沿用项目GetUnitActionKey的可选探测，失败保留可关联句柄而非编造索引。
    local index
    if u.GetEntityIndex~=nil then
        local ok,value=pcall(function() return u:GetEntityIndex() end)
        if ok then index=value end
    end
    identities[u]=index~=nil and 'ent:'..tostring(index) or Token(u)
    return identities[u]
end
local function XY(p) return string.format('%.1f,%.1f',p.x,p.y) end
local function Unit(bot,u)
    if not Valid(u) then return 'none' end
    return string.format('%s|%s|%s|hp:%.0f|d:%.1f',ID(u),u:GetUnitName(),XY(u:GetLocation()),u:GetHealth(),GetUnitToUnitDistance(bot,u))
end
local function TakeBudget(h,kind,now)
    local key=kind=='reverse' and 'reversals' or 'contexts'
    local b=h[key]
    if not b or now-b.at>=60 then b={at=now,count=0,dropped=b and b.dropped or 0};h[key]=b end
    if b.count>=(kind=='reverse' and 48 or 24) then b.dropped=b.dropped+1;return nil end
    b.count=b.count+1
    local dropped=b.dropped;b.dropped=0
    return dropped
end
local function Pressure(bot,h,now)
    if h.pressure and now<h.nextPressure then return h.pressure end
    h.nextPressure=now+0.5
    local p={at=now,creepAggro=0,creepReach=0,heroAggro=0,heroReach=0,heroRecent=0,towerAggro=0,towerReach=0,
        creeps={},wave={},heroes={},towers={},candidates={},laneTargets={}}
    local enemy=bot:GetNearbyLaneCreeps(1200,true)
    local ally=bot:GetNearbyLaneCreeps(1200,false)
    p.enemyCreeps=#enemy;p.allyCreeps=#ally
    local hit=bot:GetAttackDamage()
    for _,group in ipairs({enemy,ally}) do
        for _,u in ipairs(group) do
            if Valid(u) then
                local hostile=group==enemy
                p.laneTargets[u]=hostile and 'enemy' or 'ally'
                if hostile then
                    local distance=GetUnitToUnitDistance(bot,u)
                    local aggro=u:GetAttackTarget()==bot
                    local reach=distance<=u:GetAttackRange()+u:GetBoundingRadius()+bot:GetBoundingRadius()+32
                    if aggro then p.creepAggro=p.creepAggro+1 end
                    if aggro and reach then p.creepReach=p.creepReach+1 end
                    if aggro and #p.creeps<6 then p.creeps[#p.creeps+1]=Unit(bot,u) end
                    if #p.wave<10 then
                        local target=u:GetAttackTarget()
                        p.wave[#p.wave+1]=string.format('%s|hp:%.0f|d:%.1f|attack:%s',ID(u),u:GetHealth(),distance,Valid(target) and ID(target) or 'unknown')
                    end
                    -- 仅记录当前HP的诊断候选，不调用补刀决策或预设目标；不声称它就是原生选择。
                    local damage=u:GetActualIncomingDamage(hit,DAMAGE_TYPE_PHYSICAL)
                    if u:GetHealth()<=damage*1.3 and #p.candidates<6 then
                        p.candidates[#p.candidates+1]=Unit(bot,u)..string.format('|hit:%.1f',damage)
                    end
                end
            end
        end
    end
    for _,u in ipairs(bot:GetNearbyHeroes(1400,true,BOT_MODE_NONE)) do
        if Valid(u) then
            local distance=GetUnitToUnitDistance(bot,u)
            local aggro=u:GetAttackTarget()==bot
            local reach=distance<=u:GetAttackRange()+u:GetBoundingRadius()+bot:GetBoundingRadius()+32
            local recent=bot:WasRecentlyDamagedByHero(u,2)
            if aggro then p.heroAggro=p.heroAggro+1 end
            if reach then p.heroReach=p.heroReach+1 end
            if recent then p.heroRecent=p.heroRecent+1 end
            if #p.heroes<5 then p.heroes[#p.heroes+1]=Unit(bot,u)..'|aggro:'..tostring(aggro)..'|reach:'..tostring(reach)..'|recent:'..tostring(recent) end
        end
    end
    for _,u in ipairs(bot:GetNearbyTowers(1400,true)) do
        if Valid(u) then
            local aggro=u:GetAttackTarget()==bot
            local reach=GetUnitToUnitDistance(bot,u)<=u:GetAttackRange()+u:GetBoundingRadius()+bot:GetBoundingRadius()+32
            if aggro then p.towerAggro=p.towerAggro+1 end
            if reach then p.towerReach=p.towerReach+1 end
            if #p.towers<3 then p.towers[#p.towers+1]=Unit(bot,u)..'|aggro:'..tostring(aggro)..'|reach:'..tostring(reach) end
        end
    end
    p.creepRecent=bot:WasRecentlyDamagedByCreep(2)
    p.towerRecent=bot:WasRecentlyDamagedByTower(2)
    local sources={}
    if p.creepAggro>0 then sources[#sources+1]='creep_aggro' end
    if p.creepRecent then sources[#sources+1]='creep_recent_damage' end
    if p.heroAggro>0 then sources[#sources+1]='hero_aggro' end
    if p.heroReach>0 then sources[#sources+1]='hero_attack_reach' end
    if p.heroRecent>0 then sources[#sources+1]='hero_recent_damage' end
    if p.towerAggro>0 then sources[#sources+1]='tower_aggro' end
    if p.towerReach>0 then sources[#sources+1]='tower_attack_reach' end
    if p.towerRecent then sources[#sources+1]='tower_recent_damage' end
    p.sources=#sources>0 and table.concat(sources,',') or 'none_observed'
    h.pressure=p
    return p
end
local function List(values) return #values>0 and table.concat(values,';') or 'none' end
local function Emit(bot,h,s,now,event,dx,dy,step,cosine,previousVector)
    local dropped=TakeBudget(h,event,now)
    if dropped==nil then return end
    local p=Pressure(bot,h,now)
    local pos=bot:GetLocation()
    -- 实际攻击/预设目标在本次反转时读取；周边压力缓存的年龄单独记录，不能冒充同帧状态。
    local attack=bot:GetAttackTarget()
    local attackLane=Valid(attack) and p.laneTargets[attack] or nil
    local lastHit=attackLane=='enemy' and Unit(bot,attack) or 'none'
    local deny=attackLane=='ally' and Unit(bot,attack) or 'none'
    local lane=bot:GetAssignedLane()
    local front=(lane==LANE_TOP or lane==LANE_MID or lane==LANE_BOT) and GetLaneFrontLocation(bot:GetTeam(),lane,0) or nil
    print(string.format('[BOT][RemiliaLaneTrace] revision=R7-D1 evidence=bot_visible_observation pid=%d t=%.3f event=%s episode=%d dropped=%d mode=%d desire=%.3f action=%d queued=%d pos=%s dx=%.1f dy=%.1f step=%.1f cosine=%.3f previous_dx=%.1f previous_dy=%.1f previous_direction_age=%.3f move_goal=unknown move_goal_source=game_order_trace_required attack=%s preset=%s last_hit=%s deny=%s last_hit_source=observed_attack_target_only candidate_source=current_hp_only candidates=%s enemy_creeps=%d ally_creeps=%d creep_aggro=%d creep_reach=%d creep_recent=%s hero_aggro=%d hero_reach=%d hero_recent=%d tower_aggro=%d tower_reach=%d tower_recent=%s pressure_sources=%s pressure_age=%.3f creep_sources=%s creep_targets=%s heroes=%s towers=%s hp=%.0f max_hp=%.0f mana=%.0f speed=%.1f attack_range=%.1f lane=%d lane_front=%s phase=%s committed=%s inventory=%s last_attack=%.3f',
        bot:GetPlayerID(),now,event,h.episode,dropped,bot:GetActiveMode(),bot:GetActiveModeDesire(),bot:GetCurrentActionType(),bot:NumQueuedActions(),
        XY(pos),dx,dy,step,cosine,previousVector and previousVector.x or 0,previousVector and previousVector.y or 0,previousVector and now-previousVector.at or -1,
        Unit(bot,attack),Unit(bot,bot:GetTarget()),lastHit,deny,List(p.candidates),p.enemyCreeps,p.allyCreeps,p.creepAggro,p.creepReach,tostring(p.creepRecent),
        p.heroAggro,p.heroReach,p.heroRecent,p.towerAggro,p.towerReach,tostring(p.towerRecent),p.sources,now-p.at,List(p.creeps),List(p.wave),List(p.heroes),List(p.towers),
        bot:GetHealth(),bot:GetMaxHealth(),bot:GetMana(),bot:GetCurrentMovementSpeed(),bot:GetAttackRange(),lane,front and XY(front) or 'unknown',s.phase or 'idle',tostring(s.committed==true),
        tostring(bot.THD_RemiliaInventory~=nil),bot:GetLastAttackTime()))
end
local function Probe(bot,s)
    local now=DotaTime()
    local h=histories[bot]
    if not h then h={nextSample=-90,nextHeartbeat=-90,episode=0};histories[bot]=h end
    if h.disabled or now<h.nextSample then return end
    h.nextSample=now+0.2
    local p=bot:GetLocation()
    if now<0 or not bot:IsAlive() or bot:GetActiveMode()~=BOT_MODE_LANING
    or s.phase~=nil or bot:IsStunned() or bot:IsHexed() or bot:IsNightmared()
    or bot:HasModifier('modifier_thdots_Remilia02_action') or bot:HasModifier('modifier_thdots_Remilia02_action_stage2')
    or bot:HasModifier('modifier_thdots_Remilia03_think_interval') then
        h.position=nil;h.vector=nil;h.followUntil=nil;return
    end
    local dx,dy,step,cosine=0,0,0,1
    local previousVector=h.vector
    if h.position then
        local dt=now-h.position.at
        dx=p.x-h.position.x;dy=p.y-h.position.y;step=math.sqrt(dx*dx+dy*dy)
        if dt>0.6 or step>math.max(350,bot:GetCurrentMovementSpeed()*dt*2+80) then
            h.vector=nil;h.followUntil=nil
        elseif step>=20 then
            if h.vector and now-h.vector.at<=0.6 then cosine=(dx*h.vector.x+dy*h.vector.y)/(step*h.vector.length) end
            h.vector={x=dx,y=dy,length=step,at=now}
        elseif h.vector and now-h.vector.at>0.6 then h.vector=nil end
    end
    h.position={x=p.x,y=p.y,at=now}
    local event
    if step>=20 and cosine<=-0.6 then
        if now-(h.lastReverse or -90)>3 then h.episode=h.episode+1 end
        h.lastReverse=now;h.followUntil=now+2;h.nextFollow=now+0.5;event='reverse'
    elseif h.followUntil and now<=h.followUntil and now>=(h.nextFollow or -90) then
        h.nextFollow=now+0.5;event='follow'
    elseif now>=h.nextHeartbeat then h.nextHeartbeat=now+10;event='heartbeat' end
    if event then Emit(bot,h,s,now,event,dx,dy,step,cosine,previousVector) end
end
function O.Observe(bot,s)
    -- 观察失败只关闭本英雄诊断；不能中断技能、物品或原生模式回调。
    local ok,err=pcall(Probe,bot,s)
    if not ok then
        local h=histories[bot] or {};histories[bot]=h
        if not h.disabled then print('[BOT][RemiliaLaneTrace] revision=R7-D1 event=disabled reason='..Token(err)) end
        h.disabled=true
    end
end
return O
