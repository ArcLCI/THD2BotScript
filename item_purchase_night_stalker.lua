require(GetScriptDirectory()..'/thd2_item_purchase')
local Profile = require(GetScriptDirectory()..'/THDFuncLib/bot_profile')

-- 共用开局按同一个购买游标展开。后续合成只补已有底件缺少的材料。
local opening = {'item_broom', 'item_tentacle'}
local routes = {
    damage = {
        'item_broom', 'item_tentacle', 'item_glutton_spork', 'item_wanbaochui',
        'item_recipe_gap_creator', 'item_eyunzhifu', 'item_recipe_morenjingjuan',
        'item_ganggenier', 'item_camera', 'item_recipe_wanbaochui2', 'item_loneliness',
        'item_recipe_trinity', 'item_wanmeitiaoyuezhuangzhi', 'item_horse_king',
    },
    damage_spell = {
        'item_broom', 'item_tentacle', 'item_wanbaochui', 'item_recipe_gap_creator',
        'item_bone_flute', 'item_eyunzhifu', 'item_recipe_morenjingjuan',
        'item_yuetufensuijvren', 'item_ganggenier', 'item_recipe_wanbaochui2', 'item_esdw',
        'item_wanmeitiaoyuezhuangzhi', 'item_horse_king', 'item_recipe_trinity',
    },
}
local openingLength = GetEquipmentMaxNum(opening)
local routeLengths = {}
for name, route in pairs(routes) do routeLengths[name] = GetEquipmentMaxNum(route) end
local edibles = {'item_mushroom_pie_immediate', 'item_mushroom_kebab_immediate'}
local seed, nextPurchase

function ItemPurchaseThink()
    local bot = GetBot()
    if not bot or bot:IsIllusion() then return end
    seed = seed or RandomInt(1, 999999999)
    if not bot.THD_MystiaPurchaseProfile then
        local profile = Profile.GetProfile(bot)
        if routes[profile] then
            bot.THD_MystiaPurchaseProfile = profile
        elseif GetNowEquipment(bot:GetPlayerID() * 100 + bot:GetTeam()) > openingLength then
            bot.THD_MystiaPurchaseProfile = Profile.DAMAGE_SPELL
        end
    end
    local route = routes[bot.THD_MystiaPurchaseProfile]
    if route and nextPurchase and nextPurchase > routeLengths[bot.THD_MystiaPurchaseProfile] and DotaTime() > 0 then
        table.insert(route, edibles[RandomInt(1, #edibles)])
        routeLengths[bot.THD_MystiaPurchaseProfile] = GetEquipmentMaxNum(route)
    end
    nextPurchase = ConsiderItemPurchase(route or opening, seed)
end
