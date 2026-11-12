-- R12影子R2：补齐有界攻击起手与交接诊断，保留R15中立保护暂停/恢复和真实增益分档。
local Bridge=require(GetScriptDirectory()..'/THDFuncLib/native_mode_policy')
local Combat=require(GetScriptDirectory()..'/THDFuncLib/combat_estimation')
local Power=require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local Illusion=require(GetScriptDirectory()..'/THDFuncLib/illusion')
local Observation=require(GetScriptDirectory()..'/THDFuncLib/heroes/tei/tei_burst_observation')
local Config=require(GetScriptDirectory()..'/THDFuncLib/heroes/tei/tei_config').BURST_POLICY
local P={OWNER='tei_burst_r12',GROUP='combat'}
local E='modifier_ability_thdots_tei03'
local R='modifier_ability_thdots_tei04'
local T='modifier_item_teeth_berserk_buff'
local D='modifier_item_dragon_star_buff'
local ALL_DAMAGE=DAMAGE_TYPE_ALL or 7
local function Finite(v) return type(v)=='number' and v==v and math.abs(v)<math.huge end
local function Valid(unit) return unit~=nil and not unit:IsNull() and unit:IsAlive() end
local function Enemy(bot,unit)
	return Valid(unit) and unit:GetTeam()~=bot:GetTeam() and unit:CanBeSeen() and not unit:IsInvulnerable() and not unit:IsAttackImmune()
end
-- 只按可见线索排除疑似幻象，无法判断的敌方英雄保留为候选。
local function Hero(bot,unit) return Enemy(bot,unit) and unit:IsHero() and not Illusion.IsSuspected(unit) end
local function State(bot)
	if bot.THD_TeiBurstPolicy==nil then bot.THD_TeiBurstPolicy={lastAt=-90,lastEstimate=-90,lastLog=-90,lastAttack=-90} end
	return bot.THD_TeiBurstPolicy
end
local function Pause(s,now,reason)
	s.pausedAt=s.pausedAt or now;s.pauseReason=reason
end
local function AttackDeadline(episode)
	return episode and (episode.graceDeadline or episode.deadline) or -1
end
local function Resume(s,now)
	if s.pausedAt==nil then return end
	-- 只补偿已有输出轮次的真实保护时间；在找目标/估算前结清，不把后续追路也算作暂停。
	if s.episode~=nil then
		local elapsed=math.max(0,now-s.pausedAt)
		s.episode.deadline=s.episode.deadline+elapsed
		if s.episode.graceDeadline~=nil then s.episode.graceDeadline=s.episode.graceDeadline+elapsed end
		s.episode.pauseTotal=(s.episode.pauseTotal or 0)+elapsed
	end
	s.pausedAt,s.pauseReason=nil,nil
end
local function Remaining(bot)
	return Observation.Read(bot).remaining
end
local function Special(ability,name,fallback)
	if ability==nil or ability:IsNull() then return fallback end
	local value=ability:GetSpecialValueInt(name)
	return value~=0 and value or fallback
end
local function Item(bot,name)
	for i=0,5 do local item=bot:GetItemInSlot(i);if item~=nil and item:GetName()==name then return item end end
end
local function Protected(bot,options)
	if options and options.protected then return true end
	if bot.THD_TeiBurst~=nil or bot.THD_TeiBackstep~=nil or bot.THD_TeiEngagement~=nil then return true end
	if bot:IsChanneling() or bot:IsCastingAbility() or bot:IsUsingAbility() or bot:NumQueuedActions()>0 then return true end
	local active=bot:GetCurrentActiveAbility()
	return active~=nil and (active:IsInAbilityPhase() or active:IsChanneling())
end
local function Log(bot,s,decision,receipt)
	local now=DotaTime();local key=decision.phase..':'..decision.reason..':'..(receipt.reason or receipt.status)..':'..(s.pauseReason or 'none')
		..':'..(decision.progressState or 'none')..':'..(decision.handoff or 'none')
		..':'..tostring(s.native~=nil and s.native.ageAdjusted==true)
	if key==s.logKey and (decision.score==nil or now-s.lastLog<1.0) then return end
	s.logKey,s.lastLog=key,now
	local last=s.native or {}
	-- native_age保留当前原始年龄；native_read_age另记门面读取时用于判定的年龄。
	print(string.format('[BOT][TeiBurstPolicy] version=NMP1 policy_revision=TEI-R12-SHADOW-R2 mode=%d time=%.3f player=%d phase=%s reason=%s score=%.3f hp=%.1f contact=%.3f incoming=%.1f recovery=%.1f ratio=%.3f first_hit=%.3f projected_hp=%.1f bridge=%s sequence=%s native_sequence=%s native_phase=%s native_reason=%s native_age=%s native_cycle=%s native_attack=%s candidate_attack=%s native_retreat=%s candidate_retreat=%s estimate=%s incoming_quality=%s heal_round=%.1f regen=%.1f attack_period=%.3f teeth_active=%s attack_progress=%s sustain_attacks=%s sustain_elapsed=%.3f health_rate=%.1f paused=%s pause_reason=%s pause_elapsed=%.3f pause_total=%.3f attack_deadline=%.3f attack_remaining=%.3f attack_base_deadline=%.3f attack_grace=%s progress_state=%s attack_action=%s attack_target_match=%s next_swing=%.3f hold_candidate=%s hold_active=%s handoff_state=%s native_gate=%s native_target_match=%s publish_until=%.3f facade_revision=%s native_read_age=%s native_age_adjusted=%s',
		Config.MODE,now,bot:GetPlayerID(),decision.phase,decision.reason,decision.score or 0,bot:GetHealth(),decision.contact or 0,
		decision.incoming or 0,decision.recovery or 0,decision.ratio or 0,decision.firstHit or 0,decision.projectedHealth or bot:GetHealth(),
		receipt.reason or receipt.status,tostring(receipt.sequence or 0),tostring(last.sequence),tostring(last.phase),tostring(last.reason),
		tostring(last.at and now-last.at),tostring(last.cycle),
		tostring(last.nativeAttack),tostring(last.candidateAttack),tostring(last.nativeRetreat),tostring(last.candidateRetreat),
		decision.contact~=nil and 'attack_lifesteal_partial' or 'unavailable',decision.quality or 'unavailable',
		decision.healRound or 0,decision.regen or 0,decision.period or 0,tostring(decision.teethActive==true),
		tostring(s.progress or 0),tostring(s.episode and s.episode.attacks or 0),
		s.sustainSince and math.max(0,now-s.sustainSince) or 0,s.healthRate or 0,
		tostring(s.pausedAt~=nil),s.pauseReason or 'none',s.pausedAt and math.max(0,now-s.pausedAt) or 0,
		s.episode and s.episode.pauseTotal or 0,AttackDeadline(s.episode),
		s.episode and AttackDeadline(s.episode)-(s.pausedAt or now) or -1,
		s.episode and s.episode.deadline or -1,tostring(s.episode~=nil and s.episode.graceDeadline~=nil),
		decision.progressState or 'none',tostring(decision.attackAction or -1),tostring(decision.attackTargetMatch==true),decision.nextSwing or 0,
		tostring(decision.holdCandidate==true),tostring(decision.canHold==true),decision.handoff or 'none',
		tostring(decision.nativeGate==true),tostring(decision.nativeTargetMatch==true),decision.untilAt or 0,
		tostring(Bridge.REVISION),tostring(last.age),tostring(last.ageAdjusted==true)))
end
local function Stop(bot,s,reason,phase,details)
	if s.published then Bridge.Release(P.OWNER,P.GROUP);s.published=false;s.native=Bridge.ReadLast(P.OWNER,P.GROUP) end
	s.decision=details or {};s.decision.phase=phase or 'normal';s.decision.reason=reason;s.decision.canHold=false;s.decision.at=DotaTime()
	s.receipt=nil;s.sustainSince=nil
	Log(bot,s,s.decision,{status='released',reason=reason})
	return s.decision
end
local function Observe(bot,s,now)
	if now-s.lastEstimate<Config.ESTIMATE_INTERVAL then return end
	s.lastEstimate=now;s.enemies={};s.towers={}
	for _,unit in ipairs(bot:GetNearbyHeroes(1300,true,BOT_MODE_NONE)) do
		if Hero(bot,unit) then s.enemies[#s.enemies+1]=unit;if #s.enemies>=Config.MAX_ENEMIES then break end end
	end
	for _,unit in ipairs(bot:GetNearbyTowers(1000,true)) do
		if Enemy(bot,unit) then s.towers[#s.towers+1]=unit;if #s.towers>=Config.MAX_TOWERS then break end end
	end
end
local function Target(bot,s,eActive)
	local attack=bot:GetAttackTarget()
	local eRadius=Special(bot:GetAbilityByName('ability_thdots_tei03'),'radius',800)
	local talent=bot:GetAbilityByName('special_bonus_unique_tei_5')
	if talent~=nil and talent:GetLevel()>0 then eRadius=eRadius+Special(talent,'value',200) end
	local heroes=0
	for _,unit in ipairs(s.enemies or {}) do if Hero(bot,unit) and GetUnitToUnitDistance(bot,unit)<=eRadius then heroes=heroes+1 end end
	-- 有枪斗术时允许已在攻击的小兵/建筑作锚点；E的英雄追加攻击不虚算不可见目标。
	if Enemy(bot,attack) and (Hero(bot,attack) or (eActive and heroes>0)) then return attack,eRadius end
	local current=bot:GetTarget()
	if Hero(bot,current) then return current,eRadius end
	local combat=bot.THD_TeiCombat
	if combat~=nil and Hero(bot,combat.target) then return combat.target,eRadius end
	local target,distance=nil,math.huge
	for _,unit in ipairs(s.enemies or {}) do
		if Hero(bot,unit) then local d=GetUnitToUnitDistance(bot,unit);if d<distance then target,distance=unit,d end end
	end
	return target,eRadius
end
local function Incoming(bot,s,now)
	if s.incomingAt~=nil and now-s.incomingAt<Config.ESTIMATE_INTERVAL then return s.incoming,s.quality end
	local total,quality,sources,only=0,'potential',0,nil
	for _,list in ipairs({s.enemies or {},s.towers or {}}) do for _,unit in ipairs(list) do
		if Enemy(bot,unit) then
			local distance=GetUnitToUnitDistance(unit,bot)
			local coverage=unit:GetAttackTarget()==bot and 1 or (distance<=unit:GetAttackRange()+100 and 0.75 or 0.35)
			local result=Combat.EstimateDamage(unit,bot,{basis='potential',window=Config.WINDOW})
			local damage
			if result.status=='ok' then damage=result.damage;if result.coverage=='partial' then quality='partial_potential' end
			else
				-- 无增强服务时保留原生公开估伤，并以普通攻击作已知下界；未知不解释为零。
				damage=unit:GetEstimatedDamageToTarget(false,bot,Config.WINDOW,ALL_DAMAGE)
				local physical=Power.EstimateAttackDamage(unit,bot,Config.WINDOW,1)
				if not Finite(damage) or physical==nil then return nil,'unavailable' end
				damage=math.max(damage,physical);quality='native_potential_partial'
			end
			if not Finite(damage) or damage<0 then return nil,'unavailable' end
			total=total+damage/Config.WINDOW*coverage
			if damage>0 then sources=sources+1;only=unit end
		end
	end end
	s.incomingAt,s.incoming,s.quality=now,total*Config.INCOMING_MARGIN,quality
	s.incomingSources,s.onlyThreat=sources,only
	return s.incoming,quality
end
local function Forecast(bot,s,target,eRadius,eActive,times,now)
	local attack=Power.GetAttackSnapshot(bot)
	if attack==nil then return nil,'attack_unavailable' end
	local period=math.max(0.05,attack.attackPeriod)
	local gap=math.max(0,GetUnitToUnitDistance(bot,target)-attack.attackRange-24)
	local approach=gap/math.max(1,bot:GetCurrentMovementSpeed())
	local contact=gap<=0 and 0.95 or (approach<=Config.CONTACT_GRACE and 0.65 or 0)
	if contact==0 then return nil,'no_short_contact' end
	local incoming,quality=Incoming(bot,s,now)
	if incoming==nil then return nil,quality end
	local point=math.min(period,math.max(0.03,bot:GetAttackPoint()))
	-- 出手时间仅比较变化；本地观察时间统一用DotaTime，不混用原生时间戳的时间域。
	local nextSwing=s.attackObservedAt and math.max(0,s.attackObservedAt+period-now) or 0
	local execute=math.max(approach+point,nextSwing)
	local projectile=bot:GetAttackProjectileSpeed()
	local function Flight(unit) return projectile>0 and GetUnitToUnitDistance(bot,unit)/projectile or 0 end
	local firstHit=execute+Flight(target)
	local primaryHit=firstHit
	local primary=Power.EstimateAttackDamage(bot,target,period,1)
	if primary==nil then return nil,'attack_damage_unavailable' end
	-- 只给确定的普攻与E追加攻击吸血预算；R条件伤害、暴击/特效的额外收益不提前全计。
	local healRound,parts=0,{}
	-- 隐藏吸血01会被固定7.38 Bot HasModifier过滤；依据真实可见的乳牙主动状态建模。
	if times[T]>0 then
		local factor=Special(Item(bot,'item_teeth'),'lifesteal_percent',100)/100*Config.HEAL_CREDIT*contact
		local function Add(unit,damage,extra)
			local amount=damage*factor;local flight=Flight(unit);local at=execute+flight
			if at<=times[T] and (not extra or execute<=times[E]) then healRound=healRound+amount end
			parts[#parts+1]={unit=unit,at=at,flight=flight,heal=amount,extra=extra}
		end
		Add(target,primary)
		if eActive then for _,unit in ipairs(s.enemies or {}) do
			if unit~=target and Hero(bot,unit) and GetUnitToUnitDistance(bot,unit)<=eRadius then
				local extra=Power.EstimateAttackDamage(bot,unit,period,1)
				if extra==nil then return nil,'e_lifesteal_unavailable' end
				Add(unit,extra,true)
			end
		end end
	end
	local life=math.max(times[E],times[R],times[T]);local window=math.min(Config.WINDOW,life)
	local regen=math.max(0,bot:GetHealthRegen())
	local recovery=regen+healRound/period
	-- 按每个目标的投射物延迟列出短窗回补；不从第零秒计满吸血，也不存储过量治疗。
	local events={}
	local firstRecovery=math.huge
	for _,part in ipairs(parts) do
		local at=part.at
		while at<=math.min(window,times[T]) and (not part.extra or at-part.flight<=times[E]) do
			events[#events+1]={at=at,heal=part.heal};firstRecovery=math.min(firstRecovery,at);at=at+period
		end
		if part.at<=times[T] and (not part.extra or execute<=times[E]) then firstRecovery=math.min(firstRecovery,part.at) end
		-- 已观察出手的预测在途回补；用上次采样时刻作最早发射时刻，避免把已落地治疗重复记入未来。
		for _,shot in ipairs(s.fires or {}) do
			local earliest=shot.at+part.flight-now
			local remaining=shot.observed+part.flight-now
			if shot.targets[part.unit] and earliest>0 and remaining<=times[T] then
				firstRecovery=math.min(firstRecovery,remaining)
				if remaining<=window then events[#events+1]={at=remaining,heal=part.heal} end
			end
		end
	end
	table.sort(events,function(a,b) return a.at<b.at end)
	local projected,minimum,elapsed=bot:GetHealth(),bot:GetHealth(),0
	for _,event in ipairs(events) do
		projected=projected+(regen-incoming)*(event.at-elapsed);minimum=math.min(minimum,projected)
		projected=math.min(bot:GetMaxHealth(),projected+event.heal);elapsed=event.at
	end
	projected=projected+(regen-incoming)*(window-elapsed);minimum=math.min(minimum,projected)
	if firstRecovery<math.huge then firstHit=firstRecovery end
	local firstBuffer=bot:GetHealth()+(regen-incoming)*firstHit
	local killWindow=Hero(bot,target) and s.incomingSources==1 and s.onlyThreat==target and primary>=target:GetHealth()
		and primaryHit<=window and bot:GetHealth()+(regen-incoming)*primaryHit>0
	return {period=period,contact=contact,firstHit=firstHit,incoming=incoming,recovery=recovery,ratio=recovery/math.max(1,incoming),
		attackAction=bot:GetCurrentActionType(),attackTargetMatch=bot:GetAttackTarget()==target,nextSwing=execute,
		projectedHealth=projected,minimumHealth=minimum,firstBuffer=firstBuffer,healRound=healRound,regen=regen,
		teethActive=times[T]>0,quality=quality,killWindow=killWindow},nil
end

local function Update(bot,options)
	if bot==nil or bot:IsNull() then return end
	local s=State(bot);local now=DotaTime()
	if Config.MODE==0 or not bot:IsAlive() or bot:IsIllusion() then
		s.fires=nil;s.attackStamp=nil;s.episode=nil;s.pausedAt=nil;s.pauseReason=nil;s.hpAt=nil
		return Stop(bot,s,'disabled_or_dead')
	end
	local stamp=bot:GetLastAttackTime()
	if s.attackStamp~=nil and stamp~=s.attackStamp then
		s.attackObservedAt=s.stampSampleAt or now;s.progress=(s.progress or 0)+1
		local target=bot:GetAttackTarget();local shot={at=s.attackObservedAt,observed=now,targets={}}
		if Enemy(bot,target) then shot.targets[target]=true end
		if s.lastEActive and bot:HasModifier(E) then
			for _,unit in ipairs(s.enemies or {}) do
				if Hero(bot,unit) and GetUnitToUnitDistance(bot,unit)<=(s.eRadius or 800) then shot.targets[unit]=true end
			end
		end
		s.fires=s.fires or {};s.fires[#s.fires+1]=shot
	end
	s.attackStamp,s.stampSampleAt,s.lastEActive=stamp,now,bot:HasModifier(E)
	while s.fires~=nil and #s.fires>0 and (#s.fires>16 or now-s.fires[1].at>2.0) do table.remove(s.fires,1) end
	if Protected(bot,options) then
		Pause(s,now,options and options.protectedReason or 'protected_lifecycle')
		return Stop(bot,s,'protected_lifecycle','prepare')
	end
	local unable=bot:IsDisarmed() or bot:IsStunned() or bot:IsHexed()
	-- 暂停边界逐回调记录，发布/周边估算仍走原限频；新轮次不继承上一段准备时间。
	if unable then Pause(s,now,'unable_to_attack') else Resume(s,now) end
	if now-s.lastAt<Config.PUBLISH_INTERVAL then return s.decision end
	s.lastAt=now
	local times=Remaining(bot)
	local e,r,t,d=times[E]>0 and 1 or 0,times[R]>0 and 1 or 0,times[T]>0 and 1 or 0,times[D]>0 and 1 or 0
	if e+r+t==0 then s.episode=nil;s.pausedAt=nil;s.pauseReason=nil;s.hpAt=nil;return Stop(bot,s,'burst_ended') end
	if unable then return Stop(bot,s,'unable_to_attack') end
	Observe(bot,s,now)
	local target,eRadius=Target(bot,s,e==1)
	s.eRadius=eRadius
	if not Enemy(bot,target) then return Stop(bot,s,'target_unavailable') end
	local estimate,why=Forecast(bot,s,target,eRadius,e==1,times,now)
	if estimate==nil then return Stop(bot,s,why) end
	local score=0.25*e+0.30*r+0.20*t+0.10*d+0.15*e*r
	estimate.score=score
	if s.episode==nil then s.episode={started=now,deadline=now+math.max(0.60,1.5*estimate.period),attacks=0,progress=s.progress,firstSequence=nil,pauseTotal=0} end
	local episode=s.episode
	if s.progress~=episode.progress then
		episode.progress=s.progress;episode.deadline=now+math.max(0.60,1.5*estimate.period);episode.attacks=episode.attacks+1
		episode.graceDeadline,episode.graceTarget=nil,nil
	end
	estimate.progressState='within_budget'
	if now+Config.PUBLISH_INTERVAL>=episode.deadline then
		-- 在下次发布前到期时提前核对起手，避免先失联再补宽限；余量仍锚定原期限。
		-- 动作类型不是出手回执：只给同一射程内攻击有界余量，不增加出手数或续期基础预算。
		local waiting=estimate.attackAction==BOT_ACTION_TYPE_ATTACK and estimate.attackTargetMatch
			and estimate.contact>=Config.SUSTAIN_CONTACT and (episode.graceTarget==nil or episode.graceTarget==target)
			and now<=episode.deadline+Config.ATTACK_START_GRACE
		episode.graceDeadline=waiting and episode.deadline+Config.ATTACK_START_GRACE or nil
		if waiting then
			episode.graceTarget=target;estimate.progressState='attack_start_grace'
		elseif now>episode.deadline then
			estimate.progressState='expired';return Stop(bot,s,'no_attack_progress','blocked',estimate)
		end
	end
	if estimate.firstBuffer<=0 or (estimate.minimumHealth<=0 and not estimate.killWindow) then return Stop(bot,s,'recovery_too_late','blocked',estimate) end
	if score<Config.OPENING_SCORE then return Stop(bot,s,'insufficient_burst') end
	if s.hpAt==nil or now-s.hpAt>=0.25 then
		s.healthRate=s.hpAt~=nil and (bot:GetHealth()-s.hp)/(now-s.hpAt) or 0;s.hpAt,s.hp=now,bot:GetHealth()
	end
	local phase,params='opening',Config.OPENING
	if score>=Config.ASSAULT_SCORE then phase,params='assault',Config.ASSAULT end
	-- rho不足1仍可强攻；持续回补档需要出手与净血量趋势共同支持，不用固定血量比例退出。
	local sustainable=phase=='assault' and estimate.contact>=Config.SUSTAIN_CONTACT and estimate.ratio>=Config.SUSTAIN_RATIO
	and estimate.healRound>0 and episode.attacks>=2 and (s.healthRate or 0)>=-math.max(0.05*bot:GetMaxHealth(),0.35*estimate.incoming)
	if sustainable then
		s.sustainSince=s.sustainSince or now
		if now-s.sustainSince>=0.15 then phase,params='sustain',Config.SUSTAIN end
	else s.sustainSince=nil
	end
	local life=math.max(times[E],times[R],times[T]);local alpha=math.min(1,life/Config.FADE_WINDOW)
	local ttl=Config.TTL
	for _,remaining in pairs(times) do if remaining>0 then ttl=math.min(ttl,remaining) end end
	if ttl<=0.001 then return Stop(bot,s,'buff_expiring') end
	-- 即使Lua随后失联，原生租约也不能跨过当前出手预算或起手宽限的固定末端。
	local progressRemaining=AttackDeadline(episode)-now
	if progressRemaining<=0.001 then return Stop(bot,s,'attack_budget_expiring','blocked',estimate) end
	ttl=math.min(ttl,progressRemaining)
	local packetPhase=alpha<1 and 'decay' or phase
	local wasPublished=s.published
	local receipt=Bridge.Publish{owner=P.OWNER,group=P.GROUP,mode=Config.MODE,phase=packetPhase,ttl=ttl,target=target,
		requireExecutableAttack=true,modes={
			[BOT_MODE_ATTACK]={direction='raise',mul=1+alpha*(params.mul-1),floor=alpha*params.floor,ceiling=Config.ATTACK_CEILING},
			[BOT_MODE_RETREAT]={direction='lower',mul=1-alpha*(1-params.retreat)},
		}}
	s.published=receipt.status=='accepted';s.receipt=receipt;s.native=Bridge.ReadLast(P.OWNER,P.GROUP)
	if receipt.sequence~=nil and (episode.firstSequence==nil or not wasPublished) then
		-- 真正释放后重新具备输出条件才建立新交接；心跳/原生拒绝不刷新出手预算。
		episode.firstSequence,episode.handoffStarted=receipt.sequence,now
	end
	local last=s.native
	-- 影子也记录假设允许应用时的交接结果；实际保持仍要求双端应用和原生applied回执。
	local targetMatch=last.publishedTarget==target
	local nativeGate=last.status=='ok' and last.recent and last.eligible and targetMatch
		and last.sequence>=(episode.firstSequence or math.huge)
	local waitingReceipt=now-(episode.handoffStarted or episode.started)<=Config.HANDOFF_GRACE
		and (last.status~='ok' or last.cycle==0 or last.sequence<(episode.firstSequence or math.huge))
	-- 原生仲裁并非每帧运行；新快照有效且同目标门槛回执仍近期时，可续租已确认输出，避免0.35秒边界抖动。
	local managed=receipt.managed and nativeGate and last.mode==2 and last.requestedMode==2 and last.applied
	local pending=receipt.managed and waitingReceipt
	estimate.phase,estimate.reason,estimate.score,estimate.target,estimate.at=packetPhase,estimate.killWindow and 'single_threat_kill_window' or 'short_window_viable',score,target,now
	estimate.untilAt=receipt.untilAt or now
	estimate.nativeGate,estimate.nativeTargetMatch=nativeGate,targetMatch
	estimate.holdCandidate=s.published and (nativeGate or waitingReceipt)
	estimate.handoff=not s.published and 'unavailable' or (nativeGate and 'confirmed' or (waitingReceipt and 'pending' or 'rejected'))
	estimate.canHold=Config.MODE==2 and s.published and (managed or pending)
	s.decision=estimate;Log(bot,s,estimate,receipt)
	return estimate
end

function P.Update(bot,options)
	-- 新增影子采样不可截断原能力入口；读取不可用只释放本策略，不制造零伤害/零恢复结论。
	local ok,decision=pcall(Update,bot,options)
	if ok then return decision end
	if bot~=nil then
		local s=State(bot);s.lastError=tostring(decision)
		local stopped,result=pcall(Stop,bot,s,'estimate_unavailable')
		if stopped then return result end
		s.decision={phase='normal',reason='estimate_unavailable',canHold=false,at=DotaTime()}
	end
end

function P.ShouldHold(bot)
	local s=bot and bot.THD_TeiBurstPolicy
	return Config.MODE==2 and bot:IsAlive() and s~=nil and s.decision~=nil and s.decision.canHold==true
		and DotaTime()-s.decision.at<=Config.TTL and DotaTime()<s.decision.untilAt and Enemy(bot,s.decision.target)
		and s.episode~=nil and DotaTime()<AttackDeadline(s.episode)
		and (s.episode.graceDeadline==nil or (bot:GetCurrentActionType()==BOT_ACTION_TYPE_ATTACK and bot:GetAttackTarget()==s.decision.target))
		and not bot:IsDisarmed() and not bot:IsStunned() and not bot:IsHexed()
		and GetUnitToUnitDistance(bot,s.decision.target)<=bot:GetAttackRange()+24+bot:GetCurrentMovementSpeed()*Config.CONTACT_GRACE
end
function P.ShouldRetreat(bot,ordinary) return ordinary and not P.ShouldHold(bot) end
return P
