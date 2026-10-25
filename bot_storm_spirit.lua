require(GetScriptDirectory()..'/bot_generic')
local Minions=require(GetScriptDirectory()..'/THDFuncLib/heroes/shikieiki/shikieiki_minions')

function MinionThink(unit)
    if Minions.Think(GetBot(),unit) then return end
    THD2MinionThink(unit)
end
