require(GetScriptDirectory()..'/thd2_item_purchase')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
-- 单一damage耐久法核：升级只补余料，购买/库存唯一游标仍归共享框架。
local build={
    'item_broom','item_yatagarasu','item_guilty_mask','item_wanbaochui',
    'item_wind_amulet','item_recipe_horse_blue','item_jeweled_branch',
    'item_hunting_cap','item_recipe_zun_glasses',
    'item_sake','item_sake','item_recipe_yueyaomishi','item_yukkuri_stick',
    -- 第七件前先永久化，保留技能强化；不另建卖装/换装状态机。
    'item_recipe_wanbaochui2','item_nuclear_stick',
    'item_qijizhixing','item_recipe_tuzhushen',
    'item_horse_king_compressor','item_recipe_horse_king',
    -- 炽热彗星已在手，只买牛逼跳跃装置的其余组成。
    'item_wanmeitiaoyuezhuangzhi','item_gap_creator',
}
local seed
function ItemPurchaseThink()
    local bot=GetBot()
    if bot==nil or bot:GetUnitName()~='npc_dota_hero_furion' or bot:IsIllusion() then return end
    if seed==nil then
        seed=RandomInt(1,999999999)
        FixMultiTriggedScript(bot:GetPlayerID()*100+bot:GetTeam())
    end
    -- 购买入口可能触发共享库存整理；本次Q结束后再交给它，不加第二套换装调度。
    if Actions.KaguyaProtected(bot) then return end
    ConsiderItemPurchase(build,seed)
end
