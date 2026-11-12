require(GetScriptDirectory()..'/thd2_item_purchase')
local Config=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka_config')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local opening={'item_broom'}
local routes={
    support={
        -- 先槌再补扫把余料；共享框架展开组件并持有唯一购买进度。
        'item_broom','item_zun_hat','item_paper_mask','item_cat_foot','item_rocket_diagram',
        'item_wind_amulet','item_recipe_horse_red',
        'item_qijizhixing','item_zun_glasses','item_recipe_tuzhushen',
        'item_bone_flute','item_nuclear_stick','item_yukkuri_stick',
        'item_recipe_wanbaochui2','item_esdw',
    },
    damage={
        'item_broom','item_wind_amulet','item_recipe_horse_red',
        'item_glutton_spork','item_dragon_star','item_camera','item_laevateinn','item_sampan',
    },
}
for _,route in pairs(routes) do
    for _,id in ipairs({'item_horse_king_compressor','item_recipe_horse_king',
        'item_wanmeitiaoyuezhuangzhi','item_gap_creator','item_recipe_trinity'}) do
        route[#route+1]=id
    end
end
-- 已持有楼观剑，最后只补白楼剑和二天卷轴，避免重复购买底件。
routes.damage[#routes.damage+1]='item_cirno_claymore'
routes.damage[#routes.damage+1]='item_recipe_ertianyiliu'
function ItemPurchaseThink()
    local bot=GetBot()
    if not bot or bot:GetUnitName()~=Config.SLOT or bot:IsIllusion() then return end
    if Actions.YasakaProtected(bot) then return end
    bot.THD_YasakaPurchaseSeed=bot.THD_YasakaPurchaseSeed or RandomInt(1,999999999)
    ConsiderItemPurchase(routes[Config.GetProfile(bot)] or opening,bot.THD_YasakaPurchaseSeed)
end
