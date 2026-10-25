-- 仅观察本Bot投石的短期生命周期；不持模式、不下单、不预约队友。
local Flight = {}
local W, SLOW = 'ability_thdots_kasen02', 'modifier_thdots_kasen02_slow'

local function Read(object, method, ...)
	if object == nil then return nil end
	local args = {...}
	local ok, value = pcall(function()
		if object[method] ~= nil then return object[method](object, unpack(args)) end
	end)
	if ok then return value end
end

local function Number(value)
	return type(value) == 'number' and value == value and value >= 0 and value < math.huge
end

local function Visible(unit)
	return Read(unit, 'IsNull') == false and Read(unit, 'IsAlive') == true and Read(unit, 'CanBeSeen') == true
end

local function Distance(a, b)
	if a == nil or b == nil then return nil end
	local ok, value = pcall(function() return math.sqrt((a.x-b.x)^2 + (a.y-b.y)^2) end)
	if ok and Number(value) then return value end
end

local function OwnAbility(source, bot, ability)
	return source ~= nil and (source == ability
		or (Read(source, 'GetName') == W and Read(source, 'GetCaster') == bot))
end

local function SlowSnapshot(target, bot, ability, now)
	local present = Read(target, 'HasModifier', SLOW)
	if present == false then return {known=true, present=false} end
	if present ~= true then return {known=false} end
	local index = Read(target, 'GetModifierByName', SLOW)
	if not Number(index) then return {known=false} end
	local source = Read(target, 'GetModifierSourceAbility', index)
	local remaining = Read(target, 'GetModifierRemainingDuration', index)
	if source == nil or not Number(remaining) then return {known=false} end
	return {known=true, present=true, own=OwnAbility(source, bot, ability), remaining=remaining, ends=now+remaining}
end

local function Log(bot, state, event, reason, detail)
	if state.log == nil then return end
	state.logged = state.logged or {}
	local key = event..':'..reason
	if state.logged[key] then return end
	state.logged[key] = true
	pcall(state.log, bot, event, reason, W, {}, 'target='..tostring(state.targetID)..(detail and (' '..detail) or ''))
end

local function Release(bot, state, reason, detail)
	Log(bot, state, 'w_flight_release', reason, detail)
	if bot.THD_KasenWFlight == state then bot.THD_KasenWFlight = nil end
	return nil
end

function Flight.Prepare(bot, ability, target)
	if bot ~= GetBot() or Read(ability, 'GetName') ~= W or not Visible(target)
	or Read(target, 'IsHero') ~= true or Read(target, 'IsMagicImmune') ~= false then return nil end
	local duration = Read(ability, 'GetSpecialValueFloat', 'stun_duration')
	local castPoint, cooldown = Read(ability, 'GetCastPoint'), Read(ability, 'GetCooldownTimeRemaining')
	local range = Read(ability, 'GetCastRange')
	local distance = Distance(Read(bot, 'GetLocation'), Read(target, 'GetLocation'))
	if not Number(duration) or duration <= 0.1 or not Number(castPoint) or not Number(cooldown)
	or not Number(range) or distance == nil or distance > range+25 then return nil end
	local now, travel = DotaTime(), distance/1200 -- OnKasen02SpellStart的iMoveSpeed。
	local talent = Read(bot, 'GetAbilityByName', 'special_bonus_unique_kasen_4')
	local talentLevel = Read(talent, 'GetLevel')
	local radius = Read(ability, 'GetSpecialValueFloat', 'radius')
	return {owner=bot, ability=ability, target=target, targetID=Read(target, 'GetPlayerID'),
		issued=now, cooldown=cooldown, duration=duration, impact=now+castPoint+travel,
		confirmUntil=now+castPoint+0.35, expires=now+math.min(2.5,castPoint+travel+0.9),
		group=Number(talentLevel) and talentLevel > 0,
		radius=Number(radius) and radius or 0, baseline=SlowSnapshot(target,bot,ability,now)}
end

function Flight.Record(bot, state, logger)
	-- 只在原Action返回之后登记；订单本身不等于已产生弹道或已命中。
	if state == nil or state.owner ~= bot then return end
	if bot.THD_KasenWFlight ~= nil then Release(bot, bot.THD_KasenWFlight, 'new_w_order') end
	state.log = logger
	bot.THD_KasenWFlight = state
	Log(bot,state,'w_flight_order','action_returned_not_hit')
end

function Flight.Update(bot)
	local state = bot and bot.THD_KasenWFlight
	if state == nil then return nil end
	local now = DotaTime()
	if state.owner ~= bot or Read(bot,'IsAlive') ~= true or now < state.issued then return Release(bot,state,'owner_or_clock_invalid') end
	if now > state.expires then return Release(bot,state,'ttl_expired') end
	if not Visible(state.target) or Read(state.target,'IsInvulnerable') ~= false
	or Read(state.target,'IsMagicImmune') ~= false then return Release(bot,state,'target_unavailable') end
	if Read(state.ability,'IsNull') ~= false then return Release(bot,state,'ability_invalid') end
	-- 已下单后最多0.05秒观察一次同一目标，不增加全图扫描或常驻计时器。
	if now < (state.nextObserve or -90) then return state end
	state.nextObserve = now+0.05
	local slow = SlowSnapshot(state.target,bot,state.ability,now)
	local before = state.baseline
	if slow.known and slow.own and slow.remaining > 0 and before.known
	and (not before.present or (before.own and slow.remaining > before.remaining+0.10)) then
		-- 通用stun以nil ability添加，不能归因；只确认来源匹配且新出现/刷新的W减速效果。
		-- 已有减速只认剩余时间确实增加，避免接口取整造成伪刷新。
		Log(bot,state,'w_effect_observed','own_w_slow',string.format('slow_remaining=%.3f w_stun_source=unavailable',slow.remaining))
		return Release(bot,state,'effect_handoff_to_live_control')
	end
	local projectiles = Read(state.target,'GetIncomingTrackingProjectiles')
	local found = false
	if type(projectiles) == 'table' then
		for _, projectile in pairs(projectiles) do
			if projectile.is_attack ~= true and projectile.caster == bot
			and OwnAbility(projectile.ability,bot,state.ability) then
				found = true
				local distance = Distance(Read(state.target,'GetLocation'),projectile.location)
				if distance ~= nil then state.impact = now+distance/1200 end
				break
			end
		end
	end
	if found then
		state.seen = true
		Log(bot,state,'w_projectile_seen','own_w_projectile',string.format('eta=%.3f',math.max(0,state.impact-now)))
	elseif state.seen and type(projectiles) == 'table' then
		-- 消失可以来自闪避/格挡等，不能据此宣称命中，立即交回实际控制状态。
		return Release(bot,state,'projectile_gone_effect_unconfirmed')
	end
	local cooldown = Read(state.ability,'GetCooldownTimeRemaining')
	local castConfirmed = Number(cooldown) and cooldown > state.cooldown+0.01
	if not found and not castConfirmed and now > state.confirmUntil then return Release(bot,state,'order_unconfirmed') end
	if not found and now > state.impact+0.15 then return Release(bot,state,'estimated_arrival_passed') end
	return state
end

function Flight.Advice(bot, target, delay, margin)
	local state = Flight.Update(bot)
	if state == nil or not Visible(target) then return nil end
	local now = DotaTime()
	local travel = math.max(0,state.impact-now)
	if target ~= state.target then
		-- 群晕天赋只保守覆盖短期外推仍在内圈的可见目标，边缘敌人保留新增控制机会。
		if not state.group or travel > 0.6 then return nil end
		local center = Read(state.target,'GetExtrapolatedLocation',travel)
		local point = Read(target,'GetExtrapolatedLocation',travel)
		local distance = Distance(center,point)
		if distance == nil or distance > math.max(0,state.radius-50) then return nil end
	end
	-- 未来眩晕仅是估计；弹道/效果一旦消失便由Update释放，不锁满预估眩晕时长。
	local remaining = travel+state.duration
	local recheck = math.max(0,remaining-delay-margin)
	if recheck <= 0 then return nil end
	return {decision='DEFER',reason=state.seen and 'own_w_projectile_seen' or 'own_w_projectile_estimated',
		recheckAfter=recheck,remaining=remaining}
end

return Flight
