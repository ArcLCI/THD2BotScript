require(GetScriptDirectory()..'/thd2_item_purchase')
local Remilia = require(GetScriptDirectory()..'/THDFuncLib/heroes/remilia/remilia_state')
local Inventory = require(GetScriptDirectory()..'/THDFuncLib/heroes/remilia/remilia_inventory')
local Profile = require(GetScriptDirectory()..'/THDFuncLib/bot_profile')

-- 两路共用队首的基础扫把；清单只列后续组件，普通购买完全交给共享游标。
local builds={
    frontline={
        items={
            'item_wind_amulet','item_recipe_horse_red',
            'item_phoenix_wing','item_nuclear_stick','item_esdw',
            'item_xuenvdeweijin','item_wanbaochui','item_recipe_wanbaochui2','item_loneliness',
        },
        -- 复用格斗扫把和法轮；终装只补完美跳跃与隙间，不再展开已有彗星。
        upgrades={
            'item_horse_king_compressor','item_recipe_horse_king','item_recipe_trinity',
            'item_wanmeitiaoyuezhuangzhi','item_gap_creator',
        },
    },
    damage={
        items={
            'item_recipe_gap_creator','item_bagua','item_sss','item_tsundere',
            'item_nuclear_stick','item_jeweled_branch',
        },
        -- 三位一体只补卷轴，最后复用开局隙间；不购买饕餮叉勺或第二件隙间。
        upgrades={'item_recipe_trinity','item_horse_king','item_wanmeitiaoyuezhuangzhi'},
    },
}
local cores={
    frontline={'item_horse_red','item_phoenix_wing','item_esdw','item_nuclear_stick','item_xuenvdeweijin','item_loneliness'},
    damage={'item_gap_creator','item_bagua','item_sss','item_tsundere','item_nuclear_stick','item_jeweled_branch'},
}
local function Delivered(bot,name)
    local slot=Inventory.Slot(bot,name)
    return slot>=0 and slot<=5
end
local function ActualCore(bot,profile,name)
    if (name=='item_horse_red' or name=='item_gap_creator') and Inventory.Slot(bot,'item_nb9ball',14)>=0 then return 'item_nb9ball' end
    if profile=='frontline' and name=='item_horse_red' and Inventory.Slot(bot,'item_horse_king',14)>=0 then return 'item_horse_king' end
    if (name=='item_esdw' or name=='item_sss') and Inventory.Slot(bot,'item_trinity',14)>=0 then return 'item_trinity' end
    return name
end
local function KeepMain(bot,profile)
    local keep={}
    for _,name in ipairs(cores[profile]) do keep[ActualCore(bot,profile,name)]=true end
    if profile=='frontline' and not Inventory.Permanent(bot) then keep.item_wanbaochui=true end
    return keep
end
local hammerSix={'item_horse_red','item_phoenix_wing','item_nuclear_stick','item_esdw','item_xuenvdeweijin','item_wanbaochui'}
local function HammerSixDelivered(bot)
    for _,name in ipairs(hammerSix) do
        if not Delivered(bot,ActualCore(bot,'frontline',name)) then return false end
    end
    return true
end
local function SixDelivered(bot,profile)
    if profile=='frontline' and not Inventory.Permanent(bot) then return false end
    for _,name in ipairs(cores[profile]) do
        if not Delivered(bot,ActualCore(bot,profile,name)) then return false end
    end
    return true
end
local function Log(bot,s,reason)
    if RealTime()<(s.nextLog or -90) then return end
    s.nextLog=RealTime()+10
    print(string.format('[BOT][RemiliaPurchase] revision=R13 pid=%d t=%.3f profile=%s cursor=%d next_item=%s reason=%s',
        bot:GetPlayerID(),DotaTime(),s.profile or 'marker_missing',s.logCursor or 1,s.nextItem or '-',reason))
end
local function ShardLog(bot,s,reason)
    if s.shardLogReason==reason and RealTime()<(s.nextShardLog or -90) then return end
    s.shardLogReason=reason;s.nextShardLog=RealTime()+15
    print(string.format('[BOT][RemiliaPurchase] revision=R13 pid=%d t=%.3f stage=item_aghanims_shard reason=%s',
        bot:GetPlayerID(),DotaTime(),reason))
end
local function TryShard(bot,s,profile)
    if Inventory.ShardGranted(bot) then
        if s.shardPurchaseCommitted or s.shardSeen then ShardLog(bot,s,'shard_grant_confirmed') end
        s.shardConfirmed=true;s.shardPurchaseCommitted=nil;s.shardSeen=nil
        return false
    end
    local snapshot=Inventory.Snapshot(bot)
    local spec={result='item_aghanims_shard',shard=true,keepMain=KeepMain(bot,profile or 'frontline')}
    if (snapshot.owned[spec.result] or 0)>0 then
        s.shardSeen=true
        ShardLog(bot,s,'owned_wait_delivery_and_grant')
        return Inventory.TryStart(bot,spec)
    end
    -- 成功回执只防重购，不当作升级成功；物品消失却无授予时继续主路线并保留诊断。
    if s.shardPurchaseCommitted or s.shardSeen or s.shardConfirmed then
        ShardLog(bot,s,'receipt_or_consumption_without_readable_grant');return false
    end
    if profile~='frontline' then return false end
    for index=1,4 do
        if not Delivered(bot,ActualCore(bot,profile,hammerSix[index])) then return false end
    end
    -- 魔晶独立防重购/确认授予，不占普通装备游标；无库存或失败退避时继续共享路线。
    if RealTime()<(s.shardRetryAt or -90) then return false end
    if GetItemStockCount(spec.result)<=0 then ShardLog(bot,s,'stock_unavailable_continue_route');return false end
    local cost=GetItemCost(spec.result)
    if bot:GetGold()<cost then bot:SetNextItemPurchaseValue(cost);return true end
    s.shardRetryAt=RealTime()+8
    local result=bot:ActionImmediate_PurchaseItem(spec.result)
    if result==PURCHASE_ITEM_SUCCESS then
        s.shardPurchaseCommitted=true
        ShardLog(bot,s,'purchase_receipt_wait_real_grant')
    else ShardLog(bot,s,'purchase_failed_backoff_continue_route') end
    return true
end
function ItemPurchaseThink()
    local bot=GetBot()
    if not Remilia.IsHero(bot) then return end
    bot.THD_RemiliaPurchase=bot.THD_RemiliaPurchase or {orders={'item_broom'},seed=RandomInt(1,999999999),nextScan=-90}
    local s=bot.THD_RemiliaPurchase
    -- 尽早登记共享购买runner，不能因出生时的动作保护把首次登记推迟到开局以后。
    if not s.registered then
        s.registered=FixMultiTriggedScript(bot:GetPlayerID()*100+bot:GetTeam())
        if not s.registered then Log(bot,s,'shared_runner_not_registered_requires_fresh_match');return end
    end
    if RealTime()<s.nextScan then return end
    s.nextScan=RealTime()+0.2
    local marker=Profile.GetProfile(bot)
    local profile=(marker=='damage' or marker=='frontline') and marker or nil
    -- 标记缺失时只买基础扫把；首次有效定位确定清单，不替换已经提交的共享队列。
    if not s.profile and profile then
        local build=builds[profile]
        for _,name in ipairs(build.items) do s.orders[#s.orders+1]=name end
        s.upgradeCursor=#(GetFullPurchaseList(s.orders) or {})+1
        for _,name in ipairs(build.upgrades) do s.orders[#s.orders+1]=name end
        s.profile=profile
        Log(bot,s,'shared_build_selected')
    end
    -- 保留的整理入口只服务魔晶/永久槌真实消耗，普通装备不再申请搬格任务。
    if Inventory.Active(bot) then Inventory.Think(bot);return end
    if bot:IsAlive() and not Remilia.IsActive(bot) then
        if TryShard(bot,s,s.profile) then return end
        if s.profile=='frontline' and s.permanentUnlocked and not Inventory.Permanent(bot)
        and Inventory.TryStart(bot,{result='item_wanbaochui2',permanent=true,
            components={'item_wanbaochui','item_recipe_wanbaochui2'},keepMain=KeepMain(bot,'frontline')}) then return end
    end
    local runner=bot:GetPlayerID()*100+bot:GetTeam()
    local cursor=GetNowEquipment(runner)
    local full=GetFullPurchaseList(s.orders) or {}
    s.logCursor=cursor;s.nextItem=full[cursor]
    -- 仅保留既定的六件后升级时机；不按普通成品送达/合成/主栏状态阻断下一件。
    if s.nextItem=='item_recipe_wanbaochui2' and not s.permanentUnlocked then
        if not HammerSixDelivered(bot) then
            Log(bot,s,'wait_six_for_permanent_recipe');bot:SetNextItemPurchaseValue(0);return
        end
        s.permanentUnlocked=true
    end
    if s.upgradeCursor and cursor>=s.upgradeCursor and not s.upgradesReleased then
        if not SixDelivered(bot,s.profile) then
            Log(bot,s,'wait_six_for_late_upgrades');bot:SetNextItemPurchaseValue(0);return
        end
        s.upgradesReleased=true
    end
    -- 即时购买不进入动作队列；沿用共享入口的成功推进/失败重试，不再预判容量。
    if s.nextItem then bot:SetNextItemPurchaseValue(GetItemCost(s.nextItem)) end
    ConsiderItemPurchase(s.orders,s.seed)
    if GetNowEquipment(runner)~=cursor then Log(bot,s,'shared_cursor_advanced') end
end
