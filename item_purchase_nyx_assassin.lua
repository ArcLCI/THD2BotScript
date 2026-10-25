
require(GetScriptDirectory() ..  "/thd2_item_purchase")


local tableItemsToBuy = {
	"item_horse_red",
	"item_wind_gun",
	"item_cirno_claymore",
	"item_laevateinn",
	"item_horse_king_compressor",
	"item_recipe_horse_king",
	"item_sampan",
	-- 已有白楼剑与楼观剑，只补配方；先合并双剑释放装备格。
	"item_recipe_ertianyiliu",
	"item_ganggenier",
	"item_violin",
	"item_screw_driver",
	"item_recipe_inaba_illusion_weapon",
	-- 五格核心时先合并跳跃装置释放组件格，再买叉勺；不在六格成装上继续堆升级组件。
	"item_wanmeitiaoyuezhuangzhi",
	"item_gap_creator",
	"item_glutton_spork",
	"item_recipe_trinity",
}

----------------------------------------------------------------------------------------------------

local seed_id = nil
local next_purchase = -1

local function HasDeliveredItem(bot, name)
	-- 仓库/信使上的组件尚不能证明随身已腾出格子。
	for slot=0,8 do
		local item=bot:GetItemInSlot(slot)
		if item and item:GetName()==name then return true end
	end
	return false
end

local function WaitForUpgrade(bot)
	local prefix={}
	local starts={}
	for _,name in ipairs(tableItemsToBuy) do
		if name=='item_wanmeitiaoyuezhuangzhi' or name=='item_gap_creator' or name=='item_glutton_spork' then
			starts[name]=#GetFullPurchaseList(prefix)+1
		end
		table.insert(prefix,name)
	end
	local full=GetFullPurchaseList(tableItemsToBuy)
	local index=GetNowEquipment(bot:GetPlayerID()*100+bot:GetTeam())
	local nextItem=full[index]
	local reason
	local requiredSpace=0
	if index==starts.item_wanmeitiaoyuezhuangzhi then
		requiredSpace=3
		for _,name in ipairs({'item_horse_king','item_laevateinn','item_ertianyiliu','item_ganggenier','item_inaba_illusion_weapon'}) do
			if not HasDeliveredItem(bot,name) then reason='await_core_delivery';break end
		end
	elseif index==starts.item_gap_creator then
		requiredSpace=2
		if not HasDeliveredItem(bot,'item_wanmeitiaoyuezhuangzhi') then reason='await_perfect_jump_delivery' end
	elseif index==starts.item_glutton_spork then
		requiredSpace=4
		if not HasDeliveredItem(bot,'item_nb9ball') then reason='await_nb9ball_delivery' end
	elseif nextItem=='item_recipe_trinity' and not HasDeliveredItem(bot,'item_glutton_spork') then reason='await_spork_delivery' end
	if nextItem=='item_recipe_trinity' then requiredSpace=1 end
	-- 按该阶段“合成之前”的组件峰值留位；叉勺阶段仍可能用满9格，不能声称全部阶段只需8格。
	local carriedFree=0
	for slot=0,8 do if bot:GetItemInSlot(slot)==nil then carriedFree=carriedFree+1 end end
	if carriedFree<requiredSpace then reason=reason or 'await_assembly_space' end
	-- 主栏/背包/仓库全满时等待送达或正常整理，不丢弃/出售核心装备。
	local free=false
	for slot=0,14 do if bot:GetItemInSlot(slot)==nil then free=true;break end end
	if nextItem and not free then reason=reason or 'inventory_and_stash_full' end
	bot.THD_DaiyouseiPurchaseWait=reason
	if reason then bot:SetNextItemPurchaseValue(nextItem and GetItemCost(nextItem) or 0);return true end
	return false
end

function ItemPurchaseThink()
	if seed_id == nil then
		seed_id = RandomInt(1,999999999)
	end
	local npcBot = GetBot()
	if WaitForUpgrade(npcBot) then return end
	local randIndex = RandomInt(1,2)
	local tableEdible = {"item_mushroom_pie_immediate","item_mushroom_kebab_immediate","item_mushroom_soup_immediate"}
	if DotaTime() > 0 and next_purchase > 0 and GetEquipmentMaxNum(tableItemsToBuy) < next_purchase then
		table.insert(tableItemsToBuy,tableEdible[randIndex])
	end
	next_purchase = ConsiderItemPurchase(tableItemsToBuy,seed_id)
end

----------------------------------------------------------------------------------------------------
