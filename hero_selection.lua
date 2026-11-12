local loadOK, LaneAssignment = pcall(
	require,
	GetScriptDirectory() .. "/THDFuncLib/modes/laning/lane_assignment"
)
local printedLoadError = false
local printedRuntimeError = false

local function FallbackAssignments()
	local team = GetTeam()
	local players = GetTeamPlayers(team) or {}
	if loadOK and LaneAssignment ~= nil then
		local observerIndex = LaneAssignment.GetSoloObserverIndex(team, players)
		return LaneAssignment.BuildFallback(team, #players, observerIndex)
	end

	-- 即使框架加载失败也返回确定性分路，不重新落回原版英雄分路表。
	local safeLane = GetTeam() == TEAM_DIRE and LANE_TOP or LANE_BOT
	local offLane = GetTeam() == TEAM_DIRE and LANE_BOT or LANE_TOP
	-- 加载失败时也按每三人最后补中路，人数增加不会额外挤占边路名额。
	local sequence = {safeLane, offLane, LANE_MID}
	local result = {}
	for index = 1, #players do result[index] = sequence[(index - 1) % 3 + 1] end
	return result
end

function UpdateLaneAssignments()
	if not loadOK or LaneAssignment == nil then
		if not printedLoadError then
			printedLoadError = true
			print("[BOT][LaneAssign] framework load failed: " .. tostring(LaneAssignment))
		end
		return FallbackAssignments()
	end

	local ok, assignments = pcall(LaneAssignment.UpdateLaneAssignments)
	if ok and type(assignments) == "table" then return assignments end
	if not printedRuntimeError then
		printedRuntimeError = true
		print("[BOT][LaneAssign] planner failed: " .. tostring(assignments))
	end
	return FallbackAssignments()
end
