-- 封兽鵺：按出生定位执行全图抓人或远射消耗。
require(GetScriptDirectory()..'/thd2_item_usage')
local Entry=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/entry')
function AbilityUsageThink() Entry.Think(GetBot()) end
function AbilityLevelUpThink() end -- 游戏侧按名执行30级计划。
