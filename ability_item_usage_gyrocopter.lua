local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
require(GetScriptDirectory() .. '/thd2_item_usage')
local J = require(GetScriptDirectory() .. '/THDFuncLib/thd_func')
local Geometry = require(GetScriptDirectory() .. '/THDFuncLib/modes/evasive/avoidance_geometry')
local TowerSafety = require(GetScriptDirectory() .. '/THDFuncLib/modes/shared/tower_safety')
local Consumables = require(GetScriptDirectory() .. '/THDFuncLib/consumable_inventory')
local CombatPower = require(GetScriptDirectory() .. '/THDFuncLib/combat_power')
local Backstep = require(GetScriptDirectory() .. '/THDFuncLib/heroes/tei/tei_backstep')
local ManualW = require(GetScriptDirectory() .. '/THDFuncLib/heroes/tei/tei_turn_w_manual')
local Burst = require(GetScriptDirectory() .. '/THDFuncLib/heroes/tei/tei_burst')
local Engagement = require(GetScriptDirectory() .. '/THDFuncLib/heroes/tei/tei_engagement')
local BurstPolicy = require(GetScriptDirectory() .. '/THDFuncLib/heroes/tei/tei_burst_policy')
local NeutralItems = require(GetScriptDirectory() .. '/THDFuncLib/neutral_items')

local E_BUFF = 'modifier_ability_thdots_tei03'
local R_BUFF = 'modifier_ability_thdots_tei04'
local HORSE_BUFF = 'modifier_item_horse_king_open'
local RUN_ID = 'TEI-R12-SHADOW-R2-20261101'
local TEETH_BUFF = 'modifier_item_teeth_berserk_buff'
local TRINITY_BUFF = 'modifier_item_trinity_active_shield'

local neutralMovement = {item_fallen_sky=true,item_ogre_seal_totem=true,item_pogo_stick=true}
NeutralItems.Register('npc_dota_hero_gyrocopter','*',function(context)
	-- 已开始的中立生命周期由公共入口先保护；应用期普通撤退同样消费R12输出保持判断。
	if neutralMovement[context.name] and context.retreat and BurstPolicy.ShouldHold(context.bot) then
		return NeutralItems.HOLD
	end
	-- 通用中立入口同样等待连段激活；影子及无法维持输出时仍走原有逃生处理器。
	if neutralMovement[context.name] and context.phase~='emergency' and not context.retreat
	and not Burst.CanEnterCombat(context.bot) then
		if context.now-(context.bot.THD_TeiMobilityHoldLog or -90)>=2 then
			context.bot.THD_TeiMobilityHoldLog=context.now
			print(string.format('[BOT][TeiMobility] revision=TEI-R14 player=%d event=defer item=%s reason=burst_not_ready time=%.3f',
				context.bot:GetPlayerID(),context.name,context.now))
		end
		return NeutralItems.HOLD
	end
	return NeutralItems.PASS
end,neutralMovement)

local function Special(ability, name, fallback)
	if ability == nil then return fallback end
	local value = ability:GetSpecialValueFloat(name)
	return value ~= nil and value > 0 and value or fallback
end

local function Ready(ability)
	return ability ~= nil and ability:GetLevel() > 0 and ability:IsFullyCastable()
end

local function ValidEnemy(bot, unit)
	return unit ~= nil and not unit:IsNull() and unit:CanBeSeen() and unit:IsAlive()
		and unit:GetTeam() ~= bot:GetTeam() and not unit:IsInvulnerable()
end

local function Enemies(bot)
	local result = {}
	for _, enemy in pairs(CachedGetNearbyHeroes(bot, 1600, true, BOT_MODE_NONE)) do
		if ValidEnemy(bot, enemy) and not J.IsSuspiciousIllusion(enemy) then
			table.insert(result, enemy)
		end
	end
	return result
end

local function NearestDistance(location, enemies)
	local distance = math.huge
	for _, enemy in ipairs(enemies) do
		distance = math.min(distance, Geometry.Distance(location, enemy:GetLocation()))
	end
	return distance
end

local function Issue(bot, ability, location)
	-- 每次仅下一条命令，短窗口覆盖尚未进入原生前摇的发单间隙。
	local margin = ability:GetName() == 'ability_thdots_tei02' and 0.35 or 0.15
	bot.THD_TeiActionUntil = DotaTime() + math.max(0, ability:GetCastPoint()) + margin
	if location ~= nil then bot:Action_UseAbilityOnLocation(ability, location); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, ability, "ability_item_usage_gyrocopter.lua:Issue:55", "Action_UseAbilityOnLocation", location, nil, nil) end) end
	else bot:Action_UseAbility(ability); if ControlTraceAll.ENABLED then pcall(function() ControlTraceAll.FinalSite(bot, ability, "ability_item_usage_gyrocopter.lua:Issue:56", "Action_UseAbility", nil, nil, nil) end) end end
	print(string.format('[BOT][Tei] run=%s team=%d player=%d event=order ability=%s game_time=%.2f',
		RUN_ID, bot:GetTeam(), bot:GetPlayerID(), ability:GetName(), DotaTime()))
	return true
end

local function Item(bot, name)
	-- 背包、储藏处的装备不参与决策。
	if bot:IsMuted() then return nil end
	for slot = 0, 5 do
		local item = bot:GetItemInSlot(slot)
		if item ~= nil and item:GetName() == name and Ready(item) then return item end
	end
	return nil
end

local function SafeLocation(bot, location, enemies, retreat)
	local origin = bot:GetLocation()
	if location == nil or not IsLocationPassable(location) then return false end
	local observation = TowerSafety.Observe(bot, 'tei_movement')
	if observation.available ~= true then return false end
	if not Geometry.ValidateMovementSegment(origin, location, observation.towers, 96) then return false end
	-- 后跳和闪烁均采用保守可见地形路径，避免未知落点及穿入高地。
	if not Geometry.ValidateLocalTerrainSegment(origin, location, true) then return false end
	local before = NearestDistance(origin, enemies)
	local after = NearestDistance(location, enemies)
	if after < 400 then return false end
	return not retreat or after > before + 100
end

local function TryJump(bot, enemies, retreat, target)
	if bot:IsRooted() then return false end
	if not retreat and not Burst.CanEnterCombat(bot) then return false end
	local item = Item(bot, 'item_nb9ball') or Item(bot, 'item_wanmeitiaoyuezhuangzhi')
	if item == nil then return false end
	-- 牛逼跳跃的服务端 GetCastRange 可返回99999，必须读取实际位移特殊值。
	local range = Special(item, 'AbilityCastRange', 499)
	local origin = bot:GetLocation()
	local destination
	if retreat then
		local ancient = GetAncient(bot:GetTeam())
		if ancient == nil then return false end
		destination = ancient:GetLocation()
	else
		if not ValidEnemy(bot, target) then return false end
		local distance = GetUnitToUnitDistance(bot, target)
		if distance <= bot:GetAttackRange() + 200 or distance > range + bot:GetAttackRange() then return false end
		destination = origin + (target:GetLocation() - origin):Normalized() * (distance - 500)
	end
	local delta = destination - origin
	if delta:Length2D() < 200 then return false end
	destination = origin + delta:Normalized() * math.min(range - 30, delta:Length2D())
	if not SafeLocation(bot, destination, enemies, retreat) then return false end
	return Issue(bot, item, destination)
end

local function SafeCombat(bot, enemies, forBuff)
	-- 仅应用模式且原生桥接回执有效时，使用同一短窗输出/回补判断；影子完全保留原判定。
	if BurstPolicy.ShouldHold(bot) then return true end
	if J.GetHP(bot) < 0.4 or bot:WasRecentlyDamagedByTower(2.0) then return false end
	local nearby = 0
	local incoming = 0
	for _, enemy in ipairs(enemies) do
		local distance = GetUnitToUnitDistance(bot, enemy)
		if distance <= 1000 then
			nearby = nearby + 1
			-- 原地开增益不等同于跳进人群；远处未攻击自己的单位仅计人数，不虚算满两秒普攻。
			local threatening = not forBuff or distance <= enemy:GetAttackRange() + 150
				or enemy:GetAttackTarget() == bot or bot:WasRecentlyDamagedByHero(enemy, 2.0)
			if threatening then
				local damage = CombatPower.EstimateAttackDamage(enemy, bot, 2.0, 1)
				if damage == nil then return false end
				incoming = incoming + damage
			end
		end
	end
	local defense = CombatPower.GetDefenseSnapshot(bot)
	if defense == nil or incoming >= defense.health * 0.8 then return false end
	local allies = CachedGetNearbyHeroes(bot, 1000, false, BOT_MODE_NONE)
	local allyCount = 1
	for _, ally in pairs(allies) do
		if ally ~= bot and ally:IsAlive() and not J.IsSuspiciousIllusion(ally) then allyCount = allyCount + 1 end
	end
	if nearby > allyCount + 1 then return false end
	local towerDanger = TowerSafety.Scan(bot)
	if towerDanger.unseenIncoming or towerDanger.incomingCount > 0 then return false end
	local observation = TowerSafety.Observe(bot, 'tei_combat')
	return observation.available == true
		and Geometry.ValidateMovementSegment(bot:GetLocation(), bot:GetLocation(), observation.towers, 96)
end

local function GuaranteedMooncake(bot)
	if bot:HasModifier('modifier_item_wanbaochui') and J.GetHP(bot) <= 0.30 then return false end
	if bot:HasModifier(R_BUFF) then return true end
	-- Bot侧修饰器接口使用索引，不复用游戏侧 name/caster 参数签名。
	for index = 0, bot:NumModifiers() - 1 do
		if bot:GetModifierName(index) == 'modifier_ability_thdots_tei01_count' then
			return bot:GetModifierStackCount(index) >= 2
		end
	end
	return false
end

local function BuffRemaining(bot, modifierName)
	-- 用Bot侧索引读取剩余时间；刚发单或增益即将结束都不算爆发窗口。
	for index = 0, bot:NumModifiers() - 1 do
		if bot:GetModifierName(index) == modifierName then
			return bot:GetModifierRemainingDuration(index)
		end
	end
	return 0
end

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	local bot = GetBot()
	ManualW.Install(bot)
	if ConsiderNeutralEmergencyItems(bot,nil,type(ItemUsageThink)~='function') then
		-- 天崩等动作保护仍优先；返回前同步暂停出手计时，不把腾空时间算作停攻。
		BurstPolicy.Update(bot,{protected=true,protectedReason='neutral_lifecycle'})
		return
	end
	-- 爆发推进必须先于0.10秒常规决策节流、共享资源物品及自身动作保护。
	local burstOwned = Burst.Update(bot)
	-- 保留爆发的回执观察；W仅在模式接管后逐回调推进，等待候选不持动作锁。
	local backstepOwned = not burstOwned and Backstep.Update(bot)
	BurstPolicy.Update(bot, {protected=backstepOwned or J.IsTowerEscapeActive(bot)
		or Consumables.IsCastConfirmationPending(bot)})
	if burstOwned or backstepOwned then return end
	if Engagement.Update(bot) then return end
	if bot == nil or not bot:IsAlive() or bot:IsIllusion() or bot:IsHexed() then return end
	-- 莲花先推进自身确认；否则下方的背包保护会让确认入口永久不可达。
	if ConsiderSharedResourceItems(bot) then return end
	if J.CanNotUseAction(bot) then return end
	if Consumables.IsCastConfirmationPending(bot) then return end
	-- 目标与塔危险评估有界限频，动作保护本身仍在每次入口检查。
	local now = DotaTime()
	local continuingCombat = Burst.InCombat(bot)
	if not continuingCombat and now - (bot.THD_TeiLastThink or -90) < 0.10 then return end
	bot.THD_TeiLastThink = now
	if not bot.THD_TeiLoaded then
		bot.THD_TeiLoaded = true
		print(string.format('[BOT][Tei] run=%s team=%d player=%d event=loaded profile=damage', RUN_ID, bot:GetTeam(), bot:GetPlayerID()))
	end
	ObserveAbilityUsageTask(bot, 'tei_ability_usage', continuingCombat and 0 or 0.10)
	local q = bot:GetAbilityByName('ability_thdots_tei01')
	local w = bot:GetAbilityByName('ability_thdots_tei02')
	local e = bot:GetAbilityByName('ability_thdots_tei03')
	local r = bot:GetAbilityByName('ability_thdots_tei04')
	local enemies = Enemies(bot)
	local nearby = NearestDistance(bot:GetLocation(), enemies)
	local pressure = #enemies > 0 and bot:WasRecentlyDamagedByAnyHero(2.5)
	-- 后补刚结束时EVASIVE可能尚未切走，不能仅因该模式+近期受伤就误判为撤退。
	local outputHandoff = Burst.InCombat(bot) and bot:GetActiveMode() == BOT_MODE_EVASIVE_MANEUVERS
		and DotaTime()-(bot.THD_TeiBurstReleasedAt or -90) <= 0.20
	local ordinaryRetreat = (not outputHandoff and J.IsRetreating(bot))
		or J.Retreat.ShouldYield(bot, J.Retreat.HIGH) or (pressure and J.GetHP(bot) < 0.4)
	local policyHold = BurstPolicy.ShouldHold(bot)
	local retreat = BurstPolicy.ShouldRetreat(bot, ordinaryRetreat)
	local canCast = not bot:IsSilenced()
	local reserve = w ~= nil and w:GetLevel() > 0 and w:GetManaCost() or 50
	local target = J.GetProperTarget(bot)
	local committed = not retreat and (J.IsGoingOnSomeone(bot) or J.IsInTeamFight(bot, 1200))
		and ValidEnemy(bot, target) and target:IsHero() and not J.IsSuspiciousIllusion(target)
		and SafeCombat(bot, enemies)

	if retreat and #enemies > 0 then
		-- 判断层只选择后撤方向，完整转向/W由同一R9执行器接管。
		if Backstep.Start(bot,w,'escape',target) then return end
		if TryJump(bot, enemies, true) then return end
	end
	-- 冻结本轮目标和可用动作；确认完成前不进入下方追击、普攻增益及物品分支。
	local burstTarget = target
	if not ValidEnemy(bot, burstTarget) or not burstTarget:IsHero() or J.IsSuspiciousIllusion(burstTarget) then
		burstTarget = nil
		for _, enemy in ipairs(enemies) do
			if not enemy:IsAttackImmune() and (burstTarget == nil or GetUnitToUnitDistance(bot, enemy) < GetUnitToUnitDistance(bot, burstTarget)) then burstTarget = enemy end
		end
	end
	local attackTargetNow = bot:GetAttackTarget()
	local attackingHeroNow = ValidEnemy(bot, attackTargetNow) and attackTargetNow:IsHero() and not J.IsSuspiciousIllusion(attackTargetNow)
	local burstContext = committed or J.IsInTeamFight(bot, 1200) or attackingHeroNow or (pressure and #enemies >= 2)
	local opportunity = Engagement.Opportunity(bot,burstTarget)
	-- 后手英雄不能把自己的进攻欲望当作先手已接战；仅开放真实接触或明确残血击杀。
	committed = committed and opportunity.allowed
	local function ValidateBurst(unit, enemy)
		-- 自己接管EVASIVE不等于撤退，不能用模式名反过来取消整套爆发。
		return ValidEnemy(unit, enemy) and not enemy:IsAttackImmune()
			and GetUnitToUnitDistance(unit, enemy) <= 1300 and SafeCombat(unit, Enemies(unit), true)
	end
	local postBurst = Burst.RefreshCombat(bot, burstTarget, burstContext, retreat, policyHold)
	local function UseCombatAction(ability, modifier, isItem)
		if postBurst then return Burst.Supplement(bot,burstTarget,ability,modifier,isItem,ValidateBurst,reserve) end
		return Issue(bot,ability)
	end
	if not retreat and burstContext and burstTarget ~= nil and GetUnitToUnitDistance(bot, burstTarget) <= 1200 then
		if Engagement.Start(bot, burstTarget, ValidateBurst, GuaranteedMooncake(bot)) then return end
	end
	-- 三位一体护盾用于受压/撤退，沉默期间仍可使用物品保护自身。
	local trinity = Item(bot, 'item_trinity')
	if trinity ~= nil and not bot:HasModifier(TRINITY_BUFF) and nearby <= 1000
	and (retreat or (pressure and J.GetHP(bot) <= 0.75) or (postBurst and burstContext)) then
		if UseCombatAction(trinity,TRINITY_BUFF,true) then return end
	end
	local dragon = Item(bot, 'item_dragon_star')
	if dragon ~= nil and not bot:HasModifier('modifier_item_dragon_star_buff')
	and nearby <= 1000 and (retreat or committed or (pressure and J.GetHP(bot) < 0.75)) then
		if UseCombatAction(dragon,'modifier_item_dragon_star_buff',true) then return end
	end
	if retreat and nearby <= 1000 and canCast then
		if Ready(r) and not bot:HasModifier(R_BUFF) then Issue(bot, r); return end
	end

	-- 贴脸受压时拉开，同时保留落地后的普攻接触范围与原安全准入。
	if not retreat and not policyHold and pressure and nearby <= 450 and not bot:IsDisarmed()
	and SafeCombat(bot,enemies,true) and Backstep.Start(bot,w,'kite',target) then return end

	local horse = Item(bot, 'item_horse_king')
	if horse ~= nil then
		local active = bot:HasModifier(HORSE_BUFF)
		if committed or (retreat and #enemies > 0) then bot.THD_TeiHorseHoldUntil = math.max(bot.THD_TeiHorseHoldUntil or -90, DotaTime()+1.0) end
		local wanted = (committed or (retreat and #enemies > 0) or DotaTime() < (bot.THD_TeiHorseHoldUntil or -90)) and bot:GetMana() > reserve + 100
		if wanted ~= active then
			if wanted and postBurst then
				if UseCombatAction(horse,HORSE_BUFF,true) then return end
			else Issue(bot, horse); return end
		end
	end
	if committed and not policyHold and Burst.CanEnterCombat(bot) then
		-- 爆发激活且可施法时才能背身W追击；乳牙自我沉默期间仍只考虑跳跃物品。
		if postBurst and canCast then
			local followupMana=(Ready(e) and e:GetManaCost() or 0)+(Ready(r) and r:GetManaCost() or 0)
			if Backstep.Start(bot,w,'chase',target,followupMana) then return end
		end
		if TryJump(bot, enemies, false, target) then return end
	end
	local attackTarget = bot:GetAttackTarget()
	local eRadius = Special(e, 'radius', 800)
	local rangeTalent = bot:GetAbilityByName('special_bonus_unique_tei_5')
	if rangeTalent ~= nil and rangeTalent:GetLevel() > 0 then eRadius = eRadius + Special(rangeTalent, 'value', 200) end
	-- 可以用当前可攻击的小兵作起点覆盖远处英雄，但不主动换目标或追入危险区。
	local anchorAttack = ValidEnemy(bot, attackTarget) and not attackTarget:IsAttackImmune()
		and GetUnitToUnitDistance(bot, attackTarget) <= bot:GetAttackRange() + 50
	local attackingHero = committed and not bot:IsDisarmed() and not target:IsAttackImmune()
		and (GetUnitToUnitDistance(bot, target) <= bot:GetAttackRange() + 75
			or (anchorAttack and GetUnitToUnitDistance(bot, target) <= eRadius))
	-- 增益可在接敌时提前开启，也覆盖对线普攻/受压；不借此放宽进攻闪烁。
	local attackingEnemyHero = anchorAttack and attackTarget:IsHero() and not J.IsSuspiciousIllusion(attackTarget)
	local buffContext = J.IsGoingOnSomeone(bot) or J.IsInTeamFight(bot, 1200) or pressure or attackingEnemyHero
	local buffEnemyInRange = false
	local buffEnemyCount = 0
	local buffEnemyDistance = math.huge
	local buffRange = math.min(eRadius, bot:GetAttackRange() + 250)
	for _, enemy in ipairs(enemies) do
		local distance = GetUnitToUnitDistance(bot, enemy)
		if not enemy:IsAttackImmune()
		and ((buffContext and distance <= buffRange) or (anchorAttack and distance <= eRadius)) then
			buffEnemyInRange = true
			buffEnemyCount = buffEnemyCount + 1
			buffEnemyDistance = math.min(buffEnemyDistance, distance)
		end
	end
	local buffCombat = not retreat and canCast and not bot:IsDisarmed()
		and opportunity.allowed and postBurst and buffEnemyInRange and SafeCombat(bot, enemies, true)
	local pendingSupplement = false
	if buffCombat then
		local eReserve = Ready(e) and not bot:HasModifier(E_BUFF) and e:GetManaCost() or 0
		-- 远处英雄只能借枪斗术触及时，须已有枪斗术或本轮有法力紧接开启，避免空开大招。
		local canDeliverR = buffEnemyDistance <= bot:GetAttackRange() + 250 or bot:HasModifier(E_BUFF) or Ready(e)
		if canDeliverR and Ready(r) and not bot:HasModifier(R_BUFF)
		and bot:GetMana() >= r:GetManaCost() + reserve + eReserve then
			if UseCombatAction(r,R_BUFF,false) then return end
			pendingSupplement = true
		end
		-- 先把枪斗术攻速/多目标窗口开出来，月饼的随机正面效果放到后面。
		if Ready(e) and not bot:HasModifier(E_BUFF) and bot:GetMana() >= e:GetManaCost() + reserve then
			if UseCombatAction(e,E_BUFF,false) then return end
			pendingSupplement = true
		end
	end
	-- 后手乳牙之前先补当前值得使用的技能，不因自我沉默错过已经转好的月饼。
	if (attackingHero or (postBurst and buffCombat)) and canCast and Ready(q) and GuaranteedMooncake(bot) then
		local eReserve = Ready(e) and not bot:HasModifier(E_BUFF) and e:GetManaCost() or 0
		if bot:GetMana() >= q:GetManaCost() + reserve + eReserve then
			if UseCombatAction(q,nil,false) then return end
			pendingSupplement = true
		end
	end
	-- 乳牙会沉默自身，必须先确认双增益；团战允许提前开，不强求已有普攻锁定。
	local burstContact = attackingEnemyHero or (anchorAttack and buffEnemyDistance <= eRadius)
	local teamfightBurst = (J.IsInTeamFight(bot, 1200) or buffEnemyCount >= 2)
		and buffEnemyDistance <= eRadius
	if not pendingSupplement and not retreat and not bot:IsDisarmed() and buffEnemyInRange and (teamfightBurst or burstContact)
	and bot:HasModifier(E_BUFF) and bot:HasModifier(R_BUFF)
	and BuffRemaining(bot, E_BUFF) >= 1.0 and BuffRemaining(bot, R_BUFF) >= 1.0
	and not bot:HasModifier(TEETH_BUFF) and SafeCombat(bot, enemies, true) then
		local teeth = Item(bot, 'item_teeth')
		if teeth ~= nil and UseCombatAction(teeth,TEETH_BUFF,true) then return end
	end
	-- 枪斗术仅留给英雄击杀/团战；普通清兵不再消耗其冷却。
	local farmTarget = bot:GetAttackTarget()
	if not retreat and not bot:IsDisarmed() and #enemies == 0 and ValidEnemy(bot, farmTarget) and not farmTarget:IsHero()
	and not farmTarget:IsBuilding() and GetUnitToUnitDistance(bot, farmTarget) <= bot:GetAttackRange() + 50 then
		if canCast and Ready(q) and GuaranteedMooncake(bot)
		and bot:GetMana() >= q:GetManaCost() + reserve then Issue(bot, q); return end
	end
	local redHorse = Item(bot, 'item_horse_red')
	if redHorse ~= nil and #enemies == 0 and not retreat and J.GetHP(bot) < 0.75 then
		Issue(bot, redHorse); return
	end
	if ConsiderNeutralItems ~= nil and ConsiderNeutralItems() then return end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end
