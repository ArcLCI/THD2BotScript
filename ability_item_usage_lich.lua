local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Position = require(GetScriptDirectory()..'/THDFuncLib/heroes/koakuma/koakuma_position')
require(GetScriptDirectory()..'/thd2_item_usage')

local lastRangeKey = nil

local function Value(ability, key)
	return ability ~= nil and ability:GetSpecialValueFloat(key) or 0
end

local function Talent(bot, name)
	local ability = bot:GetAbilityByName(name)
	return ability ~= nil and ability:GetLevel() > 0 and Value(ability, 'value') or 0
end

local function Ready(ability)
	return ability ~= nil and ability:GetLevel() > 0 and ability:IsFullyCastable()
end

local function Valid(bot, target)
	return IsValid(target) and target:GetTeam() ~= bot:GetTeam()
		and IsValidCastTarget(target, false, false)
end

local function Range(ability)
	-- 2019参考未定义动态射程是否已计入；直接采用API值，不重复手工加天赋/装备。
	return ability ~= nil and math.max(0, ability:GetCastRange()) or 0
end

local function Cast(bot, ability, target, location, reason, locationRange)
	if ability == nil or not ability:IsFullyCastable() or J.CanNotUseAction(bot) then return false end
	if ability:IsItem() then
		if bot:IsMuted() then return false end
	elseif bot:IsSilenced() or ability:GetLevel() <= 0 then return false end
	if target ~= nil and (not Valid(bot, target)
		or GetUnitToUnitDistance(bot, target) > Range(ability)) then return false end
	-- 跳跃已按真实基础距离验算，避免服务端GetCastRange为0时再次拒绝合法落点。
	if location ~= nil and GetUnitToLocationDistance(bot, location) > (locationRange or Range(ability)) then return false end
	local action = 'Action_UseAbility'
	if target ~= nil then
		action = 'Action_UseAbilityOnEntity'
		bot:Action_UseAbilityOnEntity(ability, target)
	elseif location ~= nil then
		action = 'Action_UseAbilityOnLocation'
		bot:Action_UseAbilityOnLocation(ability, location)
	else
		bot:Action_UseAbility(ability)
	end
	-- 只保护已发单的启动/真实前摇；R增益和火球飞行不持有动作锁。
	Actions.Protect(bot, ability, math.max(0.15, ability:GetCastPoint() + 0.1))
	Actions.NoteIssued(bot, 'ability', target, location)
	Position.OnCast(bot)
	if Trace.ENABLED then pcall(Trace.FinalSite, bot, ability,
		'ability_item_usage_lich.lua:Cast', action, target or location, nil, reason) end
	if ability:GetName() == 'ability_thdots_koakuma04' then
		print('[KoakumaR1] order=R reason='..reason)
	end
	return true
end

local function Snapshot(bot, q, w, e, r)
	local c = {bot=bot, q=q, w=w, e=e, r=r, heroes={}, units={}, pressures=0}
	c.mode = bot:GetActiveMode()
	c.retreat = J.IsRetreating(bot)
	c.critical = J.IsSeriouslyRetreating(bot)
	c.laning = c.mode == BOT_MODE_LANING
	c.pushing = J.IsPushing(bot)
	c.preferred = J.GetProperTarget(bot)
	c.going = J.IsGoingOnSomeone(bot)
	c.mana = bot:GetMana()
	-- 天生技能与Bot回蓝支撑持续施法，只留四分之一W费用作短暂缓冲。
	c.reserve = 0.25 * (w ~= nil and w:GetLevel() > 0 and w:GetManaCost() or 0)
	c.bounce = e ~= nil and e:GetLevel() > 0 and Value(q, 'range') or 0
	c.empowered = bot:HasModifier('modifier_thdots_koakuma03')
	c.rActive = bot:HasModifier('modifier_koakuma04')
	c.engaged = c.going
	-- 站位短任务切入ROAM后仍保留真实团战上下文与安全首跳目标。
	c.position = Position.GetAdvice(bot)
	if c.position.active then
		c.engaged = true
		if Valid(bot, c.position.target) then c.preferred = c.position.target end
	end
	for _, enemy in ipairs(CachedGetNearbyHeroes(bot, 1599, true, BOT_MODE_NONE)) do
		if Valid(bot, enemy) then
			c.units[#c.units+1] = enemy
			if IsEnemyHeroCandidate(enemy, bot) then
				c.heroes[#c.heroes+1] = enemy
				if enemy:GetAttackTarget() == bot or bot:WasRecentlyDamagedByHero(enemy, 2) then
					c.pressures = c.pressures + 1
					c.engaged = true
				end
				-- 不反查敌方受伤记录；以自身当前攻击接触保留主动接战信号。
				if bot:GetAttackTarget() == enemy
					and GetUnitToUnitDistance(bot, enemy) <= bot:GetAttackRange() + 200 then c.engaged = true end
			end
		end
	end
	-- 一轮只取一份局部候选，限制兵群评分规模，不预测引擎无序选敌的准确次序。
	if Ready(q) or Ready(w) then
		local count = 0
		for _, creep in ipairs(bot:GetNearbyCreeps(1599, true)) do
			if Valid(bot, creep) then
				c.units[#c.units+1] = creep
				count = count + 1
				if count >= 24 then break end
			end
		end
	end
	return c
end

local function Damage(c, ability, target)
	-- 真澄之镜只阻挡伤害，不阻挡W减速；仅在伤害估计处处理破魔穿盾。
	if SafeHasModifier(target, 'modifier_item_green_dam_barrier')
	and not c.bot:HasModifier('modifier_item_pomojinlingli') then return 0 end
	local factor = Value(ability, 'damage_bonus_percent')
	if ability == c.w then factor = factor + 0.25 * Talent(c.bot, 'special_bonus_unique_koakuma_5') end
	local raw = Value(ability, 'damage') + c.bot:GetAttributeValue(ATTRIBUTE_INTELLECT) * factor
	if c.rActive then raw = raw * (1 + Value(c.r, 'bonus_damage') / 100) end
	if ability == c.q then raw = raw + Talent(c.bot, 'special_bonus_unique_koakuma_4') end
	return target:GetActualIncomingDamage(raw * (1 + c.bot:GetSpellAmp()), DAMAGE_TYPE_MAGICAL)
end

local function InitialTarget(c, ability, target)
	return Ready(ability) and Valid(c.bot, target)
		and GetUnitToUnitDistance(c.bot, target) <= Range(ability)
		and not SafeHasModifier(target, 'modifier_item_sphere_target')
		and (ability ~= c.q or not SafeHasModifier(target, 'modifier_item_green_dam_barrier')
			or c.bot:HasModifier('modifier_item_pomojinlingli'))
end

local function Kill(c)
	if c.bot:IsSilenced() then return false end
	for _, ability in ipairs({c.q, c.w}) do
		for _, enemy in ipairs(c.heroes) do
			-- 斩杀只记可靠首跳，回弹与溅射只能作为普通选敌收益。
			if InitialTarget(c, ability, enemy) and Damage(c, ability, enemy) >= enemy:GetHealth() + 15 then
				if Cast(c.bot, ability, enemy, nil, 'direct_kill') then return true end
			end
		end
	end
	return false
end

local function SlowState(enemy)
	local index = enemy:GetModifierByName('modifier_koakuma02_debuff')
	if index < 0 then return 0, 0 end
	return enemy:GetModifierRemainingDuration(index), enemy:GetModifierStackCount(index)
end

local function Peel(c)
	if not c.retreat or c.bot:IsSilenced() or not Ready(c.w) then return false end
	local target, score = nil, -math.huge
	for _, enemy in ipairs(c.heroes) do
		if InitialTarget(c, c.w, enemy)
		and (enemy:GetAttackTarget() == c.bot or c.bot:WasRecentlyDamagedByHero(enemy, 2)
			or J.IsChasingTarget(enemy, c.bot)) then
			local s = 1000 - GetUnitToUnitDistance(c.bot, enemy)
			if s > score then target, score = enemy, s end
		end
	end
	return target ~= nil and Cast(c.bot, c.w, target, nil, 'retreat_slow')
end

local function HeroShot(c, ability)
	if not Ready(ability) then return nil end
	local best, bestScore = nil, -math.huge
	-- 非推线时Q直接消耗英雄，不把小兵作为弹射首跳而顺带清线；W选敌保持原样。
	local candidates = ability == c.q and not c.pushing and c.heroes or c.units
	for _, unit in ipairs(candidates) do
		if InitialTarget(c, ability, unit) and Position.CanCast(c.bot, unit) then
			local hero = IsEnemyHeroCandidate(unit, c.bot)
			local score = hero and 100 or 0
			local reachesHero = hero
			if c.bounce > 0 then
				for _, enemy in ipairs(c.heroes) do
					if enemy ~= unit and GetUnitToUnitDistance(unit, enemy) <= c.bounce then
						reachesHero = true
						score = score + 20
					end
				end
				if GetUnitToUnitDistance(c.bot, unit) <= c.bounce then score = score + 8 end
			end
			if unit == c.preferred then score = score + 30 end
			if c.rActive then
				for _, enemy in ipairs(c.heroes) do
					if enemy ~= unit and GetUnitToUnitDistance(unit, enemy) <= Value(c.r, 'radius') then
						score = score + 15
					end
				end
			end
			score = score - GetUnitToUnitDistance(c.bot, unit) / 1000
			if reachesHero and score > bestScore then best, bestScore = unit, score end
		end
	end
	return best
end

local function Silence(c, interruptOnly)
	local item = IsItemAvailable('item_pomojinlingli')
	if item == nil or c.bot:IsMuted() or not item:IsFullyCastable() then return false end
	local desire, target, reason = ConsiderItemCounterplay(item, {
		interruptOnly=interruptOnly, offensive=not interruptOnly and c.engaged,
		preferredTarget=c.preferred, retreatOnly=not interruptOnly and c.retreat,
	})
	return desire > 0 and target ~= nil and Cast(c.bot, item, target, nil, reason or 'silence')
end

local function Doll(c, retreatOnly)
	local item = IsItemAvailable('item_zaiezhizhurenxing') or IsItemAvailable('item_jiao_shou')
	if item == nil or c.bot:IsMuted() or not item:IsFullyCastable() then return false end
	for _, enemy in ipairs(c.heroes) do
		local pursuer = enemy:GetAttackTarget() == c.bot or c.bot:WasRecentlyDamagedByHero(enemy, 2)
			or J.IsChasingTarget(enemy, c.bot)
		if GetUnitToUnitDistance(c.bot, enemy) <= Range(item)
		and ((retreatOnly and pursuer) or (not retreatOnly and c.engaged))
		and not SafeHasModifier(enemy, 'modifier_item_zaiezhizhurenxing_play_debuff')
		and not SafeHasModifier(enemy, 'modifier_item_jiao_shou_play_debuff') then
			return Cast(c.bot, item, nil, enemy:GetLocation(), retreatOnly and 'retreat_doll' or 'combat_doll')
		end
	end
	return false
end

local function Shield(c)
	local item = IsItemAvailable('item_trinity') or IsItemAvailable('item_esdw')
	if item == nil or c.bot:IsMuted() or not item:IsFullyCastable() or #c.heroes == 0
		or c.bot:HasModifier('modifier_item_trinity_active_shield')
		or c.bot:HasModifier('modifier_item_esdw_active_shield') then return false end
	-- 沿用共享护盾判断，补充施法交战中已受压的低血量窗口。
	if ConsiderItemShield(item) <= 0 and not (c.pressures > 0 and GetHP(c.bot) < 0.65) then return false end
	return Cast(c.bot, item, nil, nil, 'survival_shield')
end

local function EscapeJump(c)
	if not (c.retreat or c.critical) or #c.heroes == 0 or c.bot:IsMuted() or c.bot:IsRooted()
		or (not c.critical and c.pressures == 0)
		or IsYugi04NoDisplacementActive(c.bot)
		or c.bot:HasModifier('modifier_item_morenjingjuan_antiblink') then return false end
	local item = IsItemAvailable('item_nb9ball') or IsItemAvailable('item_wanmeitiaoyuezhuangzhi')
	if item == nil or not item:IsFullyCastable() then return false end
	-- 升级跳的服务端查询射程可为99999；用实际基础距离保守判断，不借此远跳。
	local range = Value(item, item:GetName() == 'item_nb9ball' and 'AbilityCastRange' or 'distance')
	local home = GetShopLocation(c.bot:GetTeam(), SHOP_HOME)
	local homeDistance = GetUnitToLocationDistance(c.bot, home)
	if range <= 0 or homeDistance <= range then return false end
	-- 本入口只计算朝家的有限跳点，不调用带追杀分支的共享跳跃评估。
	local location = c.bot:GetLocation() + (home - c.bot:GetLocation()) * ((range - 1) / homeDistance)
	if not IsLocationPassable(location) then return false end
	-- 落点必须拉开身边可见敌人；失败后让W/人形继续处理。
	for _, enemy in ipairs(c.heroes) do
		local distance = GetUnitToUnitDistance(c.bot, enemy)
		if distance < 900 and GetUnitToLocationDistance(enemy, location) < distance + 100 then return false end
	end
	return Cast(c.bot, item, nil, location, 'retreat_jump', range)
end

local function Combat(c)
	if c.bot:IsSilenced() or c.retreat then return false end
	local harass = not c.engaged and c.laning and GetHP(c.bot) >= 0.5 and not c.critical
	if not c.engaged and not harass then return false end
	local qTarget, wTarget = HeroShot(c, c.q), HeroShot(c, c.w)
	-- 已有合法施法机会先交给技能入口，不让普通站位候选反复抢占它。
	Position.NoteSpellOpportunity(c.bot, (qTarget~=nil and c.mana-c.q:GetManaCost()>=c.reserve)
		or (wTarget~=nil and c.mana-c.w:GetManaCost()>=c.reserve))
	local reserveW = c.reserve
	-- 对线逐技能算蓝，统一只留少量W预算，避免高回蓝英雄握着技能不用。
	if harass then
		if qTarget ~= nil and c.mana - c.q:GetManaCost() < reserveW then qTarget = nil end
		if wTarget ~= nil and c.mana - c.w:GetManaCost() < reserveW then wTarget = nil end
	end
	-- R被拒绝时照常使用Q/W，不把可用的大招当作小技能的禁用条件。
	if c.engaged and Ready(c.r) and not c.rActive and GetHP(c.bot) >= 0.6
	and not c.critical and c.pressures < 2 and c.position.safeForCast ~= false
	and (qTarget ~= nil or wTarget ~= nil) then
		if Cast(c.bot, c.r, nil, nil, 'safe_spell_window') then return true end
	end
	-- 平稳对线先用主升Q压血，Q冷却或预算不足时仍主动考虑W。
	if harass and qTarget ~= nil and Damage(c, c.q, qTarget) > 0 then
		if Cast(c.bot, c.q, qTarget, nil, 'lane_q_harass') then return true end
	end
	if wTarget ~= nil and IsEnemyHeroCandidate(wTarget, c.bot) then
		local remaining, stacks = SlowState(wTarget)
		if remaining < 0.8 or (stacks < 3 and wTarget:GetAttackTarget() ~= nil) then
			if Cast(c.bot, c.w, wTarget, nil, harass and 'lane_w_harass'
				or c.empowered and 'empowered_slow' or 'control_target') then return true end
		end
	end
	if qTarget ~= nil and c.mana - c.q:GetManaCost() >= reserveW then
		if Cast(c.bot, c.q, qTarget, nil, c.empowered and 'empowered_damage' or 'combat_damage') then return true end
	end
	-- 控制覆盖足够时仍允许W补伤害；不能造成伤害时不为回退分支重复刷新减速。
	return wTarget ~= nil and Damage(c, c.w, wTarget) > 0
		and Cast(c.bot, c.w, wTarget, nil, harass and 'lane_w_damage' or 'combat_slow_damage')
end

local function SpellPositionJump(c)
	if not c.going or c.retreat or c.critical or c.pressures > 0 or GetHP(c.bot) < 0.65
		or c.bot:WasRecentlyDamagedByAnyHero(2)
		or c.bot:IsSilenced() or c.bot:IsMuted() or c.bot:IsRooted()
		or IsYugi04NoDisplacementActive(c.bot)
		or c.bot:HasModifier('modifier_item_morenjingjuan_antiblink') then return false end
	local item = IsItemAvailable('item_nb9ball')
	local target = c.preferred
	if item == nil or not item:IsFullyCastable() or not Valid(c.bot, target)
		or not IsEnemyHeroCandidate(target, c.bot)
		or SafeHasModifier(target, 'modifier_item_sphere_target') then return false end
	-- 必须有可立即支付的后续技能；用Q/W实际射程决定站位，不为跳跃贴脸。
	local spellRange = 0
	for _, ability in ipairs({c.q, c.w}) do
		if Ready(ability) and c.mana - ability:GetManaCost() >= c.reserve
			and (ability == c.w or Damage(c, ability, target) > 0) then
			spellRange = math.max(spellRange, Range(ability))
		end
	end
	local distance = GetUnitToUnitDistance(c.bot, target)
	local standOff = math.max(550, spellRange - 100)
	local step = distance - standOff
	local jumpRange = Value(item, 'AbilityCastRange')
	if standOff >= spellRange or distance <= spellRange or step < 150 or step > jumpRange - 1 then return false end
	local location = c.bot:GetLocation() + (target:GetLocation() - c.bot:GetLocation()) * (step / distance)
	if not IsLocationVisible(location) or not IsLocationPassable(location) then return false end
	-- 与步行纠偏使用同一可见威胁/友军掩护快照，跳进射程后也不越过接战线。
	if not Position.SafePoint(c.bot, location) then return false end
	-- 候选落点可能超出自身附近查询半径，只在跳跃候选成立时检查可见英雄和建筑。
	local enemies = 0
	for _, enemy in ipairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
		if IsValid(enemy) then
			local gap = GetUnitToLocationDistance(enemy, location)
			if gap < 500 then return false end
			if gap <= 900 then enemies = enemies + 1 end
		end
	end
	if enemies > 2 then return false end
	if enemies > 1 then
		local allies = 1
		for _, ally in ipairs(UnitScan.Units(UNIT_LIST_ALLIED_HEROES)) do
			if ally ~= c.bot and IsValid(ally) and not ally:IsIllusion()
				and GetUnitToLocationDistance(ally, location) <= 900 then allies = allies + 1 end
		end
		if enemies > allies then return false end
	end
	for _, tower in ipairs(UnitScan.Units(UNIT_LIST_ENEMY_BUILDINGS)) do
		if tower ~= nil and not tower:IsNull() and tower:IsAlive() and tower:IsTower()
			and GetUnitToLocationDistance(tower, location) <= tower:GetAttackRange() + 150 then return false end
	end
	-- 一次即时跳跃后重新评估Q/W，不新增追人移动或跨帧施法队列。
	local issued = Cast(c.bot, item, nil, location, 'spell_range_jump', jumpRange)
	-- 跳跃已接管位置调整，释放旧步行目标；保留Cast建立的真实施法保护。
	if issued and c.position.active then Position.End(c.bot, nil, 'spell_range_jump') end
	return issued
end

local function Farm(c)
	if c.retreat or c.critical or c.bot:IsSilenced() or not Ready(c.q)
		or c.mana - c.q:GetManaCost() < c.reserve then return false end
	-- 清线Q只交给推线模式；打钱模式仅保留中立野怪，不在对线/守塔时主动推兵。
	if not c.pushing and c.mode ~= BOT_MODE_FARM then return false end
	for _, enemy in ipairs(c.heroes) do
		if GetUnitToUnitDistance(c.bot, enemy) < Range(c.q) + 200 then return false end
	end
	local neutrals = {}
	for _, unit in ipairs(c.bot:GetNearbyNeutralCreeps(math.min(1599, Range(c.q)))) do neutrals[unit] = true end
	local best, bestScore = nil, -math.huge
	for _, unit in ipairs(c.units) do
		if not unit:IsHero() and (c.pushing or neutrals[unit]) and InitialTarget(c, c.q, unit) then
			local count = 1
			if c.bounce > 0 then
				for _, other in ipairs(c.units) do
					if other ~= unit and not other:IsHero() and GetUnitToUnitDistance(unit, other) <= c.bounce then
						count = count + 1
					end
				end
			end
			local kill = Damage(c, c.q, unit) >= unit:GetHealth() + 10
			if count >= 3 or (neutrals[unit] and unit:GetMaxHealth() >= 700) then
				local score = count * 10 + (kill and 5 or 0) + (neutrals[unit] and unit:GetMaxHealth()/1000 or 0)
				if score > bestScore then best, bestScore = unit, score end
			end
		end
	end
	return best ~= nil and Cast(c.bot, c.q, best, nil, c.pushing and 'push_q_wave' or 'farm_neutral_q')
end

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
	local bot = GetBot()
	-- 建议发布本身不发动作，受保护前摇期间也能让过期原生追击建议及时退出。
	if bot ~= nil then Position.Update(bot) end
	-- 保护检查先于共享资源、物品和中立入口，避免其它入口覆盖已提交的施法。
	if bot == nil or not bot:IsAlive() or bot:IsIllusion() or J.CanNotUseAction(bot) then return end
	if not IsBotAwake(bot) then return end
	local c = Snapshot(bot, bot:GetAbilityByName('ability_thdots_koakuma01'),
		bot:GetAbilityByName('ability_thdots_koakuma02'), bot:GetAbilityByName('ability_thdots_koakuma03'),
		bot:GetAbilityByName('ability_thdots_koakuma04'))
	-- 只在射程/天赋/装备状态变化时留样，供新局确认GetCastRange是否已含动态修正。
	local rangeKey = Range(c.q)..':'..Range(c.w)..':'..Talent(bot, 'special_bonus_cast_range_150')
		..':'..tostring(bot:HasModifier('modifier_item_pomojinlingli'))..':'..c.bounce
	if rangeKey ~= lastRangeKey then
		lastRangeKey = rangeKey
		print('[KoakumaR1] range q:w:talent:pomo:bounce='..rangeKey)
	end
	if Silence(c, true) or Shield(c) or EscapeJump(c) or Peel(c) or (c.retreat and Doll(c, true)) or Kill(c) then return end
	if c.engaged and Silence(c, false) then return end
	if not c.retreat and Doll(c, false) then return end
	if Combat(c) or SpellPositionJump(c) or Farm(c) then return end
	if ConsiderSharedCounterplayItems() then return end
	-- 无更高优先级英雄动作时才考虑中立物品，调用后不再提交其它命令。
	if ConsiderNeutralItems() then return end
end
