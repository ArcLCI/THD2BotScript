local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
-- 大妖精物理爆发：候选只描述意图，统一提交单个动作，不持有移动/模式所有权。
local J = require(GetScriptDirectory() .. '/THDFuncLib/thd_func')
local Actions = require(GetScriptDirectory() .. '/THDFuncLib/action_intent')
local Control = require(GetScriptDirectory() .. '/THDFuncLib/control_advice')
local Trace = require(GetScriptDirectory() .. '/THDFuncLib/control_trace')
local Profile = require(GetScriptDirectory() .. '/THDFuncLib/bot_profile')
local CombatPower = require(GetScriptDirectory() .. '/THDFuncLib/combat_power')
local D = { DEBUG = false }
local Names = {q='ability_thdots_daiyousei01', w='ability_thdots_daiyousei05',
	e='ability_thdots_daiyousei03', r='ability_thdots_daiyousei04'}
local GUARD = 'modifier_ability_thdots_daiyousei03'
local HIDDEN = 'modifier_ability_thdots_daiyousei04_invis'
local RHYTHM = 'modifier_ability_thdots_daiyouseiEx_passive'
local cachedContext

local function Valid(unit)
	return unit ~= nil and not unit:IsNull() and unit:CanBeSeen() and unit:IsAlive()
end

local function Enemy(bot, unit)
	return Valid(unit) and unit:GetTeam() ~= bot:GetTeam() and not unit:IsInvulnerable()
end

local function Hero(bot, unit)
	return Enemy(bot, unit) and unit:IsHero() and not IsPossibleIllusion(unit)
end

local function Ready(ability)
	return ability ~= nil and not ability:IsNull() and (ability:IsItem() or ability:GetLevel() > 0)
		and ability:IsActivated() and not ability:IsHidden() and ability:IsFullyCastable()
end

local function Cost(ability)
	return ability ~= nil and ability:GetLevel() > 0 and ability:GetManaCost() or 0
end

local function OffCooldown(ability)
	return ability~=nil and not ability:IsNull() and ability:GetLevel()>0
		and ability:IsActivated() and ability:IsCooldownReady()
end

local function Special(ability, key)
	return ability:GetSpecialValueFloat(key)
end

local function Distance(a, b)
	local x,y = a.x-b.x,a.y-b.y
	return math.sqrt(x*x+y*y)
end

local function State(bot)
	bot.THD_Daiyousei = bot.THD_Daiyousei or {retryAt=-90}
	return bot.THD_Daiyousei
end

local function ObserveItems(bot, state)
	state.backpackUntil=state.backpackUntil or {}
	state.itemRetryAt=state.itemRetryAt or {}
	local now=DotaTime()
	for item,untilAt in pairs(state.backpackUntil) do if now>=untilAt then state.backpackUntil[item]=nil end end
	for item,untilAt in pairs(state.itemRetryAt) do if now>=untilAt then state.itemRetryAt[item]=nil end end
	-- 与通用物品入口相同的背包冷却保护，但按具体句柄记录，不能跨同名物品误共享。
	for slot=6,8 do
		local item=bot:GetItemInSlot(slot)
		if item then state.backpackUntil[item]=now+6.05 end
	end
end

local function ActiveItem(bot, name)
	local state=State(bot)
	for slot=0,5 do
		local item=bot:GetItemInSlot(slot)
		if item and item:GetName()==name and Ready(item)
			and DotaTime()>=(state.backpackUntil and state.backpackUntil[item] or -90)
			and DotaTime()>=(state.itemRetryAt and state.itemRetryAt[item] or -90) then return item end
	end
end

local function Log(bot, event, reason)
	if D.DEBUG then
		print(string.format('[BOT][Daiyousei] time=%.2f player=%d event=%s reason=%s',
			DotaTime(),bot:GetPlayerID(),event,reason or 'none'))
	end
end

local function Charged(bot)
	local index=bot:GetModifierByName(RHYTHM)
	return index~=nil and index>=0 and bot:GetModifierStackCount(index)>0
end

local function WeaveTarget(bot, target)
	-- 普通物理攻击不因魔免失效；仅使用可见目标和公共幻象识别。
	return Hero(bot,target) and not target:IsAttackImmune() and not bot:IsDisarmed()
		and not target:HasModifier('modifier_fountain_glyph')
end

local function GuardSpeed(bot)
	-- 2019文档未规定攻速单位换算，沿用thd_func/mokou_threat的前摇/攻速模型。
	local speed=bot:GetAttackSpeed()
	if speed>10 then speed=speed/100 end
	-- 不用高攻速把原生GetAttackPoint再缩短一遍；宁可多保护一小段后摇。
	return math.max(0.1,math.min(1,speed))
end

local function Windup(bot)
	return math.max(0.05,bot:GetAttackPoint()/GuardSpeed(bot))
end

local function ReleaseAttack(bot, reason)
	local state=State(bot)
	if not state.attack then return end
	Log(bot,'attack_release',reason)
	state.attack=nil
	-- 未完成时给正常技能一次决策机会，不反复用同一充能续租。
	state.weaveRetryAt=DotaTime()+(reason=='windup_elapsed' and 0.08
		or math.max(0.35,math.min(1.25,bot:GetSecondsPerAttack())))
end

local function UpdateAttack(bot, state)
	local attack=state.attack
	if not attack then return end
	local now=DotaTime()
	if not WeaveTarget(bot,attack.target) or bot:IsStunned() or bot:IsHexed()
		or GetUnitToUnitDistance(bot,attack.target)>bot:GetAttackRange()+80 then
		ReleaseAttack(bot,'target_or_self_invalid');return
	end
	if now>=attack.untilAt then ReleaseAttack(bot,'timeout');return end
	local ownsOrder=bot:GetCurrentActionType()==BOT_ACTION_TYPE_ATTACK and bot:GetAttackTarget()==attack.target
	local activity,cycle=bot:GetAnimActivity(),bot:GetAnimCycle()
	-- R弹道、额外攻击和队友充能都不能证明这次普通攻击已经出手。
	-- 仅累计连续观察到的自身攻击动画；换轮、换动画或采样断层都重新保护当前前摇。
	if ownsOrder and (activity==ACTIVITY_ATTACK or activity==ACTIVITY_ATTACK2) then
		local sample=attack.animation
		local speed=GuardSpeed(bot)
		if sample and activity==sample.activity and cycle+0.01>=sample.cycle and now-sample.at<=0.15 then
			-- 动画停住时不累计墙钟时间；重复采样宁可低估进度，不能提前切掉前摇。
			if cycle>sample.cycle then attack.progress=(attack.progress or 0)+(now-sample.at)*math.min(speed,sample.speed) end
		else attack.progress=0 end
		attack.animation={activity=activity,cycle=cycle,at=now,speed=speed}
		local point=math.max(attack.point,bot:GetAttackPoint(),0.05)
		if attack.progress>=point+0.05 then ReleaseAttack(bot,'windup_elapsed');return end
	else
		attack.animation=nil;attack.progress=0
	end
	-- 外部救援/模式已替换动作时只释放自己的记录，绝不清理别人的队列。
	if not ownsOrder and now>attack.startedAt+0.15 then ReleaseAttack(bot,'order_replaced') end
end

function D.Update(bot)
	if bot == nil then return end
	local state = State(bot)
	if not bot:IsAlive() then bot.THD_Daiyousei=nil; return end
	ObserveItems(bot,state)
	UpdateAttack(bot,state)
	local pending = state.pending
	if pending ~= nil then
		local ability = pending.ability
		local phase = not ability:IsNull() and (ability:IsInAbilityPhase() or ability:IsChanneling())
		-- 所有四个主动技能都有冷却；旧守护/隐身残留不能冒充本次施法成功。
		local confirmed = not ability:IsNull() and ability:GetCooldownTimeRemaining() > pending.cooldown
		-- 施放完成与效果符合计划分开：已跳出但落点偏移不能继续锁住下一件保命装备。
		local effectMatches=(not pending.location or Distance(bot:GetLocation(),pending.location)<=150)
			and (not pending.buff or bot:HasModifier(pending.buff))
		if not phase and (confirmed or DotaTime() >= pending.untilAt) then
			Log(bot,confirmed and (effectMatches and 'cast_confirmed' or 'cast_effect_mismatch') or 'cast_unconfirmed',pending.reason)
			state.pending=nil
			if bot.THD_ActionProtection and bot.THD_ActionProtection.ability==ability then
				bot.THD_ActionProtection=nil
			end
			-- Q自带攻击由游戏侧处理；这里只记录另一发普通攻击请求，友军/树木不建请求。
			if confirmed and pending.enemyQTarget then
				state.postQ={target=pending.enemyQTarget,untilAt=DotaTime()+0.7}
			end
			if not confirmed or not effectMatches then
				state.burst=nil;state.postQ=nil;state.retryAt=DotaTime()+0.3
				if not confirmed and not ability:IsNull() and ability:IsItem() then state.itemRetryAt[ability]=DotaTime()+0.75 end
			end
		end
	end
	if state.postQ and (DotaTime()>state.postQ.untilAt or not WeaveTarget(bot,state.postQ.target)) then state.postQ=nil end
	local burst=state.burst
	if burst and (DotaTime()>burst.untilAt or not Hero(bot,burst.target) or J.IsRetreating(bot)) then
		Log(bot,'burst_release','expired_target_or_retreat');state.burst=nil
	end
end

function D.IsProtected(bot)
	if bot==nil or not bot:IsAlive() then return true end
	if bot.THD_Daiyousei and bot.THD_Daiyousei.pending then return true end
	return J.CanNotUseAction(bot)
end

local function Context(bot)
	local state=State(bot)
	if cachedContext and cachedContext.bot==bot and cachedContext.state==state
		and cachedContext.now==DotaTime() then return cachedContext end
	local c={bot=bot, state=state, now=DotaTime(), abilities={},
		enemies=CachedGetNearbyHeroes(bot,1599,true,BOT_MODE_NONE),
		allies=CachedGetNearbyHeroes(bot,1599,false,BOT_MODE_NONE),
		towers=bot:GetNearbyTowers(1599,true)}
	for key,name in pairs(Names) do c.abilities[key]=bot:GetAbilityByName(name) end
	c.retreat=J.IsRetreating(bot)
	c.critical=J.IsSeriouslyRetreating(bot)
	c.retreat=c.retreat or c.critical or (bot:GetHealth()/bot:GetMaxHealth()<0.4
		and (bot:WasRecentlyDamagedByAnyHero(1.5) or IsUnderAttack(bot,true)))
	if c.retreat then state.burst=nil end
	c.profile=Profile.GetProfileOrDefault(bot,Profile.DAMAGE)
	-- 只读取自机被动层数，不猜测敌方不可见状态，也不把充能叠算进斩杀。
	c.charged=Charged(bot)
	cachedContext=c
	return c
end

local function Intent(ability, kind, target, reason)
	return {ability=ability,kind=kind,target=target,reason=reason}
end

local function TowerAt(c, location)
	for _,tower in pairs(c.towers) do
		if Valid(tower) and GetUnitToLocationDistance(tower,location)<=tower:GetAttackRange()+100 then return true end
	end
	return false
end

local function Threat(c, location)
	local enemies,allies,nearest=0,1,3000
	for _,enemy in pairs(c.enemies) do
		-- 幻象同样可能造成落点威胁；这里只按可见单位估计，不调用敌方IsIllusion。
		if Enemy(c.bot,enemy) then
			local distance=GetUnitToLocationDistance(enemy,location)
			nearest=math.min(nearest,distance)
			if distance<=800 then enemies=enemies+1 end
		end
	end
	for _,ally in pairs(c.allies) do
		if ally~=c.bot and Valid(ally) and not IsPossibleIllusion(ally)
			and not ally:IsInvulnerable() and GetUnitToLocationDistance(ally,location)<=800 then allies=allies+1 end
	end
	return enemies,allies,nearest
end

local function SafeLanding(c, location, kill)
	if not IsLocationVisible(location) or TowerAt(c,location) then return false end
	local enemies,allies=Threat(c,location)
	if enemies<=allies then return true end
	-- 收割仅放宽一个可见敌人的数量差，且仍有大招和健康血线支撑撤离。
	return kill and enemies<=allies+1 and Ready(c.abilities.r)
		and c.bot:GetHealth()/c.bot:GetMaxHealth()>=0.5
end

local function CanQ(c)
	return Ready(c.abilities.q) and not c.bot:IsRooted() and not IsYugi04NoDisplacementActive(c.bot)
end

local function SpellTarget(c, target)
	return Hero(c.bot,target) and not target:IsMagicImmune()
end

local function AttackTarget(c, target)
	return SpellTarget(c,target) and not c.bot:IsDisarmed() and not target:IsAttackImmune()
end

local function InRadius(c, target, ability, delay)
	return Enemy(c.bot,target) and GetUnitToUnitDistance(c.bot,target)<=Special(ability,'radius')
		and Distance(c.bot:GetLocation(),target:GetExtrapolatedLocation(delay))<=Special(ability,'radius')-25
end

local function WDamage(c, target)
	local key=target:IsHero() and 'attack_crtl_ih' or 'attack_crtl'
	return c.bot:GetAttackDamage()*Special(c.abilities.w,key)/100
end

local function Kill(c, target, damage, delay)
	-- 不把随机暴击、未知法球、被动充能顺序计入确定斩杀；补一点回血/时序余量。
	local incoming=CombatPower.EstimateIncomingDamage(target,damage,DAMAGE_TYPE_PHYSICAL)
	return type(incoming)=='number' and incoming>=target:GetHealth()+math.max(0,target:GetHealthRegen())*delay+20
end

local function GlobalGuard(c)
	local talent=c.bot:GetAbilityByName('special_bonus_unique_daiyousei_1')
	return talent~=nil and talent:GetLevel()>0
end

local function GuardCandidate(c, emergencyOnly)
	local e=c.abilities.e
	if not Ready(e) then return nil end
	local global=GlobalGuard(c)
	-- 不依赖附近英雄列表是否包含自机；同轮全图友军最多读取一次。
	if not c.guardAllies then
		c.guardAllies={c.bot}
		for _,ally in pairs(global and UnitScan.Units(UNIT_LIST_ALLIED_HEROES) or c.allies) do
			if ally~=c.bot then table.insert(c.guardAllies,ally) end
		end
	end
	local allies=c.guardAllies
	local best,score=nil,-1
	for _,ally in pairs(allies) do
		if Valid(ally) and ally:GetTeam()==c.bot:GetTeam() and not IsPossibleIllusion(ally)
			and not ally:IsInvulnerable() and not ally:IsMagicImmune()
			and (global or GetUnitToUnitDistance(c.bot,ally)<=e:GetCastRange()) then
			local hp=ally:GetHealth()/ally:GetMaxHealth()
			local attacked=ally:WasRecentlyDamagedByAnyHero(1.5) or IsUnderAttack(ally,true)
			local debuff=global and GetModifiersTimeLeft(ally,ModifierNamesHighDebuff)>0.5
			local urgent=debuff or (attacked and hp<0.4)
			local protected=GetModifierTimeLeft(ally,GUARD)>1.0
			if (urgent or (not emergencyOnly and attacked)) and (debuff or not protected) then
				local value=(debuff and 200 or 0)+(urgent and 100 or 0)+(1-hp)*50+(ally==c.bot and 10 or 0)
				if value>score then best,score=ally,value end
			end
		end
	end
	if best then return Intent(e,'entity',best,'guard_rescue') end
end

local function Escape(c)
	if not CanQ(c) then return nil end
	local bot,q=c.bot,c.abilities.q
	local currentEnemies,_,currentNear=Threat(c,bot:GetLocation())
	local currentTower=TowerAt(c,bot:GetLocation())
	local home=GetShopLocation(bot:GetTeam(),SHOP_HOME)
	local best,bestScore=nil,-math.huge
	local function Offer(kind, target, location, allyHero)
		local travel=Distance(bot:GetLocation(),location)
		if travel<180 or travel>q:GetCastRange() or not IsLocationVisible(location) or TowerAt(c,location) then return end
		local enemies,_,nearest=Threat(c,location)
		local progress=Distance(bot:GetLocation(),home)-Distance(location,home)
		if enemies>currentEnemies or (not currentTower and currentEnemies>0 and nearest<currentNear+150)
			or (currentEnemies==0 and not currentTower and progress<180) then return end
		local score=(currentEnemies-enemies)*1000+math.min(nearest-currentNear,700)
			+math.max(-200,math.min(200,progress))*0.25+(allyHero and 2000 or 0)
		if score>bestScore then best,bestScore=Intent(q,kind,target,'escape'),score end
	end
	for _,ally in pairs(c.allies) do
		if ally~=bot and Valid(ally) and not ally:IsInvulnerable() and not ally:IsMagicImmune()
			and not IsPossibleIllusion(ally) then Offer('entity',ally,ally:GetLocation(),true) end
	end
	for _,unit in pairs(bot:GetNearbyCreeps(math.min(1599,q:GetCastRange()),false)) do
		if Valid(unit) and unit:GetTeam()==bot:GetTeam() and not unit:IsInvulnerable() and not unit:IsMagicImmune() then
			Offer('entity',unit,unit:GetLocation(),false)
		end
	end
	for _,tree in pairs(bot:GetNearbyTrees(math.min(1599,q:GetCastRange()))) do
		Offer('tree',tree,GetTreeLocation(tree),false)
	end
	return best
end

local function JumpItem(c)
	if c.bot:IsMuted() or c.bot:IsRooted() or IsYugi04NoDisplacementActive(c.bot) then return nil end
	for _,name in ipairs({'item_nb9ball','item_wanmeitiaoyuezhuangzhi'}) do
		local item=ActiveItem(c.bot,name)
		if Ready(item) then
			-- 两件装备服务端GetCastRange分别可为99999/0；只用实际位移Special，保守不加施法距离加成。
			local range=Special(item,name=='item_nb9ball' and 'AbilityCastRange' or 'distance')
			if range>0 and range<=1200 then return item,range end
		end
	end
end

local function JumpContext(c)
	if c.jumpContext then return c.jumpContext end
	local jc={}
	for key,value in pairs(c) do jc[key]=value end
	jc.enemies={};jc.allies={};jc.towers={}
	-- 999码落点加威胁半径超过GetNearby的1600上限，改用可见公开列表手动筛选。
	for _,enemy in pairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
		if Enemy(c.bot,enemy) and GetUnitToUnitDistance(c.bot,enemy)<=2100 then table.insert(jc.enemies,enemy) end
	end
	for _,ally in pairs(UnitScan.Units(UNIT_LIST_ALLIED_HEROES)) do
		if Valid(ally) and GetUnitToUnitDistance(c.bot,ally)<=2100 then table.insert(jc.allies,ally) end
	end
	for _,tower in pairs(UnitScan.Units(UNIT_LIST_ENEMY_BUILDINGS)) do
		if Valid(tower) and tower:IsTower() and GetUnitToUnitDistance(c.bot,tower)<=2100 then table.insert(jc.towers,tower) end
	end
	c.jumpContext=jc
	return jc
end

local function JumpEscape(c)
	local item,range=JumpItem(c)
	if not item then return nil end
	local jc=JumpContext(c)
	local origin=c.bot:GetLocation()
	local home=GetShopLocation(c.bot:GetTeam(),SHOP_HOME)
	local enemies,_,near=Threat(jc,origin)
	local best,bestScore=nil,-math.huge
	for step=0,11 do
		local angle=step*math.pi/6
		for _,scale in ipairs({0.55,0.95}) do
			local point=origin+Vector(math.cos(angle)*range*scale,math.sin(angle)*range*scale,0)
			if IsLocationVisible(point) and IsLocationPassable(point) and not TowerAt(jc,point) then
				local after,_,gap=Threat(jc,point)
				local homeGain=Distance(origin,home)-Distance(point,home)
				if after<=enemies and ((enemies>0 and gap>=near+180) or (enemies==0 and homeGain>=200)) then
					local score=(enemies-after)*1000+math.min(800,gap-near)+homeGain*0.15
					if score>bestScore then best,bestScore=point,score end
				end
			end
		end
	end
	if best then
		local intent=Intent(item,'location',best,'jump_escape');intent.mobility=true;return intent
	end
end

local function Shield(c, emergencyOnly)
	if c.bot:IsMuted() or c.bot:HasModifier('modifier_item_trinity_active_shield') then return nil end
	local item=ActiveItem(c.bot,'item_trinity')
	if not Ready(item) then return nil end
	local attacked=c.bot:WasRecentlyDamagedByAnyHero(1.5) or IsUnderAttack(c.bot,true)
	local emergency=(attacked and c.bot:GetHealth()/c.bot:GetMaxHealth()<0.55) or c.critical
	if emergency or (not emergencyOnly and attacked) then
		local intent=Intent(item,'none',nil,emergency and 'trinity_emergency' or 'trinity_combat')
		intent.confirm=true;intent.buff='modifier_item_trinity_active_shield';intent.preserveAttack=true;return intent
	end
end

local function Emergency(c)
	local bot=c.bot
	-- 成品每次跳跃都会躲弹道；过渡完美跳在范围内落地并不调用ProjectileDodge，不能套用此分支。
	local jump=JumpItem(c)
	if jump and jump:GetName()=='item_nb9ball' and bot:GetHealth()/bot:GetMaxHealth()<0.6 then
		for _,projectile in pairs(bot:GetIncomingTrackingProjectiles()) do
			if projectile.is_dodgeable==true and not projectile.is_attack and projectile.location
				and Enemy(bot,projectile.caster) and Distance(bot:GetLocation(),projectile.location)<300 then
				local dodge=JumpEscape(c)
				if dodge then dodge.reason='jump_dodge';return dodge end
			end
		end
	end
	local shield=Shield(c,true)
	if shield then return shield end
	local endangered=bot:WasRecentlyDamagedByAnyHero(1.5) or IsUnderAttack(bot,true)
	if c.retreat or (endangered and bot:GetHealth()/bot:GetMaxHealth()<0.4) then
		c.state.burst=nil
		local escape=not bot:IsSilenced() and Escape(c) or nil
		if escape then return escape end
		escape=JumpEscape(c)
		if escape then return escape end
		if not bot:IsSilenced() and Ready(c.abilities.r) and not bot:HasModifier(HIDDEN) and (endangered or c.critical) then
			return Intent(c.abilities.r,'none',nil,'escape_hidden')
		end
	end
	if not bot:IsSilenced() then return GuardCandidate(c,true) end
end

local function Finisher(c)
	local bot,a=c.bot,c.abilities
	for _,target in pairs(c.enemies) do
		if SpellTarget(c,target) then
			if Ready(a.w) and InRadius(c,target,a.w,a.w:GetCastPoint())
				and Kill(c,target,WDamage(c,target),a.w:GetCastPoint()) then
				return Intent(a.w,'none',nil,'kill_w')
			end
			if AttackTarget(c,target) and (target:GetEvasion()<=0 or IsItemAvailable('item_ganggenier')~=nil) then
				if CanQ(c) and GetUnitToUnitDistance(bot,target)<=a.q:GetCastRange()
					and GetUnitToUnitDistance(bot,target)>bot:GetAttackRange()+50
					and Kill(c,target,bot:GetAttackDamage(),a.q:GetCastPoint())
					and SafeLanding(c,target:GetLocation(),true)
					and bot:GetMana()>=Cost(a.q)+Cost(a.r) then
					return Intent(a.q,'entity',target,'kill_q')
				end
				if Ready(a.r) and not bot:HasModifier(HIDDEN)
					and InRadius(c,target,a.r,GetUnitToUnitDistance(bot,target)/1200)
					and Kill(c,target,bot:GetAttackDamage(),GetUnitToUnitDistance(bot,target)/1200) then
					return Intent(a.r,'none',nil,'kill_r')
				end
			end
		end
	end
end

local function WTargets(c)
	local count=0
	for _,target in pairs(c.enemies) do
		if SpellTarget(c,target) and InRadius(c,target,c.abilities.w,c.abilities.w:GetCastPoint()) then count=count+1 end
	end
	return count
end

local function OffensiveTarget(c)
	if c.state.burst then return c.state.burst.target end
	local target=J.GetProperTarget(c.bot)
	if SpellTarget(c,target) and GetUnitToUnitDistance(c.bot,target)<=1000
		and (J.IsGoingOnSomeone(c.bot) or c.bot:GetAttackTarget()==target) then return target end
	local mode=c.bot:GetActiveMode()
	if mode==BOT_MODE_ATTACK or mode==BOT_MODE_ROAM then
		for _,enemy in pairs(c.enemies) do
			if SpellTarget(c,enemy) and GetUnitToUnitDistance(c.bot,enemy)<=900 then return enemy end
		end
	end
end

local function Weave(c)
	local bot,state=c.bot,c.state
	if c.retreat then state.postQ=nil;return nil end
	local request=state.postQ
	-- 新确认的Q是新的单次请求，不沿用上一轮失败普攻的短退避。
	if not request and c.now<(state.weaveRetryAt or -90) then return nil end
	local target=request and request.target or OffensiveTarget(c)
	if not request and not WeaveTarget(bot,target) then target=bot:GetAttackTarget() end
	if not WeaveTarget(bot,target) or GetUnitToUnitDistance(bot,target)>bot:GetAttackRange()+40
		or not SafeLanding(c,bot:GetLocation(),false) then
		state.postQ=nil;return nil
	end
	-- Q保留旧版单次跟进；其他技能/队友施法仅在已有充能且攻击力差有收益时穿插。
	if not request and (not c.charged or bot:GetAttackDamage()<=target:GetAttackDamage()) then return nil end
	local point=Windup(bot)
	-- GetLastAttackTime的时基按现有thd_func/sagume_model使用GameTime，不混用DotaTime。
	local wait=math.max(0,bot:GetSecondsPerAttack()-point-math.max(0,GameTime()-bot:GetLastAttackTime()))
	if not request and wait>0.45 then return nil end
	local intent=Intent(nil,'attack',target,request and 'q_followup' or 'rhythm_weave')
	intent.attackWindow=math.max(0.25,wait+point+0.2)
	-- 已知等待超过上限时不强行截断前摇再续租，直接让普通技能/原生攻击继续。
	if intent.attackWindow>1.25 then state.postQ=nil;return nil end
	return intent
end

local function UrgentControl(c, target, attack)
	local w=c.abilities.w
	if c.bot:IsSilenced() or not Ready(w) then return nil end
	-- 确定W斩杀和撤退定身允许越过普攻，定身绝不冒充引导打断。
	for _,enemy in pairs(c.enemies) do
		if SpellTarget(c,enemy) and InRadius(c,enemy,w,w:GetCastPoint()) then
			if Kill(c,enemy,WDamage(c,enemy),w:GetCastPoint()) then return Intent(w,'none',nil,'kill_w') end
			if c.retreat then return Intent(w,'none',nil,'retreat_w') end
		end
	end
	-- 目标正在脱离近身输出范围时先定身；已有有效控制时继续完成强化普攻。
	if SpellTarget(c,target) and InRadius(c,target,w,w:GetCastPoint()) then
		local distance=GetUnitToUnitDistance(c.bot,target)
		local remaining=Windup(c.bot)
		if attack then
			remaining=math.max(0,(math.max(attack.point,c.bot:GetAttackPoint())+0.05-(attack.progress or 0))/GuardSpeed(c.bot))
		end
		-- 已在保护中的攻击按剩余前摇判断；快出手时不为更远期的逃跑反复中断它。
		local future=Distance(c.bot:GetLocation(),target:GetExtrapolatedLocation(remaining+0.05))
		if future>c.bot:GetAttackRange()+80 and future>distance+40
			and Control.Evaluate(target,{dimension='movement',impactDelay=w:GetCastPoint()}).decision=='ALLOW' then
			return Intent(w,'none',nil,'urgent_root')
		end
	end
end

local function JumpApproach(c, target)
	if c.retreat or not AttackTarget(c,target) then return nil end
	local item,range=JumpItem(c)
	if not item then return nil end
	local bot,a=c.bot,c.abilities
	local distance=GetUnitToUnitDistance(bot,target)
	if distance<=bot:GetAttackRange()+200 then return nil end
	-- Q可直接接敌时保留原连招；物品负责更远距离切入/Q冷却后的追击，不为9秒增益原地空跳。
	if CanQ(c) and distance<=a.q:GetCastRange() then return nil end
	if bot:GetMana()<Cost(a.q)+(Ready(a.w) and Cost(a.w) or 0)+(Ready(a.r) and Cost(a.r) or 0) then return nil end
	local predicted=target:GetExtrapolatedLocation(0.2)
	local origin=bot:GetLocation()
	local total=Distance(origin,predicted)
	local travel=math.min(range-30,total-math.max(60,bot:GetAttackRange()-30))
	if travel<250 or total-travel>bot:GetAttackRange()+40 then return nil end
	local point=origin+(predicted-origin)*(travel/math.max(1,total))
	if not IsLocationPassable(point) or not SafeLanding(JumpContext(c),point,false) then return nil end
	local intent=Intent(item,'location',point,'jump_engage')
	intent.mobility=true;intent.burstTarget=target
	return intent
end

local function Burst(c)
	if c.retreat then return nil end
	local bot,a=c.bot,c.abilities
	local target=OffensiveTarget(c)
	if not target then return nil end
	local distance=GetUnitToUnitDistance(bot,target)
	local melee=bot:GetAttackRange()+75
	local canAttack=AttackTarget(c,target)
	local safe=SafeLanding(c,target:GetLocation(),false)
	local canJump=canAttack and CanQ(c) and distance>melee and distance<=a.q:GetCastRange() and safe
	local canW=Ready(a.w) and InRadius(c,target,a.w,a.w:GetCastPoint())
	local canR=canAttack and Ready(a.r) and not bot:HasModifier(HIDDEN)
		and InRadius(c,target,a.r,distance/1200)
	-- 只为本轮可接上的技能预留魔法；施法前的E不能挤掉后续有效爆发。
	local remaining=(canJump and Cost(a.q) or 0)+((canW or (canJump and Ready(a.w))) and Cost(a.w) or 0)
		+((canR or (canJump and Ready(a.r))) and Cost(a.r) or 0)
	local intent=canAttack and (canJump or distance<=melee) and Shield(c,false) or nil
	if not intent and canAttack and (canJump or distance<=melee or canR) and safe and Ready(a.e)
		and GetModifierTimeLeft(bot,GUARD)<1.0 and bot:GetMana()>=Cost(a.e)+remaining then
		intent=Intent(a.e,'entity',bot,'burst_guard')
	elseif not intent and canJump and bot:GetMana()>=remaining then
		intent=Intent(a.q,'entity',target,'burst_jump')
	elseif not intent and canW then
		local advice=Control.Evaluate(target,{dimension='movement',impactDelay=a.w:GetCastPoint()})
		-- 伤害型爆发和多目标输出不受接控等待否决，普通消耗才等待控制衔接。
		if c.state.burst or WTargets(c)>=2 or advice.decision=='ALLOW' then
			intent=Intent(a.w,'none',nil,'burst_w')
		end
	end
	if not intent and canR then intent=Intent(a.r,'none',nil,'burst_r') end
	if not intent then intent=JumpApproach(c,target) end
	-- 树木只作为有明确距离收益的接近候选，不能在候选函数里直接下单。
	if not intent and canAttack and CanQ(c) and distance>a.q:GetCastRange()
		and bot:GetMana()>=Cost(a.q)+Cost(a.w)+Cost(a.r) then
		local bestDistance=distance-250
		for _,tree in pairs(bot:GetNearbyTrees(math.min(1599,a.q:GetCastRange()))) do
			local location=GetTreeLocation(tree)
			local after=Distance(location,target:GetExtrapolatedLocation(a.q:GetCastPoint()))
			if after<bestDistance and SafeLanding(c,location,false) then
				intent,bestDistance=Intent(a.q,'tree',tree,'chase_tree'),after
			end
		end
	end
	if intent then intent.burstTarget=target end
	return intent
end

local function Farm(c)
	local bot,a=c.bot,c.abilities
	if c.retreat or c.state.burst or not Ready(a.w) or bot:WasRecentlyDamagedByAnyHero(2) then return nil end
	for _,enemy in pairs(c.enemies) do
		if Enemy(bot,enemy) and GetUnitToUnitDistance(bot,enemy)<1200 then return nil end
	end
	if bot:GetMana()<Cost(a.w)+Cost(a.q)+Cost(a.r) then return nil end
	local count,kills=0,0
	for _,creep in pairs(bot:GetNearbyLaneCreeps(math.min(1599,Special(a.w,'radius')),true)) do
		if Enemy(bot,creep) and not creep:IsMagicImmune() and InRadius(c,creep,a.w,a.w:GetCastPoint()) then
			count=count+1
			if Kill(c,creep,WDamage(c,creep),a.w:GetCastPoint()) then kills=kills+1 end
		end
	end
	if count>=3 or kills>=2 then return Intent(a.w,'none',nil,'farm_w') end
end

local function AreaCombat(c)
	if c.retreat then return nil end
	local bot,a=c.bot,c.abilities
	-- 未取得原生主目标时，多名可见真英雄仍能形成明确的范围输出机会。
	if Ready(a.w) and WTargets(c)>=2 then return Intent(a.w,'none',nil,'area_w') end
	if not Ready(a.r) or bot:HasModifier(HIDDEN) or bot:IsDisarmed()
		or not SafeLanding(c,bot:GetLocation(),false) then return nil end
	local count=0
	for _,target in pairs(c.enemies) do
		if AttackTarget(c,target) and InRadius(c,target,a.r,GetUnitToUnitDistance(bot,target)/1200) then count=count+1 end
	end
	if count>=2 then return Intent(a.r,'none',nil,'area_r') end
end

local function Heal(c)
	if not CanQ(c) or c.retreat then return nil end
	local bot,q=c.bot,c.abilities.q
	local heal=Special(q,'heal')
	local best,missing=nil,0
	for _,ally in pairs(c.allies) do
		if ally~=bot and Valid(ally) and not IsPossibleIllusion(ally) and not ally:IsInvulnerable()
			and not ally:IsMagicImmune() and GetUnitToUnitDistance(bot,ally)<=q:GetCastRange()
			and SafeLanding(c,ally:GetLocation(),false) then
			local loss=ally:GetMaxHealth()-ally:GetHealth()
			if loss>=heal and loss>missing and ally:GetHealth()/ally:GetMaxHealth()<0.65 then best,missing=ally,loss end
		end
	end
	if best and bot:GetMana()>=Cost(q)+Cost(c.abilities.r) then return Intent(q,'entity',best,'heal_ally') end
end

local function Execute(c, intent)
	if intent==nil or D.IsProtected(c.bot) then return false end
	local bot,state=c.bot,c.state
	if intent.kind=='attack' then
		if not WeaveTarget(bot,intent.target) then return false end
		local held,issued=Actions.Attack(bot,intent.target,true,'daiyousei')
		if held then
			-- 已在攻击同一目标时复用，避免重发命令重置前摇；不再在发单时清除爆发意图。
			state.attack={target=intent.target,startedAt=c.now,untilAt=c.now+intent.attackWindow,
				point=math.max(0.05,bot:GetAttackPoint()),progress=0,reason=intent.reason,nextUrgentAt=c.now}
			state.postQ=nil
			Log(bot,issued and 'attack_order' or 'attack_reused',intent.reason)
		end
		return held or issued
	end
	local ability=intent.ability
	if not Ready(ability) or (ability:IsItem() and bot:IsMuted()) or (not ability:IsItem() and bot:IsSilenced()) then return false end
	if ability:IsItem() and ActiveItem(bot,ability:GetName())~=ability then return false end
	if intent.kind=='entity' and not Valid(intent.target) then return false end
	local cooldown=ability:GetCooldownTimeRemaining()
	local margin=ability:IsItem() and (math.max(0,ability:GetCastPoint())+(intent.mobility and 0.6 or 0.2))
		or (math.max(0.2,ability:GetCastPoint())+0.6)
	-- 不清理外部队列，不预排普攻；树/友军位移与敌方附带攻击严格分离。
	local action='Action_UseAbility'
	if intent.kind=='location' then
		action='Action_UseAbilityOnLocation';bot:Action_UseAbilityOnLocation(ability,intent.target)
	elseif intent.kind=='tree' then
		action='Action_UseAbilityOnTree';bot:Action_UseAbilityOnTree(ability,intent.target)
	elseif intent.kind=='entity' then
		action='Action_UseAbilityOnEntity';bot:Action_UseAbilityOnEntity(ability,intent.target)
	else bot:Action_UseAbility(ability) end
	Actions.Protect(bot,ability,margin)
	Actions.NoteIssued(bot,'ability',intent.kind=='entity' and intent.target or nil,nil)
	if not ability:IsItem() or intent.mobility or intent.confirm then
		local enemyQTarget=ability==c.abilities.q and intent.kind=='entity'
			and Hero(bot,intent.target) and intent.target or nil
		state.pending={ability=ability,untilAt=c.now+margin,cooldown=cooldown,reason=intent.reason,
			enemyQTarget=enemyQTarget,location=intent.mobility and intent.target or nil,buff=intent.buff}
	end
	if intent.burstTarget and not state.burst then
		state.burst={target=intent.burstTarget,untilAt=c.now+2}
	end
	bot.THD_CounterplayTailBlockAt=c.now
	Log(bot,'order',intent.reason..' profile='..c.profile..' charged='..tostring(c.charged))
	if Trace.ENABLED then pcall(Trace.FinalSite,bot,ability,'daiyousei_combat:Execute',action,intent.target,nil,intent.reason) end
	return true
end

function D.AdvanceAttack(bot)
	if bot==nil or not bot:IsAlive() then return false end
	local state=State(bot)
	if not state.attack and not state.postQ then return false end
	-- 此入口在普通0.25秒调度/物品之前维护攻击窗口，仍不越过任何真实技能前摇或引导。
	if state.pending or bot:IsUsingAbility() or bot:IsChanneling() or bot:IsStunned() or bot:IsHexed() then return false end
	if state.attack and DotaTime()<state.attack.nextUrgentAt then return true end
	if state.attack then state.attack.nextUrgentAt=DotaTime()+0.05 end
	local c=Context(bot)
	local target=state.attack and state.attack.target or state.postQ.target
	-- 沉默时仍可用跳跃装备/三位一体保命；候选内部各自检查沉默、禁用物品与缠绕。
	local urgent=Emergency(c) or UrgentControl(c,target,state.attack)
	if urgent then
		-- 只撤销本英雄的普攻保护，再走原统一执行器；其他施法/物品所有权仍会阻止执行。
		local priorAttack=state.attack
		ReleaseAttack(bot,'preempt_'..urgent.reason);state.postQ=nil
		local issued=Execute(c,urgent)
		-- IMMEDIATE护盾若保留了原攻击命令，也保留原进度/期限；不重新发普攻或重算前摇。
		if issued and urgent.preserveAttack and priorAttack and c.now<priorAttack.untilAt
			and bot:GetCurrentActionType()==BOT_ACTION_TYPE_ATTACK and bot:GetAttackTarget()==priorAttack.target then
			state.attack=priorAttack
		end
		return issued
	end
	if c.retreat or J.IsTowerEscapeActive(bot) then
		ReleaseAttack(bot,'yield_retreat');state.postQ=nil;return false
	end
	if state.attack then return true end
	return Execute(c,Weave(c))
end

function D.Think(bot)
	if D.IsProtected(bot) then return false end
	local c=Context(bot)
	local intent=Emergency(c)
	-- 失败退避只约束普通输出；位移效果不符后仍允许下一件保命装备。
	if intent then return Execute(c,intent) end
	if DotaTime()<c.state.retryAt then return false end
	-- 沉默限制施法，不限制防御物品或已充能普攻。
	if bot:IsSilenced() then return Execute(c,intent or Weave(c)) end
	-- 低蓝关掉持续耗蓝装备是资源保护，不应被每轮普攻/充能跟进饿死。
	if not intent and D.ItemThink(bot,true) then return true end
	if not intent then intent=UrgentControl(c,OffensiveTarget(c)) end
	if not intent then intent=Weave(c) end
	if not intent and not c.retreat then intent=Finisher(c) end
	if not intent then intent=Burst(c) end
	-- 撤退时W只覆盖附近追兵，不反向切入；控制建议不阻止保命定身。
	if not intent and c.retreat and Ready(c.abilities.w) and WTargets(c)>0 then
		intent=Intent(c.abilities.w,'none',nil,'retreat_w')
	end
	if not intent then intent=AreaCombat(c) end
	if not intent then intent=GuardCandidate(c,false) end
	if not intent then intent=Farm(c) end
	if not intent then intent=Heal(c) end
	return Execute(c,intent)
end

function D.ItemThink(bot, manaSafetyOnly)
	if D.IsProtected(bot) or bot:IsMuted() then return false end
	local c=Context(bot)
	local item=ActiveItem(bot,'item_horse_king')
	if Ready(item) then
		local target=OffensiveTarget(c)
		local engaged=target~=nil and GetUnitToUnitDistance(bot,target)<=1000
		local a=c.abilities
		local reserve=Cost(a.q)+(OffCooldown(a.r) and Cost(a.r) or 0)
			+(not c.retreat and OffCooldown(a.w) and Cost(a.w) or 0)
			+(not c.retreat and OffCooldown(a.e) and GetModifierTimeLeft(bot,GUARD)<1 and Cost(a.e) or 0)
		-- 再预留下一次扣蓝，避免开关在阈值附近抖动或吃掉逃生Q。
		local drain=bot:GetMaxMana()*Special(item,'onopen_spend_mana_percent')/100
		local opened=item:GetToggleState()
		if manaSafetyOnly then
			if opened and bot:GetMana()<reserve+drain then return Execute(c,Intent(item,'none',nil,'horse_mana_reserve')) end
			return false
		end
		local useful=engaged or c.retreat
		local shouldOpen=useful and bot:GetMana()>=reserve+drain*(opened and 1 or 2)
		if opened~=shouldOpen then return Execute(c,Intent(item,'none',nil,shouldOpen and 'horse_on' or 'horse_off')) end
	end
	if manaSafetyOnly then return false end
	item=ActiveItem(bot,'item_horse_red')
	if Ready(item) and bot:GetHealth()/bot:GetMaxHealth()<0.8 and bot:TimeSinceDamagedByAnyHero()>=2.5 then
		local close=false
		for _,enemy in pairs(c.enemies) do if Enemy(bot,enemy) and GetUnitToUnitDistance(bot,enemy)<600 then close=true end end
		if not close then return Execute(c,Intent(item,'none',nil,'horse_recover')) end
	end
	return false
end

function D.NeutralThink(bot)
	if D.IsProtected(bot) or bot:IsMuted() then return false end
	return ConsiderNeutralItems()
end

return D
