require(GetScriptDirectory() ..  "/thd2_item_usage")
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Scheduler = require(GetScriptDirectory()..'/thd2_scheduler')
local Consumables = require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local Acceptance = require(GetScriptDirectory()..'/THDFuncLib/acceptance_observer')
local CounterplayTrace = require(GetScriptDirectory()..'/THDFuncLib/item_counterplay_trace')
local Items = require(GetScriptDirectory()..'/THDFuncLib/generic_items')

local bot = GetBot()
local botName = bot ~= nil and bot:GetUnitName() or ""
if bot == nil or bot:IsInvulnerable()
or not bot:IsHero() or not string.find(botName, "hero") or bot:IsIllusion() then return end
if not bot.frameProcessTime then bot.frameProcessTime = 0.1 end

local function RefreshBotHandle()
    local fresh = GetBot()
    if fresh == nil or (fresh.IsNull ~= nil and fresh:IsNull()) then return true end
    if fresh:GetUnitName() ~= botName then return true end -- 旧英雄实例不接管新英雄。
    bot = fresh
    if bot.frameProcessTime == nil then bot.frameProcessTime = 0.1 end
    return false
end

-- 信使保留原生调度；只在引擎的物品入口转发本英雄。
function ItemUsageThink()
	if RefreshBotHandle() then return end
	Items.Think(bot)
end

function AbilityUsageThink()
	if RefreshBotHandle() then return end
	-- 紧急中立先检查，公共入口会让出已有施法/物品保护窗口。
	if ConsiderNeutralEmergencyItems(bot,nil,false) then return end
	pcall(CounterplayTrace.Pump,bot,'generic_ability')
	if DotaTime()<(bot.THD_CounterplayItemUntil or -90) then return end
	Acceptance.Pump(bot) -- 每秒只读一次，保护窗口内也保留观测。
	if Actions.MokouProtected(bot) or (bot.THD_MokouAction ~= nil and DotaTime() <= bot.THD_MokouAction.expires) then return end
	if Actions.RunePickupProtected(bot) then return end
	if bot:IsInvulnerable() or not bot:IsHero() or not bot:IsAlive() or not string.find(botName, "hero") or bot:IsIllusion() then return end
	if J.IsTowerEscapeActive(bot) then return end
	-- 烟/粉发单后必须等到物品消耗或冷却得到确认，英雄技能不得覆盖这段短生命周期。
	if Consumables.IsCastConfirmationPending(bot) then return end
	if bot.lastAbilityFrameProcessTime == nil then bot.lastAbilityFrameProcessTime = DotaTime() end

	local abilityThinkInterval = Scheduler.GetLowPowerThinkInterval(bot, bot.frameProcessTime, 1.25, 'ability_usage_generic')
	if DotaTime() > 30 and (DotaTime() - bot.lastAbilityFrameProcessTime < abilityThinkInterval) and bot.isBear == nil then return end

	bot.lastAbilityFrameProcessTime = DotaTime()
	Scheduler.ObserveTaskRun(bot, 'ability_usage_generic', abilityThinkInterval)
	J.PrintActionPressureStats(300)
	if BotBuild ~= nil then BotBuild.SkillsComplement() end
end
