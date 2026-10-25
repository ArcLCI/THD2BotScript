-- 第二阶段装备对策：只返回目标建议，不抢占英雄连招、不预约或提交动作。
local Counterplay = {}
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Illusion = require(GetScriptDirectory()..'/THDFuncLib/illusion')
local CombatPower = require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/item_counterplay_trace')

local Effects = {
	item_pomojinlingli = {kind='silence', dimension='casting'}, -- 破魔净灵札
	item_tingshiyice = {kind='disarm', dimension='attacking'}, -- 庭师遗册
	item_morenjingjuan = {kind='movement', dimension='movement'}, -- 魔人经卷
}

-- 全部注册英雄的人工机制先验；仅替换数据，不改变排序算法或英雄动作入口。
local Traits = require(GetScriptDirectory()..'/THDFuncLib/hero_counterplay_traits')

local function Read(unit, method, fallback, ...)
	if unit == nil then return fallback end
	local args = {...}
	local ok, value = pcall(function()
		if unit[method] == nil then return nil end
		return unit[method](unit, unpack(args))
	end)
	if ok and value ~= nil then return value end
	return fallback
end

local function Number(value, fallback)
	if type(value) == 'number' and value == value and math.abs(value) < math.huge then return value end
	return fallback
end

local function Visible(unit)
	return Read(unit,'IsNull',true) == false and Read(unit,'CanBeSeen',false)
		and Read(unit,'IsAlive',false)
end

local function Distance(a,b)
	if not Visible(a) or not Visible(b) then return math.huge end
	local ok,value = pcall(GetUnitToUnitDistance,a,b)
	return ok and Number(value,math.huge) or math.huge
end

local function HP(unit)
	return Number(Read(unit,'GetHealth',0),0) / math.max(1,Number(Read(unit,'GetMaxHealth',1),1))
end

local function Remaining(unit,name)
	if not Read(unit,'HasModifier',false,name) then return 0 end
	local index = Read(unit,'GetModifierByName',-1,name)
	if type(index) ~= 'number' or index < 0 then return math.huge end
	local duration = Number(Read(unit,'GetModifierRemainingDuration',nil,index),nil)
	-- 已存在但时长不可读，不解释成效果已结束。
	return duration and duration >= 0 and duration or math.huge
end

function Counterplay.Supports(item)
	return Effects[Read(item,'GetName','')] ~= nil
end

local function Context(bot,enemy,allies,options)
	local ctx = {nearest=math.huge, pressure=0, attackThreat=0, pursuit=0, victim=bot}
	local attackTarget = Read(enemy,'GetAttackTarget',nil)
	local reach = math.max(100,Number(Read(enemy,'GetAttackRange',150),150))
	local friends = {bot}
	for _,ally in ipairs(allies or {}) do if ally ~= bot then friends[#friends+1]=ally end end
	for _,ally in ipairs(friends) do
		if Visible(ally) and Read(ally,'GetTeam',-1) == bot:GetTeam() and Read(ally,'IsHero',false)
		and not Read(ally,'IsIllusion',false) and not Read(ally,'IsInvulnerable',true) then
			local distance = Distance(enemy,ally)
			if distance < ctx.nearest then ctx.nearest,ctx.victim=distance,ally end
			local hurt = Read(ally,'WasRecentlyDamagedByHero',false,enemy,1.5)
			local attacking = attackTarget == ally and distance <= reach+150 and not Read(ally,'IsAttackImmune',true)
			if attackTarget==ally and distance<=1100 then ctx.pursuit=1 end
			if distance <= 1200 and hurt then ctx.pressure=math.max(ctx.pressure,1+(1-HP(ally))) end
			if attacking then
				local threat=1+(1-HP(ally))
				if threat > ctx.attackThreat then ctx.attackThreat,ctx.attackVictim=threat,ally end
			end
			if Read(ally,'GetAttackTarget',nil) == enemy and distance <= Read(ally,'GetAttackRange',150)+150 then
				ctx.allyAttacking=true
			end
		end
	end
	ctx.reach=reach
	ctx.preferred=enemy == options.preferredTarget
	if options.isPursuer and options.isPursuer(enemy) then ctx.pursuit=1 end
	ctx.engaged=ctx.pressure>0 or ctx.attackThreat>0 or ctx.pursuit>0 or ctx.allyAttacking
		or (options.offensive and ctx.nearest<=1100)
	ctx.teleporting=Read(enemy,'HasModifier',false,'modifier_teleporting')
		or Read(enemy,'HasModifier',false,'modifier_teleporting_root_logic')
	-- 沉默不能用来打断物品传送；不读取敌方技能冷却或假设隐藏信息可用。
	local active=Read(enemy,'GetCurrentActiveAbility',nil)
	local itemCast=Read(active,'IsItem',nil)
	ctx.channel=Read(enemy,'IsChanneling',false) and not ctx.teleporting and itemCast==false
	ctx.casting=Read(enemy,'IsCastingAbility',false) and not ctx.teleporting and itemCast==false
	ctx.traits=Traits[Read(enemy,'GetUnitName','')] or {}
	return ctx
end

local function Score(bot,item,enemy,effect,allies,options)
	local ctx=Context(bot,enemy,allies,options)
	local interrupt=effect.kind=='silence' and ctx.channel
	if options.interruptOnly and not interrupt then return nil,'interrupt_only' end
	if not ctx.engaged and not (interrupt and ctx.nearest<=1100) then return nil,'not_engaged' end
	if options.retreatOnly and ctx.pressure==0 and ctx.attackThreat==0 and ctx.pursuit==0 then return nil,'not_pursuer' end
	local margin=math.max(0,Number(Read(item,'GetCastPoint',0),0))+0.15
	if effect.kind=='movement' and Remaining(enemy,'modifier_item_morenjingjuan_antiblink')>margin then return nil,'movement_covered' end
	-- 各维度分别接控：定身不会挡缴械，缴械不会挡沉默；未知时长仍交给既有服务。
	local advice=Control.Evaluate(enemy,{dimension=effect.dimension,
		impactDelay=margin-0.15,margin=0.15,ability=item,
		purpose=interrupt and 'interrupt' or nil})
	if advice.decision~='ALLOW' then return nil,'control_'..advice.decision..'_'..advice.reason end
	local score,reason=0,nil
	-- 记录实际参与本次评分的贡献；不改变下面原有计算式、门槛或加分顺序。
	local detail={base=25,spell_prior=ctx.traits.spell or 0.25,mobility_prior=ctx.traits.mobility or 0,
		pressure_level=ctx.pressure,witness=ctx.attackVictim or ctx.victim}
	if effect.kind=='silence' then
		if ctx.teleporting then return nil,'teleport_not_spell' end
		local mana=Number(Read(enemy,'GetMana',0),0)/math.max(1,Number(Read(enemy,'GetMaxMana',1),1))
		local spell=ctx.traits.spell or 0.25
		score=25+55*spell*math.min(1,math.max(0.2,mana/0.3))+20*ctx.pressure
		if ctx.preferred then score=score+15 end -- 保留先挂沉默再输出的伤害记录价值。
		if ctx.casting then score=score+80 end
		if interrupt then score=score+180 end
		detail.prior=55*spell*math.min(1,math.max(0.2,mana/0.3))
		detail.pressure=20*ctx.pressure
		detail.preferred=ctx.preferred and 15 or 0
		detail.casting=ctx.casting and 80 or 0
		detail.interrupt=interrupt and 180 or 0
		reason=interrupt and 'interrupt_spell' or ctx.casting and 'deny_cast'
			or spell>=0.8 and 'silence_spell_threat' or 'silence_combat_target'
	elseif effect.kind=='disarm' then
		-- 普攻必须能够兑现；远离攻击距离的核心不会仅凭身份浪费缴械。
		if ctx.nearest>ctx.reach+180 or ctx.channel then return nil,'attack_not_executable' end
		local victim=ctx.attackVictim or ctx.victim
		if Read(victim,'IsAttackImmune',true) then return nil,'victim_attack_immune' end
		local damage=CombatPower.EstimateAttackDamage(enemy,victim,2,1,nil)
		if damage==nil then return nil,'unknown_attack_snapshot' end
		local fraction=damage/math.max(1,Number(Read(victim,'GetHealth',1),1))
		score=25+math.min(90,fraction*180)+45*ctx.attackThreat+10*ctx.pressure
		if ctx.preferred then score=score+10 end
		detail.attack=math.min(90,fraction*180)+45*ctx.attackThreat
		detail.pressure=10*ctx.pressure
		detail.preferred=ctx.preferred and 10 or 0
		reason=ctx.attackThreat>0 and 'disarm_ally_attacker' or 'disarm_attack_threat'
	else
		local mobility=ctx.traits.mobility or 0
		local melee=ctx.reach<=325 and ctx.nearest<=500
		score=25+50*mobility+20*ctx.pressure+20*ctx.pursuit
		if melee then score=score+35+25*ctx.attackThreat end
		if ctx.preferred then score=score+25 end
		if options.retreat and (ctx.pressure>0 or ctx.attackThreat>0 or ctx.pursuit>0) then score=score+35 end
		-- 最大蓝量差带来的攻速只作附加收益，不能排斥需要保护队友的目标。
		local manaAdvantage=ctx.preferred and Read(bot,'GetMaxMana',0)>Read(enemy,'GetMaxMana',0)
		if manaAdvantage then score=score+10 end
		detail.prior=50*mobility
		detail.pressure=20*ctx.pressure
		detail.pursuit=20*ctx.pursuit
		detail.melee=melee and (35+25*ctx.attackThreat) or 0
		detail.preferred=ctx.preferred and 25 or 0
		detail.retreat=options.retreat and (ctx.pressure>0 or ctx.attackThreat>0 or ctx.pursuit>0) and 35 or 0
		detail.mana_advantage=manaAdvantage and 10 or 0
		reason=melee and ctx.attackThreat>0 and 'pin_melee_diver'
			or mobility>0 and 'pin_mobile_threat' or options.retreat and 'pin_pursuer' or 'pin_combat_target'
	end
	if score<40 then return nil,'below_score_threshold' end
	return score,reason,detail
end

function Counterplay.Select(bot,item,enemies,allies,options)
	options=options or {}
	local effect=Effects[Read(item,'GetName','')]
	if effect==nil or not Visible(bot) then return BOT_ACTION_DESIRE_NONE,nil,'unavailable' end
	if not Read(item,'IsFullyCastable',false) then
		pcall(Trace.Skip,bot,item,'item_not_castable')
		return BOT_ACTION_DESIRE_NONE,nil,'unavailable'
	end
	local range=Number(Read(item,'GetCastRange',0),0)
	if options.castRange then range=math.min(range,options.castRange) end
	local best,bestScore,bestReason,bestDistance=nil,-math.huge,nil,math.huge
	local bestInfo,runnerInfo=nil,nil
	local rejected={}
	local function Reject(reason) rejected[reason]=(rejected[reason] or 0)+1 end
	for _,enemy in ipairs(enemies or {}) do
		-- 顺序与原短路合法性判断一致，只把未通过原因旁路记录。
		local blocked=nil
		if not Illusion.IsEnemyHeroCandidate(bot,enemy) then blocked='invalid_or_unseen_candidate'
		elseif Read(enemy,'IsInvulnerable',true) then blocked='invulnerable'
		elseif Read(enemy,'IsMagicImmune',true) then blocked='magic_immune'
		elseif Read(enemy,'HasModifier',false,'modifier_item_sphere_target') then blocked='spell_block'
		elseif options.lockedTarget~=nil and enemy~=options.lockedTarget then blocked='locked_target'
		elseif options.targetFilter~=nil and not options.targetFilter(enemy) then blocked='caller_filter' end
		if blocked then Reject(blocked) else
			local distance=Distance(bot,enemy)
			if distance<=range then
				local score,reason,detail=Score(bot,item,enemy,effect,allies,options)
				local candidate=score and {target=enemy,score=score,reason=reason,detail=detail,distance=distance} or nil
				if score and (score>bestScore or score==bestScore and distance<bestDistance) then
					runnerInfo,bestInfo=bestInfo,candidate
					best,bestScore,bestReason,bestDistance=enemy,score,reason,distance
				elseif score then
					if runnerInfo==nil or score>runnerInfo.score or score==runnerInfo.score and distance<runnerInfo.distance then runnerInfo=candidate end
				else Reject(reason or 'no_value')
				end
			else Reject('out_of_range') end
		end
	end
	pcall(Trace.Decision,bot,item,options.preferredTarget,bestInfo,runnerInfo,rejected,range)
	if best==nil then return BOT_ACTION_DESIRE_NONE,nil,'no_counterplay_target' end
	return BOT_ACTION_DESIRE_HIGH,best,bestReason,bestScore
end

return Counterplay
