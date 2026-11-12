-- 爱莲实发技能的位置对照。直接保留规划时的 R2/原生坐标，不注册预测目标或改变其历史。
local T={}
local LongStop=require(GetScriptDirectory()..'/THDFuncLib/long_stop_trace')
local Illusion=require(GetScriptDirectory()..'/THDFuncLib/illusion')
local function Distance(a,b)
    local x,y=a.x-b.x,a.y-b.y
    return math.sqrt(x*x+y*y)
end

local function Emit(bot,row,event,fields)
    print(string.format('[BOT][EllenPrediction] revision=ELLEN-LEAD-R1 event=%s team=%d pid=%d seq=%d order_time=%.4f ability=%s %s',
        event,bot:GetTeam(),bot:GetPlayerID(),row.seq,row.orderTime,row.ability,fields))
end

function T.Issued(bot,c)
    local s=bot.THD_EllenTrace or {seq=0,pending={}}
    bot.THD_EllenTrace=s
    s.seq=s.seq+1
    local p,unit=c.forecast,c.traceUnit or c.target
    local row={seq=s.seq,orderTime=GameTime(),ability=c.ability:GetName(),unit=unit}
    -- 敌方只按可观察线索排除疑似幻象，身份未知时仍可采样位置。
    if not unit or unit:IsNull() or not unit:CanBeSeen() or not unit:IsAlive() or not unit:IsHero()
        or not p or not p.native or not p.point or Illusion.IsSuspected(unit) then
        Emit(bot,row,'excluded','reason='..(p and p.model=='pulse_motion' and 'pulse_motion_override' or 'no_hero_prediction_pair'))
        return
    end
    row.due=p.at+p.delay
    if row.ability=='ability_thdots_ellen04' and p.at<=row.orderTime and row.orderTime<row.due then
        LongStop.Start(bot,row.ability,row.seq,1,unit,p)
    end
    if row.orderTime<p.at or row.due<=row.orderTime or #s.pending>=8 then
        Emit(bot,row,'excluded',#s.pending>=8 and 'reason=sample_budget' or 'reason=invalid_snapshot_time')
        return
    end
    row.at,row.last,row.speed=p.at,p.origin,unit:GetCurrentMovementSpeed()
    table.insert(s.pending,row)
    local order=c.location and string.format('order_x=%.3f order_y=%.3f',c.location.x,c.location.y) or 'order_kind=no_target'
    Emit(bot,row,'issued',string.format('%s target_pid=%d target=%s model=%s at=%.4f due=%.4f delay=%.4f origin_x=%.3f origin_y=%.3f r2_x=%.3f r2_y=%.3f native_x=%.3f native_y=%.3f',
        order,unit:GetPlayerID(),unit:GetUnitName(),p.model,p.at,row.due,p.delay,p.origin.x,p.origin.y,p.point.x,p.point.y,p.native.x,p.native.y))
end

function T.Observe(bot)
    local s=bot.THD_EllenTrace
    -- 爱莲保护施法时可能先于通用 Pump 返回，旁路沿用这里的早期观察入口。
    if bot.THD_LongStopPending then LongStop.Pump(bot,GameTime()) end
    if #s.pending==0 then return end
    local now=GameTime()
    if s.observedAt and now>=s.observedAt and now-s.observedAt<0.05 then return end
    s.observedAt=now
    for i=#s.pending,1,-1 do
        local row=s.pending[i]
        local u=row.unit
        local dt=now-row.at
        local reason
        if not bot:IsAlive() or u:IsNull() or not u:CanBeSeen() or not u:IsAlive() then
            reason='target_or_observer_unavailable'
        elseif dt<0 or dt>0.15 then
            reason='observation_gap'
        elseif dt>0 then
            local pos,speed=u:GetLocation(),u:GetCurrentMovementSpeed()
            if Distance(pos,row.last)>math.max(48,math.max(row.speed,speed)*dt*1.75+8) then
                reason='position_discontinuity'
            elseif now>=row.due then
                -- 用截止时刻两侧的连续可见位置插值；技能命中和几何位置分开记录。
                local actual=row.last+(pos-row.last)*((row.due-row.at)/dt)
                Emit(bot,row,'resolved',string.format('actual_x=%.3f actual_y=%.3f bracket=%.4f',actual.x,actual.y,dt))
                table.remove(s.pending,i)
            else
                row.at,row.last,row.speed=now,pos,speed
            end
        end
        if reason then
            Emit(bot,row,'unresolved','reason='..reason)
            table.remove(s.pending,i)
        end
    end
end
return T
