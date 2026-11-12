-- 只发布自身可读的受伤回执；来源重新通过Bot队伍视野绑定，不读Game隐藏链接。
local M={VERSION='REFLECTION-FEEDBACK-R1.1'}
local states=setmetatable({}, {__mode='k'})
local function Finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function Valid(u) return u and not u:IsNull() and u:IsAlive() end
local function Report(bot,s,now,reason,stats)
    if s.logAt and now-s.logAt<5 then return false end
    s.logAt=now
    stats=stats or {}
    print(string.format('[ReflectionFeedbackPublish] revision=%s hero=%s reason=%s observed=%d accepted=%d rejected=%d slots=%d valid=%d invalid=%d expired=%d seen=%d victim_unavailable=%d source_candidates=%d fallback_candidates=%d source_unmatched=%d forwarded=%d evidence=receipt_not_action',
        M.VERSION,bot:GetUnitName(),reason,s.observed,s.accepted,s.rejected,stats.slots or 0,stats.valid or 0,
        stats.invalid or 0,stats.expired or 0,stats.seen or 0,stats.victim or 0,stats.candidates or 0,
        stats.fallback or 0,stats.unmatched or 0,stats.forwarded or 0))
    return true
end
local function Pump(bot,s,now)
    local bridge=_G.__THDReflectionFeedbackR1
    if type(bridge)~='function' then Report(bot,s,now,'bridge_unavailable');return end
    local fields={}
    for index=0,bot:NumModifiers()-1 do
        local name=bot:GetModifierName(index)
        local field,slot=string.match(name or '','^modifier_thd_reflection_receipt_([hde])_(%d+)$')
        if field then
            slot=tonumber(slot)
            if slot and slot<16 then
                fields[slot]=fields[slot] or {}
                fields[slot][field]=bot:GetModifierStackCount(index)
                if field=='h' then fields[slot].remaining=bot:GetModifierRemainingDuration(index) end
            end
        end
    end
    if next(fields)==nil then
        if not s.readyLogged then s.readyLogged=Report(bot,s,now,'awaiting_receipts') end
        return
    end
    s.readyLogged=false
    local stats={slots=0,valid=0,invalid=0,expired=0,seen=0,victim=0,candidates=0,fallback=0,unmatched=0,forwarded=0}
    local rows={}
    -- 先区分字段缺损、过期和已消费；原生仍独立检查同一1.25秒新鲜度。
    for slot,row in pairs(fields) do
        stats.slots=stats.slots+1
        if not Finite(row.h) or row.h<=0 or row.h>2147483647 or not Finite(row.d) or row.d<=0
            or not Finite(row.e) or row.e<0 or row.e>30000 or not Finite(row.remaining) or row.remaining>2.05 then
            stats.invalid=stats.invalid+1
        elseif row.remaining<=0 or math.max(0,2-row.remaining)>1.25 then
            stats.expired=stats.expired+1
        else
            row.sourceIndex=row.h%32768;row.pid=math.floor(row.h/32768)%32
            row.kind=math.floor(row.h/1048576)%4;row.episode=math.floor(row.h/4194304)
            if row.sourceIndex<1 or row.kind<1 or row.kind>3 or row.episode<1 or row.episode>511 then
                stats.invalid=stats.invalid+1
            else
                stats.valid=stats.valid+1
                row.at=now-math.max(0,2-row.remaining)
                row.token=string.format('%d:%d:%d',row.h,row.d,math.floor(row.at*100+0.5));row.slot=slot
                if s.seen[slot]==row.token then stats.seen=stats.seen+1 else rows[#rows+1]=row end
            end
        end
    end
    if #rows==0 then
        local reason=stats.valid>0 and 'already_seen' or (stats.expired>0 and 'stale_receipts' or 'invalid_receipt_fields')
        Report(bot,s,now,reason,stats);return
    end
    local candidates,allies={},{}
    local function Candidate(unit)
        if Valid(unit) and unit:GetTeam()~=bot:GetTeam() and unit:CanBeSeen() then
            for _,old in ipairs(candidates) do if old==unit then return end end
            candidates[#candidates+1]=unit
        end
    end
    Candidate(bot:GetAttackTarget());Candidate(bot:GetTarget())
    for _,unit in pairs(GetUnitList(UNIT_LIST_ALLIED_HEROES)) do
        if Valid(unit) and unit:GetTeam()==bot:GetTeam() and not unit:IsIllusion() then allies[unit:GetPlayerID()]=unit end
    end
    allies[bot:GetPlayerID()]=bot
    local function TrySources(row,first,last)
        for index=first,last do
            s.sequence=s.sequence+1;s.observed=s.observed+1
            -- 协议1及完整句柄核验不变；Bot不调用未确认的实体索引API。
            local payload=string.format('1 %.0f %d %.3f %.3f %d %.3f %d',s.sequence,row.kind,row.d/10,
                row.at,row.episode,row.e/1000,row.sourceIndex)
            local result=bridge(candidates[index],row.victim,payload)
            if result==1 then
                s.seen[row.slot]=row.token;s.accepted=s.accepted+1;stats.forwarded=stats.forwarded+1
                return true
            end
            s.rejected=s.rejected+1
        end
        return false
    end
    local unmatched={}
    local primaryCount=#candidates
    for _,row in ipairs(rows) do
        row.victim=allies[row.pid]
        if not row.victim then stats.victim=stats.victim+1
        elseif not TrySources(row,1,primaryCount) then unmatched[#unmatched+1]=row end
    end
    -- 只有真实回执未被当前目标匹配时才补查可见敌方英雄；每次Pump复用一份去重列表。
    if #unmatched>0 then
        for _,unit in pairs(GetUnitList(UNIT_LIST_ENEMY_HEROES)) do Candidate(unit) end
        stats.fallback=#candidates-primaryCount
        for _,row in ipairs(unmatched) do
            if not TrySources(row,primaryCount+1,#candidates) then stats.unmatched=stats.unmatched+1 end
        end
    end
    stats.candidates=#candidates
    local reason=stats.forwarded>0 and 'published' or (stats.victim==#rows and 'victim_unavailable'
        or (#candidates==0 and 'no_visible_source' or 'source_unmatched'))
    Report(bot,s,now,reason,stats)
end
function M.Pump(bot)
    if not Valid(bot) or bot:GetTeam()~=GetTeam() then return end
    local now=DotaTime();if not Finite(now) then return end
    local s=states[bot]
    if not s then s={nextAt=-1000,sequence=0,seen={},observed=0,accepted=0,rejected=0};states[bot]=s end
    if now<s.nextAt-0.25 then s.nextAt=now;s.seen={} end
    if now<s.nextAt then return end
    s.nextAt=now+0.25
    local ok,err=pcall(Pump,bot,s,now)
    if not ok then Report(bot,s,now,'observation_unavailable:'..string.sub(tostring(err),1,140)) end
end
return M
