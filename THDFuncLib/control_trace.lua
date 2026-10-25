-- 本轮统一观察已授权启用；日志失败不能影响任何施法决策。
local Trace = { ENABLED = true }
local CounterplayTrace = require(GetScriptDirectory()..'/THDFuncLib/item_counterplay_trace')
-- 随机阵容不再使用英雄白名单，只观察真实英雄的决策和执行。
local function Watched(bot)
    return bot ~= nil and bot:IsHero() and not bot:IsIllusion()
end
local records, budgets = {}, {}
local nextPurge = -100

local function Read(object, method)
    if object == nil or object[method] == nil then return nil end
    local ok, value = pcall(object[method], object)
    if ok then return value end
end

local function Token(value)
    return tostring(value == nil and 'unknown' or value):gsub('%s+', '_')
end

function Trace.Decision(target, options, result)
    if not Trace.ENABLED then return end
    local bot = GetBot()
    if not Watched(bot) then return end
    local now = DotaTime()
    if now >= nextPurge then
        for key, value in pairs(records) do if now - value.time > 15 or now < value.time then records[key] = nil end end
        nextPurge = now + 10
    end
    local pid = Read(bot, 'GetPlayerID')
    local targetID = Read(target, 'GetPlayerID')
    local ability = options.ability
    local name = Read(ability, 'GetName') or 'unspecified'
    local dimension = options.dimension or 'hard'
    local state = result.snapshot and result.snapshot[dimension] or nil
    local key = tostring(pid)..':'..tostring(targetID)..':'..name..':'..dimension
    local signature = result.decision..':'..result.reason..':'..tostring(state and state.active)
    local previous = records[key]
    local elapsed = previous and now - previous.time or math.huge
    -- 每个候选至多每 0.25 秒一次；相同状态每 2 秒一次，无逐帧输出。
    if previous and elapsed >= 0 and (elapsed < 0.25 or (signature == previous.signature and elapsed < 2)) then return end
    local budget = budgets[pid or -1]
    if budget == nil or math.floor(now) ~= budget.second then
        budget = { second = math.floor(now), count = 0, dropped = budget and budget.dropped or 0 }
        budgets[pid or -1] = budget
    end
    if budget.count >= 6 then budget.dropped = budget.dropped + 1; return end
    budget.count = budget.count + 1
    print('[BOT][ControlAdvice] revision=CONTROL-TRACE-R3 evidence=decision_only time='..Token(now)
        ..' pid='..Token(pid)..' target_pid='..Token(targetID)..' ability='..Token(name)
        ..' dimension='..dimension..' decision='..result.decision..' reason='..result.reason
        ..' purpose='..Token(options.purpose)..' target_valid='..Token(result.snapshot and result.snapshot.valid)
        ..' active='..Token(state and state.active)..' duration_unknown='..Token(state and state.unknown)
        ..' remaining='..Token(state and state.remaining)..' impact_delay='..Token(options.impactDelay or 0)
        ..' self_flight_remaining='..Token(result.selfFlightRemaining)
        ..' margin='..Token(options.margin or 0.1)..' cooldown='..Token(Read(ability, 'GetCooldownTimeRemaining'))
        ..' previous_observation_age='..Token(previous and elapsed)..' dropped='..budget.dropped)
    budget.dropped = 0
    records[key] = { signature = signature, time = now }
end

function Trace.CastFailure(bot, ability, state)
    if not Trace.ENABLED or not Watched(bot) then return end
    -- 仅失败边界打印施法者信息；不扫描目标，不把法力/冷却变化当作命中。
    print('[BOT][ControlCastFailure] revision=CONTROL-TRACE-R3 evidence=actor_snapshot time='..Token(DotaTime())
        ..' pid='..Token(Read(bot, 'GetPlayerID'))..' task='..Token(state and state.generation)
        ..' target_pid='..Token(state and state.targetID)..' ability='..Token(Read(ability, 'GetName'))
        ..' cooldown='..Token(Read(ability, 'GetCooldownTimeRemaining'))
        ..' castable='..Token(Read(ability, 'IsFullyCastable'))..' mana='..Token(Read(bot, 'GetMana'))
        ..' stunned='..Token(Read(bot, 'IsStunned'))..' silenced='..Token(Read(bot, 'IsSilenced'))
        ..' action='..Token(Read(bot, 'GetCurrentActionType'))..' phase='..Token(Read(ability, 'IsInAbilityPhase'))
        ..' issued='..Token(state and state.issuedAt)..' confirm_until='..Token(state and state.confirmUntil))
end

local finalBudgets = {}
function Trace.FinalOrder(bot, ability, branch, allowReason, target, witness, location, details)
    if not Trace.ENABLED or not Watched(bot) then return end
    local pid, now = Read(bot, 'GetPlayerID'), DotaTime()
    local key = pid or -1
    local budget = finalBudgets[key]
    if budget == nil or budget.second ~= math.floor(now) then
        budget = { second = math.floor(now), count = 0, sequence = budget and budget.sequence or 0,
            dropped = budget and budget.dropped or 0 }
        finalBudgets[key] = budget
    end
    budget.sequence = budget.sequence + 1
    if budget.count >= 8 then budget.dropped = budget.dropped + 1; return end
    budget.count = budget.count + 1
    -- 仅在原 Action 调用返回后记录；没有声称引擎已开始前摇或已命中。
    print('[BOT][ControlFinalOrder] revision=CONTROL-TRACE-R3 evidence=action_call_returned_not_hit time='..Token(now)
        ..' pid='..Token(pid)..' sequence='..budget.sequence..' ability='..Token(Read(ability, 'GetName'))
        ..' branch='..Token(branch)..' allow_reason='..Token(allowReason)
        ..' target_pid='..Token(Read(target, 'GetPlayerID'))..' witness_pid='..Token(Read(witness, 'GetPlayerID'))
        ..' cast_x='..Token(location and location.x)..' cast_y='..Token(location and location.y)
        ..' mode='..Token(Read(bot, 'GetActiveMode'))
        ..' action_method='..Token(details and details.method)
        ..' consider_branch='..Token(details and details.consider)
        ..' selection_age='..Token(details and details.age)
        ..' task_reason='..Token(details and details.context)..' dropped='..budget.dropped)
    budget.dropped = 0
end

local branches, bindings = {}, {}

function Trace.ClearBranch(name)
    if not Trace.ENABLED then return end
    local bot = GetBot()
    if not Watched(bot) then return end
    local found = branches[bot:GetPlayerID()]
    if found ~= nil then found[name] = nil end
end

function Trace.Branch(name, site)
    if not Trace.ENABLED then return end
    local bot = GetBot()
    if not Watched(bot) then return end
    local pid = bot:GetPlayerID()
    branches[pid] = branches[pid] or {}
    branches[pid][name] = { site = site, time = DotaTime() }
end

function Trace.Bind(key, name)
    if not Trace.ENABLED then return end
    local bot = GetBot()
    if not Watched(bot) then return end
    local pid = bot:GetPlayerID()
    bindings[pid] = bindings[pid] or {}
    -- 候选返回与赋值紧邻，按函数与结果变量绑定；不修改原返回值。
    bindings[pid][key] = branches[pid] and branches[pid][name] or nil
end

function Trace.FinalSite(bot, ability, site, method, argument, selectionKey, context)
    if method=='Action_UseAbilityOnEntity' then pcall(CounterplayTrace.Order,bot,ability,argument,site) end
    if not Trace.ENABLED or not Watched(bot) then return end
    local binding = bindings[bot:GetPlayerID()] and bindings[bot:GetPlayerID()][selectionKey or '']
    local age = binding and DotaTime() - binding.time or nil
    -- 延迟执行/共用执行器无法唯一对应当前候选时只给真实动作位置，不猜测分支。
    local selected = age ~= nil and age >= 0 and age <= 0.15 and binding.site or nil
    local location = method:find('OnLocation', 1, true) and argument or nil
    local target = method:find('OnEntity', 1, true) and argument or nil
    Trace.FinalOrder(bot, ability, site, selected and 'selected_consider_return' or 'action_site_only',
        target, nil, location, { method = method, consider = selected, age = selected and age or nil, context = context })
end

if Trace.ENABLED then
    print('[BOT][ControlTraceReady] revision=CONTROL-TRACE-R3 scope=all_real_heroes advice_limit_per_pid=6 final_limit_per_pid=8')
end
return Trace
