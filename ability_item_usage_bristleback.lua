require(GetScriptDirectory() .. '/thd2_item_usage')
local J = require(GetScriptDirectory() .. '/THDFuncLib/thd_func')
local Kasen = require(GetScriptDirectory() .. '/THDFuncLib/heroes/kasen/kasen_state')

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
	local bot = GetBot()
	if not Kasen.IsHero(bot) then return end
	-- 先清理生命周期，再进入通用不可行动判断，避免自锁结束后残留任务。
	Kasen.Update(bot)
	-- 华扇内部独立调度紧急0.10秒/普通0.20秒，不能先被共享IsBotAwake挡住。
	if not bot:IsAlive() then return end
	if ConsiderSharedResourceItems(bot) then return end
	local consumed, allowNeutral = Kasen.Consider(bot)
	if consumed or J.CanNotUseAction(bot) then return end
	if allowNeutral and ConsiderNeutralItems ~= nil and ConsiderNeutralItems() then return end
	-- 原有决策自然结束后才补充无人管理的对策物品；所有提前返回保持原义。
	if allowNeutral then ConsiderSharedCounterplayItems() end
end
