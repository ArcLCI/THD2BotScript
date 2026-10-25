local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Shikieiki=require(GetScriptDirectory()..'/THDFuncLib/heroes/shikieiki/shikieiki_state')
local M={}
local states=setmetatable({}, {__mode='k'})
local function Trace(bot,unit,s,reason,target,handled,issued)
    local now=DotaTime()
    local attack=unit:GetAttackTarget()
    local changed=s.logReason~=reason or s.logTarget~=target or s.logAttack~=attack
    -- 目标/攻击对象变化时记录，稳定集火每10秒取样；不增加搜索或改变动作。
    if now<(s.nextLog or -90) or (not changed and now<(s.nextHeartbeat or -90)) then return end
    s.nextLog=now+0.6;s.nextHeartbeat=now+10
    s.logReason=reason;s.logTarget=target;s.logAttack=attack
    Shikieiki.TraceMinion(bot,unit,reason,target,handled,issued)
end
function M.Think(bot,unit)
    if not Shikieiki.IsHero(bot) or not unit or unit:IsNull() or not unit:IsAlive()
        or unit:GetTeam()~=bot:GetTeam() or unit:GetPlayerID()~=bot:GetPlayerID() or unit:GetUnitName()~=bot:GetUnitName()
        or not unit:IsMinion() or not unit:IsIllusion() then return false end
    local s=states[unit] or {nextScan=-90,nextMove=-90};states[unit]=s
    if DotaTime()<s.nextScan then return true end
    s.nextScan=DotaTime()+0.3
    Shikieiki.ObserveMinion(bot,unit)
    if unit:IsUsingAbility() or unit:IsChanneling() then Trace(bot,unit,s,'busy');return true end
    -- 归属检查先于所有Action；撤退时解除集火，其余随从交回通用入口。
    if bot:IsAlive() and bot:GetActiveMode()==BOT_MODE_RETREAT then
        if GetUnitToUnitDistance(bot,unit)>300 and DotaTime()>=s.nextMove then
            Actions.Move(unit,bot:GetLocation(),180);s.nextMove=DotaTime()+0.6
        end
        s.target=nil;Trace(bot,unit,s,'retreat_release');return true
    end
    local target=Shikieiki.Focus(bot)
    if target and GetUnitToUnitDistance(unit,target)<=1500 and not target:IsAttackImmune() then
        local handled,issued=false,false
        if s.target~=target or unit:GetAttackTarget()~=target then handled,issued=Actions.Attack(unit,target,false) end
        Trace(bot,unit,s,'focus',target,handled,issued)
        s.target=target;return true
    end
    Trace(bot,unit,s,target and 'focus_unavailable' or 'no_focus',target)
    s.target=nil;return false
end
return M
