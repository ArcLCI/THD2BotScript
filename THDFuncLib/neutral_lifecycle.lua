-- 只保护本Bot已提交的中立动作；本模块不发单、不清队列，也不持有常驻模式。
local L = {}

local function Valid(item) return item~=nil and not item:IsNull() end

function L.Record(bot,item,reason,cooldownBefore)
    local now=DotaTime()
    local cast=math.max(0,item:GetCastPoint())
    local channel=math.max(0,item:GetChannelTime())
    local name=item:GetName()
    local motion=0
    if name=='item_ogre_seal_totem' or name=='item_pogo_stick' then
        local distance=item:GetSpecialValueFloat('leap_distance')
        local speed=item:GetSpecialValueFloat('leap_speed')
        local bounces=name=='item_ogre_seal_totem' and math.max(1,item:GetSpecialValueInt('max_bounces')) or 1
        motion=distance/math.max(1,speed)*bounces+0.2
    elseif name=='item_fallen_sky' then
        -- 天崩先占落点再落地；复用现有模式守护覆盖原生空中阶段，不额外发移动/攻击命令。
        local land=item:GetSpecialValueFloat('land_time')
        motion=(land>0 and land or 1)+0.1
    end
    bot.THD_NeutralCast={item=item,name=name,issued=now,reason=reason,startUntil=now+cast+0.4,
        deadline=now+cast+math.max(channel,motion)+0.8,channel=channel>0,motionUntil=now+cast+motion,
        modeGuard=channel>0 or motion>0,cooldown=cooldownBefore or item:GetCooldownTimeRemaining(),seen=false}
end

function L.Protected(bot)
    if bot==nil or bot~=GetBot() then return false end
    local state=bot and bot.THD_NeutralCast
    if not state and bot and not bot:IsNull() and bot:IsAlive() then
        local item=bot:GetItemInSlot(16)
        -- 原生铁铲保留原生发单，Lua只观察已经发生的前摇/引导，不伪造order记录。
        if Valid(item) and item:GetName()=='item_trusty_shovel'
            and (item:IsInAbilityPhase() or item:IsChanneling()) then
            L.Record(bot,item,'native_or_external_channel_observed')
            state=bot.THD_NeutralCast;state.seen=true
        end
    end
    if not state then return false end
    local now=DotaTime()
    if bot:IsNull() or not bot:IsAlive() or not Valid(state.item) or now>state.deadline then
        bot.THD_NeutralCast=nil;return false
    end
    local active=state.item:IsInAbilityPhase() or state.item:IsChanneling()
    state.phaseSeen=state.phaseSeen or active
    local consumed=state.item:GetCooldownTimeRemaining()>state.cooldown+0.05
    if active or consumed then
        if not state.observed then
            state.observed=true
            print(string.format('[NeutralUse] observed item=%s phase=%s cooldown=%s time=%.3f',
                state.name,tostring(active),tostring(consumed),now))
        end
        state.seen=true
    end
    if active then return true end
    if state.modeGuard and not state.channel and state.seen and now<state.motionUntil then return true end
    if now<state.startUntil and not (state.channel and state.phaseSeen) then return true end
    bot.THD_NeutralCast=nil
    return false
end

function L.NeedsMode(bot)
    return L.Protected(bot) and bot.THD_NeutralCast.modeGuard
end

return L
