require(GetScriptDirectory()..'/thd2_item_usage')
local Sagume = require(GetScriptDirectory()..'/THDFuncLib/heroes/sagume/sagume_combat')

-- 技能、专属装备与中立装备共用一个动作入口，避免同轮互相覆盖。
function AbilityUsageThink()
	-- 保留原生物品回调归属；紧急中立只有发单或持有生命周期时才截断本轮。
	if ConsiderNeutralEmergencyItems(GetBot(),nil,type(ItemUsageThink)~='function') then return end
	local bot = GetBot()
	if bot == nil then return end
	-- 独立调度也接入同帧去重的物品入口，保护窗口由共享模块复核。
	if ConsiderSharedResourceItems(bot) then return end
	Sagume.Think(bot)
end
