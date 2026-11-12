-- 只读控制信息服务：不排序技能、不持有目标、不提交或取消动作。
local Control = {}
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local SelfFlight = require(GetScriptDirectory()..'/THDFuncLib/self_control_flight')
local Clown = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/clown_avoidance')

-- 仅收录已核对机制的状态；未知自定义控制由原生状态查询兜底。
local Modifiers = {
	stun = { 'modifier_stunned', 'modifier_stunsystem_pause',
		'modifier_item_pocket_watch_pause', 'modifier_sakuya_pause_unit',
		-- 华扇神愤鬼威：KV明确STUNNED，读取实际石化余量并与其他眩晕取最大。
		'modifier_stone_gaze_stone_datadriven',
		-- abilityletty.lua / abilitysanae.lua：对目标施加的眩晕状态。
		'modifier_ability_thdots_letty02_debuff',
		'modifier_ability_thdots_sanae_lyz_kyou', 'modifier_ability_thdots_Jyoon_2_stunned' },
	hex = { 'modifier_item_yukkuri_stick_debuff' },
	root = {
		-- 对应技能 Lua/KV 均直接声明 ROOTED；读取实际剩余时间，不重复算抗性。
		'modifier_ability_thdots_daiyousei02_rooted', 'modifier_suwako01',
		'modifier_ability_thdots_yamameEx_debuff_wanbaochui_rooted',
		'modifier_ability_thdots_yamame04_rooted', 'modifier_ability_thdotsr_star02_curse',
		'modifier_ability_thdots_Jyoon_2_rooted',
		'modifier_shizuha01', 'modifier_patchouli_wood_earth_root',
	},
	silence = { 'modifier_sliencesystem_silence', 'modifier_item_yukkuri_stick_debuff',
		'modifier_item_pomojinlingli_silence',
		'modifier_ability_thdots_sanae_lyz_kiti',
		-- 女苑/妖梦 Lua 和露娜萨 KV 的敌方沉默；不包含自身施法锁。
		'modifier_ability_thdots_Jyoon_2_silence', 'modifier_ability_thdots_youmu2_02_debuff',
		'modifier_lunasa04', 'modifier_lunasa01', 'modifier_mystia01', 'modifier_mystia02',
		'modifier_patchouli_water_water_debuff', 'modifier_ability_dota2x_reimu03_enemy' },
	-- 庭师遗册与幽魂/变形均限制攻击，不能把单纯定身当作缴械覆盖。
	disarm = { 'modifier_item_heavens_halberd_datadriven_disarm',
		'modifier_item_three_dimension_debuff', 'modifier_item_yukkuri_stick_debuff' },
}
local Flags = { stun = 'IsStunned', hex = 'IsHexed', root = 'IsRooted', silence = 'IsSilenced', disarm = 'IsDisarmed' }
-- 游戏用自晕模拟不可取消前摇，不能据此等待接控；只登记已核对的专用标记。
local CastLocks = { 'modifier_ability_thdots_nitori02' }
local Dimensions = {
	hard = { 'stun', 'hex' },
	movement = { 'stun', 'root' }, -- 变形仍可移动，不能当作定身。
	casting = { 'stun', 'hex', 'silence' },
	attacking = { 'stun', 'hex', 'disarm' },
}

local function Read(unit, method, ...)
	if unit == nil then return nil end
	local args = { ... }
	local ok, value = pcall(function()
		if unit[method] == nil then return nil end
		return unit[method](unit, unpack(args))
	end)
	if ok then return value end
	return nil
end

local function IsDuration(value)
	return type(value) == 'number' and value == value and value >= 0 and value < math.huge
end

function Control.Query(target, movementSources)
	local result = { valid = false, kinds = {} }
	-- 可见性检查失败不等价于“没有控制”，也不继续读取敌方状态。
	if Read(target, 'IsNull') ~= false or Read(target, 'CanBeSeen') ~= true
		or Read(target, 'IsAlive') ~= true then return result end
	result.valid = true
	result.castLocked = false
	local sources = movementSources and {} or nil
	for _, name in ipairs(CastLocks) do
		if Read(target, 'HasModifier', name) == true then result.castLocked = true end
	end
	for kind, names in pairs(Modifiers) do
		local flag = Read(target, Flags[kind])
		-- 仅排除施法锁导致的原生布尔兜底；下方仍独立读取真正的控制 Modifier。
		-- 因而施法锁与外来眩晕同时存在时，已识别的外来控制仍参与接控。
		if kind == 'stun' and result.castLocked then flag = false end
		local state = { active = flag == true, remaining = 0, unknown = flag == nil }
		local timed = false
		for _, name in ipairs(names) do
			local present = Read(target, 'HasModifier', name)
			if present == true then
				state.active = true
				local index = Read(target, 'GetModifierByName', name)
				local duration = nil
				if type(index) == 'number' and index >= 0 then
					duration = Read(target, 'GetModifierRemainingDuration', index)
				end
				if IsDuration(duration) then
					state.remaining = math.max(state.remaining, duration)
					timed = true
					-- 只在调用方需要时读取已识别定身或眩晕的实际来源。
					if sources and duration > 0 and (kind == 'stun' or kind == 'root') then
						local ability = Read(target, 'GetModifierSourceAbility', index)
						local caster = Read(ability, 'IsNull') == false and Read(ability, 'GetCaster')
						if caster then sources[caster] = math.max(sources[caster] or 0, duration) end
					end
				else
					state.unknown = true -- 无期限、隐藏或读取失败都不能解释为零。
				end
			elseif present == nil then
				state.unknown = true
			end
		end
		if state.active and not timed then state.unknown = true end
		result.kinds[kind] = state
	end
	for dimension, kinds in pairs(Dimensions) do
		local state = { active = false, remaining = 0, unknown = false }
		for _, kind in ipairs(kinds) do
			local source = result.kinds[kind]
			state.active = state.active or source.active
			state.unknown = state.unknown or source.unknown
			state.remaining = math.max(state.remaining, source.remaining)
		end
		result[dimension] = state
	end
	result.movementSources = sources
	return result
end

local function Evaluate(target, options)
	options = options or {}
	local snapshot = Control.Query(target)
	local result = { decision = 'UNKNOWN', reason = 'target_unavailable', snapshot = snapshot }
	if not snapshot.valid then return result end
	local dimension = options.dimension or 'hard'
	if Dimensions[dimension] == nil then result.reason = 'unsupported_dimension'; return result end
	local state = snapshot[dimension]
	-- 是否属于击杀、救命或打断由英雄决定；建议不能推翻其战术判断。
	if options.purpose == 'kill' or options.purpose == 'emergency' or options.purpose == 'interrupt' then
		result.decision = 'ALLOW'; result.reason = 'hero_override'; return result
	end
	local delay = options.impactDelay or 0
	local margin = options.margin or 0.1
	if not IsDuration(delay) or not IsDuration(margin) then
		result.reason = 'invalid_timing'; return result
	end
	result.remaining = state.remaining
	if state.unknown then result.reason = 'duration_unknown'; return result end
	result.recheckAfter = math.max(0, state.remaining - delay - margin)
	if result.recheckAfter > 0 then
		result.decision = 'DEFER'; result.reason = 'covered_at_impact'
	else
		result.decision = 'ALLOW'; result.reason = 'chain_window'
	end
	return result
end

function Control.Evaluate(target, options)
	local result = Evaluate(target, options)
	-- 仅显式接入的普通候选考虑自身在途控制；英雄紧急用途仍拥有决策权。
	if result.decision == 'ALLOW' and result.reason == 'chain_window' and options and options.selfFlight then
		local blocked, reason, remaining = SelfFlight.Blocks(GetBot(), target, options.impactDelay or 0, options.margin or 0.1)
		if blocked then
			result.decision, result.reason = 'DEFER', reason
			result.selfFlightRemaining = remaining
		end
	end
	-- 仅现有调用者提供技能时计算R耗蓝惩罚；英雄明确的紧急/击杀/打断用途仍优先。
	if result.decision=='ALLOW' and options and options.ability
	and not Clown.CastAllowed(GetBot(),options.ability,options.purpose) then
		result.decision='DEFER';result.reason='clown04_mana_penalty'
	end
	if Trace.ENABLED then pcall(Trace.Decision, target, options or {}, result) end
	return result
end

return Control
