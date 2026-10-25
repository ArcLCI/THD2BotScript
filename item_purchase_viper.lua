require(GetScriptDirectory()..'/thd2_item_purchase')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Inventory=require(GetScriptDirectory()..'/THDFuncLib/heroes/medicine/medicine_inventory')

-- 扫把是两条固定路线的共同前缀；升级只补余料，避免再次展开已有底材。
local builds={
    support={
        'item_tentacle','item_hakurei_ticket','item_bone_flute','item_recipe_gap_creator',
        'item_nuclear_stick','item_eyunzhifu','item_recipe_morenjingjuan',
        'item_horse_king','item_wanmeitiaoyuezhuangzhi','item_green_dam',
    },
    frontline={
        'item_phoenix_wing','item_nuclear_stick','item_recipe_gap_creator','item_loneliness',
        'item_tsundere','item_wanbaochui','item_recipe_wanbaochui2',
        'item_horse_king','item_wanmeitiaoyuezhuangzhi','item_esdw',
        'item_xuenvdeweijin','item_recipe_trinity',
    },
}

function ItemPurchaseThink()
    local bot=GetBot()
    if bot==nil or bot:GetUnitName()~='npc_dota_hero_viper' then return end
    bot.THD_MedicinePurchase=bot.THD_MedicinePurchase or {orders={'item_broom'},seed=RandomInt(1,999999999)}
    local s=bot.THD_MedicinePurchase
    local runner=bot:GetPlayerID()*100+bot:GetTeam()
    -- 首次登记不受动作保护影响，避免共享框架把开局后的首次调用判为重复脚本。
    if s.registered==nil then s.registered=FixMultiTriggedScript(runner) end
    if not s.registered then return end
    Inventory.ObserveSlots(bot)
    local profile=Profile.GetProfile(bot)
    if not s.profile and builds[profile] then
        for _,name in ipairs(builds[profile]) do
            -- 只记录固定清单中围巾的首个材料边界；购买进度仍由共享游标持有。
            if name=='item_xuenvdeweijin' then s.scarfStart=#GetFullPurchaseList(s.orders)+1 end
            s.orders[#s.orders+1]=name
        end
        s.profile=profile
        print(string.format('[BOT][Medicine] purchase_profile=%s pid=%d',profile,bot:GetPlayerID()))
    end
    if s.profile=='frontline' and Inventory.ThinkReplacement(bot) then return end
    -- 唯一换装门禁：法轮先到货并安全替下凤翼，再继续围巾；不阻挡更早的法轮材料。
    if s.profile=='frontline' and GetNowEquipment(runner)>=s.scarfStart and Inventory.HasPhoenix(bot) then
        bot:SetNextItemPurchaseValue(0)
        return
    end
    ConsiderItemPurchase(s.orders,s.seed)
end
