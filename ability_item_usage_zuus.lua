local Yasaka=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka')
local Items=require(GetScriptDirectory()..'/THDFuncLib/generic_items')
local Teleport=require(GetScriptDirectory()..'/THDFuncLib/teleport')

function AbilityUsageThink()
    local bot=GetBot()
    if not Yasaka.IsHero(bot) or Teleport.Pump(bot) or Yasaka.Think(bot) then return end
    if Yasaka.InArena(bot) then return end
    if bot.THD_CounterplayTailBlockAt==DotaTime() then return end
    if ConsiderSharedResourceItems(bot) or ConsiderNeutralItems() then return end
    if bot.THD_CounterplayTailBlockAt==DotaTime() then return end
    ConsiderSharedCounterplayItems()
end
function ItemUsageThink()
    local bot=GetBot()
    if not Yasaka.IsHero(bot) or Teleport.Pump(bot) or Yasaka.Think(bot) then return end
    -- 阵内物品由英雄模块决策；公共TP候选先触发退阵，消失后恢复通用入口。
    if Yasaka.InArena(bot) then return end
    Items.Think(bot)
end
function AbilityLevelUpThink()
    -- 唯一加点所有者为游戏侧命名profile计划，形态换槽不建立第二套升级表。
end
