require(GetScriptDirectory()..'/thd2_item_usage')
local Y = require(GetScriptDirectory()..'/THDFuncLib/heroes/yuyuko/yuyuko_state')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local lastTail=-90

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
	local bot=GetBot()
	if not Y.IsHero(bot) then return end
	-- 独立推进确认窗口，不能先被共享0.25秒门禁或灵魂阶段的无敌判断挡住。
	if Y.Think(bot) or Y.Protected(bot) or Actions.Protected(bot) then return end
	-- 两个引擎回调共享同一轮尾部，避免旧中立物品入口同帧重复发单。
	if lastTail==DotaTime() then return end
	lastTail=DotaTime()
	if ConsiderSharedResourceItems(bot) then return end
	if ConsiderNeutralItems() then return end
	if Actions.Protected(bot) then return end
	ConsiderSharedCounterplayItems()
end

function ItemUsageThink()
	-- 专属文件成功加载后显式拥有物品回调；全部发单走同一英雄入口。
	AbilityUsageThink()
end

function AbilityLevelUpThink()
	-- 地图specialmode按profile升级，不能让原版死灵法师Build再插入技能计划。
end
