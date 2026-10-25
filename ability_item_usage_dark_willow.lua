require(GetScriptDirectory()..'/thd2_item_usage')
local Larva=require(GetScriptDirectory()..'/THDFuncLib/heroes/larva/larva_state')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')

function AbilityUsageThink()
    local bot=GetBot()
    if not Larva.IsHero(bot) then return end
    -- Q运动与落地确认绕过普通节流；W/E/R由同一生命周期入口穿插，其他动作继续等待。
    Larva.Observe(bot)
    if Larva.Protected(bot) then Larva.Think(bot);return end
    if not bot:IsAlive() or J.CanNotUseAction(bot) or J.IsTowerEscapeActive(bot) then return end
    -- 保留原生物品回调归属，不声明空ItemUsageThink抑制原生TP/中立选择器。
    if ConsiderNeutralEmergencyItems(bot,nil,type(ItemUsageThink)~='function') then return end
    if Larva.Ordinary(bot) then return end
    if bot.THD_CounterplayTailBlockAt==DotaTime() then return end
    if ConsiderSharedResourceItems(bot) then return end
    if ConsiderNeutralItems() then return end
    if bot.THD_CounterplayTailBlockAt==DotaTime() then return end
    ConsiderSharedCounterplayItems()
end
