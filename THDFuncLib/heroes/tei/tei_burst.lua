local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
-- R13.1：执行按可释放性/冷却推进；效果独立观测，补交按剩余增益覆盖预算决定。
local Actions = require(GetScriptDirectory() .. '/THDFuncLib/action_intent')
local SkillMovement = require(GetScriptDirectory() .. '/THDFuncLib/modes/evasive/skill_avoidance')
local Observation = require(GetScriptDirectory() .. '/THDFuncLib/heroes/tei/tei_burst_observation')
local B = {}
local RUN = 'TEI-BURST-R13.1-20261030'
local R_BUFF = 'modifier_ability_thdots_tei04'
local E_BUFF = 'modifier_ability_thdots_tei03'
local PREPARE_TIMEOUT = 4.0
local COMBAT_GRACE = 2.0
local QUEUE_MARGIN = 0.25
local EMPTY_QUEUE_GRACE = 0.10
local RETRY_STEP_MARGIN = 0.10
local RETRY_OUTPUT_MARGIN = 0.15
local BURST_BUFFS = {R_BUFF,E_BUFF,Observation.DRAGON,Observation.TEETH}

local function ValidHandle(handle)
	return handle ~= nil and not handle:IsNull()
end

local function Ready(handle)
	return ValidHandle(handle) and handle:GetLevel() > 0 and handle:IsFullyCastable()
end

local function Remaining(bot, name)
	return Observation.Read(bot).remaining[name] or 0
end

local function Item(bot, name)
	for slot = 0, 5 do
		local item = bot:GetItemInSlot(slot)
		if ValidHandle(item) and item:GetName() == name then return item end
	end
	return nil
end

local function CanUse(bot, step)
	if not ValidHandle(step.handle) or step.handle:GetLevel()<=0 then return false,'handle_unavailable' end
	if step.isItem then
		if bot:IsMuted() or Item(bot,step.name)~=step.handle then return false,'item_unavailable' end
	elseif bot:IsSilenced() then return false,'silenced' end
	if not step.handle:IsCooldownReady() then return false,'cooldown_unavailable' end
	if not step.handle:IsFullyCastable() then return false,'not_castable' end
	return true
end

local function Casting(bot, step)
	local active=bot:GetCurrentActiveAbility()
	return bot:IsCastingAbility() or bot:IsChanneling()
		or (ValidHandle(active) and (active:IsInAbilityPhase() or active:IsChanneling()))
		or (step ~= nil and ValidHandle(step.handle)
			and (step.handle:IsInAbilityPhase() or step.handle:IsChanneling()))
end

local function Log(bot, state, event, reason, step)
	local r,e=state.requiredBuffs[R_BUFF],state.requiredBuffs[E_BUFF]
	local plan=r and (e and 'full' or 'r_only') or (e and 'e_only' or 'output')
	local budget=state.retryBudget or {}
	print(string.format('[BOT][TeiBurst] run=%s team=%d player=%d sequence=%d event=%s phase=%s flow=%s step=%s reason=%s callbacks=%d max_gap=%.3f game_time=%.3f elapsed=%.3f batches=%d plan=%s fallbacks=%d',
		RUN, bot:GetTeam(), bot:GetPlayerID(), state.sequence, event, state.phase, state.flow or 'prepare',
		step and step.name or 'none', reason or 'none', state.callbacks or 0, state.maxGap or 0, DotaTime(),
		DotaTime()-(state.startedAt or DotaTime()),state.batches or 0,plan,state.fallbacks or 0)
		..string.format(' execution=availability_cooldown used_count=%d repairs=%d queued=%d attempts=%d retry_window=%.3f retry_tail=%.3f retry_output=%.3f retry_slack=%.3f retry_limit=%s retry_deadline=%.3f retry_steps=%d',
			state.usedCount or 0,state.repairs or 0,bot:NumQueuedActions(),step and step.attempts or 0,
			budget.window or -1,budget.tail or -1,budget.output or -1,budget.slack or -1,
			budget.limit or 'none',budget.deadline or -1,budget.steps or 0))
end

local function ObserveCoverage(bot,state)
	local observed=Observation.Read(bot)
	state.coverageBuffs=state.coverageBuffs or {}
	-- 只记真实见过的有限期增益；执行已消耗冷却不等于效果已经生效。
	for _,name in ipairs(BURST_BUFFS) do
		if observed.remaining[name]>0 then state.coverageBuffs[name]=true end
	end
end

local function ObserveOutput(bot)
	local watch=bot.THD_TeiBurstEffectWatch
	if watch==nil then return end
	local now=DotaTime()
	if now>watch.untilTime or not bot:IsAlive() then bot.THD_TeiBurstEffectWatch=nil;return end
	local observed=Observation.Read(bot)
	local required,window={},5.0
	for _,name in ipairs({R_BUFF,E_BUFF}) do
		local remaining=observed.remaining[name]
		if remaining>=1 then required[name]=true;window=math.min(window,remaining) end
	end
	if next(required)~=nil then
		bot.THD_TeiBurstReady={untilTime=now+math.max(0,window-0.15),requiredBuffs=required}
		bot.THD_TeiHorseHoldUntil=bot.THD_TeiBurstReady.untilTime
		local combat=bot.THD_TeiCombat or {}
		combat.lastCombatAt,combat.target=now,watch.target
		combat.teethUsed=combat.teethUsed or observed.teethLifesteal
		bot.THD_TeiCombat=combat
	end
	local key=tostring(required[R_BUFF])..':'..tostring(required[E_BUFF])..':'..tostring(observed.teethLifesteal)
	if key~=watch.key then
		watch.key=key
		print(string.format('[BOT][TeiBurstEffects] run=%s player=%d game_time=%.3f r_remaining=%.3f e_remaining=%.3f teeth_remaining=%.3f dragon_remaining=%.3f evidence=visible_modifiers',
			RUN,bot:GetPlayerID(),now,observed.remaining[R_BUFF],observed.remaining[E_BUFF],
			observed.remaining[Observation.TEETH],observed.remaining[Observation.DRAGON]))
	end
end

local function Finish(bot, state, success, reason)
	-- 真实施法和整段回执均结束后才取消末尾后摇，立即交还普攻/接敌。
	if success and state.issuedAny and not Casting(bot) and bot:NumQueuedActions()==0
	and bot:GetCurrentActionType()==BOT_ACTION_TYPE_USE_ABILITY then
		bot:Action_ClearActions(true);Actions.Forget(bot)
	end
	Log(bot, state, success and (state.flow=='supplement' and 'followup_done' or 'ready') or 'abort', reason)
	bot.THD_TeiBurst = nil
	bot.THD_TeiBurstRetryAt = DotaTime() + (success and 0.5 or 1.0)
	if state.flow == 'supplement' then
		bot.THD_TeiSupplementRetryAt = success and -90 or DotaTime()+0.8
		local combat = bot.THD_TeiCombat
		if combat ~= nil and success then
			combat.lastCombatAt = DotaTime()
			combat.teethUsed = combat.teethUsed or Observation.Read(bot).teethLifesteal
		end
	end
	if success then
		bot.THD_TeiBurstReleasedAt = DotaTime()
		-- 施放回执与效果回执分离；效果迟一帧出现时只更新观测，不重新持有执行锁。
		bot.THD_TeiBurstEffectWatch={untilTime=DotaTime()+0.35,target=state.target}
		ObserveOutput(bot)
	elseif state.flow ~= 'supplement' then
		bot.THD_TeiBurstEffectWatch=nil
		bot.THD_TeiBurstReady = nil
		bot.THD_TeiCombat = nil
	end
end

local function Abort(bot,state,reason)
	state.abortReason=state.abortReason or reason
	if state.issuedAny and not state.queueCancelled then
		-- 失败时撤掉尚未执行的连招尾段；已进入前摇/引导的当前技能保留到结束。
		bot:Action_ClearActions(not Casting(bot,state.pending));Actions.Forget(bot)
		state.queueCancelled=true
	end
	if Casting(bot,state.pending) then return true end
	Finish(bot,state,false,state.abortReason)
	return true
end

local function MooncakeSafe(bot)
	return Observation.Read(bot).mooncakeSafe
end

local function Skip(bot,state,step,reason)
	if step.skipped then return end
	step.skipped,step.skipReason=true,reason
	state.fallbacks=(state.fallbacks or 0)+1
	if (step.buff==R_BUFF or step.buff==E_BUFF) and not state.initialCore[step.buff] then state.requiredBuffs[step.buff]=nil end
	if bot.THD_TeiBurst==state then Log(bot,state,'fallback',reason,step) end
end

local function SelectAvailable(bot,state)
	local budget=bot:GetMana()-state.reserve
	local observed=Observation.Read(bot)
	local r,e=observed.remaining[R_BUFF]>=1,observed.remaining[E_BUFF]>=1
	-- 预算优先保留E/R和龙星；可选Q在核心动作后选择，乳牙最后准入。
	for priority=1,6 do
		for index=state.index,#state.steps do
			local step=state.steps[index]
			local rank=step.name=='ability_thdots_tei03' and 1 or step.name=='ability_thdots_tei04' and 2
				or step.name=='item_dragon_star' and 3 or step.name=='ability_thdots_tei01' and 5
				or step.name=='item_teeth' and 6 or 4
			if rank==priority and not step.skipped and not step.used and not step.queued then
				local reason
				local usable,unavailable=CanUse(bot,step)
				if not usable then reason=unavailable
				elseif step.name=='ability_thdots_tei01' and not r and not MooncakeSafe(bot) then reason='mooncake_not_safe'
				elseif step.name=='item_teeth' and (not r or not e) then reason='teeth_core_unavailable'
				elseif step.name=='item_horse_king' and budget<=100 then reason='horse_mana_reserve'
				elseif step.handle:GetManaCost()>budget then reason='mana_budget' end
				if reason then Skip(bot,state,step,reason) else
					budget=budget-step.handle:GetManaCost()
					if step.buff==R_BUFF then r=true elseif step.buff==E_BUFF then e=true end
				end
			end
		end
	end
end

local function RetryBudget(bot,state)
	local observed=Observation.Read(bot)
	local window,limit=math.huge,'none'
	for _,name in ipairs(BURST_BUFFS) do
		if state.coverageBuffs[name] and observed.remaining[name]<window then
			window,limit=observed.remaining[name],name
		end
	end
	local tail,count=QUEUE_MARGIN,0
	for index=state.index,#state.steps do
		local step=state.steps[index]
		if not step.skipped and not step.used then
			-- 前摇/引导来自当前技能；交接余量是估计，不向原生队列插Delay。
			tail=tail+math.max(0,step.handle:GetCastPoint())+math.max(0,step.handle:GetChannelTime())+RETRY_STEP_MARGIN
			count=count+1
		end
	end
	local distance=GetUnitToUnitDistance(bot,state.target)
	local range=bot:GetAttackRange()
	local approach=math.max(0,distance-range)/math.max(1,bot:GetCurrentMovementSpeed())
	local projectile=bot:GetAttackProjectileSpeed()
	local flight=projectile>0 and math.min(distance,range)/projectile or 0
	local output=approach+math.max(0.05,bot:GetSecondsPerAttack(),bot:GetAttackPoint())+flight+RETRY_OUTPUT_MARGIN
	local deadline=state.expires-DotaTime()
	state.retryBudget={window=window<math.huge and window or -1,tail=tail,output=output,
		slack=window<math.huge and window-tail-output or -1,limit=limit,deadline=deadline,steps=count}
	if count==0 then return true end
	if tail>deadline then return false,'prepare_budget_short' end
	if window<tail+output then return false,'buff_coverage_short' end
	-- 尚未见到增益时不猜测持续时间；仍受原有整段期限约束。
	return true
end

local function Complete(bot,state)
	if state.flow=='supplement' then
		Finish(bot,state,state.usedAny==true,state.usedAny and 'single_action_used' or 'fallback_output')
		return false
	end
	local observed=Observation.Read(bot)
	local core=state.usedCore or observed.remaining[R_BUFF]>=1 or observed.remaining[E_BUFF]>=1
	-- 执行结束不等buff；实际输出窗口由ObserveOutput独立记录，未执行核心则回退。
	local reason=core and ((state.fallbacks or 0)>0 and 'fallback_ready' or 'execution_complete') or 'fallback_output'
	Finish(bot,state,core,reason)
	return false
end

function B.InCombat(bot)
	local combat = bot and bot.THD_TeiCombat
	return combat ~= nil and bot:IsAlive() and DotaTime()-combat.lastCombatAt <= COMBAT_GRACE
end

function B.RefreshCombat(bot, target, engaged, retreat, outputHold)
	local combat = bot.THD_TeiCombat
	if combat == nil then return false end
	-- 模式名不反向取消已获新鲜原生回执的输出期；影子不传outputHold，保留R10行为。
	if (retreat and not outputHold) or not bot:IsAlive() then
		bot.THD_TeiCombat, bot.THD_TeiBurstReady = nil, nil
		bot.THD_TeiBurstEffectWatch = nil
		return false
	end
	if (engaged or outputHold) and Actions.ValidTarget(target) and GetUnitToUnitDistance(bot,target)<=1300 then
		combat.lastCombatAt, combat.target = DotaTime(), target
	end
	if not B.InCombat(bot) then
		bot.THD_TeiCombat,bot.THD_TeiBurstReady,bot.THD_TeiBurstEffectWatch=nil,nil,nil
		return false
	end
	-- 以实际沉默状态决定能否补技能；持有乳牙或以前开过乳牙都不等于一直沉默。
	combat.stage = bot:IsSilenced() and 'silenced' or 'open'
	combat.teethUsed = combat.teethUsed or Observation.Read(bot).teethLifesteal
	return true
end

function B.IsReady(bot)
	local ready = bot and bot.THD_TeiBurstReady
	if ready == nil or not bot:IsAlive() or DotaTime() >= ready.untilTime then return false end
	for name in pairs(ready.requiredBuffs) do
		if Remaining(bot,name)<=0 then return false end
	end
	return true
end

function B.IsActive(bot) return bot ~= nil and bot.THD_TeiBurst ~= nil end

function B.CanEnterCombat(bot)
	-- 进攻位移只接收连段结束后的真实输出窗口，交战标记本身不能代替激活完成。
	return not B.IsActive(bot) and B.IsReady(bot) and not Casting(bot) and bot:NumQueuedActions()==0
end

function B.TimeRemaining(bot)
	if not B.IsReady(bot) then return 0 end
	return math.max(0,bot.THD_TeiBurstReady.untilTime-DotaTime())
end

function B.Start(bot, target, validate, guaranteedMooncake, owner)
	if B.IsActive(bot) or B.InCombat(bot) or B.IsReady(bot) or DotaTime() < (bot.THD_TeiBurstRetryAt or -90) then return false end
	if bot.THD_TeiBackstep ~= nil or SkillMovement.IsActive(bot) or bot:IsDisarmed() or Actions.Protected(bot,owner) then return false end
	if not validate(bot, target) then return false end
	local q = bot:GetAbilityByName('ability_thdots_tei01')
	local e = bot:GetAbilityByName('ability_thdots_tei03')
	local r = bot:GetAbilityByName('ability_thdots_tei04')
	local w = bot:GetAbilityByName('ability_thdots_tei02')
	local canCast=not bot:IsSilenced()
	local observed=Observation.Read(bot)
	local willR = observed.remaining[R_BUFF]>=1 or (canCast and Ready(r))
	local willE = observed.remaining[E_BUFF]>=1 or (canCast and Ready(e))
	if not willR and not willE then return false end
	local reserve = ValidHandle(w) and w:GetLevel() > 0 and w:GetManaCost() or 50
	local useQ = canCast and Ready(q) and (willR or guaranteedMooncake)
	local steps, requiredBuffs, initialCore = {}, {}, {}
	for _,name in ipairs({R_BUFF,E_BUFF}) do
		if observed.remaining[name]>=1 then requiredBuffs[name],initialCore[name]=true,true end
	end
	local function Add(handle, buff, isItem)
		if not ValidHandle(handle) then return end
		if not Ready(handle) or (isItem and bot:IsMuted()) or (not isItem and not canCast) then return end
		-- 开关已开时不再次点击；其它动作按可释放性选取，不用buff猜测施放回执。
		if handle:IsToggle() and handle:GetToggleState() then return end
		table.insert(steps, {handle=handle, name=handle:GetName(), buff=buff, isItem=isItem})
		if buff == R_BUFF or buff == E_BUFF then requiredBuffs[buff] = true end
	end
	Add(r, R_BUFF, false)
	Add(e, E_BUFF, false)
	Add(Item(bot, 'item_dragon_star'), 'modifier_item_dragon_star_buff', true)
	Add(Item(bot, 'item_horse_king'), 'modifier_item_horse_king_open', true)
	Add(Item(bot, 'item_trinity'), 'modifier_item_trinity_active_shield', true)
	if useQ then Add(q, nil, false) end
	-- 乳牙最后开启；冷却中的E/R不能满足乳牙前置条件。
	if willR and willE then Add(Item(bot, 'item_teeth'), 'modifier_item_teeth_berserk_buff', true) end
	if #steps == 0 and next(initialCore)==nil then return false end
	bot.THD_TeiBurstSequence = (bot.THD_TeiBurstSequence or 0) + 1
	local state = {sequence=bot.THD_TeiBurstSequence, phase='combo', target=target,
		steps=steps, index=1, requiredBuffs=requiredBuffs, initialCore=initialCore, reserve=reserve, validate=validate,
		startedAt=DotaTime(),nextValidateAt=DotaTime()+0.10,
		expires=DotaTime()+PREPARE_TIMEOUT, callbacks=0, maxGap=0}
	SelectAvailable(bot,state)
	if not state.requiredBuffs[R_BUFF] and not state.requiredBuffs[E_BUFF] then
		bot.THD_TeiBurstRetryAt=DotaTime()+1.0
		return false
	end
	local hasWork = false
	for _, step in ipairs(steps) do
		if not step.skipped then hasWork = true; break end
	end
	if not hasWork then
		-- 已有全部效果时只续认输出窗口，不停下正在进行的攻击。
		return Complete(bot,state)
	end
	bot.THD_TeiBurst = state
	bot.THD_TeiBurstReady = nil
	Log(bot, state, 'begin', 'snapshot_ready_actions')
	for _,step in ipairs(steps) do if step.skipped then Log(bot,state,'fallback',step.skipReason,step) end end
	-- 本回调立即提交连招首段；保护状态先建立，不空等EVASIVE下次仲裁。
	B.Update(bot)
	return B.IsActive(bot)
end

function B.Supplement(bot, target, handle, buff, isItem, validate, reserve)
	if not B.InCombat(bot) or B.IsActive(bot) or DotaTime() < (bot.THD_TeiSupplementRetryAt or -90) then return false end
	if not Ready(handle) or SkillMovement.IsActive(bot) or Actions.Protected(bot) or not validate(bot,target) then return false end
	if (not isItem and bot:IsSilenced()) or (isItem and bot:IsMuted()) then return false end
	if handle:IsToggle() and handle:GetToggleState() then return false end
	local reserveMana = reserve or 50
	if bot:GetMana() < handle:GetManaCost()+reserveMana then return false end
	bot.THD_TeiBurstSequence = (bot.THD_TeiBurstSequence or 0)+1
	local required = {}
	if buff == R_BUFF or buff == E_BUFF then required[buff]=true end
	local state = {sequence=bot.THD_TeiBurstSequence, flow='supplement', phase='combo',
		target=target, steps={{handle=handle,name=handle:GetName(),buff=buff,isItem=isItem}},
		index=1, requiredBuffs=required, initialCore={}, reserve=reserveMana, validate=validate,
		startedAt=DotaTime(),nextValidateAt=DotaTime()+0.10,
		expires=DotaTime()+2.0, callbacks=0, maxGap=0}
	bot.THD_TeiBurst=state
	-- 每次后补仅保护一项，确认后立即放回输出，不串成第二套全量准备。
	Log(bot,state,'followup_begin','single_ready_action',state.steps[1])
	B.Update(bot)
	return B.IsActive(bot)
end

local function ObserveExecution(bot,state)
	for _,step in ipairs(state.steps) do
		if step.queued and not step.used and ValidHandle(step.handle) then
			local toggled=step.handle:IsToggle() and step.handle:GetToggleState()~=step.beforeToggle
			local cooled=step.handle:GetCooldownTimeRemaining()>step.beforeCooldown+0.001
			if toggled or cooled then
				step.used=true;state.usedAny=true;state.usedCount=(state.usedCount or 0)+1
				if step.buff==R_BUFF or step.buff==E_BUFF then state.usedCore=true end
				Log(bot,state,'used',toggled and 'toggle_changed' or 'cooldown_started',step)
			end
		end
	end
end

local function ResetUnexecutedQueue(bot,state)
	-- 调用方已排除真实前摇/引导；只重建本次尚未使用的队尾，已消耗冷却的步骤不重放。
	bot:Action_ClearActions(true);Actions.Forget(bot)
	for _,step in ipairs(state.steps) do if not step.used then step.queued=false end end
	state.pending=nil
end

function B.Update(bot)
	if bot~=nil then ObserveOutput(bot) end
	local state = bot and bot.THD_TeiBurst
	if state == nil then return false end
	local now = DotaTime()
	state.callbacks = state.callbacks + 1
	if state.lastCallbackAt ~= nil then state.maxGap = math.max(state.maxGap, now-state.lastCallbackAt) end
	state.lastCallbackAt = now
	if not bot:IsAlive() then return Abort(bot,state,'dead') end
	if now>state.expires then state.abortReason=state.abortReason or 'prepare_timeout' end
	if state.abortReason then return Abort(bot,state,state.abortReason) end
	-- 执行回执只看本轮提交后的冷却/开关变化；真实buff由独立观测层消费。
	ObserveExecution(bot,state)
	ObserveCoverage(bot,state)
	while state.index <= #state.steps do
		local step = state.steps[state.index]
		if not step.skipped and not step.used then
			state.pending=step.queued and step or nil
			break
		end
		state.index=state.index+1;state.pending=nil
	end
	if state.index>#state.steps then
		if Casting(bot) or bot:NumQueuedActions()>0 then return true end
		return Complete(bot,state)
	end
	if bot:IsHexed() or bot:IsStunned() or bot:IsNightmared() or bot:IsDisarmed()
	or not Actions.ValidTarget(state.target) then return Abort(bot,state,'target_or_safety_changed') end
	-- 回执逐回调观察，带周边扫描的完整安全评估最多每0.10秒一次。
	if now>=state.nextValidateAt then
		state.nextValidateAt=now+0.10
		if not state.validate(bot,state.target) then return Abort(bot,state,'target_or_safety_changed') end
	end
	if state.pending then
		local pending=state.pending
		if Casting(bot,pending) then return true end
		local empty=bot:NumQueuedActions()==0 and now-pending.issuedAt>=EMPTY_QUEUE_GRACE
		if not empty and now<=pending.confirmUntil then return true end
		-- 接管前原生可能清队列；入队丢失后不等待buff或旧0.8秒屏障。
		if bot:GetActiveMode()~=BOT_MODE_EVASIVE_MANEUVERS and now-pending.issuedAt<0.40 then return true end
		ResetUnexecutedQueue(bot,state)
		local usable,reason=CanUse(bot,pending)
		if not usable then Skip(bot,state,pending,reason)
		elseif bot:GetActiveMode()~=BOT_MODE_EVASIVE_MANEUVERS then Skip(bot,state,pending,'mode_not_acquired')
		end
		state.repairReason=empty and 'submitted_action_missing' or 'queued_action_stalled'
		while state.index<=#state.steps and (state.steps[state.index].skipped or state.steps[state.index].used) do state.index=state.index+1 end
		if state.index>#state.steps then return Complete(bot,state) end
	end
	if Casting(bot) or bot:NumQueuedActions()>0 then return true end
	SelectAvailable(bot,state)
	while state.index<=#state.steps and (state.steps[state.index].skipped or state.steps[state.index].used) do state.index=state.index+1 end
	if state.index>#state.steps then return Complete(bot,state) end
	if state.repairReason then
		local allowed,reason=RetryBudget(bot,state)
		if not allowed then
			-- 窗口不足先舍弃可选Q，再判断剩余核心/物品是否值得补交。
			for index=state.index,#state.steps do
				local step=state.steps[index]
				if step.name=='ability_thdots_tei01' and not step.used and not step.skipped then Skip(bot,state,step,'optional_q_retry_budget') end
			end
			allowed,reason=RetryBudget(bot,state)
		end
		if not allowed then
			Log(bot,state,'queue_repair_skip',reason)
			for index=state.index,#state.steps do
				local step=state.steps[index]
				if not step.used and not step.skipped then Skip(bot,state,step,reason) end
			end
			return Complete(bot,state)
		end
		if state.retryBudget.steps==0 then return Complete(bot,state) end
		state.repairs=(state.repairs or 0)+1
		Log(bot,state,'queue_repair',state.repairReason)
		state.repairReason=nil
	end
	local batch,castTime={},0
	for index=state.index,#state.steps do
		local step=state.steps[index]
		if not step.skipped and not step.used then
			-- 依赖动作只作独立观测的准入；不满足就回退，不等待buff再推进。
			if #batch>0 and (step.name=='ability_thdots_tei01' or step.name=='item_teeth') then break end
			local usable,reason=CanUse(bot,step)
			if not usable then Skip(bot,state,step,reason)
			elseif step.name=='ability_thdots_tei01' and not MooncakeSafe(bot) then Skip(bot,state,step,'mooncake_not_safe')
			elseif step.name=='ability_thdots_tei01' and (bot:WasRecentlyDamagedByAnyHero(0.60)
				or (Actions.ValidTarget(state.target) and state.target:GetAttackTarget()==bot)) then Skip(bot,state,step,'optional_q_under_pressure')
			elseif step.name=='item_teeth' and not Observation.Read(bot).bothCoreReady then Skip(bot,state,step,'teeth_core_not_observed')
			else
				castTime=castTime+math.max(0,step.handle:GetCastPoint())
				step.beforeCooldown=step.handle:GetCooldownTimeRemaining()
				step.beforeToggle=step.handle:IsToggle() and step.handle:GetToggleState() or false
				step.confirmUntil=now+castTime+QUEUE_MARGIN
				table.insert(batch,step)
			end
		end
	end
	if #batch==0 then return Complete(bot,state) end
	state.batches=(state.batches or 0)+1
	if not state.issuedAny then Log(bot,state,'combo_started','direct_order') end
	-- 每段首项直接起手，其余一次入队；不插固定Delay，不等待逐项Lua发单。
	for index,step in ipairs(batch) do
		local action=index==1 and 'Action_UseAbility' or 'ActionQueue_UseAbility'
		if index==1 then bot:Action_UseAbility(step.handle) else bot:ActionQueue_UseAbility(step.handle) end
		if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot,step.handle,'THDFuncLib/heroes/tei/tei_burst.lua:B.Update:combo',action,nil,nil,nil) end) end
		step.queued=true;state.issuedAny=true
		step.issuedAt=now;step.attempts=(step.attempts or 0)+1
		Log(bot,state,'issued',index==1 and 'combo_head' or 'combo_queued',step)
	end
	Actions.Forget(bot);Actions.NoteIssued(bot,'tei_burst_combo')
	state.pending=batch[1]
	return true
end

function B.GetDesire(bot)
	local state = bot and bot.THD_TeiBurst
	if state == nil then return BOT_MODE_DESIRE_NONE end
	if not bot:IsAlive() then Abort(bot,state,'dead');return BOT_MODE_DESIRE_NONE end
	if DotaTime() > state.expires then
		-- 超时撤销队尾，真实前摇/引导结束前继续持有保护。
		B.Update(bot)
		if bot.THD_TeiBurst == nil then return BOT_MODE_DESIRE_NONE end
	end
	return BOT_MODE_DESIRE_ABSOLUTE + 0.01
end

function B.OnEnd(bot)
	local state = bot and bot.THD_TeiBurst
	if state == nil then return false end
	return Abort(bot,state,'mode_lost')
end

return B
