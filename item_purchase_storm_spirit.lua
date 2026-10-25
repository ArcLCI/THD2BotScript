require(GetScriptDirectory()..'/thd2_item_purchase')

-- 单一输出路线沿用原顺序；材料展开、购买进度和时机统一交给共享框架。
local itemsToBuy={
    'item_horse_red',
    'item_wind_gun',
    'item_dummy_doll1',
    'item_tentacle',
    'item_eyunzhifu',
    'item_recipe_morenjingjuan', -- 复用前两件底材。
    'item_violin',
    'item_screw_driver',
    'item_recipe_inaba_illusion_weapon', -- 复用冲锋手枪。
    'item_glutton_spork',
    'item_wanbaochui2',
    'item_jeweled_branch',
    'item_recipe_trinity', -- 复用饕餮叉勺。
    'item_horse_king_compressor',
    'item_recipe_horse_king', -- 复用格斗扫把。
    'item_wanmeitiaoyuezhuangzhi',
    'item_gap_creator', -- 与已有彗星、完美跳跃装置合成牛逼跳。
}
local seed_id=nil

function ItemPurchaseThink()
    if seed_id==nil then seed_id=RandomInt(1,999999999) end
    ConsiderItemPurchase(itemsToBuy,seed_id)
end
