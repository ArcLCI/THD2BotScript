require(GetScriptDirectory()..'/thd2_item_purchase')
local Profile = require(GetScriptDirectory()..'/THDFuncLib/bot_profile')

-- 两路共用第一把扫把；已买成品的升级只补余料。清单交给共享购买器展开和重试。
local opening = {'item_broom'}
local routes = {
    support = {
        'item_broom', 'item_qijizhixing', 'item_wind_amulet', 'item_recipe_horse_red',
        'item_zun_glasses', 'item_recipe_tuzhushen', 'item_shanbibu',
        'item_nuclear_stick', 'item_yukkuri_stick', 'item_esdw',
    },
    damage = {
        'item_horse_red', 'item_jiao_shou', 'item_wing', 'item_recipe_zaiezhizhurenxing',
        'item_jeweled_branch', 'item_esdw', 'item_nuclear_stick', 'item_bagua',
    },
}
-- 先形成常规六格。复用格斗扫把与八辐法轮，牛逼跳倒数第二，三位一体最后。
for _, route in pairs(routes) do
    for _, id in ipairs({'item_horse_king_compressor', 'item_recipe_horse_king',
        'item_wanmeitiaoyuezhuangzhi', 'item_gap_creator', 'item_recipe_trinity'}) do
        route[#route + 1] = id
    end
end

local seed
function ItemPurchaseThink()
    local bot = GetBot()
    if bot == nil or bot:IsIllusion() then return end
    seed = seed or RandomInt(1,999999999)
    if not bot.lilyPurchaseProfile then
        local profile = Profile.GetProfile(bot)
        local runner = bot:GetPlayerID() * 100 + bot:GetTeam()
        if routes[profile] then
            bot.lilyPurchaseProfile = profile
        elseif GetNowEquipment(runner) > 1 and DotaTime() >= 0 then
            bot.lilyPurchaseProfile = 'support'
        end
    end
    ConsiderItemPurchase(routes[bot.lilyPurchaseProfile] or opening, seed)
end
