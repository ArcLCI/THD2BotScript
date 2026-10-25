local I={}
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Backpack=require(GetScriptDirectory()..'/THDFuncLib/backpack_guard')

local function State(bot)
    bot.THD_MedicineInventory=bot.THD_MedicineInventory or {
        slots=setmetatable({}, {__mode='k'}),nextAttempt=-90,
    }
    bot.THD_MedicineItemReady=bot.THD_MedicineItemReady or setmetatable({}, {__mode='k'})
    return bot.THD_MedicineInventory
end

function I.Slot(bot,name,last)
    for slot=0,last or 8 do
        local item=bot:GetItemInSlot(slot)
        if item and item:GetName()==name then return slot,item end
    end
    return -1,nil
end

-- 仅观察背包冷却，不调度普通装备、购买进度或空格。
function I.ObserveSlots(bot)
    local s=State(bot)
    for slot=0,8 do
        local item=bot:GetItemInSlot(slot)
        if item then
            local previous=s.slots[item]
            if slot<=5 and previous and previous>=6 then
                bot.THD_MedicineItemReady[item]=DotaTime()+6.25
            end
            s.slots[item]=slot
        end
    end
end

function I.Item(bot,name)
    local slot,item=I.Slot(bot,name,5)
    if slot>=0 and DotaTime()>=((bot.THD_MedicineItemReady or {})[item] or -90) then return item end
end

function I.HasPhoenix(bot)
    return I.Slot(bot,'item_phoenix_wing',14)>=0
end

local function SafeToReplace(bot)
    if not bot:IsAlive() or bot:DistanceFromFountain()>=250
    or bot:WasRecentlyDamagedByAnyHero(3) or Actions.Protected(bot,'medicine_inventory') then return false end
    local pending=bot.THD_Medicine and bot.THD_Medicine.pending
    if pending then
        local handle=pending.handle
        if DotaTime()<(pending.untilAt or -90)
        or (handle and not handle:IsNull() and (handle:IsInAbilityPhase() or handle:IsChanneling())) then return false end
    end
    for _,enemy in ipairs(bot:GetNearbyHeroes(1200,true,BOT_MODE_NONE) or {}) do
        if enemy and not enemy:IsNull() and enemy:CanBeSeen() and enemy:IsAlive() then return false end
    end
    return true
end

function I.ThinkReplacement(bot)
    local s=State(bot)
    I.ObserveSlots(bot)
    local now=DotaTime()
    local oldSlot,old=I.Slot(bot,'item_phoenix_wing',8)
    if oldSlot<0 then
        -- 出售命令本身不是成功证据；实际库存消失后才结束这次替换。
        if s.salePending and not I.HasPhoenix(bot) then
            print(string.format('[BOT][Medicine] phoenix_retired=inventory_absent pid=%d',bot:GetPlayerID()))
            s.salePending=nil
        end
        return false
    end
    local newSlot,new=I.Slot(bot,'item_trinity',8)
    if newSlot<0 then newSlot,new=I.Slot(bot,'item_esdw',8) end
    local pending=s.swapPending
    if pending then
        local movedOld=I.Slot(bot,'item_phoenix_wing',8)
        local movedNew=I.Slot(bot,pending.new:GetName(),8)
        if old==pending.old and new==pending.new and movedOld>=6 and movedNew>=0 and movedNew<=5 then
            -- 只在真实句柄布局确认后记换装完成；本地预写槽位不能证明命令成功。
            s.swapPending=nil
        elseif now<pending.untilAt then return false
        else
            s.swapPending=nil
            print(string.format('[BOT][Medicine] phoenix_swap=unconfirmed attempts=%d pid=%d',s.swapAttempts or 0,bot:GetPlayerID()))
        end
    end
    if now<s.nextAttempt or newSlot<0 or not SafeToReplace(bot) then return false end
    if oldSlot<=5 then
        if s.attemptedPhoenix~=old then s.attemptedPhoenix=old;s.swapAttempts=0 end
        if s.swapAttempts>=3 then return false end
        local destination=newSlot
        -- 永久槌已被动消耗时，法轮与凤翼可能都在主栏；只把待退役凤翼移入空背包。
        if newSlot<=5 then
            destination=-1
            for slot=6,8 do if bot:GetItemInSlot(slot)==nil then destination=slot;break end end
            if destination<0 then return false end
        end
        local granted=Backpack.Touch(bot,'medicine_phoenix_replacement')
        if not granted then
            Backpack.Release(bot,'medicine_phoenix_replacement')
            s.nextAttempt=now+15
            return false
        end
        s.swapAttempts=s.swapAttempts+1
        s.swapPending={old=old,new=new,untilAt=now+0.75}
        bot:ActionImmediate_SwapItems(destination,oldSlot)
        Backpack.Release(bot,'medicine_phoenix_replacement')
        -- 不预写slots；ObserveSlots只按下一轮实际背包→主栏观察开始6.25秒冷却。
        s.nextAttempt=now+1
        return true
    end
    -- 法轮已进主栏并渡过背包冷却，才在安全泉水出售仍在背包中的凤翼。
    if oldSlot>=6 and newSlot<=5 and I.Item(bot,new:GetName())==new then
        s.salePending=old
        s.nextAttempt=now+1
        bot:ActionImmediate_SellItem(old)
        return true
    end
    return false
end

return I
