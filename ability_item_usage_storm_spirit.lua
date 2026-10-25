require(GetScriptDirectory()..'/thd2_item_usage')
local Shikieiki=require(GetScriptDirectory()..'/THDFuncLib/heroes/shikieiki/shikieiki_state')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local nextTail=-90

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
    local bot=GetBot()
    if not Shikieiki.IsHero(bot) then return end
    -- 不用通用IsBotAwake先挡掉替身显隐；技能/物品/模式共用同一执行器。
    if Shikieiki.Think(bot) or Shikieiki.Protected(bot) or Actions.Protected(bot) then return end
    if DotaTime()<nextTail then return end
    nextTail=DotaTime()+0.2
    if ConsiderSharedResourceItems(bot) then return end
    if ConsiderNeutralItems() then return end
    if Actions.Protected(bot) then return end
    ConsiderSharedCounterplayItems()
end
function ItemUsageThink() AbilityUsageThink() end
function AbilityLevelUpThink()
    -- 游戏specialmode按单一damage计划升级，不执行原版Storm的技能Build。
end

