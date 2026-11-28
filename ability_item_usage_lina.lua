-- 灵梦已采用双路线：所有专属技能与装备由同一定位、同一轮条件选择发单。
require(GetScriptDirectory()..'/thd2_item_usage')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Build=require(GetScriptDirectory()..'/THDFuncLib/heroes/reimu/knowledge_build')
local Policy=require(GetScriptDirectory()..'/THDFuncLib/heroes/reimu/knowledge_policy')
local Inventory=require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')

function AbilityUsageThink()
    local bot=GetBot()
    if bot==nil or bot:IsNull() or bot:IsIllusion() then return end
    -- 已提交消耗品先收集确认；普通恢复品后置，不能挤在E急救或转伤窗口前。
    if Inventory.IsCastConfirmationPending(bot) then ConsiderSharedResourceItems(bot); return end
    if Policy.Protected(bot) or not IsBotAwake(bot,true) then return end
    local build=Build.profiles[Profile.GetProfile(bot)]
    if not build then return end
    if ConsiderNeutralEmergencyItems(bot,nil,type(ItemUsageThink)~='function') then return end
    if Policy.Think(bot,build.policy) then return end
    if ConsiderSharedResourceItems(bot) then return end
    if ConsiderNeutralItems() then return end
    ConsiderSharedCounterplayItems()
end

function AbilityLevelUpThink()
    -- 地图按同一出生定位执行完整30级名字加点；Bot侧不另建升级队列。
end
