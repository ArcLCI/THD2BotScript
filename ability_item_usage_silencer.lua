require(GetScriptDirectory()..'/thd2_item_usage')
local Eirin=require(GetScriptDirectory()..'/THDFuncLib/heroes/eirin/eirin_support')

function AbilityUsageThink()
    local bot=GetBot()
    if not Eirin.IsHero(bot) then return end
    -- 专属入口先处理救命R及短施法确认；保留原生物品/TP回调，不声明空ItemUsageThink。
    if Eirin.Think(bot) then return end
    if bot.THD_CounterplayTailBlockAt==DotaTime() then return end
    if ConsiderSharedResourceItems(bot) then return end
    if ConsiderNeutralItems() then return end
    if bot.THD_CounterplayTailBlockAt==DotaTime() then return end
    ConsiderSharedCounterplayItems()
end
