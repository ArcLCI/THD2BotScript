-- 首版英雄只为已提交施法、真实前摇/引导和明确的位移保留动作权。
local L = {}
local Build = require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/builds')
local motion = {
    kunkka={'modifier_minamitsu01_pause'},
    lycan={'modifier_kagerou_moving','modifier_ability_thdots_kagerou06_self'},
    broodmother={'modifier_ability_thdots_yamame04_move'},
    sven={'modifier_ability_thdots_yorihime_01_move'},
}
function L.Protected(bot)
    if bot==nil or bot~=GetBot() or bot:IsNull() or not bot:IsAlive()
    or not Build[bot:GetUnitName()] then return false end
    local state=bot.THD_Initial
    local p=state and state.pending
    if p and p.ability and not p.ability:IsNull() then
        if DotaTime()<p.untilAt or p.ability:IsInAbilityPhase() or p.ability:IsChanneling() then return true end
        state.pending=nil
    end
    local current=bot:GetCurrentActiveAbility()
    if current and (current:IsInAbilityPhase() or current:IsChanneling()) then return true end
    if state and state.holdUntil and DotaTime()<state.holdUntil then return true end
    local slot=string.gsub(bot:GetUnitName(),'npc_dota_hero_','')
    for _,name in ipairs(motion[slot] or {}) do if bot:HasModifier(name) then return true end end
    return false
end
return L
