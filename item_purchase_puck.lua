require(GetScriptDirectory()..'/thd2_item_purchase')
local build={
    -- 贤者之石先提供血蓝，再补万宝槌余料，不重复展开整把槌。
    'item_broom','item_zun_hat','item_paper_mask','item_cat_foot','item_rocket_diagram',
    'item_qijizhixing','item_recipe_gap_creator','item_zun_glasses','item_recipe_tuzhushen',
    'item_bone_flute','item_nuclear_stick','item_yukkuri_stick',
    -- 常规六格后永久化腾格，先合牛逼跳再放入法轮，升级只买余料。
    'item_recipe_wanbaochui2','item_horse_king','item_wanmeitiaoyuezhuangzhi',
    'item_esdw','item_recipe_trinity',
}
local seed
function ItemPurchaseThink()
    local bot=GetBot()
    if bot==nil or bot:GetUnitName()~='npc_dota_hero_puck' or bot:IsIllusion() then return end
    seed=seed or RandomInt(1,999999999)
    ConsiderItemPurchase(build,seed)
end
