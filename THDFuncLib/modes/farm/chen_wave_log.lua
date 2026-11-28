-- 营内和回线事件沿用出发波次，跨波后仍可关联。
local Log = {}

local function Counts(values)
    local fields = {}
    for name, count in pairs(values) do
        fields[#fields+1] = count == true and name or name..':'..count
    end
    table.sort(fields)
    return #fields > 0 and table.concat(fields, ',') or 'none'
end

local function CampName(camp)
    return string.format('%s@%.0f,%.0f',camp.type,camp.location.x,camp.location.y)
end

local function XY(p)
    return p and string.format('%.0f,%.0f',p.x,p.y) or 'none'
end

local function ModeName(mode)
    if mode==BOT_MODE_FARM then return 'farm' end
    if mode==BOT_MODE_PUSH_TOWER_BOT or mode==BOT_MODE_PUSH_TOWER_MID or mode==BOT_MODE_PUSH_TOWER_TOP then return 'push' end
    if mode==BOT_MODE_DEFEND_TOWER_BOT or mode==BOT_MODE_DEFEND_TOWER_MID or mode==BOT_MODE_DEFEND_TOWER_TOP then return 'defend' end
    if mode==BOT_MODE_ASSEMBLE then return 'assemble' end
    if mode==BOT_MODE_TEAM_ROAM or mode==BOT_MODE_ROAM then return 'roam' end
    if mode==BOT_MODE_RETREAT or mode==BOT_MODE_EVASIVE_MANEUVERS then return 'escape' end
    if mode==BOT_MODE_ATTACK then return 'attack' end
    if mode==BOT_MODE_LANING then return 'lane' end
    return tostring(mode)
end

-- 每波保留一小段接手观察；记录引擎实际动作，与游戏侧真实伤害/击杀按时间关联。
local function OwnerEvent(bot,w,now,event,detail)
    local mode=bot:GetActiveMode()
    local owner=bot.THD_ExecutionOwner or 'unreported'
    local tasks=bot.THD_ModeTasks and bot.THD_ModeTasks[owner]
    local task=tasks and tasks.active
    print(string.format('[BOT][ChenFarmOwner] version=2.5 pid=%d wave=%.2f time=%.2f event=%s mode=%d mode_name=%s owner=%s provider=%s pos=%s %s',
        bot:GetPlayerID(),w.wave,now,event,mode,ModeName(mode),owner,task and task.provider or 'unreported',XY(bot:GetLocation()),detail))
end

function Log.Handoff(bot,state,now,reason,target)
    local wave=state.receive and state.receive.waveAt or state.waveAt
    local w=state.watches and state.watches[wave]
    if not w or w.reasons[reason] then return end
    w.reasons[reason]=true
    local targetName=target and not target:IsNull() and target:GetUnitName() or 'none'
    OwnerEvent(bot,w,now,'yield','reason='..reason..' target='..targetName)
end

function Log.ObserveOwner(bot,state,now)
    if not state.watches then return end
    local mode=bot:GetActiveMode()
    local owner=bot.THD_ExecutionOwner
    local tasks=bot.THD_ModeTasks and bot.THD_ModeTasks[owner]
    local provider=tasks and tasks.active and tasks.active.provider
    for wave,w in pairs(state.watches) do
        local trip=state.trip
        if trip and trip.waveAt==wave then w.untilAt=trip.waveDue+10 end
        if now>w.untilAt or not bot:IsAlive() then
            OwnerEvent(bot,w,now,'close','reason='..(bot:IsAlive() and 'deadline' or 'dead'))
            state.watches[wave]=nil
        elseif w.mode~=mode or w.owner~=owner or w.provider~=provider or now>=(w.sampleAt or -90) then
            if w.mode~=mode or w.owner~=owner or w.provider~=provider then
                OwnerEvent(bot,w,now,'mode','previous='..tostring(w.mode or 'none'))
                w.mode,w.owner,w.provider,w.actions=mode,owner,provider,{}
            end
            w.sampleAt=now+0.5
            if mode~=BOT_MODE_FARM then
                local action=bot:GetCurrentActionType()
                local target=action==BOT_ACTION_TYPE_ATTACK and bot:GetAttackTarget() or nil
                local name=target and not target:IsNull() and target:CanBeSeen() and target:GetUnitName() or 'none'
                local ability=bot:GetCurrentActiveAbility()
                local casting=ability and not ability:IsNull() and (ability:IsInAbilityPhase() or ability:IsChanneling())
                local spell=casting and ability:GetName() or 'none'
                local key=tostring(action)..'/'..name..'/'..spell
                if not w.actions[key] then
                    w.actions[key]=true
                    OwnerEvent(bot,w,now,'action',string.format('action=%d target=%s spell=%s',action,name,spell))
                end
            end
        end
    end
end

-- 仅供离线归属：原生路点名缺失时，可用实际分路曲线核对伤害坐标。
function Log.Lane(bot,lane)
    local path={}
    for i=0,40 do path[#path+1]=XY(GetLocationAlongLane(lane,i/40)) end
    print(string.format('[BOT][ChenFarmLane] version=2.5 pid=%d lane=%d path=%s',
        bot:GetPlayerID(),lane,table.concat(path,'/')))
end

function Log.Catalog(bot,camp,entry)
    print(string.format('[BOT][ChenFarmCatalog] version=2.5 pid=%d camp=%s center_passable=%s entry=%s',
        bot:GetPlayerID(),CampName(camp),tostring(IsLocationPassable(camp.location)),XY(entry)))
end

function Log.Trip(bot,trip,now,event,reason)
    local detail=string.format(' lane_release=%s source_batch=%d next_batch=%d hit_batch=%s clear_at=%s return_source=%s',
        trip.laneRelease or 'none',trip.sourceBatch,trip.nextBatch,tostring(trip.hitBatch or 'none'),
        trip.clearedAt and string.format('%.2f',trip.clearedAt) or 'none',trip.returnSource)
    if reason=='back_at_lane' then detail=detail..string.format(' return_slack_s=%.2f',trip.waveDue-now)
    elseif event=='camp_rescan' then detail=detail..' scan_point='..XY(trip.entry) end
    print(string.format('[BOT][ChenFarmTrip] version=2.5 pid=%d wave=%.2f time=%.2f event=%s reason=%s camp=%s entry=%s home=%s pos=%s due=%.2f lh=%d clock=%s fallback_due=%.2f%s',
        bot:GetPlayerID(),trip.waveAt,now,event,reason,CampName(trip.camp),XY(trip.entry),XY(trip.home),
        XY(bot:GetLocation()),trip.waveDue,bot:GetLastHits(),trip.clock,trip.fallbackDue,detail))
end

local function Follow(bot,state,now,reason,creep)
    local f=state.follow
    if not f then return end
    print(string.format('[BOT][ChenFarmTrip] version=2.5 pid=%d wave=%.2f time=%.2f event=next_wave reason=%s due=%.2f contact_dist=%s pos=%s',
        bot:GetPlayerID(),f.wave,now,reason,f.due,creep and string.format('%.0f',GetUnitToUnitDistance(bot,creep)) or 'unknown',XY(bot:GetLocation())))
    state.follow=nil
end

local function Emit(bot, state, now, event, reason)
    local w = state.waveLog
    local details = ' camp_scan=none'
    local s = w.scan
    if s then
        details = string.format(' scan_time=%.2f catalog_total=%d own_side=%d own_normal=%d with_entry=%d rejects=%s',
            s.time,s.catalog.total,s.catalog.own,s.catalog.size,s.passable,Counts(s.rejects))
        if s.nearest then
            details = details..string.format(' nearest=%s nearest_dist=%.0f nearest_to_lane=%.0f nearest_gate=%s',
                CampName(s.nearest),s.nearestDist,s.nearestLane,s.nearestGate)
        end
        if s.cost then
            local c = s.cost
            local available=w.due-s.time
            details = details..string.format(' budget_camp=%s target=%s out_s=%.2f back_s=%.2f first_kill_s=%.2f attack_window_s=%.2f need_s=%.2f available_s=%.2f slack_s=%.2f entry=%s return_to=%s',
                CampName(c.camp),c.target and 'visible' or 'unknown',c.outward,c.back,c.swing,available-c.total+c.swing,
                c.total,available,available-c.total,XY(c.entry),XY(c.home))
            details=details..' kill_basis='..c.killBasis
        end
    end
    local p = w.preview
    if p then
        details = details..' preview_rejects='..Counts(p.rejects)
        if p.cost then details=details..string.format(' preview_camp=%s preview_need_s=%.2f',CampName(p.cost.camp),p.cost.total) end
    end
    if w.rushCamp then details=details..string.format(' rush_camp=%s expected_lane_s=%.2f',CampName(w.rushCamp),w.rushClear) end
    if w.clearAt then details=details..string.format(' available_at_clear_s=%.2f',w.due-w.clearAt) end
    if state.clearRate then details=details..string.format(' observed_clear_hp_s=%.1f',state.clearRate) end
    details=details..string.format(' wave_budget_s=%.2f clear_elapsed_s=%s rush_at=%s lane_order_at=%s lh_to_clear_delta=%s fast_e_order=%s e_in_range=%s e_projected_kills=%s',
        w.fallbackDue-w.start,w.clearAt and string.format('%.2f',w.clearAt-w.start) or 'none',tostring(w.rushAt or 'none'),
        tostring(w.attackOrder or 'none'),w.clearLH and tostring(w.clearLH-w.startLH) or 'unknown',tostring(w.eAt or 'none'),
        tostring(w.eCount or 'none'),tostring(w.eKills or 'none'))
    local anchor = state.anchor
    if w.firstBlock then
        details=details..string.format(' first_block=%s first_block_at=%.2f last_block=%s',w.firstBlock,w.firstBlockAt,w.lastBlock)
    end
    details=details..string.format(' clock=%s due=%.2f fallback_due=%.2f',w.clock or 'fallback',w.due,w.fallbackDue)
    print(string.format('[BOT][ChenFarmWave] version=2.5 time=%.2f pid=%d wave=%.2f lane=%d event=%s reason=%s confirmed=%s last_seen=%.2f clear_at=%s left_s=%.2f anchor=%s mode=%d active_desire=%.3f offered=%.3f pre_clear=%s gates=%s%s',
        now,bot:GetPlayerID(),w.start,w.lane,event,reason,tostring(w.clearAt~=nil),state.lastWaveSeen or w.start,
        w.clearAt and string.format('%.2f',w.clearAt) or 'none',w.due-now,
        anchor and string.format('%.0f,%.0f',anchor.x,anchor.y) or 'none',bot:GetActiveMode(),bot:GetActiveModeDesire(),
        w.offer or 0,Counts(w.before),Counts(w.gates),details))
end

function Log.Confirmed(bot,state,now)
    local w=state.waveLog
    if not w or w.clearAt then return end
    w.clearAt,w.clearLH=now,bot:GetLastHits()
    Emit(bot,state,now,'clear_confirmed','visible_lane_empty')
end

function Log.Finish(bot, state, now, reason, outcome)
    local w = state.waveLog
    if not w then return end
    outcome = outcome or (w.offer and 'offered_no_start' or w.clearAt and 'no_departure' or 'clear_unconfirmed')
    Emit(bot,state,now,'result',outcome..'/'..reason)
    state.waveLog = nil
end

function Log.Start(bot, state, now, due, lane,creep)
    state.watches=state.watches or {}
    state.watches[now]={wave=now,untilAt=due+10,reasons={}}
    if state.follow and now>state.follow.wave then
        if lane==state.follow.lane and now<=state.follow.due+10 then Follow(bot,state,now,'observed',creep)
        else Follow(bot,state,now,'unobserved') end
    end
    if state.waveLog and not state.waveLog.clearAt and state.wave then
        state.waveLog.before.no_clear_gap_seen = true
    end
    Log.Finish(bot,state,now,'next_wave')
    state.waveLog = {start=now,due=due,fallbackDue=due,lane=lane,before={},gates={},blocks={},startLH=bot:GetLastHits()}
    print(string.format('[BOT][ChenFarmWave] version=2.5 pid=%d wave=%.2f time=%.2f lane=%d event=seen pos=%s creep=%s budget_s=%.2f source_batch=%s',
        bot:GetPlayerID(),now,now,lane,XY(bot:GetLocation()),XY(creep:GetLocation()),due-now,tostring(state.waveBatch or 'unknown')))
end

function Log.Note(state, reason)
    local w = state.waveLog
    if w then
        local gates = w.clearAt and w.gates or w.before
        gates[reason] = true
    end
end

function Log.Block(bot,state,now,reason)
    local w = state.waveLog
    if not w then return reason end
    Log.Note(state,reason)
    if not w.clearAt or state.clearWave~=w.start then return reason end
    -- 截止后单独记录窗口过期；结果保留截止前最后一个真实阻塞，便于逐波归因。
    if now>=w.due then reason='wave_deadline' end
    if not w.firstBlock then w.firstBlock,w.firstBlockAt=reason,now end
    if now<w.due or not w.lastBlock then w.lastBlock=reason end
    if w.blocks[reason] then return reason end
    w.blocks[reason]=true
    print(string.format('[BOT][ChenFarmWave] version=2.5 pid=%d wave=%.2f lane=%d time=%.2f event=departure_block reason=%s clear_at=%.2f available_at_clear_s=%.2f left_s=%.2f mode=%d',
        bot:GetPlayerID(),w.start,w.lane,now,reason,w.clearAt,w.due-w.clearAt,w.due-now,bot:GetActiveMode()))
    return reason
end

function Log.Decision(bot, state, now, reason)
    local w = state.waveLog
    if not w then return end
    if reason=='camp_selected' then Log.Note(state,reason)
    else reason=Log.Block(bot,state,now,reason) end
    if w.clearAt and not w.decision then
        w.decision = true
        Emit(bot,state,now,'decision',reason)
    end
end

function Log.Offer(bot, state, task, score, reason)
    local w = state.waveLog
    if not w or w.start~=task.newTrip.waveAt then return end
    if score <= 0 then
        Log.Block(bot,state,DotaTime(),reason or 'offer_rejected')
    elseif not w.offer then
        w.offer = score
        Emit(bot,state,DotaTime(),'offer',task.reason)
    end
end

function Log.Action(bot, state, trip, outcome, reason)
    if state.waveLog and state.waveLog.start==trip.waveAt then
        if outcome=='blocked_action' then Log.Block(bot,state,DotaTime(),reason) end
        Log.Finish(bot,state,DotaTime(),reason,outcome)
    end
end

function Log.Expire(bot, state, now)
    if state.follow and now>state.follow.due+10 then Follow(bot,state,now,'unobserved') end
    local w = state.waveLog
    if w and now >= w.due and (w.clearAt or now-(state.lastWaveSeen or w.start)>=3) then
        Log.Finish(bot,state,now,'deadline')
    end
end

-- 没有可跟踪的波次时，按半分钟限频说明观察覆盖，和已确认的清线事件分开。
function Log.NoObservation(bot, state, now, reason)
    if state.lastWaveSeen and now-state.lastWaveSeen<30 then return end
    local bucket = math.floor(now/30)
    if state.skipBucket==bucket then return end
    state.skipBucket = bucket
    print(string.format('[BOT][ChenFarmWave] version=2.5 time=%.2f pid=%d wave=unknown event=no_observation reason=%s mode=%d',
        now,bot:GetPlayerID(),reason,bot:GetActiveMode()))
end

function Log.Skipped(bot, state, now, reason)
    if state.follow and now>state.follow.due+10 then Follow(bot,state,now,'unobserved') end
    if state.waveLog then
        Log.Decision(bot,state,now,reason)
        Log.Expire(bot,state,now)
    else
        Log.NoObservation(bot,state,now,reason)
    end
end

return Log
