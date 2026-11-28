local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Power = require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Geometry = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Towers = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local HeroData = require(GetScriptDirectory()..'/THDFuncLib/modes/laning/lane_assignment_generated')
local Config = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local Q = {}

local DASH_STATE = 'modifier_thdots_youmu01_think_interval'
local FIGHT_RADIUS = 1200

local function UnitID(unit)
	if unit == nil or unit:IsNull() then return 'none' end
	if not unit:CanBeSeen() then return 'unseen' end
	return unit:IsHero() and tostring(unit:GetPlayerID()) or 'nonhero'
end

-- 只在决策变化/阶段转换时记录；发单、位移和攻击目标观察不混作命中证据。
local function Trace(bot,event,fields,force)
	if not Config.DEBUG then return end
	local now = DotaTime()
	local key = event..':'..tostring(fields.reason)..':'..tostring(fields.target_pid)..':'..tostring(fields.ability)
	bot.THD_YoumuTrace = bot.THD_YoumuTrace or {}
	local previous = bot.THD_YoumuTrace[key]
	if not force and previous ~= nil and now>=previous and now-previous<2 then return end
	bot.THD_YoumuTrace[key] = now
	local keys,parts = {},{}
	-- 阶段日志同时保留本体朝向和目标实时位置，区分回身追击与无目标回走。
	local state = bot.THD_YoumuEngagement
	if fields.sequence ~= nil and state ~= nil and fields.sequence == state.sequence then
		local location,target = bot:GetLocation(),state.target
		fields.facing=bot:GetFacing();fields.bot_x=location.x;fields.bot_y=location.y
		if target ~= nil and not target:IsNull() and target:CanBeSeen() then
			local point=target:GetLocation()
			fields.target_x=point.x;fields.target_y=point.y
		end
	end
	for name in pairs(fields) do keys[#keys+1] = name end
	table.sort(keys)
	for _,name in ipairs(keys) do parts[#parts+1] = name..'='..tostring(fields[name]):gsub('%s','_') end
	print(string.format('[BOT][YoumuQ] revision=YOUMU-Q5 time=%.3f pid=%s event=%s %s',
		now,bot:GetPlayerID(),event,table.concat(parts,' ')))
end

function Q.MobilityBlock(bot)
	-- 魔人是束缚并逐帧钉位，IsRooted/IsFullyCastable不能覆盖此情况；只拦Q/R。
	if bot:HasModifier('modifier_item_morenjingjuan_antiblink') then return 'moren_antiblink' end
	if bot:IsRooted() then return 'rooted' end
	if bot:HasModifier('modifier_thdots_yugi04_bot_no_displacement')
		or bot:HasModifier('modifier_thdots_yugi04_think_interval') then return 'yugi_no_displacement' end
	return nil
end

function Q.NoteBlocked(bot,ability,reason)
	Trace(bot,'blocked',{reason=reason,ability=ability:GetName(),target_pid='none'})
end

local function VisibleHero(unit)
	return unit ~= nil and not unit:IsNull() and unit:CanBeSeen() and unit:IsAlive()
		and unit:IsHero() and not J.IsSuspiciousIllusion(unit)
end

local function Enemy(bot,unit)
	return VisibleHero(unit) and unit:GetTeam() ~= bot:GetTeam() and J.CanBeAttacked(unit)
end

local function Retreating(bot)
	return J.IsRetreating(bot) or (J.GetHP(bot)<0.35
		and (bot:WasRecentlyDamagedByAnyHero(2) or bot:WasRecentlyDamagedByTower(2)))
end

-- 目标硬失效与暂时模式变化分别记录；不靠一次模式跳变永久丢掉落地交接。
local function TargetIssue(bot,target)
	if target == nil then return 'target_missing' end
	if target:IsNull() then return 'target_removed' end
	if not target:CanBeSeen() then return 'target_unseen' end
	if not target:IsAlive() then return 'target_dead' end
	if target:GetTeam() == bot:GetTeam() then return 'target_team_changed' end
	if not target:IsHero() then return 'target_not_hero' end
	if J.IsSuspiciousIllusion(target) then return 'target_suspected_illusion' end
	if target:IsInvulnerable() then return 'target_invulnerable' end
	if target:IsAttackImmune() then return 'target_attack_immune' end
	if not J.CanBeAttacked(target) then return 'target_unattackable' end
	if GetUnitToUnitDistance(bot,target)>FIGHT_RADIUS then return 'target_out_of_range' end
	return nil
end

local function RetreatIssue(bot)
	if J.GetHP(bot)<0.35 and (bot:WasRecentlyDamagedByAnyHero(2) or bot:WasRecentlyDamagedByTower(2)) then
		return 'retreat_low_health',true
	end
	if J.IsSeriouslyRetreating(bot) then return 'retreat_serious',true end
	if J.IsRetreating(bot) then return 'retreat_mode',false end
	return nil,false
end

local function FollowContact(bot,target)
	local issue = TargetIssue(bot,target)
	if issue ~= nil then return false,issue end
	local distance,range = GetUnitToUnitDistance(bot,target),bot:GetAttackRange()
	local chase = math.min(450,range+bot:GetCurrentMovementSpeed()*0.6)
	if distance>range+25 and Q.MobilityBlock(bot) ~= nil then return false,'follow_movement_blocked',distance end
	if distance>math.max(range+100,chase) then return false,'target_out_of_reach',distance end
	if distance>range+25 then
		local towers = Towers.Observe(bot,'youmu_q_follow')
		if not towers.available then return false,'follow_tower_unavailable',distance end
		if not Geometry.ValidateMovementSegment(bot:GetLocation(),target:GetLocation(),towers.towers,96,false) then
			return false,'follow_unsafe_path',distance
		end
	end
	return true,nil,distance
end

local function CombatMode(bot)
	local mode = bot:GetActiveMode()
	return (mode == BOT_MODE_ATTACK and bot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE)
		or mode == BOT_MODE_LANING or mode == BOT_MODE_ROAM or mode == BOT_MODE_TEAM_ROAM
		or mode == BOT_MODE_GANK or mode == BOT_MODE_DEFEND_ALLY
end

local function Disabled(unit)
	-- 缠绕仍能攻击/施法，不能从落点的空闲输出威胁中扣除。
	return unit:IsStunned() or unit:IsHexed()
end

-- 只扫描双方英雄，并显式去重本体；规模是落点附近能参战的人数，不是全图存活人数。
local function Heroes(bot,listType)
	local result,seen = {},{}
	if listType == UNIT_LIST_ALLIED_HEROES then result[1],seen[bot] = bot,true end
	for _,unit in pairs(UnitScan.Units(listType)) do
		if not seen[unit] and VisibleHero(unit) then
			seen[unit] = true
			result[#result+1] = unit
		end
	end
	return result
end

local function Context(bot,point,allies,enemies)
	local c = {size=0,alliedPower=0,enemyPower=0,engagedAlly=false,committed=0,free={},busy={}}
	local nearAllies = {}
	for _,ally in ipairs(allies) do
		local distance = Geometry.Distance(ally:GetLocation(),point)
		if distance <= FIGHT_RADIUS then
			c.size = c.size+1
			nearAllies[#nearAllies+1] = ally
			local attacking = ally:GetAttackTarget()
			local engaged = Enemy(bot,attacking)
				and GetUnitToUnitDistance(ally,attacking) <= ally:GetAttackRange()+200
			-- 只读友军当前攻击/近期受伤确认接战，不反查敌方受伤记录。
			if ally ~= bot and (engaged or ally:WasRecentlyDamagedByAnyHero(2)) then c.engagedAlly = true end
			local weight = ally == bot and 1 or (distance <= 650 and 1 or 0.55)
			c.alliedPower = c.alliedPower+Power.Estimate(ally)*weight
		end
	end
	for _,enemy in ipairs(enemies) do
		local distance = Geometry.Distance(enemy:GetLocation(),point)
		if distance <= FIGHT_RADIUS then
			c.size = c.size+1
			local busy = false
			for _,ally in ipairs(nearAllies) do
				-- 已发生的对友军攻击/伤害才算牵制，不推测敌人的技能冷却或未来施法。
				if ally ~= bot then
					if (enemy:GetAttackTarget() == ally
						and GetUnitToUnitDistance(enemy,ally)<=enemy:GetAttackRange()+200)
						or ally:WasRecentlyDamagedByHero(enemy,2) then busy = true end
				end
			end
			if busy then c.committed = c.committed+1 end
			c.busy[enemy] = busy
			local reach = math.min(900,math.max(650,enemy:GetAttackRange()+150))
			c.free[enemy] = not busy and not Disabled(enemy) and distance <= reach
			local weight = distance <= 650 and 1 or 0.55
			if busy or Disabled(enemy) then weight = weight*0.65 end
			c.enemyPower = c.enemyPower+Power.Estimate(enemy)*weight
		end
	end
	return c
end

local function BattleScale(bot,candidates,allies,enemies)
	local origin = bot:GetLocation()
	local function participates(unit)
		if Geometry.Distance(origin,unit:GetLocation())<=FIGHT_RADIUS then return true end
		for _,enemy in ipairs(candidates) do
			if GetUnitToUnitDistance(unit,enemy)<=650 then return true end
		end
		return false
	end
	local allyCount,enemyCount = 0,0
	for _,ally in ipairs(allies) do if participates(ally) then allyCount=allyCount+1 end end
	for _,enemy in ipairs(enemies) do if participates(enemy) then enemyCount=enemyCount+1 end end
	local size,now = allyCount+enemyCount,DotaTime()
	local here = Context(bot,origin,allies,enemies)
	local attacking = bot:GetAttackTarget()
	local pressure = here.engagedAlly or here.committed>0 or bot:WasRecentlyDamagedByAnyHero(2)
		or (Enemy(bot,attacking) and GetUnitToUnitDistance(bot,attacking)<=bot:GetAttackRange()+200)
	local memory = bot.THD_YoumuFightScale
	if memory == nil or now<(memory.at or now) then memory={large=false} end
	-- 同轮共享本体周围及各落点近处的参战集合；仍在接战时连续确认1.5秒才从大团降档。
	if size>=6 then memory.large=true;memory.smallSince=nil
	elseif not pressure then memory.large=false;memory.smallSince=nil
	elseif memory.large then
		if memory.at == nil or now-memory.at>0.75 then memory.smallSince=now end
		memory.smallSince=memory.smallSince or now
		if now-memory.smallSince>=1.5 then memory.large=false;memory.smallSince=nil end
	end
	memory.at=now
	bot.THD_YoumuFightScale=memory
	return {small=not memory.large,size=size,allies=allyCount,enemies=enemyCount,
		held=memory.large and size<6}
end

local function Opportunity(bot,enemy,ability)
	local attack,defense = Power.GetAttackSnapshot(bot),Power.GetDefenseSnapshot(enemy)
	if attack == nil or defense == nil then return 0 end
	-- 只估算当前普攻接触窗口；半灵、W后续减甲、暴击和R均不预支为必然伤害。
	local damage = Power.EstimateAttackDamageFromSnapshots(attack,defense,3,0.75) or 0
	-- 两次斩击在起点和中途结算；远距离Q只计贴身，不预支落点双击或后续减甲。
	local distance = GetUnitToUnitDistance(bot,enemy)
	local radius = ability:GetSpecialValueInt('damage_radius')
	local hits = distance <= radius and 2 or (distance <= radius*2 and 1 or 0)
	damage = damage+(Power.EstimateIncomingDamageFromSnapshot(defense,
		hits*(ability:GetAbilityDamage()+attack.attackDamage*0.8),DAMAGE_TYPE_PHYSICAL) or 0)
	return damage/math.max(1,defense.health)
end

local function Threat(enemy)
	-- 使用本地图生成的角色资料；同为核心/法师/关键辅助时再比较可见输出与处理机会。
	local data = HeroData.heroes[enemy:GetUnitName()]
	local roles = data ~= nil and data.roles or {}
	local role = math.max((roles.Carry or 0)*1.8,(roles.Nuker or 0)*1.7,
		(roles.Support or 0)*1.5,(roles.Disabler or 0)*1.4)
	local attack = Power.GetAttackSnapshot(enemy)
	local dps = attack ~= nil and attack.attackDamage/attack.attackPeriod or 0
	return 1+role+math.min(3,dps/100)+(enemy:IsChanneling() and 1.5 or 0)
end

function Q.Select(bot,ability,range)
	if not CombatMode(bot) or Retreating(bot) or bot:IsDisarmed() then return nil,nil,'youmu_q_not_engaging' end
	local allies,enemies = Heroes(bot,UNIT_LIST_ALLIED_HEROES),Heroes(bot,UNIT_LIST_ENEMY_HEROES)
	local candidates = {}
	for _,enemy in ipairs(enemies) do
		if Enemy(bot,enemy) and GetUnitToUnitDistance(bot,enemy)<=range then candidates[#candidates+1]=enemy end
	end
	local scale = BattleScale(bot,candidates,allies,enemies)
	local towers = Towers.Observe(bot,'youmu_q_engagement')
	if not towers.available then return nil,nil,'tower_snapshot_unavailable' end
	local best,bestPoint,bestScore,bestReason = nil,nil,-math.huge,nil
	local rejected,bestDetail,diagnostics = 'youmu_q_no_candidate',nil,{}
	for _,enemy in ipairs(candidates) do
		local point = enemy:GetLocation()
		local pathSafe = IsLocationVisible(point) and IsLocationPassable(point)
			and Geometry.ValidateMovementSegment(bot:GetLocation(),point,towers.towers,96,false)
		local reason,score = 'youmu_q_unsafe_path',nil
		if pathSafe then
			local c = Context(bot,point,allies,enemies)
			local opportunity = Opportunity(bot,enemy,ability)
			local quickFinish = opportunity >= 1.15
			local freeOthers = 0
			for other,free in pairs(c.free) do if other ~= enemy and free then freeOthers = freeOthers+1 end end
			local ratio = c.alliedPower/math.max(1,c.enemyPower)
			local small = scale.small
			local health = J.GetHP(bot)
			reason = nil
			if small then
				-- 小规模允许均势先手，不再要求友军人数严格更多；劣势只争取可靠的短收割。
				if health < (quickFinish and 0.35 or 0.4) then reason='youmu_q_low_health'
				elseif not (ratio>=0.85 or (quickFinish and ratio>=0.65 and freeOthers<=1)) then reason='youmu_q_local_power' end
			else
				-- 大团先等队友接战，再切可处理的后排；高威胁评分不能跳过落点压力门控。
				if not c.engagedAlly then reason='youmu_q_no_allied_contact'
				elseif c.committed==0 and not Disabled(enemy) and not enemy:IsRooted() then reason='youmu_q_no_followup_window'
				elseif health < (quickFinish and 0.4 or 0.5) then reason='youmu_q_low_health'
				elseif opportunity<0.25 then reason='youmu_q_low_opportunity'
				elseif freeOthers>(quickFinish and 2 or 1) then reason='youmu_q_landing_pressure'
				elseif ratio<(quickFinish and 0.6 or 0.75) then reason='youmu_q_local_power' end
			end
			if reason == nil then
				score = Threat(enemy)*(0.6+0.4*math.min(1.5,opportunity))
					+math.min(1.5,opportunity)*2-freeOthers*0.5
					-GetUnitToUnitDistance(bot,enemy)/1200
				if c.busy[enemy] then score = score+1 end
				if enemy == bot:GetTarget() then score = score+0.25 end
				if score > bestScore then
					best,bestPoint,bestScore = enemy,point,score
					bestReason = small and 'youmu_q_small_initiate' or 'youmu_q_large_pickoff'
					bestDetail = {point_size=c.size,engaged=c.engagedAlly,committed=c.committed,
						free_others=freeOthers,power_ratio=string.format('%.2f',ratio),opportunity=string.format('%.2f',opportunity)}
				end
			end
		end
		rejected = reason or rejected
		diagnostics[#diagnostics+1] = UnitID(enemy)..':'..tostring(reason or 'eligible')..':'..(score and string.format('%.1f',score) or 'none')
	end
	local fields = bestDetail or {}
	fields.target_pid=UnitID(best);fields.reason=bestReason or rejected;fields.scale=scale.small and 'small' or 'large'
	fields.heroes=scale.size;fields.allies=scale.allies;fields.enemies=scale.enemies;fields.scale_held=scale.held
	fields.hp=bot:GetHealth();fields.max_hp=bot:GetMaxHealth();fields.mode=bot:GetActiveMode()
	fields.candidates=table.concat(diagnostics,',');fields.score=best and string.format('%.1f',bestScore) or 'none'
	Trace(bot,'decision',fields)
	return best,bestPoint,bestReason or rejected
end

local function EndFollowMode(bot,state,reason)
	if state.followModeRequested and not state.followModeDone then
		Trace(bot,'follow_mode_end',{reason=reason,sequence=state.sequence,target_pid=state.targetID,
			mode=bot:GetActiveMode(),handed_off=state.handedOff==true,
			evidence='short_ownership_released_not_hit'},true)
	end
	state.followModeDone=true
end

local function Release(bot,state,reason,retry)
	EndFollowMode(bot,state,reason)
	Trace(bot,'release',{reason=reason,sequence=state.sequence,target_pid=state.targetID,phase=state.phase,
		cancel_reason=state.cancelReason,cancel_at=state.cancelAt,cancel_hard=state.cancelHard,
		first_attack_observed=state.firstAttackObserved==true,mode=bot:GetActiveMode(),hp=bot:GetHealth()},true)
	bot.THD_YoumuLastFollow={reason=reason,target=state.target,at=DotaTime()}
	bot.THD_YoumuEngagement=nil
	if retry then bot.THD_YoumuDashRetryAt=DotaTime()+0.6 end
end

local function CancelFollow(bot,state,reason,hard)
	if state.cancelHard or (state.cancelReason == reason and state.cancelHard == hard) then return end
	state.cancelReason,state.cancelHard,state.cancelAt = reason,hard,DotaTime()
	state.cancelFollow=true
	Trace(bot,'follow_cancel',{reason=reason,hard=hard,sequence=state.sequence,target_pid=state.targetID,
		phase=state.phase,mode=bot:GetActiveMode(),desire=bot:GetActiveModeDesire(),hp=bot:GetHealth()},true)
end

function Q.NoteIssued(bot,ability,target,point,reason)
	-- 进攻/撤退Q均保留同一次待确认请求，不能在每次Think重新刷新启动截止时间。
	local now = DotaTime()
	bot.THD_YoumuDashSequence=(bot.THD_YoumuDashSequence or 0)+1
	local state = {target=target,targetID=UnitID(target),ability=ability,point=point,origin=bot:GetLocation(),
		expires=now+2.5,startDeadline=now+0.8,started=false,landed=false,phase='pending',
		sequence=bot.THD_YoumuDashSequence}
	bot.THD_YoumuEngagement=state
	Trace(bot,'issued',{reason=reason,sequence=state.sequence,target_pid=state.targetID,
		goal_x=point.x,goal_y=point.y,evidence='action_call_returned_not_started'},true)
end

function Q.Update(bot)
	if not bot.THD_YoumuQ5Ready then
		bot.THD_YoumuQ5Ready=true
		Trace(bot,'ready',{reason='callback_reached',target_pid='none'},true)
	end
	local state = bot.THD_YoumuEngagement
	if not bot:IsAlive() then
		if state then Release(bot,state,'dead') end
		bot.THD_YoumuFightScale=nil;bot.THD_YoumuDashRetryAt=nil
		return
	end
	if state == nil then return end
	local now = DotaTime()
	local dash = bot:HasModifier(DASH_STATE)
	local windup = state.ability ~= nil and not state.ability:IsNull() and state.ability:IsInAbilityPhase()
	local blocked = Q.MobilityBlock(bot)
	if state.target ~= nil then
		local issue = TargetIssue(bot,state.target)
		local retreat,serious = RetreatIssue(bot)
		if issue ~= nil then CancelFollow(bot,state,issue,true)
		elseif retreat ~= nil then CancelFollow(bot,state,retreat,serious) end
		if state.cancelHard and not dash and not windup and not state.started then
			Release(bot,state,state.cancelReason);return
		end
	end
	if blocked ~= nil then
		if not dash and not windup and not state.started then Release(bot,state,blocked);return end
	end
	if dash then
		if not state.started then
			state.started=true;state.phase='dash'
			Trace(bot,'dash_started',{sequence=state.sequence,target_pid=state.targetID,evidence='self_modifier_observed'},true)
		end
	elseif windup and not state.started then
		if state.phase~='windup' then
			state.phase='windup'
			Trace(bot,'phase_started',{sequence=state.sequence,target_pid=state.targetID,evidence='ability_phase_observed'},true)
		end
	elseif state.started and not state.landed then
		state.landed=true;state.phase='landed'
		-- 截止时间只在真实落地时建立；模式评分和首击等待都不能续约。
		state.followModeUntil=math.min(state.expires,now+1.2)
		Trace(bot,'landed',{sequence=state.sequence,target_pid=state.targetID,
			x=bot:GetLocation().x,y=bot:GetLocation().y,travel=string.format('%.1f',Geometry.Distance(state.origin,bot:GetLocation())),
			goal_error=string.format('%.1f',Geometry.Distance(state.point,bot:GetLocation())),evidence='self_modifier_ended_not_hit'},true)
		if state.target == nil then Release(bot,state,'escape_no_followup');return end
		if state.cancelFollow and not state.cancelHard then
			-- 仅软模式变化允许在落地时复核一次；硬失效和不安全路径仍立即让出。
			local retreat,hard = RetreatIssue(bot)
			local safe,why = FollowContact(bot,state.target)
			if retreat ~= nil then CancelFollow(bot,state,retreat,hard)
			elseif safe then
				Trace(bot,'follow_revalidated',{reason=state.cancelReason,sequence=state.sequence,
					target_pid=state.targetID,mode=bot:GetActiveMode(),evidence='landing_contact_rechecked'},true)
				state.cancelFollow,state.cancelReason,state.cancelHard = false,nil,false
			else CancelFollow(bot,state,why,true) end
		end
		if state.cancelFollow then Release(bot,state,state.cancelReason);return end
	elseif not state.started and now>state.startDeadline then
		Release(bot,state,'dash_start_unconfirmed',true);return
	end
	-- 保护中的实际前摇/位移交由原生命周期结束；不靠截止时间强行中断它。
	if not dash and not windup and now>state.expires then Release(bot,state,'focus_expired');return end
	if state.landed and state.cancelFollow then Release(bot,state,state.cancelReason);return end
	if state.handedOff then
		local actual = bot:GetAttackTarget()
		if actual ~= state.lastObservedTarget then
			state.lastObservedTarget=actual
			Trace(bot,'attack_observed',{sequence=state.sequence,target_pid=state.targetID,actual_target_pid=UnitID(actual),
				action=bot:GetCurrentActionType(),evidence='target_state_not_hit'},true)
		end
		local clock = bot:GetLastAttackTime()
		if not state.firstAttackObserved and clock>state.attackClock then
			state.firstAttackDone=true
			state.firstAttackObserved=actual == state.target
			Trace(bot,'first_attack_clock',{sequence=state.sequence,target_pid=state.targetID,
				actual_target_pid=UnitID(actual),clock=clock,previous_clock=state.attackClock,
				matches_target=state.firstAttackObserved,ex_recent=DotaTime()-(bot.THD_YoumuGuardIssuedAt or -90)<1,
				evidence='attack_clock_advanced_not_hit'},true)
			state.attackClock=clock
		elseif not state.firstAttackDone then
			local action=bot:GetCurrentActionType()
			if state.selectedAt ~= nil and actual ~= state.target
			and (action == BOT_ACTION_TYPE_MOVE_TO or action == BOT_ACTION_TYPE_ATTACK) then
				state.firstAttackDone=true
				local note=bot.THD_LastIssuedAction
				Trace(bot,'first_attack_replaced',{sequence=state.sequence,target_pid=state.targetID,
					actual_target_pid=UnitID(actual),action=action,note_kind=note and note.kind,
					note_sequence=note and note.sequence,note_age=note and now-note.at,
					note_x=note and note.location and note.location.x,note_y=note and note.location and note.location.y,
					evidence='action_changed_source_not_proven'},true)
			elseif now>=state.firstAttackUntil then
				state.firstAttackDone=true
				Trace(bot,'first_attack_unconfirmed',{sequence=state.sequence,target_pid=state.targetID,
					actual_target_pid=UnitID(actual),action=action,evidence='observation_window_ended_not_miss'},true)
			end
		end
		if actual == state.target and state.selectedAt == nil then state.selectedAt=now end
		if actual ~= nil and actual ~= state.target and bot:GetCurrentActionType()==BOT_ACTION_TYPE_ATTACK then
			Release(bot,state,'attack_target_changed')
		end
		if state.firstAttackDone then EndFollowMode(bot,state,'first_attack_observation_ended') end
	end
end

function Q.DashBlock(bot)
	Q.Update(bot)
	local blocked = Q.MobilityBlock(bot)
	if blocked ~= nil then return blocked end
	local state = bot.THD_YoumuEngagement
	if state ~= nil and not state.landed then return 'dash_pending_or_active' end
	if DotaTime()<(bot.THD_YoumuDashRetryAt or -90) then return 'dash_retry_backoff' end
	return nil
end

function Q.WaitingForDash(bot)
	local state = bot.THD_YoumuEngagement
	return state ~= nil and not state.landed
end

function Q.CancelPending(bot,reason)
	local state = bot.THD_YoumuEngagement
	if state ~= nil and not state.started then Release(bot,state,reason) end
end

function Q.PreferredTarget(bot,range)
	Q.Update(bot)
	local state = bot.THD_YoumuEngagement
	if state ~= nil and state.started and not state.cancelFollow and Enemy(bot,state.target)
		and GetUnitToUnitDistance(bot,state.target)<=range then return state.target end
	return nil
end

function Q.HasFocus(bot)
	return Q.PreferredTarget(bot,650) ~= nil
end

function Q.HasPendingFollow(bot)
	local state=bot.THD_YoumuEngagement
	return state ~= nil and state.landed and not state.handedOff
end

function Q.PrepareFollow(bot)
	Q.Update(bot)
	local state=bot.THD_YoumuEngagement
	if state == nil or not state.landed or state.handedOff then return false end
	if bot:IsDisarmed() then Release(bot,state,'self_disarmed');return false end
	local ready,reason,distance=FollowContact(bot,state.target)
	if not ready then
		if reason == 'target_out_of_reach' then
			Trace(bot,'follow_wait',{reason=reason,sequence=state.sequence,target_pid=state.targetID,distance=distance})
		else Release(bot,state,reason) end
	end
	return ready
end

function Q.WaitingForFirstAttack(bot)
	local state=bot.THD_YoumuEngagement
	return state ~= nil and state.handedOff and not state.firstAttackDone and DotaTime()<state.firstAttackUntil
end

function Q.OutputReady(bot,target)
	local issue=TargetIssue(bot,target)
	if issue ~= nil then return false,issue end
	if bot:IsDisarmed() then return false,'self_disarmed' end
	if GetUnitToUnitDistance(bot,target)>bot:GetAttackRange()+25 then return false,'output_out_of_range' end
	if bot:GetAttackTarget() ~= target or bot:GetCurrentActionType() ~= BOT_ACTION_TYPE_ATTACK then
		return false,'output_attack_not_selected'
	end
	local state=bot.THD_YoumuEngagement
	if state ~= nil and (not state.landed or state.cancelFollow or not state.handedOff
		or not state.firstAttackDone) then return false,'q_first_attack_pending' end
	return true
end

function Q.FollowDesire(bot)
	if bot == nil or bot:GetUnitName() ~= 'npc_dota_hero_juggernaut' then return BOT_MODE_DESIRE_NONE end
	Q.Update(bot)
	local state=bot.THD_YoumuEngagement
	if state == nil or not state.landed or state.followModeDone then return BOT_MODE_DESIRE_NONE end
	if state.firstAttackDone then EndFollowMode(bot,state,'first_attack_done');return BOT_MODE_DESIRE_NONE end
	if DotaTime()>=state.followModeUntil then
		if state.handedOff then
			state.firstAttackDone=true;EndFollowMode(bot,state,'follow_mode_timeout')
		else Release(bot,state,'follow_mode_timeout') end
		return BOT_MODE_DESIRE_NONE
	end
	-- 只为已落地的安全首击让普通模式交权；危险、控制和R接管不被这段等待压住。
	if J.Retreat.ShouldYield(bot,J.Retreat.HIGH) or J.IsTowerEscapeActive(bot) then
		Release(bot,state,'follow_danger');return BOT_MODE_DESIRE_NONE
	end
	if bot:IsStunned() or bot:IsHexed() or bot:IsDisarmed() then
		Release(bot,state,'follow_self_disabled');return BOT_MODE_DESIRE_NONE
	end
	local ultimate=bot:GetAbilityByName('ability_thdots_youmu04')
	if bot:HasModifier('modifier_thdots_youmu04_states')
		or (ultimate and (ultimate:IsInAbilityPhase() or ultimate:IsChanneling())) then
		Release(bot,state,'follow_ultimate');return BOT_MODE_DESIRE_NONE
	end
	local ready,reason=FollowContact(bot,state.target)
	if not ready then
		if state.followModeRequested or reason ~= 'target_out_of_reach' then Release(bot,state,reason) end
		return BOT_MODE_DESIRE_NONE
	end
	if not state.followModeRequested then
		state.followModeRequested=true
		Trace(bot,'follow_mode_requested',{sequence=state.sequence,target_pid=state.targetID,
			until_time=state.followModeUntil,mode=bot:GetActiveMode(),evidence='candidate_not_mode_start'},true)
	end
	return BOT_MODE_DESIRE_ABSOLUTE+0.01
end

function Q.FollowModeStarted(bot)
	local state=bot.THD_YoumuEngagement
	if state ~= nil and state.followModeRequested and not state.followModeDone and not state.followModeStarted then
		state.followModeStarted=true
		Trace(bot,'follow_mode_started',{sequence=state.sequence,target_pid=state.targetID,
			mode=bot:GetActiveMode(),evidence='roam_callback_not_attack'},true)
	end
end

function Q.EndFollowMode(bot,reason)
	local state=bot and bot.THD_YoumuEngagement
	if state ~= nil and state.followModeRequested and not state.followModeDone then
		-- 模式被更高优先级任务接管就结束；绝不靠重新发攻击把动作抢回来。
		EndFollowMode(bot,state,reason)
		if not state.handedOff then Release(bot,state,reason) else state.firstAttackDone=true end
	end
end

function Q.TryFollowAttack(bot)
	Q.Update(bot)
	local state = bot.THD_YoumuEngagement
	if state == nil or not state.landed or state.handedOff or bot:IsDisarmed()
		or Actions.Protected(bot) then return false end
	if not Q.PrepareFollow(bot) then return false end
	-- 先交接到空动作的ROAM窗口，再发唯一攻击，防止原生对线当帧接回移动。
	if Q.FollowDesire(bot)<=0 or bot:GetActiveMode() ~= BOT_MODE_ROAM or not state.followModeStarted then return false end
	-- 距离暂不足时保留短窗口；合法时只交接一次含近距追击的普通攻击，不持续抢原生动作。
	local attackClock=bot:GetLastAttackTime()
	local held,issued = Actions.Attack(bot,state.target,false,'youmu_q_follow')
	if held then
		state.handedOff=true
		state.attackClock=attackClock
		local approach=math.max(0,GetUnitToUnitDistance(bot,state.target)-bot:GetAttackRange())
		local contactTime=approach/math.max(1,bot:GetCurrentMovementSpeed())
		-- 给自然转身和近距接触留余量，不按朝向拒绝身后的目标；仍受落地固定截止约束。
		state.firstAttackUntil=math.min(state.followModeUntil,
			DotaTime()+math.min(0.9,math.max(0.2,bot:GetAttackPoint()+0.25+math.min(0.4,contactTime))))
		bot:SetTarget(state.target)
		Trace(bot,'follow_order',{sequence=state.sequence,target_pid=state.targetID,issued=issued,
			actual_target_pid=UnitID(bot:GetAttackTarget()),evidence='action_request_not_hit'},true)
	else Release(bot,state,'follow_action_rejected') end
	return held
end

return Q
