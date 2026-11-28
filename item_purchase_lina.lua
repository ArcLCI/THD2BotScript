-- 出生定位锁定后只声明对应清单；组件、进度与失败重试完全交给共享购买框架。
require(GetScriptDirectory()..'/thd2_item_purchase')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Build=require(GetScriptDirectory()..'/THDFuncLib/heroes/reimu/knowledge_build')

function ItemPurchaseThink()
    local bot=GetBot()
    if bot==nil or bot:IsNull() or bot:IsIllusion() then return end
    local build=Build.profiles[Profile.GetProfile(bot)]
    if not build then return end
    if not bot.THD_ReimuPurchase then
        local items={}
        for i,item in ipairs(build.purchase) do items[i]=item end
        bot.THD_ReimuPurchase={items=items,seed=RandomInt(1,999999999)}
    end
    ConsiderItemPurchase(bot.THD_ReimuPurchase.items,bot.THD_ReimuPurchase.seed)
end
