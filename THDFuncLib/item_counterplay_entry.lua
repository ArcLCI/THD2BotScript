-- 对策与救援装备的补充入口；只在英雄原有决策自然结束后调用，不注册/覆盖引擎回调。
local E = {}
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Consumables = require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/item_counterplay_trace')
local ControlTrace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')

-- 专属入口保留原来的物品/技能相对顺序；共享补充不能再次接管这些装备。
E.Owners = {
	item_ghost_balloon = {visage=true, void_spirit=true, rubick=true, sven=true, arc_warden=true, axe=true, chen=true, dark_seer=true, death_prophet=true, doom_bringer=true, earth_spirit=true, grimstroke=true, life_stealer=true, lina=true, mars=true, omniknight=true, oracle=true, undying=true, witch_doctor=true},
	-- 八云蓝在专属入口前置救援并持有确认/失败退避；通用与尾部入口不再重复接管。
	item_qijizhixing = {obsidian_destroyer=true, oracle=true, sven=true, chen=true, grimstroke=true, leshrac=true, ogre_magi=true, puck=true, rattletrap=true, weaver=true},
	item_tuzhushen = {chen=true, grimstroke=true, leshrac=true, ogre_magi=true, puck=true, rattletrap=true, weaver=true},
	-- 小恶魔在常规Q/W前主动调用同一评估器，尾部不再重复接管。
	item_pomojinlingli = {phantom_assassin=true, skywrath_mage=true, arc_warden=true, ogre_magi=true, disruptor=true, spectre=true, lich=true},
	item_morenjingjuan = {winter_wyvern=true, pugna=true, centaur=true, dazzle=true, elder_titan=true, dark_willow=true,
		dark_seer=true, lina=true, night_stalker=true, razor=true, storm_spirit=true,
		tinker=true, weaver=true, viper=true, queenofpain=true},
	item_tingshiyice = {spectre=true,tinker=true,queenofpain=true},
}

function E.Consider(bot,item,consider)
	local owners=E.Owners[item:GetName()]
	local slot=string.gsub(bot:GetUnitName(),'npc_dota_hero_','')
	if owners==nil or owners[slot] then return BOT_ACTION_DESIRE_NONE end
	if bot.THD_Sagume and bot.THD_Sagume.combo then return BOT_ACTION_DESIRE_NONE end
	if slot=='tinker' and (bot.yumemiPendingFlight or bot.yumemiGankFlightRouteActive
		or bot:HasModifier('modifier_thdots_yumemi02_think_interval')
		or bot:HasModifier('modifier_yumemi04_action')) then return BOT_ACTION_DESIRE_NONE end
	if slot=='spectre' and (bot:HasModifier('modifier_ability_thdots_nitori01')
		or DotaTime()-(bot.nitoriLastCombatActionTime or -90)<=0.15) then return BOT_ACTION_DESIRE_NONE end
	return consider(item)
end

function E.Think(bot,consider)
	pcall(Trace.Pump,bot,'shared_item_tail')
	if bot==nil or bot:IsNull() or not bot:IsAlive() or not bot:IsHero() or bot:IsIllusion()
		or bot:IsMuted() or bot:IsHexed() or J.CanNotUseAction(bot)
		or Consumables.IsCastConfirmationPending(bot) then return false end
	local now=DotaTime()
	if now<(bot.THD_CounterplayItemUntil or -90) then return false end
	if bot.THD_CounterplayTailBlockAt==now then return false end
	-- 不重入同轮，不清理任何队列；旧物品/中立物品刚提交的施法同样由保护查询阻挡。
	if bot.THD_CounterplayTailAt==now then return false end
	bot.THD_CounterplayTailAt=now
	for slot=5,0,-1 do
		local item=bot:GetItemInSlot(slot)
		if item~=nil and E.Owners[item:GetName()] and item:IsFullyCastable() then
			local desire,target,reason=E.Consider(bot,item,consider)
			if desire>0 and target~=nil then
				bot:Action_UseAbilityOnEntity(item,target)
				Actions.Protect(bot,item,0.15)
				bot.THD_CounterplayItemUntil=now+0.15
				if ControlTrace.ENABLED then pcall(ControlTrace.FinalSite,bot,item,
					'item_counterplay_entry.lua:shared_item_tail','Action_UseAbilityOnEntity',target,nil,reason) end
				return true
			end
		end
	end
	return false
end

return E
