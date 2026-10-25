require(GetScriptDirectory()..'/thd2_item_purchase')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')

-- 先取得低价站场装备与开团减速，再补团队防护和镣铐；默认不购买吹风。
local tableItemsToBuy={
    'item_broom',
    'item_phoenix_wing',
    'item_zaiezhizhurenxing',
    'item_recipe_gap_creator',
    'item_bone_flute',
    'item_loneliness',
    'item_xuenvdeweijin',
    -- 复用已有隙间发生器，只补另外两件合成材料，不购买第二双鞋。
    'item_wanmeitiaoyuezhuangzhi',
    'item_horse_king',
}
local seed_id=nil
local trinityQueued=false
local nextSwap=-90

local function Find(bot,name,lastSlot)
    for slot=0,lastSlot or 14 do
        local item=bot:GetItemInSlot(slot)
        if item and item:GetName()==name then return item,slot end
    end
end
local function EquipTacticalItem(bot)
    if not bot:IsAlive() or Actions.Protected(bot)
        or bot:WasRecentlyDamagedByAnyHero(3) or DotaTime()<nextSwap then return end
    local jump,jumpSlot=Find(bot,'item_nb9ball',8)
    if jump and jumpSlot>=6 then
        for index=0,5 do
            if not bot:GetItemInSlot(index) then
                bot:ActionImmediate_SwapItems(jumpSlot,index)
                bot.THD_HinaJumpReadyAt=DotaTime()+6.25
                nextSwap=DotaTime()+6.25
                return
            end
        end
    end
    local tactical,slot=Find(bot,'item_trinity',8)
    if not tactical then return end
    local wing,wingSlot=Find(bot,'item_phoenix_wing',8)
    if slot>=6 then
        local destination=wingSlot and wingSlot<6 and wingSlot or nil
        if destination==nil then
            for index=0,5 do if not bot:GetItemInSlot(index) then destination=index;break end end
        end
        if destination then
            bot:ActionImmediate_SwapItems(slot,destination)
            bot.THD_HinaTrinityReadyAt=DotaTime()+6.25
            nextSwap=DotaTime()+6.25
        end
        return
    end
    -- 成品已到主背包并渡过换装冷却，才在泉水处出售过渡装备；失败下轮重试。
    if wing and wingSlot>=6 and tactical:IsFullyCastable() and DotaTime()>=(bot.THD_HinaTrinityReadyAt or -90)
        and bot:DistanceFromFountain()<250 then
        bot:ActionImmediate_SellItem(wing)
        nextSwap=DotaTime()+1
    end
end
function ItemPurchaseThink()
    local bot=GetBot()
    if not bot or bot:IsIllusion() then return end
    seed_id=seed_id or RandomInt(1,999999999)
    EquipTacticalItem(bot)
    local runner=bot:GetPlayerID()*100+bot:GetTeam()
    local complete=GetNowEquipment(runner)>GetEquipmentMaxNum(tableItemsToBuy)
    if complete then
        if not trinityQueued then
            -- 先确认牛逼跳跃装置已经送达；合成材料在仓库/信使时不抢买后续大件。
            -- 只追加购买历史，不挪动共享购买索引；成品已存在则不重复购买。
            if Find(bot,'item_trinity',14) then
                trinityQueued=true
            elseif Find(bot,'item_nb9ball',8) then
                table.insert(tableItemsToBuy,'item_trinity')
                trinityQueued=true
            end
        elseif DotaTime()>0 then
            -- 固定第六格改为三位一体，不再同时追加占用该格子的吹风购买路线。
            -- 手动获得的两级吹风仍由原有独立验收开关控制使用。
            table.insert(tableItemsToBuy,'item_mushroom_kebab_immediate')
        end
    end
    ConsiderItemPurchase(tableItemsToBuy,seed_id)
end
