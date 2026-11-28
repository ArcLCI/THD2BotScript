-- J1.3发布候选：只读Bot观测；不下单、不申请模式、不读取Game侧真值。
local M = { ENABLED = true, DIAGNOSTICS = true }
local feedbackLoaded,ReflectionFeedback=pcall(require,GetScriptDirectory()..'/THDFuncLib/reflection_feedback')
local states = setmetatable({}, {__mode='k'})
local INTERVAL, LEASE, LOG_INTERVAL, HEARTBEAT = 0.25, 0.6, 5, 30
local function State(bot)
    local s=states[bot]
    if s==nil then
        s={sequence=0,publisherTeam=bot:GetTeam(),managed=false,attempts=0,nativeCalls=0,accepted=0,rejected=0,throttled=0}
        states[bot]=s
    end
    return s
end
local function Finite(n)
    return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge
end
local function Release(s)
    s.managed=false;s.publishedAt=nil;s.untilAt=nil
end
local function Reject(s,reason,detail)
    Release(s);s.rejected=s.rejected+1
    return reason,detail
end
local function Report(bot,s,now,entry,reason,detail)
    if not M.DIAGNOSTICS then return end
    -- 状态变化最多5秒一条；稳定状态30秒心跳。诊断失败不能中断原模式逻辑。
    if s.lastLog~=nil and now-s.lastLog<LOG_INTERVAL then return end
    if s.lastLog~=nil and reason==s.lastReason and now-s.lastLog<HEARTBEAT then return end
    s.lastLog=now;s.lastReason=reason
    pcall(function()
        local text=string.sub(string.gsub(tostring(detail or ''),'[%c]',' '),1,180)
        print(string.format('[BOT][NativeSkillPathPublish] revision=J1.3 time=%.3f player=%s entry=%s reason=%s stage=%s mode=%s sequence=%s zones=%s attempts=%d native_calls=%d accepted=%d rejected=%d throttled=%d managed=%d legacy_sanae=%s detail=%s',
            now,tostring(bot:GetPlayerID()),tostring(entry or 'unknown'),reason,tostring(s.stage),
            tostring(s.mode or 'unknown'),tostring(s.sequence),tostring(s.zoneCount or 'unknown'),
            s.attempts,s.nativeCalls,s.accepted,s.rejected,s.throttled,s.managed and 1 or 0,
            s.legacySanae==nil and 'unknown' or (s.legacySanae and '1' or '0'),text))
    end)
end
function M.SuppressSanae(bot)
    if not M.ENABLED or bot==nil then return false end
    local s=states[bot]
    if not s or not s.managed then return false end
    if bot:GetTeam()~=s.publisherTeam then Release(s);return false end
    local ok,result=pcall(function()
        local mode=bot:GetActiveMode();local now=DotaTime()
        return now>=s.publishedAt and now<s.untilAt and (mode==BOT_MODE_RETREAT or mode==BOT_MODE_ATTACK)
    end)
    return ok and result==true
end
local function Publish(bot,s,now)
    s.stage='identity'
    -- 仅处理当前自身Bot，不能对调用者传入的敌方单位执行IsIllusion。
    if bot~=GetBot() then return Reject(s,'not_current_bot') end
    local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
    Zones.ObserveTeam(bot)
    -- 队伍固定在producer创建时；旧队伍实例不能借当前GetTeam冒充新实例。
    if bot:GetTeam()~=s.publisherTeam then return Reject(s,'publisher_team_changed') end
    if not bot:IsHero() then return Reject(s,'not_hero') end
    if bot:IsIllusion() then return Reject(s,'self_illusion') end
    if not bot:IsAlive() then return Reject(s,'bot_dead') end
    s.mode=bot:GetActiveMode()
    s.stage='zone_module'
    s.legacySanae=Zones.SANAE_LEGACY_AVOIDANCE_ENABLED
    s.stage='bridge_lookup'
    local timed=type(_G.__THDSkillPathPublishR3)=='function'
    local bridge=timed and _G.__THDSkillPathPublishR3 or _G.__THDSkillPathPublishR1
    if type(bridge)~='function' then return Reject(s,'bridge_unavailable',type(bridge)) end
    s.stage='zone_snapshot'
    -- 保留完整Get；GetLegacy对早苗的过滤不能反过来清空原生输入。
    local all=Zones.Get(bot);local selected={}
    for _,z in ipairs(all) do
        if (z.abilityId=='ability_thdots_sanae01' and z.expiresAt>now)
        or (timed and s.mode~=BOT_MODE_EVASIVE_MANEUVERS and not bot.THD_SkillEscapeActive
            and z.impactAt and z.impactAt>now and (z.abilityId=='ability_thdots_tojiko02' or z.abilityId=='ability_thdots_tojiko04')) then
            selected[#selected+1]=z
        end
    end
    s.zoneCount=#selected
    if #selected>16 then return Reject(s,'zone_budget',#selected) end
    s.stage='bot_values'
    local health=bot:GetHealth();local walkSpeed=bot:GetCurrentMovementSpeed();local speed=walkSpeed
    if bot:HasModifier('modifier_thdots_sanae01_slow') then speed=speed/0.60 end
    local hull=bot:GetBoundingRadius();local damage=bot:GetActualIncomingDamage(100,DAMAGE_TYPE_MAGICAL)
    if not Finite(health) or not Finite(speed) or not Finite(hull) or not Finite(damage) then return Reject(s,'nonfinite_bot_values') end
    if health<1 or health>1000000 or speed<1 or speed>3000 or hull<0 or hull>256 or damage<0 or damage>1000 then
        return Reject(s,'bot_values_out_of_range',string.format('health=%.3f speed=%.3f hull=%.3f damage=%.3f',health,speed,hull,damage))
    end
    s.stage='serialize'
    if s.sequence>=9007199254740991 then return Reject(s,'sequence_exhausted') end
    s.sequence=s.sequence+1
    local fields={string.format('%d %.0f %.6f %.3f %.3f %.3f %.3f',timed and 3 or 1,s.sequence,now,health,speed,hull,damage)}
    if timed then fields[#fields+1]=string.format('%.3f',walkSpeed) end
    fields[#fields+1]=tostring(#selected)
    local hasBurst=false
    for _,z in ipairs(selected) do
        local id=tonumber(string.match(z.key,':(%d+)$'))
        if id==nil or id<1 or id>2147483647 then return Reject(s,'zone_id_invalid',z.key) end
        if not Finite(z.center.x) or not Finite(z.center.y) or not Finite(z.radius) or not Finite(z.expiresAt) then return Reject(s,'nonfinite_zone',z.key) end
        if math.abs(z.center.x)>30000 or math.abs(z.center.y)>30000 or z.radius<=0 or z.radius>2000 or z.expiresAt-now>10 then
            return Reject(s,'zone_out_of_range',z.key)
        end
        fields[#fields+1]=string.format('%.0f %.6f %.6f %.6f %.6f',id,z.center.x,z.center.y,z.radius,(z.impactAt or z.expiresAt)-now)
        if timed then
            local kind=z.abilityId=='ability_thdots_tojiko02' and 2 or z.abilityId=='ability_thdots_tojiko04' and 4 or 0
            fields[#fields+1]=tostring(kind)
            hasBurst=hasBurst or kind~=0
        end
    end
    if timed then fields[#fields+1]=string.format('%.3f',hasBurst and bot:GetArmor() or 0) end
    -- 兼容尾字段只标记发布实例队伍；R1入口及1/2回执语义保持。
    fields[#fields+1]=tostring(s.publisherTeam)
    local payload=table.concat(fields,' ')
    if #payload>8192 then return Reject(s,'payload_size',#payload) end
    s.stage='native_call';s.nativeCalls=s.nativeCalls+1
    local ok,status=pcall(bridge,payload)
    if not ok then return Reject(s,'native_call_error',status) end
    if status==-1 then return Reject(s,'native_rejected',status) end
    if status~=1 and status~=2 then return Reject(s,'native_status_invalid',type(status)..':'..tostring(status)) end
    s.accepted=s.accepted+1;s.managed=status==2
    s.publishedAt=now;s.untilAt=s.managed and now+LEASE or now
    return s.managed and 'accepted_managed' or 'accepted_unmanaged',status
end
function M.Pump(bot,entry)
    -- 回执发布不发动作；专属英雄入口也会经过此通用GetDesire观察点。
    if feedbackLoaded and type(ReflectionFeedback)=='table' and type(ReflectionFeedback.Pump)=='function' then
        pcall(ReflectionFeedback.Pump,bot)
    end
    if not M.ENABLED or bot==nil then return end
    local s=State(bot)
    local ok,now=pcall(DotaTime)
    if not ok or not Finite(now) then
        s.stage='clock'
        local reason,detail=Reject(s,'clock_error',now)
        Report(bot,s,s.lastNow or 0,entry,reason,detail);return
    end
    if s.lastNow~=nil and now<s.lastNow then
        s.nextAt=nil;s.lastLog=nil;Release(s) -- 时间回退不沿用旧接管租约；发布序号仍单调。
    end
    s.lastNow=now
    -- 无论桥是否存在、Bot是否可发布，每Bot每0.25秒最多一次；重复入口不重复扫描。
    if s.nextAt~=nil and now<s.nextAt then s.throttled=s.throttled+1;return end
    s.nextAt=now+INTERVAL;s.attempts=s.attempts+1;s.mode=nil;s.zoneCount=nil
    Release(s)
    local success,reason,detail=pcall(Publish,bot,s,now)
    if not success then reason,detail=Reject(s,'lua_error',reason) end
    Report(bot,s,now,entry,reason,detail)
end
return M
