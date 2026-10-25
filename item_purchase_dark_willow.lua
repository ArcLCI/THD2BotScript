require(GetScriptDirectory()..'/thd2_item_purchase')

-- 固定辅助路线；已有扫把、贤者之石、降魔杵与万宝槌的升级只补余料。
local build={
    'item_broom','item_zun_hat','item_tentacle','item_hakurei_ticket',
    'item_recipe_9ball','item_ice_block','item_recipe_wanmeitiaoyuezhuangzhi',
    'item_mushroom_soup','item_mushroom_soup','item_picnic_basket','item_recipe_nuclear_stick',
    'item_wanbaochui','item_recipe_wanbaochui2',
    'item_eyunzhifu','item_recipe_morenjingjuan','item_bone_flute','item_green_dam',
}

function ItemPurchaseThink()
    local bot=GetBot()
    if bot==nil or bot:GetUnitName()~='npc_dota_hero_dark_willow' or bot:IsIllusion() then return end
    bot.THD_LarvaPurchase=bot.THD_LarvaPurchase or {seed=RandomInt(1,999999999)}
    local s=bot.THD_LarvaPurchase
    -- 开局先登记共享购买入口，游标、重试、消耗品及库存整理仍归共享框架。
    if s.registered==nil then s.registered=FixMultiTriggedScript(bot:GetPlayerID()*100+bot:GetTeam()) end
    if not s.registered then return end
    if not s.loaded then
        s.loaded=true
        print(string.format('[BOT][Larva] revision=R1 pid=%d event=purchase_profile profile=support',bot:GetPlayerID()))
    end
    ConsiderItemPurchase(build,s.seed)
end
