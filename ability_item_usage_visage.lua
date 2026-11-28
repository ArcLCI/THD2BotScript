-- 爱丽丝·玛格特罗依德：A初版技能与主动装备入口。
require(GetScriptDirectory()..'/thd2_item_usage')
local Entry=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/entry')
function AbilityUsageThink() Entry.Think(GetBot()) end
function AbilityLevelUpThink() end -- 游戏侧按名执行30级计划。
