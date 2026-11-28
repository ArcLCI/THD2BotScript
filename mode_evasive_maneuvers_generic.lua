local Tasks = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local ZoneSnapshot = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/zone_snapshot')
local ExecutionConfig = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local NativePushObserver = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/native_push_observer')
local NativeBuildingGuard = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/native_push_guard')
local Siege = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/high_ground_siege')
local NativePursuitDepth = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/native_pursuit_depth')
local OpeningCombat = require(GetScriptDirectory()..'/THDFuncLib/modes/rune/opening_combat')
local CandidateDebug = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_candidate_debug')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local TeiBackstep = require(GetScriptDirectory()..'/THDFuncLib/heroes/tei/tei_backstep')
local TeiBurst = require(GetScriptDirectory()..'/THDFuncLib/heroes/tei/tei_burst')
local TeiEngagement = require(GetScriptDirectory()..'/THDFuncLib/heroes/tei/tei_engagement')
local Kasen = require(GetScriptDirectory()..'/THDFuncLib/heroes/kasen/kasen_state')
local Mokou = require(GetScriptDirectory()..'/THDFuncLib/heroes/mokou/mokou_state')
local Config = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_config')
local Controller = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_controller')
local Skill = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_avoidance')
local Clown = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/clown_avoidance')
local nativePublisherLoaded,NativeSkillPath = pcall(require,GetScriptDirectory()..'/THDFuncLib/modes/evasive/native_skill_path')
local publisherErrorAt
local function PublishNativePath(bot)
	local ok,err=false,NativeSkillPath
	if nativePublisherLoaded and type(NativeSkillPath)=='table' and type(NativeSkillPath.Pump)=='function' then
		ok,err=pcall(NativeSkillPath.Pump,bot,'evasive_get_desire')
	end
	if not ok then
		-- 模块装载/外围异常也不能阻断原GetDesire；每Bot最多30秒一条诊断。
		pcall(function()
			local now=DotaTime()
			if publisherErrorAt~=nil and now>=publisherErrorAt and now-publisherErrorAt<30 then return end
			publisherErrorAt=now
			local detail=string.sub(string.gsub(tostring(err),'[%c]',' '),1,180)
			print(string.format('[BOT][NativeSkillPathPublish] revision=J1.3 time=%.3f player=%s entry=evasive_get_desire reason=entry_error loaded=%s detail=%s',now,tostring(bot:GetPlayerID()),tostring(nativePublisherLoaded),detail))
		end)
	end
end
local Probe
if Config.IsAnyProbeEnabled() then
	Probe = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_native_probe')
end

local SourceObserver = Config.SOURCE_OBSERVATION_ENABLED and require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_circle_observer') or nil
local bot = GetBot()
if bot ~= nil then
	print(string.format('[BOT][SkillAvoidance] run=%s team=%s player=%s event=loaded enabled=%d', tostring(Config.RUN_ID), tostring(bot:GetTeam()), tostring(bot:GetPlayerID()), Config.ENABLED and Config.SKILL_AVOIDANCE_ENABLED and 1 or 0))
end
if SourceObserver ~= nil then SourceObserver.OnLoaded(bot) end
if Probe ~= nil then Probe.OnModeLoaded(bot) end

local avoidanceEnabled = Config.IsModeOverrideEnabled() or (Config.ENABLED and Config.SKILL_AVOIDANCE_ENABLED) or Config.IsAnyProbeEnabled()
local isTei = bot ~= nil and bot:GetUnitName() == 'npc_dota_hero_gyrocopter'
if bot == nil or not bot:IsHero() or bot:IsIllusion() then return end

local Hina = require(GetScriptDirectory()..'/THDFuncLib/heroes/hina/hina_state')
local Kaguya = require(GetScriptDirectory()..'/THDFuncLib/heroes/kaguya/kaguya_state')
local Ellen = require(GetScriptDirectory()..'/THDFuncLib/heroes/ellen/ellen_combat')
local Remilia = require(GetScriptDirectory()..'/THDFuncLib/heroes/remilia/remilia_state')
local Shikieiki = require(GetScriptDirectory()..'/THDFuncLib/heroes/shikieiki/shikieiki_state')
local Medicine = require(GetScriptDirectory()..'/THDFuncLib/heroes/medicine/medicine_state')
local LilyPosition = require(GetScriptDirectory()..'/THDFuncLib/heroes/lilywhite/lily_position')
local NeutralLifecycle=require(GetScriptDirectory()..'/THDFuncLib/neutral_lifecycle')
local Seiga = require(GetScriptDirectory()..'/THDFuncLib/heroes/seiga/seiga_combat')
local SeigaPortal = require(GetScriptDirectory()..'/THDFuncLib/heroes/seiga/seiga_portal')
local pendingSource=nil
local function EvaluateDesire()
	pendingSource=nil
	-- 仅保护已经发单的中立引导/扑跳；空闲、持有物品或普通增益均不申请模式。
	if NeutralLifecycle.NeedsMode(bot) then pendingSource='neutral_cast_guard';return BOT_MODE_DESIRE_ABSOLUTE+0.01 end
	-- 已发出的召回和开门只推进自己的短时生命周期。
	if Seiga.RecallProtected(bot) then pendingSource='seiga_recall';return BOT_MODE_DESIRE_ABSOLUTE+0.01 end
	if SeigaPortal.Opening(bot,'retreat') then pendingSource='seiga_portal_retreat';return BOT_MODE_DESIRE_ABSOLUTE+0.01 end
	-- 莉莉白先守护已发出的施法；站位只在下方真实技能避险之后参与竞争。
	if LilyPosition.Protected(bot) then pendingSource='lily_position';return BOT_MODE_DESIRE_ABSOLUTE+0.01 end
	Ellen.Observe(bot)
	if Ellen.Protected(bot) then pendingSource='ellen';return BOT_MODE_DESIRE_ABSOLUTE+0.01 end
	-- Q飞行与落地确认由ROAM独占；规避不在运动空隙另发移动。
	if Actions.LarvaProtected(bot) then return BOT_MODE_DESIRE_NONE end
	-- 仅为已经提交的梅蒂欣施法接管启动窗口，不能在毒/护盾持续期竞争模式。
	Medicine.Observe(bot)
	if Medicine.Protected(bot) then pendingSource='medicine';return BOT_MODE_DESIRE_ABSOLUTE+0.01 end
	local kaguyaDesire=Kaguya.GetDesire(bot)
	if kaguyaDesire>0 then pendingSource='kaguya';return kaguyaDesire end
	local shikieikiDesire=Shikieiki.GetDesire(bot)
	if shikieikiDesire>0 then pendingSource='shikieiki';return shikieikiDesire end
	local remiliaDesire=Remilia.GetDesire(bot)
	if remiliaDesire>0 then pendingSource='remilia';return remiliaDesire end
	local hinaDesire=Hina.GetDesire(bot)
	if hinaDesire>0 then pendingSource='hina';return hinaDesire end
	-- 幽幽子的ROAM负责推进跳大，规避模式不能在准备空隙竞争所有权。
	if Actions.YuyukoProtected(bot) then return BOT_MODE_DESIRE_NONE end
	local burstDesire=TeiBurst.GetDesire(bot)
	if burstDesire>BOT_MODE_DESIRE_NONE then pendingSource='tei_burst';return burstDesire end
	local engagementDesire=TeiEngagement.GetDesire(bot)
	if engagementDesire>BOT_MODE_DESIRE_MODERATE then pendingSource='tei_engagement';return engagementDesire end
	local mokouDesire = Mokou.GetDesire(bot)
	if mokouDesire > BOT_MODE_DESIRE_NONE then pendingSource='mokou';return mokouDesire end
	-- 华扇只为可立即执行的候选及已提交施法生命周期取得高优先级。
	local kasenDesire = Kasen.GetDesire(bot)
	if kasenDesire > BOT_MODE_DESIRE_NONE then pendingSource='kasen';return kasenDesire end
	-- 短转身任务须先于通用动作锁取得模式，否则Valve攻击会不断覆盖转身。
	local teiDesire = TeiBackstep.GetDesire(bot)
	if teiDesire > BOT_MODE_DESIRE_NONE then pendingSource='tei';return teiDesire end
	if bot:IsAlive() then
		local mode=bot:GetActiveMode()
		local active=Tasks.Active(bot,'evasive_maneuvers')
		local push=mode==BOT_MODE_PUSH_TOWER_TOP or mode==BOT_MODE_PUSH_TOWER_MID or mode==BOT_MODE_PUSH_TOWER_BOT
		-- 原生推进入口没有Lua Think可早退，用独立无动作守护保护已提交前摇/引导。
		if (push or (mode==BOT_MODE_EVASIVE_MANEUVERS and active and active.kind=='native_push_guard'))
		and Actions.Protected(bot,nil,true) then
			pendingSource='native_push_guard'
			-- 已提交生命周期使用极小独占余量，避免与原生紧急模式1.0平分后被换单。
			return BOT_MODE_DESIRE_ABSOLUTE+0.01
		end
	end
	local buildingStop=NativeBuildingGuard.StopDesire(bot)
	if buildingStop>0 then pendingSource='native_building_guard';return buildingStop end
	if J.IsTeiActionProtected(bot) then
		-- 普通Tei技能/物品短保护有独立归属，不能借用已经结束的W任务。
		if bot:GetActiveMode() == BOT_MODE_EVASIVE_MANEUVERS then pendingSource='tei_action_guard';return BOT_MODE_DESIRE_ABSOLUTE end
		return BOT_MODE_DESIRE_NONE
	end
	-- 下单尚未进入原生施法状态时，GetDesire 也不能清除其动作。
	if bot.THD_SagumeActionUntil ~= nil and DotaTime() < bot.THD_SagumeActionUntil then
		return bot:GetActiveMode() == BOT_MODE_EVASIVE_MANEUVERS and BOT_MODE_DESIRE_ABSOLUTE or BOT_MODE_DESIRE_NONE
	end
	if avoidanceEnabled then
		if SourceObserver ~= nil then SourceObserver.Observe(bot) end
		local probeDesire = Probe ~= nil and Probe.GetDesire(bot) or nil
		if probeDesire ~= nil and probeDesire > BOT_MODE_DESIRE_NONE then pendingSource='probe';CandidateDebug.Note('probe_desire'); return probeDesire end
		local desire = Skill.GetDesire(bot)
		if Skill.IsActive(bot) then
			pendingSource='skill'
			Controller.YieldToSkill(bot)
			return desire
		end
		-- 对照基线不新建自定义塔区任务；已经提交的显式逃生仍完成原生命周期。
		if Controller.IsActionLocked(bot) then pendingSource='tower';return Controller.GetDesire(bot) end
	end
	local portalDesire = SeigaPortal.RetreatDesire(bot)
	if portalDesire > 0 then pendingSource='seiga_portal_retreat';return portalDesire end
	-- 爱莲远射/站位在真实技能与塔区避险之后，只接管可执行任务与有界冷却衔接。
	local ellenDesire=Ellen.GetDesire(bot)
	if ellenDesire>0 then pendingSource='ellen';return ellenDesire end
	local lilyDesire=LilyPosition.GetDesire(bot)
	if lilyDesire>0 then pendingSource='lily_position';return lilyDesire end
	-- 因幡帝的普通站位最后候选，不能挡住同一规避模式中的真实避险。
	if engagementDesire>BOT_MODE_DESIRE_NONE then pendingSource='tei_engagement';return engagementDesire end
	return BOT_MODE_DESIRE_NONE
end

function GetDesire()
	ZoneSnapshot.Poll(bot)
	-- 全英雄模式评估入口：只发布观测，不申请模式或发单；内部独立节流与异常隔离。
	PublishNativePath(bot)
	NativePursuitDepth.Pump(bot)
	-- Clown使用独立R2入口，保留早苗J1.3发布和节流。
	Clown.Pump(bot)
	NativePushObserver.Observe(bot)
	local score=EvaluateDesire()
	if score<=0 and bot:IsAlive() then
		local scene=Siege.Get(bot)
		if scene and scene.exit and not bot:IsRooted() and not Actions.Protected(bot) then
			score=0.985;pendingSource='siege_regroup'
		end
	end
	-- 既有施法/规避provider先行；仅在空闲入口处理开局抢符交接后的人数劣势。
	if score<=0 then
		score=OpeningCombat.GetDesire(bot)
		if score>0 then pendingSource='opening_combat' end
	end
	local active=Tasks.Active(bot,'evasive_maneuvers')
	local source=pendingSource
	if source==nil and active and active.kind~='tei' and active.kind~='tei_action_guard' then source=active.kind end
	if score<=0 or source==nil then Tasks.Release(bot,'evasive_maneuvers','provider_released');return 0 end
	-- 路径、危险源和无进展预算仍由对应provider复核；路由层只交接候选所有权。
	local state=source=='ellen' and bot.THD_Ellen or source=='kaguya' and (bot.THD_Kaguya or bot.THD_KaguyaData) or source=='shikieiki' and bot.THD_Shikieiki or source=='remilia' and bot.THD_Remilia or source=='hina' and bot.THD_Hina or source=='tei_engagement' and bot.THD_TeiEngagement or source=='tei_burst' and bot.THD_TeiBurst or source=='mokou' and bot.THD_MokouAction or source=='kasen' and bot.THD_KasenAction or source=='skill' and bot.THD_SkillAvoidance or source=='tei' and bot.THD_TeiBackstep or bot.THD_AvoidanceControllerState or {}
	if source=='lily_position' then state=bot.THD_LilyPosition or {} end
	if source=='tei' then state=bot.THD_TeiBackstep or bot.THD_TeiBackstepPending or {} end
	return Tasks.Offer(bot,'evasive_maneuvers',score,{kind=source,reason=source=='mokou' and state.reason or source,
		key=source=='tei' and (tostring(state.actor)..':'..tostring(state.id)) or nil,
		snapshot={generation=state.generation,phase=state.phase,location=state.location or state.target or state.recoveryTarget,
			teiTask=source=='tei' and state.id or nil,teiActor=source=='tei' and state.actor or nil}})
end

function OnStart()
	Tasks.Start(bot,'evasive_maneuvers')
	local lilyTask=Tasks.Active(bot,'evasive_maneuvers')
	if lilyTask and lilyTask.kind=='tei_action_guard' then return end
	if lilyTask and (lilyTask.kind=='lily_position' or lilyTask.kind=='siege_regroup') then return end
	if Ellen.Protected(bot) then return end
	if Actions.LarvaProtected(bot) then return end
	if NeutralLifecycle.NeedsMode(bot) then return end
	if Medicine.Protected(bot) then return end
	if Shikieiki.IsActive(bot) then return end
	if Remilia.IsActive(bot) then return end
	if Hina.IsActive(bot) then return end
	if Kaguya.IsActive(bot) or Kaguya.Protected(bot) then return end
	if TeiBurst.IsActive(bot) then return end
	if Actions.TeiEngagementProtected(bot) then return end
	local task=Tasks.Active(bot,'evasive_maneuvers')
	if task and (task.kind=='ellen' or task.kind=='tei_engagement' or task.kind=='native_push_guard' or task.kind=='native_building_guard' or task.kind=='opening_combat'
		or task.kind=='seiga_recall' or task.kind=='seiga_portal_retreat') then return end
	if bot.THD_MokouAction ~= nil or Mokou.IsProtected(bot) then return end
	if Kasen.IsActive(bot) or Kasen.IsProtected(bot) then return end
	if TeiBackstep.IsActive(bot) or not avoidanceEnabled then return end
	if Probe ~= nil then Probe.OnStart(bot) end
	if not Skill.IsActive(bot) and Controller.IsActionLocked(bot) then Controller.OnStart(bot) end
end

function OnEnd()
	local task=Tasks.Active(bot,'evasive_maneuvers')
	Tasks.Release(bot,'evasive_maneuvers','mode_end')
	SeigaPortal.Release(bot,'retreat')
	if task and (task.kind=='seiga_recall' or task.kind=='seiga_portal_retreat') then return end
	if task and task.kind=='tei_action_guard' then return end
	if task and task.kind=='lily_position' then LilyPosition.OnEnd(bot);return end
	if task and task.kind=='ellen' then Ellen.OnEnd(bot);return end
	if Actions.LarvaProtected(bot) then return end
	if task and task.kind=='neutral_cast_guard' then return end
	if Medicine.Protected(bot) or (task and task.kind=='medicine') then return end
	if Shikieiki.OnEnd(bot) then return end
	if Remilia.OnEnd(bot) then return end
	if Hina.OnEnd(bot) then return end
	if Kaguya.OnEnd(bot) then return end
	if TeiBurst.OnEnd(bot) then return end
	if TeiEngagement.OnEnd(bot) then return end
	if task and (task.kind=='native_push_guard' or task.kind=='native_building_guard' or task.kind=='siege_regroup') then return end
	if task and task.kind=='opening_combat' then OpeningCombat.OnEnd(bot);return end
	if Mokou.OnEnd(bot) then return end
	if Kasen.OnEnd(bot) then return end
	if TeiBackstep.OnEnd(bot) or not avoidanceEnabled then return end
	if Probe ~= nil then Probe.OnEnd(bot) end
	Skill.OnEnd(bot)
	if Controller.IsActionLocked(bot) then Controller.OnEnd(bot) end
end

function Think()
	if LilyPosition.Protected(bot) then return end
	if Ellen.Protected(bot) then Ellen.Observe(bot);return end
	if Actions.LarvaProtected(bot) then return end
	-- 中立守护只等待真实前摇/引导和有界位移动作，不发替换命令。
	if NeutralLifecycle.NeedsMode(bot) then return end
	if Seiga.RecallProtected(bot) then Seiga.RecallThink(bot); return end
	if SeigaPortal.Opening(bot,'retreat') then SeigaPortal.RetreatThink(bot); return end
	-- 模式只观察已提交施法，不发移动或替换动作；确认后立即让出。
	if Medicine.Protected(bot) then Medicine.Observe(bot);return end
	-- Q反馈/短施法只由同一辉夜模块推进，通用规避不得覆盖转向。
	if Kaguya.Protected(bot) then Kaguya.Think(bot);return end
	-- 映姬真实前摇与替身显隐只由同一执行器观察，通用规避不能发替换移动。
	if Shikieiki.Protected(bot) then Shikieiki.Think(bot);return end
	-- W前摇、蓄力、回程间隙及E消失均只推进同一英雄执行器，禁止通用规避移动覆盖。
	if Remilia.Protected(bot) then Remilia.Think(bot);return end
	if Actions.YuyukoProtected(bot) then return end
	-- 不依赖任务候选刷新频率，已持有的爆发流程每次模式回调都推进。
	if TeiBurst.Update(bot) then return end
	if TeiEngagement.Update(bot) then return end
	if Mokou.IsProtected(bot) then Mokou.Think(bot); return end
	-- 即使任务候选已失效，也不能让规避移动覆盖正在引导或自锁的技能。
	if Kasen.IsProtected(bot) then Kasen.Update(bot); return end
	local task=Tasks.Commit(bot,'evasive_maneuvers')
	if task==nil then return end
	if task.kind=='lily_position' then LilyPosition.Think(bot);return end
	if task.kind=='neutral_cast_guard' then return end
	if task.kind=='seiga_recall' then return end
	if task.kind=='seiga_portal_retreat' then SeigaPortal.RetreatThink(bot); return end
	if task.kind=='medicine' then return end
	if task.kind=='ellen' then Ellen.Think(bot);return end
	if task.kind=='shikieiki' then Shikieiki.Think(bot);return end
	if task.kind=='remilia' then Remilia.Think(bot);return end
	if task.kind=='hina' then Hina.Think(bot);return end
	if task.kind=='kaguya' then Kaguya.Think(bot);return end
	if task.kind=='native_push_guard' then return end
	if task.kind=='native_building_guard' then NativeBuildingGuard.Think(bot);return end
	if task.kind=='siege_regroup' then
		local scene=Siege.Get(bot)
		if scene and scene.exit and not bot:IsRooted() and not Actions.Protected(bot) then
			Actions.Move(bot,scene.exit,100,'move',false,'siege_regroup')
		end
		return
	end
	if task.kind=='opening_combat' then OpeningCombat.Think(bot);return end
	if task.kind=='mokou' then Mokou.Think(bot);return end
	if task.kind=='kasen' then Kasen.Think(bot);return end
	if task.kind=='tei' then
		if not TeiBackstep.Think(bot) then TeiBackstep.ReleaseTask(bot,task) end
		return -- 失效W只释放自己的记录，其他provider在下一次正常Commit接替。
	end
	if task.kind=='tei_action_guard' then return end
	if J.IsTeiActionProtected(bot) then return end
	if not avoidanceEnabled then return end
	-- 技能规避分支也必须保护探女已提交动作的前摇与确认。
	if bot.THD_SagumeActionUntil ~= nil and DotaTime() < bot.THD_SagumeActionUntil then
		local util = require(GetScriptDirectory()..'/THDFuncLib/heroes/sagume/sagume_util')
		if util.Update(bot) then return end
	end
	if task.kind=='probe' and Probe~=nil then Probe.Think(bot);return end
	if task.kind=='skill' then if Skill.IsActive(bot) then Skill.Think(bot) end;return end
	if task.kind=='tower' then Controller.Think(bot) end
end

-- 仅观察本模式自然返回值，不参与模式选择。
GetDesire = CandidateDebug.Wrap('evasive_maneuvers', GetDesire)
