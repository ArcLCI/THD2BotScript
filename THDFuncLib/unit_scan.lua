local Scan = {}
local INTERVAL = 0.20
local drops = setmetatable({}, {__mode="k"})
local snapshots = setmetatable({}, {__mode='k'})

-- 全图枚举只缓存候选句柄。以观察 Bot 和列表类型分开保存，空列表也占用刷新窗口。
local function Snapshot(listType)
    local observer, now = GetBot() or GetTeam(), GameTime()
    local cache = snapshots[observer]
    if not cache then cache = {}; snapshots[observer] = cache end
    local entry = cache[listType]
    if not entry or now < entry.at or now - entry.at >= INTERVAL then
        entry = {at = now, units = GetUnitList(listType) or {}}
        cache[listType] = entry
    end
    return entry
end

local function Live(unit, listType, team)
    if unit:IsNull() then return false end
    -- 已知敌方建筑的位置仍可用于塔区安全检查，攻击许可由调用者复核。
    if listType ~= UNIT_LIST_ENEMY_BUILDINGS and not unit:CanBeSeen() then return false end
    if not unit:IsAlive() then return false end
    if listType == UNIT_LIST_ALL then return true end
    local allied = listType == UNIT_LIST_ALLIES or listType == UNIT_LIST_ALLIED_HEROES
        or listType == UNIT_LIST_ALLIED_CREEPS or listType == UNIT_LIST_ALLIED_WARDS
        or listType == UNIT_LIST_ALLIED_BUILDINGS or listType == UNIT_LIST_ALLIED_OTHER
    if listType == UNIT_LIST_NEUTRAL_CREEPS then return unit:GetTeam() == TEAM_NEUTRAL end
    return allied == (unit:GetTeam() == team)
end

-- 召唤物按名称收窄一次；后续回调只需复核少量候选。
function Scan.Units(listType, name)
    local entry = Snapshot(listType)
    local candidates = entry.units
    if name then
        entry.named = entry.named or {}
        candidates = entry.named[name]
        if not candidates then
            candidates = {}
            for _, unit in pairs(entry.units) do
                if not unit:IsNull() and unit:CanBeSeen() and unit:GetUnitName() == name then
                    candidates[#candidates + 1] = unit
                end
            end
            entry.named[name] = candidates
        end
    end
    local visible = {}
    local team = GetTeam()
    for _, unit in pairs(candidates) do
        if Live(unit, listType, team) then
            visible[#visible + 1] = unit
        end
    end
    return visible
end

-- 大半径空间筛选也只在扫描窗口内做一次，回调间只复核已入围的单位。
function Scan.Nearby(center, listType, radius)
    local entry, team = Snapshot(listType), GetTeam()
    entry.near = entry.near or {}
    local ranges = entry.near[center]
    if not ranges then ranges = {}; entry.near[center] = ranges end
    local saved = ranges[radius]
    if not saved then
        saved = {}
        for _, unit in pairs(entry.units) do
            if Live(unit, listType, team) and GetUnitToUnitDistance(center, unit) <= radius then
                saved[#saved + 1] = unit
            end
        end
        ranges[radius] = saved
    end
    local units = {}
    for _, unit in ipairs(saved) do
        if Live(unit, listType, team) and GetUnitToUnitDistance(center, unit) <= radius then
            units[#units + 1] = unit
        end
    end
    return units
end

-- 地面物品全图枚举按 Bot 共享；追踪一个既有掉落物时直接按句柄查找。
function Scan.Drops(bot)
    local now = GameTime()
    local entry = drops[bot]
    if not entry or now < entry.at or now - entry.at >= 0.25 then
        entry = {at=now, list=GetDroppedItemList() or {}, byItem={}}
        for _, drop in pairs(entry.list) do
            if drop.item then entry.byItem[drop.item] = drop end
        end
        drops[bot] = entry
    end
    return entry
end

return Scan
