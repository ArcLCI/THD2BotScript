local Combat = require(GetScriptDirectory()..'/THDFuncLib/heroes/seiga/seiga_combat')
local Space = require(GetScriptDirectory()..'/THDFuncLib/heroes/seiga/seiga_space')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Profile = require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
require(GetScriptDirectory()..'/thd2_item_usage')

local rescueItems = {'item_tuzhushen', 'item_qijizhixing', 'item_ghost_balloon'}
local flowerShield = 'modifier_item_flower_umbrella_spellstart_buff'
local healLock = 'modifier_item_hakurei_ticket_feast_buff'

local function UseRescue(bot)
	local best, target, reason, bestScore
	for _, name in ipairs(rescueItems) do
		local item = IsItemAvailable(name)
		if item and item:IsFullyCastable() then
			local desire, ally, why, score = ConsiderItemRescue(item)
			if desire > 0 and ally and (bestScore == nil or score > bestScore) then
				best, target, reason, bestScore = item, ally, why, score
			end
		end
	end
	if best == nil or not UseRescueItem(bot, best, target) then return false end
	if Trace.ENABLED then
		pcall(Trace.FinalSite, bot, best, 'ability_item_usage_grimstroke.lua:rescue', 'Action_UseAbilityOnEntity', target, nil, reason)
	end
	return true
end

local function UseNoTarget(bot, item, reason)
	Actions.Protect(bot, item, 0.15)
	bot:Action_UseAbility(item)
	Actions.NoteIssued(bot, 'ability')
	if Trace.ENABLED then
		pcall(Trace.FinalSite, bot, item, 'ability_item_usage_grimstroke.lua:'..reason, 'Action_UseAbility', nil, nil, reason)
	end
	return true
end

local function ConsiderFlowerUmbrella(bot, item)
	local radius = item:GetSpecialValueInt('aura_radius')
	local attackers = 0
	-- 只计可见且能打到伞内英雄的普攻手，已受阳伞保护的队友不触发。
	for _, enemy in ipairs(J.GetNearbyHeroes(bot, 1599, true, BOT_MODE_NONE)) do
		local ally = enemy:GetAttackTarget()
		if Space.Ally(bot, ally) and not ally:IsInvulnerable() and not ally:HasModifier(flowerShield)
			and GetUnitToUnitDistance(bot, ally) <= radius and not enemy:IsDisarmed() and not enemy:IsStunned()
			and GetUnitToUnitDistance(enemy, ally) <= enemy:GetAttackRange()+120 then
			attackers = attackers+1
			if attackers >= 2 or J.GetHP(ally) <= 0.65 then return true end
		end
	end
	return false
end

local function EnemyNearAlly(bot, ally)
	for _, enemy in ipairs(J.GetNearbyHeroes(bot, 1599, true, BOT_MODE_NONE)) do
		if GetUnitToUnitDistance(enemy, ally) <= 700 then return true end
	end
	return false
end

local function ConsiderTeamHeal(bot, item)
	local radius = math.min(1599, item:GetSpecialValueInt('feast_radius'))
	local allies = J.GetNearbyHeroes(bot, radius, false, BOT_MODE_NONE)
	local heal = item:GetSpecialValueInt('feast_heal_amount')
	local total, recipients = 0, 0
	-- 按实际缺血计算群疗收益，思兼效果尚在的目标本次不会回血。
	for i = 0, #allies do
		local ally = i == 0 and bot or allies[i]
		if (i == 0 or ally ~= bot) and Space.Ally(bot, ally) and not ally:IsInvulnerable()
			and not ally:HasModifier(healLock) and GetUnitToUnitDistance(bot, ally) <= radius then
			local health, maxHealth = ally:GetHealth(), ally:GetMaxHealth()
			local effective = math.min(maxHealth-health, heal+maxHealth*0.1)
			if effective >= 100 then
				if health <= maxHealth*0.40 and EnemyNearAlly(bot, ally) then return true end
				total, recipients = total+effective, recipients+1
				if total >= 400 and recipients >= 2 then return true end
			end
		end
	end
	return false
end

local function UseTeamRescue(bot)
	local heal = IsItemAvailable('item_hakurei_ticket')
	if heal and heal:IsFullyCastable() and ConsiderTeamHeal(bot, heal) then return UseNoTarget(bot, heal, 'team_heal') end
	local umbrella = IsItemAvailable('item_flower_umbrella')
	if umbrella and umbrella:IsFullyCastable() and ConsiderFlowerUmbrella(bot, umbrella) then
		return UseNoTarget(bot, umbrella, 'team_physical_shield')
	end
	return false
end

local function UseDamageProtection(bot)
	local trinity = IsItemAvailable('item_trinity')
	if trinity and not bot:HasModifier('modifier_item_trinity_active_shield') and ConsiderItemShield(trinity) > 0 then
		return UseNoTarget(bot, trinity, 'trinity_shield')
	end
	local jump = IsItemAvailable('item_nb9ball') or IsItemAvailable('item_wanmeitiaoyuezhuangzhi')
	if jump == nil or not jump:IsFullyCastable() or not J.IsSeriouslyRetreating(bot) or bot:IsRooted()
		or Space.NoDisplacement(bot) or bot:HasModifier('modifier_item_morenjingjuan_antiblink') then return false end
	-- 用装备的实际位移上限找向家方向的安全落点，避免把服务端瞄准距离当成跳距。
	local range = jump:GetSpecialValueInt(jump:GetName() == 'item_nb9ball' and 'AbilityCastRange' or 'distance')
	local home = GetShopLocation(bot:GetTeam(), SHOP_HOME)
	local distance = math.min(range-1, GetUnitToLocationDistance(bot, home))
	if distance < 250 then return false end
	local landing = Space.Toward(bot:GetLocation(), home, distance, 0)
	local space = Space.Read(bot)
	if #space.enemies == 0 or not Space.SafePoint(space, landing, 650) then return false end
	Actions.Protect(bot, jump, 0.15)
	bot:Action_UseAbilityOnLocation(jump, landing)
	Actions.NoteIssued(bot, 'ability', nil, landing)
	if Trace.ENABLED then
		pcall(Trace.FinalSite, bot, jump, 'ability_item_usage_grimstroke.lua:retreat_jump', 'Action_UseAbilityOnLocation', landing, nil, 'retreat_jump')
	end
	return true
end

local function UseThirdEyes(bot)
	local eyes = IsItemAvailable('item_third_eyes')
	if eyes == nil then return false end
	-- 心眼用于对线压制，已有减疗或需要走近施法的目标交回原战斗逻辑。
	local desire, target = ConsiderItemXinYan(eyes)
	if desire <= 0 or not Space.Visible(target) or target:HasModifier('modifier_item_third_eyes_debuff')
		or GetUnitToUnitDistance(bot, target) > eyes:GetCastRange() then return false end
	Actions.Protect(bot, eyes, 0.15)
	bot:Action_UseAbilityOnEntity(eyes, target)
	Actions.NoteIssued(bot, 'ability', target)
	if Trace.ENABLED then
		pcall(Trace.FinalSite, bot, eyes, 'ability_item_usage_grimstroke.lua:third_eyes', 'Action_UseAbilityOnEntity', target, nil, 'third_eyes')
	end
	return true
end

local function ConsiderFlute(bot, item)
	local radius = math.min(1599, item:GetSpecialValueInt('effect_radius'))
	local pressured = bot:WasRecentlyDamagedByAnyHero(1.5) and 1 or 0
	for _, ally in ipairs(bot:GetNearbyHeroes(radius, false, BOT_MODE_NONE)) do
		if ally ~= bot and Space.Ally(bot, ally) and not ally:HasModifier('modifier_item_bone_flute_play_buff') then
			local target = ally:GetAttackTarget()
			if ally:WasRecentlyDamagedByAnyHero(1.5) or (J.CanBeAttacked(target) and target:IsHero()
				and target:GetTeam() ~= ally:GetTeam() and GetUnitToUnitDistance(ally, target) <= ally:GetAttackRange()+120) then
				pressured = pressured+1
			end
		end
	end
	return pressured >= 2 or (pressured >= 1 and J.IsRetreating(bot))
end

local function UseUtility(bot)
	local cloak = IsItemAvailable('item_zun_glasses')
	if cloak and ConsiderItemDouPeng(cloak) > 0 then return UseNoTarget(bot, cloak, 'magic_shield') end

	local flute = IsItemAvailable('item_bone_flute')
	if flute and flute:IsFullyCastable() and ConsiderFlute(bot, flute) then return UseNoTarget(bot, flute, 'team_escape') end
	local wings = IsItemAvailable('item_mystia_wings')
	if wings and J.IsRetreating(bot) and ConsiderItemSpeed(wings) > 0 then return UseNoTarget(bot, wings, 'wings_escape') end

	local broom = IsItemAvailable('item_horse_red')
	if broom and broom:IsFullyCastable() and bot:GetHealth()/bot:GetMaxHealth() < 0.8
		and bot:TimeSinceDamagedByAnyHero() >= 2.5 and #bot:GetNearbyHeroes(600, true, BOT_MODE_NONE) == 0 then
		return UseNoTarget(bot, broom, 'recover')
	end
	return false
end

function AbilityUsageThink()
	local bot = GetBot()
	if bot == nil or Combat.RecallProtected(bot) then return end
	-- 紧急中立与TP的既有生命周期先完成，普通资源动作放在救援和作战之后。
	if ConsiderNeutralEmergencyItems(bot, nil, type(ItemUsageThink) ~= 'function') then return end
	if not IsBotAwake(bot, true) or J.CanNotUseAction(bot) then return end
	if not bot:IsSilenced() and Combat.TryRecall(bot) then return end
	local profile = Profile.GetProfile(bot)
	if not bot:IsMuted() then
		if UseRescue(bot) then return end
		if profile == Profile.SUPPORT and UseTeamRescue(bot) then return end
		if profile == Profile.DAMAGE and UseDamageProtection(bot) then return end
	end
	if not bot:IsSilenced() and Combat.TryFight(bot) then return end
	if not bot:IsMuted() then
		if profile == Profile.DAMAGE and UseThirdEyes(bot) then return end
		if UseUtility(bot) then return end
	end
	if ConsiderNeutralItems() then return end
	ConsiderSharedCounterplayItems()
end

