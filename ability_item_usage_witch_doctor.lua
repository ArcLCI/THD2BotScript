require(GetScriptDirectory()..'/thd2_item_usage')
local Hina = require(GetScriptDirectory()..'/THDFuncLib/heroes/hina/hina_state')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local lastThink=-90

local function RunHeroThink(origin)
    -- 两个回调共用紧急中立检查，不打断已经接管的旋转任务。
    if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
    local bot=GetBot()
    if not Hina.IsHero(bot) then return end
    -- 只读效果观察独立于动作锁：提前退出旋转后仍记录最终增益。
    Hina.Observe(bot)
    if not bot:IsAlive() then return end
    -- 两个回调只推进同一个已取得控制的旋转任务，模块按游戏时间去重。
    if Hina.UpdateSpin(bot,origin) then return end
    -- 专用模式独占开团和转身；双回调合流，物品下单后不继续发技能覆盖。
    if Actions.HinaProtected(bot) or Actions.Protected(bot) then return end
    if lastThink==DotaTime() then return end
    lastThink=DotaTime()
    if Hina.Ordinary(bot) then return end
    if ConsiderSharedResourceItems(bot) then return end
    if ConsiderSharedCounterplayItems() then return end
    -- 旧中立入口不统一返回发单状态，放在末尾，后面不再接其他动作。
    if ConsiderNeutralItems() then return end
end

function AbilityUsageThink()
    RunHeroThink('ability')
end

function ItemUsageThink()
    RunHeroThink('item')
end

function AbilityLevelUpThink()
    -- 游戏specialmode统一升级，避免原版巫医Build插入技能计划。
end
