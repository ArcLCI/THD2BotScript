require(GetScriptDirectory()..'/thd2_item_usage')
local Remilia = require(GetScriptDirectory()..'/THDFuncLib/heroes/remilia/remilia_state')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local nextTail=-90

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
    local bot=GetBot()
    if not Remilia.IsHero(bot) then return end
    -- E消失、W前摇/蓄力和回程空隙也必须推进；不能先用无敌/通用0.25秒门禁挡住入口。
    if Remilia.Think(bot) or Remilia.Protected(bot) or Actions.Protected(bot) then return end
    if DotaTime()<nextTail then return end
    nextTail=DotaTime()+0.2
    if ConsiderSharedResourceItems(bot) then return end
    if ConsiderNeutralItems() then return end
    if Actions.Protected(bot) then return end
    ConsiderSharedCounterplayItems()
end
function ItemUsageThink() AbilityUsageThink() end
function AbilityLevelUpThink()
    -- 游戏specialmode按同一个profile升级；不运行原版Warlock技能Build。
end
