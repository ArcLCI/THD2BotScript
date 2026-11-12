require(GetScriptDirectory()..'/thd2_item_purchase')

-- 固定damage路线；组件展开、购买进度、背包腾挪及重试全部交给共享框架。
local tableItemsToBuy={
    'item_broom',                  -- 魔法使扫把
    'item_nuclear_stick',          -- 速融的核融合棒
    'item_recipe_gap_creator',     -- 复用扫把升级八云隙间发生器
    'item_bagua',                  -- 迷你八卦炉
    'item_sss',                    -- 七星剑，三位一体只选这一件前置
    'item_dragon_star',            -- 龙星，先补持续解控再做昂贵终装
    'item_recipe_trinity',         -- 复用七星剑，不展开默认饕餮叉勺路线
    'item_wanmeitiaoyuezhuangzhi',  -- 完美跳跃装置
    'item_horse_king',             -- 炽热彗星，与已有隙间/完美跳自动合成牛逼跳
    'item_tsundere',               -- 亡灵送行提灯，合并跳跃组件腾格后完成第六件
}
local seed_id=nil
function ItemPurchaseThink()
    if seed_id==nil then seed_id=RandomInt(1,999999999) end
    ConsiderItemPurchase(tableItemsToBuy,seed_id)
end
