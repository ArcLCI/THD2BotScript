require(GetScriptDirectory() .. '/thd2_item_usage')
local Daiyousei = require(GetScriptDirectory() .. '/THDFuncLib/heroes/daiyousei/daiyousei_combat')

function MyItemUsageThink()
	return Daiyousei.ItemThink(GetBot())
end

function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
	local bot = GetBot()
	-- 先收集施法确认，再进入共享调度；隐身增益本身不占用动作入口。
	Daiyousei.Update(bot)
	-- Q后的单次攻击与强化前摇独立维护；内部允许紧急控制/救援先撤销自己的攻击保护。
	if Daiyousei.AdvanceAttack(bot) then return end
	if Daiyousei.IsProtected(bot) or not IsBotAwake(bot) then return end
	if Daiyousei.Think(bot) then return end
	if MyItemUsageThink() then return end
	if Daiyousei.NeutralThink(bot) then return end
	-- 保留共享对策/救援物品；任何前置动作已发单都不会走到这里。
	ConsiderSharedCounterplayItems()
end
