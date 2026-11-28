local CandidateDebug = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_candidate_debug')
local Timer = {}

local cacheStore = {}

function Timer.Now()
    return GameTime()
end

function Timer.Set(key, value)
    cacheStore[key] = {
        value = value,
        time = Timer.Now(),
    }
end

function Timer.Get(key, interval)
    local entry = cacheStore[key]
    if entry == nil then
        return nil
    end

    if Timer.Now() - entry.time <= interval then
        return entry.value
    end

    return nil
end

function Timer.GetOrCompute(key, interval, computeFn)
    local cachedValue = Timer.Get(key, interval)
    if cachedValue ~= nil then
        if type(key) == 'string' and key:sub(1, 13) == 'DefendDesire-' then
            CandidateDebug.CacheHit(cacheStore[key], Timer.Now() - cacheStore[key].time, 'timer:' .. key)
        end
        return cachedValue
    end

    local computedValue = computeFn()
    Timer.Set(key, computedValue)
    if type(key) == 'string' and key:sub(1, 13) == 'DefendDesire-' then CandidateDebug.SaveCache(cacheStore[key]) end
    return computedValue
end

function Timer.GetPlayerId(bot)
    if bot == nil then
        return 0
    end

    local playerId = bot:GetPlayerID()
    if playerId == nil or playerId < 0 then
        return 0
    end

    return playerId
end

function Timer.GetBotLaneKey(prefix, bot, lane)
    return prefix .. '-' .. tostring(Timer.GetPlayerId(bot)) .. '-' .. tostring(lane)
end

function Timer.GetOrComputeBotLane(prefix, bot, lane, interval, computeFn)
    return Timer.GetOrCompute(Timer.GetBotLaneKey(prefix, bot, lane), interval, computeFn)
end

function Timer.RoundLocationKey(vLoc, bucketSize)
    if bucketSize == nil then
        bucketSize = 500
    end

    local roundedX = math.floor(vLoc.x / bucketSize + 0.5) * bucketSize
    local roundedY = math.floor(vLoc.y / bucketSize + 0.5) * bucketSize
    return tostring(roundedX) .. '-' .. tostring(roundedY)
end

return Timer
