-- 只为同一存活建筑排序响应者；不发单、不跨模式调度，也不读取队友的私有Lua任务表。
local R = {}
local histories = {}
local defendModes = {[BOT_MODE_DEFEND_TOWER_TOP]=true,[BOT_MODE_DEFEND_TOWER_MID]=true,[BOT_MODE_DEFEND_TOWER_BOT]=true}
local pushModes = {[BOT_MODE_PUSH_TOWER_TOP]=true,[BOT_MODE_PUSH_TOWER_MID]=true,[BOT_MODE_PUSH_TOWER_BOT]=true}

local function Valid(unit)
	return unit ~= nil and not unit:IsNull() and unit:IsAlive()
end
local function HP(unit) return unit:GetHealth()/math.max(1,unit:GetMaxHealth()) end

function R.KeineRecallBuilding(bot,lane)
	local siege=bot and bot.THD_KeineSiege
	if siege and DotaTime()-siege.responders.at<1 and Valid(siege.building)
	and (not lane or (siege.lane or LANE_MID)==lane) then return siege.building end
end

function R.Belongs(target, objective)
	if not objective or not Valid(objective.building) then return false end
	if not Valid(target) or not target:CanBeSeen() or target:GetTeam()==objective.building:GetTeam() then return false end
	if not target:IsHero() and not target:IsCreep() then return false end
	return target:GetAttackTarget()==objective.building
		or (objective.unitSet and objective.unitSet[target]==true
			and GetUnitToLocationDistance(target,objective.location)<=objective.radius+150)
end

local function Observe(member, objective, history, now)
	local id,target=member:GetPlayerID(),member:GetAttackTarget()
	local old=history.actors[id] or {}
	history.actors[id]=old
	local bound=R.Belongs(target,objective)
	local inRange=bound and GetUnitToUnitDistance(member,target)<=member:GetAttackRange()+80
	local stamp=member:GetLastAttackTime()
	-- 攻击时间的时钟域未作假定：只识别同一观察者见到的变化，不与DotaTime直接相减。
	if old.stamp~=nil and stamp~=old.stamp and inRange then old.workAt=now end
	old.stamp=stamp
	local working=inRange and old.workAt~=nil
		and now-old.workAt<=math.max(1.5,math.min(4,member:GetSecondsPerAttack()+0.5))
	local distance=GetUnitToLocationDistance(member,objective.location)
	-- 真人实际打到守方目标也算一名响应者，模式与行为评分只属于 Bot。
	local mode=member:IsBot() and member:GetActiveMode() or BOT_MODE_NONE
	local moved=old.location and GetUnitToLocationDistance(member,old.location)>48
	old.location=member:GetLocation()
	if defendModes[mode] and distance<=1000 and not bound
	and not moved and not member:IsCastingAbility() and not member:IsChanneling() then
		old.idleSince=old.idleSince or now
	else old.idleSince=nil end
	if old.idleSince and now-old.idleSince>=2 then old.penaltyUntil=now+3 end
	if working then old.penaltyUntil=nil end
	return working,old.penaltyUntil~=nil and now<old.penaltyUntil,distance,mode
end

function R.Select(bot, objective, world, inbound, claims)
	local now=DotaTime()
	if objective.responders and now-objective.responders.at<0.5 then return objective.responders end
	local history=histories[objective.building]
	if not history or now<(history.at or now) then history={actors={},picks={}};histories[objective.building]=history end
	history.at=now
	local rows,humanWorking,effective,inboundCount={},0,0,0
	for _,member in ipairs(world.allies or {}) do
		if Valid(member) and member:GetTeam()==bot:GetTeam() and not member:IsIllusion() then
			local id=member:GetPlayerID()
			local working,idle,distance,mode=Observe(member,objective,history,now)
			if working then effective=effective+1 end
			if inbound[id] then inboundCount=inboundCount+1 end
			if not IsPlayerBot(id) then
				if working then humanWorking=humanWorking+1 end
			elseif HP(member)>=0.35 and mode~=BOT_MODE_RETREAT and not claims[id] then
				local eta=distance/math.max(100,member:GetCurrentMovementSpeed())
				local dps=member:GetAttackDamage()/math.max(0.25,member:GetSecondsPerAttack())
				local cost=eta-math.min(3,dps/100)-math.min(2,member:GetAttackRange()/500)
				if working then cost=cost-30
				elseif idle then cost=cost+20
				elseif defendModes[mode] and distance<1600 then cost=cost-2 end
				if inbound[id] then cost=cost-5 end
				if pushModes[mode] then cost=cost+4
				elseif mode==BOT_MODE_ATTACK and not working then cost=cost+3
				elseif defendModes[mode] and distance>1800 then cost=cost+5 end
				if history.picks[id] then cost=cost-1 end
				rows[#rows+1]={id=id,unit=member,cost=cost,eta=eta,working=working}
			end
		end
	end
	table.sort(rows,function(a,b) return a.cost==b.cost and a.id<b.id or a.cost<b.cost end)
	-- 一名带线者先按一个主响应者计算；大兵线、真实失血和能力差距才提高需求。
	local heroes=objective.heroCount or 0
	local demand=math.max(1,heroes)
	local reason='minimum_response'
	local active=(objective.directPressure or 0)>0 or objective.recentLoss
	if active and (objective.creepPressure or 0)>8 then
		demand=demand+math.min(2,math.floor((objective.creepPressure-1)/8));reason='wave_pressure'
	end
	if active and rows[1] and heroes>0
	and (objective.heroLevels or 0)/heroes>rows[1].unit:GetLevel()+4 then
		demand=demand+1;reason='level_burden'
	end
	local lossTime=objective.timeToFall
	if objective.recentLoss and lossTime and lossTime<12 then demand=demand+1;reason='building_loss' end
	if objective.kind=='ancient' and objective.recentLoss and lossTime and lossTime<6 then
		local reachable=humanWorking
		for _,entry in ipairs(rows) do if entry.eta<=lossTime+2 or inbound[entry.id] then reachable=reachable+1 end end
		demand=math.max(demand,reachable);reason='ancient_imminent'
	end
	local need=math.max(0,math.min(#rows,demand-humanWorking))
	local picks={}
	for index=1,need do picks[rows[index].id]=true end
	history.picks=picks
	local result={at=now,picks=picks,demand=demand,selected=need,effective=effective,
		humanWorking=humanWorking,inbound=inboundCount,reason=reason,rank={}}
	local selectedIds={}
	for id in pairs(picks) do selectedIds[#selectedIds+1]=id end
	table.sort(selectedIds)
	result.selectedIds=table.concat(selectedIds,',')
	for _,entry in ipairs(rows) do result.rank[#result.rank+1]=entry.id end
	objective.responders=result
	return result
end

function R.Assign(bot,world,inboundFor)
	if world.defenseAssignments then return world.defenseAssignments end
	local objectives={}
	for _,objective in ipairs(world.objectives or {}) do
		if Valid(objective.building) then objectives[#objectives+1]=objective end
	end
	local kinds={ancient=4,base_tower=3,high_ground_tower=2,barracks=2,outer_tower=1}
	local function Priority(objective)
		return ((objective.directPressure>0 or objective.recentLoss) and 10000 or 0)
			+(kinds[objective.kind] or 0)*100+(objective.heroPressure or 0)
			+(objective.timeToFall and 1000/math.max(1,objective.timeToFall) or 0)
	end
	table.sort(objectives,function(a,b)
		local ap,bp=Priority(a),Priority(b)
		return ap==bp and tostring(a.building)<tostring(b.building) or ap>bp
	end)
	local claims,assignments={},{}
	-- 仅同一份建筑观察内去重：一名Bot不同时占三路/两座建筑的响应名额。
	for _,objective in ipairs(objectives) do
		-- 复用本次排序，供慧音选择实际挨打的高地建筑；普通响应名额仍按原规则分配。
		if not world.siegedHighGround and (kinds[objective.kind] or 0)>=2
		and (objective.directPressure>0 or objective.recentLoss) then world.siegedHighGround=objective end
		objective.inbound=inboundFor(objective)
		local response=R.Select(bot,objective,world,objective.inbound,claims)
		for id in pairs(response.picks) do
			claims[id]=objective.building
			assignments[id]={objective=objective,response=response}
		end
	end
	world.defenseAssignments=assignments
	return assignments
end

return R
