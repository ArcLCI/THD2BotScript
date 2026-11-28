local Purchase=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/purchase')
local Nue=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/nue')
function ItemPurchaseThink()
    local bot=GetBot()
    if not bot or bot:IsNull() or bot:IsIllusion() then return end
    if bot.THD_InitialPurchase and bot.THD_InitialPurchase.chooseAt then Nue.ObserveLanding(bot) end
    Purchase.Think(bot,Nue.ChooseOrder)
end
