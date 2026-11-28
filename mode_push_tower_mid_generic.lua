-- 保留原生推进执行；仅在建筑保护、回防或本队转线时否决本路评分。
local Config=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local Guard=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/native_push_guard')
GetDesire,Think,OnStart,OnEnd=nil,nil,nil,nil
function GetDesire() return Guard.Desire(GetBot(),LANE_MID) end
local bot=GetBot()
if bot and bot:IsHero() and not bot:IsIllusion() then
    print('[BOT][NativePush] run='..Config.RUN_ID..' lane=mid pid='..bot:GetPlayerID()
        ..' callbacks='..(GetDesire and 'desire_guard_only' or 'absent')..' think=absent')
end
