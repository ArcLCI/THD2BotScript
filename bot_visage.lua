-- 爱丽丝·玛格特罗依德：召唤物/幻象沿用共享微操。
require(GetScriptDirectory()..'/bot_generic')
require(GetScriptDirectory()..'/thd2_item_usage')
local Alice=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/margatroid')
function MinionThink(unit)
    if Alice.MinionThink(unit) then return end
    THD2MinionThink(unit)
end
