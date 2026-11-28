require(GetScriptDirectory()..'/thd2_item_purchase')
local Builds=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/builds')
local Lifecycle=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/lifecycle')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Purchase={}

-- 只在共享游标到达后期第一份材料时看战况。材料一旦开始购买，余下部分仍按原序合成。
local function UpgradeUseful(bot,first)
    if not bot:IsAlive() then return false end
    local retreat=bot:GetActiveMode()==BOT_MODE_RETREAT
    local target=bot:GetTarget()
    local pressured=bot:WasRecentlyDamagedByAnyHero(3)
    local enemies=bot:GetNearbyHeroes(1500,true,BOT_MODE_NONE)
    if first=='item_recipe_trinity' then
        return pressured and (#enemies>=2 or bot:IsRooted() or bot:IsSilenced() or bot:IsStunned())
    end
    if first=='item_horse_king' and retreat and pressured then return true end
    if retreat or not target or target:IsNull() or not target:IsAlive() or not target:CanBeSeen()
    or not target:IsHero() or target:GetTeam()==bot:GetTeam() or target:IsInvulnerable() then return false end
    local distance=GetUnitToUnitDistance(bot,target)
    if first=='item_horse_king' then
        return distance>700 and distance<=1500 and #bot:GetNearbyHeroes(1200,false,BOT_MODE_NONE)>0
    end
    -- 现有杵交过以后仍留不住正在远离的目标，且目标上没有正在进行的强制位移。
    local root=FindItem('item_tentacle')
    return root~=nil and not root:IsCooldownReady() and distance<850
        and not target:IsStunned() and not target:IsRooted() and not target:HasModifier('modifier_knockback')
        and GetUnitToLocationDistance(bot,target:GetExtrapolatedLocation(0.5))>distance+60
end

local function FinishPlan(plan,route)
    -- 按本局实际出装展开，换序后出售节点仍对应下一件的首份材料。
    if route.sellBefore then
        plan.sales={}
        local first=1
        for _,id in ipairs(plan.items) do
            local parts=GetAllBaseComponents(id)
            local sell=route.sellBefore[id]
            if sell then
                table.insert(plan.sales,{name=sell,index=first,cost=GetItemCost(parts[1])})
            end
            first=first+#parts
        end
    end
    if not route.late then return end
    local firstLate=GetEquipmentMaxNum(plan.items)+1
    for _,id in ipairs(route.late) do table.insert(plan.items,id) end
    plan.allow=function(unit)
        local sharedIndex=GetNowEquipment(unit:GetPlayerID()*100+unit:GetTeam())
        return sharedIndex~=firstLate or UpgradeUseful(unit,route.late[1])
    end
end

local function SellDueItems(bot,plan)
    local now=DotaTime()
    if now<(plan.nextSaleCheck or -90) then return end
    plan.nextSaleCheck=now+1
    local cursor=GetNowEquipment(bot:GetPlayerID()*100+bot:GetTeam())
    for i=#plan.sales,1,-1 do
        local sale=plan.sales[i]
        if cursor>sale.index or (cursor==sale.index and bot:GetGold()>=sale.cost) then
            local slot=bot:FindItemSlot(sale.name)
            if slot>=0 and slot<=14 then
                local item=bot:GetItemInSlot(slot)
                -- 随身物品等经过商店，仓库物品可直接尝试。出售未生效时保留节点，共享购买照常推进。
                if item and item:GetName()==sale.name and not Lifecycle.Protected(bot)
                and (slot>=9 or bot:DistanceFromFountain()==0 or bot:DistanceFromSecretShop()==0
                    or bot:DistanceFromSideShop()==0) then
                    bot:ActionImmediate_SellItem(item)
                    if bot:FindItemSlot(sale.name)<0 then table.remove(plan.sales,i) end
                end
            end
        end
    end
    if #plan.sales==0 then plan.sales=nil end
end

function Purchase.Think(bot,chooseOrder)
    if not bot or bot:IsNull() or bot:IsIllusion() then return end
    local plan=bot.THD_InitialPurchase
    if not plan then
        local build=Builds[bot:GetUnitName()]
        if not build then return end
        if build.damage_spell then
            local profile=Profile.GetProfile(bot)
            if not profile then return end
            if profile==Profile.DAMAGE_SPELL then build=build.damage_spell;chooseOrder=nil end
        end
        plan={items={},seed=RandomInt(1,999999999),assemblyAfter=build.assemblyAfter}
        if chooseOrder then
            for i=1,build.choicePrefix or 3 do plan.items[i]=build.purchase[i] end
            plan.chooseAt=GetEquipmentMaxNum(plan.items)+1
        else
            for _,id in ipairs(build.purchase) do table.insert(plan.items,id) end
            FinishPlan(plan,build)
        end
        bot.THD_InitialPurchase=plan
    end
    if chooseOrder and plan.chooseAt then
        local cursor=GetNowEquipment(bot:GetPlayerID()*100+bot:GetTeam())
        local build=Builds[bot:GetUnitName()]
        if cursor==plan.chooseAt then
            -- 已购前缀完整保留。后期门槛按本局实际路线展开，避免提前阻断常规装备。
            local route,items=chooseOrder(bot,build)
            for _,id in ipairs(items) do table.insert(plan.items,id) end
            plan.assemblyAfter=route.assemblyAfter
            FinishPlan(plan,route)
            plan.chooseAt=nil
        end
    end
    if plan.sales then SellDueItems(bot,plan) end
    ConsiderItemPurchase(plan.items,plan.seed,plan.allow,plan.assemblyAfter)
end
return Purchase
