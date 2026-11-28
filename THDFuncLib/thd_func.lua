local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local J = {}
local Illusion = require(GetScriptDirectory()..'/THDFuncLib/illusion')
local ActionIntent = require(GetScriptDirectory()..'/THDFuncLib/action_intent')

local RadiantFountain = Vector( -6619, -6336, 384 )
local DireFountain = Vector( 6928, 6372, 392 )

J.Utils = require( GetScriptDirectory()..'/THDFuncLib/utils')
J.Site = require( GetScriptDirectory()..'/THDFuncLib/aba_site')
J.Retreat = require( GetScriptDirectory()..'/THDFuncLib/modes/retreat/aba_retreat')
local CombatPower = require( GetScriptDirectory()..'/THDFuncLib/combat_power')
local AvoidanceController = nil

local function GetAvoidanceController()
	if AvoidanceController ~= nil then return AvoidanceController end
	local ok, module = pcall(require, GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_controller')
	if ok and type(module) == 'table' then AvoidanceController = module end
	return AvoidanceController
end

local IsModeTurbo = J.Utils.IsModeTurbo
local GetVisibleHealth = J.Utils.GetVisibleHealth

--- Item 相关方法库 ---
function J.HasItem( bot, sItemName )
	local Slot = bot:FindItemSlot( sItemName )
	if Slot >= 0 and Slot <= 5 then	return true end
	return false
end

function J.IsItemAvailable( sItemName )
	local bot = GetBot()
	local slot = bot:FindItemSlot( sItemName )
	if slot >= 0 and slot <= 5
	then
		return bot:GetItemInSlot( slot )
	end
end

function J.IsHaveAegis( bot )
	return bot:FindItemSlot( "item_aegis" ) >= 0
end

function J.DoesTeamHaveAegis()
	local numPlayer = GetTeamPlayers( GetTeam() )
	for i = 1, #numPlayer
	do
		local member = GetTeamMember(i)
		if J.IsValidHero(member)
		and J.IsHaveAegis(member)
		then
			return true
		end
	end
	return false
end

function J.IsTormentor(nTarget)
	return nTarget ~= nil
			and not nTarget:IsNull()
			and nTarget:CanBeSeen()
			and nTarget:IsAlive()
			and string.find(nTarget:GetUnitName(), 'miniboss') ~= nil
end

function J.IsRoshan( nTarget )
	return nTarget ~= nil
			and not nTarget:IsNull()
			and nTarget:CanBeSeen()
			and nTarget:IsAlive()
			and string.find( nTarget:GetUnitName(), "roshan" ) ~= nil
end

function J.IsValidBuilding( nTarget )
	return J.Utils.IsValidBuilding(nTarget)
end

function J.IsValidTarget(nTarget)
	-- NOTE: return J.Utils.IsValidUnit(nTarget) -- ideally it should be IsValidUnit, but a lot of legacy usage causing some problems.
	return J.Utils.IsValidHero(nTarget)
end

local ACTION_THROTTLE_DEFAULT_INTERVAL = 0.35
local ACTION_THROTTLE_DEFAULT_DISTANCE = 160
local ACTION_STABLE_RANDOM_INTERVAL = 1.5

local function GetActionThrottleState(bot)
	if bot.ActionThrottleState == nil then bot.ActionThrottleState = {} end
	return bot.ActionThrottleState
end

local function IsNullUnit(unit)
	if unit == nil then return true end
	if unit.IsNull == nil then return false end
	local ok, result = pcall(function() return unit:IsNull() end)
	if not ok then return false end
	return result == true
end

local GetLocationActionKey

local function GetUnitActionKey(unit)
	if IsNullUnit(unit) then return 'nil' end

	if unit.entindex ~= nil then
		local ok, result = pcall(function() return unit:entindex() end)
		if ok and result ~= nil then return 'ent:' .. tostring(result) end
	end

	if unit.GetEntityIndex ~= nil then
		local ok, result = pcall(function() return unit:GetEntityIndex() end)
		if ok and result ~= nil then return 'idx:' .. tostring(result) end
	end

	local unitName = 'unit'
	if unit.GetUnitName ~= nil then
		local ok, result = pcall(function() return unit:GetUnitName() end)
		if ok and result ~= nil then unitName = tostring(result) end
	end

	local playerId = nil
	if unit.GetPlayerID ~= nil then
		local ok, result = pcall(function() return unit:GetPlayerID() end)
		if ok and result ~= nil then playerId = result end
	elseif unit.GetPlayerOwnerID ~= nil then
		local ok, result = pcall(function() return unit:GetPlayerOwnerID() end)
		if ok and result ~= nil then playerId = result end
	end

	local locKey = 'no_loc'
	if unit.GetLocation ~= nil then
		local ok, loc = pcall(function() return unit:GetLocation() end)
		if ok and loc ~= nil then
			locKey = GetLocationActionKey(loc, 80)
		end
	elseif unit.GetAbsOrigin ~= nil then
		local ok, loc = pcall(function() return unit:GetAbsOrigin() end)
		if ok and loc ~= nil then
			locKey = GetLocationActionKey(loc, 80)
		end
	end

	return table.concat({ unitName, tostring(playerId or -1), locKey }, ':')
end

GetLocationActionKey = function(vLoc, distance)
	if vLoc == nil then return 'nil' end
	if distance == nil then distance = ACTION_THROTTLE_DEFAULT_DISTANCE end
	local x = math.floor(vLoc.x / distance + 0.5) * distance
	local y = math.floor(vLoc.y / distance + 0.5) * distance
	return tostring(x)..':'..tostring(y)
end

function J.GetStableRandomLocation(bot, key, center, minRadius, maxRadius, interval)
	if bot == nil or center == nil then return center end
	if minRadius == nil then minRadius = 0 end
	if maxRadius == nil then maxRadius = minRadius end
	if interval == nil then interval = ACTION_STABLE_RANDOM_INTERVAL end

	local state = GetActionThrottleState(bot)
	local stateKey = 'stable_random_' .. tostring(key)
	local now = GameTime()
	local cached = state[stateKey]
	if cached ~= nil and cached.location ~= nil and now - cached.time < interval then
		return cached.location
	end

	local location = center + RandomVector(RandomInt(minRadius, maxRadius))
	state[stateKey] = { location = location, time = now }
	return location
end

function J.GetStableBotOffset(bot, key, radius, interval)
	if bot == nil then return Vector(0, 0, 0) end
	if radius == nil then radius = 260 end
	if interval == nil then interval = 30.0 end

	local state = GetActionThrottleState(bot)
	local stateKey = 'stable_offset_' .. tostring(key)
	local now = GameTime()
	local cached = state[stateKey]
	if cached ~= nil and cached.offset ~= nil and now - cached.time < interval then
		return cached.offset
	end

	local playerId = nil
	if bot.GetPlayerID ~= nil then
		local ok, result = pcall(function() return bot:GetPlayerID() end)
		if ok then playerId = result end
	end
	if playerId == nil or playerId < 0 then
		if bot.entindex ~= nil then
			local ok, result = pcall(function() return bot:entindex() end)
			if ok then playerId = result end
		end
	end
	if playerId == nil or playerId < 0 then playerId = 0 end
	local angle = (playerId * 137.507764) % 360
	local radians = math.rad(angle)
	local offset = Vector(math.cos(radians) * radius, math.sin(radians) * radius, 0)
	state[stateKey] = { offset = offset, time = now }
	return offset
end

function J.GetStableFormationLocation(bot, key, center, radius, interval)
	if center == nil then return center end
	return center + J.GetStableBotOffset(bot, key, radius, interval)
end

function J.ShouldThrottleAction(bot, actionName, targetKey, interval)
	if bot == nil then return false end
	if interval == nil then interval = ACTION_THROTTLE_DEFAULT_INTERVAL end

	local state = GetActionThrottleState(bot)
	local now = GameTime()
	local last = state[actionName]
	if last ~= nil and last.targetKey == targetKey and now - last.time < interval then
		return true
	end

	state[actionName] = { targetKey = targetKey, time = now }
	return false
end

local ACTION_PRESSURE_STATS = {}

local function IncrementActionPressure(bot, actionType)
	if actionType == nil then return end
	local now = GameTime()
	local stats = ACTION_PRESSURE_STATS[actionType]
	if stats == nil then
		stats = { total = 0, window = 0, windowStart = now, owners = {} }
		ACTION_PRESSURE_STATS[actionType] = stats
	end
	if now - stats.windowStart > 300 then
		stats.window = 0
		stats.windowStart = now
		stats.owners = {}
	end
	stats.total = stats.total + 1
	stats.window = stats.window + 1
	local playerId = -1
	if bot ~= nil and bot.GetPlayerID ~= nil then
		playerId = bot:GetPlayerID()
	elseif bot ~= nil and bot.GetPlayerOwnerID ~= nil then
		playerId = bot:GetPlayerOwnerID()
	end
	stats.owners[playerId] = (stats.owners[playerId] or 0) + 1
end

function J.GetActionPressureStats()
	return ACTION_PRESSURE_STATS
end

function J.PrintActionPressureStats(interval)
	local now = GameTime()
	if J._lastActionPressurePrintTime ~= nil and now - J._lastActionPressurePrintTime < (interval or 300) then return end
	J._lastActionPressurePrintTime = now
	if ACTION_PRESSURE_STATS == nil then return end
	for actionType, stats in pairs(ACTION_PRESSURE_STATS) do
		if stats ~= nil and (stats.window or 0) > 0 then
			print(string.format('[PERF][BotActionPressure] action=%s total=%d window=%d windowStart=%.1f', tostring(actionType), stats.total or 0, stats.window or 0, stats.windowStart or 0))
			if stats.owners ~= nil then
				for playerId, count in pairs(stats.owners) do
					print(string.format('[PERF][BotActionPressureOwner] action=%s player=%s count=%d', tostring(actionType), tostring(playerId), count or 0))
				end
			end
		end
	end
end

function J.ResetActionPressureStats()
	ACTION_PRESSURE_STATS = {}
end

function J.SetTargetIfChanged(bot, target, interval)
	if IsNullUnit(target) then return false end
	local targetKey = GetUnitActionKey(target)
	if J.ShouldThrottleAction(bot, 'set_target', targetKey, interval or 0.5) then return true end
	if bot:GetTarget() == target then return true end
	IncrementActionPressure(bot, 'SetTarget')
	bot:SetTarget(target)
	return true
end

function J.ClearActionsThrottled(bot, actionName, once, interval)
	if bot == nil then return false end
	if actionName == nil then actionName = 'clear_actions' end
	if J.ShouldThrottleAction(bot, actionName, tostring(once), interval or 0.4) then return false end
	ActionIntent.Forget(bot)
	IncrementActionPressure(bot, 'ClearActions')
	bot:Action_ClearActions(once == true)
	return true
end

function J.QueueUseAbilityThrottled(bot, actionName, ability, interval)
	if bot == nil or ability == nil then return false end
	local abilityName = ability.GetName ~= nil and ability:GetName() or tostring(ability)
	if J.ShouldThrottleAction(bot, actionName or 'queue_ability', abilityName, interval or 0.4) then return false end
	IncrementActionPressure(bot, 'ActionQueue_UseAbility')
	bot:ActionQueue_UseAbility(ability); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, ability, "THDFuncLib/thd_func.lua:J.QueueUseAbilityThrottled:300", "ActionQueue_UseAbility", nil, nil, nil) end) end
	return true
end

function J.QueueUseAbilityOnEntityThrottled(bot, actionName, ability, target, interval)
	if bot == nil or ability == nil or IsNullUnit(target) then return false end
	local abilityName = ability.GetName ~= nil and ability:GetName() or tostring(ability)
	local targetKey = abilityName .. ':' .. GetUnitActionKey(target)
	if J.ShouldThrottleAction(bot, actionName or 'queue_ability_entity', targetKey, interval or 0.4) then return false end
	IncrementActionPressure(bot, 'ActionQueue_UseAbilityOnEntity')
	bot:ActionQueue_UseAbilityOnEntity(ability, target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, ability, "THDFuncLib/thd_func.lua:J.QueueUseAbilityOnEntityThrottled:310", "ActionQueue_UseAbilityOnEntity", target, nil, nil) end) end
	return true
end

function J.QueueUseAbilityOnLocationThrottled(bot, actionName, ability, vLoc, interval, distance)
	if bot == nil or ability == nil or vLoc == nil then return false end
	local abilityName = ability.GetName ~= nil and ability:GetName() or tostring(ability)
	local targetKey = abilityName .. ':' .. GetLocationActionKey(vLoc, distance or 120)
	if J.ShouldThrottleAction(bot, actionName or 'queue_ability_location', targetKey, interval or 0.4) then return false end
	IncrementActionPressure(bot, 'ActionQueue_UseAbilityOnLocation')
	bot:ActionQueue_UseAbilityOnLocation(ability, vLoc); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, ability, "THDFuncLib/thd_func.lua:J.QueueUseAbilityOnLocationThrottled:320", "ActionQueue_UseAbilityOnLocation", vLoc, nil, nil) end) end
	return true
end

function J.QueueAttackUnitThrottled(bot, actionName, target, once, interval)
	if bot == nil or IsNullUnit(target) then return false end
	local targetKey = GetUnitActionKey(target)
	if J.ShouldThrottleAction(bot, actionName or 'queue_attack_unit', targetKey, interval or 0.4) then return false end
	IncrementActionPressure(bot, 'ActionQueue_AttackUnit')
	bot:ActionQueue_AttackUnit(target, once == true)
	return true
end

function J.QueueUseAbilityOnTreeThrottled(bot, actionName, ability, treeId, interval)
	if bot == nil or ability == nil or treeId == nil or treeId == 0 then return false end
	local abilityName = ability.GetName ~= nil and ability:GetName() or tostring(ability)
	local targetKey = abilityName .. ':tree:' .. tostring(treeId)
	if J.ShouldThrottleAction(bot, actionName or 'queue_ability_tree', targetKey, interval or 0.6) then return false end
	IncrementActionPressure(bot, 'ActionQueue_UseAbilityOnTree')
	bot:ActionQueue_UseAbilityOnTree(ability, treeId); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, ability, "THDFuncLib/thd_func.lua:J.QueueUseAbilityOnTreeThrottled:339", "ActionQueue_UseAbilityOnTree", treeId, nil, nil) end) end
	return true
end

local function IsStickyTargetValid(target)
	if IsNullUnit(target) or not J.CanBeAttacked(target) then return false end
	if target.IsAlive == nil then return false end
	local ok, alive = pcall(function() return target:IsAlive() end)
	return ok and alive == true
end

function J.GetStickyTarget(bot, stickyKey, candidate, holdInterval, maxDistance)
	if bot == nil then return candidate end
	if holdInterval == nil then holdInterval = 1.5 end

	local state = GetActionThrottleState(bot)
	local stateKey = 'sticky_target_' .. tostring(stickyKey)
	local now = GameTime()
	local entry = state[stateKey]
	if entry ~= nil and entry.target ~= nil and now - entry.time < holdInterval then
		local oldTarget = entry.target
		if IsStickyTargetValid(oldTarget)
		and (maxDistance == nil or GetUnitToUnitDistance(bot, oldTarget) <= maxDistance)
		then
			return oldTarget
		end
	end

	if IsStickyTargetValid(candidate) then
		state[stateKey] = { target = candidate, targetKey = GetUnitActionKey(candidate), time = now }
		return candidate
	end

	state[stateKey] = nil
	return nil
end

function J.ActionAttackUnit(bot, actionName, target, once, interval, credential)
	local accepted, issued = ActionIntent.Attack(bot, target, once, credential and credential.owner, credential)
	if issued then IncrementActionPressure(bot, 'Action_AttackUnit') end
	return accepted
end

local SkillMovement = nil
function J.ActionMoveToLocation(bot, actionName, vLoc, interval, distance, validateStep, feedback, credential)
	-- 可选诊断接收表，不改变旧调用者的布尔返回值与动作策略。
	if feedback then feedback.accepted,feedback.issued,feedback.reason = false,false,nil end
	if vLoc == nil then
		if feedback then feedback.reason = 'missing_location' end
		return false
	end
	local routed, kind, force = false, 'original', false
	-- 只接入明确上报目标的兵线/Rune移动，不推测Valve内部路径。
	if type(actionName)=='string' and (string.sub(actionName,1,10)=='lane_work_' or string.sub(actionName,1,5)=='rune_' or actionName=='idle_available_rune') then
		if SkillMovement == nil then SkillMovement=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_avoidance') end
		vLoc,kind,force=SkillMovement.ResolveMove(bot,actionName,vLoc)
		if vLoc==nil then
			if feedback then feedback.reason = 'skill_route_unavailable'; feedback.route = kind end
			return false
		end
		routed=true
		if kind=='detour' and type(validateStep)=='function' and not validateStep(vLoc) then
			SkillMovement.RejectTaskMove(bot,actionName,'caller_safety')
			if feedback then feedback.reason = 'detour_rejected_by_safety'; feedback.location = vLoc end
			return false
		end
	end
	local accepted, issued = ActionIntent.Move(bot, vLoc, kind=='detour' and 24 or distance, 'move', force, credential and credential.owner, credential)
	if feedback then
		feedback.accepted,feedback.issued,feedback.location,feedback.route = accepted,issued,vLoc,kind
		feedback.reason = accepted and 'accepted' or 'action_submit_rejected'
	end
	if issued then IncrementActionPressure(bot, 'Action_MoveToLocation') end
	if accepted and routed then SkillMovement.NoteTaskMove(bot,actionName,vLoc,kind) end
	return accepted
end

function J.ActionAttackMove(bot, actionName, vLoc, interval, distance, credential)
	local accepted, issued = ActionIntent.Move(bot, vLoc, distance, 'attack_move', false, credential and credential.owner, credential)
	if issued then IncrementActionPressure(bot, 'Action_AttackMove') end
	return accepted
end

----------------------------------------------------------------


function J.GetSpecialModeAllies( bot, nDistance, nMode )

	local allyList = {}
	local numPlayer = GetTeamPlayers( GetTeam() )
	for i = 1, #numPlayer
	do
		local member = GetTeamMember( i )
		if member ~= nil and member:IsAlive()
		then
			if member:IsBot() and member:GetActiveMode() == nMode
				and GetUnitToUnitDistance( member, bot ) <= nDistance
			then
				table.insert( allyList, member )
			end
		end
	end

	return allyList

end


function J.GetSpecialModeAlliesCount( nMode )

	local allyList = J.GetSpecialModeAllies( GetBot(), 99999, nMode )

	return #allyList

end

function J.IsInTeamFight( bot, nRadius )
	if nRadius == nil or nRadius > 1600 then nRadius = 1600 end
	local attackModeAllyList = J.GetNearbyHeroes(bot, nRadius, false, BOT_MODE_ATTACK )
	return #attackModeAllyList >= 2
end

function J.GetTeamFightLocation( bot )
	local team = GetTeam()
	local numPlayer = GetTeamPlayers( team )
	for i = 1, #numPlayer
	do
		local member = GetTeamMember( i )
		if member ~= nil and member:IsAlive()
			and J.IsInTeamFight( member, 1500 )
			and J.GetEnemyCount( member, 1400 ) >= 2
		then
			local allyList = J.GetSpecialModeAllies( member, 1400, BOT_MODE_ATTACK )
			-- 以附近存活的进攻队友取中心；空列表继续查找，避免把地图原点当成 TP 目标。
			if #allyList > 0 then
				local sum = Vector( 0, 0, 0 )
				for _, ally in ipairs( allyList ) do
					sum = sum + ally:GetLocation()
				end
				return sum / #allyList
			end
		end
	end

	return nil

end


function J.IsDefending( bot )
	local mode = bot:GetActiveMode()
	return mode == BOT_MODE_DEFEND_TOWER_TOP
		or mode == BOT_MODE_DEFEND_TOWER_MID
		or mode == BOT_MODE_DEFEND_TOWER_BOT
end

function J.IsAttacking( bot )

	local nAnimActivity = bot:GetAnimActivity()

	if nAnimActivity ~= ACTIVITY_ATTACK
		and nAnimActivity ~= ACTIVITY_ATTACK2
	then
		return false
	end
	if bot:GetAttackPoint() > bot:GetAnimCycle() * 0.99
	then
		return true
	end

	return false
end

function J.IsRetreating( bot, abilityName, options )

	-- 两条撤退判断分支都只查询有效的同队句柄。
	if bot == nil or bot:IsNull() or bot:GetTeam() ~= GetTeam() then
		return false
	end

	if abilityName ~= nil then
		return J.Retreat.ShouldUseAbility(bot, abilityName, options)
	end

	local mode = bot:GetActiveMode()
	local modeDesire = bot:GetActiveModeDesire()
	local bDamagedByAnyHero = bot:WasRecentlyDamagedByAnyHero( 2.0 )

	return ( mode == BOT_MODE_RETREAT and modeDesire > BOT_MODE_DESIRE_MODERATE and bot:DistanceFromFountain() > 0 )
		 or ( mode == BOT_MODE_EVASIVE_MANEUVERS and bDamagedByAnyHero )
		 or J.Retreat.ShouldYield( bot, J.Retreat.HIGH )
		
end

-- 开局抢符模式实际接敌时，一级技能沿用英雄自己的进攻判断和目标。
local function DireOpeningFightTarget(bot)
	local state=bot.THD_ModeTasks and bot.THD_ModeTasks.rune
	local task=state and state.active
	if not task or task.openingGroup~='dire_all' or task.phase~='fight' or bot:GetActiveMode()~=BOT_MODE_RUNE then return nil end
	local enemy=task.openingEnemy
	if enemy and J.CanBeAttacked(enemy) and GetUnitToUnitDistance(bot,enemy)<=1000 then return enemy end
end

function J.IsGoingOnSomeone( bot )

	local mode = bot:GetActiveMode()

	return (mode == BOT_MODE_RUNE and DireOpeningFightTarget(bot) ~= nil)
		or mode == BOT_MODE_ROAM
		or mode == BOT_MODE_TEAM_ROAM
		or mode == BOT_MODE_GANK
		or mode == BOT_MODE_ATTACK
		or mode == BOT_MODE_DEFEND_ALLY

end

----------------------------------------------------------------

--- DotaTime 相关方法库 ---
function J.IsInLaningPhase()
	return DotaTime() < 8 * 60
end

function J.CheckTimeOfDay()
    local cycle = 600
    local time = DotaTime() % cycle
    local night = 300

    if time < night then return "day", time
    else return "night", time
    end
end

function J.GetHP( unit )
	local nCurHealth, nMaxHealth = GetVisibleHealth(unit)
	-- 不可见或已失效的目标不能参与血量决策，按满血处理以避免误判为击杀目标。
	if nCurHealth == nil then return 1 end
	if nCurHealth <= 0 then return 0 end
	return nCurHealth / nMaxHealth
end

function J.GetMP( bot )
	return bot:GetMana() / bot:GetMaxMana()
end

function J.IsEarlyGame()
	if DotaTime() < 8 * 60 then
		return true
	end
	return false
end

function J.IsMidGame()
	if DotaTime() > 8 * 60 and DotaTime() < 18 * 60 then
		return true
	end
	return false
end

function J.IsLateGame()
	if DotaTime() > 18 * 60 then
		return true
	end
	return false
end
----------------------------------------------------------------

--- 距离相关方法库 ---
function J.GetDistance(s, t)
    return math.sqrt((s[1] - t[1]) * (s[1]-t[1]) + (s[2] - t[2]) * (s[2] - t[2]))
end

function J.GetRandomLocationWithinDist(sLoc, minDist, maxDist)
	local randomAngle = math.random() * 2 * math.pi
	local randomDist = math.random(minDist, maxDist)
	local newX = sLoc.x + randomDist * math.cos(randomAngle)
	local newY = sLoc.y + randomDist * math.sin(randomAngle)
	return Vector(newX, newY, sLoc.z)
end

function J.RandomForwardVector(length)
    local offset = RandomVector(length)
    if GetTeam() == TEAM_RADIANT then
        offset.x = offset.x > 0 and offset.x or -offset.x
        offset.y = offset.y > 0 and offset.y or -offset.y
    end
    if GetTeam() == TEAM_DIRE then
        offset.x = offset.x < 0 and offset.x or -offset.x
        offset.y = offset.y < 0 and offset.y or -offset.y
    end
    return offset
end

function J.GetEnemiesAroundAncient(bot, nRadius)
	return J.GetEnemiesAroundLoc(GetAncient(bot:GetTeam()):GetLocation(), nRadius)
end

function J.GetEnemiesAroundLoc(vLoc, nRadius)
	if not nRadius then nRadius = 2000 end
	local cacheKey = 'GetEnemiesAroundLoc'..tostring(nRadius) ..'-'..tostring(J.ToNearest500(vLoc.x))..'-'..tostring(J.ToNearest500(vLoc.y))
	local cacheAliveLimit = nRadius >= 3000 and 1.25 or 0.75
	local cache = J.Utils.GetCachedVars(cacheKey, cacheAliveLimit)
	if cache ~= nil then return cache end

	local nUnitCount = 0
	local ancientLoc = GetAncient(GetBot():GetTeam()):GetLocation()

	-- Check Heroes. 
	for _, id in pairs(GetTeamPlayers(GetOpposingTeam())) do
		if IsHeroAlive(id) then
			local info = GetHeroLastSeenInfo(id)
			if info ~= nil then
				local dInfo = info[1]
				if dInfo ~= nil
				and J.GetLocationToLocationDistance(vLoc, dInfo.location) <= nRadius
				and dInfo.time_since_seen < 5.0
				then
					nUnitCount = nUnitCount + GetHeroLevel(id) / 3
					if J.GetLocationToLocationDistance(ancientLoc, vLoc) < 1600 then
						nUnitCount = nUnitCount + 2 -- Increase weight for critical defense.
					end
				end
			end
		end
	end

	for _, unit in pairs(GetUnitList(UNIT_LIST_ENEMIES))
	do
		if J.IsValid(unit)
		and GetUnitToLocationDistance(unit, vLoc) <= nRadius
		then
			local unitName = unit:GetUnitName()
			if unit:IsCreep() then
				nUnitCount = nUnitCount + 1
				if unit:IsAncientCreep() then
					nUnitCount = nUnitCount + 1
				end
			end
			if J.GetLocationToLocationDistance(ancientLoc, vLoc) < 1600 then nUnitCount = nUnitCount + 2 end
		end
	end

	J.Utils.SetCachedVars(cacheKey, nUnitCount)
	return nUnitCount
end

function J.GetAncientDefenseState(nRadius)
	if not nRadius then nRadius = 4500 end
	local ancientLoc = GetAncient(GetTeam()):GetLocation()
	local cacheKey = 'AncientDefenseState-'..tostring(GetTeam())..'-'..tostring(nRadius)
	return J.Utils.GetCachedOrCompute(cacheKey, 1.25, function()
		local allyHeroes = J.GetAlliesNearLoc(ancientLoc, nRadius)
		local allyTpIds = J.Utils.GetAllyIdsInTpToLocation(ancientLoc, nRadius)
		local enemyPressure = J.GetEnemiesAroundLoc(ancientLoc, nRadius)
		return {
			allyHeroCount = #allyHeroes,
			allyTpCount = #allyTpIds,
			effectiveAllyCount = #allyHeroes + #allyTpIds,
			enemyPressure = enemyPressure,
			hasEnemy = enemyPressure > 0,
		}
	end)
end

function J.GetRoshanTeamState(nRadius)
	if not nRadius then nRadius = 2800 end
	local cacheKey = 'RoshanTeamState-'..tostring(GetTeam())..'-'..tostring(nRadius)
	return J.Utils.GetCachedOrCompute(cacheKey, 1.0, function()
		local roshanLoc = J.GetCurrentRoshanLocation()
		local allyHeroCount = J.CountAliveAlliesNearLoc(roshanLoc, nRadius)
		return {
			allyHeroCount = allyHeroCount,
			isDoingRoshanWithTeam = allyHeroCount >= 3,
		}
	end)
end

function J.CountAliveAlliesNearLoc(vLoc, nRadius)
	local count = 0
	local radiusSqr = nRadius * nRadius
	for i = 1, #GetTeamPlayers(GetTeam()) do
		local member = GetTeamMember(i)
		if member ~= nil
		and member:IsHero()
		and member:IsAlive()
		and not member:IsIllusion()
		and GetUnitToLocationDistanceSqr(member, vLoc) <= radiusSqr
		then
			count = count + 1
		end
	end
	return count
end

function J.CountLastSeenEnemiesNearLoc(vLoc, nRadius, maxSeenAge)
	if maxSeenAge == nil then maxSeenAge = 5.0 end
	local count = 0
	local radiusSqr = nRadius * nRadius
	for _, id in pairs(GetTeamPlayers(GetOpposingTeam())) do
		if IsHeroAlive(id) then
			local info = GetHeroLastSeenInfo(id)
			if info ~= nil then
				local dInfo = info[1]
				if dInfo ~= nil and dInfo.time_since_seen <= maxSeenAge then
					local dx = dInfo.location.x - vLoc.x
					local dy = dInfo.location.y - vLoc.y
					if dx * dx + dy * dy <= radiusSqr then
						count = count + 1
					end
				end
			end
		end
	end
	return count
end

function J.GetAlliesNearLoc( vLoc, nRadius )
	local allies = {}
	for i = 1, #GetTeamPlayers( GetTeam() )
	do
		local member = GetTeamMember( i )
		if member ~= nil
			and member:IsAlive()
			and GetUnitToLocationDistance( member, vLoc ) <= nRadius
		then
			table.insert( allies, member )
		end
	end
	return allies
end

function J.GetEnemiesNearLoc(vLoc, nRadius)

	local enemies = {}
	for _, enemyHero in pairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES))
	do
		if J.IsValidHero(enemyHero)
		and GetUnitToLocationDistance(enemyHero, vLoc) <= nRadius
		and not J.IsSuspiciousIllusion(enemyHero)
		then
			table.insert(enemies, enemyHero)
		end
	end
	return enemies
end

function J.GetNearbyLocationToTp( nLoc )

	local nTeam = GetTeam()
	local nFountain = J.GetTeamFountain()

	if J.GetLocationToLocationDistance( nLoc, nFountain ) <= 2500
	then
		return nLoc
	end

	local targetTower = nil
	local minDist = 99999
	for i=0, 10, 1 do
		local tower = GetTower( nTeam, i )
		if tower ~= nil
			and GetUnitToLocationDistance( tower, nLoc ) < minDist
		then
			 targetTower = tower
			 minDist = GetUnitToLocationDistance( tower, nLoc )
		end
	end

	local watchTowerList = J.Site.GetAllWatchTower()
	for _, watchTower in pairs( watchTowerList )
	do
		if watchTower ~= nil
			and watchTower:GetTeam() == nTeam
			and GetUnitToLocationDistance( watchTower, nLoc ) < minDist - 1300
			and ( not J.IsEnemyHeroAroundLocation( watchTower:GetLocation(), 600 )
					or J.IsAllyHeroAroundLocation( watchTower:GetLocation(), 600 ) )
		then
			 targetTower = watchTower
			 minDist = GetUnitToLocationDistance( watchTower, nLoc ) + 1300
		end
	end

	if targetTower ~= nil
	then
		return J.GetLocationTowardDistanceLocation( targetTower, nLoc, 575 )
	end

	return nFountain

end

function J.GetAverageLevel( bEnemy )
	local count = 0
	local sum = 0
	local nTeam = GetTeam()
	if bEnemy then nTeam = GetOpposingTeam() end
	for i, id in pairs( GetTeamPlayers( nTeam ) )
	do
		sum = sum + GetHeroLevel( id )
		count = count + 1
	end
	local res = sum / count
	return res
end

function J.ToNearest500(num)
    return math.floor(num / 500 + 0.5) * 500
end

--RoundToNearestThousand
function J.ToNearest1000(num)
    return math.floor(num / 1000 + 0.5) * 1000
end

function J.GetLocationToLocationDistance( fLoc, sLoc )

	local x1 = fLoc.x
	local x2 = sLoc.x
	local y1 = fLoc.y
	local y2 = sLoc.y

	return math.sqrt( ( y2-y1 )^2 + ( x2-x1 )^2 )

end

function J.GetLocationTowardDistanceLocation( bot, towardLocation, nDistance )
	local npcBotLocation = bot:GetLocation()
	local tempVector = ( towardLocation - npcBotLocation ) / GetUnitToLocationDistance( bot, towardLocation )
	return npcBotLocation + nDistance * tempVector
end

function J.IsAllyHeroAroundLocation( vLoc, nRadius )
	for i = 1, #GetTeamPlayers( GetTeam() )
	do
		local npcAlly = GetTeamMember( i )
		if npcAlly ~= nil
			and npcAlly:IsAlive()
			and GetUnitToLocationDistance( npcAlly, vLoc ) <= nRadius
		then
			return true
		end
	end
	return false
end


function J.IsEnemyHeroAroundLocation( vLoc, nRadius )
	for i, id in pairs( GetTeamPlayers( GetOpposingTeam() ) )
	do
		if IsHeroAlive( id ) then
			local info = GetHeroLastSeenInfo( id )
			if info ~= nil then
				local dInfo = info[1]
				if dInfo ~= nil
					and J.GetLocationToLocationDistance( vLoc, dInfo.location ) <= nRadius
					and dInfo.time_since_seen < 2.0
				then
					return true
				end
			end
		end
	end
	return false
end

function J.GetNearestLaneFrontLocation( nUnitLoc, bEnemy, fDeltaFromFront )

	local nTeam = GetTeam()
	if bEnemy then nTeam = GetOpposingTeam() end

	local nTopLoc = GetLaneFrontLocation( nTeam, LANE_TOP, fDeltaFromFront )
	local nMidLoc = GetLaneFrontLocation( nTeam, LANE_MID, fDeltaFromFront )
	local nBotLoc = GetLaneFrontLocation( nTeam, LANE_BOT, fDeltaFromFront )

	local nTopDist = J.GetLocationToLocationDistance( nUnitLoc, nTopLoc )
	local nMidDist = J.GetLocationToLocationDistance( nUnitLoc, nMidLoc )
	local nBotDist = J.GetLocationToLocationDistance( nUnitLoc, nBotLoc )

	if nTopDist < nMidDist and nTopDist < nBotDist
	then
		return nTopLoc
	end

	if nBotDist < nMidDist and nBotDist < nTopDist
	then
		return nBotLoc
	end

	return nMidLoc

end

function J.GetLastSeenEnemiesNearLoc(vLoc, nRadius)
	local enemies = {}
	for i, id in pairs( GetTeamPlayers( GetOpposingTeam() ) )
	do
		if IsHeroAlive( id ) then
			local info = GetHeroLastSeenInfo( id )
			if info ~= nil then
				local dInfo = info[1]
				if dInfo ~= nil
					and J.GetLocationToLocationDistance( vLoc, dInfo.location ) <= nRadius
					and dInfo.time_since_seen < 5.0
				then
					table.insert(enemies, id)
				end
			end
		end
	end

	-- J.Utils.SetCachedVars(cacheKey, enemies)
	return enemies
end

function J.GetNumOfAliveHeroes( bEnemy )
	local count = 0
	local nTeam = GetTeam()
	if bEnemy then nTeam = GetOpposingTeam() end
	for i, id in pairs( GetTeamPlayers( nTeam ) )
	do
		if IsHeroAlive( id )
		then
			count = count + 1
		end
	end
	return count
end

function J.GetNumOfTeamTotalKills( bEnemy )
	local count = 0
	local nTeam = GetOpposingTeam()
	if bEnemy then nTeam = GetTeam() end
	for i, id in pairs( GetTeamPlayers( nTeam ) )
	do
		count = count + GetHeroDeaths( id )
	end
	return count
end

local hAllyTeamList = {}
local hEnemyTeamList = {}
function J.GetInventoryNetworth()
	local allyInventoryNet = 0
	local enemyInventoryNet = 0
	if math.floor(DotaTime()) % 2 == 0 then
		for i = 1, #GetTeamPlayers( GetTeam() ) do
			local ally = GetTeamMember(i)
			if ally then
				local itemsCost = 0
				for j = 0, 8 do
					local item = ally:GetItemInSlot(j)
					if item then
						itemsCost = itemsCost + GetItemCost(item:GetName())
					end
				end
				local id = ally:GetPlayerID()
				if hAllyTeamList[id] == nil then hAllyTeamList[id] = 0 end
				if hAllyTeamList[id] < itemsCost then
					hAllyTeamList[id] = itemsCost
				end
			end
		end
		for _, enemy in pairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
			if J.IsValidHero(enemy)
			and not J.IsSuspiciousIllusion(enemy)
			then
				local id = enemy:GetPlayerID()
				local itemsCost = 0
				for i = 0, 8 do
					local item = enemy:GetItemInSlot(i)
					if item then
						itemsCost = itemsCost + GetItemCost(item:GetName())
					end
				end
				if hEnemyTeamList[id] == nil then hEnemyTeamList[id] = 0 end
				if hEnemyTeamList[id] < itemsCost then
					hEnemyTeamList[id] = itemsCost
				end
			end
		end
	end
	for _, networth in pairs(hAllyTeamList) do allyInventoryNet = allyInventoryNet + networth end
	for _, networth in pairs(hEnemyTeamList) do enemyInventoryNet = enemyInventoryNet + networth end

	return allyInventoryNet, enemyInventoryNet
end

function J.GetProperTarget( bot )
	local target = nil
	if ( bot:GetTeam() == GetBot():GetTeam() )
	then
		local enemy=DireOpeningFightTarget(bot)
		if enemy then return enemy end
		target = bot:GetTarget()
	end
	if target == nil and bot:CanBeSeen()
	then
		target = bot:GetAttackTarget()
	end
	if target ~= nil
		and target:GetTeam() == bot:GetTeam()
		and ( target:IsHero() or target:IsBuilding() )
	then
		target = nil
	end
	return target
end

function J.WeAreStronger(bot, radius)
	if radius > 1600 then radius = 1600 end
	local cacheKey = 'WeAreStronger'..tostring(bot:GetPlayerID())..'-'..tostring(radius)
	local cache = J.Utils.GetCachedVars(cacheKey, 0.5)
	if cache ~= nil then return cache end

    local mates = J.GetNearbyHeroes(bot,radius, false, BOT_MODE_NONE);
    local enemies = J.GetNearbyHeroes(bot,radius, true, BOT_MODE_NONE);

    local ourPower = 0;
    local enemyPower = 0;
	local maxOurPower = 0;

    for _, h in pairs(mates) do
		if J.IsValid(h) and h:GetTeam() == GetTeam() and not h:IsIllusion() then
			local power = CombatPower.Estimate(h)
			ourPower = ourPower + power;
			maxOurPower = math.max(maxOurPower, power)
		end
    end

    for _, h in pairs(enemies) do
		if J.IsValid(h) and not J.IsSuspiciousIllusion(h) then
			if J.Utils.IsSpecialOffensiveHero(h:GetUnitName()) then
				enemyPower = enemyPower + CombatPower.Estimate(h);
			end
		end
    end

    local res = #mates > #enemies and ourPower > enemyPower
	J.Utils.SetCachedVars(cacheKey, res)
    return res
end

--以下可少算但不可多算
function J.GetAttackProDelayTime( bot, nCreep )
	if nCreep == nil then
		print('[ERROR] nil creep target')
		print("Stack Trace:", debug.traceback())
		return 0
	end

	local botName = bot:GetUnitName()
	local botAttackRange = bot:GetAttackRange()
	local botAttackPoint = bot:GetAttackPoint()
	local botAttackSpeed = bot:GetAttackSpeed()
	local botProSpeed = bot:GetAttackProjectileSpeed()
	local botMoveSpeed = bot:GetCurrentMovementSpeed()
	local botAttack = CombatPower.GetAttackSnapshot(bot)
	if botAttack == nil then return math.huge end
	local botAttackPointTime = botAttackPoint / botAttackSpeed
	local botAttackIdleTime = botAttack.attackPeriod - botAttackPointTime
	local nLastAttackRemainIdleTime = 0

	if GameTime() - bot:GetLastAttackTime() < botAttackIdleTime
	then
		nLastAttackRemainIdleTime = botAttackIdleTime - ( GameTime() - bot:GetLastAttackTime() )
	end

	local nAttackDamageDelayTime = botAttackPointTime + nLastAttackRemainIdleTime * 0.98
	local nDist = GetUnitToUnitDistance( bot, nCreep )

	if bot:CanBeSeen()
		and bot:GetAttackTarget() == nCreep
		and bot:GetAnimActivity() == 1503
		and bot:GetAnimCycle() < botAttackPoint
	then
		nAttackDamageDelayTime = 0.9 * ( botAttackPoint - bot:GetAnimCycle() ) / botAttackSpeed
	end

	if botAttackRange > 320 then

		local ignoreDist = 39
		if bot:GetPrimaryAttribute() == ATTRIBUTE_INTELLECT then ignoreDist = 59 end

		local projectMoveDist = nDist - ignoreDist

		if projectMoveDist < 0 then projectMoveDist = 0 end

		if projectMoveDist > botAttackRange then projectMoveDist = botAttackRange - 32 end

		nAttackDamageDelayTime = nAttackDamageDelayTime + projectMoveDist / botProSpeed

		if nDist > botAttackRange + ignoreDist / 1.2 then
			nAttackDamageDelayTime = nAttackDamageDelayTime + ( nDist - botAttackRange - ignoreDist / 1.2 ) / botMoveSpeed
		end

	end

	if botAttackRange < 326 and nDist > botAttackRange + 50 then
		nAttackDamageDelayTime = nAttackDamageDelayTime + ( nDist - botAttackRange - 50 ) / botMoveSpeed
	end

	return nAttackDamageDelayTime

end

function J.GetAverageNetworth()
	local cacheKey = 'GetAverageNetworth'..tostring(GetTeam())
	local cache = J.Utils.GetCachedVars(cacheKey, 2)
	if cache ~= nil then return cache end

	local totalNetWorth = 0
	for i = 1, #GetTeamPlayers(GetTeam())
	do
		local member = GetTeamMember(i)
		if J.IsValidHero(member) then
			totalNetWorth = totalNetWorth + member:GetNetWorth()
		end
	end

	local res = totalNetWorth / #GetTeamPlayers(GetTeam())
	J.Utils.SetCachedVars(cacheKey, res)
	return res
end

--未计算技能增强
function J.WillKillTarget( npcTarget, dmg, dmgType, nDelay )

	local targetHealth = GetVisibleHealth(npcTarget)
	if targetHealth == nil then return false end

	local ok, healthRegen = pcall(function() return npcTarget:GetHealthRegen() end)
	local incomingDamage = CombatPower.EstimateIncomingDamage(npcTarget, dmg, dmgType)
	if not ok or type(healthRegen) ~= "number" or type(incomingDamage) ~= "number" then
		return false
	end
	targetHealth = targetHealth + healthRegen * nDelay + 0.8

	local nRealBonus = J.GetTotalAttackWillRealDamage( npcTarget, nDelay )

	local nTotalDamage = incomingDamage + nRealBonus

	return nTotalDamage > targetHealth and nRealBonus < targetHealth - 1

end

--当前点 * 攻击间隔 / 1.0 = 当前时
function J.GetCreepAttackActivityWillRealDamage( nUnit, nTime )

	local bot = GetBot()
	local botLV = bot:GetLevel()
	local gameTime = GameTime()
	local nDamage = 0
	local othersBeEnemy = true

	if nUnit:GetTeam() ~= bot:GetTeam() then othersBeEnemy = false end

	local nCreeps = bot:GetNearbyLaneCreeps( 1600, othersBeEnemy )
	for _, creep in pairs( nCreeps )
	do
		local attack = CombatPower.GetAttackSnapshot(creep)
		if attack ~= nil
			and creep:GetAttackTarget() == nUnit
			and creep:GetAnimActivity() == 1503
			and creep:GetLastAttackTime() < gameTime - 0.2
		then
			local attackPoint	= creep:GetAttackPoint()
			local animCycle	 = creep:GetAnimCycle()
			local attackPerTime = attack.attackPeriod

			if J.IsKeyWordUnit( 'melee', creep )
				and animCycle < attackPoint
				and ( attackPoint - animCycle ) * attackPerTime < nTime * ( 0.99 - botLV / 300 )
			then
				nDamage = nDamage + attack.attackDamage
			end

			if J.IsKeyWordUnit( 'ranged', creep )
				and animCycle < attackPoint
			then
				local nDist = GetUnitToUnitDistance( creep, nUnit ) - 22
				local nProjectSpeed = creep:GetAttackProjectileSpeed()
				local nProjectTime = nDist / ( nProjectSpeed + 1 )
				if ( attackPoint - animCycle ) * attackPerTime + nProjectTime < nTime * ( 0.98 - botLV / 200 )
				then
					nDamage = nDamage + attack.attackDamage
				end
			end

			if J.IsKeyWordUnit( 'siege', creep )
				and animCycle < 0.292 --0.285
			then
				local nDist = GetUnitToUnitDistance( creep, nUnit ) - 28
				local nProjectSpeed = creep:GetAttackProjectileSpeed()
				local nProjectTime = nDist / ( nProjectSpeed + 1 )
				if ( 0.292 - animCycle ) * 0.699 / 0.292 + nProjectTime < nTime * ( 0.9 - botLV / 150 )
				then
					nDamage = nDamage + attack.attackDamage
				end
			end

		end
	end

	return CombatPower.EstimateIncomingDamage(nUnit, nDamage, DAMAGE_TYPE_PHYSICAL, 0)

end


function J.GetCreepAttackProjectileWillRealDamage( nUnit, nTime )

	local nDamage = 0
	local incProj = nUnit:GetIncomingTrackingProjectiles()
	for _, p in pairs( incProj )
	do
		local attack = p.caster ~= nil and CombatPower.GetAttackSnapshot(p.caster) or nil
		if p.is_attack
			and attack ~= nil
		then
			local nProjectSpeed = p.caster:GetAttackProjectileSpeed()
			if p.caster:IsTower() then nProjectSpeed = nProjectSpeed * 0.93 end
			local nProjectDist = nProjectSpeed * nTime * 0.95
			local nDistance	 = GetUnitToLocationDistance( nUnit, p.location )
			if nProjectDist > nDistance * 1.02
			then
				nDamage = nDamage + attack.attackDamage
			end
		end
	end

	return CombatPower.EstimateIncomingDamage(nUnit, nDamage, DAMAGE_TYPE_PHYSICAL, 0)

end


function J.GetTotalAttackWillRealDamage( nUnit, nTime )

	 return J.GetCreepAttackProjectileWillRealDamage( nUnit, nTime ) + J.GetCreepAttackActivityWillRealDamage( nUnit, nTime )

end

function J.IsAnyAllyDefending(bot, lane)
	for _, allyHero in pairs(UnitScan.Units(UNIT_LIST_ALLIED_HEROES))
	do
		if J.IsValidHero(allyHero)
		and J.IsNotSelf(bot, allyHero)
		and allyHero:IsBot()
		then
			local mode = allyHero:GetActiveMode()
			if (mode == BOT_MODE_DEFEND_TOWER_TOP and lane == LANE_TOP)
			or (mode == BOT_MODE_DEFEND_TOWER_MID and lane == LANE_MID)
			or (mode == BOT_MODE_DEFEND_TOWER_BOT and lane == LANE_BOT)
			then
				return true
			end
		end
	end
	return false
end

----------------------------------------------------------------

function J.IsValid( nTarget )
	return nTarget ~= nil
			and not nTarget:IsNull()
			and nTarget:CanBeSeen()
			and nTarget:IsAlive()
			and not nTarget:IsBuilding()
end

function J.IsValidHero( nTarget )
	return J.Utils.IsValidHero(nTarget)
end

function J.CanBeAttacked( unit )
	return  unit ~= nil
			and not unit:IsNull()
			and unit:CanBeSeen()
			and unit:IsAlive()
			and not unit:IsAttackImmune()
			and not unit:IsInvulnerable()
			and not unit:HasModifier("modifier_fountain_glyph")
end

function J.IsSuspiciousIllusion(npcTarget)
	-- 与技能/物品同用公开观察，不再读取单位上的永久真假缓存。
	return Illusion.IsSuspected(npcTarget)
end

function J.CanCastAbilityOnTarget( npcTarget, bIgnoreMagicImmune )

	return npcTarget:CanBeSeen()
			and ( bIgnoreMagicImmune or not npcTarget:IsMagicImmune() )
			and not npcTarget:IsInvulnerable()
			and not J.IsSuspiciousIllusion( npcTarget )
end

function J.CanCastAbility(ability)
	if ability == nil
	or ability:IsNull()
	or ability:IsPassive()
	or ability:IsHidden()
	or not ability:IsTrained()
	or not ability:IsFullyCastable()
	or not ability:IsActivated()
	then
		return false
	end
	return true
end

function J.IsNotSelf(bot, ally)
	if bot:GetUnitName() ~= ally:GetUnitName() then
		return true
	end
	return false
end

local LastGetNearbyHeroesDotaTime = {}
local LastGetNearbyHeroesResult = {}

local NEARBY_HERO_NATIVE_MAX_RADIUS = 1600
local NEARBY_HERO_FALLBACK_RADIUS = 1600
local NEARBY_HERO_CACHE_ALIVE_LIMIT = 0.12

function J.GetNearbyHeroes(bot, nRadius, bEnemy, bBotMode)
	if bot == nil then bot = GetBot() end
	if nRadius == nil then nRadius = NEARBY_HERO_NATIVE_MAX_RADIUS end
	if not bBotMode then bBotMode = BOT_MODE_NONE end

	local radius = math.max(0, nRadius)
	local radiusSqr = radius * radius

	-- 本体与幻象共享玩家ID；按实体和查询参数分隔，避免跨实体或半径进位碰撞。
	local team = GetTeam()
	local tag = tostring(team)..':'..tostring(bot)..':'..tostring(radius)..':'..tostring(bEnemy == true)..':'..tostring(bBotMode)

	if LastGetNearbyHeroesDotaTime[tag] == nil then
    	LastGetNearbyHeroesDotaTime[tag] = -6000
    	LastGetNearbyHeroesResult[tag] = {}
	end

	if GameTime() - LastGetNearbyHeroesDotaTime[tag] > NEARBY_HERO_CACHE_ALIVE_LIMIT then
		LastGetNearbyHeroesDotaTime[tag] = GameTime()
		LastGetNearbyHeroesResult[tag] = {}

		local candidates = {}

		if radius > NEARBY_HERO_FALLBACK_RADIUS then
			if bEnemy then
				candidates = UnitScan.Units(UNIT_LIST_ENEMY_HEROES)
			else
				candidates = UnitScan.Units(UNIT_LIST_ALLIED_HEROES)
			end

			for _, hero in pairs(candidates) do
				if J.IsValidHero(hero)
				and GetUnitToUnitDistanceSqr(bot, hero) <= radiusSqr
				and (bBotMode == BOT_MODE_NONE or (hero:IsBot() and hero:GetActiveMode() == bBotMode))
				then
					table.insert(LastGetNearbyHeroesResult[tag], hero)
				end
			end
		else
			candidates = bot:GetNearbyHeroes(radius, bEnemy, bBotMode)
			if candidates == nil then candidates = {} end

			for _, hero in pairs(candidates) do
				if J.IsValidHero(hero) then
					table.insert(LastGetNearbyHeroesResult[tag], hero)
				end
			end
		end
	end

	-- 缓存命中也核对阵营和可见性；只在需要过滤时复制，保留高频查询的快路径。
	local units = LastGetNearbyHeroesResult[tag]
	local result = nil
	local checkTeam = bot:GetTeam() == team
	for index, hero in ipairs(units) do
		if not J.IsValidHero(hero) or (checkTeam and ((hero:GetTeam() ~= team) ~= (bEnemy == true)))
		or GetUnitToUnitDistanceSqr(bot, hero) > radiusSqr then
			if result == nil then
				result = {}
				for previous = 1, index - 1 do result[#result + 1] = units[previous] end
			end
		elseif result ~= nil then
			result[#result + 1] = hero
		end
	end
	return result or units
end

function J.IsInRange( bot, npcTarget, nRadius )
	if npcTarget == nil or not npcTarget:CanBeSeen() then
		return false
	end

	return GetUnitToUnitDistance( bot, npcTarget ) <= nRadius

end

function J.IsRunning( bot )
	if not bot:IsAlive() then return false end
	return bot:GetAnimActivity() == ACTIVITY_RUN
end

function J.IsChasingTarget( bot, nTarget )
	if J.IsRunning( bot )
		and J.IsRunning( nTarget )
		and bot:IsFacingLocation( nTarget:GetLocation(), 20 )
		and not nTarget:IsFacingLocation( bot:GetLocation(), 150 )
	then
		return true
	end
	return false
end

-- 因幡帝只保护短转身、发单确认、施法前摇和后跳，不锁住枪斗术的普攻增益期。
function J.IsTeiActionProtected(bot)
	if bot == nil or bot:GetUnitName() ~= 'npc_dota_hero_gyrocopter' then return false end
	if ActionIntent.TeiBurstProtected(bot) then return true end
	if ActionIntent.TeiEngagementProtected(bot) then return true end
	if not bot:IsAlive() then bot.THD_TeiActionUntil = nil; bot.THD_TeiBackstep = nil; return false end
	-- 二技能转身期间只允许专属规避模式推进；过期任务不能长期霸占模式。
	local backstep = bot.THD_TeiBackstep
	if backstep ~= nil and DotaTime() <= backstep.expires then return true end
	if DotaTime() < (bot.THD_TeiActionUntil or -90)
	or bot:HasModifier('modifier_ability_thdots_tei02_back') then return true end
	for _, name in ipairs({'ability_thdots_tei01', 'ability_thdots_tei02', 'ability_thdots_tei03', 'ability_thdots_tei04'}) do
		local ability = bot:GetAbilityByName(name)
		if ability ~= nil and (ability:IsInAbilityPhase() or ability:IsChanneling()) then return true end
	end
	return false
end

function J.IsKasenActionProtected(bot)
	return ActionIntent.KasenProtected(bot)
end

function J.CanNotUseAction( bot )
	return ActionIntent.Protected(bot)
			or J.IsTeiActionProtected(bot)
			or (bot.THD_SagumeActionUntil ~= nil and DotaTime() < bot.THD_SagumeActionUntil)
			or J.IsTowerEscapeActive(bot)
			or J.HasQueuedAction( bot )
			or (bot:IsInvulnerable() and not bot:HasModifier('modifier_fountain_invulnerability'))
			or bot:IsCastingAbility()
			or bot:IsUsingAbility()
			or bot:IsChanneling()
			or bot:HasModifier('modifier_ability_thdots_chen01')
			or bot:IsStunned()
			or bot:IsNightmared()
end

function J.IsTowerEscapeActive( bot )
	local controller = GetAvoidanceController()
	return controller ~= nil
		and controller.IsActionLocked ~= nil
		and controller.IsActionLocked(bot)
end

function J.GetTowerEscapeObjectiveGrace()
	local controller = GetAvoidanceController()
	return controller ~= nil and controller.OBJECTIVE_ESCAPE_GRACE or 2.5
end

-- 检查指定技能的前摇和持续施法，避免仅依赖单位状态漏掉前摇窗口。
function J.IsAbilityInChannelPhase(ability)
	if ability == nil then return false end
	if ability.IsNull ~= nil and ability:IsNull() then return false end
	if ability.IsTrained ~= nil and not ability:IsTrained() then return false end

	return (ability.IsInAbilityPhase ~= nil and ability:IsInAbilityPhase())
		or (ability.IsChanneling ~= nil and ability:IsChanneling())
end

function J.GetHeroesTargetingUnit(tUnits, hUnit)
    local tAttackingUnits = {}
    for _, enemyHero in pairs(tUnits) do
        if J.IsValidHero(enemyHero)
		and not J.IsSuspiciousIllusion(enemyHero)
        and (enemyHero:GetAttackTarget() == hUnit or J.IsChasingTarget(enemyHero, hUnit))
        then
            table.insert(tAttackingUnits, enemyHero)
        end
    end

    return tAttackingUnits
end

function J.CanKillTarget( npcTarget, dmg, dmgType )
	local targetHealth = GetVisibleHealth(npcTarget)
	if targetHealth == nil then return false end

	if dmgType == DAMAGE_TYPE_PURE then
		return dmg >= targetHealth
	end

	local incomingDamage = CombatPower.EstimateIncomingDamage(npcTarget, dmg, dmgType)
	return type(incomingDamage) == "number" and incomingDamage >= targetHealth

end

function J.IsSeriouslyRetreating( npcBot, abilityName )
	if abilityName ~= nil then
		return J.Retreat.ShouldUseAbility(npcBot, abilityName, {
			severity = J.Retreat.CRITICAL,
			legacyModeDesire = BOT_MODE_DESIRE_VERYHIGH,
			legacyRequireAwayFromFountain = true,
		})
		or (not npcBot:HasModifier("modifier_fountain_aura_buff")
			and npcBot:GetHealth()/npcBot:GetMaxHealth() < 0.1)
	end
	return J.Retreat.ShouldYield(npcBot, J.Retreat.CRITICAL)
	or (npcBot:GetActiveMode() == BOT_MODE_RETREAT
	and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_VERYHIGH
	and not npcBot:HasModifier("modifier_fountain_aura_buff"))
	or (not npcBot:HasModifier("modifier_fountain_aura_buff")
		and npcBot:GetHealth()/npcBot:GetMaxHealth() < 0.1)
end

function J.IsPushing( bot )

	local mode = bot:GetActiveMode()

	return mode == BOT_MODE_PUSH_TOWER_TOP
		or mode == BOT_MODE_PUSH_TOWER_MID
		or mode == BOT_MODE_PUSH_TOWER_BOT

end

function J.IsDoingRoshan( bot )
	local mode = bot:GetActiveMode()
	return mode == BOT_MODE_ROSHAN
end

J.ROSHAN_COMMITMENT_GRACE = 1.5
J.ROSHAN_MIN_RESPAWN_NORMAL = 8 * 60
J.ROSHAN_MIN_RESPAWN_TURBO = 4 * 60

local function SafeRoshanCommitmentCall(defaultValue, callback)
	local ok, value = pcall(callback)
	if ok then return value end
	return defaultValue
end

local function GetRoshanCommitmentNow()
	local now = SafeRoshanCommitmentCall(nil, function() return DotaTime() end)
	if type(now) ~= 'number' then
		now = SafeRoshanCommitmentCall(0, function() return GameTime() end)
	end
	return type(now) == 'number' and now or 0
end

local function GetRoshanKillClockNow()
	-- 当前 7.38 Bot 运行时的 GetRoshanKillTime() 与 GameTime() 同域，不能再与 DotaTime() 相减。
	local now = SafeRoshanCommitmentCall(nil, function() return GameTime() end)
	if type(now) ~= 'number' then
		now = SafeRoshanCommitmentCall(0, function() return DotaTime() end)
	end
	return type(now) == 'number' and now or 0
end

local function GetLiveRoshanTarget(bot)
	for _, methodName in ipairs({'GetAttackTarget', 'GetTarget'}) do
		if type(bot[methodName]) == 'function' then
			local target = SafeRoshanCommitmentCall(nil, function()
				return bot[methodName](bot)
			end)
			if SafeRoshanCommitmentCall(false, function() return J.IsRoshan(target) end) then
				return target
			end
		end
	end
	return nil
end

local function GetRoshanCommitmentState(bot, updateState)
	local snapshot = {
		active = false,
		rawMode = false,
		modeDesire = 0,
		reason = 'invalid_bot',
		target = nil,
		targetName = 'none',
		killGameTime = 0,
		killAge = -1,
		lastEvidenceAge = -1,
		graceRemaining = 0,
	}
	if bot == nil then return snapshot end

	local now = GetRoshanCommitmentNow()
	local alive = SafeRoshanCommitmentCall(false, function() return bot:IsAlive() end)
	local mode = SafeRoshanCommitmentCall(BOT_MODE_NONE, function() return bot:GetActiveMode() end)
	snapshot.rawMode = mode == BOT_MODE_ROSHAN
	if not alive or not snapshot.rawMode then
		if updateState then bot.THDRoshanCommitmentState = nil end
		snapshot.reason = alive and 'not_roshan_mode' or 'bot_dead'
		return snapshot
	end

	local state = bot.THDRoshanCommitmentState
	if state == nil then state = {} end
	local desire = SafeRoshanCommitmentCall(0, function() return bot:GetActiveModeDesire() end)
	if type(desire) ~= 'number' then desire = 0 end
	snapshot.modeDesire = desire

	local target = GetLiveRoshanTarget(bot)
	snapshot.target = target
	if target ~= nil then
		snapshot.targetName = SafeRoshanCommitmentCall('npc_dota_roshan', function()
			return target:GetUnitName()
		end)
	end

	local killTime = SafeRoshanCommitmentCall(0, function() return GetRoshanKillTime() end)
	if type(killTime) ~= 'number' then killTime = 0 end
	snapshot.killGameTime = killTime
	if killTime > 0 then
		snapshot.killAge = math.max(0, GetRoshanKillClockNow() - killTime)
	end

	local turbo = SafeRoshanCommitmentCall(false, function() return IsModeTurbo() end)
	local minimumRespawn = turbo and J.ROSHAN_MIN_RESPAWN_TURBO or J.ROSHAN_MIN_RESPAWN_NORMAL
	local knownDead = target == nil
		and snapshot.killAge >= 0
		and snapshot.killAge < minimumRespawn
	local hasPositiveDesire = desire > BOT_MODE_DESIRE_NONE
	local hasEvidence = target ~= nil or (hasPositiveDesire and not knownDead)

	if hasEvidence then
		snapshot.active = true
		snapshot.reason = target ~= nil and 'live_target' or 'positive_desire'
		if updateState then
			state.lastEvidenceAt = now
			state.lastEvidenceReason = snapshot.reason
			bot.THDRoshanCommitmentState = state
		end
	elseif knownDead then
		-- 击杀后的默认 Roshan 模式可能仍短暂占优；死亡窗口内不能续用旧证据自锁。
		snapshot.reason = 'roshan_dead_window'
		if updateState then
			state.lastEvidenceAt = nil
			state.lastEvidenceReason = nil
			bot.THDRoshanCommitmentState = state
		end
	else
		local lastEvidenceAt = state.lastEvidenceAt
		if type(lastEvidenceAt) == 'number' then
			snapshot.lastEvidenceAge = math.max(0, now - lastEvidenceAt)
			snapshot.graceRemaining = math.max(0,
				J.ROSHAN_COMMITMENT_GRACE - snapshot.lastEvidenceAge)
			if snapshot.graceRemaining > 0 then
				snapshot.active = true
				snapshot.reason = 'evidence_grace'
			else
				snapshot.reason = 'evidence_expired'
			end
		else
			snapshot.reason = 'no_evidence'
		end
		if updateState then bot.THDRoshanCommitmentState = state end
	end

	if snapshot.lastEvidenceAge < 0 and type(state.lastEvidenceAt) == 'number' then
		snapshot.lastEvidenceAge = math.max(0, now - state.lastEvidenceAt)
	end
	return snapshot
end

-- 仅有效目标、可执行接近欲望或短暂证据宽限拥有 Roshan 所有权。
function J.IsRoshanCommitmentActive(bot)
	return GetRoshanCommitmentState(bot, true).active
end

-- 调试读取不得刷新证据时间，避免日志开关改变模式仲裁结果。
function J.GetRoshanCommitmentDebugSnapshot(bot)
	local snapshot = GetRoshanCommitmentState(bot, false)
	snapshot.pitDistance = SafeRoshanCommitmentCall(-1, function()
		return GetUnitToLocationDistance(bot, J.GetCurrentRoshanLocation())
	end)
	local teamState = SafeRoshanCommitmentCall(nil, function()
		return J.GetRoshanTeamState(2800)
	end)
	snapshot.alliesNearPit = type(teamState) == 'table'
		and tonumber(teamState.allyHeroCount) or -1
	return snapshot
end

function J.GetCurrentRoshanLocation()
	if J.CheckTimeOfDay() == 'day'
	then
		return J.Utils.RadiantRoshanLoc
	else
		return J.Utils.DireRoshanLoc
	end
end

function J.HasQueuedAction( bot )
	if bot ~= GetBot()
	then
		return false
	end
	return bot:NumQueuedActions() > 0
end

function J.IsKeyWordUnit( keyWord, uUnit )

	if string.find( uUnit:GetUnitName(), keyWord ) ~= nil
	then
		return true
	end

	return false
end

function J.GetTeamFountain()
	local Team = GetTeam()
	if Team == TEAM_DIRE
	then
		return DireFountain
	else
		return RadiantFountain
	end
end

function J.GetEnemyFountain()
	local Team = GetTeam()

	if Team == TEAM_DIRE
	then
		return RadiantFountain
	else
		return DireFountain
	end
end

local killTime = 0.0
function J.IsRoshanAlive()
	if GetRoshanKillTime() > killTime
    then
        killTime = GetRoshanKillTime()
    end

    if GetRoshanKillTime() == 0
	or GetRoshanKillClockNow() - killTime > (IsModeTurbo() and (6 * 60) or (11 * 60))
    then
        return true
    end

    return false
end

function J.GetAttackProjectileDamageByRange( nUnit, nRadius )
	local nDamage = 0
	local incProj = nUnit:GetIncomingTrackingProjectiles()
	for _, p in pairs( incProj )
	do
		if p.is_attack and p.caster ~= nil
			and GetUnitToLocationDistance( nUnit, p.location ) < nRadius
		then
			local attack = CombatPower.GetAttackSnapshot(p.caster)
			if attack == nil then return math.huge end
			nDamage = nDamage + attack.attackDamage
		end
	end
	return nDamage
end


function J.GetAllyList( bot, nRadius )
	if nRadius > 1600 then nRadius = 1600 end
	local nRealAllyList = {}
	local nCandidate = J.GetNearbyHeroes(bot, nRadius, false, BOT_MODE_NONE )
	if #nCandidate <= 1 then return nCandidate end

	for _, ally in pairs( nCandidate )
	do
		if ally ~= nil and ally:IsAlive()
			and not ally:IsIllusion()
		then
			table.insert( nRealAllyList, ally )
		end
	end
	return nRealAllyList
end


function J.GetAllyCount( bot, nRadius )
	local nRealAllyList = J.GetAllyList( bot, nRadius )
	return #nRealAllyList
end

function J.GetEnemyList( bot, nRadius )
	if nRadius > 1600 then nRadius = 1600 end
	local nRealEnemyList = {}
	local nCandidate = J.GetNearbyHeroes(bot, nRadius, true, BOT_MODE_NONE )
	if nCandidate[1] == nil then return nCandidate end

	for _, enemy in pairs( nCandidate )
	do
		-- 附近列表可能残留已移除的单位句柄；先验证，再读取存活和敌方可见信息。
		if enemy ~= nil and type(enemy) == "table" and not enemy:IsNull() and enemy:CanBeSeen() and enemy:IsAlive()
			and not J.IsSuspiciousIllusion( enemy )
		then
			table.insert( nRealEnemyList, enemy )
		end
	end
	return nRealEnemyList
end

function J.GetEnemyCount( bot, nRadius )
	local nRealEnemyList = J.GetEnemyList( bot, nRadius )
	return #nRealEnemyList
end

function J.GetAroundTargetAllyHeroCount( target, nRadius )
	local heroList = J.GetAlliesNearLoc( target:GetLocation(), nRadius )
	return #heroList
end

return J
