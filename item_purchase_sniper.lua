local Purchase=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/purchase')
local Utsuho=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/utsuho')
function ItemPurchaseThink()
    local bot=GetBot()
    if not bot or bot:IsNull() or bot:IsIllusion() then return end
    if not bot.THD_InitialPurchase or bot.THD_InitialPurchase.chooseAt then Utsuho.ObservePressure(bot) end
    Purchase.Think(bot,Utsuho.ChooseOrder)
end
