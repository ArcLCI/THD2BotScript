local Ran=require(GetScriptDirectory()..'/THDFuncLib/heroes/ran/ran_support')
local Items=require(GetScriptDirectory()..'/THDFuncLib/generic_items')
local Teleport=require(GetScriptDirectory()..'/THDFuncLib/teleport')

function AbilityUsageThink()
    local bot=GetBot()
    if not Ran.IsHero(bot) or Ran.Think(bot) or not bot:IsAlive() then return end
    if bot.THD_CounterplayTailBlockAt==DotaTime() then return end
    if ConsiderSharedResourceItems(bot) then return end
    if ConsiderNeutralItems() then return end
    if bot.THD_CounterplayTailBlockAt==DotaTime() then return end
    ConsiderSharedCounterplayItems()
end
function ItemUsageThink()
    local bot=GetBot()
    -- 受控门禁须在TP确认/取消入口之前，不能由物品回调继续下单。
    if not Ran.IsHero(bot) or Ran.BlockForExternalControl(bot) or Teleport.Pump(bot) or Ran.Think(bot) then return end
    -- 通用TP/物品仍有真实入口；不声明信使回调，保留原生调度。
    Items.Think(bot)
end
function AbilityLevelUpThink()
    -- 加点唯一所有者为游戏侧support计划，避免原版Puck队列介入。
end
