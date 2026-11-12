require(GetScriptDirectory()..'/thd2_item_purchase')

-- 固定辅助R2：御守过渡后先万宝槌，中期补团辅；所有升级只补尚未购买的材料。
local build={
    'item_broom','item_picnic_basket','item_wanbaochui','item_hakurei_ticket',
    'item_mystia_wings','item_ice_block','item_recipe_bone_flute','item_recipe_gap_creator',
    'item_qijizhixing','item_zun_glasses','item_recipe_tuzhushen',
    -- 两件团辅成型后永久化腾格，避免核棒余料与普通万宝槌同时挤占背包。
    'item_recipe_wanbaochui2',
    -- 御守已经持有；先合成两份魔力灵符再补贤者之石，减少过渡材料占格。
    'item_mushroom_soup','item_mushroom_soup','item_zun_hat','item_recipe_nuclear_stick',
    -- 永久槌腾格后先完成跳跃合成，再填第六格控制杖；不重复购买隙间。
    'item_horse_king','item_wanmeitiaoyuezhuangzhi','item_yukkuri_stick',
}

function ItemPurchaseThink()
    local bot=GetBot()
    if bot==nil or bot:GetUnitName()~='npc_dota_hero_silencer' or bot:IsIllusion() then return end
    bot.THD_EirinPurchase=bot.THD_EirinPurchase or {seed=RandomInt(1,999999999)}
    local state=bot.THD_EirinPurchase
    -- 材料展开、购买进度、重试与库存整理完全交给共享购买框架。
    if state.registered==nil then state.registered=FixMultiTriggedScript(bot:GetPlayerID()*100+bot:GetTeam()) end
    if not state.registered then return end
    if not state.loaded then
        state.loaded=true
        print(string.format('[BOT][Eirin] revision=R2 pid=%d event=purchase_profile profile=support',bot:GetPlayerID()))
    end
    ConsiderItemPurchase(build,state.seed)
end
