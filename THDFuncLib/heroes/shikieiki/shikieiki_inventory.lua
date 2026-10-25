-- 仅供映姬使用物品时读取槽位/背包冷却；购买与库存整理由共享框架处理。
local I={}
local histories=setmetatable({}, {__mode='k'})
function I.Slot(bot,name,last)
    for slot=0,last or 8 do
        local item=bot:GetItemInSlot(slot)
        if item and item:GetName()==name then return slot,item end
    end
    return -1,nil
end
function I.ObserveSlots(bot)
    local slots=histories[bot]
    if not slots then slots=setmetatable({}, {__mode='k'});histories[bot]=slots end
    bot.THD_ShikieikiItemReady=bot.THD_ShikieikiItemReady or setmetatable({}, {__mode='k'})
    for slot=0,8 do
        local item=bot:GetItemInSlot(slot)
        if item then
            if slot<=5 and slots[item] and slots[item]>=6 then bot.THD_ShikieikiItemReady[item]=DotaTime()+6.1 end
            slots[item]=slot
        end
    end
end
function I.Item(bot,name)
    local slot,item=I.Slot(bot,name,5)
    if slot>=0 and DotaTime()>=((bot.THD_ShikieikiItemReady or {})[item] or -90) then return item end
end
function I.HorseUpgradeReady(bot)
    -- 只查已送达随身栏的升级组件，不读取购买游标、金币或发出采购/换槽命令。
    return I.Slot(bot,'item_wanmeitiaoyuezhuangzhi',8)>=0 and I.Slot(bot,'item_gap_creator',8)>=0
end
return I
