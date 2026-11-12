require(GetScriptDirectory()..'/thd2_item_usage')
local Ellen=require(GetScriptDirectory()..'/THDFuncLib/heroes/ellen/ellen_combat')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local lastThink=-90

local function Run()
    local bot=GetBot()
    if not Ellen.IsHero(bot) then return end
    Ellen.Observe(bot)
    if not bot:IsAlive() or Ellen.Protected(bot) or Actions.Protected(bot) then return end
    if lastThink==DotaTime() then return end
    lastThink=DotaTime()
    -- 同一执行器供技能、物品与模式入口使用；成功发单即返回，不覆盖短前摇。
    if ConsiderNeutralEmergencyItems(bot,nil,false) then return end
    if Ellen.Run(bot) then return end
    if not IsBotAwake(bot) then return end
    if ConsiderSharedCounterplayItems() then return end
    ConsiderNeutralItems()
end
function AbilityUsageThink() Run() end
function ItemUsageThink() Run() end
function AbilityLevelUpThink()
    -- 加点由游戏specialmode/profile统一拥有，固定damage，标记未到达也不改路线。
end
