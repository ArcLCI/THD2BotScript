require(GetScriptDirectory() .. '/thd2_item_usage')
local Mokou = require(GetScriptDirectory() .. '/THDFuncLib/heroes/mokou/mokou_state')

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
	local bot = GetBot()
	-- 先维护已提交动作；变蛋/位移期间不让物品入口覆盖命令。
	local state = Mokou.Update(bot)
	if Mokou.IsProtected(bot) then return end
	-- 致命命中窗口独立于普通技能0.25秒调度，只在可自伤致死时启用短周期观察。
	if Mokou.PrepareImminent(bot) then return end
	if state ~= nil then return end
	if not IsBotAwake(bot) then return end
	if Mokou.Prepare(bot) then return end
	if ConsiderNeutralItems() then return end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	ConsiderSharedCounterplayItems()
end
