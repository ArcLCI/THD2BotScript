-- 首轮结束后的局部人数警戒仍有效；沿既有规避入口持续撤开，不重领抢符任务。
local Opening=require(GetScriptDirectory()..'/THDFuncLib/modes/rune/opening_rune')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Geometry=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local TowerSafety=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Config=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local C={VERSION='OPENING-MID-LEASH-20261108-R1'}
local states=setmetatable({}, {__mode='k'})

local function Log(bot,state,event,reason)
	if not Config.DEBUG then return end
	local now=DotaTime()
	local signature=event..':'..reason
	state.logTimes=state.logTimes or {}
	if state.logTimes[signature] and now-state.logTimes[signature]<2 then return end
	state.logTimes[signature]=now
	local context=state.context or {}
	local point=bot:GetLocation()
	local memo=bot.THD_OpeningRune or {}
	print(string.format('[BOT][OpeningCombat] revision=%s run=%s time=%.3f pid=%s event=%s reason=%s mode=%s action=%s allies=%s enemies=%s recent=%s remembered=%s ambush=%s lower=%s x=%.1f y=%.1f goal_x=%s goal_y=%s opening_done=%s opening_plan=%s support=%s threats=%s',
		Opening.VERSION,Config.RUN_ID,now,bot:GetPlayerID(),event,reason,bot:GetActiveMode(),bot:GetCurrentActionType(),
		tostring(context.allies),tostring(context.enemies),tostring(context.recent),tostring(context.remembered),tostring(context.ambush),tostring(context.lower),
		point.x,point.y,tostring(state.goal and state.goal.x),tostring(state.goal and state.goal.y),tostring(memo.done),tostring(memo.seed and memo.seed.openingPlanID),
		table.concat(context.members or {},';'),table.concat(context.enemyMembers or {},';'))..' execution_revision='..C.VERSION
		..' mid_return='..tostring(context.midReturn)..' mid_radius='..tostring(context.midRadius)..' mid_plan='..tostring(context.midPlan))
end
local function Release(bot,state,reason)
	if state then Log(bot,state,'released',reason) end
	states[bot]=nil
	return 0
end
local function ForwardGoal(origin,goal,context)
	-- 只有尚未到达且能继续靠近己方锚点的落点才可复用；被位移越过后不能拉回旧点。
	return goal~=nil and context.anchor~=nil and Geometry.Distance(origin,goal)>64
		and Geometry.Distance(goal,context.anchor)<Geometry.Distance(origin,context.anchor)
end
local function SafeGoal(bot,goal,context,towers)
	if not ForwardGoal(bot:GetLocation(),goal,context) then return false end
	if not goal or not Geometry.ValidateLocalTerrainSegment(bot:GetLocation(),goal,true) then return false end
	if not Geometry.ValidateMovementSegment(bot:GetLocation(),goal,towers,96,true) then return false end
	for _,location in ipairs(context.locations) do
		if not Geometry.ValidateMovementSegment(bot:GetLocation(),goal,{{center=location,radius=650}},48,true) then return false end
	end
	return true
end
local function FindGoal(bot,context,towers)
	local origin=bot:GetLocation()
	-- 至多十个420距离短步；优先己方一侧，不能穿过敌人、未知地形或塔区。
	for index,toward in ipairs({context.anchor,Vector(origin.x*2-context.point.x,origin.y*2-context.point.y,origin.z)}) do
		local dx,dy=toward.x-origin.x,toward.y-origin.y
		local length=math.max(1,math.sqrt(dx*dx+dy*dy))
		local step=index==1 and math.min(420,length) or 420
		for _,degrees in ipairs({0,35,-35,70,-70}) do
			local angle=math.rad(degrees)
			local goal=Vector(origin.x+(dx*math.cos(angle)-dy*math.sin(angle))/length*step,
				origin.y+(dx*math.sin(angle)+dy*math.cos(angle))/length*step,origin.z)
			if SafeGoal(bot,goal,context,towers) then return goal end
		end
	end
end
local function Available(bot)
	-- 原生撤退继续自行执行；前摇、引导、物品/拾取确认和已有队列均不能被替换。
	return bot:IsAlive() and bot:GetActiveMode()~=BOT_MODE_RETREAT and not bot:IsRooted() and not bot:IsHexed()
		and not J.CanNotUseAction(bot)
end
function C.GetDesire(bot)
	local state=states[bot]
	local active=Tasks.Active(bot,'evasive_maneuvers')
	-- 本入口持有模式期间开始施法，也必须留在原模式等生命周期结束；Think同时禁止换单。
	if bot:IsAlive() and bot:GetActiveMode()==BOT_MODE_EVASIVE_MANEUVERS and active and active.kind=='opening_combat'
	and (Actions.Protected(bot) or bot:IsUsingAbility() or J.HasQueuedAction(bot)) then
		return BOT_MODE_DESIRE_ABSOLUTE+0.01
	end
	-- 中路固定区仅在开局有效，不把到期的中路中心续成河道警戒区域。
	local heldArea=state and not (state.context and state.context.midReturn) and state.area or nil
	local context=Opening.CombatContext(bot,heldArea)
	if not context then return Release(bot,state,'outside_opening_area_or_window') end
	if not context.outnumbered and not context.midReturn then return Release(bot,state,'support_ready_or_threat_cleared') end
	local mode=bot:GetActiveMode()
	if mode~=BOT_MODE_ATTACK and mode~=BOT_MODE_RUNE and mode~=BOT_MODE_EVASIVE_MANEUVERS
		and not (context.midReturn and (mode==BOT_MODE_NONE or mode==BOT_MODE_LANING)) then return Release(bot,state,'other_native_mode') end
	state=state or {};states[bot]=state;state.context=context
	if not Available(bot) then Log(bot,state,'yielded','protected_or_native_retreat');return 0 end
	local now=DotaTime()
	if state.goal and not ForwardGoal(bot:GetLocation(),state.goal,context) then
		Log(bot,state,'step_finished',GetUnitToLocationDistance(bot,state.goal)<=64 and 'escape_step_reached' or 'old_goal_not_forward')
		-- 实际到点立即接下一短步；无落点时仍沿用0.25秒复核，不每帧重扫候选。
		state.goal=nil;state.checkedAt=nil
	end
	if not state.checkedAt or now-state.checkedAt>=0.25 then
		state.checkedAt=now
		local towers=TowerSafety.Observe(bot,'opening_combat')
		if not towers.available then return Release(bot,state,'tower_observation_missing') end
		if not SafeGoal(bot,state.goal,context,towers.towers) then state.goal=FindGoal(bot,context,towers.towers) end
		if not state.goal then Log(bot,state,'yielded','no_safe_step');return 0 end
	end
	if not state.goal then return 0 end
	state.area=context.area
	-- 人数劣势持续时只为可执行的撤离短步报价；支援足够立即交还原生仲裁。
	Log(bot,state,'offered',context.midReturn and 'opening_mid_leash_return' or 'opening_outnumbered')
	return 0.99 -- 沿用局部安全行动的优先级，原生紧急Retreat的1.0仍优先。
end
function C.Think(bot)
	if C.GetDesire(bot)<=0 or not Available(bot) then return end
	local state=states[bot]
	local moved,issued=Actions.Move(bot,state.goal,64,'move',false,'opening_combat')
	if moved then Log(bot,state,'executing',issued and 'safe_step_issued' or 'safe_step_reused')
	else
		-- 既有动作入口拒绝时不持有空转落点，也不清理该入口保护的技能或队列。
		state.goal=nil;state.checkedAt=DotaTime();Log(bot,state,'yielded','move_not_executable')
	end
end
function C.OnEnd(bot)
	local state=states[bot]
	if state then Log(bot,state,'mode_end','native_or_other_safety_handoff') end
	-- 模式切出只交还动作；旧落点须重新满足逃离进展，不清技能动作、不恢复首轮任务。
end
return C
