local Kokoro=require(GetScriptDirectory()..'/THDFuncLib/heroes/kokoro/kokoro')
local Items=require(GetScriptDirectory()..'/THDFuncLib/generic_items')
local Teleport=require(GetScriptDirectory()..'/THDFuncLib/teleport')

function AbilityUsageThink()
    local bot=GetBot()
    if not Kokoro.IsHero(bot) or Kokoro.Think(bot) then return end
    if bot.THD_CounterplayTailBlockAt==DotaTime() then return end
    if ConsiderSharedResourceItems(bot) or ConsiderNeutralItems() then return end
    if bot.THD_CounterplayTailBlockAt~=DotaTime() then ConsiderSharedCounterplayItems() end
end
function ItemUsageThink()
    local bot=GetBot()
    if not Kokoro.IsHero(bot) then return end
    -- 先检查英雄真实生命周期，TP轮询也不能在R或转向短窗插入命令。
    if Kokoro.Protected(bot) then Kokoro.Think(bot);return end
    if Teleport.Pump(bot) or Kokoro.Think(bot) then return end
    Items.Think(bot)
end
function AbilityLevelUpThink()
    -- 游戏侧命名profile计划唯一负责加点；不接管原生信使回调。
end
