-- R2.1建筑防守：失效计划不复用；日志标明具体建筑，执行仍用现有凭据。
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Execution=require(GetScriptDirectory()..'/THDFuncLib/modes/defend/defend_execution')
local Responders=require(GetScriptDirectory()..'/THDFuncLib/modes/defend/defend_responders')
local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local Effects=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_effects')
local Geometry=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Config=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local Teleport=require(GetScriptDirectory()..'/THDFuncLib/teleport')
local RetreatTP=require(GetScriptDirectory()..'/THDFuncLib/modes/retreat/retreat_tp')
local B={}
local PLAN_INTERVAL,MAX_TARGETS,MAX_POINTS=0.5,8,12
local function Name(lane) return 'defend_'..tostring(lane) end
local function Mode(lane)
	return ({[LANE_TOP]=BOT_MODE_DEFEND_TOWER_TOP,[LANE_MID]=BOT_MODE_DEFEND_TOWER_MID,[LANE_BOT]=BOT_MODE_DEFEND_TOWER_BOT})[lane]
end
local function Valid(unit) return unit~=nil and not unit:IsNull() and unit:IsAlive() end
local function HP(unit) return unit:GetHealth()/math.max(1,unit:GetMaxHealth()) end
local function Distance(a,b) return Geometry.Distance(a,b) end
local function Copy(point) return Vector(point.x,point.y,point.z) end
local function State(bot,lane)
	bot.THD_BuildingDefense=bot.THD_BuildingDefense or {}
	bot.THD_BuildingDefense[lane]=bot.THD_BuildingDefense[lane] or {serial=0}
	return bot.THD_BuildingDefense[lane]
end
local function Log(bot,lane,state,event,reason)
	if not Config.DEBUG then return end
	local now=DotaTime()
	local objective=state.objective
	local response=state.response or {}
	local signature=event..':'..reason..':'..tostring(objective and objective.building)..':'..tostring(state.phase)
		..':'..(response.selectedIds or '')..':'..tostring(state.target)
		..':'..tostring(state.score or 0)..':'..tostring(state.offeredScore or 0)..':'..tostring(state.planValid==true)
	if state.logSignature==signature and now-(state.logAt or -90)<2 then return end
	state.logSignature,state.logAt=signature,now
	local targetPlayer=Valid(state.target) and state.target:CanBeSeen() and state.target:IsHero() and state.target:GetPlayerID() or -1
	print(string.format('[BOT][BuildingDefense] schema=3 run_id=%s time=%.3f pid=%d team=%d lane=%d event=%s reason=%s building=%s phase=%s demand=%d selected=%d effective=%d incoming=%d loss_rate=%.1f work_age=%.2f point_candidates=%d selected_ids=%s response_reason=%s target=%s hp=%.3f idle_damage=%.1f point_x=%.1f point_y=%.1f policy_generation=%d work_kind=%s requested_score=%.3f offered_score=%.3f plan_valid=%s target_player=%d building_unit=%s building_kind=%s',
		Config.RUN_ID,now,bot:GetPlayerID(),bot:GetTeam(),lane,event,reason,tostring(objective and objective.building):gsub('%s','_'),
		tostring(state.phase),response.demand or 0,response.selected or 0,response.effective or 0,response.inbound or 0,
		objective and objective.lossRate or 0,state.workAt and now-state.workAt or -1,state.pointCount or 0,
		response.selectedIds~='' and response.selectedIds or 'none',response.reason or 'none',tostring(state.target):gsub('%s','_'),HP(bot),
		state.idleDamage or 0,state.point and state.point.x or 0,state.point and state.point.y or 0,
		state.serial,state.workKind or 'none',state.score or 0,state.offeredScore or 0,tostring(state.planValid==true),targetPlayer,
		objective and Valid(objective.building) and objective.building:GetUnitName() or 'nil',objective and objective.kind or 'none'))
end

local function Assignments(bot,world)
	return Responders.Assign(bot,world,function(objective)
		local inbound={}
		for _,id in ipairs(J.Utils.GetAllyIdsInTpToLocation(objective.location,1200)) do inbound[id]=true end
		return inbound
	end)
end
local function SelectObjective(bot,lane,world)
	local assignments=Assignments(bot,world)
	local siege=world.siegedHighGround
	if bot.THD_KeineSiege and bot.THD_KeineSiege~=siege then bot.THD_KeineSiege=nil end
	if siege and bot:GetUnitName()=='npc_dota_hero_void_spirit'
	and HP(bot)>=0.35 and bot:GetActiveMode()~=BOT_MODE_RETREAT then
		-- 慧音作为额外支援回到这一条防线；四塔和主堡沿用中路防守入口。
		if (siege.lane or LANE_MID)==lane then return siege,siege.responders,true end
		return
	end
	local assigned=assignments[bot:GetPlayerID()]
	if assigned and (assigned.objective.lane or LANE_MID)==lane then return assigned.objective,assigned.response end
end
local function Reset(state,objective,now)
	state.serial=state.serial+1
	state.building=objective.building
	state.point,state.target,state.workAt,state.cast=nil,nil,nil,nil
	state.attackStamp,state.noteSequence=nil,nil
	state.idleSince,state.idleDamage,state.lastHealth,state.idleDamageAt=nil,0,nil,nil
	state.progressPoint,state.bestDistance=nil,nil
	state.waitSince,state.waitSpent,state.badPoint=nil,false,nil
	state.badUntil,state.retryAt,state.nextPlan=-90,-90,-90
	state.relocations,state.score,state.phase=0,0,nil
	state.planValid,state.offeredScore=false,0
	state.assignedAt=now
end

local function ObserveWork(bot,objective,state,now)
	local target=bot:GetAttackTarget()
	local bound=Responders.Belongs(target,objective)
	local inRange=bound and GetUnitToUnitDistance(bot,target)<=bot:GetAttackRange()+80
	local stamp=bot:GetLastAttackTime()
	if state.attackStamp~=nil and stamp~=state.attackStamp and inRange then
		state.workAt,state.workKind,state.workTarget=now,'attack_executed',target
	end
	state.attackStamp=stamp
	local ability=bot:GetCurrentActiveAbility()
	local casting=ability and not ability:IsNull() and (ability:IsInAbilityPhase() or ability:IsChanneling())
	local note=bot.THD_LastIssuedAction
	if note and note.sequence~=state.noteSequence then
		state.noteSequence=note.sequence
		if note.kind=='ability' and now-note.at<=0.75 and casting then
			local matches=Responders.Belongs(note.target,objective)
			if not matches and note.location then
				for _,unit in ipairs(objective.units or {}) do
					if Responders.Belongs(unit,objective) and GetUnitToLocationDistance(unit,note.location)<=200 then matches=true;break end
				end
			end
			if matches then state.cast,state.workAt,state.workKind=ability,now,'bound_cast_started' end
		end
	end
	if casting and state.cast==ability then state.workAt=now end
	if not casting then state.cast=nil end
	local working=state.workAt and (inRange or casting and state.cast==ability)
		and now-state.workAt<=math.max(1.5,math.min(3,bot:GetSecondsPerAttack()+0.5))
	local health=bot:GetHealth()
	if state.idleDamageAt and now-state.idleDamageAt>2 then state.idleDamage=0 end
	if working then
		state.idleSince,state.idleDamage,state.waitSpent=nil,0,false
	elseif GetUnitToLocationDistance(bot,objective.location)<=1600 then
		state.idleSince=state.idleSince or now
		if state.point then
			local distance=GetUnitToLocationDistance(bot,state.point)
			if not state.progressPoint or Distance(state.progressPoint,state.point)>80 then
				state.progressPoint,state.bestDistance=Copy(state.point),distance
			elseif state.bestDistance and state.bestDistance-distance>=48 then
				-- 真正向执行点推进不算原地空等，换任务代际本身不刷新此观察。
				state.bestDistance,state.idleSince=distance,now
			end
		end
		if state.lastHealth and health<state.lastHealth and bot:WasRecentlyDamagedByAnyHero(1) then
			state.idleDamage=state.idleDamage+state.lastHealth-health
			state.idleDamageAt=now
		end
	end
	state.lastHealth=health
	return working==true,casting~=nil and casting~=false
end

local function Targets(bot,objective)
	local rows={}
	for _,unit in ipairs(objective.units or {}) do
		if Responders.Belongs(unit,objective) and J.CanBeAttacked(unit) then
			local direct=unit:GetAttackTarget()==objective.building
			local value=(unit:IsHero() and 220 or 180)+(direct and 250 or 0)
			if GetUnitToUnitDistance(bot,unit)<=bot:GetAttackRange() then value=value+100 end
			rows[#rows+1]={unit=unit,value=value,distance=GetUnitToUnitDistance(bot,unit)}
		end
	end
	table.sort(rows,function(a,b) return a.value==b.value and a.distance<b.distance or a.value>b.value end)
	local result,seen={},{}
	local function Add(entry)
		if entry and not seen[entry.unit] and #result<MAX_TARGETS then
			result[#result+1]=entry;seen[entry.unit]=true
		end
	end
	Add(rows[1])
	-- 高价值英雄不能挤掉全部清线候选；前两个目标最多各取一种，点位搜索仍保持十二点上限。
	if rows[1] then
		local hero=rows[1].unit:IsHero()
		for _,entry in ipairs(rows) do if entry.unit:IsHero()~=hero then Add(entry);break end end
	end
	for _,entry in ipairs(rows) do Add(entry) end
	return result
end

local function Sense(bot,objective,world,targets)
	local origin=bot:GetLocation()
	local sense={origin=origin,targets=targets,zones=Zones.Get(bot),allies=world.allies or {},towers=world.towers,threats={},
		range=math.max(0,bot:GetAttackRange()),hp=HP(bot),speed=math.max(100,bot:GetCurrentMovementSpeed()),hull=bot:GetBoundingRadius()}
	for _,enemy in ipairs(world.heroes or {}) do
		if Distance(enemy.location,objective.location)<=objective.radius+600 then
			local unit=enemy.unit
			local pursuing=Valid(unit) and unit:CanBeSeen() and (unit:GetAttackTarget()==bot or J.IsChasingTarget(unit,bot))
			sense.threats[#sense.threats+1]={location=enemy.location,range=enemy.attackRange>0 and enemy.attackRange+80 or 650,
				pursuing=pursuing,known=enemy.attackRange>0}
		end
	end
	return sense
end

local function HasExit(point,sense)
	local fountain=J.Utils.GetTeamFountainTpPoint()
	local dx,dy=fountain.x-point.x,fountain.y-point.y
	local length=math.sqrt(dx*dx+dy*dy)
	if length<1 then return true end
	local exitDistance=450
	for _,enemy in ipairs(sense.threats) do
		local distance=Distance(point,enemy.location)
		if distance<=enemy.range then exitDistance=math.max(exitDistance,enemy.range-distance+160) end
	end
	exitDistance=math.min(900,exitDistance)
	for _,angle in ipairs({-0.35,0.35}) do
		local c,s=math.cos(angle),math.sin(angle)
		local goal=Vector(point.x+(dx*c-dy*s)/length*exitDistance,point.y+(dx*s+dy*c)/length*exitDistance,point.z)
		local mid=Vector((point.x+goal.x)/2,(point.y+goal.y)/2,point.z)
		local clear=IsLocationPassable(goal) and IsLocationVisible(goal) and IsLocationPassable(mid) and IsLocationVisible(mid)
		if clear then
			for _,zone in ipairs(sense.zones) do
				local profile=Effects.Get(zone.abilityId)
				if profile and not profile.pathOnly and Geometry.SegmentIntersectsCircle(point,goal,zone,sense.hull)
				and not Geometry.PointInCircle(point,zone,sense.hull) then clear=false;break end
			end
		end
		if clear then
			for _,enemy in ipairs(sense.threats) do
				-- 已在交战圈内可向外撤，不能把退路穿进另一名敌人的已知攻击圈。
				local originDistance=Distance(point,enemy.location)
				if originDistance<=enemy.range then
					local away=(point.x-enemy.location.x)*(goal.x-point.x)+(point.y-enemy.location.y)*(goal.y-point.y)
					if away<0 or Distance(goal,enemy.location)<=enemy.range then clear=false;break end
				elseif Geometry.SegmentDistanceToPoint(point,goal,enemy.location)<=enemy.range then clear=false;break end
			end
		end
		if clear then return true end
	end
	return false
end

local function Safety(bot,objective,point,sense)
	if not IsLocationPassable(point) or not IsLocationVisible(point) then return nil end
	local distance=Distance(sense.origin,point)
	if distance<=900 then
		-- 短段最多四点核对；远途交给既有寻路，接近后重算，避免每个候选扩大世界扫描。
		for index=1,4 do
			local fraction=index/4
			local p=Vector(sense.origin.x+(point.x-sense.origin.x)*fraction,sense.origin.y+(point.y-sense.origin.y)*fraction,point.z)
			if not IsLocationPassable(p) or not IsLocationVisible(p) then return nil end
		end
	end
	local risk=0
	for _,zone in ipairs(sense.zones) do
		local profile=Effects.Get(zone.abilityId)
		if profile and profile.pathOnly then
			if Geometry.PointInCircle(point,zone,sense.hull) then risk=risk+0.5 end
		elseif profile and profile.kind=='delayed_burst' then
			if Effects.BurstExposure(sense.origin,point,zone,sense.speed,DotaTime(),0,sense.hull,true) then return nil end
		elseif Geometry.PointInCircle(point,zone,sense.hull) then return nil
		elseif distance<=900 and not Geometry.PointInCircle(sense.origin,zone,sense.hull)
		and Geometry.SegmentIntersectsCircle(sense.origin,point,zone,sense.hull) then return nil end
	end
	local threats,pursuers=0,0
	for _,enemy in ipairs(sense.threats) do
		if Distance(point,enemy.location)<=enemy.range then
			threats=threats+1;risk=risk+(enemy.known and 1 or 1.5)
			if enemy.pursuing then pursuers=pursuers+1;risk=risk+1 end
		end
	end
	local support=1
	for _,ally in ipairs(sense.allies) do
		if ally~=bot and Valid(ally) and not ally:IsIllusion() and HP(ally)>=0.4
		and GetUnitToLocationDistance(ally,point)<=1000
		and (not ally:IsBot() or ally:GetActiveMode()~=BOT_MODE_RETREAT) then support=support+1 end
	end
	for _,tower in ipairs(sense.towers or {}) do
		local unit=tower.building
		if Valid(unit) and not unit:IsDisarmed() and not unit:IsStunned()
		and GetUnitToLocationDistance(unit,point)<=unit:GetAttackRange() then
			local target=unit:GetAttackTarget()
			-- 只有正在参与同建筑防守的塔才算掩护，不用纯几何覆盖凭空补一名队友。
			if Responders.Belongs(target,objective) then support=support+(target:IsHero() and 1 or 0.5);break end
		end
	end
	if threats>0 then
		if not HasExit(point,sense) then return nil end
		if sense.hp<0.55 or (pursuers>0 and support<=threats) then return nil end
		if threats>support then
			if distance>400 then return nil end
			if sense.stronger==nil then sense.stronger=J.WeAreStronger(bot,1600) end
			if not sense.stronger then return nil end
		end
	end
	return risk
end

local function Assess(bot,objective,point,sense,state)
	if Distance(point,objective.location)>objective.radius+math.min(900,sense.range) then return nil end
	if state.badPoint and DotaTime()<state.badUntil and Distance(point,state.badPoint)<160 then return nil end
	local best
	for _,entry in ipairs(sense.targets) do
		if GetUnitToLocationDistance(entry.unit,point)<=math.max(0,sense.range-15)
		and (not best or entry.value>best.value) then best=entry end
	end
	if not best then return nil end
	local risk=Safety(bot,objective,point,sense)
	if risk==nil then return nil end
	local score=best.value-Distance(point,sense.origin)*0.05-risk*70
	if state.point and Distance(point,state.point)<80 then score=score+20 end
	return {point=Copy(point),target=best.unit,score=score,risk=risk}
end

local function ChoosePoint(bot,objective,sense,state)
	local points={sense.origin}
	if state.point then points[#points+1]=state.point end
	local fountain=J.Utils.GetTeamFountainTpPoint()
	for index=1,math.min(2,#sense.targets) do
		local target=sense.targets[index].unit:GetLocation()
		local dx,dy=fountain.x-target.x,fountain.y-target.y
		local length=math.sqrt(dx*dx+dy*dy)
		if length>1 then
			dx,dy=dx/length,dy/length
			local radius=math.max(30,sense.range-40)
			for _,angle in ipairs({0,-0.55,0.55,-1.1,1.1}) do
				local c,s=math.cos(angle),math.sin(angle)
				if #points<MAX_POINTS then points[#points+1]=Vector(target.x+(dx*c-dy*s)*radius,target.y+(dx*s+dy*c)*radius,target.z) end
			end
		end
	end
	local best
	state.pointCount=#points
	for _,point in ipairs(points) do
		local candidate=Assess(bot,objective,point,sense,state)
		if candidate and (not best or candidate.score>best.score) then best=candidate end
	end
	return best
end

local function InvalidatePlan(state,reason)
	-- 计划失败的负结果保留到下次规划；旧点、旧接战标签不能在这半秒内重新报价。
	state.planValid,state.point,state.target,state.sense=false,nil,nil,nil
	state.phase,state.reason,state.waitSince='released',reason,nil
	state.score,state.offeredScore=0,0
end
local function Stop(bot,lane,state,reason,terminate)
	Execution.End(bot,lane,reason,terminate==true)
	InvalidatePlan(state,reason)
	Log(bot,lane,state,'yield',reason)
	return 0
end

local function Offer(bot,lane,state,score)
	local base={objective=state.objective.building,location=state.point,lane=lane,
		key='building_r2:'..bot:GetPlayerID()..':'..state.serial,arrivalRadius=80,
		reason=state.reason,snapshot={defendPhase=state.phase,defendLoc=state.objective.location,defendReason=state.reason}}
	state.score=score
	local offered=Execution.Offer(bot,lane,score,base)
	state.offeredScore=offered
	Log(bot,lane,state,'candidate',state.reason)
	return offered
end

local function Plan(bot,lane,state,world,now)
	local objective=state.objective
	local targets=Targets(bot,objective)
	local sense=Sense(bot,objective,world,targets)
	state.sense=sense
	local age=state.idleSince and now-state.idleSince or 0
	local travel=state.point and Distance(sense.origin,state.point)/sense.speed or 0
	local idleLimit=math.max(1.5,math.min(4,travel+bot:GetAttackPoint()+0.3))
	local ineffective=age>=idleLimit and (objective.recentLoss or state.idleDamage>=bot:GetMaxHealth()*0.03)
	if ineffective then
		if (state.relocations or 0)>=2 then
			state.retryAt=now+1
			return false,'no_effective_defense'
		end
		state.badPoint,state.badUntil=state.point or Copy(sense.origin),now+3
		state.relocations=(state.relocations or 0)+1
		state.point=nil
		state.idleSince,state.idleDamage=now,0
	end
	local chosen=not bot:IsDisarmed() and ChoosePoint(bot,objective,sense,state) or nil
	if chosen then
		state.point,state.target,state.risk=chosen.point,chosen.target,chosen.risk
		state.phase=Distance(sense.origin,chosen.point)<=80 and 'work' or 'approach'
		state.reason=ineffective and 'reselect_effective_point' or 'effective_point'
		state.waitSince=nil
		return true
	end
	if bot.THD_KeineSiege==objective
	and (state.phase=='rally' or GetUnitToLocationDistance(bot,objective.location)>objective.radius) then
		-- 边路没有安全的普攻站位时，先回建筑靠泉水一侧，再用同一份防守观察重选。
		local fountain=J.Utils.GetTeamFountainTpPoint()
		local offset=fountain-objective.location
		local distance=offset:Length2D()
		local point=distance>650 and objective.location+offset*(650/distance) or fountain
		if Distance(sense.origin,point)>80 and Safety(bot,objective,point,sense)~=nil then
			state.point,state.target,state.phase,state.reason=Copy(point),nil,'rally','keine_high_ground_return'
			state.waitSince=nil
			return true
		end
	end
	-- 等援/补观察是一次有截止的等待，不把重复到位或任务代际变化当作防守成果。
	local safe=Safety(bot,objective,sense.origin,sense)
	local lossSafe=not objective.recentLoss or (objective.timeToFall and objective.timeToFall>6)
	local waitingFor=state.response.inbound>0 and 'observed_inbound_support'
		or (#targets==0 and objective.healthObserved and not objective.recentLoss and 'await_visible_target' or nil)
	if not state.waitSpent and safe~=nil and lossSafe and waitingFor then
		if GetUnitToLocationDistance(bot,objective.location)>objective.radius then
			local fountain=J.Utils.GetTeamFountainTpPoint()
			local dx,dy=fountain.x-objective.location.x,fountain.y-objective.location.y
			local length=math.sqrt(dx*dx+dy*dy)
			local point=length>1 and Vector(objective.location.x+dx/length*300,objective.location.y+dy/length*300,objective.location.z) or sense.origin
			if Safety(bot,objective,point,sense)==nil then return false,'observation_path_unsafe' end
			state.point,state.target,state.phase,state.reason=Copy(point),nil,'observe',waitingFor
			return true
		end
		state.waitSince=state.waitSince or now
		if now-state.waitSince<2 and state.idleDamage<bot:GetMaxHealth()*0.03 then
			state.point,state.target,state.phase,state.reason=Copy(sense.origin),nil,'wait',waitingFor
			return true
		end
		state.waitSpent=true
	end
	return false,ineffective and 'unproductive_under_fire' or 'no_safe_executable_point'
end

function B.GetDesire(bot,lane,world)
	local state,now=State(bot,lane),DotaTime()
	state.observedAt=now
	if not bot:IsAlive() then return Stop(bot,lane,state,'dead',true) end
	-- 已有施法先完成；不在保护窗口内刷新点位、释放任务或切换到另一路。
	if Actions.Protected(bot,nil,true) then
		if state.objective and Valid(state.objective.building) and bot:GetActiveMode()==Mode(lane) then
			ObserveWork(bot,state.objective,state,now)
			if Tasks.Active(bot,Name(lane)) then Execution.Report(bot,lane,Tasks.Capture(bot),'protected_lifecycle') end
			return state.score or 0
		end
		return 0
	end
	local objective,response,keineRecall=SelectObjective(bot,lane,world)
	if not objective or not Valid(objective.building) then
		local stillPressured=false
		for _,observed in ipairs(world.objectives or {}) do
			if observed.building==state.building and Valid(observed.building) then stillPressured=true;break end
		end
		local score=Stop(bot,lane,state,stillPressured and 'response_covered' or 'pressure_cleared',not stillPressured)
		if not stillPressured then state.building,state.point,state.target,state.workAt=nil,nil,nil,nil end
		return score
	end
	if state.building~=objective.building then
		Execution.End(bot,lane,'objective_changed',true)
		Reset(state,objective,now)
	end
	state.objective=objective
	local retreat=J.Retreat.GetState(bot)
	if retreat.severity>=J.Retreat.HIGH
	or (HP(bot)<=0.35 and bot:WasRecentlyDamagedByAnyHero(1)) then
		state.workAt=nil
		return Stop(bot,lane,state,'serious_danger',false)
	end
	if keineRecall then bot.THD_KeineSiege=objective end
	if now<(state.retryAt or -90) then return 0 end
	state.response=response
	local working=ObserveWork(bot,objective,state,now)
	if working then
		state.phase,state.reason,state.point='engaged','actual_defense_handoff',Copy(bot:GetLocation())
		state.planValid=true
		state.target=Responders.Belongs(bot:GetAttackTarget(),objective) and bot:GetAttackTarget() or nil
		state.relocations=0
		-- 降报价而不清当前动作；若原生攻击尚未接管，当前防守仍可续接同一合法目标。
		return Offer(bot,lane,state,0.5)
	end
	if not keineRecall and not response.picks[bot:GetPlayerID()] then return Stop(bot,lane,state,'response_covered',false) end
	if state.phase=='engaged' then
		-- 当前工作证据结束时重规划，不把刚才的0.5交接点当成新的普通驻守计划。
		InvalidatePlan(state,'work_evidence_ended')
		state.nextPlan=-90
	end
	if not state.planValid and now<(state.nextPlan or -90) then return 0 end
	if now>=(state.nextPlan or -90) or not state.point
	or (state.target and not Responders.Belongs(state.target,objective)) then
		state.nextPlan=now+PLAN_INTERVAL
		local valid,reason=Plan(bot,lane,state,world,now)
		if not valid then return Stop(bot,lane,state,reason,false) end
		state.planValid=true
	end
	local active=objective.directPressure>0 or objective.recentLoss
	local score=state.phase=='wait' and 0.5 or (active and 0.96 or 0.72)
	return Offer(bot,lane,state,score)
end

function B.AllowSupport(bot,target,world)
	-- 只约束同一建筑的远端追加；本地接战、受击自保、紧急失守和已提交施法照常处理。
	if not Valid(target) or not target:CanBeSeen() or not target:IsHero() then return true,'not_visible_hero' end
	if Actions.Protected(bot) or bot:WasRecentlyDamagedByAnyHero(1)
	or GetUnitToUnitDistance(bot,target)<=math.max(1000,bot:GetAttackRange()+250) then return true,'local_combat' end
	Assignments(bot,world)
	for _,objective in ipairs(world.objectives or {}) do
		if Responders.Belongs(target,objective) then
			local response=objective.responders
			if not response or response.picks[bot:GetPlayerID()] then return true,'assigned_response' end
			if objective.recentLoss and objective.timeToFall and objective.timeToFall<12 then return true,'imminent_loss' end
			local covered=false
			for _,member in ipairs(world.allies or {}) do
				if Valid(member) and response.picks[member:GetPlayerID()] and member:GetActiveMode()~=BOT_MODE_RETREAT
				and GetUnitToLocationDistance(member,objective.location)<=objective.radius
				and GetUnitToUnitDistance(member,target)<=math.max(500,member:GetAttackRange()+200) then covered=true;break end
			end
			if covered and response.selected+response.humanWorking>=response.demand then
				bot.THD_DefenseSupportGate=bot.THD_DefenseSupportGate or {serial=0}
				local state=bot.THD_DefenseSupportGate
				state.objective,state.response,state.target=objective,response,target
				state.phase,state.score,state.offeredScore='support_gate',0,0
				Log(bot,objective.lane or LANE_MID,state,'support_gate','near_response_covers_remote_gank')
				return false,'near_response_covers_remote_gank'
			end
		end
	end
	return true,'additional_support_available'
end

function B.OnStart(bot,lane)
	local task=Execution.Commit(bot,lane)
	if task then bot.laneToDefend=lane end
end

local function TryKeineRecallTP(bot,lane,state)
	local objective,now=state.objective,DotaTime()
	if Responders.KeineRecallBuilding(bot,lane)~=objective.building
	or GetUnitToLocationDistance(bot,objective.location)<=5000
	or now<(state.nextRecallTP or -90) then return false end
	state.nextRecallTP=now+1
	local item=Teleport.Item(bot)
	if not J.CanCastAbility(item) or bot:IsRooted() or bot:IsMuted() then return false end
	local channelWindow=Teleport.ChannelTime(item)+item:GetCastPoint()+0.4
	if not RetreatTP.IsChannelSiteSafe(bot,channelWindow) then return false end
	-- 已接管防守且离家很远才请求共享TP；落点或读条条件不成立就接着步行。
	local context=Teleport.Context(bot,'defend',lane)
	context.owner='keine_defend'
	local plan=Teleport.Plan(bot,item,objective.location,context)
	return plan~=nil and Teleport.Issue(bot,item,plan)~=nil
end

function B.Think(bot,lane)
	local state=State(bot,lane)
	if (bot.THD_TP and bot.THD_TP.owner=='keine_defend' and Teleport.Pump(bot))
	or J.CanNotUseAction(bot) or Actions.Protected(bot,nil,true) then
		if Tasks.Active(bot,Name(lane)) then Execution.Report(bot,lane,Tasks.Capture(bot),'protected_lifecycle') end
		return
	end
	if not state.objective or not Valid(state.objective.building) then
		Stop(bot,lane,state,'objective_lost',true);return
	end
	if not state.planValid or not state.point then
		Stop(bot,lane,state,'plan_unavailable',false);return
	end
	local retreat=J.Retreat.GetState(bot)
	if retreat.severity>=J.Retreat.HIGH then Stop(bot,lane,state,'serious_danger',false);return end
	if not Execution.Commit(bot,lane) or not Execution.Check(bot,lane) then return end
	if bot.THD_KeineSiege and TryKeineRecallTP(bot,lane,state) then return end
	if state.phase=='wait' then
		if not state.waitSince or DotaTime()-state.waitSince>=2 then
			state.waitSpent=true;Stop(bot,lane,state,'bounded_wait_finished',false);return
		end
		Execution.Wait(bot,lane,state.point,state.reason);return
	end
	local target=state.target
	local attack=Responders.Belongs(target,state.objective) and J.CanBeAttacked(target)
		and J.IsInRange(bot,target,bot:GetAttackRange())
	local kind,location,moveKind='move',state.point,'move'
	if attack then kind,location,moveKind='attack',nil,nil end
	if not attack and Distance(bot:GetLocation(),state.point)<=60 then
		-- 目标已离开实际射程或观察点已到达时立即重算，不在“已到位”上续等八秒。
		state.nextPlan=-90
		Stop(bot,lane,state,'point_without_work',false);return
	end
	local credential=Execution.Prepare(bot,lane,kind,attack and target or nil,location,moveKind,60)
	if not credential then return end
	local before=Tasks.Capture(bot)
	local accepted
	if attack then accepted=J.ActionAttackUnit(bot,'building_defense_attack',target,true,0.35,credential)
	else accepted=J.ActionMoveToLocation(bot,'building_defense_position',location,0.4,60,nil,nil,credential) end
	Execution.Report(bot,lane,before,attack and 'bound_attack' or 'effective_approach',accepted)
end

function B.OnEnd(bot,lane)
	Execution.End(bot,lane,'mode_end',false)
end

function B.GetPositionMission(bot)
	local best,bestDistance
	for lane,state in pairs(bot.THD_BuildingDefense or {}) do
		if state.planValid and state.objective and Valid(state.objective.building) and state.point and (state.score or 0)>0
		and DotaTime()-(state.observedAt or -90)<=1 and (state.phase=='work' or state.phase=='approach')
		and bot:GetActiveMode()==Mode(lane) and bot.THD_ExecutionOwner==Name(lane) then
			local distance=GetUnitToLocationDistance(bot,state.point)
			if not bestDistance or distance<bestDistance then
				best={lane=lane,building=state.objective.building,location=state.point,
					phase=state.phase=='approach' and 'approach' or 'cover',key='building_r2:'..state.serial}
				bestDistance=distance
			end
		end
	end
	return best
end

function B.TryPositionCover(bot,mission,point)
	local state=State(bot,mission.lane)
	if not state.objective or state.objective.building~=mission.building or not state.sense
	or mission.key~='building_r2:'..state.serial or Actions.Protected(bot)
	or state.phase=='engaged' or bot:GetActiveMode()~=Mode(mission.lane)
	or not point or GetUnitToLocationDistance(bot,point)>250 then return false end
	local candidate=Assess(bot,state.objective,point,state.sense,state)
	if not candidate or candidate.risk>=(state.risk or math.huge) then return false end
	state.point,state.target,state.risk=candidate.point,candidate.target,candidate.risk
	state.nextPlan=DotaTime()+PLAN_INTERVAL
	return true
end

return B
