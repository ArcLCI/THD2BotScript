local Scheduler = {}

-- Bot 决策随引擎回调执行；此处只观察目标模式中的实际调用间隔。
-- 阶段 A 针对性复测期间临时开启；完成最终运行验收后恢复为 false。
Scheduler.DEBUG_OBJECTIVE_INTERVAL = false
local OBJECTIVE_DEBUG_LOG_INTERVAL = 5.0

local OBJECTIVE_MODES = {}
local function RegisterObjectiveMode(mode)
    if mode ~= nil then OBJECTIVE_MODES[mode] = true end
end
RegisterObjectiveMode(BOT_MODE_PUSH_TOWER_TOP)
RegisterObjectiveMode(BOT_MODE_PUSH_TOWER_MID)
RegisterObjectiveMode(BOT_MODE_PUSH_TOWER_BOT)
RegisterObjectiveMode(BOT_MODE_DEFEND_TOWER_TOP)
RegisterObjectiveMode(BOT_MODE_DEFEND_TOWER_MID)
RegisterObjectiveMode(BOT_MODE_DEFEND_TOWER_BOT)

function Scheduler.Now()
    return GameTime()
end

function Scheduler.GetPlayerId(bot)
    if bot == nil then return 0 end
    if bot.GetPlayerID ~= nil then
        local ok, playerId = pcall(function() return bot:GetPlayerID() end)
        if ok and playerId ~= nil and playerId >= 0 then return playerId end
    end
    if bot.entindex ~= nil then
        local ok, result = pcall(function() return bot:entindex() end)
        if ok and result ~= nil then return result end
    end
    return 0
end

function Scheduler.IsObjectiveMode(mode)
    return OBJECTIVE_MODES[mode] == true
end

local function GetTaskDebugState(bot, taskName)
	if bot.THDSchedulerTaskDebugState == nil then bot.THDSchedulerTaskDebugState = {} end
	local state = bot.THDSchedulerTaskDebugState[taskName]
	if state == nil then
		state = {
			inObjective = false,
			mode = nil,
			lastRun = nil,
			lastLog = -9999,
			intervalMin = nil,
			intervalMax = nil,
			intervalSum = 0,
			intervalSamples = 0,
		}
		bot.THDSchedulerTaskDebugState[taskName] = state
	end
	return state
end

local function ResetTaskIntervalWindow(state)
	state.intervalMin = nil
	state.intervalMax = nil
	state.intervalSum = 0
	state.intervalSamples = 0
end

-- 在进入实际决策时记样，configuredInterval 为 0 表示随引擎回调。
function Scheduler.ObserveTaskRun(bot, taskName, configuredInterval)
	if Scheduler.DEBUG_OBJECTIVE_INTERVAL ~= true or bot == nil then return false end
	taskName = taskName or 'unspecified'
	local mode = bot:GetActiveMode()
	local state = GetTaskDebugState(bot, taskName)
	local now = Scheduler.Now()

	if not Scheduler.IsObjectiveMode(mode) then
		state.inObjective = false
		state.mode = nil
		state.lastRun = nil
		ResetTaskIntervalWindow(state)
		return false
	end

	if not state.inObjective or state.mode ~= mode then
		state.inObjective = true
		state.mode = mode
		state.lastRun = now
		state.lastLog = now
		ResetTaskIntervalWindow(state)
		print(string.format('[BOT][Scheduler] schema=3 pid=%s action=task_enter task=%s mode=%s configured_interval=%.3f dota_time=%.2f game_time=%.2f',
			tostring(Scheduler.GetPlayerId(bot)), tostring(taskName), tostring(mode),
			configuredInterval or -1, DotaTime(), now))
		return true
	end

	if state.lastRun ~= nil then
		local interval = math.max(0, now - state.lastRun)
		state.intervalMin = state.intervalMin == nil and interval or math.min(state.intervalMin, interval)
		state.intervalMax = state.intervalMax == nil and interval or math.max(state.intervalMax, interval)
		state.intervalSum = state.intervalSum + interval
		state.intervalSamples = state.intervalSamples + 1
	end
	state.lastRun = now

	if state.intervalSamples > 0 and now - state.lastLog >= OBJECTIVE_DEBUG_LOG_INTERVAL then
		print(string.format('[BOT][Scheduler] schema=3 pid=%s action=task_cadence task=%s mode=%s configured_interval=%.3f observed_min=%.3f observed_avg=%.3f observed_max=%.3f samples=%d dota_time=%.2f game_time=%.2f',
			tostring(Scheduler.GetPlayerId(bot)), tostring(taskName), tostring(mode),
			configuredInterval or -1, state.intervalMin,
			state.intervalSum / state.intervalSamples, state.intervalMax,
			state.intervalSamples, DotaTime(), now))
		state.lastLog = now
		ResetTaskIntervalWindow(state)
	end
	return true
end

return Scheduler
