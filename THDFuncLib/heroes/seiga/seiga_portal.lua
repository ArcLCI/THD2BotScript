local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Space = require(GetScriptDirectory()..'/THDFuncLib/heroes/seiga/seiga_space')
local Distance = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry').Distance

local P = {}
local EX = 'ability_thdots_seigaEx'
local PORTAL_UNIT = 'npc_ability_seiga_ex_portal'
local PAIR_MARK = 'modifier_thd2_seiga_portal_pair'
local PORTAL_MARK = 'modifier_ability_thdots_seigaEx_portal'
local COOLDOWN = 'modifier_ability_thdots_seigaEx_transport_cooldown'
local SEIGA = 'npc_dota_hero_grimstroke'
local APPROACH_RANGE = 350
local MIN_SAVING = 400
local TRIGGER_RANGE = 60
local RETREAT_THREAT_RANGE = 800
local RETREAT_HANDOFF_WINDOW = 0.35

local function TracePortal(bot, state, event, reason)
	if not Trace.ENABLED then return end
	local location = bot:GetLocation()
	print(string.format('[BOT][SeigaPortal] revision=SEIGA-RECEIPTS-R1 event=%s time=%.3f pid=%d owner=%s mission=%s pair=%d route=%s reason=%s started_at=%.3f arrived=%s entry=%.1f,%.1f exit=%.1f,%.1f pos=%.1f,%.1f',
		event, DotaTime(), bot:GetPlayerID(), state.owner, tostring(state.mission or 'none'),
		state.pair and state.pair.id or 0, state.ability and 'open' or 'follow', tostring(reason or 'none'),
		state.startedAt or -1, tostring(state.arrived == true), state.entry.x, state.entry.y,
		state.exit.x, state.exit.y, location.x, location.y))
end

local function TeamHasSeiga(bot)
	if bot:GetUnitName() == SEIGA then return true end
	for index in ipairs(GetTeamPlayers(GetTeam()) or {}) do
		local unit = GetTeamMember(index)
		if unit and not unit:IsNull() and unit:GetUnitName() == SEIGA then return true end
	end
	return false
end

local function ReadMarker(unit)
	local index = unit:GetModifierByName(PAIR_MARK)
	if index == nil or index < 0 then return nil end
	local encoded = unit:GetModifierStackCount(index)
	local remaining = unit:GetModifierRemainingDuration(index)
	if encoded == nil or encoded < 2 or remaining == nil or remaining <= 0 then return nil end
	return encoded, remaining
end

local function Observe(bot, refresh)
	local now = DotaTime()
	local old = bot.THD_SeigaPortalObservation
	if not refresh and old and old.team == bot:GetTeam() and now-old.at < 0.3 then return old end
	local observation = {team=bot:GetTeam(), at=now, pairs={}, points={}}
	bot.THD_SeigaPortalObservation = observation
	if not TeamHasSeiga(bot) then return observation end
	-- 只在游走接近或撤退需要路线时扫描；敌方门位置只用于避免开门碰撞。
	for _, unit in ipairs(GetUnitList(UNIT_LIST_ALL)) do
		if unit and not unit:IsNull() and unit:GetUnitName() == PORTAL_UNIT and Space.Visible(unit) then
			local point = unit:GetLocation()
			if unit:HasModifier(PORTAL_MARK) or unit:HasModifier(PAIR_MARK) then
				observation.points[#observation.points+1] = point
			end
			if unit:GetTeam() == bot:GetTeam() then
				local code, remaining = ReadMarker(unit)
				if code then
					local id, side = math.floor(code/2), code%2+1
					local pair = observation.pairs[id] or {id=id}
					if pair[side] ~= nil then pair.ambiguous = true end
					pair[side] = {unit=unit, point=point, expires=now+remaining}
					observation.pairs[id] = pair
				end
			end
		end
	end
	return observation
end

local function Complete(pair)
	return not pair.ambiguous and pair[1] and pair[2]
		and pair[1].expires > DotaTime() and pair[2].expires > DotaTime()
		and Space.Visible(pair[1].unit) and Space.Visible(pair[2].unit)
end

local function Busy(unit)
	return unit:IsCastingAbility() or unit:IsChanneling() or unit:HasModifier('modifier_teleporting')
		or unit:IsStunned() or unit:IsHexed() or unit:IsRooted() or unit:IsInvulnerable()
		or unit:HasModifier(COOLDOWN) or Space.NoDisplacement(unit)
end

local function RetreatingToward(ally, goal)
	local mode = ally:GetActiveMode()
	if mode ~= BOT_MODE_RETREAT and not (mode == BOT_MODE_EVASIVE_MANEUVERS and ally:WasRecentlyDamagedByAnyHero(1.5)) then
		return false
	end
	local projected = ally:GetExtrapolatedLocation(0.5)
	return projected ~= nil and Distance(projected, goal) < GetUnitToLocationDistance(ally, goal)-35
end

local function NearPath(unit, point, radius)
	if GetUnitToLocationDistance(unit, point) <= radius then return true end
	local projected = unit:GetExtrapolatedLocation(0.5)
	return projected ~= nil and Distance(projected, point) <= radius
end

local function ClearOfOtherAllies(allies, allowed, entry, exit)
	for _, ally in ipairs(allies) do
		if not ally:HasModifier(COOLDOWN)
			and (NearPath(ally, exit, 160) or (not allowed[ally:GetPlayerID()] and NearPath(ally, entry, 160))) then
			return false
		end
	end
	return true
end

local function ExitStep(space, entry, exit, goal)
	local direction = Distance(exit, goal) > 80 and goal or exit+(exit-entry)
	for _, angle in ipairs({0, math.pi/4, -math.pi/4}) do
		local step = Space.Toward(exit, direction, 180, angle)
		if Space.SafePoint(space, step, 550) and Space.SafeSegment(space, exit, step) then return step end
	end
end

local function FollowPlan(bot, goal, space, observation)
	local origin = bot:GetLocation()
	local baseline = Distance(origin, goal)
	local best, bestSaving
	for _, pair in pairs(observation.pairs) do
		if Complete(pair) and pair.id ~= bot.THD_SeigaUsedPortal then
			for index = 1, 2 do
				local entry, exit = pair[index], pair[3-index]
				local approach = Distance(origin, entry.point)
				local eta = approach/math.max(1, bot:GetCurrentMovementSpeed())
				local saving = baseline-approach-Distance(exit.point, goal)
				if approach <= APPROACH_RANGE and eta <= 1.8 and saving >= MIN_SAVING
					and (bestSaving == nil or saving > bestSaving or (saving == bestSaving and pair.id < best.pair.id))
					and math.min(entry.expires, exit.expires)-DotaTime() > eta+0.5
					and IsLocationPassable(entry.point) and Space.SafeSegment(space, origin, entry.point)
					and Space.SafePoint(space, exit.point, 600) then
					local step = ExitStep(space, entry.point, exit.point, goal)
					if step then
						best, bestSaving = {pair=pair, entry=entry.point, exit=exit.point, step=step}, saving
					end
				end
			end
		end
	end
	return best
end

local function OpenPlan(bot, goal, space, observation, owner, mission)
	if bot:GetUnitName() ~= SEIGA then return nil end
	local ability = bot:GetAbilityByName(EX)
	if bot:IsSilenced() or not J.CanCastAbility(ability) then return nil, 'ability_unavailable' end
	if owner == 'gank' and not Space.LeavesRecallMana(bot, ability) then return nil, 'recall_mana_reserved' end
	local origin = bot:GetLocation()
	if not IsLocationPassable(origin) or (owner == 'gank' and not Space.SafePoint(space, origin, 550)) then
		return nil, 'entry_unsafe'
	end

	local allies, allowed, joined = Space.Allies(bot), {}, 0
	for _, ally in ipairs(allies) do
		if Space.IsBot(ally) and not Busy(ally) and GetUnitToUnitDistance(bot, ally) <= APPROACH_RANGE then
			local player = ally:GetPlayerID()
			local eligible
			if owner == 'gank' then
				eligible = mission.joinedParticipantIDs and mission.joinedParticipantIDs[player]
					and not (mission.droppedParticipantIDs and mission.droppedParticipantIDs[player])
					and ally:GetActiveMode() == BOT_MODE_ROAM and ally:GetTarget() == mission.target
			else
				eligible = RetreatingToward(ally, goal)
			end
			if eligible then allowed[player], joined = true, joined+1 end
		end
	end
	if owner == 'gank' and joined == 0 then return nil, 'no_eligible_ally_nearby' end

	local exclude = ability:GetSpecialValueInt('exclude_distance')
	local baseline = Distance(origin, goal)
	local maxRange = math.min(ability:GetCastRange()-45, baseline)
	if maxRange < MIN_SAVING then return nil, 'insufficient_range' end
	for _, point in ipairs(observation.points) do
		if Distance(origin, point) <= exclude+25 then return nil, 'entry_portal_nearby' end
	end
	for _, distance in ipairs({maxRange, maxRange*0.65}) do
		for _, angle in ipairs({0, math.pi/6, -math.pi/6}) do
			local exit = Space.Toward(origin, goal, distance, angle)
			if distance > exclude+50 and baseline-Distance(exit, goal) >= MIN_SAVING
				and Space.SafePoint(space, exit, 650) and ClearOfOtherAllies(allies, allowed, origin, exit) then
				local free = true
				for _, point in ipairs(observation.points) do
					if Distance(exit, point) <= exclude+25 then free = false break end
				end
				local step = free and ExitStep(space, origin, exit, goal)
				if step then return {ability=ability, entry=origin, exit=exit, step=step, goal=goal} end
			end
		end
	end
	return nil, 'no_safe_shortcut'
end

local function Plan(bot, goal, owner, mission, refreshObservation)
	if goal == nil or bot:GetTeam() ~= GetTeam() or Busy(bot) or J.CanNotUseAction(bot) or Distance(bot:GetLocation(), goal) < MIN_SAVING
		or DotaTime() < (bot.THD_SeigaPortalRetryAt or -90) then return nil end
	local observation = Observe(bot, refreshObservation)
	if not next(observation.pairs) and bot:GetUnitName() ~= SEIGA then return nil end
	local space = Space.Read(bot)
	-- 撤退虫洞须离开已知威胁区；安全赶路不占用逃生动作。
	if owner == 'retreat' and Space.SafePoint(space, bot:GetLocation(), RETREAT_THREAT_RANGE) then return nil end
	local follow = FollowPlan(bot, goal, space, observation)
	if follow then return follow end
	return OpenPlan(bot, goal, space, observation, owner, mission)
end

function P.Release(bot, owner, keepMove, reason)
	local state = bot.THD_SeigaTransit
	if state and state.owner == owner then
		if Trace.ENABLED then
			if not bot:IsAlive() then reason = 'unit_dead'
			elseif (not reason or reason == 'mode_end') and DotaTime() >= state.deadline then
				reason = state.pair and 'transit_timeout' or 'open_unconfirmed'
			end
			TracePortal(bot, state, keepMove and 'exit_cleared' or 'released', reason or 'mode_end')
		end
		-- 只撤掉这次穿门尚在执行的移动，其他模式已接手时直接交还。
		local mode = owner == 'gank' and BOT_MODE_ROAM or BOT_MODE_EVASIVE_MANEUVERS
		if not keepMove and state.moveIntent and state.moveIntent == bot.THD_ActionIntent
			and bot:GetActiveMode() == mode and bot:GetCurrentActionType() == BOT_ACTION_TYPE_MOVE_TO
			and not Actions.Protected(bot) then
			bot:Action_ClearActions(false)
			Actions.Forget(bot)
		end
		if state.pair then bot.THD_SeigaUsedPortal = state.pair.id end
		bot.THD_SeigaTransit = nil
		bot.THD_SeigaPortalRetryAt = DotaTime()+0.6
	end
end

local function State(bot, owner)
	local state = bot.THD_SeigaTransit
	if state and state.owner == owner and state.deadline > DotaTime() and bot:IsAlive() then return state end
end

function P.Deadline(bot, owner)
	local state = State(bot, owner)
	return state and state.deadline
end

function P.Opening(bot, owner)
	local state = State(bot, owner)
	return state ~= nil and state.ability ~= nil and state.pair == nil
end

local function CastPair(bot, state)
	local observation = Observe(bot)
	local chosen
	for _, pair in pairs(observation.pairs) do
		if Complete(pair) and pair[1].expires > state.issuedAt+state.duration-0.5
			and Distance(pair[1].point, state.entry) <= 140 and Distance(pair[2].point, state.exit) <= 140 then
			if chosen then return nil end
			chosen = pair
		end
	end
	return chosen
end

local function Begin(bot, plan, owner, mission)
	local now = DotaTime()
	local previous = bot.THD_SeigaTransit
	if Trace.ENABLED and previous then TracePortal(bot, previous, 'released', 'superseded_by_'..owner) end
	plan.owner, plan.mission = owner, mission
	plan.startedAt = now
	plan.deadline = now+2.2
	bot.THD_SeigaTransit = plan
	if plan.ability then
		local ability = plan.ability
		plan.issuedAt, plan.duration = now, ability:GetSpecialValueInt('duration')
		plan.deadline = now+ability:GetCastPoint()+1.0
		Actions.Protect(bot, ability, ability:GetCastPoint()+0.55)
		bot:Action_UseAbilityOnLocation(ability, plan.exit)
		Actions.NoteIssued(bot, 'ability', nil, plan.exit)
		if Trace.ENABLED then
			pcall(Trace.FinalSite, bot, ability, 'seiga_portal.lua:open_'..owner, 'Action_UseAbilityOnLocation', plan.exit, nil, owner)
		end
		TracePortal(bot, plan, 'open_issued')
		return true
	end
	TracePortal(bot, plan, 'follow_started')
	return P.Advance(bot, owner, mission)
end

function P.Advance(bot, owner, mission, allowApproach)
	local state = State(bot, owner)
	if state == nil then P.Release(bot, owner); return false end
	if state.mission ~= mission then P.Release(bot, owner, false, 'mission_changed'); return false end
	local now = DotaTime()
	if state.ability and not state.pair then
		if state.ability:IsInAbilityPhase() then return true end
		local pair = CastPair(bot, state)
		if pair == nil then return true end
		state.pair, state.entry, state.exit = pair, pair[1].point, pair[2].point
		TracePortal(bot, state, 'pair_observed')
		state.step = ExitStep(Space.Read(bot), state.entry, state.exit, state.goal)
		if state.step == nil then P.Release(bot, owner, false, 'no_safe_exit_step'); return false end
		state.deadline = now+1.8
		local protection = bot.THD_ActionProtection
		if protection and protection.ability == state.ability then bot.THD_ActionProtection = nil end
	end

	-- 传送收据与实际位置同时成立，才从出口继续任务。
	local location = bot:GetLocation()
	if not state.arrived and bot:HasModifier(COOLDOWN) and Distance(location, state.exit) <= 175 then
		state.arrived = true
		bot.THD_SeigaUsedPortal = state.pair.id
		state.deadline = now+1.2
		TracePortal(bot, state, 'arrival_observed')
	end
	if state.arrived and Distance(location, state.exit) > TRIGGER_RANGE+45 then
		P.Release(bot, owner, true, 'exit_cleared')
		return false
	end
	local reason
	if allowApproach == false and not state.arrived then reason = 'approach_ended'
	elseif not state.arrived and not Complete(state.pair) then reason = 'pair_unavailable'
	elseif not state.arrived and bot:HasModifier(COOLDOWN) then reason = 'cooldown_without_exit'
	elseif Space.NoDisplacement(bot) or bot:IsRooted() then reason = 'displacement_blocked' end
	if reason then P.Release(bot, owner, false, reason); return false end
	if J.CanNotUseAction(bot) then return true end

	local point = state.arrived and state.step or state.entry
	local remaining = Distance(location, point)
	if state.progressPoint ~= point or state.bestDistance == nil or remaining <= state.bestDistance-20 then
		state.progressPoint, state.bestDistance, state.progressAt = point, remaining, now
	elseif now-state.progressAt >= 0.85 then
		P.Release(bot, owner, false, 'no_progress')
		return false
	end

	if now >= (state.nextCheck or -90) then
		state.nextCheck = now+0.18
		local space = Space.Read(bot)
		if not Space.SafePoint(space, state.exit, 600) or not Space.SafePoint(space, state.step, 550)
			or not Space.SafeSegment(space, location, point) then
			P.Release(bot, owner, false, 'route_unsafe')
			return false
		end
	end
	if not state.arrived and Distance(location, state.entry) <= TRIGGER_RANGE-10 then return true end
	local accepted, issued = Actions.Move(bot, point, 24, 'move', false, 'seiga_portal_'..owner)
	if issued then state.moveIntent = bot.THD_ActionIntent end
	if not accepted then P.Release(bot, owner, false, 'move_rejected') end
	return accepted
end

function P.TryGank(bot, mission, goal)
	local now = DotaTime()
	if now < (bot.THD_SeigaGankPortalAt or -90) then return false end
	bot.THD_SeigaGankPortalAt = now+0.3
	local plan, reason = Plan(bot, goal, 'gank', mission)
	if plan then return Begin(bot, plan, 'gank', mission.missionID) end
	-- 接近阶段反复评估，同一任务的同一拒绝原因只记一次。
	if reason and Trace.ENABLED then
		local observed = bot.THD_SeigaGankPortalReasons
		if not observed or observed.mission ~= mission.missionID then
			observed = {mission=mission.missionID, reasons={}}
			bot.THD_SeigaGankPortalReasons = observed
		end
		if not observed.reasons[reason] then
			observed.reasons[reason] = true
			print(string.format('[BOT][SeigaPortal] revision=SEIGA-RECEIPTS-R1 event=plan_rejected time=%.3f pid=%d owner=gank mission=%s reason=%s',
				now, bot:GetPlayerID(), tostring(mission.missionID), reason))
		end
	end
	return false
end

local function RetreatPlan(bot, refreshObservation)
	return Plan(bot, GetShopLocation(bot:GetTeam(), SHOP_HOME), 'retreat', nil, refreshObservation)
end

local function CanOpenUnderPursuit(bot)
	if bot:IsSilenced() or not J.CanCastAbility(bot:GetAbilityByName(EX)) then return false end
	-- 已退且仍有近处追兵时，提前准备出口，给前摇和穿门留出时间。
	for _, enemy in ipairs(bot:GetNearbyHeroes(RETREAT_THREAT_RANGE, true, BOT_MODE_NONE)) do
		if Space.Visible(enemy) and (enemy:GetAttackTarget() == bot or J.IsChasingTarget(enemy, bot)
			or bot:WasRecentlyDamagedByHero(enemy, 1.5)) then return true end
	end
	return false
end

function P.RetreatDesire(bot)
	if State(bot, 'retreat') then return BOT_MODE_DESIRE_ABSOLUTE+0.01 end
	if not bot:IsAlive() then
		bot.THD_SeigaRetreatPortal = nil
		return BOT_MODE_DESIRE_NONE
	end
	local now = DotaTime()
	local cached = bot.THD_SeigaRetreatPortal
	local ownEscape = bot:GetUnitName() == SEIGA
	local mode = ownEscape and bot:GetActiveMode()
	-- 规避接手会改变 ActiveMode，短时沿用已经找到安全路线的候选。
	if mode == BOT_MODE_EVASIVE_MANEUVERS and cached and cached.plan and now-cached.at < RETREAT_HANDOFF_WINDOW then
		return BOT_MODE_DESIRE_ABSOLUTE+0.01
	end
	if cached == nil or now-cached.at >= 0.25 then
		local trigger
		if J.IsSeriouslyRetreating(bot) then trigger = 'serious_retreat'
		elseif mode == BOT_MODE_RETREAT and CanOpenUnderPursuit(bot) then trigger = 'pursued_retreat' end
		cached = {at=now, trigger=trigger, plan=trigger and RetreatPlan(bot) or nil}
		bot.THD_SeigaRetreatPortal = cached
	end
	return cached.plan and BOT_MODE_DESIRE_ABSOLUTE+0.01 or BOT_MODE_DESIRE_NONE
end

function P.RetreatThink(bot)
	if P.Advance(bot, 'retreat') then return end
	local ownEscape = bot:GetUnitName() == SEIGA
	local requestedAt, trigger
	if ownEscape then
		local cached = bot.THD_SeigaRetreatPortal
		local now = DotaTime()
		if not bot:IsAlive() or not cached or not cached.plan or now-cached.at >= RETREAT_HANDOFF_WINDOW then return end
		requestedAt, trigger = cached.at, cached.trigger
		cached.plan, cached.at = nil, now
	elseif not J.IsSeriouslyRetreating(bot) then
		return
	end
	-- 发单前用当前位置和最新门对重算路线，并复核施法能力及出口安全。
	local plan, reason = RetreatPlan(bot, ownEscape)
	if ownEscape and Trace.ENABLED then
		print(string.format('[BOT][SeigaPortal] revision=SEIGA-RECEIPTS-R1 event=handoff_rechecked time=%.3f pid=%d owner=retreat requested_at=%.3f trigger=%s mode=%s result=%s reason=%s',
			DotaTime(), bot:GetPlayerID(), requestedAt, trigger, tostring(bot:GetActiveMode()),
			plan and 'ready' or 'rejected', reason or (plan and 'none' or 'not_executable')))
	end
	if plan then Begin(bot, plan, 'retreat') end
end

return P
