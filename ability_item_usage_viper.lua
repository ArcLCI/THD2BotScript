require(GetScriptDirectory()..'/thd2_item_usage')
local Medicine=require(GetScriptDirectory()..'/THDFuncLib/heroes/medicine/medicine_state')

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
    local bot=GetBot()
    Medicine.Observe(bot)
    if Medicine.Protected(bot) then return end
    if not IsBotAwake(bot) then return end
    -- 英雄执行器先决定并保护施法；共享尾部仅在本次没有发单时运行。
    if Medicine.Think(bot) then return end
    if bot.THD_CounterplayTailBlockAt==DotaTime() then return end
    if ConsiderNeutralItems() then return end
    if bot.THD_CounterplayTailBlockAt==DotaTime() then return end
    ConsiderSharedCounterplayItems()
end
