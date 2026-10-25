-- 仅持有本 Bot 已下单火箭的短期信息，不预约队友，不下单或清队列。
local Flight = {}
local rockets = { item_rocket=true, item_rocket_2=true, item_rocket_3=true,
    item_rocket_4=true, item_rocket_5=true }
local function Read(object, method, ...)
    if object == nil then return nil end
    local args = {...}
    local ok, value = pcall(function()
        if object[method] ~= nil then return object[method](object, unpack(args)) end
    end)
    if ok then return value end
end
local function Visible(target)
    return Read(target, 'IsNull') == false and Read(target, 'IsAlive') == true
        and Read(target, 'CanBeSeen') == true
end

function Flight.Prepare(bot, ability, target)
    local name = Read(ability, 'GetName')
    if not rockets[name] or not Visible(target) or Read(target, 'IsHero') ~= true then return nil end
    local duration = Read(ability, 'GetSpecialValueFloat', 'rocket_stun_duration')
    local castPoint = Read(ability, 'GetCastPoint')
    local cooldown = Read(ability, 'GetCooldownTimeRemaining')
    local range = Read(ability, 'GetCastRange')
    if type(duration) ~= 'number' or duration <= 0.1 or type(castPoint) ~= 'number'
        or type(cooldown) ~= 'number' or type(range) ~= 'number' then return nil end
    local ok, distance = pcall(GetUnitToUnitDistance, bot, target)
    -- 不把自行追近的订单当作已经进入可预测的弹道阶段。
    if not ok or distance > range + 25 then return nil end
    local now = DotaTime()
    local travel = distance / 800 -- item_rocket.txt TrackingProjectile MoveSpeed。
    return { ability = ability, name = name, target = target, owner = bot,
        issued = now, cooldown = cooldown, duration = duration,
        impact = now + castPoint + travel, confirmUntil = now + castPoint + 0.35,
        expires = now + math.min(2.5, castPoint + travel + 0.8), seen = false }
end

function Flight.Record(bot, state)
    -- 调用者只在原 Action 返回之后登记，候选评估不会占位。
    if state ~= nil and state.owner == bot then bot.THD_SelfControlFlight = state end
end

function Flight.Blocks(bot, target, candidateDelay, margin)
    local state = bot and bot.THD_SelfControlFlight
    if state == nil then return false end
    local now = DotaTime()
    local function Release(reason)
        bot.THD_SelfControlFlight = nil
        return false, reason
    end
    if state.owner ~= bot or now < state.issued or now > state.expires
        or Read(bot, 'IsAlive') ~= true or not Visible(state.target)
        or Read(state.ability, 'IsNull') ~= false then return Release('expired_or_invalid') end
    if state.target ~= target then return false end

    local projectiles = Read(target, 'GetIncomingTrackingProjectiles')
    local found, impact = false, state.impact
    if type(projectiles) == 'table' then
        for _, projectile in pairs(projectiles) do
            local sameAbility = projectile.ability == state.ability
            local sameCaster = projectile.caster == bot
            if (sameAbility and (sameCaster or projectile.playerid == Read(bot, 'GetPlayerID')))
                or (sameCaster and Read(projectile.ability, 'GetName') == state.name) then
                found = true
                if projectile.location ~= nil then
                    local ok, distance = pcall(GetUnitToLocationDistance, target, projectile.location)
                    if ok then impact = now + distance / 800 end
                end
                break
            end
        end
    end
    if found then state.seen = true
    elseif state.seen and type(projectiles) == 'table' then return Release('projectile_no_longer_visible') end

    local cooldown = Read(state.ability, 'GetCooldownTimeRemaining')
    local confirmed = type(cooldown) == 'number' and cooldown > state.cooldown + 0.01
    if not found and not confirmed and now > state.confirmUntil then return Release('order_unconfirmed') end
    -- 未观察到弹道时只保留短期估计；冷却变化不能当成命中证明。
    if not found and now > state.impact + 0.15 then return Release('estimated_arrival_passed') end
    local remaining = math.max(0, impact + state.duration - now)
    local blocked = remaining > candidateDelay + margin
    return blocked, found and 'self_projectile_visible' or 'self_projectile_estimated', remaining
end

return Flight
