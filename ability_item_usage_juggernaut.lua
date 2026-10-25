local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

require(GetScriptDirectory() ..  "/thd2_item_usage")
local CombatPower = require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Survival = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/combat_commitment')
local Engagement = require(GetScriptDirectory()..'/THDFuncLib/heroes/youmu/youmu_engagement')

----------------------------------------------------------------------------------------------------

cast01Desire = 0
cast02Desire = 0
cast03Desire = 0
cast04Desire = 0

local function YoumuDashRange(ability)
	local range = ability:GetSpecialValueInt('AbilityCastRange')
	if range <= 0 then range = (ability:GetLevel()-1)*100+699 end
	return range
end

local function YoumuEscaping(bot)
	return not bot:HasModifier('modifier_fountain_aura_buff') and
		(IsRetreating(bot,'ability_thdots_youmu01') or
		(J.GetHP(bot)<0.35 and (bot:WasRecentlyDamagedByAnyHero(2) or bot:WasRecentlyDamagedByTower(2))))
end

local function YoumuCombatMode(bot)
	local mode = bot:GetActiveMode()
	return mode == BOT_MODE_ATTACK or mode == BOT_MODE_ROAM or mode == BOT_MODE_TEAM_ROAM
		or mode == BOT_MODE_GANK or mode == BOT_MODE_DEFEND_ALLY or Engagement.HasFocus(bot)
end

local function YoumuCombatTarget(bot,range)
	local function valid(target)
		return target ~= nil and not target:IsNull() and target:IsAlive() and target:GetTeam() ~= bot:GetTeam()
			and IsValidCastTarget(target,true,true,{allowMagicImmune=true}) and not target:IsAttackImmune()
			and GetUnitToUnitDistance(bot,target) <= range
	end
	local target = Engagement.PreferredTarget(bot,range)
	if valid(target) then return target end
	target = bot:GetTarget()
	if valid(target) then return target end
	target = bot:GetAttackTarget()
	if valid(target) then return target end
	return nil
end

-- 保留旧版近弹道/近身攻击目标双通路；时机信息只增强判断，不增血量门槛。
local function YoumuGuardThreat(bot,guard,lead)
	local duration = guard:GetSpecialValueFloat('buff_duration')
	if duration <= 0 then duration = 0.7 end
	local window = math.max(0.05,duration-0.15)+(lead or 0)
	local approaching
	for _,projectile in pairs(bot:GetIncomingTrackingProjectiles() or {}) do
		local source = projectile.caster
		if projectile.is_attack and projectile.location ~= nil and source ~= nil and not source:IsNull()
		and source:IsHero() and source:GetTeam() ~= bot:GetTeam() then
			local distance = GetUnitToLocationDistance(bot,projectile.location)
			-- 已发射弹道不再检查射手的存活、控制、缴械或当前攻击目标。
			if distance < 200 then
				return {reason='youmu_guard_projectile_close',imminent=true,source=source,distance=distance}
			end
			if source:CanBeSeen() then
				local speed = source:GetAttackProjectileSpeed()
				if speed > 0 and distance/speed <= window then
					local eta = distance/speed
					if approaching == nil or eta < approaching.eta then
						approaching = {reason='youmu_guard_projectile_window',imminent=true,
							source=source,distance=distance,eta=eta}
					end
				end
			end
		end
	end
	if approaching ~= nil then return approaching end
	local intent
	for _,enemy in pairs(CachedGetNearbyHeroes(bot,300,true,BOT_MODE_NONE) or {}) do
		if enemy ~= nil and not enemy:IsNull() and enemy:CanBeSeen() and enemy:IsAlive()
		and enemy:GetTeam() ~= bot:GetTeam() and enemy:GetAttackTarget() == bot
		and not enemy:IsStunned() and not enemy:IsDisarmed() then
			local distance,range = GetUnitToUnitDistance(bot,enemy),enemy:GetAttackRange()
			local margin = 32+math.min(96,math.max(0,enemy:GetCurrentMovementSpeed())*0.2)
			if range <= 0 or distance <= range+margin then
				-- 2019参考的1503/1504是攻击动画；读不到动画仍沿用近身目标回退。
				local activity = enemy:GetAnimActivity()
				local attacking = activity == 1503 or activity == 1504
				local imminent = range > 0 and distance <= range+32 and attacking
				local threat = {reason=imminent and 'youmu_guard_close_attack' or 'youmu_guard_attack_intent',
					imminent=imminent,source=enemy,distance=distance}
				if imminent then return threat end
				intent = intent or threat
			end
		end
	end
	return intent
end

-- 观察日志不持有动作锁；按原因/目标限频，发单和状态观察不能混作命中。
local function YoumuLog(bot,kind,event,fields,force)
	if not ControlTraceAll.ENABLED then return end
	local now = DotaTime()
	bot.THD_YoumuCombatLog=bot.THD_YoumuCombatLog or {}
	local key=kind..':'..event..':'..tostring(fields.reason)..':'..tostring(fields.target_pid)
	local previous=bot.THD_YoumuCombatLog[key]
	if not force and previous ~= nil and now>=previous and now-previous<2 then return end
	local budget=bot.THD_YoumuCombatLogBudget
	if budget == nil or budget.second ~= math.floor(now) then budget={second=math.floor(now),count=0} end
	bot.THD_YoumuCombatLogBudget=budget
	if not force and budget.count>=6 then return end
	budget.count=budget.count+1;bot.THD_YoumuCombatLog[key]=now
	local keys,parts={},{}
	for name in pairs(fields) do keys[#keys+1]=name end
	table.sort(keys)
	for _,name in ipairs(keys) do parts[#parts+1]=name..'='..tostring(fields[name]):gsub('%s','_') end
	print(string.format('[BOT][Youmu%s] revision=YOUMU-Q4 time=%.3f pid=%s event=%s %s',
		kind,now,bot:GetPlayerID(),event,table.concat(parts,' ')))
end

local function YoumuUnitID(unit)
	if unit == nil or unit:IsNull() then return 'none' end
	if not unit:CanBeSeen() then return 'unseen' end
	return unit:IsHero() and tostring(unit:GetPlayerID()) or 'nonhero'
end

local function YoumuNoteCast(bot,kind,ability,target,manaBefore)
	bot.THD_YoumuCastObservation=bot.THD_YoumuCastObservation or {}
	bot.THD_YoumuCastObservation[kind]={at=DotaTime(),ability=ability,targetID=YoumuUnitID(target),
		manaBefore=manaBefore,deadline=DotaTime()+ability:GetCastPoint()+0.8}
end

local function YoumuObserveCasts(bot)
	local states=bot.THD_YoumuCastObservation or {}
	for _,spec in ipairs({{'Ex','ability_thdots_youmuEx','modifier_thdots_youmuEx_start'},
		{'R','ability_thdots_youmu04','modifier_thdots_youmu04_states'}}) do
		local kind,name,modifier=spec[1],spec[2],spec[3]
		local ability=bot:GetAbilityByName(name)
		local state=states[kind]
		if ability ~= nil then
			local active=bot:HasModifier(modifier)
			local phase=ability:IsInAbilityPhase()
			if state == nil and (active or phase) then
				state={at=DotaTime(),ability=ability,targetID='unknown',deadline=DotaTime()+ability:GetCastPoint()+0.8}
				states[kind]=state
			end
			if state ~= nil then
				local fields={target_pid=state.targetID,mana=bot:GetMana(),mana_before=state.manaBefore,
					cooldown=ability:GetCooldownTimeRemaining(),phase=phase,modifier=active,
					age=DotaTime()-state.at,hp=bot:GetHealth(),evidence='self_state_observation_not_hit'}
				if phase and not state.phaseSeen then
					state.phaseSeen=true;YoumuLog(bot,kind,'phase_started',fields,true)
				end
				if active and not state.active then
					state.active=true;state.activeAt=DotaTime()
					local index=bot:GetModifierByName(modifier)
					if index>=0 then fields.remaining=bot:GetModifierRemainingDuration(index) end
					YoumuLog(bot,kind,'state_started',fields,true)
				elseif state.active and not active then
					fields.observed_duration=DotaTime()-state.activeAt
					YoumuLog(bot,kind,'state_ended',fields,true);states[kind]=nil
				elseif not bot:IsAlive() then
					fields.reason='self_dead';YoumuLog(bot,kind,'observation_ended',fields,true);states[kind]=nil
				elseif not phase and not active and DotaTime()>state.deadline then
					fields.reason='start_not_observed';fields.phase_seen=state.phaseSeen==true
					fields.cooldown_spent=ability:GetCooldownTimeRemaining()>0
					YoumuLog(bot,kind,'start_unobserved',fields,true);states[kind]=nil
				end
			end
		end
	end
	bot.THD_YoumuCastObservation=states
end

local function YoumuGuardTrace(bot,event,threat,detail)
	local source = threat.source
	YoumuLog(bot,'Ex',event,{reason=threat.reason,source_pid=YoumuUnitID(source),imminent=threat.imminent,
		distance=threat.distance,eta=threat.eta or 'unknown',detail=detail,mana=bot:GetMana(),hp=bot:GetHealth(),
		evidence=event == 'issued' and 'action_call_not_effect' or 'decision_only'},event=='issued')
end

local function IssueYoumuGuard(bot,guard,threat)
	local manaBefore=bot:GetMana()
	bot:Action_UseAbility(guard)
	bot.THD_YoumuGuardIssuedAt=DotaTime()
	YoumuNoteCast(bot,'Ex',guard,threat.source,manaBefore)
	if ControlTraceAll.ENABLED then
		pcall(ControlTraceAll.FinalSite,bot,guard,'ability_item_usage_juggernaut.lua:IssueYoumuGuard',
			'Action_UseAbility',nil,'ability_item_usage_juggernaut.lua:AbilityUsageThink:castexDesire',threat.reason)
		pcall(YoumuGuardTrace,bot,'issued',threat,'guard')
	end
	Survival.Issued(bot,guard,nil,threat.reason)
end

local function YoumuTeethNeedsGuard(bot)
	local guard = bot:GetAbilityByName('ability_thdots_youmuEx')
	-- 只等待已观察到的近迫普攻，不为未知的七秒风险长期扣住乳牙。
	return guard ~= nil and guard:IsFullyCastable() and not bot:IsSilenced()
		and not bot:HasModifier('modifier_thdots_youmuEx_start') and YoumuGuardThreat(bot,guard,0.25) ~= nil
end

local function YoumuTeethWindow(bot,target)
	local ready,reason=Engagement.OutputReady(bot,target)
	if not ready then return false,reason end
	if YoumuEscaping(bot) or J.IsSeriouslyRetreating(bot) then return false,'escape_needed' end
	if YoumuTeethNeedsGuard(bot) then return false,'guard_needed' end
	local focused=0
	for _,enemy in pairs(CachedGetNearbyHeroes(bot,700,true,BOT_MODE_NONE) or {}) do
		if enemy ~= nil and not enemy:IsNull() and enemy:CanBeSeen() and enemy:IsAlive()
		and enemy:GetAttackTarget()==bot and not enemy:IsStunned() and not enemy:IsDisarmed()
		and GetUnitToUnitDistance(bot,enemy)<=enemy:GetAttackRange()+150 then focused=focused+1 end
	end
	-- 自沉默期间仍可能需要逃生；只在可见集火且没有局部优势时暂缓。
	if focused>=2 and bot:WasRecentlyDamagedByAnyHero(2) and not J.WeAreStronger(bot,700) then
		return false,'focused_without_advantage'
	end
	return true
end

-- 只保留冷却已好的逃生/招架费用，不因当前蓝量不足而把预算误算成零。
local function YoumuSafetyMana(bot)
	local reserve = 0
	local dash = bot:GetAbilityByName('ability_thdots_youmu01')
	local guard = bot:GetAbilityByName('ability_thdots_youmuEx')
	if dash ~= nil and dash:GetLevel()>0 and dash:IsCooldownReady() then reserve = dash:GetManaCost() end
	if guard ~= nil and guard:GetLevel()>0 and guard:IsCooldownReady() and YoumuGuardThreat(bot,guard,0.25) ~= nil then
		reserve = reserve + guard:GetManaCost()
	end
	return reserve
end

local function YoumuCanUseSpirit(bot,spirit)
	return spirit ~= nil and spirit:IsFullyCastable() and not bot:IsSilenced()
		and not bot:HasModifier('modifier_thdots_youmu03_spawn') and not YoumuEscaping(bot)
		and YoumuCombatMode(bot) and YoumuCombatTarget(bot,400) ~= nil
		and bot:GetMana() >= spirit:GetManaCost()+YoumuSafetyMana(bot)
end

local function TryYoumuShield(bot)
	if bot:IsMuted() then return false end
	local item_shield = IsItemAvailable('item_esdw') or IsItemAvailable('item_trinity')
	if item_shield ~= nil and item_shield:IsFullyCastable() then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, 'ConsiderItemShield') end
		local desire = ConsiderItemShield(item_shield)
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, 'youmu_shield', 'ConsiderItemShield') end
		if desire > 0 then
			bot:Action_UseAbility(item_shield)
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.FinalSite,bot,item_shield,
				'ability_item_usage_juggernaut.lua:TryYoumuShield','Action_UseAbility',nil,'youmu_shield') end
			Survival.Issued(bot,item_shield,nil,'youmu_shield')
			return true
		end
	end
	return false
end

local function TryYoumuHorseKing(bot)
	if bot:IsMuted() then return false end
	local item = IsItemAvailable('item_horse_king')
	if item == nil or not item:IsFullyCastable() then return false end
	local target = YoumuCombatTarget(bot,math.max(bot:GetAttackRange(),650))
	local retreat = IsSeriouslyRetreating(bot)
	local combat = YoumuCombatMode(bot) and target ~= nil
	local manaAfterTick = bot:GetMana()-bot:GetMaxMana()*item:GetSpecialValueFloat('onopen_spend_mana_percent')*0.01
	local hasBudget = manaAfterTick >= YoumuSafetyMana(bot)
	local opened = item:GetToggleState()
	local shouldOpen = hasBudget and (retreat or (bot:GetActiveMode() == BOT_MODE_ATTACK
		and bot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH and target ~= nil
		and bot:GetMana()/bot:GetMaxMana()>0.2))
	local now=DotaTime()
	local memory=bot.THD_YoumuHorseKing or {}
	bot.THD_YoumuHorseKing=memory
	if combat or retreat then memory.missingSince=nil else memory.missingSince=memory.missingSince or now end
	-- 丢目标连续0.6秒才离战关闭；缺蓝立即关闭，普通重新开启也隔开0.6秒。
	local lostContact=memory.missingSince ~= nil and now-memory.missingSince>=0.6
	local reopenReady=retreat or now-(memory.closedAt or -90)>=0.6
	if (opened and (not hasBudget or lostContact)) or (not opened and shouldOpen and reopenReady) then
		bot:Action_UseAbility(item)
		if opened then memory.closedAt=now end
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.FinalSite,bot,item,
			'ability_item_usage_juggernaut.lua:TryYoumuHorseKing','Action_UseAbility',nil,nil,
			opened and 'youmu_horse_king_close' or 'youmu_horse_king_open') end
		Survival.Issued(bot,item,nil,opened and 'youmu_horse_king_close' or 'youmu_horse_king_open')
		YoumuLog(bot,'Item','horse_king',{reason=opened and (not hasBudget and 'mana_budget' or 'contact_lost') or 'combat_open',
			opened_before=opened,mana_after_tick=manaAfterTick,reserve=YoumuSafetyMana(bot),evidence='action_call_not_toggle_confirmation'},true)
		return true
	end
	return false
end

local function IssueYoumuDash(bot,ability,point,reason,target)
	local blocked = Engagement.DashBlock(bot)
	if blocked ~= nil then Engagement.NoteBlocked(bot,ability,blocked);return false end
	bot:Action_UseAbilityOnLocation(ability,point)
	Engagement.NoteIssued(bot,ability,target,point,reason)
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.FinalSite,bot,ability,
		'ability_item_usage_juggernaut.lua:IssueYoumuDash','Action_UseAbilityOnLocation',point,
		'ability_item_usage_juggernaut.lua:AbilityUsageThink:cast01Desire',reason) end
	Survival.Issued(bot,ability,point,reason)
	return true
end

function MyItemUsageThink()

	local npcBot = GetBot()
	if J.CanNotUseAction(npcBot) then return false end

	-- Check if we're already using an ability
	if ( npcBot:IsMuted() or npcBot:IsUsingAbility() ) then return end


	local item_teeth = IsItemAvailable( "item_teeth" )
	local item_speed = IsItemAvailable( "item_mystia_wings" ) or
	IsItemAvailable( "item_brother_sharp" )
	local item_horse_red = IsItemAvailable( "item_horse_red" )

	local ability03 = npcBot:GetAbilityByName( "ability_thdots_youmu03" )
	local teethReady,teethReason=false,nil
	local teethTarget
	if item_teeth ~= nil and item_teeth:IsFullyCastable() and YoumuCombatMode(npcBot) then
		teethTarget=YoumuCombatTarget(npcBot,npcBot:GetAttackRange()+200)
		teethReady,teethReason=YoumuTeethWindow(npcBot,teethTarget)
		if teethReady and not npcBot:HasModifier('modifier_thdots_youmu03_spawn')
		and YoumuCanUseSpirit(npcBot,ability03) then teethReady,teethReason=false,'spirit_preparation' end
		if not teethReady then
			YoumuLog(npcBot,'Item','teeth_wait',{reason=teethReason,target_pid=YoumuUnitID(teethTarget),
				q_last_reason=npcBot.THD_YoumuLastFollow and npcBot.THD_YoumuLastFollow.reason,
				silenced=npcBot:IsSilenced(),evidence='item_gate_only'})
		end
	end

	-- 乳牙会沉默自己；关键技能已由主入口优先处理，仍需有真实近身输出目标。
	if ( teethReady )
	then
		-- 由本英雄的目标/半灵门控决定，追击模式不再被共享乳牙的Attack限定挡住。
		if ControlTraceAll.ENABLED then
			pcall(ControlTraceAll.Branch,'ConsiderItemYoumuTeeth','ability_item_usage_juggernaut.lua:MyItemUsageThink:teeth_ready')
			pcall(ControlTraceAll.Bind,'youmu_teeth','ConsiderItemYoumuTeeth')
		end
		npcBot:Action_UseAbility(item_teeth)
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.FinalSite,npcBot,item_teeth,
			'ability_item_usage_juggernaut.lua:MyItemUsageThink:teeth','Action_UseAbility',nil,'youmu_teeth') end
		Survival.Issued(npcBot,item_teeth,nil,'youmu_teeth')
		YoumuLog(npcBot,'Item','teeth_issued',{reason='contact_window',target_pid=YoumuUnitID(teethTarget),
			spirit=npcBot:HasModifier('modifier_thdots_youmu03_spawn'),hp=npcBot:GetHealth(),
			evidence='action_call_not_buff_confirmation'},true)
		return true
	end

	if ( item_speed~=nil and item_speed:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemSpeed") end; local castItemSpeedDesire = ConsiderItemSpeed( item_speed ); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_juggernaut.lua:MyItemUsageThink:castItemSpeedDesire", "ConsiderItemSpeed") end
		if ( castItemSpeedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_speed ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_speed, "ability_item_usage_juggernaut.lua:MyItemUsageThink:64", "Action_UseAbility", nil, "ability_item_usage_juggernaut.lua:MyItemUsageThink:castItemSpeedDesire", nil) end) end
			return true
		end
	end

	if ( item_horse_red~=nil and item_horse_red:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderItemHorseRed") end; local castItemHorseRedDesire = ConsiderItemHorseRed(item_horse_red); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_juggernaut.lua:MyItemUsageThink:castItemHorseRedDesire", "ConsiderItemHorseRed") end
		if ( castItemHorseRedDesire > 0 )
		then
			npcBot:Action_UseAbility( item_horse_red ); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, item_horse_red, "ability_item_usage_juggernaut.lua:MyItemUsageThink:74", "Action_UseAbility", nil, "ability_item_usage_juggernaut.lua:MyItemUsageThink:castItemHorseRedDesire", nil) end) end
			return true
		end
	end

end

function AbilityUsageThink()
	pcall(YoumuObserveCasts,GetBot())
	Engagement.Update(GetBot())
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
	Survival.Observe(GetBot())

	if not IsBotAwake() then return end
	if J.CanNotUseAction(GetBot()) then
		for _,kind in ipairs({'Ex','R'}) do
			YoumuLog(GetBot(),kind,'entry_blocked',{reason=GetBot():IsStunned() and 'self_stunned' or 'action_protected',
				q_state=GetBot():HasModifier('modifier_thdots_youmu01_think_interval'),
				r_state=GetBot():HasModifier('modifier_thdots_youmu04_states'),evidence='entry_guard_only'})
		end
		return
	end

	local npcBot = GetBot()
	local canUseAbilities = not npcBot:IsSilenced()
	ability01 = npcBot:GetAbilityByName( "ability_thdots_youmu01" )
	ability03 = npcBot:GetAbilityByName( "ability_thdots_youmu03" )
	ability04 = npcBot:GetAbilityByName( "ability_thdots_youmu04" )
	abilityEx = npcBot:GetAbilityByName( "ability_thdots_youmuEx" )
	item_tideng = IsItemAvailable( "item_tsundere" )
	if not canUseAbilities then
		for _,entry in ipairs({{'Ex',abilityEx},{'R',ability04}}) do
			YoumuLog(npcBot,entry[1],'entry_blocked',{reason='self_silenced',mana=npcBot:GetMana(),
				cooldown=entry[2]:GetCooldownTimeRemaining(),teeth=npcBot:HasModifier('modifier_item_teeth_berserk_debuff'),
				evidence='entry_guard_only'})
		end
	end

	local cast01Reason,cast01Target,guardThreat
	cast01Desire,cast04Desire = 0,0
	-- 先处理即时招架、安全逃生与关键大招，例行物品不能抢占这些窗口。
	if canUseAbilities then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYoumuEx") end; castexDesire,guardThreat = ConsiderAbilityYoumuEx(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_juggernaut.lua:AbilityUsageThink:castexDesire", "ConsiderAbilityYoumuEx") end
		if ( castexDesire > 0 and guardThreat.imminent )
		then
			IssueYoumuGuard(npcBot,abilityEx,guardThreat)
			return
		end

		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYoumu01") end; cast01Desire, cast01Location, cast01Reason, cast01Target = ConsiderAbilityYoumu01(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_juggernaut.lua:AbilityUsageThink:cast01Desire", "ConsiderAbilityYoumu01") end
		if ( cast01Desire > 0 and cast01Reason == 'youmu_dash_escape' )
		then
			if IssueYoumuDash(npcBot,ability01,cast01Location,cast01Reason) then
				if guardThreat ~= nil then pcall(YoumuGuardTrace,npcBot,'deferred',guardThreat,'escape_q') end
				return
			end
		end

		local cast04Reason
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYoumu04") end; cast04Desire, cast04Target, cast04Reason = ConsiderAbilityYoumu04(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_juggernaut.lua:AbilityUsageThink:cast04Desire", "ConsiderAbilityYoumu04") end
		if ( cast04Desire > 0 and Engagement.MobilityBlock(npcBot) == nil )
		then
			Engagement.CancelPending(npcBot,'replaced_by_ultimate')
			local manaBefore=npcBot:GetMana()
			npcBot:Action_UseAbilityOnEntity( ability04 , cast04Target); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(npcBot, ability04, "ability_item_usage_juggernaut.lua:AbilityUsageThink:142", "Action_UseAbilityOnEntity", cast04Target, "ability_item_usage_juggernaut.lua:AbilityUsageThink:cast04Desire", nil) end) end
			YoumuNoteCast(npcBot,'R',ability04,cast04Target,manaBefore)
			YoumuLog(npcBot,'R','issued',{reason=cast04Reason,target_pid=YoumuUnitID(cast04Target),
				mana_before=manaBefore,evidence='action_call_not_effect'},true)
			Survival.Issued(npcBot,ability04,cast04Target:GetLocation(),cast04Reason)
			if guardThreat ~= nil then pcall(YoumuGuardTrace,npcBot,'deferred',guardThreat,cast04Reason) end
			return
		end
	end

	-- 待确认Q只等待原有短启动窗口，紧急中立/Ex/逃生/关键R仍已在前方处理。
	if Engagement.WaitingForDash(npcBot) then return end
	-- 只有攻击意图时先让逃生/关键R；普通对拼仍积极招架，不靠低血或致命门槛。
	if canUseAbilities and castexDesire > 0 then
		IssueYoumuGuard(npcBot,abilityEx,guardThreat)
		return
	end
	-- 远距离仍先Q贴身；已在普攻距离内则先完成半灵/物品准备，再考虑伤害Q。
	if cast01Desire > 0 and GetUnitToLocationDistance(npcBot,cast01Location)>npcBot:GetAttackRange() then
		if IssueYoumuDash(npcBot,ability01,cast01Location,cast01Reason,cast01Target) then return end
	end
	if TryYoumuShield(npcBot) then return end
	-- 落地先验接触/路径，再准备半灵与一次首击；例行物品不能占满原2.5秒窗口。
	local followReady=Engagement.PrepareFollow(npcBot)
	local pendingFollow=Engagement.HasPendingFollow(npcBot)
	local firstAttackWait=Engagement.WaitingForFirstAttack(npcBot)
	local handoffWork=pendingFollow or firstAttackWait
	if pendingFollow and not followReady then return end
	if not handoffWork and TryYoumuHorseKing(npcBot) then return end
	if canUseAbilities and not firstAttackWait then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.ClearBranch, "ConsiderAbilityYoumu03") end; cast03Desire = ConsiderAbilityYoumu03(); if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Bind, "ability_item_usage_juggernaut.lua:AbilityUsageThink:cast03Desire", "ConsiderAbilityYoumu03") end
		if cast03Desire > 0 then
			npcBot:Action_UseAbility(ability03)
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.FinalSite,npcBot,ability03,
				'ability_item_usage_juggernaut.lua:AbilityUsageThink:spirit','Action_UseAbility',nil,
				'ability_item_usage_juggernaut.lua:AbilityUsageThink:cast03Desire') end
			Survival.Issued(npcBot,ability03,nil,'youmu_blade')
			return
		end
	end
	if Engagement.TryFollowAttack(npcBot) then return end
	if Engagement.WaitingForFirstAttack(npcBot) or Engagement.HasPendingFollow(npcBot) then return end
	if handoffWork and TryYoumuHorseKing(npcBot) then return end
	if MyItemUsageThink() then return end
	if ConsiderNeutralItems() then return end
	if J.CanNotUseAction(npcBot) then return end
	if cast01Desire > 0 then
		if IssueYoumuDash(npcBot,ability01,cast01Location,cast01Reason,cast01Target) then return end
	end

	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end

----------------------------------------------------------------------------------------------------

function CanCastYoumu01OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false, { allowMagicImmune = true })
end

function CanCastYoumu03OnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, false, { allowMagicImmune = true })
end

function CanCastYoumu04OnTarget( npcTarget )
	local defense = CombatPower.GetDefenseSnapshot(npcTarget)
	return defense ~= nil
		and IsValidCastTarget(npcTarget, false, false)
		and defense.armor < 200.0
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityYoumuEx()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not abilityEx:IsFullyCastable() or npcBot:HasModifier('modifier_thdots_youmuEx_start') )
	then
		YoumuLog(npcBot,'Ex','unavailable',{reason=npcBot:HasModifier('modifier_thdots_youmuEx_start') and 'guard_active'
			or (abilityEx:GetCooldownTimeRemaining()>0 and 'cooldown' or 'mana_or_untrained'),mana=npcBot:GetMana(),
			cost=abilityEx:GetManaCost(),cooldown=abilityEx:GetCooldownTimeRemaining(),evidence='availability_only'})
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumuEx", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumuEx:unavailable") end; return BOT_ACTION_DESIRE_NONE,nil
	end

	local threat = YoumuGuardThreat(npcBot,abilityEx)
	if threat ~= nil then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumuEx", threat.reason) end
		return BOT_ACTION_DESIRE_HIGH,threat
	end

	YoumuLog(npcBot,'Ex','decision',{reason='no_attack_threat',mana=npcBot:GetMana(),
		cooldown=abilityEx:GetCooldownTimeRemaining(),evidence='no_candidate_not_missed_attack'})
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumuEx", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumuEx:none") end; return BOT_ACTION_DESIRE_NONE,nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityYoumu01()

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not ability01:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu01", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumu01:201") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	local blocked = Engagement.DashBlock(npcBot)
	if blocked ~= nil then
		Engagement.NoteBlocked(npcBot,ability01,blocked)
		return BOT_ACTION_DESIRE_NONE,nil
	end

	local nCastRange = YoumuDashRange(ability01)
	-- 先解决逃生，不能因为大招可用却无合法目标而封锁冲刺。
	if YoumuEscaping(npcBot) then
		local point=Survival.EscapePoint(npcBot,nCastRange)
		if point then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu01", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumu01:215") end; return BOT_ACTION_DESIRE_HIGH,point,'youmu_dash_escape' end
		Survival.Note(npcBot,'youmu_escape_no_safe_landing',ability01)
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu01", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumu01:217") end; return BOT_ACTION_DESIRE_NONE,nil
	end

	-- 小团主动先手，大团等友军接战后选高威胁且可处理的目标；逃生仍走上方原入口。
	local target,point,reason = Engagement.Select(npcBot,ability01,nCastRange)
	if target ~= nil then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu01", reason) end
		return BOT_ACTION_DESIRE_HIGH,point,reason,target
	end
	Survival.Note(npcBot,reason,ability01)
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu01", reason) end
	return BOT_ACTION_DESIRE_NONE,nil
end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityYoumu03()

	local npcBot = GetBot()

	-- 半灵只跟随真实交战目标；预留Q/受击时Ex的费用，不另建召唤物控制器。
	if YoumuCanUseSpirit(npcBot,ability03) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu03", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumu03:combat") end
		return BOT_ACTION_DESIRE_MODERATE
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu03", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumu03:286") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderAbilityYoumu04()

	local npcBot = GetBot()
	if not ability04:IsFullyCastable() then
		YoumuLog(npcBot,'R','unavailable',{reason=ability04:GetCooldownTimeRemaining()>0 and 'cooldown' or 'mana_or_untrained',
			mana=npcBot:GetMana(),cost=ability04:GetManaCost(),cooldown=ability04:GetCooldownTimeRemaining(),
			evidence='availability_only'})
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu04", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumu04:unavailable") end
		return BOT_ACTION_DESIRE_NONE,nil
	end
	local blocked = Engagement.MobilityBlock(npcBot)
	if blocked ~= nil then
		Engagement.NoteBlocked(npcBot,ability04,blocked)
		YoumuLog(npcBot,'R','unavailable',{reason=blocked,evidence='mobility_gate_only'})
		return BOT_ACTION_DESIRE_NONE,nil
	end

	local nCastRange = ability04:GetCastRange()
	-- 游戏侧按当前主属性结算五段伤害；不预支友军输出或尚未叠出的减甲。
	local nDamage = ability04:GetAbilityDamage()
		+ npcBot:GetAttributeValue(npcBot:GetPrimaryAttribute())*ability04:GetSpecialValueFloat('ability_multi')
	local enemies = CachedGetNearbyHeroes(npcBot,nCastRange,true,BOT_MODE_NONE)
	local target = npcBot:GetTarget()
	local function rejected(enemy,reason,fields)
		fields=fields or {};fields.reason=reason;fields.target_pid=YoumuUnitID(enemy)
		fields.evidence='candidate_filter_only'
		YoumuLog(npcBot,'R','candidate_rejected',fields)
		return false
	end
	local function legal(enemy)
		local allowed = enemy ~= nil and not enemy:IsNull() and enemy:GetTeam() ~= npcBot:GetTeam()
			and enemy:IsHero() and CanCastYoumu04OnTarget(enemy)
			and not IsPossibleIllusion(enemy) and GetUnitToUnitDistance(npcBot,enemy)<=nCastRange
		if not allowed then
			local fields={}
			if enemy ~= nil and not enemy:IsNull() and enemy:CanBeSeen() then
				local defense=CombatPower.GetDefenseSnapshot(enemy)
				fields.armor=defense and defense.armor;fields.magic_immune=enemy:IsMagicImmune()
				fields.invulnerable=enemy:IsInvulnerable();fields.distance=GetUnitToUnitDistance(npcBot,enemy)
			end
			return rejected(enemy,'target_filter',fields)
		end
		return allowed
	end
	local function lethal(enemy)
		local defense = CombatPower.GetDefenseSnapshot(enemy)
		local incoming = CombatPower.EstimateIncomingDamageFromSnapshot(defense,nDamage,DAMAGE_TYPE_PHYSICAL)
		local allowed = defense ~= nil and incoming ~= nil and incoming >= defense.health
		if not allowed then return rejected(enemy,'not_lethal',{incoming=incoming,health=defense and defense.health,
			base_model=nDamage}) end
		return allowed
	end
	local function interruptible(enemy)
		if not legal(enemy) then return false end
		if not enemy:IsChanneling() then return rejected(enemy,'not_channeling') end
		-- Bot API没有通用引导剩时；传送状态可读到时，必须赶得上0.3前摇+首个0.1秒tick。
		local remaining = GetModifiersTimeLeft(enemy,ModifierNamesTeleporting)
		local allowed = remaining <= 0 or remaining > ability04:GetCastPoint()+0.1
		if not allowed then return rejected(enemy,'channel_ending',{remaining=remaining,
			required=ability04:GetCastPoint()+0.1}) end
		return allowed
	end
	local function safe(enemy,escape)
		local allowed,why=Survival.SafeLanding(npcBot,enemy:GetLocation(),escape)
		if not allowed then return rejected(enemy,'unsafe_landing',{landing_reason=why,escape=escape}) end
		return allowed
	end

	if YoumuEscaping(npcBot) then
		-- 大招结束仍落在敌人附近；只在Q没有安全出口时收掉近身追兵，不盲目低血反跳。
		if J.GetHP(npcBot)>=0.3 then
			YoumuLog(npcBot,'R','decision',{reason='retreat_not_emergency',hp=npcBot:GetHealth(),evidence='existing_policy_only'})
			return BOT_ACTION_DESIRE_NONE,nil
		end
		if ability01:IsFullyCastable() and not IsYugi04NoDisplacementActive(npcBot)
		and Survival.EscapePoint(npcBot,YoumuDashRange(ability01)) ~= nil then
			YoumuLog(npcBot,'R','decision',{reason='escape_q_available',evidence='existing_policy_only'})
			return BOT_ACTION_DESIRE_NONE,nil
		end
		for _,enemy in ipairs(enemies) do
			if legal(enemy) and GetUnitToUnitDistance(npcBot,enemy)<=500
			and (enemy == target or npcBot:WasRecentlyDamagedByHero(enemy,2.0))
			and lethal(enemy) and safe(enemy,true) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu04", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumu04:retreat_finish") end
				return BOT_ACTION_DESIRE_HIGH,enemy,'youmu_ultimate_retreat_finish'
			end
		end
		YoumuLog(npcBot,'R','decision',{reason='no_retreat_finisher',candidates=#enemies,evidence='existing_policy_only'})
		return BOT_ACTION_DESIRE_NONE,nil
	end

	-- 实际引导优先于普通收割：当前目标优先，其次使用附近列表中最近的合法目标。
	if interruptible(target) and safe(target,false) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu04", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumu04:interrupt_target") end
		return BOT_ACTION_DESIRE_HIGH,target,'youmu_ultimate_interrupt'
	end
	for _,enemy in ipairs(enemies) do
		if enemy ~= target and interruptible(enemy) and safe(enemy,false) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu04", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumu04:interrupt_nearest") end
			return BOT_ACTION_DESIRE_HIGH,enemy,'youmu_ultimate_interrupt'
		end
	end
	for _,enemy in ipairs(enemies) do
		if legal(enemy) and lethal(enemy) and safe(enemy,false) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu04", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumu04:finish") end
			return BOT_ACTION_DESIRE_MODERATE,enemy,'youmu_ultimate_finish'
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderAbilityYoumu04", "ability_item_usage_juggernaut.lua:ConsiderAbilityYoumu04:none") end
	YoumuLog(npcBot,'R','decision',{reason='no_candidate',candidates=#enemies,
		current_target=YoumuUnitID(target),base_model=nDamage,evidence='existing_policy_only'})
	return BOT_ACTION_DESIRE_NONE,nil
end

