local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
-- 只判定回泉 TP 的使用场景，不下移动指令，也不接管撤退模式。
local TP = {}
local Teleport = require(GetScriptDirectory()..'/THDFuncLib/teleport')

local SAMPLE_MAX_GAP = 1.6
local DAMAGE_QUIET_TIME = 1.25
local CHANNEL_START_MARGIN = 0.4
local ENEMY_APPROACH_RANGE = 1200
local UNSEEN_ENEMY_SPEED = 550
local LAST_SEEN_MEMORY = 4.0

function TP.Reset(bot)
	bot.THD_RetreatTP = nil
end

local function HasApproachingEnemy(bot, channelWindow)
	-- 自定义技能不能按原版英雄槽位推断；保守留出技能距离和完整读条期间的接近距离。
	for _, enemy in pairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
		if enemy ~= nil and not enemy:IsNull() and enemy:CanBeSeen() and enemy:IsAlive() then
			local range = math.max(ENEMY_APPROACH_RANGE, enemy:GetAttackRange() + 200)
			local speed = math.max(UNSEEN_ENEMY_SPEED, enemy:GetCurrentMovementSpeed())
			if GetUnitToUnitDistance(bot, enemy) <= range + speed * channelWindow then
				return true, 'visible_enemy_approaching'
			end
		end
	end

	-- 暂时丢失视野不等于追兵消失；只使用 Bot 可得的最近位置，并扩大不确定范围。
	for _, playerId in pairs(GetTeamPlayers(GetOpposingTeam())) do
		if IsHeroAlive(playerId) then
			for _, seen in pairs(GetHeroLastSeenInfo(playerId) or {}) do
				local age = seen.time_since_seen
				if seen.location ~= nil and age ~= nil and age >= 0 and age <= LAST_SEEN_MEMORY
				and GetUnitToLocationDistance(bot, seen.location)
					<= ENEMY_APPROACH_RANGE + UNSEEN_ENEMY_SPEED * (channelWindow + age) then
					return true, 'recent_enemy_position'
				end
			end
		end
	end
	return false
end

function TP.IsChannelSiteSafe(bot, channelWindow)
	if bot:WasRecentlyDamagedByAnyHero(DAMAGE_QUIET_TIME)
	or bot:WasRecentlyDamagedByTower(2.0)
	or bot:WasRecentlyDamagedByCreep(DAMAGE_QUIET_TIME) then
		return false, 'recent_damage'
	end

	-- 尚未落地的敌方/不明弹道不能靠“血量够扛”放行，技能弹道也可能直接打断 TP。
	for _, projectile in pairs(bot:GetIncomingTrackingProjectiles()) do
		local caster = projectile.caster
		if caster == nil or caster:IsNull() or not caster:CanBeSeen()
		or caster:GetTeam() ~= bot:GetTeam() then return false, 'incoming_tracking_projectile' end
	end

	for _, tower in pairs(bot:GetNearbyTowers(1599, true)) do
		if tower:CanBeSeen() and tower:IsAlive()
		and (tower:GetAttackTarget() == bot
			or GetUnitToUnitDistance(bot, tower) <= tower:GetAttackRange() + 200) then
			return false, 'tower_pressure'
		end
	end
	for _, creep in pairs(bot:GetNearbyCreeps(1400, true)) do
		if creep:CanBeSeen() and creep:IsAlive() and creep:GetAttackTarget() == bot
		and GetUnitToUnitDistance(bot, creep)
			<= creep:GetAttackRange() + creep:GetCurrentMovementSpeed() * channelWindow + 150 then
			return false, 'creep_pursuit'
		end
	end

	local approaching, reason = HasApproachingEnemy(bot, channelWindow)
	return not approaching, reason
end

function TP.Consider(bot, item, isRetreating, minTPDistance)
	if not isRetreating or not bot:IsAlive() then
		TP.Reset(bot)
		return nil, 'not_retreating_or_dead'
	end

	local now = DotaTime()
	local state = bot.THD_RetreatTP
	if state == nil or now < state.lastCheck or now - state.lastCheck > SAMPLE_MAX_GAP then
		state = {retreatSince = now, lastCheck = now, lastHealth = bot:GetHealth()}
		bot.THD_RetreatTP = state
	end
	state.lastCheck = now
	local health = bot:GetHealth()
	if health < state.lastHealth then state.healthLossAt = now end
	state.lastHealth = health

	local hp = health / math.max(1, bot:GetMaxHealth())
	local mp = bot:GetMaxMana() > 0 and bot:GetMana() / bot:GetMaxMana() or 1
	local distance = bot:DistanceFromFountain()
	-- 回泉与支援共用TP基础时长，发单前getter非正值不再一律拒绝。
	local channelTime = Teleport.ChannelTime(item)
	local channelWindow = channelTime + item:GetCastPoint() + CHANNEL_START_MARGIN
	local walkTime = distance / math.max(1, bot:GetCurrentMovementSpeed())
	-- 仅拆出拒绝原因；比较顺序、数值及三类场景门槛保持原样。
	local rejection
	if channelTime <= 0 then rejection = 'no_channel_time'
	elseif distance <= 3000 then rejection = 'near_fountain'
	elseif walkTime <= channelWindow + 4.0 then rejection = 'walking_is_close'
	elseif hp > 0.5 or (hp > 0.45 and mp > 0.12) then rejection = 'resources_above_threshold'
	elseif state.healthLossAt ~= nil and now - state.healthLossAt < DAMAGE_QUIET_TIME then rejection = 'recent_health_loss'
	else
		local safe, reason = TP.IsChannelSiteSafe(bot, channelWindow)
		if not safe then rejection = reason end
	end
	if rejection ~= nil then
		state.safeSince = nil
		return nil, rejection
	end

	if state.safeSince == nil then state.safeSince = now end
	local retreatAge = now - state.retreatSince
	local safeAge = now - state.safeSince
	local recentFight = bot:WasRecentlyDamagedByAnyHero(10.0)

	-- 危急撤离仍要求真正拉开距离、停止受击和持续安全，绝不按敌人数放宽血线。
	if hp <= 0.22 and recentFight and retreatAge >= 1.5 and safeAge >= 0.6 then
		return 'retreat_tp_separated_critical'
	end

	-- 战后脱离：短暂战术后撤不直接回泉，先确认脱战且仍有恢复需要。
	if hp <= 0.45 and recentFight and not bot:WasRecentlyDamagedByAnyHero(3.0)
	and distance > minTPDistance - 600 and retreatAge >= 3.0 and safeAge >= 1.25 then
		return 'retreat_tp_disengaged'
	end

	-- 日常补给：残血或血蓝双低、远离泉水且已脱战；快速回血能解决时继续原任务。
	local hpAfterRegen = (health + math.max(0, bot:GetHealthRegen()) * 10.0)
		/ math.max(1, bot:GetMaxHealth())
	local needsRecovery = (hp <= 0.3 and hpAfterRegen < 0.45) or (hp <= 0.5 and mp <= 0.12)
	if needsRecovery and not bot:WasRecentlyDamagedByAnyHero(6.0)
	and not bot:WasRecentlyDamagedByTower(4.0) and not bot:WasRecentlyDamagedByCreep(2.0)
	and distance > minTPDistance and retreatAge >= 3.0 and safeAge >= 1.5 then
		return 'retreat_tp_recovery'
	end
	return nil, 'scenario_or_safe_window_not_ready'
end

return TP
