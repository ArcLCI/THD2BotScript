require(GetScriptDirectory()..'/thd2_item_purchase')
local Profile = require(GetScriptDirectory()..'/THDFuncLib/bot_profile')

-- 定位到达前只买两路共用的基础扫把，后续沿用共享购买游标。
local opening = {'item_broom'}
local routes = {
	support = {
		'item_broom', 'item_ghost_balloon', 'item_qijizhixing',
		'item_zun_glasses', 'item_recipe_tuzhushen', 'item_bone_flute',
		-- 碎骨笛后先用已持有的气球合阳伞，让团队物理防护更早成型。
		'item_umbrella', 'item_violin', 'item_recipe_flower_umbrella',
		'item_nuclear_stick', 'item_recipe_gap_creator', 'item_wanbaochui',
		-- 普通万宝槌先填第六格，永久化腾出的格子再补思兼。
		'item_recipe_wanbaochui2', 'item_hakurei_ticket',
	},
	damage = {
		'item_horse_red', 'item_third_eyes', 'item_qijizhixing',
		'item_zun_glasses', 'item_recipe_tuzhushen',
		'item_camera', 'item_wanbaochui',
		'item_nuclear_stick', 'item_grudge_bow', 'item_gran_grimoire', 'item_recipe_nuetrident',
		-- 三叉戟填满常规六格，先腾出宝槌位，再组装三个跳跃底件。
		'item_recipe_wanbaochui2',
		'item_wanmeitiaoyuezhuangzhi', 'item_gap_creator',
		'item_horse_king_compressor', 'item_recipe_horse_king',
		'item_glutton_spork', 'item_recipe_trinity',
	},
}

local function RetireThirdEyes(bot)
	local slot = bot:FindItemSlot('item_third_eyes')
	local replacement = bot:FindItemSlot('item_tuzhushen')
	if slot < 0 or replacement < 0 or replacement > 5 or not bot:IsAlive() then return end
	if bot.THD_SeigaRecall or bot:IsUsingAbility() or bot:IsChanneling() then return end
	if bot:DistanceFromFountain() > 0 and bot:DistanceFromSecretShop() > 0 then return end
	-- 庇护实际到主栏后才在商店退过渡装，购买进度仍由共享框架推进。
	local eyes = bot:GetItemInSlot(slot)
	if eyes then bot:ActionImmediate_SellItem(eyes) end
end

local seed
function ItemPurchaseThink()
	local bot = GetBot()
	if bot == nil or bot:IsIllusion() then return end
	seed = seed or RandomInt(1, 999999999)
	local profile = Profile.GetProfile(bot)
	if profile == Profile.DAMAGE then RetireThirdEyes(bot) end
	ConsiderItemPurchase(routes[profile] or opening, seed)
end
