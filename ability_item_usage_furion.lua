require(GetScriptDirectory()..'/thd2_item_usage')
local Kaguya=require(GetScriptDirectory()..'/THDFuncLib/heroes/kaguya/kaguya_state')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local lastThink=-90

local function Run(origin)
    local bot=GetBot()
    if not Kaguya.IsHero(bot) then return end
    Kaguya.Observe(bot)
    if not bot:IsAlive() then return end
    -- 已持有Q的反馈先于通用0.25秒节流；三个回调只推进同一记录，不重复下单。
    if Kaguya.UpdateQ(bot,origin) then return end
    if Kaguya.Protected(bot) or Actions.Protected(bot) then return end
    if lastThink==DotaTime() then return end
    lastThink=DotaTime()
    if ConsiderNeutralEmergencyItems(bot,nil,false) then return end
    if Kaguya.Ordinary(bot) then return end
    if not IsBotAwake(bot) then return end
    if ConsiderSharedCounterplayItems() then return end
    ConsiderNeutralItems()
end
function AbilityUsageThink() Run('ability') end
function ItemUsageThink() Run('item') end
function AbilityLevelUpThink()
    -- 加点唯一所有者为游戏specialmode/profile，不调用原版先知Build。
end
