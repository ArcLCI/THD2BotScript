-- 只整理已到齐的材料；等待金币、信使或仓库送货时不占动作所有权。
local Guard = require(GetScriptDirectory()..'/THDFuncLib/backpack_guard')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Consumables = require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local I = {}
local histories = setmetatable({}, {__mode='k'})
local protected = {item_aegis=true, item_gem=true, item_kusanagi=true, item_tpscroll=true}

local function History(bot)
    if not histories[bot] then histories[bot]={retryAt=-90, nextPlan=-90, nextLog=-90,displaced={}} end
    return histories[bot]
end
local function Log(bot, event, spec, reason)
    print(string.format('[BOT][RemiliaInventory] revision=R7 pid=%d t=%.3f event=%s result=%s reason=%s',
        bot:GetPlayerID(), DotaTime(), event, spec and spec.result or '-', reason or '-'))
end
function I.Permanent(bot)
    local index=bot:GetModifierByName('modifier_item_wanbaochui')
    return index~=nil and index>=0 and bot:GetModifierStackCount(index)==99
end
function I.ShardGranted(bot)
    if bot:HasModifier('modifier_item_aghanims_shard') then return true end
    local shard=bot:GetAbilityByName('ability_thdots_remilia_shard')
    -- 消耗物品或购买游标均不是升级完成；冷却/缺蓝不影响已解锁的判定。
    return shard~=nil and not shard:IsNull() and shard:GetLevel()>0 and not shard:IsHidden()
end
function I.Slot(bot, name, last)
    for slot=0,last or 8 do
        local item=bot:GetItemInSlot(slot)
        if item and item:GetName()==name then return slot,item end
    end
    return -1,nil
end
function I.AtFountain(bot)
    -- 2019 API以0表示身处泉水范围；仓库交换只在此窗口尝试，并逐句柄确认。
    return bot:DistanceFromFountain()==0
end
function I.Snapshot(bot)
    local out={items={}, storage={}, counts={}, owned={}, carried=0, stash=0, courier=0}
    for slot=0,14 do
        local item=bot:GetItemInSlot(slot)
        if item then
            local name=item:GetName()
            out.owned[name]=(out.owned[name] or 0)+1
            out.storage[#out.storage+1]={handle=item,name=name,slot=slot}
            if slot<=8 then
                out.items[#out.items+1]={handle=item, name=name, slot=slot}
                out.counts[name]=(out.counts[name] or 0)+1
                out.carried=out.carried+1
            else out.stash=out.stash+1 end
        end
    end
    -- 运输中的材料只计为已购买；不能满足已送达、主栏可用或合成确认。
    for index=0,GetNumCouriers()-1 do
        local courier=GetCourier(index)
        if courier and not courier:IsNull() and courier:GetPlayerID()==bot:GetPlayerID() then
            for slot=0,8 do
                local item=courier:GetItemInSlot(slot)
                if item then
                    local name=item:GetName()
                    out.owned[name]=(out.owned[name] or 0)+1
                    out.courier=out.courier+1
                end
            end
        end
    end
    return out
end
function I.Components(name, spec)
    if name==spec.result and spec.components then return spec.components end
    return GetComponents(name) or {}
end
-- 递归抵扣真实持有物，替代配方在根节点显式指定，不展开共享默认的饕餮叉勺。
function I.Missing(snapshot, spec)
    local available, missing={},{}
    for name,count in pairs(snapshot.owned) do available[name]=count end
    local function Need(name)
        if (available[name] or 0)>0 then available[name]=available[name]-1;return end
        local parts=I.Components(name,spec)
        if #parts==0 then missing[#missing+1]=name
        else for _,part in ipairs(parts) do Need(part) end end
    end
    Need(spec.result)
    return missing
end
-- 将当前携带/仓库/运输内容一并计入峰值；每次购买后模拟可完成的子配方。
function I.Peak(snapshot, purchases, spec)
    local counts, recipes={},{}
    local occupied=snapshot.carried+snapshot.stash+snapshot.courier
    for name,count in pairs(snapshot.owned) do counts[name]=count end
    local function Visit(name)
        if recipes[name] then return end
        local parts=I.Components(name,spec)
        if #parts==0 then return end
        recipes[name]=parts
        for _,part in ipairs(parts) do Visit(part) end
    end
    Visit(spec.result)
    local peak=occupied
    for _,name in ipairs(purchases) do
        counts[name]=(counts[name] or 0)+1;occupied=occupied+1;peak=math.max(peak,occupied)
        local changed=true
        while changed do
            changed=false
            for result,parts in pairs(recipes) do
                local required={}
                for _,part in ipairs(parts) do required[part]=(required[part] or 0)+1 end
                local ready=true
                for part,amount in pairs(required) do if (counts[part] or 0)<amount then ready=false;break end end
                if ready then
                    for part,amount in pairs(required) do counts[part]=counts[part]-amount end
                    counts[result]=(counts[result] or 0)+1;occupied=occupied-#parts+1;changed=true
                end
            end
        end
    end
    return peak
end
local function Find(list, handle)
    for _,entry in ipairs(list) do if entry.handle==handle then return entry end end
end
local function EmptyMain(bot)
    for slot=0,5 do if not bot:GetItemInSlot(slot) then return slot end end
    return -1
end
local function Remember(task,handle)
    for _,old in ipairs(task.displaced) do if old==handle then return end end
    task.displaced[#task.displaced+1]=handle
end
local function Safe(bot)
    if Actions.Protected(bot,'remilia_inventory') or Consumables.GetState(bot) then return false end
    if bot:WasRecentlyDamagedByAnyHero(5) or bot:WasRecentlyDamagedByTower(5) then return false end
    local h=History(bot)
    if DotaTime()>=(h.dangerAt or -90) then
        h.dangerAt=DotaTime()+0.2
        h.danger=#bot:GetNearbyHeroes(1500,true,BOT_MODE_NONE)>0
    end
    return not h.danger
end
function I.PurchaseSpace(bot,snapshot,peak,spec)
    if snapshot.carried+snapshot.stash>=15 then return false end
    if peak<=9 then return true end
    -- 输出终装的第10个组件只占真实仓库位；离泉水、危险或更高占位均暂停。
    return spec.stashStaging==true and peak<=10 and snapshot.stash<6 and I.AtFountain(bot) and Safe(bot)
end
local function Finish(bot, reason, failed)
    local task=bot.THD_RemiliaInventory
    if not task then return end
    Guard.Release(bot,task)
    bot.THD_RemiliaInventory=nil;bot.THD_RemiliaInventoryUntil=nil
    History(bot).retryAt=RealTime()+(failed and 8 or 0.25)
    Log(bot,'finish',task.spec,reason)
end
function I.Active(bot) return bot.THD_RemiliaInventory~=nil end
function I.Update(bot)
    local task=bot.THD_RemiliaInventory
    if not task then return false end
    if RealTime()>=task.deadline then Finish(bot,'eight_second_deadline',true);return false end
    if task.usesStash and not I.AtFountain(bot) then Finish(bot,'left_fountain_staging',true);return false end
    if not Safe(bot) then Finish(bot,'unsafe_or_other_owner',true);return false end
    if RealTime()>=task.leaseAt then
        if not Guard.Touch(bot,task) then Finish(bot,'lease_lost',true);return false end
        task.leaseAt=RealTime()+0.35
    end
    bot.THD_RemiliaInventoryUntil=DotaTime()+math.min(0.4,task.deadline-RealTime())
    return true
end
local function Plan(name, spec, list, ancestors)
    local parts=I.Components(name,spec)
    if #parts==0 or #parts>6 then return nil end
    local chosen, used, missing={},{},{}
    for _,part in ipairs(parts) do
        local match
        for _,entry in ipairs(list) do
            if entry.name==part and not used[entry.handle] then match=entry;break end
        end
        if match then chosen[#chosen+1]=match;used[match.handle]=true else missing[#missing+1]=part end
    end
    local path={name};for _,parent in ipairs(ancestors) do path[#path+1]=parent end
    if #missing==0 then return {parts=chosen, ancestors=path} end
    for _,part in ipairs(missing) do
        local plan=Plan(part,spec,list,path)
        if plan then return plan end
    end
end
local function Promote(bot, handle)
    bot.THD_RemiliaItemReady=bot.THD_RemiliaItemReady or setmetatable({}, {__mode='k'})
    bot.THD_RemiliaItemReady[handle]=DotaTime()+6.1
end
function I.Think(bot)
    if not I.Update(bot) then return false end
    local task=bot.THD_RemiliaInventory
    if RealTime()<task.nextStep then return true end
    task.nextStep=RealTime()+0.1
    local snapshot=I.Snapshot(bot)
    -- 最后一次交换可能当场消耗材料；先看成品/永久标记，再要求原材料句柄仍在。
    local priorConfirmation=task.confirmed
    if not task.confirmed and task.spec.permanent and I.Permanent(bot) then task.confirmed='permanent_modifier_confirmed' end
    if not task.confirmed and task.spec.shard and I.ShardGranted(bot) then task.confirmed='shard_grant_confirmed' end
    if not task.confirmed and not task.promote then
        for _,name in ipairs(task.ancestors) do
            if (snapshot.counts[name] or 0)>(task.before[name] or 0) then task.confirmed='assembly_observed_'..name end
        end
    end
    if task.confirmed and not priorConfirmation then task.pending=nil end
    if task.pending then
        local entry=Find(snapshot.storage,task.pending.handle)
        if entry and entry.slot==task.pending.to then
            Log(bot,'swap_confirmed',task.spec,entry.name);task.pending=nil
        elseif RealTime()>=task.pending.untilAt then Finish(bot,'swap_not_confirmed',true);return false
        else return true end
    end
    if task.park then
        local entry=Find(snapshot.storage,task.parts[1].handle)
        if entry and entry.slot==task.parkTo then Finish(bot,'core_stashed_wait_delivery',false);return false end
        if not entry or entry.slot>=9 then Finish(bot,'staging_core_changed',true);return false end
        Remember(task,entry.handle)
        task.pending={handle=entry.handle,to=task.parkTo,untilAt=RealTime()+1}
        bot:ActionImmediate_SwapItems(entry.slot,task.parkTo)
        Actions.NoteIssued(bot,'inventory')
        return true
    end
    if task.confirmed then
        for _,handle in ipairs(task.displaced) do
            local entry=Find(snapshot.storage,handle)
            local empty=EmptyMain(bot)
            if entry and entry.slot>=6 and empty>=0 then
                if task.swaps>=10 or not Guard.Touch(bot,task) then Finish(bot,'restore_budget_or_lease',true);return false end
                task.swaps=task.swaps+1
                task.pending={handle=entry.handle,to=empty,untilAt=RealTime()+1}
                bot:ActionImmediate_SwapItems(entry.slot,empty)
                Actions.NoteIssued(bot,'inventory');Promote(bot,entry.handle)
                return true
            end
        end
        Finish(bot,task.confirmed,false);return false
    end
    local required={}
    for _,part in ipairs(task.parts) do required[part.handle]=true end
    for _,part in ipairs(task.parts) do
        local entry=Find(snapshot.storage,part.handle)
        if not entry then Finish(bot,'material_changed',true);return false end
        if entry.slot>=6 then
            local destination=EmptyMain(bot)
            if destination<0 then
                local lowest=math.huge
                for _,candidate in ipairs(snapshot.items) do
                    if candidate.slot<=5 and not required[candidate.handle] and not protected[candidate.name]
                    and (not task.promote or task.spec.shard or not (task.spec.keepMain or {})[candidate.name])
                    and GetItemCost(candidate.name)<lowest then destination=candidate.slot;lowest=GetItemCost(candidate.name) end
                end
            end
            if destination<0 or task.swaps>=10 then Finish(bot,'no_slot_or_swap_budget',true);return false end
            if not Guard.Touch(bot,task) then Finish(bot,'lease_lost',true);return false end
            task.swaps=task.swaps+1
            task.pending={handle=entry.handle,to=destination,untilAt=RealTime()+1}
            local displaced=bot:GetItemInSlot(destination)
            if displaced then Remember(task,displaced) end
            bot:ActionImmediate_SwapItems(entry.slot,destination)
            Actions.NoteIssued(bot,'inventory');Promote(bot,entry.handle)
            Log(bot,'swap',task.spec,entry.name)
            return true
        end
    end
    if task.promote and not task.spec.permanent and not task.spec.shard then Finish(bot,'main_slot_confirmed',false);return false end
    -- 魔晶可暂换一件核心到副包，真实消耗/授予后恢复；不能仅因进入主栏就宣告完成。
    -- 材料已在主栏：只观察真实合成/升级标记，不重发交换，不根据购买游标宣布成功。
    return true
end
function I.TryStart(bot, spec)
    if I.Active(bot) then return I.Think(bot) end
    local h=History(bot)
    if RealTime()<h.retryAt or RealTime()<h.nextPlan then return false end
    h.nextPlan=RealTime()+0.5
    if not Safe(bot) or Guard.Owner(bot) then return false end
    local snapshot=I.Snapshot(bot)
    local atFountain=I.AtFountain(bot)
    local slot,handle=I.Slot(bot,spec.result,atFountain and 14 or 8)
    local plan
    if (slot>=6 or (slot>=0 and (spec.shard or spec.permanent)))
    and (not spec.permanent or not I.Permanent(bot)) and (not spec.shard or not I.ShardGranted(bot)) then
        plan={parts={{handle=handle,name=spec.result,slot=slot}},ancestors={},promote=true}
    elseif slot<0 then plan=Plan(spec.result,spec,atFountain and snapshot.storage or snapshot.items,{}) end
    if not plan and spec.stashStaging and atFountain and snapshot.carried>=9 and snapshot.courier>0 then
        -- 第10件若仍在信使上，先暂存一件非底材核心腾出交付格；不持锁等待信使。
        local destination
        for index=9,14 do if not bot:GetItemInSlot(index) then destination=index;break end end
        local entry
        for _,candidate in ipairs(snapshot.items) do
            if (spec.keepMain or {})[candidate.name] and not protected[candidate.name]
            and candidate.name~='item_gap_creator' and candidate.name~='item_horse_king'
            and (not entry or GetItemCost(candidate.name)<GetItemCost(entry.name)) then entry=candidate end
        end
        if destination and entry then plan={parts={entry},ancestors={},park=true,parkTo=destination} end
    end
    if not plan then return false end
    -- 主栏满时，仓库材料与非配方核心对换即完成临时暂存；成品出现后恢复原核心。
    local usesStash=plan.park==true
    for _,part in ipairs(plan.parts) do if part.slot>=9 then usesStash=true end end
    local task={requester='remilia_inventory',spec=spec,parts=plan.parts,ancestors=plan.ancestors,
        promote=plan.promote,park=plan.park,parkTo=plan.parkTo,usesStash=usesStash,before=snapshot.counts,deadline=RealTime()+8,
        nextStep=RealTime(),leaseAt=RealTime()+0.35,swaps=0,displaced=h.displaced}
    if not Guard.Touch(bot,task) then
        Guard.Release(bot,task);h.retryAt=RealTime()+8
        if RealTime()>=h.nextLog then h.nextLog=RealTime()+15;Log(bot,'wait',spec,'backpack_lease_unavailable') end
        return false
    end
    bot.THD_RemiliaInventory=task
    Log(bot,'start',spec,plan.promote and 'promote_delivered_item' or 'materials_delivered')
    return I.Think(bot)
end
return I
