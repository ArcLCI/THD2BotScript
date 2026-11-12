require(GetScriptDirectory()..'/thd2_item_usage')
require(GetScriptDirectory()..'/item_purchase_leshrac')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Consumables = require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local ResourceItems = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/map_resource_items')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Scheduler = require(GetScriptDirectory()..'/thd2_scheduler')
local Combat = require(GetScriptDirectory()..'/THDFuncLib/heroes/lilywhite/lily_combat')
local Spells = require(GetScriptDirectory()..'/THDFuncLib/heroes/lilywhite/lily_spells')
local Items = require(GetScriptDirectory()..'/THDFuncLib/heroes/lilywhite/lily_items')
local Position = require(GetScriptDirectory()..'/THDFuncLib/heroes/lilywhite/lily_position')

local function Submit(c, choice)
    local bot,a,target,point=c.bot,choice.ability,choice.target,choice.point
    if choice.black~=nil and choice.black~=c.black then
        -- 只提交本次切色；下一轮从实际modifier重新评估，包括远端目标是否仍受压。
        a,target,point=c.ex,nil,nil
    end
    if not a or not a:IsActivated() or not a:IsFullyCastable() then return false end
    local method,argument
    if target then
        if not Combat.Visible(target) or GetUnitToUnitDistance(bot,target)>a:GetCastRange() then return false end
        method,argument='Action_UseAbilityOnEntity',target
        if a:GetName()=='item_tuzhushen' or a:GetName()=='item_qijizhixing' then
            if not UseRescueItem(bot,a,target) then return false end
        else
            bot:Action_UseAbilityOnEntity(a,target)
        end
    elseif point then
        method,argument='Action_UseAbilityOnLocation',point
        bot:Action_UseAbilityOnLocation(a,point)
    else
        method='Action_UseAbility'
        bot:Action_UseAbility(a)
    end
    Actions.Protect(bot,a,math.max(0.18,a:GetCastPoint()+0.12))
    Position.OnSubmitted(c,a,point)
    if Trace.ENABLED then Trace.FinalSite(bot,a,'lilywhite_R2',method,argument) end
    return true
end

function AbilityUsageThink()
    local bot=GetBot()
    if not bot or bot:GetUnitName()~='npc_dota_hero_leshrac' or bot:IsIllusion() then return end
    if Consumables.IsCastConfirmationPending(bot) then
        -- 先让共享处理器核对自己已发出的消耗品，即使本轮阵亡或受控也能收尾。
        ResourceItems.SharedThink(bot)
        return
    end
    if not bot:IsAlive() or J.CanNotUseAction(bot) or bot:IsHexed() then return end
    if ConsiderNeutralEmergencyItems(bot,nil,type(ItemUsageThink)~='function') then return end
    if not Scheduler.ShouldRunBotTask(bot,'lilywhite_r2',0.25,0.03) then return end
    local escaping=Position.IsEscaping(bot)
    -- 撤离中不自行打破刚取得的隐身。保留原生物品、TP与移动回调的归属。
    if (escaping or J.IsRetreating(bot)) and (bot:HasModifier('modifier_item_shanbibu_active_delay') or bot:IsInvisible()) then return end
    local c=Combat.Read(bot)
    -- 高压短退期间停止付血输出，仍评估白色急救与防御物品。
    c.serious=c.serious or escaping
    Spells.Choose(c)
    if escaping and c.best and c.best.ability==c.w then c.best=nil end
    Items.Choose(c)
    if c.best and Submit(c,c.best) then return end
    if not IsBotAwake(bot) or ConsiderNeutralItems() then return end
    ConsiderSharedCounterplayItems()
end

function AbilityLevelUpThink()
    -- 地图根据本局定位升级至30级。
end
