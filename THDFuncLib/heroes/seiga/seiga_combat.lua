local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Profile = require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Lanes = require(GetScriptDirectory()..'/THDFuncLib/modes/laning/lane_assignment')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Space = require(GetScriptDirectory()..'/THDFuncLib/heroes/seiga/seiga_space')
local Distance = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry').Distance

local C = {}
local R = 'ability_thdots_seiga04'
local Q_CASTER = 'modifier_ability_thdots_seiga01_caster'
local Q_ALLY = 'modifier_ability_thdots_seiga01_target'
local W_BUFF = 'modifier_ability_thdots_seiga02'
local E_DEBUFF = 'modifier_ability_thdots_seiga03_debuff'
local START_GRACE = 0.35

local function Issue(bot, ability, target, location, reason)
	local margin = math.max(0, ability:GetCastPoint()) + START_GRACE
	Actions.Protect(bot, ability, margin)
	if location then
		bot:Action_UseAbilityOnLocation(ability, location)
	else
		bot:Action_UseAbilityOnEntity(ability, target)
	end
	Actions.NoteIssued(bot, 'ability', target, location)
	if Trace.ENABLED then
		pcall(Trace.FinalSite, bot, ability, 'seiga_combat.lua:'..reason,
			location and 'Action_UseAbilityOnLocation' or 'Action_UseAbilityOnEntity', location or target, nil, reason)
	end
	return true
end

local function TraceRecall(bot, state, event, reason)
	if not Trace.ENABLED then return end
	print(string.format('[BOT][SeigaRecall] revision=SEIGA-RECEIPTS-R1 event=%s time=%.3f pid=%d target_pid=%d issued_at=%.3f pending_until=%.3f phase=%s reason=%s cast_point=%.3f channel_time=%.3f cast_range=%d target_distance=%.1f mode=%s action=%s',
		event, DotaTime(), bot:GetPlayerID(), state.targetPid or -1, state.issuedAt or -1,
		state.untilAt, state.phase or 'pending', reason or 'none', state.castPoint or -1, state.channelTime or -1,
		state.castRange or -1, state.targetDistance or -1, tostring(bot:GetActiveMode()), tostring(bot:GetCurrentActionType())))
end

local function ValidRecallTarget(bot, ally)
	return ally ~= bot and Space.Ally(bot, ally) and not ally:IsInvulnerable()
		and not ally:IsChanneling() and not ally:HasModifier('modifier_teleporting')
		and not Space.NoDisplacement(ally)
end

local function RecallLandingSafe(bot, ally, space)
	local origin = bot:GetLocation()
	local landing = Space.Toward(origin, ally:GetLocation(), 150)
	return Space.SafePoint(space, origin, 650) and Space.SafePoint(space, landing, 650)
end

-- 按当前可见追击和飞行弹道估算引导窗，敌方伤害记录不在 Bot 查询权限内。
local function RecallPressure(ally, space, window)
	local damage, strength, witness = 0, 0, nil
	local allyLocation = ally:GetLocation()
	for _, enemy in ipairs(space.enemies) do
		local distance = GetUnitToUnitDistance(enemy, ally)
		local range = enemy:GetAttackRange()
		if distance <= math.max(800, range + 150) and not enemy:IsDisarmed() and not enemy:IsStunned() then
			local projected = enemy:GetExtrapolatedLocation(0.5)
			local closing = projected and Distance(projected, allyLocation) < distance - 35
			if (enemy:GetAttackTarget() == ally and (distance <= range+120 or closing))
				or (closing and ally:WasRecentlyDamagedByHero(enemy, 1.5)) then
				local contact = math.max(0, distance-range) / math.max(1, enemy:GetCurrentMovementSpeed())
				local hit = ally:GetActualIncomingDamage(enemy:GetAttackDamage(), DAMAGE_TYPE_PHYSICAL)
				local rate = hit / math.max(0.25, enemy:GetSecondsPerAttack())
				damage = damage + math.max(0, window-contact) * rate
				if rate > strength then strength, witness = rate, enemy end
			end
		end
	end
	for _, projectile in ipairs(ally:GetIncomingTrackingProjectiles() or {}) do
		local source = projectile.caster
		if Space.Visible(source) and source:GetTeam() ~= ally:GetTeam() then
			local ability = projectile.ability
			local hit = 0
			if projectile.is_attack then
				hit = ally:GetActualIncomingDamage(source:GetAttackDamage(), DAMAGE_TYPE_PHYSICAL)
			elseif ability and not ability:IsNull() then
				local kind = ability:GetDamageType()
				if kind == DAMAGE_TYPE_MAGICAL or kind == DAMAGE_TYPE_PHYSICAL or kind == DAMAGE_TYPE_PURE then
					hit = ally:GetActualIncomingDamage(ability:GetAbilityDamage(), kind)
				end
			end
			damage = damage + hit
			if witness == nil or hit > strength then strength, witness = hit, source end
		end
	end
	return damage, witness
end

local function HumanFleeing(ally, witness)
	if ally:IsStunned() or ally:IsHexed() then return true end
	local projected = ally:GetExtrapolatedLocation(0.5)
	return projected ~= nil and GetUnitToLocationDistance(witness, projected) >= GetUnitToUnitDistance(ally, witness) + 50
end

function C.TryRecall(bot)
	local recall = bot:GetAbilityByName(R)
	if not J.CanCastAbility(recall) then return false end
	local space
	local castPoint = math.max(0, recall:GetCastPoint())
	local channelTime = recall:GetChannelTime()
	local window = castPoint + channelTime
	local best, score
	for _, ally in ipairs(Space.Allies(bot)) do
		local isBot = Space.IsBot(ally)
		local health = ally:GetHealth()
		local fraction = health / ally:GetMaxHealth()
		if fraction <= (isBot and 0.40 or 0.25) and GetUnitToUnitDistance(bot, ally) >= 500
			and ValidRecallTarget(bot, ally) and ally:WasRecentlyDamagedByAnyHero(1.5) then
			space = space or Space.Read(bot)
			local incoming, witness = RecallPressure(ally, space, window)
			if witness and incoming < health and (isBot or HumanFleeing(ally, witness))
				and RecallLandingSafe(bot, ally, space) then
				local priority = incoming/health + (1-fraction)
				if score == nil or priority > score then best, score = ally, priority end
			end
		end
	end
	if best == nil then return false end
	local now = DotaTime()
	local state = {target=best, untilAt=now+castPoint+START_GRACE}
	if Trace.ENABLED then
		state.issuedAt, state.targetPid, state.phase = now, best:GetPlayerID(), 'pending'
		state.castPoint, state.channelTime = castPoint, channelTime
		state.castRange, state.targetDistance = recall:GetCastRange(), GetUnitToUnitDistance(bot, best)
	end
	bot.THD_SeigaRecall = state
	Issue(bot, recall, best, nil, 'recall')
	TraceRecall(bot, state, 'issued')
	return true
end

function C.RecallProtected(bot)
	if bot == nil or bot:GetUnitName() ~= 'npc_dota_hero_grimstroke' then return false end
	local state = bot.THD_SeigaRecall
	local recall = bot:GetAbilityByName(R)
	local alive = bot:IsAlive()
	if alive and recall then
		local phase
		if recall:IsInAbilityPhase() then phase = 'ability_phase'
		elseif recall:IsChanneling() then phase = 'channeling' end
		if phase then
			-- Bot 只记录观察到的阶段，实际开始和结束由服务端确认。
			if Trace.ENABLED and state and state.phase ~= phase then
				state.phase = phase
				TraceRecall(bot, state, 'phase_observed')
			end
			return true
		end
		if state and DotaTime() < state.untilAt then return true end
	end
	if state and Trace.ENABLED then
		local reason = 'start_unconfirmed'
		if not alive then reason = 'caster_dead'
		elseif not recall then reason = 'ability_missing'
		elseif state.phase == 'channeling' then reason = 'channel_no_longer_observed'
		elseif state.phase == 'ability_phase' then reason = 'phase_no_longer_observed' end
		TraceRecall(bot, state, 'protection_released', reason)
	end
	bot.THD_SeigaRecall = nil
	return false
end

function C.RecallThink(bot)
	local state = bot.THD_SeigaRecall
	if state == nil or DotaTime() < (state.nextCheck or -90) then return end
	state.nextCheck = DotaTime()+0.2
	local targetValid = ValidRecallTarget(bot, state.target)
	if targetValid and RecallLandingSafe(bot, state.target, Space.Read(bot)) then return end
	local recall = bot:GetAbilityByName(R)
	local protection = bot.THD_ActionProtection
	-- 只取消自己的召回订单，保留其他入口已经接管的动作。
	if recall and (recall:IsInAbilityPhase() or recall:IsChanneling()
		or (protection and protection.ability == recall and bot:GetCurrentActionType() == BOT_ACTION_TYPE_USE_ABILITY)) then
		TraceRecall(bot, state, 'cancel_order', targetValid and 'landing_unsafe' or 'target_invalid')
		bot:Action_ClearActions(true)
		if protection and protection.ability == recall then bot.THD_ActionProtection = nil end
		bot.THD_SeigaRecall = nil
	end
end

local function Retreating(ally)
	if not Space.IsBot(ally) then return false end
	local mode = ally:GetActiveMode()
	return mode == BOT_MODE_RETREAT or mode == BOT_MODE_EVASIVE_MANEUVERS
end

local function CanAttack(ally)
	return not (ally:IsDisarmed() or ally:IsStunned() or ally:IsHexed() or ally:IsCastingAbility()
		or ally:IsChanneling() or Retreating(ally))
end

local function CurrentAttack(ally)
	if not CanAttack(ally) then return nil end
	local target = ally:GetAttackTarget()
	if J.CanBeAttacked(target) and target:GetTeam() ~= ally:GetTeam()
		and GetUnitToUnitDistance(ally, target) <= ally:GetAttackRange() + 45 then return target end
end

local function Attacks(ally)
	return 3 / math.max(0.25, ally:GetSecondsPerAttack())
end

local function BestE(bot, ability, space)
	local preferred = J.GetProperTarget(bot)
	local best, bestScore
	for _, enemy in ipairs(space.enemies) do
		if GetUnitToUnitDistance(bot, enemy) <= ability:GetCastRange()
			and not enemy:IsMagicImmune() and not enemy:IsInvulnerable()
			and not enemy:HasModifier(E_DEBUFF) and not J.IsSuspiciousIllusion(enemy) then
			local victim = enemy:GetAttackTarget()
			local score
			if Space.Ally(bot, victim) and not enemy:IsDisarmed()
				and GetUnitToUnitDistance(enemy, victim) <= enemy:GetAttackRange()+120 then
				score = 3 + math.min(1, 1-victim:GetHealth()/victim:GetMaxHealth())
			elseif not enemy:IsChanneling() and (enemy:IsCastingAbility() or (enemy == preferred and J.IsGoingOnSomeone(bot))) then
				score = enemy:IsCastingAbility() and 2 or 1
			end
			if score and (bestScore == nil or score > bestScore) then best, bestScore = enemy, score end
		end
	end
	return best
end

local function OwnQTarget(bot, space)
	local target = CurrentAttack(bot)
	if target == nil or target:IsBuilding() or not Space.SafePoint(space, bot:GetLocation(), 300) then return nil end
	if target:IsHero() then
		local projected = target:GetExtrapolatedLocation(0.5)
		if projected and GetUnitToLocationDistance(bot, projected) <= bot:GetAttackRange()+80 then return target end
		return nil
	end
	if Lanes.GetAssignedPosition(bot) == Lanes.POSITION_OFF_CORE then
		local wave = bot:GetNearbyLaneCreeps(math.min(1599, bot:GetAttackRange()+45), true)
		if #wave >= 2 then
			for _, creep in ipairs(wave) do
				if creep == target then return target end
			end
		end
	end
end

local function BestQ(bot, ability, allies, ownTarget)
	local talent = bot:GetAbilityByName('special_bonus_unique_seiga_6')
	local area = (talent and talent:IsTrained())
		or (ABILITY_BEHAVIOR_POINT ~= nil and bit.band(ability:GetBehavior(), ABILITY_BEHAVIOR_POINT) ~= 0)
	local range = ability:GetCastRange()
	local radius = area and math.max(ability:GetAOERadius(), ability:GetSpecialValueInt('talent_radius')) or 0
	local candidates = {}
	local best
	local origin = bot:GetLocation()
	for _, ally in ipairs(allies) do
		local attack = CurrentAttack(ally)
		if attack and attack:IsHero() and not ally:IsInvulnerable() and not ally:HasModifier(Q_ALLY)
			and GetUnitToUnitDistance(bot, ally) <= range+radius then
			local value = Attacks(ally) + (attack == ownTarget and 0.5 or 0)
			local candidate = {unit=ally, point=ally:GetLocation(), value=value}
			candidates[#candidates+1] = candidate
			if best == nil or value > best.value then best = candidate end
		end
	end
	-- 半核正在兑现自身附伤时，合法兵线单位可作为Q载体。
	if best == nil and ownTarget and not bot:HasModifier(Q_CASTER) then
		for _, creep in ipairs(bot:GetNearbyLaneCreeps(math.min(1599, range), false)) do
			if Space.Visible(creep) and not creep:IsInvulnerable() then
				best = {unit=creep, point=creep:GetLocation(), value=1}
				candidates[1] = best
				break
			end
		end
	end
	if best == nil then return nil, nil end
	if not area then return best.unit, nil end

	-- 点地Q在可施法范围内比较单人位置及两人中点，按能兑现的普攻覆盖选点。
	local bestPoint, bestScore
	local function Consider(point)
		if Distance(origin, point) > range then
			point = Space.Toward(origin, point, math.max(0, range-10))
		end
		local score = 0
		for _, other in ipairs(candidates) do
			if Distance(point, other.point) <= radius then score = score + other.value end
		end
		if score > (bestScore or 0) then bestPoint, bestScore = point, score end
	end
	for i, candidate in ipairs(candidates) do
		Consider(candidate.point)
		for k = i+1, #candidates do Consider((candidate.point+candidates[k].point)*0.5) end
	end
	return nil, bestPoint
end

local function WScore(ally, ability, space)
	if ally:HasModifier(W_BUFF) or not CanAttack(ally) then return nil end
	local attack = CurrentAttack(ally)
	-- 弹道速度和射程都支持远程时才走纯攻速分支，无法确认时按可能位移处理。
	if ally:GetAttackRange() > 350 and ally:GetAttackProjectileSpeed() > 0 then
		if attack and (attack:IsHero() or (attack:IsBuilding() and Space.SafePoint(space, ally:GetLocation(), 350))) then
			return Attacks(ally)
		end
		return nil
	end
	if not Space.IsBot(ally) or ally:IsRooted() or Space.NoDisplacement(ally)
		or ally:GetHealth()/ally:GetMaxHealth() < 0.35 then return nil end
	local mode = ally:GetActiveMode()
	if mode ~= BOT_MODE_ATTACK and mode ~= BOT_MODE_ROAM and mode ~= BOT_MODE_TEAM_ROAM then return nil end
	local target = attack or ally:GetTarget()
	if not J.CanBeAttacked(target) or target:GetTeam() == ally:GetTeam() or not target:IsHero()
		or J.IsSuspiciousIllusion(target) or GetUnitToUnitDistance(ally, target) > ability:GetSpecialValueInt('blink_range') then
		return nil
	end
	local landing = Space.Toward(target:GetLocation(), ally:GetLocation(), 150)
	if Space.SafePoint(space, landing, 450, target) then return 1 + Attacks(ally)*0.25 end
end

function C.TryFight(bot)
	local q = bot:GetAbilityByName('ability_thdots_seiga01')
	local w = bot:GetAbilityByName('ability_thdots_seiga02')
	local e = bot:GetAbilityByName('ability_thdots_seiga03')
	local qReady = J.CanCastAbility(q) and Space.LeavesRecallMana(bot, q)
	local wReady = J.CanCastAbility(w) and Space.LeavesRecallMana(bot, w)
	local eReady = J.CanCastAbility(e)
	if not (qReady or wReady or eReady) then return false end
	local space = Space.Read(bot)
	if eReady then
		local target = BestE(bot, e, space)
		if target then return Issue(bot, e, target, nil, 'pressure') end
	end
	local allies = Space.Allies(bot)
	local ownTarget = Profile.GetProfile(bot) == Profile.DAMAGE and OwnQTarget(bot, space) or nil
	if qReady then
		local target, location = BestQ(bot, q, allies, ownTarget)
		if target or location then return Issue(bot, q, target, location, location and 'buff_area' or 'buff_ally') end
	end
	if wReady then
		if ownTarget and bot:HasModifier(Q_CASTER) and not bot:HasModifier(W_BUFF) then
			return Issue(bot, w, bot, nil, 'self_attack_speed')
		end
		local best, bestScore
		for _, ally in ipairs(allies) do
			if not ally:IsInvulnerable() and GetUnitToUnitDistance(bot, ally) <= w:GetCastRange() then
				local score = WScore(ally, w, space)
				if score and (bestScore == nil or score > bestScore) then best, bestScore = ally, score end
			end
		end
		if best then return Issue(bot, w, best, nil, 'ally_attack_speed') end
	end
	return false
end

return C
