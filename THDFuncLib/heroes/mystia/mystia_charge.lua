local Charge = {}
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local buff = 'modifier_item_yuetufensuijvren_buff'

-- 先取得 ROAM 的短时动作归属，再让物品自己下追击令；命中后立即释放。
function Charge.Request(bot, item, target)
    bot.THD_MystiaCharge = {item=item, target=target, deadline=DotaTime()+0.45}
    return true
end

function Charge.Active(bot)
    local state = bot and bot.THD_MystiaCharge
    if not state then return false end
    local target = state.target
    if bot:IsAlive() and DotaTime() < state.deadline and not target:IsNull()
        and target:CanBeSeen() and target:IsAlive() and not target:IsInvulnerable()
        and not target:IsAttackImmune() and not bot:IsStunned() and not bot:IsHexed()
        and not (bot:GetHealth() < bot:GetMaxHealth()*0.32 and bot:WasRecentlyDamagedByAnyHero(1.5)) then
        if not state.issued then return true end
        if bot:HasModifier(buff) then
            state.confirmed = true
            return true
        end
        if not state.confirmed and DotaTime() < state.startUntil then return true end
    end
    bot.THD_MystiaCharge = nil
    return false
end

function Charge.Think(bot, actions, j)
    if not Charge.Active(bot) then return false end
    local state = bot.THD_MystiaCharge
    if j.IsTowerEscapeActive(bot) or j.IsSeriouslyRetreating(bot) then
        bot.THD_MystiaCharge = nil
        return false
    end
    if state.issued then return true end
    if bot:GetActiveMode() ~= BOT_MODE_ROAM then return true end
    local item, target = state.item, state.target
    if item:IsNull() or bot:IsMuted() or bot:IsRooted() or not item:IsFullyCastable()
        or actions.Protected(bot, 'mystia_charge') or target:IsMagicImmune()
        or GetUnitToUnitDistance(bot,target) > item:GetCastRange() then
        bot.THD_MystiaCharge = nil
        return false
    end
    state.issued = true
    state.startUntil = DotaTime()+0.35
    state.deadline = state.startUntil+item:GetSpecialValueFloat('default_buff_duration')
    bot:Action_UseAbilityOnEntity(item, target)
    if Trace.ENABLED then pcall(Trace.FinalSite,bot,item,'mystia:charge','Action_UseAbilityOnEntity',target,nil,'charge') end
    return true
end

return Charge
