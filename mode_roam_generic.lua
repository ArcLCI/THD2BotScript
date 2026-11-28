local CandidateDebug = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_candidate_debug')
local Utils = require(GetScriptDirectory()..'/THDFuncLib/utils')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local MystiaCharge = require(GetScriptDirectory()..'/THDFuncLib/heroes/mystia/mystia_charge')
local Yuyuko = require(GetScriptDirectory()..'/THDFuncLib/heroes/yuyuko/yuyuko_state')
local Larva = require(GetScriptDirectory()..'/THDFuncLib/heroes/larva/larva_state')
local Youmu = require(GetScriptDirectory()..'/THDFuncLib/heroes/youmu/youmu_engagement')
local configLoaded, Config = pcall(require, GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_config')
if not configLoaded or type(Config) ~= 'table' then Config = {} end
local Auxiliary = require(GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_auxiliary')
local ModeDesireDebug = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_desire_debug')
local RoamDebug = require(GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_debug')

local bot = GetBot()
local activeProvider = nil
local pendingProvider = nil
local activeAuxiliarySource = 'none'
local pendingAuxiliarySource = 'none'
local Gank = nil
local routerDebugState = {}

local function RefreshBot()
	if type(GetBot) ~= 'function' then return nil end
	local ok, current = pcall(GetBot)
	if not ok or current == nil then return nil end
	bot = current
	return current
end

local function FormatDotaClock(value)
	if type(value) ~= 'number' then return 'unknown' end
	local sign = value < 0 and '-' or ''
	local tenths = math.floor(math.abs(value) * 10 + 0.5)
	local minutes = math.floor(tenths / 600)
	local seconds = (tenths % 600) / 10
	return string.format('%s%02d:%04.1f', sign, minutes, seconds)
end

local function IsGankEnabled()
	if type(Config.IsEnabled) ~= 'function' then return false end
	local ok, enabled = pcall(Config.IsEnabled)
	return ok and enabled == true
end

local function GetGankProvider()
	if Gank == nil then Gank = require(GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_gank') end
	return Gank
end

local function RouterDebugStatus(message, force)
	CandidateDebug.Note(tostring(message):match('reason=([^ ]+)') or 'roam_router')
	CandidateDebug.Detail('router_status', message)
	if Config.DEBUG ~= true then return end
	local currentBot = RefreshBot()
	local now = -9999
	local timeOk, currentTime = pcall(DotaTime)
	if timeOk and type(currentTime) == 'number' then now = currentTime end
	local shouldLog, event = RoamDebug.ShouldLogStatus(routerDebugState, message, now,
		Config.DEBUG_STATUS_HEARTBEAT_INTERVAL, force)
	if not shouldLog then return end
	local playerID = -1
	local idOk, id = pcall(function() return currentBot:GetPlayerID() end)
	if idOk and id ~= nil then playerID = id end
	local gameOk, gameTime = pcall(GameTime)
	if not gameOk or type(gameTime) ~= 'number' then gameTime = currentTime end
	local dotaValue = timeOk and type(currentTime) == 'number'
		and string.format('%.1f', currentTime) or 'unknown'
	local gameValue = type(gameTime) == 'number' and string.format('%.1f', gameTime) or 'unknown'
	print('[BOT][Roam] schema=2 pid=' .. tostring(playerID) .. ' router event=' .. tostring(event)
		.. ' ' .. tostring(message)
		.. ' dota_time=' .. dotaValue
		.. ' game_time=' .. gameValue
		.. ' dota_clock=' .. (timeOk and FormatDotaClock(currentTime) or 'unknown'))
end

local function StopGank(reason, auxiliarySource, auxiliaryDesire)
	local currentBot = RefreshBot()
	if Gank ~= nil then
		Gank.Abort(currentBot, reason, {
			auxProvider = auxiliarySource or 'none',
			auxDesire = auxiliaryDesire,
		})
	end
end

-- DEBUG 开启后在加载阶段就给出存活信号，避免资格检查前的路由拦截成为日志盲区。
RouterDebugStatus('loaded enabled=' .. tostring(IsGankEnabled()), true)

function GetDesire()
	local currentBot = RefreshBot()
	if currentBot == nil then CandidateDebug.Note('invalid_bot'); return BOT_MODE_DESIRE_NONE end
	if Actions.HinaProtected(currentBot) then return BOT_MODE_DESIRE_NONE end
	if J.IsKasenActionProtected(currentBot) then return BOT_MODE_DESIRE_NONE end
	if currentBot.THD_TeiBackstep~=nil and currentBot.THD_TeiBackstep.phase=='turn' then return BOT_MODE_DESIRE_NONE end
	if J.IsTeiActionProtected(currentBot) then
		return currentBot:GetActiveMode() == BOT_MODE_ROAM and currentBot:GetActiveModeDesire() or BOT_MODE_DESIRE_NONE
	end
	-- 每个 Bot 各自输出当前实际模式倾向，供赛后合并为统一时间序列。
	ModeDesireDebug.Think(currentBot)
	-- 现有持续施法、英雄连招和拾取租约始终优先，不受新 gank 总开关影响。
	local auxiliaryDesire, auxiliarySource = Auxiliary.GetDesire(currentBot)
	if auxiliaryDesire ~= nil and auxiliaryDesire > BOT_MODE_DESIRE_NONE then
		auxiliarySource = auxiliarySource or 'unknown'
		RouterDebugStatus('reason=auxiliary_active provider=' .. tostring(auxiliarySource)
			.. ' desire=' .. tostring(auxiliaryDesire))
		pendingProvider = 'auxiliary'
		pendingAuxiliarySource = auxiliarySource
		return auxiliaryDesire
	end
	CandidateDebug.BeginPhase('gank_router')
	CandidateDebug.Detail('auxiliary_desire', auxiliaryDesire)

	-- 辅助租约释放后先退出一次 ROAM，避免直接续接一份陈旧 gank 任务。
	if activeProvider == 'auxiliary' then
		RouterDebugStatus('reason=auxiliary_release_frame provider=' .. tostring(activeAuxiliarySource))
		pendingProvider = nil
		pendingAuxiliarySource = 'none'
		return BOT_MODE_DESIRE_NONE
	end
	if not Utils.AllowModeDesire(currentBot, 'roam') then
		RouterDebugStatus('reason=mode_switch_lock')
		if activeProvider == 'gank' then StopGank('mode_unavailable') end
		pendingProvider = nil
		return BOT_MODE_DESIRE_NONE
	end

	if not IsGankEnabled() then
		RouterDebugStatus('reason=disabled_or_invalid_config')
		if activeProvider == 'gank' then StopGank('disabled') end
		pendingProvider = nil
		return BOT_MODE_DESIRE_NONE
	end

	local desire = GetGankProvider().GetDesire(currentBot)
	if desire ~= nil and desire > BOT_MODE_DESIRE_NONE then
		pendingProvider = 'gank'
	else
		pendingProvider = nil
	end
	return desire or BOT_MODE_DESIRE_NONE
end

function OnStart()
	local currentBot = RefreshBot()
	if currentBot == nil then return end
	Utils.NoteModeStart(currentBot, 'roam')
	activeProvider = pendingProvider
	if activeProvider == 'auxiliary' then
		activeAuxiliarySource = pendingAuxiliarySource
		Auxiliary.OnStart(currentBot)
	elseif activeProvider == 'gank' then
		GetGankProvider().OnStart(currentBot)
	end
end

function OnEnd()
	local currentBot = RefreshBot()
	if currentBot == nil then return end
	if activeProvider == 'gank' and Gank ~= nil then Gank.OnEnd(currentBot, 'mode_end') end
	Auxiliary.OnEnd(currentBot)
	activeProvider = nil
	pendingProvider = nil
	activeAuxiliarySource = 'none'
	pendingAuxiliarySource = 'none'
end

function Think()
	local currentBot = RefreshBot()
	if currentBot == nil then return end
	if J.IsKasenActionProtected(currentBot) then return end
	if J.IsTeiActionProtected(currentBot) then return end
	-- Think 再检查一次独占辅助任务，确保技能前摇/引导不会被同模式的 gank 动作覆盖。
	local auxiliaryDesire, auxiliarySource = Auxiliary.Recheck(currentBot)
	if auxiliaryDesire ~= nil and auxiliaryDesire > BOT_MODE_DESIRE_NONE then
		auxiliarySource = auxiliarySource or 'unknown'
		RouterDebugStatus('reason=auxiliary_active_think provider=' .. tostring(auxiliarySource)
			.. ' desire=' .. tostring(auxiliaryDesire))
		if activeProvider == 'gank' then StopGank('auxiliary_preempted', auxiliarySource, auxiliaryDesire) end
		if activeProvider ~= 'auxiliary' or activeAuxiliarySource ~= auxiliarySource or Auxiliary.NeedsHandoff() then Auxiliary.OnStart(currentBot) end
		activeProvider = 'auxiliary'
		pendingProvider = 'auxiliary'
		activeAuxiliarySource = auxiliarySource
		pendingAuxiliarySource = auxiliarySource
		Auxiliary.Think(currentBot)
		return
	end
	if activeProvider == 'auxiliary' then return end
	if not Utils.AllowModeDesire(currentBot, 'roam') then
		if activeProvider == 'gank' then StopGank('mode_unavailable') end
		return
	end

	if not IsGankEnabled() then
		if activeProvider == 'gank' then StopGank('disabled') end
		return
	end

	local provider = activeProvider or pendingProvider
	if provider == 'gank' then
		if activeProvider == nil then
			activeProvider = 'gank'
			GetGankProvider().OnStart(currentBot)
		end
		GetGankProvider().Think(currentBot)
	end
end

-- 保留旧模式脚本暴露的全局物品查询，避免英雄技能脚本的加载顺序发生变化。
function IsItemAvailable(itemName)
	local currentBot = RefreshBot()
	if currentBot == nil then return nil end
	for slot = 0, 5 do
		local item = currentBot:GetItemInSlot(slot)
		if item ~= nil and item:GetName() == itemName then return item end
	end
	return nil
end

local ExecutionConfig=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local Execution=require(GetScriptDirectory()..'/THDFuncLib/modes/roam/roam_execution')
local Ran=require(GetScriptDirectory()..'/THDFuncLib/heroes/ran/ran_support')
local Yasaka=require(GetScriptDirectory()..'/THDFuncLib/heroes/yasaka/yasaka')
local Kokoro=require(GetScriptDirectory()..'/THDFuncLib/heroes/kokoro/kokoro')
local Initial=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/entry')
local Utsuho=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/utsuho')
local Nue=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/nue')
local function UtsuhoMoveDesire(bot,issue)
	if not bot or bot:GetUnitName()~='npc_dota_hero_sniper' then return nil end
	if Utsuho.TowerRetreat(bot,issue) then return 1.01 end
	local novaMove,towerExit,setup=Utsuho.NovaMove(bot,issue)
	if towerExit then return 1.01 end
	if novaMove then
		if setup then return 0.98 end -- 只走预站位的一步，保留普通 Q 和 R 的优先级。
		bot.THD_Initial.qStep=nil
		return bot.THD_Initial.novaMove.hero and 1.01 or 0.98
	end
	if Utsuho.SolarMove then
		local solarMove,solarExit=Utsuho.SolarMove(bot,issue)
		if solarExit then return 1.01 end
		if solarMove then return 0.99 end
	end
	if Utsuho.LaneQMove and Utsuho.LaneQMove(bot,issue) then return 0.98 end
end
local LegacyGetDesire,LegacyOnStart,LegacyOnEnd,LegacyThink=GetDesire,OnStart,OnEnd,Think
function GetDesire()
	local protectedBot=RefreshBot()
	-- 首版英雄只有已提交的前摇、引导或有界埋伏持有高优先级。
	if protectedBot and Initial.Protected(protectedBot) then return 1.01 end
	if Nue.Space(protectedBot,false) then return 0.98 end
	local utsuhoDesire=UtsuhoMoveDesire(protectedBot,false)
	if utsuhoDesire then return utsuhoDesire end
	if protectedBot then local desire=Kokoro.LifecycleDesire(protectedBot);if desire>0 then return desire end end
	if protectedBot then local desire=Yasaka.LifecycleDesire(protectedBot);if desire>0 then return desire end end
	-- 八云蓝的短施法/换旗链或梅蒂欣R受控状态保留优先级；受控Think只保护、不发替换订单。
	if protectedBot and Ran.Protected(protectedBot) then return 1.01 end
	if MystiaCharge.Active(protectedBot) then return 1.01 end
	-- 妖梦只为Q确认落地后的安全首击申请短交接，不参与普通游走评分。
	if protectedBot then local desire=Youmu.FollowDesire(protectedBot);if desire>0 then return desire end end
	-- 拉尔瓦只为已提交的技能/位移申请1.01，普通候选不参与模式竞争。
	if protectedBot then local desire=Larva.GetDesire(protectedBot);if desire>0 then return desire end end
	if protectedBot and Actions.HinaProtected(protectedBot) then return BOT_MODE_DESIRE_NONE end
	-- 已提交的跳大不走普通执行器的低频候选缓存，也不受原active mode限制。
	if protectedBot then local desire=Yuyuko.GetDesire(protectedBot);if desire>0 then return desire end end
	if protectedBot and Actions.DaiyouseiProtected(protectedBot) then
		return protectedBot:GetActiveMode()==BOT_MODE_ROAM and BOT_MODE_DESIRE_ABSOLUTE or BOT_MODE_DESIRE_NONE
	end
	if not ExecutionConfig.RoamEnabled() then return LegacyGetDesire() end
	local current=RefreshBot()
	if not current then return BOT_MODE_DESIRE_NONE end
	ModeDesireDebug.Think(current)
	return Execution.GetDesire(current)
end
function OnStart()
	local current=RefreshBot()
	if current and Initial.Protected(current) then return end
	if Nue.Space(current,false) then return end
	if UtsuhoMoveDesire(current,false) then return end
	if current and Kokoro.Protected(current) then return end
	if current and Yasaka.LifecycleDesire(current)>0 then return end
	if current and Ran.Protected(current) then return end
	if MystiaCharge.Active(current) then return end
	if current and Youmu.FollowDesire(current)>0 then Youmu.FollowModeStarted(current);return end
	-- 生命周期进入ROAM时不提交旧候选，避免辅助任务的启动动作覆盖Q。
	if current and Larva.Protected(current) then return end
	if not ExecutionConfig.RoamEnabled() then return LegacyOnStart() end
	if current then Utils.NoteModeStart(current,'roam');Execution.OnStart(current) end
end
function OnEnd()
	local current=RefreshBot()
	if current and Initial.Protected(current) then return end
	if Nue.Space(current,false) then return end
	if UtsuhoMoveDesire(current,false) then return end
	if current and Kokoro.Protected(current) then return end
	if current and Yasaka.Protected(current) then return end
	if current and Ran.Protected(current) then return end
	if current then Youmu.EndFollowMode(current,'follow_mode_preempted') end
	if current and Larva.Protected(current) then return end
	if not ExecutionConfig.RoamEnabled() then return LegacyOnEnd() end
	if current then Execution.OnEnd(current) end
end
function Think()
	local protectedBot=RefreshBot()
	if protectedBot and Initial.Protected(protectedBot) then Initial.LifecycleThink(protectedBot);return end
	if Nue.Space(protectedBot,true) then return end
	if UtsuhoMoveDesire(protectedBot,true) then return end
	-- 秦心转向/前摇/大招由英雄入口推进，禁止普通ROAM动作覆盖。
	if protectedBot and Kokoro.LifecycleDesire(protectedBot)>0 then Kokoro.Think(protectedBot);return end
	-- 前摇/群疗/退阵流程必须直接返回，不能落入旧ROAM候选发出替换订单。
	if protectedBot and Yasaka.LifecycleDesire(protectedBot)>0 then Yasaka.Think(protectedBot);return end
	if protectedBot and Ran.Protected(protectedBot) then Ran.Think(protectedBot);return end
	if MystiaCharge.Think(protectedBot,Actions,J) then return end
	-- 首击仍由英雄入口按Ex/R/E优先级只发一次；模式本身不发移动或重复攻击。
	if protectedBot and Youmu.FollowDesire(protectedBot)>0 then Youmu.FollowModeStarted(protectedBot);return end
	if protectedBot and Larva.GetDesire(protectedBot)>0 then Larva.Think(protectedBot);return end
	if protectedBot and Actions.HinaProtected(protectedBot) then return end
	if protectedBot and Yuyuko.GetDesire(protectedBot)>0 then Yuyuko.Think(protectedBot);return end
	if protectedBot and Actions.DaiyouseiProtected(protectedBot) then return end
	if not ExecutionConfig.RoamEnabled() then return LegacyThink() end
	local current=RefreshBot();if current then Execution.Think(current) end
end

-- 仅观察本模式自然返回值，不参与模式选择。
GetDesire = CandidateDebug.Wrap('roam', GetDesire)
