-- 供固定 7.38 原生 TeleportScroll 候选调用；只作准入和已发单保护，不下任何动作。
local E = {}
local TP = require(GetScriptDirectory()..'/THDFuncLib/modes/retreat/retreat_tp')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local CombatPower = require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local REVISION = 'TP-RETREAT-ENTRY-R1'
local FOUNTAIN_TARGET_RADIUS = 1200
local TP_SLOTS = {5, 4, 3, 2, 1, 0, 15, 16}

local function GetTPItem(bot)
	-- 与 generic 保持相同的活跃槽位覆盖，执行复核直接读取当前物品句柄。
	for _, slot in ipairs(TP_SLOTS) do
		local item = bot:GetItemInSlot(slot)
		if item ~= nil and not item:IsNull() and item:GetName() == 'item_tpscroll' then return item end
	end
	return nil
end

local function Reply(status, reason)
	return 'TPR1|'..status..'|'..reason..'|'..string.format('%.3f', DotaTime())
end

local function Observe(bot, phase, sequence, owner, status, reason)
	local now, old = DotaTime(), bot.THD_NativeRetreatTPLog
	local key = status..':'..reason
	if phase == 'score' and old and old.key == key and now >= old.at and now - old.at < 2 then return end
	bot.THD_NativeRetreatTPLog = {key=key, at=now}
	local state = bot.THD_RetreatTP
	print(string.format('[BOT][RetreatTP] revision=%s event=decision source=native_teleport_scroll pid=%d native_owner=%s sequence=%s phase=%s verdict=%s reason=%s time=%.3f hp=%.3f mp=%.3f distance=%.1f retreat_age=%.3f safe_age=%.3f',
		REVISION, bot:GetPlayerID(), owner, sequence, phase, status, reason, now,
		bot:GetHealth()/math.max(1, bot:GetMaxHealth()), bot:GetMana()/math.max(1, bot:GetMaxMana()), bot:DistanceFromFountain(),
		state and now-state.retreatSince or 0, state and state.safeSince and now-state.safeSince or 0))
end

local function Consider(bot, item)
	-- 沿用 generic 回泉分支已有的保护和外围门槛；不借机调整场景阈值。
	if bot:IsMuted() or bot:IsHexed() or bot:IsStunned() or bot:IsInvulnerable()
	or bot:IsRooted() or bot:HasModifier('modifier_teleporting')
	or Actions.Protected(bot) then
		TP.Reset(bot)
		return nil, 'protected_or_unavailable'
	end
	if J.IsRoshanCommitmentActive(bot) and GetUnitToLocationDistance(bot, J.GetCurrentRoshanLocation()) <= 2800 then
		TP.Reset(bot)
		return nil, 'roshan_commitment'
	end
	if bot:GetHealth() < 240 then
		local damage = J.GetAttackProjectileDamageByRange(bot, 1600) * 2
		if bot:GetHealth() < CombatPower.EstimateIncomingDamage(bot, damage, DAMAGE_TYPE_PHYSICAL, math.huge) then
			TP.Reset(bot)
			return nil, 'lethal_attack_projectile'
		end
	end
	if bot.healInBase or #bot:GetNearbyTowers(888, true) > 0 then
		TP.Reset(bot)
		return nil, 'healing_or_near_tower'
	end
	local mode = bot:GetActiveMode()
	local retreating = J.IsRetreating(bot)
		and (mode ~= BOT_MODE_RETREAT or bot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE or J.IsSeriouslyRetreating(bot))
		and bot:GetLevel() >= 3
	local minDistance = 5500
	if bot:GetLevel() > 12 and bot:DistanceFromFountain() < 600 then minDistance = minDistance + 600 end
	return TP.Consider(bot, item, retreating, minDistance)
end

local function Evaluate(bot, request)
	local phase, sequence, owner, x, y, z = string.match(request,
		'^TPR1 (%a+) (%d+) (%d+) ([-+%d.eE]+) ([-+%d.eE]+) ([-+%d.eE]+)$')
	x, y, z = tonumber(x), tonumber(y), tonumber(z)
	if phase == nil or x == nil or y == nil or z == nil
	or (phase ~= 'score' and phase ~= 'execute' and phase ~= 'submitted') then
		return Reply('deny', 'invalid_request')
	end
	if bot == nil or bot:IsNull() or not bot:IsAlive() or not bot:IsHero() or bot:IsIllusion() then
		return Reply('deny', 'unit_unavailable')
	end
	if not bot.THD_NativeRetreatTPEntrySeen then
		bot.THD_NativeRetreatTPEntrySeen = true
		print(string.format('[BOT][RetreatTP] revision=%s event=entry pid=%d hero=%s native_owner=%s time=%.3f evidence=callback_reached',
			REVISION, bot:GetPlayerID(), bot:GetUnitName(), owner, DotaTime()))
	end
	if phase == 'submitted' then
		-- 原生队列提交已经返回，才建立与 Lua TP 相同的启动保护；不重新判定并打断读条。
		local decision = bot.THD_NativeRetreatTPDecision
		if decision and decision.sequence == sequence and decision.status == 'allow' then
			local item = GetTPItem(bot)
			if item == nil then return Reply('deny', 'tp_item_missing') end
			Actions.Protect(bot, item, 0.4)
			Actions.NoteIssued(bot, 'ability', nil, Vector(x, y, z))
			return Reply('submitted', decision.reason)
		end
		return Reply('pass', 'other_tp_route')
	end
	-- 包括非回泉TP：已提交的拉尔瓦Q/落地衔接不能在路由pass之前被TP覆盖。
	if Actions.LarvaProtected(bot) then return Reply('deny', 'larva_lifecycle') end
	local mode = bot:GetActiveMode()
	local homeTarget = J.GetLocationToLocationDistance(Vector(x, y, z), J.GetTeamFountain()) <= FOUNTAIN_TARGET_RADIUS
	local returning = homeTarget and (mode == BOT_MODE_RETREAT or J.IsRetreating(bot))
	if not returning then
		TP.Reset(bot)
		bot.THD_NativeRetreatTPDecision = {sequence=sequence, status='pass', reason='other_tp_route'}
		Observe(bot, phase, sequence, owner, 'pass', 'other_tp_route')
		return Reply('pass', 'other_tp_route')
	end
	local item = GetTPItem(bot)
	if item == nil then return Reply('deny', 'tp_item_missing') end
	if not item:IsFullyCastable() then return Reply('deny', 'tp_not_castable') end
	local motive, rejection = Consider(bot, item)
	local status, reason = motive ~= nil and 'allow' or 'deny', motive or rejection
	bot.THD_NativeRetreatTPDecision = {sequence=sequence, status=status, reason=reason}
	Observe(bot, phase, sequence, owner, status, reason)
	return Reply(status, reason)
end

function E.Think(bot, request)
	local ok, response = pcall(Evaluate, bot, request)
	if ok then return response end
	-- 只拒绝当前 TP 候选；不清动作，不中断英雄已有前摇或持续施法。
	local now = DotaTime()
	if bot == nil or bot:IsNull() or now - (bot.THD_NativeRetreatTPErrorAt or -90) >= 2 then
		if bot ~= nil and not bot:IsNull() then bot.THD_NativeRetreatTPErrorAt = now end
		print('[BOT][RetreatTP] revision='..REVISION..' event=callback_error detail='..tostring(response))
	end
	return Reply('deny', 'lua_callback_error')
end

return E
