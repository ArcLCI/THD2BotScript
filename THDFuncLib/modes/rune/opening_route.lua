-- 首轮只跟踪同一任务的原生目标移动；不生成或强制追逐道路投影节点。
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Geometry=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local R={}

function R.ArrivalRadius(task)
	return task.phase=='travel' and task.openingJourneyIndex==1 and 500 or (task.arrivalRadius or 120)
end
local function Route(task)
	local route=task.openingRoute
	if not route or Geometry.Distance(route.goal,task.location)>1 then
		route={goal=task.location,points={{location=task.location}},index=1,status='await_move',method='native_goal'}
		task.openingRoute=route
	end
	return route
end

function R.Next(bot,task,towers)
	local route=Route(task)
	if GetUnitToLocationDistance(bot,task.location)<=R.ArrivalRadius(task) then
		route.status='arrived';return nil,'arrived'
	end
	local safe,reason=Geometry.ValidateMovementSegment(bot:GetLocation(),task.location,towers,96)
	if not safe then route.status='blocked';route.rejectedReason=reason;return nil,'opening_tower_route_rejected' end
	-- 原生移动负责绕过基地建筑、坡口和树林；不要求长途直线全程可见或逐点可通行。
	-- 技能绕行仍在RuneMove的共享入口逐段验证，这里只提供当前阶段的真实目的地。
	route.rejectedReason=nil
	return task.location
end

function R.NoteMove(bot,task,feedback)
	local route=task.openingRoute
	if not route then return end
	local now=DotaTime()
	route.step=feedback and feedback.location or task.location
	route.moveResult=feedback and feedback.issued and 'issued' or 'reused'
	route.status=feedback and feedback.route=='detour' and 'skill_detour' or 'native_goal'
	if route.startedAt then return end
	-- 下单/复用只启动预算；后续必须看到实际位移，不能把不断重发当作移动进度。
	route.startedAt,route.progressAt=now,now
	route.position=bot:GetLocation()
	route.bestDistance=GetUnitToLocationDistance(bot,task.location)
	task.progressAt=now
end

function R.CheckProgress(bot,task)
	local route=task.openingRoute
	local now,distance=DotaTime(),GetUnitToLocationDistance(bot,task.location)
	if distance<=R.ArrivalRadius(task) then
		if route then route.status='arrived';route.pausedAt=nil end
		task.progressAt=now;task.openingWait='at_goal';return true
	end
	if not route or not route.startedAt then task.openingWait='await_first_move';return true end
	if J.CanNotUseAction(bot) or bot:IsRooted() then
		route.pausedAt=route.pausedAt or now;task.openingWait='protected_or_unavailable';return true
	end
	local position=bot:GetLocation()
	if route.pausedAt then
		route.progressAt=route.progressAt+now-route.pausedAt;route.pausedAt=nil
		route.position=position
	end
	task.openingWait=nil
	-- 原生绕行时到终点的直线距离可能暂时变大；以实际位移判断停滞，真实到点另按距离验收。
	if Geometry.Distance(route.position,position)>=48 then
		route.position=position;route.progressAt=now;route.motionAt=now
	end
	if distance<route.bestDistance-48 then route.bestDistance=distance end
	task.progressAt,task.bestDistance=route.progressAt,route.bestDistance
	if now-route.progressAt>=(task.stallSeconds or 6) then route.status='stalled';return false end
	return true
end

return R
