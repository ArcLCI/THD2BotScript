local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Tasks = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local ExecutionConfig=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local MapResources=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/map_resources')
local OpeningRune=require(GetScriptDirectory()..'/THDFuncLib/modes/rune/opening_rune')
local LocalRoutes=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/local_route_candidates')
local OpeningRoute=require(GetScriptDirectory()..'/THDFuncLib/modes/rune/opening_route')
local OpeningTrace=require(GetScriptDirectory()..'/THDFuncLib/modes/rune/opening_trace')
local SkillMovement = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_avoidance')
local TowerSafety = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local CandidateDebug = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_candidate_debug')
local RoamCoordinator=require(GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_coordinator')
local GankConfig=require(GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_config')
local Defend=require(GetScriptDirectory()..'/THDFuncLib/modes/defend/aba_defend')
local bot = GetBot()
local botName = bot:GetUnitName();
if bot == nil or not bot:IsHero() or not bot:IsAlive() or not string.find(botName, "hero") or bot:IsIllusion() then return end
local X = {}
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Utils = require(GetScriptDirectory()..'/THDFuncLib/utils')
local Geometry = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')

local RUNE_DESIRE_EARLY_INTERVAL = 0.35
local RUNE_DESIRE_MID_INTERVAL = 0.9
local RUNE_DESIRE_LATE_INTERVAL = 1.5
local RUNE_DESIRE_STAGGER = 0.11
local RUNE_LATE_GAME_TIME = 20 * 60
local RUNE_LATE_NEAR_DISTANCE = 2200
local RUNE_VERY_LATE_NEAR_DISTANCE = 1400
local RUNE_BOUNTY_MAX_DIST = 4200
local RUNE_POWER_MAX_DIST_MULTIPLIER = 3.0
local RUNE_BOUNTY_NON_LANING_SCALE = 0.55
local RUNE_POWER_NON_LANING_SCALE = 0.75
local RUNE_ACTIVE_STICKY_SECONDS = 6.0
local RUNE_FINISH_DESIRE = 0.96
local RUNE_FINISH_SECONDS = 1.5
local RUNE_TEAM_OTHER_SCALE = 0.75
local RUNE_SCOUT_DESIRE_CAP = 0.35
local RUNE_POLICY_VERSION = 'RUNE-SELECTION-20261020-R1'
local RUNE_PASSBY_VERSION = 'RUNE-PASSBY-20261127-R4'
local RUNE_DEFEND_TOUCH_DESIRE = 0.98 -- 已在拾取距离内才短暂高于受攻守塔的 0.96。
local RUNE_DEFEND_TOUCH_SECONDS = 0.75
local RUNE_BOUNTY_INTERVAL = 4 * 60 -- 7.38 人机地图的两处野区赏金点。
local RUNE_PASSBY_DISTANCE = 600
local RUNE_PASSBY_DESIRE = 0.65
local RUNE_PICKUP_DISTANCE = 150
local RUNE_RECENT_PICKUP_IGNORE_SECONDS = 1.5
local RUNE_SAFE_ABORT_RADIUS = 900
local RUNE_DANGER_ABORT_RADIUS = 1700
local RUNE_POWER_ABORT_RADIUS = 700
local RUNE_POWER_ENEMY_NEAR_RUNE_RADIUS = 450
local RUNE_SAFE_ABANDON_SECONDS = 12
local RUNE_DANGER_ABANDON_SECONDS = 35
local WISDOM_RUNE_CLEAR_RADIUS = 650
local WISDOM_RUNE_PICKUP_RADIUS = 300 -- 缺少观察时仅用于安全距离；领取使用桥接的实际radius。
local WISDOM_RUNE_BACKUP_DISTANCE = 5200
local WISDOM_SCOUT_PUSH_RETRY_SECONDS = 30
local WISDOM_RUNE_ENEMY_ABORT_RADIUS = 1400
local MAX_DIST = 1600
local minute = 0
local second = 0
local ClosestRune = -1
local ClosestDistance = -1
local nRuneStatus = -1

local botActiveMode = -1

local nRuneList = {
	RUNE_BOUNTY_1,
	RUNE_BOUNTY_2,
	RUNE_POWERUP_1,
	RUNE_POWERUP_2,
}

local radiantWRLocation = Vector(-7956, 395, 256)
local direWRLocation = Vector(8197, -979, 256)
local wisdomRuneSpots = {
	[1] = radiantWRLocation,
	[2] = direWRLocation,
}
local function WisdomObservation(spot)
	local observation=MapResources.Get(bot,'wisdom',spot)
	if observation then
		wisdomRuneSpots[spot]=observation.location
		if spot==1 then radiantWRLocation=observation.location else direWRLocation=observation.location end
	end
	return observation
end
local wisdomRuneInfo = {0, 0, false} -- 开始时间、符点槽位、任务启用；不代表已取得经验。
local timeInMin = 0
local Bottle = nil
local lastMin = 0
local runeModeStartTime = -9999
local wisdomRuneEnterTime = -9999
local lastRunePickupTime = -9999
local lastRunePickupLocation = nil
local lastConfirmedRunePickup=nil
local idleRuneTask = nil
local runeExecutionOutcome=nil
local function SetRuneOutcome(status,reason)
	runeExecutionOutcome={status=status,reason=reason}
end

local function RuneMove(unit, actionName, location, interval, distance, exact, feedback)
	return J.ActionMoveToLocation(unit, actionName, location, interval, distance, function(point)
		-- 最后触碰不能被避障替换成远离符点的路点；无法精确到点时直接让出。
		if exact and Geometry.Distance(point,location)>1 then return false end
		local observation=TowerSafety.Observe(unit, 'rune')
		if observation.available~=true or not Geometry.ValidateMovementSegment(unit:GetLocation(), point, observation.towers, 96) then return false end
		if actionName=='idle_available_rune' and #J.GetLastSeenEnemiesNearLoc(unit:GetLocation(), Geometry.Distance(unit:GetLocation(),point)+1200)>0 then return false end
		return Geometry.ValidateLocalTerrainSegment(unit:GetLocation(), point, true)
	end,feedback)
end

local defenseLane = {
	[BOT_MODE_DEFEND_TOWER_TOP]=LANE_TOP, [BOT_MODE_DEFEND_TOWER_MID]=LANE_MID, [BOT_MODE_DEFEND_TOWER_BOT]=LANE_BOT,
}
local pushLane = {
	[BOT_MODE_PUSH_TOWER_TOP]=LANE_TOP, [BOT_MODE_PUSH_TOWER_MID]=LANE_MID, [BOT_MODE_PUSH_TOWER_BOT]=LANE_BOT,
}
local function IsLaneMission(mode)
	return defenseLane[mode]~=nil or pushLane[mode]~=nil
end
local function PassByRuneAllowed(location,touchMode)
	-- 只有已在拾取距离内的赶路任务可以短暂停手；原来的600码顺路分支仍须空闲。
	local laneTravel=touchMode~=nil and IsLaneMission(touchMode)
	if bot:IsRooted() or (not laneTravel and Tasks.HasOtherExecution(bot,'rune')) then return false end
	if touchMode and bot:GetAttackTarget()~=nil then return false end
	if defenseLane[touchMode] and not Defend.CanPauseTravelForRune(bot,defenseLane[touchMode]) then return false end
	-- Gank释放/重提之间仍可能有待提交计划；只读现有记录，不在选符时重选或接管使命。
	local now,roam=DotaTime(),bot.THD_RoamExecution
	local plan=roam and roam.plan
	local candidate=Tasks.Candidate(bot,'roam')
	if (plan and plan.provider=='gank' and now<(plan.validUntil or -90) and now<(plan.deadline or math.huge))
		or (candidate and candidate.provider=='gank' and now<(candidate.validUntil or -90) and now<(candidate.deadline or math.huge)) then return false end
	local mission=RoamCoordinator.GetExecutionCandidate(bot)
	-- 使命沿用Gank原总预算，过期记录不永久阻挡普通顺路拾取。
	if mission and mission.startTime and now<mission.startTime+
		(mission.kind=='lane_gank' and GankConfig.MISSION_TIMEOUT or GankConfig.PICKOFF_TOTAL_TIMEOUT) then return false end
	local mode=bot:GetActiveMode()
	local action=bot:GetCurrentActionType()
	local defendMove=defenseLane[touchMode] and action==BOT_ACTION_TYPE_MOVE_TO_DIRECTLY
	if mode==BOT_MODE_RUNE then
		local active=Tasks.Active(bot,'rune')
		return active~=nil and active.passBy==true and (not defenseLane[touchMode]
			or action==BOT_ACTION_TYPE_IDLE or action==BOT_ACTION_TYPE_MOVE_TO or defendMove)
	end
	if laneTravel then
		return mode==touchMode and (action==BOT_ACTION_TYPE_MOVE_TO or defendMove)
	end
	if mode~=BOT_MODE_NONE and mode~=BOT_MODE_LANING and mode~=BOT_MODE_FARM and mode~=BOT_MODE_ROAM then return false end
	if action~=BOT_ACTION_TYPE_IDLE and action~=BOT_ACTION_TYPE_MOVE_TO then return false end
	-- 原生移动不暴露终点；用近距离和前方夹角约束顺路，不另建寻路/恢复状态。
	return location==nil or action==BOT_ACTION_TYPE_IDLE
		or GetUnitToLocationDistance(bot,location)<=RUNE_PICKUP_DISTANCE or bot:IsFacingLocation(location,60)
end

local touchObservations={}
local function TouchObservation(rune,point)
	local now=DotaTime()
	local cached=touchObservations[rune]
	if not cached or now>=cached.refreshAt then
		-- 固定符点周围的塔与近期敌情（含空结果）短时共用，当前可见敌人、路径及距离仍逐次复核。
		cached={towers=TowerSafety.Observe(bot,'rune_touch'),refreshAt=now+0.25,
			recentEnemy=#J.GetLastSeenEnemiesNearLoc(point,1200+2*RUNE_PICKUP_DISTANCE)>0}
		touchObservations[rune]=cached
	end
	return cached
end
local function IdleRuneSafe(rune,passBy,touchMode)
	if J.CanNotUseAction(bot) or J.GetHP(bot) < 0.55
	or bot:WasRecentlyDamagedByAnyHero(2.0) or bot:WasRecentlyDamagedByTower(2.0)
	or J.IsRoshanCommitmentActive(bot) then return false, 'protected_or_danger' end
	local ability = bot:GetCurrentActiveAbility()
	if ability ~= nil then
		local ok, protected = pcall(function() return ability:IsInAbilityPhase() or ability:IsChanneling() end)
		if not ok or protected then return false, 'protected_phase' end
	end
	local location = GetRuneSpawnLocation(rune)
	if location == nil or GetRuneStatus(rune) ~= RUNE_STATUS_AVAILABLE then return false, 'not_available' end
	local current = bot:GetLocation()
	local distance = Geometry.Distance(current, location)
	if distance > (touchMode and RUNE_PICKUP_DISTANCE or (passBy and RUNE_PASSBY_DISTANCE or 900)) then return false, 'outside_local_range' end
	if passBy and not PassByRuneAllowed(location,touchMode) then return false,'pass_by_busy' end
	if passBy and (not IsLocationVisible(location) or bot:WasRecentlyDamagedByCreep(2.0)) then return false,'pass_by_not_clear' end
	if passBy and #bot:GetNearbyHeroes(1200,true,BOT_MODE_NONE)>0 then return false,'pass_by_visible_enemy' end
	local touch=touchMode and TouchObservation(rune,location)
	local observation = touch and touch.towers or TowerSafety.Observe(bot, 'rune')
	if observation.available ~= true then return false, 'tower_snapshot_stale' end
	if not Geometry.ValidateMovementSegment(current, location, observation.towers, 96) then
		return false, 'tower_segment'
	end
	if (touch and touch.recentEnemy) or (not touch and #J.GetLastSeenEnemiesNearLoc(current,distance+1200)>0) then return false,'recent_enemy' end
	return Geometry.ValidateLocalTerrainSegment(current, location, true)
end

local function ValidateIdleRuneTask()
	if idleRuneTask == nil then return false end
	local now = DotaTime()
	local distance = GetUnitToLocationDistance(bot, GetRuneSpawnLocation(idleRuneTask.rune))
	if idleRuneTask.bestDistance - distance >= 48 then
		idleRuneTask.bestDistance, idleRuneTask.progressAt = distance, now
	end
	local reason = now >= idleRuneTask.expiresAt and 'expired'
		or (now - idleRuneTask.progressAt >= 3.0 and 'no_progress' or nil)
	if reason == nil and now >= idleRuneTask.nextSafetyAt then
		idleRuneTask.nextSafetyAt = now + 0.5
		local safe, safetyReason = IdleRuneSafe(idleRuneTask.rune,idleRuneTask.passBy)
		if not safe then reason = safetyReason end
	end
	if reason == nil then return true end
	CandidateDebug.Note('idle_rune_' .. reason)
	X.MarkRuneAbandoned(idleRuneTask.rune)
	idleRuneTask = nil
	return false
end

local function ClearWisdomRuneMode()
	wisdomRuneInfo[1] = 0
	wisdomRuneInfo[2] = nil
	wisdomRuneInfo[3] = false
	wisdomRuneEnterTime = -9999
end

local function MarkWisdomRuneConsumed()
	if bot.wisdom ~= nil
	and bot.wisdom[timeInMin] ~= nil
	and wisdomRuneInfo[2] ~= nil
	then
		bot.wisdom[timeInMin][wisdomRuneInfo[2]] = true
	end

	ClearWisdomRuneMode()
end

local function MarkWisdomRuneAbandoned()
	if timeInMin > 0 and wisdomRuneInfo[2] ~= nil then
		-- 智慧符被敌人拦截时不等同于确认已拾取，只让当前 bot 放弃本轮尝试。
		bot.wisdomAbandoned = bot.wisdomAbandoned or {}
		bot.wisdomAbandoned[timeInMin] = bot.wisdomAbandoned[timeInMin] or {}
		bot.wisdomAbandoned[timeInMin][wisdomRuneInfo[2]] = true
	end

	ClearWisdomRuneMode()
end

local function IsRecentlyPickedRuneLocation(vLoc)
	return lastRunePickupLocation ~= nil
		and DotaTime() - lastRunePickupTime <= RUNE_RECENT_PICKUP_IGNORE_SECONDS
		and J.GetDistance(vLoc, lastRunePickupLocation) <= RUNE_PICKUP_DISTANCE
end
local function NoteConfirmedRunePickup(task,receipt)
	-- 仅本人激活回执建立成功记忆；命令返回和符点消失都不能代替成功。
	if not task or not receipt or not task.location or (task.kind~='rune' and task.kind~='opening') then return end
	lastConfirmedRunePickup={key=task.key,location=Vector(task.location.x,task.location.y,task.location.z),
		at=DotaTime(),sequence=receipt.sequence}
end
local function IsRecentlyConfirmedRune(task)
	local recent=lastConfirmedRunePickup
	local age=recent and DotaTime()-recent.at
	return recent~=nil and task.key==recent.key and age>=0 and age<=RUNE_RECENT_PICKUP_IGNORE_SECONDS
		and J.GetDistance(task.location,recent.location)<=RUNE_PICKUP_DISTANCE
end

local function ClearActiveRuneTarget()
	idleRuneTask = nil
	ClosestRune = -1
	ClosestDistance = -1
	nRuneStatus = -1
end

local activeRuneReason='none'
local function GetActiveRuneDesire()
	activeRuneReason='active'
	local active=Tasks.Active(bot,'rune')
	if not active then activeRuneReason='no_active_task';return BOT_MODE_DESIRE_NONE end
	if idleRuneTask~=nil then
		if not ValidateIdleRuneTask() then ClearActiveRuneTarget();activeRuneReason='idle_rune_invalid';return 0 end
		if not idleRuneTask.passBy then return 0.28*(active.teamScale or 1) end
	end
	-- 在途只重算同一目标的当前价值，不重新选符，也不因进入模式改用另一套高分。
	if active.kind=='wisdom' then
		local observation=WisdomObservation(active.key)
		if not observation then activeRuneReason='wisdom_observation_unavailable';return 0 end
		if observation.state=='empty' then activeRuneReason='wisdom_observed_empty';return 0 end
		if MapResources.WisdomConsumed(bot,active.key,observation,active.resourceBatch) then activeRuneReason='wisdom_batch_consumed';return 0 end
		if X.ShouldAbortWisdomRune(observation.location,observation) then
			MarkWisdomRuneAbandoned();activeRuneReason='wisdom_unsafe';return 0
		end
		local score,phase=X.GetWisdomValue(observation,active.teamScale or 1)
		active.phase,active.baseScore=phase,score
		-- 已开始的原生区域倒计时保留原有有界收尾；危险判断仍在前面。
		if active.resourceClaimAt and observation.state=='ready'
		and GetUnitToLocationDistance(bot,observation.location)<=observation.radius
		and DotaTime()<(active.resourceClaimUntil or -90) then return BOT_MODE_DESIRE_ABSOLUTE end
		activeRuneReason='wisdom_'..observation.state
		return score
	end
	if bot:GetActiveMode()~=BOT_MODE_RUNE then activeRuneReason='not_active_mode';return 0 end
	if ClosestRune==nil or ClosestRune==-1 then activeRuneReason='missing_rune_target';return 0 end
	local location=GetRuneSpawnLocation(ClosestRune)
	if not location then activeRuneReason='missing_rune_location';return 0 end
	ClosestDistance=GetUnitToLocationDistance(bot,location);nRuneStatus=GetRuneStatus(ClosestRune)
	if X.ShouldAbortRune(ClosestRune,location,ClosestDistance) or X.IsEnemyPickRune(ClosestRune) then
		X.MarkRuneAbandoned(ClosestRune);activeRuneReason='rune_unsafe';return 0
	end
	if nRuneStatus==RUNE_STATUS_UNKNOWN then
		active.scoutUntil=active.scoutUntil or (active.startedAt+RUNE_ACTIVE_STICKY_SECONDS)
		if DotaTime()>=active.scoutUntil then activeRuneReason='rune_scout_timeout';return 0 end
	elseif nRuneStatus==RUNE_STATUS_MISSING and active.waitUntil and DotaTime()>=active.waitUntil then
		activeRuneReason='rune_spawn_wait_timeout';return 0
	end
	local score,phase=X.GetRuneValue(ClosestRune,ClosestDistance,nRuneStatus,GetRuneType(ClosestRune),active.teamScale or 1)
	if active.passBy then score=math.max(score,RUNE_PASSBY_DESIRE*(active.teamScale or 1)) end
	if nRuneStatus==RUNE_STATUS_MISSING and active.waitUntil and DotaTime()<active.waitUntil
	and DotaTime()>=active.waitUntil-1.5 then
		-- 跨过刷新时刻只保留原预算内的短观察宽限，不重新开启空点等待。
		score=math.min(X.GetScaledDesire(BOT_MODE_DESIRE_LOW,ClosestDistance,MAX_DIST),RUNE_SCOUT_DESIRE_CAP)*(active.teamScale or 1)
	end
	active.phase,active.baseScore=phase,score
	if phase=='pickup_ready' then
		active.finishUntil=active.finishUntil or DotaTime()+RUNE_FINISH_SECONDS
		if DotaTime()>=active.finishUntil then activeRuneReason='rune_finish_timeout';return 0 end
	end
	activeRuneReason=score>0 and ('rune_'..phase) or 'rune_no_value'
	return score
end

local function ComputeDesire()
	if not Utils.AllowModeDesire(bot,'rune') then CandidateDebug.Note('mode_switch_lock');return 0 end
	if not bot:IsHero() or not bot:IsAlive() or not string.find(botName,'hero') or bot:IsIllusion() or bot.isBear then CandidateDebug.Note('invalid_bot');return 0 end
	if J.Utils.IsTeamPushingSecondTierOrHighGround(bot) then CandidateDebug.Note('team_push_proximity');return 0 end
	if J.GetEnemiesAroundAncient(bot,3200)>0 then CandidateDebug.Note('ancient_pressure');return 0 end
	if DotaTime()-J.Utils.GameStates.recentDefendTime<2 then CandidateDebug.Note('recent_defense');return 0 end
	botActiveMode=bot:GetActiveMode()
	if not (GetTeam()==TEAM_DIRE and OpeningRune.InWindow())
	and bot:IsInvulnerable() and J.GetHP(bot)>0.95 and bot:DistanceFromFountain()<100 then
		CandidateDebug.Note('fountain_exit');return BOT_MODE_DESIRE_ABSOLUTE
	end
	minute=math.floor(DotaTime()/60);second=DotaTime()%60
	if GetTeam()==TEAM_DIRE and DotaTime()>=OpeningRune.PICKUP_END and DotaTime()<OpeningRune.CHECK_END then
		local followup,outcome=X.MakeOpeningCandidate(nil,false,true)
		if followup and not outcome then return followup.score,followup end
	end
	if OpeningRune.InWindow() then
		local candidate,outcome=X.MakeOpeningCandidate(nil,false)
		CandidateDebug.Note(outcome and outcome.reason or candidate.reason)
		if outcome then OpeningRune.Finish(bot,candidate,outcome);return 0 end
		CandidateDebug.Detail('opening_role',candidate.openingRole)
		CandidateDebug.Detail('opening_phase',candidate.phase)
		return candidate.score,candidate
	end
	if DotaTime()<0 then CandidateDebug.Note('pregame_unavailable');return 0 end
	MAX_DIST=J.IsLateGame() and X.IsUnitAroundLocation(GetAncient(GetTeam()):GetLocation(),2800) and 900 or 1600
	-- 一次评分复用同一份Bot可见敌人列表；逐点失败不再遮挡其它可执行候选。
	local context={enemies=J.GetEnemiesNearLoc(bot:GetLocation(),6000)}
	local best=nil
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch,'ConsiderWisdomRune') end
	local wrDesire,wrCandidate=ConsiderWisdomRune(context)
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind,'mode_rune_generic.lua:ComputeDesire:wrDesire','ConsiderWisdomRune') end
	if wrCandidate then best=wrCandidate end
	if X.IsSuitableToPickRune() then
		local tryPassBy=PassByRuneAllowed()
		local idleState=nil
		if bot:GetCurrentActionType()==BOT_ACTION_TYPE_IDLE then
			idleState=bot:GetLevel()>15 and bot:GetActiveModeDesire()<=0 and 'local' or 'owned'
		end
		for _,rune in ipairs(nRuneList) do
			local candidate=X.GetRuneCandidate(rune,context,idleState,tryPassBy)
			if candidate and (not best or candidate.score>best.score
				or (candidate.score==best.score and candidate.distance<best.distance)) then best=candidate end
		end
	end
	if not best then CandidateDebug.Note('no_rune_candidate');return 0 end
	CandidateDebug.Note(best.reason)
	CandidateDebug.Detail('resource_kind',best.kind);CandidateDebug.Detail('resource_key',best.key)
	CandidateDebug.Detail('resource_phase',best.phase);CandidateDebug.Detail('resource_base',best.baseScore)
	CandidateDebug.Detail('resource_team_scale',best.teamScale)
	return best.score,best
end

function ConsiderWisdomRune(context)
	if not ExecutionConfig.MAP_RESOURCES_ENABLED or bot:GetLevel()>=30 or DotaTime()<7*60 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch,'ConsiderWisdomRune','mode_rune_generic.lua:ConsiderWisdomRune:disabled') end
		return 0
	end
	timeInMin=X.GetMulTime();X.UpdateWisdom()
	local towers=bot:GetNearbyTowers(700,true)
	if (#towers>0 and bot:WasRecentlyDamagedByTower(1) and J.GetHP(bot)<0.3)
	or #X.RuneEnemiesNear(bot:GetLocation(),1200,context)>0 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch,'ConsiderWisdomRune','mode_rune_generic.lua:ConsiderWisdomRune:unsafe') end
		return 0
	end
	local best=nil
	-- 两侧各自核对观察、消费批次和安全准入；己方空点不再提前结束整个智慧符评估。
	for spot=1,2 do
		local observation=WisdomObservation(spot)
		if X.CanVisitWisdomSpot(spot) and not observation then MapResources.Log(bot,nil,'unknown','wisdom_bridge_unavailable') end
		if X.CanVisitWisdomSpot(spot) and observation and observation.state~='empty'
		and not X.IsWisdomRuneAbandoned(spot) and X.ShouldTryWisdomRune(observation.location)
		and not X.ShouldAbortWisdomRune(observation.location,observation,context) then
			local canTry,reason=MapResources.CanTry(bot,'wisdom',spot,observation)
			if canTry then
				local scale=X.GetRuneTeamPreference(observation.location)
				local score,phase=X.GetWisdomValue(observation,scale)
				if score>0.1 then
					local snapshot={rune=-1,distance=-1,status=-1,wisdom={DotaTime(),spot,true},
						wisdomEnter=-9999,minute=timeInMin}
					local candidate=X.MakeRuneTask(snapshot)
					candidate.phase,candidate.baseScore,candidate.teamScale=phase,score,scale
					candidate.distance=GetUnitToLocationDistance(bot,observation.location)
					candidate.resourceState=observation.state;candidate.reason='wisdom_'..phase
					candidate=X.PrepareRuneCandidate(candidate)
					if candidate and (not best or candidate.score>best.score
						or (candidate.score==best.score and candidate.distance<best.distance)) then best=candidate end
				end
			elseif reason=='wisdom_batch_consumed' then MapResources.Log(bot,observation,'consumed',reason) end
		end
	end
	if not best then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch,'ConsiderWisdomRune','mode_rune_generic.lua:ConsiderWisdomRune:no_candidate') end
		return 0
	end
	MapResources.Log(bot,WisdomObservation(best.key),best.resourceState,'wisdom_candidate')
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch,'ConsiderWisdomRune','mode_rune_generic.lua:ConsiderWisdomRune:selected') end
	return best.score,best
end

local function CaptureRuneState()
	local idle=nil
	if idleRuneTask~=nil then idle={};for k,v in pairs(idleRuneTask) do idle[k]=v end end
	return {rune=ClosestRune,distance=ClosestDistance,status=nRuneStatus,
		wisdom={wisdomRuneInfo[1],wisdomRuneInfo[2],wisdomRuneInfo[3]},idle=idle,
		wisdomEnter=wisdomRuneEnterTime,minute=timeInMin}
end
local function RestoreRuneState(state)
	if state==nil then return end
	ClosestRune,ClosestDistance,nRuneStatus=state.rune,state.distance,state.status
	wisdomRuneInfo={state.wisdom[1],state.wisdom[2],state.wisdom[3]}
	idleRuneTask=state.idle
	wisdomRuneEnterTime,timeInMin=state.wisdomEnter,state.minute
end
local function RuneTask(snapshot)
	local kind,location,key='rune',nil,snapshot.rune
	if snapshot.wisdom[3] then
		kind,key='wisdom',snapshot.wisdom[2];location=wisdomRuneSpots[key]
	elseif bot:IsInvulnerable() and J.GetHP(bot)>0.95 and bot:DistanceFromFountain()<100 then
		local lane=bot:GetAssignedLane()
		if lane~=LANE_TOP and lane~=LANE_MID and lane~=LANE_BOT then lane=LANE_MID end
		kind,key='fountain','fountain';location=GetLaneFrontLocation(GetTeam(),lane,0)
	elseif snapshot.rune~=nil and snapshot.rune~=-1 then location=GetRuneSpawnLocation(snapshot.rune) end
	local observation=kind=='wisdom' and WisdomObservation(key)
	if observation then location=observation.location end
	return {kind=kind,key=key,location=location,snapshot=snapshot,reason=kind,
		resourceIdentity=observation and observation.identity,resourceBatch=kind=='wisdom' and snapshot.minute or nil,
		deadline=kind=='wisdom' and snapshot.wisdom[1]+30 or (kind=='fountain' and DotaTime()+6 or nil),
		arrivalRadius=kind=='wisdom' and WISDOM_RUNE_PICKUP_RADIUS or RUNE_PICKUP_DISTANCE,stallSeconds=6}
end
X.MakeRuneTask=RuneTask
function X.MakeOpeningCandidate(active,fresh,check)
	local candidate,outcome
	if check then candidate,outcome=OpeningRune.CheckPlan(bot,active)
	else candidate,outcome=OpeningRune.Evaluate(bot,active,fresh) end
	if not candidate or outcome then return candidate,outcome end
	-- 候选只携带快照；分组和阶段在OnStart/Think取得任务后才提交。
	local snapshot=CaptureRuneState()
	snapshot.rune=candidate.key=='mid' and -1 or candidate.key
	snapshot.status=candidate.key=='mid' and -1 or GetRuneStatus(candidate.key)
	snapshot.wisdom={0,0,false};snapshot.idle=nil
	candidate.snapshot=snapshot
	if candidate.openingGroup=='dire_all' then
		if candidate.phase=='take' and not candidate.pickupIssuedAt then
			candidate.finishUntil=OpeningRune.PICKUP_END
		end
	elseif not candidate.pickupIssuedAt and candidate.phase=='take' and candidate.openingRole=='picker' then
		if X.CanFinishRune(candidate.key,GetUnitToLocationDistance(bot,candidate.location)) then
			candidate.finishUntil=candidate.finishUntil or DotaTime()+RUNE_FINISH_SECONDS
			if DotaTime()>=candidate.finishUntil then return candidate,{status='INVALID',reason='opening_finish_timeout'} end
			candidate.score=RUNE_FINISH_DESIRE
		elseif candidate.openingGroup=='dire_check' and not J.CanNotUseAction(bot) then
			return candidate,{status='INVALID',reason='opening_check_pickup_unsafe'}
		end
	end
	return candidate
end
local function CheckRuneProgress(task)
	if task.openingGroup=='dire_all' and task.phase=='fight' then return task end
	if task.kind=='opening' then return OpeningRoute.CheckProgress(bot,task) and task or nil end
	local previous=task.bestDistance
	local checked=Tasks.Check(bot,'rune',true)
	-- 只复用任务框架确认的真实接近；到达区域和施法保护刷新progressAt不记新收益。
	if checked and previous and checked.bestDistance and checked.bestDistance<previous-48 then
		checked.valueProgressAt=DotaTime()
	end
	return checked
end
local yieldedRunes={}
local pendingWisdomScout=nil
local function ObserveWisdomScoutHandoff()
	if not pendingWisdomScout then return end
	local mode=bot:GetActiveMode()
	local task=pendingWisdomScout.task
	if bot:IsAlive() and DotaTime()<pendingWisdomScout.untilAt then
		if pushLane[mode] then
			MapResources.Defer(bot,'wisdom',task.key,'wisdom_scout_yielded_to_push',WISDOM_SCOUT_PUSH_RETRY_SECONDS,task)
		elseif mode==BOT_MODE_RUNE or mode==BOT_MODE_NONE then
			return -- OnEnd 可能早于引擎公布接管模式。
		end
	end
	pendingWisdomScout=nil
end
local function CurrentDefenseMission(mode)
	local lane=defenseLane[mode]
	local execution=lane and bot.THD_DefendExecution and bot.THD_DefendExecution[lane]
	local context=execution and execution.context
	return context and (not context.expires or DotaTime()<context.expires) and context.id or nil
end
local function ObserveRuneHandoffs()
	if not next(yieldedRunes) then return end
	local mode,now=bot:GetActiveMode(),DotaTime()
	for rune,entry in pairs(yieldedRunes) do
		-- OnEnd 可能先于新模式生效；观察实际接管方，不根据上一次报价猜测赢家。
		if not bot:IsAlive() or GetRuneStatus(rune)~=entry.status
		or (entry.status==RUNE_STATUS_AVAILABLE and GetRuneType(rune)~=entry.runeType)
		or GetUnitToLocationDistance(bot,entry.location)<=RUNE_PASSBY_DISTANCE then
			yieldedRunes[rune]=nil
		elseif entry.mode then
			if (entry.mission and CurrentDefenseMission(entry.mode)~=entry.mission) or (IsLaneMission(mode) and mode~=entry.mode) then
				yieldedRunes[rune]=nil
			elseif mode==entry.mode then
				entry.leftAt=nil
				entry.mission=entry.mission or CurrentDefenseMission(mode)
			elseif not entry.mission then
				-- 原生推线没有个人任务ID。按原路线记忆；短暂回到 Rune/NONE 本身不能解锁同一个符。
				local left=mode~=BOT_MODE_NONE and mode~=BOT_MODE_RUNE
				if not left then
					local lane=pushLane[entry.mode]
					local desire=lane and GetPushLaneDesire(lane) or GetDefendLaneDesire(defenseLane[entry.mode])
					left=desire<=BOT_MODE_DESIRE_NONE
				end
				entry.leftAt=left and (entry.leftAt or now) or nil
				if entry.leftAt and now-entry.leftAt>=ExecutionConfig.RUNE_RESUME_SECONDS then yieldedRunes[rune]=nil end
			end
		elseif IsLaneMission(mode) then
			entry.mode,entry.mission=mode,CurrentDefenseMission(mode)
		elseif (mode~=BOT_MODE_RUNE and mode~=BOT_MODE_NONE) or DotaTime()>=entry.observeUntil then
			yieldedRunes[rune]=nil
		end
	end
end

local function ValidateRuneCandidate(task,fresh)
	if not task then return false,'missing_candidate' end
	if task.kind=='opening' then return OpeningRune.Valid(task)
	elseif task.kind=='rune' then
		local known=false;for _,rune in ipairs(nRuneList) do if rune==task.key then known=true;break end end
		if not known or not task.location or task.snapshot.rune~=task.key then return false,'invalid_rune_target' end
		-- OnEnd 到新模式可见之间也暂缓同点报价，否则旧 continuation 会先把远追任务领回来。
		if not task.pickupIssuedAt and yieldedRunes[task.key] then return false,'rune_travel_handoff' end
		-- 守推模式贴点必须通过专用的赶路准入；旧缓存不能绕过动作和本地安全检查。
		if not task.touchMode and not task.pickupIssuedAt and IsLaneMission(bot:GetActiveMode())
		and GetUnitToLocationDistance(bot,task.location)<=RUNE_PICKUP_DISTANCE then return false,'lane_travel_not_paused' end
		if task.touchMode and not task.pickupIssuedAt then
			local safe,reason=IdleRuneSafe(task.key,true,task.touchMode)
			if not safe then return false,reason end
			if X.ShouldAbortRune(task.key,task.location,GetUnitToLocationDistance(bot,task.location)) then return false,'rune_unsafe' end
		elseif task.passBy and not task.pickupIssuedAt then
			-- 缓存候选到提交/执行都重查；已发单后仍完整保留原拾取确认窗口。
			local idle=task.snapshot.idle
			if not idle or not idle.passBy or DotaTime()>=idle.expiresAt then return false,'pass_by_expired' end
			local safe,reason=IdleRuneSafe(task.key,true)
			if not safe then return false,reason end
		end
		-- 统一约束新候选、缓存候选和未发单活动任务；AVAILABLE缓存也不能重领刚成功的同点。
		if not task.pickupIssuedAt and IsRecentlyConfirmedRune(task) then return false,'rune_recently_confirmed' end
		if fresh and task.snapshot.status~=GetRuneStatus(task.key) then return false,'rune_changed_before_commit' end
		if not task.pickupIssuedAt and task.phase=='pickup_ready' then
			if DotaTime()>=(task.finishUntil or math.huge) then return false,'rune_finish_timeout' end
			if fresh and not task.touchMode and not X.CanFinishRune(task.key,GetUnitToLocationDistance(bot,task.location)) then return false,'rune_finish_no_longer_ready' end
		end
	elseif task.kind=='wisdom' then
		if not task.location or not task.snapshot.wisdom[3] or task.snapshot.wisdom[2]~=task.key then return false,'invalid_wisdom_target' end
		-- 缓存候选和在途任务冻结刷新批次，跨轮后先释放旧任务，不能替新一轮记消费。
		if task.resourceBatch~=MapResources.WisdomBatch() then return false,'wisdom_batch_changed' end
		if DotaTime()>=(task.deadline or -90) then return false,'wisdom_task_deadline' end
		local observation=WisdomObservation(task.key)
		if not observation or observation.identity~=task.resourceIdentity then return false,'wisdom_observation_unavailable' end
		if fresh and observation.state=='empty' then return false,'wisdom_empty_before_commit' end
		if fresh and task.resourceState and task.resourceState~=observation.state then return false,'wisdom_state_changed_before_commit' end
		if fresh and task.phase=='claim_ready' and (not X.CanStartRuneFinish()
		or GetUnitToLocationDistance(bot,observation.location)>math.max(64,observation.radius-32)) then
			return false,'wisdom_claim_no_longer_ready'
		end
		if fresh then
			local canTry,reason=MapResources.CanTry(bot,'wisdom',task.key,observation)
			if not canTry then return false,reason end
		end
	elseif task.kind=='fountain' then
		if not task.location then return false,'fountain_exit_location_missing' end
		if DotaTime()>=(task.deadline or -90) then return false,'fountain_exit_deadline' end
	end
	return true
end
local function RuneMissionSafe(task)
	if J.Retreat.ShouldYield(bot,J.Retreat.HIGH) then return false,'high_retreat' end
	if J.GetEnemiesAroundAncient(bot,3200)>0 then return false,'base_emergency' end
	if task and task.touchMode then
		local lane=defenseLane[task.touchMode]
		if lane then return Defend.CanPauseTravelForRune(bot,lane),'urgent_defense' end
		-- 普通推线赶路允许贴符；刚发生回防交接时仍先让出。
		return DotaTime()-J.Utils.GameStates.recentDefendTime>=2,'recent_defense'
	end
	local strategicChange=J.Utils.IsTeamPushingSecondTierOrHighGround(bot)
		or DotaTime()-J.Utils.GameStates.recentDefendTime<2
	if not strategicChange then return true end
	-- 普通战略变化计入机会成本，但已接近的可用符可有界收尾；未知/消失符不保留。
	if task and task.kind=='wisdom' then
		local observation=WisdomObservation(task.key)
		return observation and observation.state=='ready' and task.resourceClaimAt
			and GetUnitToLocationDistance(bot,observation.location)<=observation.radius
			and DotaTime()<(task.resourceClaimUntil or -90),'strategic_commitment'
	end
	if not task or task.kind~='rune' or bot:GetActiveMode()~=BOT_MODE_RUNE
		or GetRuneStatus(task.key)~=RUNE_STATUS_AVAILABLE or not task.location then return false,'strategic_commitment' end
	local distance=GetUnitToLocationDistance(bot,task.location)
	return distance<=RUNE_PICKUP_DISTANCE or (distance<=700 and Tasks.ProgressScore(bot,'rune',0.5,true)>0.5),'strategic_commitment'
end
local pendingRuneCandidate=nil
local runeContinuation=nil
local runeSession=0
local initializedRuneTask=nil
local runeRejected={}
local lateRuneReceipts={}
local claimedRuneReceiptSequence=0
local runeLogAt=-90
local function RuneIdentity(task)
	return tostring(task.kind)..':'..tostring(task.key)..(task.kind=='wisdom' and ':'..tostring(task.snapshot.minute) or '')
end
local function ObservedRuneStatus(task)
	return task and (task.kind=='rune' or task.kind=='opening') and type(task.key)=='number'
		and task.key~=-1 and GetRuneStatus(task.key) or -1
end
local function LogRune(event,task,reason,score)
	if not ExecutionConfig.DEBUG or not task then return end
	local now=DotaTime()
	if (event=='active' or event=='admission_rejected') and now-runeLogAt<2 then return end
	runeLogAt=now
	local route=task.openingRoute
	local waypoint=route and route.points[route.index]
	print(string.format('[BOT][RuneTask] run=%s time=%.3f pid=%s event=%s session=%s target=%s rune_status=%s distance=%.1f score=%s reason=%s progress_at=%s started_at=%s retry_at=%s',
		ExecutionConfig.RUN_ID,now,bot:GetPlayerID(),event,tostring(task.runeSession),RuneIdentity(task),ObservedRuneStatus(task),
		task.location and GetUnitToLocationDistance(bot,task.location) or -1,tostring(score),tostring(reason),tostring(task.progressAt),tostring(task.startedAt),tostring(task.retryAt))
		..string.format(' revision=%s phase=%s base_score=%s team_scale=%s finish_until=%s scout_until=%s wait_until=%s',
			RUNE_POLICY_VERSION,tostring(task.phase),tostring(task.baseScore),tostring(task.teamScale),
			tostring(task.finishUntil),tostring(task.scoutUntil),tostring(task.waitUntil))
		..' session_entry='..tostring(task.runeSessionEntry)
		..' pass_by='..tostring(task.passBy)..' pass_by_revision='..RUNE_PASSBY_VERSION
		..(task.kind=='opening' and string.format(' opening_revision=%s group=%s role=%s picker=%s staged=%s enemies=%s recent=%s lower_count=%s ambush=%s wasteland_lower=%s deadline=%s',
			OpeningRune.VERSION,tostring(task.openingGroup),tostring(task.openingRole),tostring(task.openingPicker),
			tostring(task.openingStaged),tostring(task.openingEnemies),tostring(task.openingRecent),
			tostring(task.openingLowerCount),tostring(task.openingAmbush),tostring(task.openingLowerDefense),tostring(task.deadline))
			..string.format(' route_status=%s route_lane=%s route_index=%s route_count=%s waypoint_x=%s waypoint_y=%s waypoint_distance=%.1f step_x=%s step_y=%s move_started_at=%s wait=%s route_rejected=%s',
				tostring(route and route.status),tostring(route and route.lane),tostring(route and route.index),tostring(route and #route.points),
				tostring(waypoint and waypoint.location.x),tostring(waypoint and waypoint.location.y),
				waypoint and GetUnitToLocationDistance(bot,waypoint.location) or -1,
				tostring(route and route.step and route.step.x),tostring(route and route.step and route.step.y),
				tostring(route and route.startedAt),tostring(task.openingWait),tostring(route and route.rejectedReason))
			..string.format(' route_method=%s move_result=%s motion_at=%s departed_at=%s assembled_at=%s',
				tostring(route and route.method),tostring(route and route.moveResult),tostring(route and route.motionAt),
				tostring(task.openingDepartedAt),tostring(task.openingAssembledAt))
			..string.format(' opening_plan=%s journey_index=%s group_count=%s required=%s nearby=%s available=%s advance_at=%s late_terminal_applied=%s members=%s',
				tostring(task.openingPlanID),tostring(task.openingJourneyIndex),tostring(task.openingGroupCount),tostring(task.openingRequired),tostring(task.openingNearby),tostring(task.openingAvailable),
				tostring(task.openingAdvanceAt),tostring(task.openingLateTerminalApplied),tostring(task.openingMembers))
			..string.format(' support=%s threats=%s remembered=%s outnumbered=%s support_members=%s threat_members=%s',
				tostring(task.openingSupport),tostring(task.openingThreats),tostring(task.openingRemembered),tostring(task.openingOutnumbered),
				tostring(task.openingSupportMembers),tostring(task.openingThreatMembers)) or ''))
end
local function RejectRune(task,reason)
	if not task then return end
	bot.THD_RunePickup=nil
	local previous=runeRejected[RuneIdentity(task)]
	local failed=string.find(reason or '','^pickup_')~=nil
	local failures=failed and math.min(4,(previous and previous.failures or 0)+1) or 0
	local delay=failed and math.min(12,failures*3) or ExecutionConfig.RUNE_RESUME_SECONDS
	runeRejected[RuneIdentity(task)]={untilAt=DotaTime()+delay,status=ObservedRuneStatus(task),reason=reason,failures=failures,
		requireTouch=reason=='pickup_native_path_out_of_bounds' or (previous and previous.requireTouch)}
	runeContinuation=nil
	LogRune('released',task,reason,0)
end
local function PickupOutcome(task)
	if not task or not task.pickupIssuedAt then return nil end
	local receipt=MapResources.RuneReceipt(bot)
	if receipt and receipt.sequence>math.max(task.pickupReceiptSequence or 0,claimedRuneReceiptSequence)
		and receipt.time>=task.pickupIssuedAt-0.11 and receipt.time<=(task.pickupReceiptUntil or task.pickupDeadline)
		and (task.pickupRuneType==nil or task.pickupRuneType<0 or receipt.runeType==task.pickupRuneType)
		and task.location and J.GetDistance(receipt.location,task.location)<=350 then
		claimedRuneReceiptSequence=receipt.sequence
		NoteConfirmedRunePickup(task,receipt)
		return {status='COMPLETE',reason='rune_self_activation_confirmed'}
	end
	-- 指令不等于拾取成功：只确认命令之后符已消失，不把消失归因为本Bot取得。
	if ObservedRuneStatus(task)==RUNE_STATUS_MISSING then return {status='COMPLETE',reason='rune_absent_after_pickup'} end
	if DotaTime()>=(task.pickupReceiptUntil or task.pickupDeadline or task.pickupIssuedAt+1.5) then return {status='INVALID',reason='pickup_receipt_pending'} end
	if not bot:IsAlive() or bot:GetHealth()<(task.pickupHealth or 0)-1 then return {status='INVALID',reason='pickup_danger'} end
	if Actions.Protected(bot,nil,true) or bot:GetCurrentActionType()==BOT_ACTION_TYPE_USE_ABILITY
		or J.HasQueuedAction(bot) then return {status='INVALID',reason='pickup_interrupted_by_action'} end
	if task.location then
		local distance=GetUnitToLocationDistance(bot,task.location)
		task.pickupMaxDistance=math.max(task.pickupMaxDistance or 0,distance)
		-- 原生拾取仍在执行时容纳局部绕行；不增加总期限，也不追随无限远的目标。
		local nativePickup=bot:GetCurrentActionType()==BOT_ACTION_TYPE_PICK_UP_RUNE
		if (defenseLane[task.touchMode] or task.openingGroup=='dire_all') and distance>RUNE_PICKUP_DISTANCE then
			return {status='INVALID',reason='pickup_displaced'}
		end
		if distance>(nativePickup and 650 or RUNE_PICKUP_DISTANCE*2) then
			return {status='INVALID',reason=nativePickup and 'pickup_native_path_out_of_bounds' or 'pickup_displaced'}
		end
	end
	return {status='WAITING',reason=DotaTime()>=(task.pickupDeadline or math.huge) and 'pickup_receipt_grace' or 'pickup_confirmation'}
end
local function FinishRune(task,outcome,suspend)
	OpeningRune.Finish(bot,task,outcome)
	if task and task.kind=='rune' and not task.pickupIssuedAt and not task.passBy and bot:IsAlive()
	and (suspend or outcome.reason=='mode_end_unavailable' or outcome.reason=='not_active_mode' or outcome.reason=='strategic_commitment')
	and GetUnitToLocationDistance(bot,task.location)>RUNE_PASSBY_DISTANCE then
		local mode=bot:GetActiveMode()
		yieldedRunes[task.key]={location=task.location,status=ObservedRuneStatus(task),runeType=GetRuneType(task.key),
			mode=IsLaneMission(mode) and mode or nil,mission=CurrentDefenseMission(mode),
			observeUntil=DotaTime()+ExecutionConfig.RUNE_RESUME_SECONDS}
	end
	-- 动作预算结束立即让出模式；迟到的自身激活回执另用短账本核对，不继续占用动作保护。
	-- 符点已空只结束动作任务，尚无自身激活回执的会话仍需保留归因核对。
	if task and task.pickupIssuedAt and outcome.reason~='rune_self_activation_confirmed' then
		local record={};for key,value in pairs(task) do record[key]=value end
		-- 只延长只读回执账本，不延长拾取动作、模式占用或安全边界。
		record.receiptAuditUntil=DotaTime()+10
		record.receiptAuditRelease=outcome.reason
		lateRuneReceipts[#lateRuneReceipts+1]=record
	end
	-- 失败退出同时停止本次仍在执行的拾取，避免零欲望后继续沿原生路径越走越远。
	local issued=bot.THD_LastIssuedAction
	if task and task.pickupIssuedAt and issued and issued.at>=task.pickupIssuedAt
	and issued.kind=='rune_pickup' and bot:GetCurrentActionType()==BOT_ACTION_TYPE_PICK_UP_RUNE
	and not Actions.Protected(bot,nil,true) and not bot:IsUsingAbility() and not J.HasQueuedAction(bot) then
		bot:Action_ClearActions(false);Actions.Forget(bot)
	end
	-- 只取消仍由首轮任务发出的移动；已交给原生或技能的动作不清理。
	if task and task.kind=='opening' and issued and issued.sequence==task.openingMoveSequence
	and issued.kind=='move' and bot:GetActiveMode()==BOT_MODE_RUNE
	and bot:GetCurrentActionType()==BOT_ACTION_TYPE_MOVE_TO and not Actions.Protected(bot,nil,true)
	and not bot:IsUsingAbility() and not J.HasQueuedAction(bot) then
		bot:Action_ClearActions(false);Actions.Forget(bot)
	end
	bot.THD_RunePickup=nil
	if outcome.status=='COMPLETE' then
		if task then runeRejected[RuneIdentity(task)]=nil end
		LogRune('completed',task,outcome.reason,0);runeContinuation=nil
		if task and task.kind=='wisdom' and (outcome.reason=='wisdom_observed_empty' or outcome.reason=='wisdom_batch_consumed') then
			RestoreRuneState(task.snapshot);MarkWisdomRuneConsumed()
		end
	elseif suspend then
		-- 未下单的同一可用普通符保留原有短暂恢复窗口，不刷新起始时间和进度。
		runeContinuation={task=task,modeStart=runeModeStartTime,expiresAt=DotaTime()+ExecutionConfig.RUNE_RESUME_SECONDS}
		LogRune('suspended',task,outcome.reason,task.score)
	elseif task and task.kind=='opening' then
		-- 首轮退出即结束，不写普通符重试/恢复账本。
		LogRune('released',task,outcome.reason,0);runeContinuation=nil
	else RejectRune(task,outcome.reason) end
	-- 空泉沿用批次记忆，普通失败退避 8 秒；探查交给推线时再延长同点退避。
	if task and task.kind=='wisdom' and outcome.reason~='wisdom_observed_empty' and outcome.reason~='wisdom_batch_consumed' then
		MapResources.Defer(bot,'wisdom',task.key,outcome.reason,8,task)
		-- 只有实际执行过的未知泉点探查才观察推线交接；明确可领取的泉沿用原逻辑。
		if task==initializedRuneTask and task.phase=='scout' and not task.resourceClaimAt
		and (outcome.reason=='mode_end_unavailable' or outcome.reason=='strategic_commitment') then
			pendingWisdomScout={task=task,untilAt=DotaTime()+ExecutionConfig.RUNE_RESUME_SECONDS}
			ObserveWisdomScoutHandoff()
		end
	end
	-- 贴符只借一次下单窗口，结束后让原模式重新接手，其守塔上下文仍由原执行器维护。
	local handback=task and task.touchMode and IsLaneMission(task.touchMode) and ExecutionConfig.RUNE_RESUME_SECONDS or nil
	Tasks.Release(bot,'rune',outcome.reason,handback)
	initializedRuneTask=nil
	pendingRuneCandidate=nil
	ClearActiveRuneTarget();ClearWisdomRuneMode()
end
local function PollLateRuneReceipts()
	local receipt=MapResources.RuneReceipt(bot)
	for index=#lateRuneReceipts,1,-1 do
		local task=lateRuneReceipts[index]
		local confirmed=receipt and receipt.sequence>math.max(task.pickupReceiptSequence or 0,claimedRuneReceiptSequence)
			and receipt.time>=task.pickupIssuedAt-0.11 and receipt.time<=task.receiptAuditUntil
			and (not task.pickupRuneType or task.pickupRuneType<0 or receipt.runeType==task.pickupRuneType)
			and J.GetDistance(receipt.location,task.location)<=350
		if confirmed then
			claimedRuneReceiptSequence=receipt.sequence
			NoteConfirmedRunePickup(task,receipt)
			task.openingLateTerminalApplied=OpeningRune.ConfirmLatePickup(bot,task)
			LogRune('completed',task,'rune_self_activation_confirmed_late',0)
			runeRejected[RuneIdentity(task)]=nil;table.remove(lateRuneReceipts,index)
		elseif DotaTime()>=task.receiptAuditUntil then
			if task.receiptAuditRelease=='rune_absent_after_pickup' then
				-- 空点任务已结束；核对到期只说明归属未知，不改记为领取失败。
				LogRune('receipt_audit_expired',task,'rune_absent_without_self_receipt',0)
			else
				LogRune('released',task,task.receiptAuditRelease=='pickup_receipt_pending' and 'pickup_unconfirmed' or 'pickup_receipt_audit_expired',0)
			end
			table.remove(lateRuneReceipts,index)
		end
	end
end
local function NotePickup(task,event)
	if not ExecutionConfig.DEBUG then return end
	local issued=bot.THD_LastIssuedAction
	local position,spawn=bot:GetLocation(),GetRuneSpawnLocation(task.key)
	local action=bot:GetCurrentActionType()
	local receipt=MapResources.RuneReceipt(bot)
	print(string.format('[BOT][RunePickup] run=%s time=%.3f pid=%s session=%s event=%s rune=%s distance=%.1f action=%s queued=%d issued_kind=%s issued_at=%s deadline=%.3f',
		ExecutionConfig.RUN_ID,DotaTime(),bot:GetPlayerID(),tostring(task.runeSession),event,tostring(task.key),GetUnitToLocationDistance(bot,task.location),
		tostring(action),bot:NumQueuedActions(),tostring(issued and issued.kind),tostring(issued and issued.at),task.pickupDeadline or -1)
		..string.format(' rune_status=%s rune_type=%s seen_age=%s action_is_pickup=%s action_is_idle=%s x=%.1f y=%.1f spawn_x=%s spawn_y=%s visible=%s hp=%s rooted=%s stunned=%s invulnerable=%s using_ability=%s',
			tostring(GetRuneStatus(task.key)),tostring(GetRuneType(task.key)),tostring(GetRuneTimeSinceSeen(task.key)),
			tostring(action==BOT_ACTION_TYPE_PICK_UP_RUNE),tostring(action==BOT_ACTION_TYPE_IDLE),position.x,position.y,
			tostring(spawn and spawn.x),tostring(spawn and spawn.y),tostring(spawn and IsLocationVisible(spawn)),
			tostring(bot:GetHealth()),tostring(bot:IsRooted()),tostring(bot:IsStunned()),tostring(bot:IsInvulnerable()),tostring(bot:IsUsingAbility()))
		..string.format(' receipt_sequence=%s receipt_time=%s receipt_type=%s receipt_baseline=%s receipt_until=%s max_distance=%s',
			tostring(receipt and receipt.sequence),tostring(receipt and receipt.time),tostring(receipt and receipt.runeType),tostring(task.pickupReceiptSequence),tostring(task.pickupReceiptUntil),tostring(task.pickupMaxDistance))
		..string.format(' diagnostic_revision=%s kind=%s phase=%s river=%s request_at=%s request_age=%s order_sequence=%s order_age=%s active_mode=%s action_is_move=%s touch_attempted=%s z=%.1f spawn_z=%s receipt_age=%s',
			OpeningRune.VERSION,tostring(task.kind),tostring(task.phase),tostring(task.key==RUNE_POWERUP_1 or task.key==RUNE_POWERUP_2),
			tostring(task.pickupIssuedAt),tostring(task.pickupIssuedAt and DotaTime()-task.pickupIssuedAt),
			tostring(issued and issued.sequence),tostring(issued and DotaTime()-issued.at),tostring(bot:GetActiveMode()),
			tostring(action==BOT_ACTION_TYPE_MOVE_TO),tostring(task.pickupTouchAttempted),position.z,tostring(spawn and spawn.z),
			tostring(receipt and DotaTime()-receipt.time))
		-- 协议标记只说明本次调用可供适配，真实解析结果以原生日志为准。
		..string.format(' caller_pid=%s caller_actor=%s caller_matches_bot=%s native_entity_route=%s opening_entity_protocol=%s river_entity_protocol=%s recent_success_at=%s recent_success_sequence=%s api_return=void',
			tostring(GetBot():GetPlayerID()),tostring(GetBot()):gsub('%s','_'),tostring(GetBot()==bot),
			(task.key==RUNE_POWERUP_1 or task.key==RUNE_POWERUP_2) and 'powerup_1_738' or 'bounty_slot_738',
			(task.kind=='opening' and (task.key==RUNE_POWERUP_1 or task.key==RUNE_POWERUP_2)) and 'RRP2' or 'none',
			(task.key==RUNE_POWERUP_1 or task.key==RUNE_POWERUP_2) and 'RRP2' or 'none',
			tostring(lastConfirmedRunePickup and lastConfirmedRunePickup.at),tostring(lastConfirmedRunePickup and lastConfirmedRunePickup.sequence)))
end
local riverPickupCall
-- 仅供固定7.38的实体解析适配读取当前调用；不领任务、不下单、不刷新任何确认时间。
function THD_OpeningRiverEntityRequest(request)
	local task=riverPickupCall
	local key=tonumber(type(request)=='string' and string.match(request,'^RRP2 ([01])$') or nil)
	if not task or task~=Tasks.Active(bot,'rune') or task.key~=key or not task.runeSession
	or (task.kind~='opening' and task.kind~='rune') then return 'RRP2 pass outside_rune_call' end
	local now=DotaTime()
	if GetBot()~=bot or not bot:IsAlive() or bot:GetActiveMode()~=BOT_MODE_RUNE then return 'RRP2 deny owner_changed' end
	if Actions.Protected(bot,nil,true) then return 'RRP2 deny protected_cast' end
	if task.kind=='opening' then
		if task.phase~='take' or task.openingRole~='picker' or task.openingPicker~=bot:GetPlayerID()
		or not task.openingPlanID then return 'RRP2 deny opening_assignment_changed' end
		if now<0 or now>=(task.deadline or OpeningRune.DEADLINE) then return 'RRP2 deny opening_expired' end
	elseif task.deadline and now>=task.deadline then return 'RRP2 deny task_expired' end
	if task.pickupIssuedAt then
		if now<task.pickupIssuedAt or now>=(task.pickupDeadline or -90) then return 'RRP2 deny pickup_expired' end
	elseif task.kind=='opening' then
		local pickupEnd=task.openingGroup=='dire_check' and task.deadline or OpeningRune.PICKUP_END
		if now>=pickupEnd or now>=(task.finishUntil or -90) then return 'RRP2 deny finish_expired' end
	elseif task.finishUntil and now>=task.finishUntil then return 'RRP2 deny finish_expired' end
	-- 普通approach阶段可直接进入原有拾取入口，不能给它套用首轮12秒或必有finishUntil的门槛。
	local point=task.kind=='opening' and task.openingRuneLocation or GetRuneSpawnLocation(key)
	if not point or not task.location or Geometry.Distance(point,task.location)>1
	or GetRuneStatus(key)~=RUNE_STATUS_AVAILABLE or not IsLocationVisible(point) then return 'RRP2 deny rune_unavailable' end
	return string.format('RRP2 allow %s %d %.0f %.0f %d %.6f %.6f %.6f %.6f',
		task.kind,key,task.runeSession,task.kind=='opening' and task.openingPlanID or 0,bot:GetPlayerID(),now,point.x,point.y,point.z)
end
local function IssuePickup(task,retry)
	local rejected=runeRejected[RuneIdentity(task)]
	-- 原生拾取曾向外绕远时，下一次先用已校验移动贴近符点，不重复同一绕行。
	if not retry and rejected and rejected.requireTouch and GetUnitToLocationDistance(bot,task.location)>48 then
		if task.touchMode then SetRuneOutcome('INVALID','touch_requires_detour');return end
		if not RuneMove(bot,'rune_touch_after_detour',task.location,0.4,24,true) then SetRuneOutcome('INVALID','rune_touch_path_rejected') end
		return
	end
	if not retry then
		-- 新发单接管归因边界；一次真实激活不能同时补记给此前多个会话。
		for index=#lateRuneReceipts,1,-1 do
			LogRune('released',lateRuneReceipts[index],'pickup_receipt_superseded',0)
			table.remove(lateRuneReceipts,index)
		end
	end
	-- 独立的短拾取保护，不覆盖技能/物品保护；补发最多一次，绝不刷新确认期限。
	-- 前后各取一次引擎状态；API返回与记录意图都不等于引擎已经开始拾取。
	NotePickup(task,retry and 'retry_requested' or 'requested')
	if not retry then
		local receipt=MapResources.RuneReceipt(bot)
		task.pickupReceiptSequence=receipt and receipt.sequence or 0
		task.pickupRuneType=GetRuneType(task.key)
	end
	Actions.Forget(bot)
	if (task.kind=='opening' or task.kind=='rune') and (task.key==RUNE_POWERUP_1 or task.key==RUNE_POWERUP_2) then
		-- 同步调用结束即清掉只读引用；原生适配不能在下一帧借用旧任务继续取符。
		riverPickupCall=task
		local ok,detail=pcall(function() bot:Action_PickUpRune(task.key) end)
		riverPickupCall=nil
		if not ok then error(detail,0) end
	else bot:Action_PickUpRune(task.key) end
	-- 命令返回后才建立确认状态，避免下单失败却进入虚假的等待窗口。
	if not retry then
		task.pickupIssuedAt=DotaTime();task.pickupHealth=bot:GetHealth()
		if defenseLane[task.touchMode] or task.openingGroup=='dire_all' then
			task.pickupDeadline=task.pickupIssuedAt+RUNE_DEFEND_TOUCH_SECONDS
			task.pickupReceiptUntil=task.pickupDeadline
		else
			task.pickupDeadline=task.pickupIssuedAt+1.5
			task.pickupReceiptUntil=task.pickupDeadline+0.75
		end
	else task.pickupRetried=true end
	bot.THD_RunePickup={rune=task.key,deadline=task.pickupReceiptUntil or task.pickupDeadline,health=task.pickupHealth}
	Actions.NoteIssued(bot,'rune_pickup',nil,task.location)
	lastRunePickupTime,lastRunePickupLocation=DotaTime(),task.location
	NotePickup(task,retry and 'reissued' or 'issued')
	SetRuneOutcome('WAITING','pickup_confirmation')
end
local runeSpawnLocations={}
local function TouchRuneCandidate()
	if not bot:IsAlive() or bot.isBear or GetGameState()~=GAME_STATE_GAME_IN_PROGRESS or DotaTime()<OpeningRune.DEADLINE then return nil end
	local mode,action=bot:GetActiveMode(),bot:GetCurrentActionType()
	if mode==BOT_MODE_RUNE or (action~=BOT_ACTION_TYPE_MOVE_TO and action~=BOT_ACTION_TYPE_IDLE
		and not (defenseLane[mode] and action==BOT_ACTION_TYPE_MOVE_TO_DIRECTLY)) then return nil end
	if not IsLaneMission(mode) and mode~=BOT_MODE_NONE and mode~=BOT_MODE_LANING and mode~=BOT_MODE_FARM and mode~=BOT_MODE_ROAM then return nil end
	-- 每次回调只比较四个固定点的距离；进入150码才查可见性、状态和安全条件。
	for _,rune in ipairs(nRuneList) do
		local point=runeSpawnLocations[rune] or GetRuneSpawnLocation(rune)
		runeSpawnLocations[rune]=point
		if point then
			local distance=GetUnitToLocationDistance(bot,point)
			if distance<=RUNE_PICKUP_DISTANCE and not X.IsRuneAbandoned(rune)
			and IsLocationVisible(point) and GetRuneStatus(rune)==RUNE_STATUS_AVAILABLE then
				local task=RuneTask({rune=rune,distance=distance,status=RUNE_STATUS_AVAILABLE,wisdom={0,nil,false},wisdomEnter=-9999,minute=0})
				task.phase,task.reason,task.passBy,task.touchMode='pickup_ready','rune_touch_on_route',true,mode
				task.baseScore=defenseLane[mode] and RUNE_DEFEND_TOUCH_DESIRE or RUNE_FINISH_DESIRE
				task.teamScale,task.finishUntil=1,DotaTime()+RUNE_FINISH_SECONDS
				return X.PrepareRuneCandidate(task)
			end
		end
	end
end

function GetDesire()
	PollLateRuneReceipts()
	ObserveWisdomScoutHandoff()
	ObserveRuneHandoffs()
	local active=Tasks.Active(bot,'rune')
	local confirmed=active and PickupOutcome(active)
	if confirmed and confirmed.status=='COMPLETE' then NotePickup(active,confirmed.reason);FinishRune(active,confirmed);return 0 end
	local touch=not active and TouchRuneCandidate() or nil
	local safe,safetyReason=RuneMissionSafe(active or touch)
	if not safe then
		FinishRune(active,{status='INVALID',reason=safetyReason});return 0
	end
	if touch then return Tasks.Offer(bot,'rune',touch.score,touch) end
	if active and active.kind=='opening' then
		local candidate,outcome=X.MakeOpeningCandidate(active,false)
		if outcome then
			FinishRune(candidate or active,outcome)
			return 0
		end
		local pickup=PickupOutcome(active)
		if pickup then
			if pickup.status~='WAITING' then NotePickup(active,pickup.reason);FinishRune(active,pickup);return 0 end
			return Tasks.Offer(bot,'rune',active.openingGroup=='dire_all' and active.score or RUNE_FINISH_DESIRE,active)
		end
		if not CheckRuneProgress(active) then FinishRune(active,{status='INVALID',reason='opening_no_progress'});return 0 end
		-- 评分快照建立后共享进度可能刚更新；报价不能把活动任务的进度回写成旧值。
		for _,field in ipairs({'progressAt','bestDistance','valueProgressAt'}) do candidate[field]=active[field] end
		LogRune('active',candidate,candidate.reason,candidate.score)
		return Tasks.Offer(bot,'rune',candidate.score,candidate)
	end
	if active~=nil then
		local valid,reason=ValidateRuneCandidate(active)
		if not valid then FinishRune(active,{status='INVALID',reason=reason});return 0 end
		if active.kind=='fountain' then
			if bot:DistanceFromFountain()>=100 or not bot:IsInvulnerable() then FinishRune(active,{status='COMPLETE',reason='fountain_exit_complete'});return 0 end
			if J.GetHP(bot)<=0.95 then FinishRune(active,{status='INVALID',reason='fountain_recovery_required'});return 0 end
			return Tasks.Offer(bot,'rune',active.score,active)
		end
		local pickup=PickupOutcome(active)
		if pickup then
			if pickup.status~='WAITING' then NotePickup(active,pickup.reason);FinishRune(active,pickup);return 0 end
			LogRune('active',active,pickup.reason,active.score)
			return Tasks.Offer(bot,'rune',math.max(active.score or 0,RUNE_FINISH_DESIRE),active)
		end
		if active.touchMode then return Tasks.Offer(bot,'rune',active.baseScore,active) end
		RestoreRuneState(active.snapshot)
		if not CheckRuneProgress(active) then
			if active.kind=='rune' then X.MarkRuneAbandoned(active.key) end
			FinishRune(active,{status='INVALID',reason='task_invalid_or_no_progress'});return 0
		end
		if active.kind=='rune' or active.kind=='wisdom' then
			-- 存活任务只复核当前符点、危险与进度，不在Think里重新寻找另一个符。
			Tasks.ObserveValue(bot,'rune',active)
			local score=GetActiveRuneDesire()
			if score<=0 then
				local consumed=activeRuneReason=='wisdom_observed_empty' or activeRuneReason=='wisdom_batch_consumed'
				FinishRune(active,{status=consumed and 'COMPLETE' or 'INVALID',reason=activeRuneReason});return 0
			end
			local baseScore=score
			score=Tasks.ProgressScore(bot,'rune',score)
			if score==baseScore and active.valueProgressAt
			and DotaTime()-active.valueProgressAt<=ExecutionConfig.PROGRESS_VALUE_SECONDS
			and score>=0.2 and score<ExecutionConfig.PROGRESS_VALUE_CAP then
				score=math.min(ExecutionConfig.PROGRESS_VALUE_CAP,score+ExecutionConfig.PROGRESS_VALUE_BONUS)
			end
			LogRune('active',active,activeRuneReason,score)
			active.snapshot=CaptureRuneState()
			return Tasks.Offer(bot,'rune',score,active)
		end
	end
	local interval=OpeningRune.InWindow() and (GetTeam()==TEAM_DIRE and 0 or RUNE_DESIRE_EARLY_INTERVAL)
		or DotaTime()>RUNE_LATE_GAME_TIME and RUNE_DESIRE_LATE_INTERVAL or RUNE_DESIRE_MID_INTERVAL
	local score=Utils.GetCachedModeDesire(bot,'rune',function()
		-- 旧评分使用本地上下文作临时计算，候选只留快照，结束后恢复已提交状态。
		local saved=CaptureRuneState()
		ClearActiveRuneTarget();ClearWisdomRuneMode()
		local value,candidate=ComputeDesire()
		pendingRuneCandidate=value>0 and (candidate or RuneTask(CaptureRuneState())) or nil
		RestoreRuneState(saved)
		return value
	end,interval)
	if score<=0 or pendingRuneCandidate==nil then Tasks.Release(bot,'rune','no_candidate');return 0 end
	local candidate=pendingRuneCandidate
	if candidate.kind=='wisdom' then
		local observation=WisdomObservation(candidate.key)
		if observation and observation.state=='unknown' then score=math.min(score,0.35) end
	end
	local valid,reason=ValidateRuneCandidate(candidate,true)
	if not valid then
		LogRune('admission_rejected',candidate,reason,0)
		Tasks.Release(bot,'rune',reason);pendingRuneCandidate=nil
		if bot.THD_ModeDesireCache then bot.THD_ModeDesireCache.rune=nil end
		return 0
	end
	local rejected=runeRejected[RuneIdentity(candidate)]
	if rejected and DotaTime()<rejected.untilAt and ObservedRuneStatus(candidate)==rejected.status then
		candidate.retryAt=rejected.untilAt;LogRune('admission_rejected',candidate,rejected.reason,0)
		Tasks.Offer(bot,'rune',0,nil);pendingRuneCandidate=nil
		if bot.THD_ModeDesireCache then bot.THD_ModeDesireCache.rune=nil end
		return 0
	end
	return Tasks.Offer(bot,'rune',score,candidate)
end

local function InitializeRuneTask(task,entry)
	if not task then FinishRune(nil,{status='INVALID',reason='no_committed_rune_task'});return false end
	if task==initializedRuneTask then return true end
	local valid,reason=ValidateRuneCandidate(task,true)
	if not valid then FinishRune(task,{status='INVALID',reason=reason});return false end
	if task.kind=='opening' then
		local candidate,outcome=X.MakeOpeningCandidate(task,true)
		if outcome then FinishRune(candidate or task,outcome);return false end
		for key,value in pairs(candidate) do task[key]=value end
		OpeningRune.Commit(bot,task)
	end
	RestoreRuneState(task.snapshot)
	task.runeSessionEntry=entry
	local resume=task and task.resume
	if resume and DotaTime()<resume.expiresAt and ObservedRuneStatus(task)==RUNE_STATUS_AVAILABLE then
		-- 短暂让出模式后延续同一符点的进度与起始时间，不重置未知等待/停滞预算。
		for _,field in ipairs({'startedAt','progressAt','bestDistance','health','runeSession','pickupIssuedAt','pickupDeadline',
			'pickupReceiptUntil','pickupReceiptSequence','pickupRuneType','pickupRetried','pickupHealth','pickupTouchAttempted'}) do task[field]=resume.task[field] end
		-- 已有阶段期限只继承，不用nil清掉本次候选新建的收尾期限。
		for _,field in ipairs({'finishUntil','scoutUntil','waitUntil','valueProgressAt'}) do
			if resume.task[field]~=nil then task[field]=resume.task[field] end
		end
		runeModeStartTime=resume.modeStart
		local resumedValid,resumedReason=ValidateRuneCandidate(task)
		if not resumedValid then FinishRune(task,{status='INVALID',reason=resumedReason});return false end
		LogRune('resumed',task,'same_available_rune',task.score)
	else
		runeModeStartTime=DotaTime();runeSession=runeSession+1
		if task then task.runeSession=runeSession;LogRune('acquired',task,'new_candidate',task.score) end
	end
	runeContinuation=nil
	initializedRuneTask=task
	return true
end

function OnStart()
	Utils.NoteModeStart(bot,'rune')
	local task=Tasks.Start(bot,'rune')
	InitializeRuneTask(task,'mode_start')
	OpeningTrace.Lifecycle(bot,task,'mode_start')
end

function OnEnd()
	local task=Tasks.Active(bot,'rune')
	OpeningTrace.Lifecycle(bot,task,'mode_end')
	local pickup=PickupOutcome(task)
	if pickup and pickup.status~='WAITING' then
		FinishRune(task,pickup)
	else
		-- 顺路任务切出即结束；普通符仍沿用原有恢复规则。
		local suspend=task and not task.passBy and not task.pickupIssuedAt and task.kind=='rune' and bot:IsAlive()
			and ObservedRuneStatus(task)==RUNE_STATUS_AVAILABLE and not J.Retreat.ShouldYield(bot,J.Retreat.HIGH)
		-- 等待拾取时被切出也完整收尾，旧拾取与迟到回执不再脱离任务清理。
		FinishRune(task,{status='INVALID',reason=(suspend or not task) and 'mode_end' or 'mode_end_unavailable'},suspend)
	end
	runeModeStartTime=-9999
end

function X.ExecuteOpeningRune(task)
	if task.openingGroup=='dire_all' and task.phase=='fight' then
		local enemy=task.openingEnemy
		if enemy and J.CanBeAttacked(enemy) and GetUnitToUnitDistance(bot,enemy)<=1000 then
			J.ActionAttackUnit(bot,'opening_dire_fight',enemy,true,0.25)
		end
		return
	end
	if task.openingGroup=='dire_all' and task.phase=='take' then
		if OpeningRune.DireCanTake(bot,task.key,task.location) then IssuePickup(task,false) end
		return
	end
	if task.phase=='take' and task.openingRole=='picker' and task.finishUntil
	and X.CanFinishRune(task.key,GetUnitToLocationDistance(bot,task.location)) then
		if DotaTime()<task.finishUntil then IssuePickup(task,false) end
		return
	end
	if bot:IsRooted() then OpeningTrace.Gate(bot,'rooted');task.openingWait='protected_or_unavailable';return end
	if GetUnitToLocationDistance(bot,task.location)<=OpeningRoute.ArrivalRadius(task) then OpeningTrace.Gate(bot,'at_goal');return end
	local towers=TowerSafety.Observe(bot,'rune_opening')
	if not towers.available then SetRuneOutcome('INVALID','opening_tower_observation_missing');return end
	local point,reason=OpeningRoute.Next(bot,task,towers.towers)
	if not point then
		if reason~='arrived' then SetRuneOutcome('INVALID',reason) end
		return
	end
	-- 恢复旧版目标移动，保留共享施法/避险入口；不把原生绕行切成手工道路小步。
	local feedback={}
	local moved=RuneMove(bot,'rune_opening_'..task.phase,point,0.5,nil,false,feedback)
	OpeningTrace.Move(bot,task,feedback)
	if not moved then
		SetRuneOutcome('INVALID','opening_move_rejected');return
	end
	local issued=bot.THD_LastIssuedAction
	if issued and issued.kind=='move' then task.openingMoveSequence=issued.sequence end
	OpeningRoute.NoteMove(bot,task,feedback)
end

local function ExecuteRuneTask(task)
	if task.kind=='opening' then OpeningTrace.Enter(bot,task,'execute') end
	if J.CanNotUseAction(bot) then OpeningTrace.Gate(bot,'can_not_use_action');return end
	if task.kind=='fountain' then
		-- 出泉任务不落入普通符分支；固定目的地和6秒期限，只重选安全局部路点。
		if bot:DistanceFromFountain()>=100 or not bot:IsInvulnerable() then SetRuneOutcome('COMPLETE','fountain_exit_complete');return end
		local function MoveExit(point)
			local towers=TowerSafety.Observe(bot,'rune_fountain_leave')
			if not towers.available or not Geometry.ValidateMovementSegment(bot:GetLocation(),point,towers.towers,96)
				or not Geometry.ValidateLocalTerrainSegment(bot:GetLocation(),point,true) then return false end
			return RuneMove(bot,'rune_fountain_leave',point,0.4,48)
		end
		local point=task.exitStep
		if point and GetUnitToLocationDistance(bot,point)>48 and MoveExit(point) then return end
		for index,entry in ipairs(LocalRoutes.Journey(bot:GetLocation(),task.location,true)) do
			if index>18 then break end
			if MoveExit(entry.location) then task.exitStep=entry.location;return end
		end
		SetRuneOutcome('INVALID','fountain_exit_no_safe_step');return
	end

    if J.CanNotUseAction(bot)
	or bot:GetCurrentActionType() == BOT_ACTION_TYPE_PICK_UP_RUNE
	or (GetGameState() ~= GAME_STATE_PRE_GAME and GetGameState() ~= GAME_STATE_GAME_IN_PROGRESS)
	then
        OpeningTrace.Gate(bot,'action_or_game_state')
        return
    end

	if J.Retreat.ShouldYield(bot, J.Retreat.HIGH) then
		SetRuneOutcome('INVALID','high_retreat')
		ClearActiveRuneTarget()
		ClearWisdomRuneMode()
		return
	end
	if task.kind=='opening' then return X.ExecuteOpeningRune(task) end
	-- 贴符任务在本次 Think 已复核距离/视野/安全，只能立即拾取，不能改发追符移动。
	if task.touchMode then return IssuePickup(task,false) end

	if wisdomRuneInfo[3] then
		return PickWisdomRune(task)
	end

    local botAttackRange = bot:GetAttackRange() + 550
    if botAttackRange > 1400 then botAttackRange = 1400 end
    local nEnemyHeroes = J.GetEnemiesNearLoc(bot:GetLocation(), botAttackRange)

	if idleRuneTask ~= nil then
		if bot:GetActiveModeDesire() <= 0 then SetRuneOutcome('INVALID','idle_rune_zero_desire');ClearActiveRuneTarget(); return end
		if not ValidateIdleRuneTask() then SetRuneOutcome('INVALID','idle_rune_invalid');ClearActiveRuneTarget(); return end
		ClosestRune = idleRuneTask.rune
	else
		-- 沿用OnStart/同模式交接的符点，执行时只刷新距离。
		if ClosestRune~=nil and ClosestRune~=-1 then ClosestDistance=GetUnitToLocationDistance(bot,GetRuneSpawnLocation(ClosestRune)) end
	end

	if ClosestRune == nil or ClosestRune == -1 then
		SetRuneOutcome('INVALID','missing_execution_target')
		return
	end

	local closestRuneLoc = GetRuneSpawnLocation(ClosestRune)
	if closestRuneLoc == nil then
		SetRuneOutcome('INVALID','missing_execution_location')
		return
	end

	ClosestDistance = GetUnitToLocationDistance(bot, closestRuneLoc)
	nRuneStatus = GetRuneStatus(ClosestRune)

	if idleRuneTask ~= nil then
		-- 局部拾取只执行已验证的精确符点，不沿用普通分支的随机偏移或攻击转移。
		if not IdleRuneSafe(ClosestRune,idleRuneTask.passBy) then SetRuneOutcome('INVALID','idle_rune_unsafe');ClearActiveRuneTarget(); return end
		if ClosestDistance <= RUNE_PICKUP_DISTANCE then
			IssuePickup(task,false)
		else
			if not RuneMove(bot, 'idle_available_rune', closestRuneLoc, 0.35, 120) then SetRuneOutcome('INVALID','idle_rune_path_rejected') end
		end
		return
	end

	if nRuneStatus == RUNE_STATUS_AVAILABLE then
		-- 缓存报价到实际下单之间仍可能出现敌人，最后一步也必须复核危险。
		if X.ShouldAbortRune(ClosestRune,closestRuneLoc,ClosestDistance) then
			SetRuneOutcome('INVALID','rune_enemy_intercept');X.MarkRuneAbandoned(ClosestRune)
			ClearActiveRuneTarget();J.ClearActionsThrottled(bot,'rune_abort_enemy',false,0.2);return
		end
		if ClosestDistance <= RUNE_PICKUP_DISTANCE then
			IssuePickup(task,false)
			return
		end

		if ClosestDistance > RUNE_PICKUP_DISTANCE then
			if J.IsValidHero(nEnemyHeroes[1])
            and J.GetHP(bot) > 0.65
            and J.GetHP(nEnemyHeroes[1]) < 0.45
            and bot:GetHealth() > 500
			then
				J.ActionAttackUnit(bot, "rune_attack_enemy", nEnemyHeroes[1], true, 0.35)
				return
			end

			if not RuneMove(bot, "rune_move_closest", J.GetStableRandomLocation(bot, 'rune_move_closest_'..tostring(ClosestRune), GetRuneSpawnLocation(ClosestRune), 15, 30, 0.8), 0.4) then SetRuneOutcome('INVALID','rune_path_rejected') end
			return
		end
	else
		if X.ShouldAbortRune(ClosestRune, closestRuneLoc, ClosestDistance) then
			SetRuneOutcome('INVALID','rune_missing_enemy_intercept')
			X.MarkRuneAbandoned(ClosestRune)
			ClearActiveRuneTarget()
			J.ClearActionsThrottled(bot, 'rune_abort_enemy_missing', false, 0.2)
			return
		end

        if J.IsValidHero(nEnemyHeroes[1])
        and J.GetHP(bot) > 0.65
        and J.GetHP(nEnemyHeroes[1]) < 0.45
        and bot:GetHealth() > 500
        then
            J.ActionAttackUnit(bot, "rune_attack_enemy_missing", nEnemyHeroes[1], true, 0.35)
            return
        end

		if not RuneMove(bot, "rune_move_spawn", GetRuneSpawnLocation(ClosestRune), 0.4) then SetRuneOutcome('INVALID','rune_spawn_path_rejected') end
		return
	end
 end

function PickWisdomRune(task)
	local observation=task and WisdomObservation(task.key)
	if not observation then SetRuneOutcome('INVALID','wisdom_observation_unavailable');return 0 end
	if observation.identity~=task.resourceIdentity then SetRuneOutcome('INVALID','wisdom_observation_unavailable');return 0 end
	if task.resourceBatch~=MapResources.WisdomBatch() then SetRuneOutcome('INVALID','wisdom_batch_changed');return 0 end
	if observation.state=='empty' then
		MapResources.Log(bot,observation,'consumed','site_observed_empty')
		SetRuneOutcome('COMPLETE','wisdom_observed_empty');return 0
	end
	if MapResources.WisdomConsumed(bot,task.key,observation,task.resourceBatch) then
		MapResources.Log(bot,observation,'consumed','wisdom_batch_consumed')
		SetRuneOutcome('COMPLETE','wisdom_batch_consumed');return 0
	end
	local wisdomLoc=observation.location
	if X.ShouldAbortWisdomRune(wisdomLoc,observation) then
		SetRuneOutcome('INVALID','wisdom_enemy_intercept');MarkWisdomRuneAbandoned()
		J.ClearActionsThrottled(bot,'rune_wisdom_abort_enemy',false,0.2);return 0
	end
	local distance=GetUnitToLocationDistance(bot,wisdomLoc)
	if task.resourceClaimAt and distance>observation.radius then SetRuneOutcome('INVALID','wisdom_claim_area_left');return 0 end
	if observation.state=='ready' and distance<=1000 then
		local blocker=X.GetWisdomRuneBlocker(wisdomLoc)
		if blocker then
			J.ActionAttackUnit(bot,'rune_clear_wisdom_creep',blocker,true,0.35);return 1
		end
	end
	if distance<=math.max(64,observation.radius-32) then
		if observation.state=='unknown' then
			task.resourceUnknownUntil=task.resourceUnknownUntil or DotaTime()+2.5
			if DotaTime()>=task.resourceUnknownUntil then SetRuneOutcome('INVALID','wisdom_observation_timeout');return 0 end
			MapResources.Log(bot,observation,'unknown','await_visible_observation');return 1
		end
		if not task.resourceClaimAt then
			task.resourceClaimAt=DotaTime();task.resourceClaimUntil=math.min(task.deadline,DotaTime()+observation.countdown+2)
		end
		if DotaTime()>=task.resourceClaimUntil then SetRuneOutcome('INVALID','wisdom_claim_timeout');return 0 end
		-- 原生区域机制负责倒计时；不清动作队列，不再以本地等待时间宣称成功。
		MapResources.Log(bot,observation,'claiming','await_native_state_change');return 1
	end
	MapResources.Log(bot,observation,'approach',observation.state=='ready' and 'native_ready' or 'scout_unknown')
	local point,kind=SkillMovement.ResolveMove(bot,'rune_wisdom_move',wisdomLoc)
	if point==nil then SetRuneOutcome('INVALID','wisdom_no_safe_path');return 0 end
	if kind=='detour' then
		Actions.Move(bot,point,24);SkillMovement.NoteTaskMove(bot,'rune_wisdom_move',point,kind)
	else
		Actions.Move(bot,point,24,'direct');SkillMovement.NoteTaskMove(bot,'rune_wisdom_move',point,kind,BOT_ACTION_TYPE_MOVE_TO_DIRECTLY)
	end
	return 1
end

function X.IsSuitableToPickRune()
	if X.IsNearRune(bot) then return true end

	local nEnemyHeroes = J.GetEnemiesNearLoc(bot:GetLocation(), 1200)

	if (bot:GetActiveMode() == BOT_MODE_RETREAT and bot:GetActiveModeDesire() > BOT_MODE_DESIRE_HIGH)
	or (#nEnemyHeroes >= 1 and X.IsIBecameTheTarget(nEnemyHeroes))
	or (bot:WasRecentlyDamagedByAnyHero(4.0) and bot:GetActiveMode() == BOT_MODE_RETREAT)
	or (GetUnitToUnitDistance(bot, GetAncient(GetTeam())) < 2500 and DotaTime() > 0)
	or GetUnitToUnitDistance(bot, GetAncient(GetOpposingTeam())) < 4000
	then
		return false
	end

	return true
end

function X.IsNearRune(hUnit, nDistance)
	if nDistance == nil then nDistance = 600 end
	for _, rune in pairs(nRuneList) do
		local rLoc = GetRuneSpawnLocation(rune)
		if GetUnitToLocationDistance(hUnit, rLoc) <= nDistance then
			return true
		end
	end

	return false
end

function X.IsBountyRune(nRune)
	return nRune == RUNE_BOUNTY_1 or nRune == RUNE_BOUNTY_2
end

function X.IsOwnBountyRune(nRune)
	if not X.IsBountyRune(nRune) then return false end

	local runeLoc = GetRuneSpawnLocation(nRune)
	if runeLoc == nil then return false end

	return GetUnitToLocationDistance(GetAncient(GetTeam()), runeLoc)
		<= GetUnitToLocationDistance(GetAncient(GetOpposingTeam()), runeLoc)
end

function X.GetRuneAbortRadius(nRune)
	if X.IsBountyRune(nRune) and not X.IsOwnBountyRune(nRune) then
		return RUNE_DANGER_ABORT_RADIUS
	end

	if not X.IsBountyRune(nRune) then
		return RUNE_POWER_ABORT_RADIUS
	end

	return RUNE_SAFE_ABORT_RADIUS
end

function X.GetRuneAbandonSeconds(nRune)
	if X.IsBountyRune(nRune) and not X.IsOwnBountyRune(nRune) then
		return RUNE_DANGER_ABANDON_SECONDS
	end

	return RUNE_SAFE_ABANDON_SECONDS
end

function X.MarkRuneAbandoned(nRune)
	if nRune == nil or nRune == -1 then return end

	-- 普通符文遭遇拦截时只短期放弃，避免把未知符点误判为永久已拾取。
	bot.runeAbandonedUntil = bot.runeAbandonedUntil or {}
	bot.runeAbandonedUntil[nRune] = DotaTime() + X.GetRuneAbandonSeconds(nRune)
end

function X.IsRuneAbandoned(nRune)
	return bot.runeAbandonedUntil ~= nil
		and bot.runeAbandonedUntil[nRune] ~= nil
		and bot.runeAbandonedUntil[nRune] > DotaTime()
end

function X.ShouldAbortRune(nRune, runeLoc, runeDistance,context)
	if nRune == nil or nRune == -1 or runeLoc == nil then return true end
	if runeDistance == nil then runeDistance = GetUnitToLocationDistance(bot, runeLoc) end
	local nEnemyHeroes=X.RuneEnemiesNear(bot:GetLocation(),X.GetRuneAbortRadius(nRune),context)
	-- 贴点可短暂收尾，但正在受击或被追打时仍必须让出。
	if runeDistance<=RUNE_PICKUP_DISTANCE then
		return bot:WasRecentlyDamagedByAnyHero(2.0) or bot:WasRecentlyDamagedByTower(2.0)
			or #nEnemyHeroes>=2 or X.IsIBecameTheTarget(nEnemyHeroes)
	end
	if #nEnemyHeroes >= 2 then
		return true
	end

	if not X.IsBountyRune(nRune) then
		-- 河道符靠近中路线，单个可见线上敌人不应直接阻止 bot 拿符。
		local nEnemyHeroesNearRune = X.RuneEnemiesNear(runeLoc,RUNE_POWER_ENEMY_NEAR_RUNE_RADIUS,context)
		if J.IsValidHero(nEnemyHeroesNearRune[1])
		and GetUnitToLocationDistance(nEnemyHeroesNearRune[1], runeLoc) + 150 < runeDistance
		then
			return true
		end

		if X.IsIBecameTheTarget(nEnemyHeroes) then
			return true
		end
	elseif J.IsValidHero(nEnemyHeroes[1]) then
		return true
	end

	if bot:WasRecentlyDamagedByAnyHero(4.0)
	and runeDistance > RUNE_PICKUP_DISTANCE * 2
	then
		return true
	end

	if X.IsSuitableToPickRune() == false then
		return true
	end

	return false
end

function X.IsIBecameTheTarget(hUnitList)
	for _, unit in pairs(hUnitList) do
        if J.IsValid(unit)
		and ((unit:GetAttackTarget() == bot and J.IsInRange(bot, unit, 700))
			or (J.IsInRange(bot, unit, unit:GetAttackRange() + 300) and J.IsChasingTarget(unit, bot)))
		then
			return true
		end
	end

	return false
end

function X.GetWisdomRuneBlocker(vWisdomLoc)
	local blocker = nil
	local blockerDistance = math.huge
	local unitLists = {
		bot:GetNearbyLaneCreeps(WISDOM_RUNE_CLEAR_RADIUS,true),
		bot:GetNearbyNeutralCreeps(WISDOM_RUNE_CLEAR_RADIUS),
	}

	for _, unitList in pairs(unitLists) do
		for _, unit in pairs(unitList or {}) do
			if J.IsValid(unit)
			and unit:IsCreep()
			and GetUnitToLocationDistance(unit, vWisdomLoc) <= WISDOM_RUNE_CLEAR_RADIUS
			then
				local distance = GetUnitToUnitDistance(bot, unit)
				if distance < blockerDistance then
					blocker = unit
					blockerDistance = distance
				end
			end
		end
	end

	return blocker
end

function X.IsWisdomRuneAbandoned(runeSpot)
	return bot.wisdomAbandoned ~= nil
		and bot.wisdomAbandoned[timeInMin] ~= nil
		and bot.wisdomAbandoned[timeInMin][runeSpot] == true
end

function X.ShouldAbortWisdomRune(vWisdomLoc,observation,context)
	if vWisdomLoc == nil then return true end

	local distance = GetUnitToLocationDistance(bot, vWisdomLoc)
	local nEnemyHeroes=X.RuneEnemiesNear(bot:GetLocation(),WISDOM_RUNE_ENEMY_ABORT_RADIUS,context)

	if #nEnemyHeroes >= 2 then
		return true
	end

	if J.IsValidHero(nEnemyHeroes[1]) then
		return true
	end

	observation=observation or (wisdomRuneInfo[2] and WisdomObservation(wisdomRuneInfo[2]))
	if distance > (observation and observation.radius or WISDOM_RUNE_PICKUP_RADIUS)
	and bot:WasRecentlyDamagedByAnyHero(4.0)
	then
		return true
	end

	if X.IsSuitableToPickRune() == false then
		return true
	end

	return false
end

function X.IsUnitAroundLocation(vLoc, nRadius)
    for _, id in pairs(GetTeamPlayers(GetOpposingTeam())) do
		if IsHeroAlive(id) then
			local info = GetHeroLastSeenInfo(id)
			if info ~= nil then
				local dInfo = info[1]
				if dInfo ~= nil and J.GetDistance(vLoc, dInfo.location) <= nRadius and dInfo.time_since_seen < 1.0 then
					return true
				end
			end
		end
	end
	return false
end

function X.RuneEnemiesNear(location,radius,context)
	if not context then return J.GetEnemiesNearLoc(location,radius) end
	local enemies={}
	for _,enemy in ipairs(context.enemies) do
		if GetUnitToLocationDistance(enemy,location)<=radius then enemies[#enemies+1]=enemy end
	end
	return enemies
end

function X.GetRuneTeamPreference(location)
	local closest,bestDistance,bestID=bot,GetUnitToLocationDistance(bot,location),bot:GetPlayerID()
	for index=1,#GetTeamPlayers(GetTeam()) do
		local member=GetTeamMember(index)
		if member and member:IsAlive() then
			local distance,id=GetUnitToLocationDistance(member,location),member:GetPlayerID()
			if distance<bestDistance or (distance==bestDistance and id<bestID) then
				closest,bestDistance,bestID=member,distance,id
			end
		end
	end
	-- 最近队友只是偏好；不猜测其意图、不写跨Bot预订，同距按PlayerID稳定排序。
	return closest==bot and 1 or RUNE_TEAM_OTHER_SCALE
end

function X.CanStartRuneFinish()
	return not J.CanNotUseAction(bot) and J.GetHP(bot)>=0.55 and not J.IsRoshanCommitmentActive(bot)
		and not bot:WasRecentlyDamagedByAnyHero(2.0) and not bot:WasRecentlyDamagedByTower(2.0)
end

function X.CanFinishRune(rune,distance)
	if distance>RUNE_PICKUP_DISTANCE or GetRuneStatus(rune)~=RUNE_STATUS_AVAILABLE or not X.CanStartRuneFinish() then return false end
	local location=GetRuneSpawnLocation(rune)
	local towers=TowerSafety.Observe(bot,'rune_finish')
	return location~=nil and towers.available==true
		and not X.ShouldAbortRune(rune,location,distance)
		and Geometry.ValidateMovementSegment(bot:GetLocation(),location,towers.towers,96)
		and Geometry.ValidateLocalTerrainSegment(bot:GetLocation(),location,true)
end

function X.GetRuneBaseDesire(rune,distance,status,runeType)
	local now=DotaTime();local currentMinute=math.floor(now/60);local currentSecond=now%60
	if now>30*60 and distance>RUNE_VERY_LATE_NEAR_DISTANCE
	or now>RUNE_LATE_GAME_TIME and distance>RUNE_LATE_NEAR_DISTANCE then return 0 end
	if X.IsBountyRune(rune) then
		if status==RUNE_STATUS_AVAILABLE then
			if now>2*60 and now<20*60 then
				if J.IsInLaningPhase() then return X.GetScaledDesire(BOT_MODE_DESIRE_HIGH,distance,RUNE_BOUNTY_MAX_DIST,0.82) end
				return X.GetScaledDesire(BOT_MODE_DESIRE_MODERATE,distance,RUNE_BOUNTY_MAX_DIST,0.78,RUNE_BOUNTY_NON_LANING_SCALE,0.45)
			end
			return X.GetScaledDesire(BOT_MODE_DESIRE_HIGH,distance,RUNE_BOUNTY_MAX_DIST,0.82,RUNE_BOUNTY_NON_LANING_SCALE,0.45)
		elseif status==RUNE_STATUS_UNKNOWN and now>RUNE_BOUNTY_INTERVAL-10
		and (now%RUNE_BOUNTY_INTERVAL<60 or now%RUNE_BOUNTY_INTERVAL>RUNE_BOUNTY_INTERVAL-15) then
			if now>2*60 and now<20*60 then
				if J.IsInLaningPhase() then return X.GetScaledDesire(BOT_MODE_DESIRE_MODERATE,distance,RUNE_BOUNTY_MAX_DIST,0.78) end
				return X.GetScaledDesire(BOT_MODE_DESIRE_LOW,distance,RUNE_BOUNTY_MAX_DIST,0.72,RUNE_BOUNTY_NON_LANING_SCALE,0.45)
			end
			return X.GetScaledDesire(BOT_MODE_DESIRE_HIGH,distance,RUNE_BOUNTY_MAX_DIST,0.82,RUNE_BOUNTY_NON_LANING_SCALE,0.45)
		elseif status==RUNE_STATUS_MISSING and now%RUNE_BOUNTY_INTERVAL>RUNE_BOUNTY_INTERVAL-8 then
			return X.GetScaledDesire(now<20*60 and BOT_MODE_DESIRE_LOW or BOT_MODE_DESIRE_MODERATE,distance,
				RUNE_BOUNTY_MAX_DIST,now<20*60 and 0.70 or 0.76,RUNE_BOUNTY_NON_LANING_SCALE,0.45)
		end
	elseif status==RUNE_STATUS_AVAILABLE then
		if runeType==RUNE_WATER then
			if J.GetHP(bot)<0.6 or J.GetMP(bot)<0.5 then return X.GetScaledDesire(BOT_MODE_DESIRE_HIGH,distance,3200) end
			return X.GetScaledDesire(BOT_MODE_DESIRE_MODERATE,distance,MAX_DIST)
		end
		return X.GetScaledDesire(X.IsPowerRune(rune) and BOT_MODE_DESIRE_HIGH or BOT_MODE_DESIRE_MODERATE,distance,
			MAX_DIST*(X.IsPowerRune(rune) and RUNE_POWER_MAX_DIST_MULTIPLIER or 2.5),X.IsPowerRune(rune) and 0.85 or nil,
			X.IsPowerRune(rune) and RUNE_POWER_NON_LANING_SCALE or nil,X.IsPowerRune(rune) and 0.55 or nil)
	elseif status==RUNE_STATUS_UNKNOWN and now>113 then
		if now<=5*60 then return X.GetScaledDesire(BOT_MODE_DESIRE_MODERATE,distance,MAX_DIST) end
		return X.GetScaledDesire(BOT_MODE_DESIRE_MODERATE,distance,MAX_DIST*(X.IsPowerRune(rune) and RUNE_POWER_MAX_DIST_MULTIPLIER or 2.5),
			X.IsPowerRune(rune) and 0.78 or nil,X.IsPowerRune(rune) and RUNE_POWER_NON_LANING_SCALE or nil,X.IsPowerRune(rune) and 0.55 or nil)
	elseif status==RUNE_STATUS_MISSING and now>60 and currentMinute%2==1 and currentSecond>53 then
		return X.GetScaledDesire(BOT_MODE_DESIRE_MODERATE,distance,MAX_DIST)
	end
	return 0
end

function X.GetRuneValue(rune,distance,status,runeType,teamScale)
	local score=X.GetRuneBaseDesire(rune,distance,status,runeType)
	local phase=status==RUNE_STATUS_AVAILABLE and 'approach' or (status==RUNE_STATUS_UNKNOWN and 'scout' or 'spawn_wait')
	if score<=0 then return 0,phase end
	if status==RUNE_STATUS_AVAILABLE and X.CanFinishRune(rune,distance) then
		score=math.max(score,RUNE_FINISH_DESIRE);phase='pickup_ready'
	elseif status~=RUNE_STATUS_AVAILABLE then score=math.min(score,RUNE_SCOUT_DESIRE_CAP) end
	return score*teamScale,phase
end

function X.GetWisdomValue(observation,teamScale)
	local distance=GetUnitToLocationDistance(bot,observation.location)
	if distance>WISDOM_RUNE_BACKUP_DISTANCE or bot:GetLevel()>=30 then return 0,'approach' end
	local score=X.GetWisdomDesire(observation.location)
	local phase=observation.state=='ready' and 'approach' or 'scout'
	if score<=0 then return 0,phase end
	if observation.state=='unknown' then score=math.min(score,RUNE_SCOUT_DESIRE_CAP)
	elseif observation.state=='ready' and distance<=math.max(64,observation.radius-32) and X.CanStartRuneFinish() then
		score=math.max(score,RUNE_FINISH_DESIRE);phase='claim_ready'
	end
	return score*teamScale,phase
end

function X.PrepareRuneCandidate(candidate)
	local valid=ValidateRuneCandidate(candidate,true)
	if not valid then return nil end
	local rejected=runeRejected[RuneIdentity(candidate)]
	if rejected and DotaTime()<rejected.untilAt and ObservedRuneStatus(candidate)==rejected.status then return nil end
	if candidate.touchMode and rejected and rejected.requireTouch and GetUnitToLocationDistance(bot,candidate.location)>48 then return nil end
	local score=candidate.baseScore
	if not candidate.touchMode and runeContinuation and DotaTime()<runeContinuation.expiresAt and candidate.kind=='rune'
	and RuneIdentity(candidate)==RuneIdentity(runeContinuation.task) and ObservedRuneStatus(candidate)==RUNE_STATUS_AVAILABLE then
		if candidate.phase=='pickup_ready' and runeContinuation.task.finishUntil
		and DotaTime()>=runeContinuation.task.finishUntil then return nil end
		candidate.resume=runeContinuation
		-- 恢复只保留真实进展的短收益，不重新授予固定高分，也不延长原任务预算。
		local at=runeContinuation.task.valueProgressAt
		if at and DotaTime()-at<=ExecutionConfig.PROGRESS_VALUE_SECONDS and score>=0.2 and score<ExecutionConfig.PROGRESS_VALUE_CAP then
			score=math.min(ExecutionConfig.PROGRESS_VALUE_CAP,score+ExecutionConfig.PROGRESS_VALUE_BONUS)
		end
	end
	candidate.score=Tasks.OpportunityScore(bot,score,'rune_candidate',candidate.phase=='pickup_ready' or candidate.phase=='claim_ready')
	return candidate.score>0 and candidate or nil
end

function X.GetRuneCandidate(rune,context,idleState,tryPassBy)
	local location=GetRuneSpawnLocation(rune)
	if not location or X.IsRuneAbandoned(rune) then return nil end
	local distance,status=GetUnitToLocationDistance(bot,location),GetRuneStatus(rune)
	-- 补查期间远处的队友继续回线。恰好贴符时仍可走原有的顺手拾取。
	if distance>RUNE_PICKUP_DISTANCE and OpeningRune.IsDireCheckSite(bot,rune) then return nil end
	if status~=RUNE_STATUS_AVAILABLE and IsRecentlyPickedRuneLocation(location) then return nil end
	local scale=X.GetRuneTeamPreference(location)
	local score,phase=X.GetRuneValue(rune,distance,status,GetRuneType(rune),scale)
	if score<=0 then return nil end
	if X.ShouldAbortRune(rune,location,distance,context) or X.IsEnemyPickRune(rune,context) then X.MarkRuneAbandoned(rune);return nil end
	local passBy=tryPassBy and status==RUNE_STATUS_AVAILABLE and distance<=RUNE_PASSBY_DISTANCE
		and IdleRuneSafe(rune,true) or false
	local idle=nil
	if passBy or idleState=='local' then
		if not passBy and not IdleRuneSafe(rune) then return nil end
		-- 顺路复用现有六秒局部任务、三秒停滞退出和精确取符动作；不加第二套任务。
		idle={rune=rune,expiresAt=DotaTime()+6,progressAt=DotaTime(),bestDistance=distance,nextSafetyAt=DotaTime()+0.5,passBy=passBy}
		if passBy then score=math.max(score,RUNE_PASSBY_DESIRE*scale)
		else score,phase=0.28*scale,'idle' end
	elseif idleState=='owned' and phase~='pickup_ready' then return nil end
	local candidate=RuneTask({rune=rune,distance=distance,status=status,wisdom={0,nil,false},idle=idle,wisdomEnter=-9999,minute=0})
	candidate.phase,candidate.baseScore,candidate.teamScale=phase,score,scale
	candidate.passBy=passBy
	candidate.distance=distance;candidate.reason=passBy and 'rune_pass_by' or ('rune_'..phase)
	if phase=='pickup_ready' then candidate.finishUntil=DotaTime()+RUNE_FINISH_SECONDS end
	if status==RUNE_STATUS_UNKNOWN then candidate.scoutUntil=DotaTime()+RUNE_ACTIVE_STICKY_SECONDS end
	if status==RUNE_STATUS_MISSING then
		local interval=X.IsBountyRune(rune) and RUNE_BOUNTY_INTERVAL or 120
		candidate.waitUntil=(math.floor(DotaTime()/interval)+1)*interval+1.5
	end
	return X.PrepareRuneCandidate(candidate)
end

function X.CanVisitWisdomSpot(spot)
	if spot==(GetTeam()==TEAM_RADIANT and 1 or 2) then return true end
	local tower=GetTower(GetOpposingTeam(),GetTeam()==TEAM_RADIANT and TOWER_BOT_1 or TOWER_TOP_1)
	return tower==nil
end

function X.IsPowerRune(nRuneLoc)
    local nRuneType = GetRuneType(nRuneLoc)

    if nRuneType == RUNE_DOUBLEDAMAGE
    or nRuneType == RUNE_HASTE
    or nRuneType == RUNE_ILLUSION
    or nRuneType == RUNE_INVISIBILITY
    or nRuneType == RUNE_REGENERATION
    or nRuneType == RUNE_ARCANE
	or nRuneType == RUNE_SHIELD
    then
        return true
    end

	return false
end

function X.IsEnemyPickRune(nRune,context)
	local nEnemyHeroes=X.RuneEnemiesNear(bot:GetLocation(),1600,context)
	local vRuneLocation = GetRuneSpawnLocation(nRune)

	if GetUnitToLocationDistance(bot, vRuneLocation) < 600 then return false end

	for _, enemy in pairs(nEnemyHeroes) do
        if J.IsValidHero(enemy)
        and (enemy:IsFacingLocation(vRuneLocation, 30) or GetUnitToLocationDistance(enemy, vRuneLocation) < 600)
        and (GetUnitToLocationDistance(enemy, vRuneLocation) < GetUnitToLocationDistance(bot, vRuneLocation) + 300)
		and (bot:WasRecentlyDamagedByAnyHero(6) and GetUnitToUnitDistance(bot, enemy) < enemy:GetAttackRange() + 300) -- 别被无脑a
        then
            return true
        end
	end

	if #nEnemyHeroes >= 2 then
		return true
	end

	return false
end

function X.GetScaledDesire(nBase, nCurrDist, nMaxDist, nCap, nNonLaningScale, nFarScale)
	-- 最大路程是本次候选的准入边界，不能越界后仍保留基础欲望。
	if nCurrDist>nMaxDist then return 0 end
	if nCap == nil then nCap = 0.65 end
	if nNonLaningScale == nil then nNonLaningScale = 0.3 end
	if nFarScale == nil then nFarScale = 0.2 end
    local desire = Clamp(nBase + RemapValClamped(nCurrDist, 600, nMaxDist, 1 - nBase, 0), 0, nCap)
	if not J.IsInLaningPhase() then
		desire = desire * nNonLaningScale
	elseif bot:GetNetWorth() > 15000 then
		desire = desire * 0.6
	elseif GetUnitToLocationDistance(bot, J.GetEnemyFountain()) < 4300 then
		desire = desire * 0.2
	end

	if nCurrDist > 3300 and not J.IsInLaningPhase() then
		desire = desire * nFarScale
	end
	if DotaTime() > 1800 and nCurrDist > 3000 and J.Utils.CountMissingEnemyHeroes() >= 3 then
		desire = desire * 0.2
	end

	return RemapValClamped(J.GetHP(bot), 0.3, 0.8, desire * 0.3, desire)
end

function X.UpdateWisdom()
	if timeInMin >= 7 and timeInMin % 7 == 0 then
		for i = 1, #GetTeamPlayers( GetTeam() ) do
			local member = GetTeamMember(i)
			-- init
			if member ~= nil and member == bot then
				if bot.wisdom == nil then bot.wisdom = {} end
				if bot.wisdom[timeInMin] == nil then
					bot.wisdom[timeInMin] = { [1] = false, [2] = false } -- radi, dire
				end

				member.wisdom = bot.wisdom
			end

			-- update
			if member ~= nil
			and bot.wisdom ~= nil and bot.wisdom[timeInMin] ~= nil
			and member.wisdom ~= nil and member.wisdom[timeInMin] ~= nil
			then
				if member.wisdom[timeInMin][1] == true and bot.wisdom[timeInMin][1] == false then
					bot.wisdom[timeInMin][1] = true
				end

				if member.wisdom[timeInMin][2] == true and bot.wisdom[timeInMin][2] == false then
					bot.wisdom[timeInMin][2] = true
				end
			end
		end
	end
end

function X.GetMulTime()
	local currWisdomTime = MapResources.WisdomBatch()
	if currWisdomTime >= 7 and currWisdomTime > lastMin then
		lastMin = currWisdomTime
	end
	return lastMin
end

function X.ShouldTryWisdomRune(vLoc)
	return GetUnitToLocationDistance(bot,vLoc)<=WISDOM_RUNE_BACKUP_DISTANCE and X.IsSuitableToPickRune()
end

function X.GetWisdomDesire(vWisdomLoc)
	if (J.IsDefending(bot) and bot:GetActiveModeDesire() > 0.7)
	or J.IsInTeamFight(bot, 1600) then
		return 0
	end

	local nDesire = 0
	local botLevel = bot:GetLevel()
	local distFromLoc = GetUnitToLocationDistance(bot, vWisdomLoc)
	if J.Utils.CountMissingEnemyHeroes() >= 3 then
		distFromLoc = distFromLoc * 2
	end
	if botLevel < 12 then
		nDesire = RemapValClamped(distFromLoc, 5200, 300, BOT_ACTION_DESIRE_HIGH, BOT_ACTION_DESIRE_VERYHIGH )
	elseif botLevel < 18 then
		nDesire = RemapValClamped(distFromLoc, 5200, 300, BOT_ACTION_DESIRE_MODERATE , BOT_ACTION_DESIRE_HIGH )
	elseif botLevel < 25 then
		nDesire = RemapValClamped(distFromLoc, 5200, 300, BOT_ACTION_DESIRE_LOW, BOT_ACTION_DESIRE_HIGH )
	elseif botLevel < 30 then
		nDesire = RemapValClamped(distFromLoc, 5200, 300, BOT_ACTION_DESIRE_NONE , BOT_ACTION_DESIRE_HIGH )
	end

	return nDesire
end

function Think()
	OpeningTrace.Enter(bot,Tasks.Active(bot,'rune'),'think')
	local task=Tasks.Commit(bot,'rune')
	if not task then OpeningTrace.Gate(bot,'no_committed_task');return end
	-- 引擎保留Rune模式时也会重新接任务，不能依赖OnStart完成会话与开局种子的初始化。
	if not InitializeRuneTask(task,'same_mode') then OpeningTrace.Gate(bot,'initialization_rejected');return end
	if task.kind=='opening' then
		-- 逐回调推进任务，敌情沿用开局观察自己的刷新间隔。
		local candidate,outcome=X.MakeOpeningCandidate(task,false)
		if outcome then
			FinishRune(candidate or task,outcome);return
		else
			local previousPhase=task.openingCommittedPhase or task.phase
			for key,value in pairs(candidate) do task[key]=value end
			OpeningRune.Commit(bot,task)
			task.openingCommittedPhase=task.phase
			if previousPhase~=task.phase then LogRune('phase_changed',task,task.reason,task.score) end
		end
	end
	local valid,reason=ValidateRuneCandidate(task)
	if not valid then FinishRune(task,{status='INVALID',reason=reason});return end
	local safe,safetyReason=RuneMissionSafe(task)
	if not safe then FinishRune(task,{status='INVALID',reason=safetyReason});return end
	local pickup=PickupOutcome(task)
	if pickup then
		if pickup.status~='WAITING' then NotePickup(task,pickup.reason);FinishRune(task,pickup)
		else
			-- 回防借用一次拾取动作，到期交还；迟到的回执仍由原账本核对。
			local canRetry=not defenseLane[task.touchMode] and task.openingGroup~='dire_all'
			if canRetry and not task.pickupRetried and DotaTime()>=task.pickupIssuedAt+0.35 and DotaTime()<task.pickupDeadline
				and bot:GetCurrentActionType()~=BOT_ACTION_TYPE_PICK_UP_RUNE
				and GetUnitToLocationDistance(bot,task.location)<=RUNE_PICKUP_DISTANCE then IssuePickup(task,true) end
			-- 补发后仍原地空闲时只尝试一次精确触碰；不延长确认期限、不把到点当领取成功。
			if canRetry and task.pickupRetried and not task.pickupTouchAttempted and DotaTime()>=task.pickupIssuedAt+0.75
			and DotaTime()<task.pickupDeadline and bot:GetCurrentActionType()==BOT_ACTION_TYPE_IDLE
			and GetUnitToLocationDistance(bot,task.location)<=RUNE_PICKUP_DISTANCE then
				task.pickupTouchAttempted=true
				local protection=bot.THD_RunePickup;bot.THD_RunePickup=nil
				local moved=IdleRuneSafe(task.key) and RuneMove(bot,'idle_available_rune',task.location,0.1,1,true)
				bot.THD_RunePickup=protection
				NotePickup(task,moved and 'touch_submitted' or 'touch_rejected')
			end
			if not task.pickupActionLogAt or DotaTime()-task.pickupActionLogAt>=0.35 then
				task.pickupActionLogAt=DotaTime();NotePickup(task,'waiting')
			end
			LogRune('active',task,pickup.reason,task.score)
		end
		return
	end
	if not CheckRuneProgress(task) then
		FinishRune(task,{status='INVALID',reason=task.kind=='opening' and 'opening_no_progress' or 'task_invalid_or_no_progress'});return
	end
	RestoreRuneState(task.snapshot)
	runeExecutionOutcome=nil
	ExecuteRuneTask(task)
	if runeExecutionOutcome then
		if runeExecutionOutcome.status~='WAITING' then FinishRune(task,runeExecutionOutcome);return end
		LogRune('active',task,runeExecutionOutcome.reason,task.score)
	end
	task.snapshot=CaptureRuneState()
end

GetDesire = Actions.GuardDesire(bot,BOT_MODE_RUNE,GetDesire)

-- 仅观察本模式自然返回值，不参与模式选择。
GetDesire = CandidateDebug.Wrap('rune', GetDesire)

-- 入口计数放在保护包装外，才能区分“只报价未进Think”和“Think内被动作门槛拦截”。
local openingDesire=GetDesire
GetDesire=function()
	if ExecutionConfig.DEBUG and DotaTime()<=OpeningRune.DEADLINE then OpeningTrace.Desire(bot,Tasks.Active(bot,'rune')) end
	return openingDesire()
end
