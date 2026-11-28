local M = {}
local nextPoll = {}
local prefix = '[THDAvoidanceZones] '

local function SourceName(handle, getter)
	if handle == nil then return 'nil' end
	local ok, name = pcall(function() return handle[getter](handle) end)
	if not ok or type(name) ~= 'string' or name == '' then return '<unavailable>' end
	return name
end

local function Describe(rows, bot, pid)
	-- 引擎的区域键可能从 0 开始，逐个读取实际返回的键，避免 Lua 长度运算漏掉第一条。
	local keys = {}
	for key in pairs(rows) do keys[#keys+1] = key end
	table.sort(keys)
	local header = string.format('pid=%d team=%d hero=%s rows=%d time=%.2f',
		pid, bot:GetTeam(), bot:GetUnitName(), #keys, DotaTime())
	print(prefix .. header)
	local preview = {header}
	for i, key in ipairs(keys) do
		local row = rows[key]
		local pos = row.location
		local line = string.format('zone[%s] location=(%.1f, %.1f, %.1f) radius=%.1f playerid=%s caster=%s ability=%s',
			tostring(key), pos.x, pos.y, pos.z, row.radius, tostring(row.playerid),
			SourceName(row.caster, 'GetUnitName'), SourceName(row.ability, 'GetName'))
		print(prefix .. line)
		if i <= 3 then preview[#preview+1] = line end
	end
	if #keys > 3 then preview[#preview+1] = '其余区域见服务端日志。' end
	return table.concat(preview, '\n')
end

function M.Poll(bot)
	local take, reply = _G.__THDTakeZoneProbeR25, _G.__THDReplyZoneProbeR25
	if bot == nil or type(take) ~= 'function' or type(reply) ~= 'function' then return end
	local pid = bot:GetPlayerID()
	local now = RealTime()
	if nextPoll[pid] and now < nextPoll[pid] and nextPoll[pid] - now <= 0.25 then return end
	nextPoll[pid] = now + 0.25
	-- 没有房主请求时桥接只返回 nil，不枚举区域。旧插件没有此入口。
	local rows = take(pid)
	if rows == nil then return end
	local ok, text = pcall(Describe, rows, bot, pid)
	if not ok then
		print(prefix .. 'readback_failed pid=' .. pid .. ' ' .. tostring(text))
		text = '!readback_failed'
	end
	reply(pid, text)
end

return M
