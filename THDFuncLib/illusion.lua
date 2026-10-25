-- Bot 侧幻象观察：未知不等于真身；敌方绝不调用 IsIllusion。
local I = {}
local observations = setmetatable({}, {__mode = 'k'})

local function Read(unit, method, fallback, ...)
	if unit == nil or type(unit[method]) ~= 'function' then return fallback end
	local ok, value = pcall(unit[method], unit, ...)
	if ok and value ~= nil then return value end
	return fallback
end

function I.Observe(unit)
	if unit == nil or Read(unit, 'IsNull', true) then return nil, 'invalid' end
	if not Read(unit, 'CanBeSeen', false) then
		observations[unit] = nil
		return nil, 'unseen'
	end
	local team, unitTeam = GetTeam(), Read(unit, 'GetTeam', -1)
	local now = GameTime()
	local cached = observations[unit]
	-- 仅同一帧复用，禁止把不可见/等级/存活的暂时结果永久写到单位上。
	if cached and cached.at == now and cached.team == team and cached.unitTeam == unitTeam then
		return cached.value, cached.reason
	end
	local value, reason = nil, 'unknown'
	if unitTeam == team then
		value, reason = Read(unit, 'IsIllusion', nil), 'ally_native'
	elseif Read(unit, 'HasModifier', false, 'modifier_illusion')
		or Read(unit, 'HasModifier', false, 'modifier_flandre01_illusion_model') then
		value, reason = true, 'visible_modifier'
	elseif not Read(unit, 'IsHero', false) then
		value, reason = false, 'non_hero'
	elseif unitTeam == GetOpposingTeam() then
		local player = Read(unit, 'GetPlayerID', -1)
		if player >= 0 then
			local okAlive, alive = pcall(IsHeroAlive, player)
			local okLevel, level = pcall(GetHeroLevel, player)
			local unitLevel = Read(unit, 'GetLevel', 0)
			if okAlive and alive == false then
				value, reason = true, 'owner_dead'
			elseif okLevel and type(level) == 'number' and unitLevel > 0 and level > unitLevel then
				value, reason = true, 'lower_level_copy'
			end
		end
	end
	observations[unit] = {at = now, team = team, unitTeam = unitTeam, value = value, reason = reason}
	return value, reason
end

function I.IsSuspected(unit)
	return I.Observe(unit) == true
end

function I.IsEnemyHeroCandidate(bot, unit, allowIllusions)
	return bot ~= nil and unit ~= nil and not Read(unit, 'IsNull', true)
		and Read(unit, 'CanBeSeen', false) and Read(unit, 'IsAlive', false)
		and Read(unit, 'IsHero', false) and Read(unit, 'GetTeam', -1) == GetOpposingTeam()
		and (allowIllusions == true or not I.IsSuspected(unit))
end

-- 只用于进攻计数/选目标；不改原始威胁列表，幻象仍能伤人和堵路。
function I.FilterEnemies(bot, units, allowIllusions)
	local result = {}
	for _, unit in ipairs(units or {}) do
		if I.IsEnemyHeroCandidate(bot, unit, allowIllusions) then result[#result + 1] = unit end
	end
	return result
end

return I
