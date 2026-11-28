require(GetScriptDirectory()..'/thd2_item_purchase')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Kokoro=require(GetScriptDirectory()..'/THDFuncLib/heroes/kokoro/kokoro_common')

-- 输出：两枚红魔挂件过渡；相机后先持有UFO/万宝槌，龙星后再永久化腾格。
-- 格斗扫把、雷云、万宝槌、叉勺保留作底件，升级只补缺少的材料/配方。
local damage={
    'item_mushroom_kebab','item_mushroom_kebab','item_horse_red','item_leiyunzhiyuchuan','item_camera',
    'item_UFO','item_wanbaochui','item_dragon_star','item_recipe_wanbaochui2',
    'item_horse_king_compressor','item_recipe_horse_king',
    'item_zuzhoumujian','item_recipe_feixiangjian','item_glutton_spork','item_ganggenier',
    'item_recipe_trinity','item_wanmeitiaoyuezhuangzhi','item_gap_creator',
}
-- 只读消费回执，不另设购买游标或换装调度；实际购买/重试仍由共享框架推进。
local lastDamageGate
local function DamagePurchaseReady(bot,item)
    if item=='item_recipe_wanbaochui2' then
        local consumed=bot.THD_Kokoro and (bot.THD_Kokoro.kebabsConsumed or 0) or 0
        local count=Kokoro.BuildInventory(bot)
        local ready=consumed>=2 and count>=6
        local gate=tostring(consumed)..':'..tostring(count)
        if lastDamageGate~=gate then
            lastDamageGate=gate
            Kokoro.Log(bot,'purchase_gate','wanbaochui2_consumed_'..consumed..'_carried_'..count)
        end
        -- 龙星必须真正送达才计入六件；共享入口可补交付，不能用仓库数量放行永久化。
        return ready,not ready and count<6 and 'item_dragon_star' or nil
    end
    return true
end
-- 前排：保留普通R；星熊盃+笏板合成法轮，不重复展开星熊盃。
local frontline={
    'item_horse_red','item_third_eyes','item_hoshiguma_cup',
    'item_horse_king_compressor','item_recipe_horse_king','item_cht',
    'item_dragon_star','item_loneliness','item_tsundere',
    'item_recipe_trinity','item_wanmeitiaoyuezhuangzhi','item_gap_creator',
}
local seed
function ItemPurchaseThink()
    local bot=GetBot()
    if not bot or bot:GetUnitName()~='npc_dota_hero_legion_commander' then return end
    local profile=Profile.GetProfile(bot)
    if profile==nil then return end
    seed=seed or RandomInt(1,999999999)
    -- 组件展开、重试和格子处理全部交给共享购买框架。
    ConsiderItemPurchase(profile==Profile.FRONTLINE and frontline or damage,seed,
        profile==Profile.DAMAGE and DamagePurchaseReady or nil)
end
