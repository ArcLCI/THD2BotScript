local CandidateDebug = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_candidate_debug')
local bot = GetBot()
if bot == nil or not bot:IsHero() or bot:IsIllusion() then return end

-- 首版只给橙接入；其它英雄继续使用原来的零欲望。
local orange = bot:GetUnitName() == 'npc_dota_hero_terrorblade' or bot:GetUnitName() == 'npc_dota_hero_cheng'
if orange then
    local Farm = require(GetScriptDirectory()..'/THDFuncLib/modes/farm/chen')
    local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
    -- nil 表示没有保护中的动作。橙先观察兵线，再按原保护逻辑决定模式欲望。
    local protectedDesire = Actions.GuardDesire(bot,BOT_MODE_FARM,function() return nil end)
    GetDesire = CandidateDebug.Wrap('farm',function() return Farm.Desire(bot,protectedDesire) end)
    function Think() Farm.Think(bot) end
    function OnEnd() Farm.End(bot) end
    return
end

function GetDesire()
    if not bot:IsAlive() then CandidateDebug.Note('dead'); return BOT_MODE_DESIRE_NONE end
    CandidateDebug.Note('disabled_constant_zero')
    return BOT_MODE_DESIRE_NONE
end

function OnEnd()
end

function Think()
end

-- 仅观察本模式自然返回值，不参与模式选择。
GetDesire = CandidateDebug.Wrap('farm', GetDesire)
