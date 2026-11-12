-- 只评估可见目标的短时接战收益；不持有任务、不发动作，也不预测控制会持续整段TP。
local E = {}
local function Valid(unit) return unit~=nil and not unit:IsNull() and unit:IsAlive() end
local function Distance(a,b)
    local x,y=a.x-b.x,a.y-b.y
    return math.sqrt(x*x+y*y)
end

function E.Snapshot(bot,target,role,allies)
    if not Valid(target) or not target:CanBeSeen() or not target:IsHero() or target:GetTeam()==bot:GetTeam() then return nil end
    local location=target:GetLocation()
    local s={location=Vector(location.x,location.y,location.z),vx=0,vy=0,motion='unsettled',engaged=false}
    if target:IsStunned() or target:IsRooted() then
        s.motion='held_now'
    elseif target:GetMovementDirectionStability()>=0.65 then
        local future=target:GetExtrapolatedLocation(0.5)
        s.vx,s.vy=(future.x-location.x)*2,(future.y-location.y)*2
        local speed=math.sqrt(s.vx*s.vx+s.vy*s.vy)
        local limit=math.max(0,target:GetCurrentMovementSpeed())
        if speed>limit and speed>0 then s.vx,s.vy=s.vx*limit/speed,s.vy*limit/speed end
        s.motion='stable'
    end
    -- 现有交战只放宽抓人的接近预算，不保证友军会持续留人，也不降低落点安全门槛。
    for _,ally in ipairs(allies or {}) do
        if Valid(ally) and not ally:IsStunned() and ally:GetAttackTarget()==target
            and GetUnitToUnitDistance(ally,target)<=ally:GetAttackRange()+150 then s.engaged=true;break end
    end
    local victim=target:GetAttackTarget()
    if Valid(victim) and victim:IsHero() and victim:GetTeam()==bot:GetTeam()
        and GetUnitToUnitDistance(target,victim)<=target:GetAttackRange()+150 then s.engaged=true end
    local ability=role.keyAbility and role.keyAbility~='attack' and role.keyAbility~='none'
        and bot:GetAbilityByName(role.keyAbility)
    if ability and not ability:IsNull() then
        s.actionDelay=math.max(0,ability:GetCastPoint());s.delaySource='cast_point_lower_bound'
    else
        s.actionDelay=math.max(0,bot:GetAttackPoint());s.delaySource='attack_point_lower_bound'
    end
    return s
end

function E.Estimate(snapshot,point,arrival,range,speed,backline)
    speed=math.max(100,speed)
    -- 位置只外推最多2秒；追赶修正也最多增加2秒，不沿当前方向无限外推。
    local horizon=math.min(2,math.max(0,arrival))
    local focus=Vector(snapshot.location.x+snapshot.vx*horizon,snapshot.location.y+snapshot.vy*horizon,snapshot.location.z)
    local distance=Distance(point,focus)
    local gap=math.max(0,distance-range)
    local approach=gap/speed
    local away=distance>1 and ((focus.x-point.x)*snapshot.vx+(focus.y-point.y)*snapshot.vy)/distance or 0
    if gap>0 and away>0 then
        local chase=gap/math.max(speed*0.4,speed-away)
        approach=math.min(approach+2,chase)
    end
    if backline then approach=approach+math.max(0,350-distance)/speed end
    return {approach=approach,postLanding=approach+snapshot.actionDelay,
        total=arrival+approach+snapshot.actionDelay,focus=focus,away=away}
end

function E.Budget(purpose,snapshot)
    -- 初始调参值：抓人强调及时到场，已有交战可多走一段；回防/推进不套抓人时限。
    if purpose=='gank' then return snapshot.engaged and 5.0 or 3.5 end
    if purpose=='support' then return 6.0 end
end

function E.Reject(purpose,snapshot,estimate,deadline,now,remaining)
    local budget=E.Budget(purpose,snapshot)
    if not budget then return nil end
    -- remaining只在已读条复查时传入；最后0.75秒不因一般收益下降取消。
    if remaining~=nil and remaining<=0.75 then return nil end
    local slack=remaining~=nil and 1.25 or 0
    if deadline and now+estimate.total>deadline+slack then return 'mission_window_expired' end
    if estimate.postLanding>budget+slack then return 'engagement_too_late' end
end

return E
