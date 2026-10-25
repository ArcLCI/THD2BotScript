
require(GetScriptDirectory() ..  "/thd2_item_purchase")


local tableItemsToBuy = {
	"item_broom",
	"item_nuclear_stick",
	"item_recipe_gap_creator",
	"item_zaiezhizhurenxing",
	-- 射程和沉默先于后期法强；先保生存，再将万宝槌永久化释放第六格。
	"item_pomojinlingli",
	-- 法轮先补智力、法强与主动盾，永久万宝槌完成后再补三位一体配方。
	"item_esdw",
	"item_wanbaochui",
	"item_recipe_wanbaochui2",
	"item_recipe_trinity",
	-- 五件装备时补齐跳跃组件，复用已有隙间；先合并腾格，再买最后的八卦炉。
	"item_wanmeitiaoyuezhuangzhi",
	"item_horse_king",
	"item_bagua",
}

----------------------------------------------------------------------------------------------------

local seed_id = nil

function ItemPurchaseThink()
	if seed_id == nil then
		seed_id = RandomInt(1,999999999)
	end
	-- 材料展开、进度、重试和库存处理均由共享购买框架负责。
	ConsiderItemPurchase(tableItemsToBuy,seed_id)
end

----------------------------------------------------------------------------------------------------
