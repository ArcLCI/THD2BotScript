-- 普通移动/普攻的意图复用；施法队列和模式任务不归此模块所有。
local A = {}
local MystiaCharge = require(GetScriptDirectory()..'/THDFuncLib/heroes/mystia/mystia_charge')
local ExecutionConfig=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/execution_config')
local Clown=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/clown_avoidance')
local NeutralLifecycle=require(GetScriptDirectory()..'/THDFuncLib/neutral_lifecycle')
local InitialLifecycle=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/lifecycle')

-- 仅记录确实提交的命令；不改变旧接口的动作、欲望或保护规则。
function A.NoteIssued(unit, kind, target, location)
	if not ExecutionConfig.ENABLED then return end
	unit.THD_ActionSequence = (unit.THD_ActionSequence or 0)+1
	unit.THD_LastIssuedAction = {sequence=unit.THD_ActionSequence, kind=kind,
		target=target, location=location, at=DotaTime()}
end

function A.Protect(unit, ability, startMargin)
	unit.THD_ActionProtection = {ability=ability, untilTime=DotaTime()+(startMargin or 0.35)}
end

-- 捡符仅保护已下单的短窗口，不借用技能保护锁抬高其它模式；危险/让出立即解锁。
function A.RunePickupProtected(unit)
	local pickup=unit and unit.THD_RunePickup
	if not pickup then return false end
	if not unit:IsAlive() or DotaTime()>=pickup.deadline or unit:GetActiveMode()~=BOT_MODE_RUNE
		or unit:GetHealth()<pickup.health-1 or GetRuneStatus(pickup.rune)~=RUNE_STATUS_AVAILABLE then
		unit.THD_RunePickup=nil;return false
	end
	return true
end

function A.ValidTarget(target)
	return target ~= nil and not target:IsNull() and target:CanBeSeen() and target:IsAlive()
end

-- 键山雏的所有权有截止时间；仅本英雄、本任务生效，状态推进由EVASIVE负责。
function A.HinaProtected(unit)
    local state=unit and unit.THD_Hina
    return state~=nil and unit:GetUnitName()=='npc_dota_hero_witch_doctor'
        and (state.kind~='spin' or state.started==true)
        and unit:IsAlive() and DotaTime()<=state.expires
end

-- 辉夜只持有本次Q预瞄/七波及已提交短施法；R场地和宝具持续期不占动作锁。
function A.KaguyaProtected(unit)
    if unit==nil or unit:GetUnitName()~='npc_dota_hero_furion' or not unit:IsAlive() then return false end
    local now=DotaTime()
    local s=unit.THD_Kaguya
    if s and s.started and now<=s.expires then return true end
    local p=unit.THD_KaguyaData and unit.THD_KaguyaData.pending
    if p and p.handle and not p.handle:IsNull()
        and (now<=p.untilAt or p.handle:IsInAbilityPhase() or p.handle:IsChanneling()) then return true end
    for _,name in ipairs({'ability_thdots_kaguya01','ability_thdots_kaguya02',
        'ability_thdots_kaguya03','ability_thdots_kaguya04'}) do
        local a=unit:GetAbilityByName(name)
        if a and (a:IsInAbilityPhase() or a:IsChanneling()) then return true end
    end
    return false
end

-- 蕾米利亚只保护已提交动作、W往返间隙与真实自锁；R持续开启不持有动作锁。
function A.RemiliaProtected(unit,ignoreInventory)
	if unit==nil or unit~=GetBot() or unit:GetUnitName()~='npc_dota_hero_warlock' or not unit:IsAlive() then return false end
	if unit:HasModifier('modifier_thdots_Remilia02_action')
	or unit:HasModifier('modifier_thdots_Remilia02_action_stage2')
	or unit:HasModifier('modifier_thdots_Remilia03_think_interval') then return true end
	local active=unit:GetCurrentActiveAbility()
	local casting=unit:IsCastingAbility() or unit:IsChanneling()
	for _,name in ipairs({'ability_thdots_remilia01','ability_thdots_remilia02','ability_thdots_remilia03',
		'ability_thdots_remilia04','ability_thdots_remilia_shard'}) do
		local ability=unit:GetAbilityByName(name)
		if ability and (ability:IsInAbilityPhase() or ability:IsChanneling() or (casting and active==ability)) then return true end
	end
	local s=unit.THD_Remilia
	local now=DotaTime()
	-- 跳跃/护盾等物品的真实前摇可能晚于确认预算，不能在预算边沿让其他模式打断。
	local pending=s and s.pending
	if pending and pending.handle and not pending.handle:IsNull()
	and (pending.handle:IsInAbilityPhase() or pending.handle:IsChanneling()) then return true end
	return (s~=nil and ((s.committed and s.phase~=nil and now<=(s.deadline or -90))
		or (s.committed and s.wMotion~=nil and now<=(s.wFlightUntil or -90))
		or (s.pending~=nil and now<(s.pending.untilAt or -90))))
		or (not ignoreInventory and now<(unit.THD_RemiliaInventoryUntil or -90))
end

-- 映姬只保护已提交施法和替身显隐；R持续减益不持锁。
function A.ShikieikiProtected(unit)
	if unit==nil or unit~=GetBot() or unit:GetUnitName()~='npc_dota_hero_storm_spirit' or not unit:IsAlive() then return false end
	for _,name in ipairs({'ability_thdots_shikieiki01','ability_thdots_shikieiki02','ability_thdots_shikieiki04'}) do
		local ability=unit:GetAbilityByName(name)
		if ability and (ability:IsInAbilityPhase() or ability:IsChanneling()) then return true end
	end
	local state=unit.THD_Shikieiki
	local pending=state and state.pending
	if pending and pending.handle and not pending.handle:IsNull()
	and (pending.handle:IsInAbilityPhase() or pending.handle:IsChanneling()) then return true end
	return pending~=nil and DotaTime()<(pending.untilAt or -90)
end

-- 梅蒂欣只保护真实前摇/引导和已发单的短启动预算；持续反伤与狂乱不持锁。
function A.MedicineProtected(unit)
	if unit==nil or unit~=GetBot() or unit:GetUnitName()~='npc_dota_hero_viper' or not unit:IsAlive() then return false end
	local p=unit.THD_Medicine and unit.THD_Medicine.pending
	if p and p.handle and not p.handle:IsNull() and
		(p.handle:IsInAbilityPhase() or p.handle:IsChanneling() or DotaTime()<(p.untilAt or -90)) then return true end
	for _,name in ipairs({'ability_thdots_medicine01','ability_thdots_medicine02','ability_thdots_medicine03',
		'ability_thdots_medicineEx','ability_thdots_medicine04'}) do
		local ability=unit:GetAbilityByName(name)
		if ability and (ability:IsInAbilityPhase() or ability:IsChanneling()) then return true end
	end
	return false
end

-- 拉尔瓦由ROAM推进Q往返/落地；只保护本机实际飞行、前摇和短确认，不锁住W/R持续期。
function A.LarvaProtected(unit)
	if unit==nil or unit~=GetBot() or unit:GetUnitName()~='npc_dota_hero_dark_willow' or not unit:IsAlive() then return false end
	if unit:HasModifier('modifier_ability_larva01_dash') then return true end
	for _,name in ipairs({'ability_thdots_larva01_1','ability_thdots_larva01_2','ability_thdots_larva02',
		'ability_thdots_larva03','ability_thdots_larva04'}) do
		local a=unit:GetAbilityByName(name)
		if a and (a:IsInAbilityPhase() or a:IsChanneling()) then return true end
	end
	local s=unit.THD_Larva
	local p=s and s.pending
	if p and p.handle and not p.handle:IsNull() and (p.handle:IsInAbilityPhase() or p.handle:IsChanneling()
		or DotaTime()<p.untilAt) then return true end
	return s~=nil and s.follow~=nil and DotaTime()<s.follow.expires
end

-- 爱莲只保护已提交启动窗口与真实前摇；E飞行和R等爆发不占动作锁。
function A.EllenProtected(unit)
	if unit==nil or unit~=GetBot() or unit:GetUnitName()~='npc_dota_hero_arc_warden' or not unit:IsAlive() then return false end
	local p=unit.THD_Ellen and unit.THD_Ellen.pending
	if p and p.handle and not p.handle:IsNull() and
		(DotaTime()<p.untilAt or p.handle:IsInAbilityPhase() or p.handle:IsChanneling()) then return true end
	for _,name in ipairs({'ability_thdots_ellen01','ability_thdots_ellen02','ability_thdots_ellen03',
		'ability_thdots_ellen03_end','ability_thdots_ellen04','void_spirit_aether_remnant'}) do
		local a=unit:GetAbilityByName(name)
		if a and (a:IsInAbilityPhase() or a:IsChanneling()) then return true end
	end
	return false
end

-- 梅蒂欣R由游戏侧换队并限制命令；只查当前八云蓝本机的实际控制状态。
function A.RanControlled(unit)
	return unit~=nil and not unit:IsNull() and unit==GetBot()
		and unit:GetUnitName()=='npc_dota_hero_puck' and unit:IsAlive()
		and unit:HasModifier('modifier_thdots_medicine04_debuff')
end

-- 八云蓝保护受控期间、已发技能与有界Q换位链；旗帜、减速及R光环不持锁。
function A.RanProtected(unit)
	if unit==nil or unit~=GetBot() or unit:GetUnitName()~='npc_dota_hero_puck' or not unit:IsAlive() then return false end
	if A.RanControlled(unit) then return true end
	local s,now=unit.THD_Ran,DotaTime()
	local p=s and s.pending
	if p and p.ability and not p.ability:IsNull() and
		(now<p.untilAt or p.ability:IsInAbilityPhase() or p.ability:IsChanneling()) then return true end
	if s and s.chain and s.chain.started and now<s.chain.deadline then return true end
	for _,name in ipairs({'ability_thdots_ran01','ability_thdots_ran02','ability_thdots_ran03',
		'ability_thdots_ran04','ability_thdots_RanEx'}) do
		local a=unit:GetAbilityByName(name)
		if a and (a:IsInAbilityPhase() or a:IsChanneling()) then return true end
	end
	return false
end

-- 神奈子只保护已提交前摇/群疗/退阵确认；普通阵地行动由ROAM租约控制。
function A.YasakaProtected(unit)
	if unit==nil or unit~=GetBot() or unit:GetUnitName()~='npc_dota_hero_zuus' or not unit:IsAlive() then return false end
	local s=unit.THD_Yasaka
	local p=s and s.pending
	if p and p.handle and not p.handle:IsNull() and (DotaTime()<p.untilAt
		or p.handle:IsInAbilityPhase() or p.handle:IsChanneling()) then return true end
	for _,name in ipairs({'ability_thdots_yasaka01','ability_thdots_yasaka02','ability_thdots_yasaka03',
		'ability_thdots_yasaka04_release','ability_thdots_yasaka04_quit',
		'ability_thdots_yasaka41','ability_thdots_yasaka42','ability_thdots_yasaka43'}) do
		local a=unit:GetAbilityByName(name)
		if a and (a:IsInAbilityPhase() or a:IsChanneling()) then return true end
	end
	return false
end

-- 秦心保护起施确认、两种R和已核定的短撤离点；E可选二段与D/F增益不占整段动作权。
function A.KokoroProtected(unit)
	if unit==nil or unit~=GetBot() or unit:GetUnitName()~='npc_dota_hero_legion_commander' or not unit:IsAlive() then return false end
	if unit:HasModifier('modifier_ability_thdots_kokoro04_caster')
	or unit:HasModifier('modifier_ability_thdots_kokoro04_caster_wanbaochui')
	or unit:HasModifier('modifier_thdots_medicine04_debuff') then return true end
	local s=unit.THD_Kokoro
	if s then
		-- 斩击后撤离点每次复核只续0.25秒；无安全点/无进展时不压住原生模式。
		if s.disengage and DotaTime()<s.disengage.untilAt then return true end
		-- 零前摇也保留发单当帧，防止另一入口在引擎处理前覆盖；不增加跨帧等待。
		if s.issuedAt==DotaTime() then return true end
		local p=s.pending
		if p and p.handle and not p.handle:IsNull() and (DotaTime()<p.untilAt
			or p.handle:IsInAbilityPhase() or p.handle:IsChanneling()) then return true end
		if s.aim and DotaTime()<s.aim.untilAt then return true end
	end
	for _,name in ipairs({'ability_thdots_kokoro01','ability_thdots_kokoro02','ability_thdots_kokoro03',
		'ability_thdots_kokoro04','ability_thdots_kokoro04_WBC','ability_thdots_kokoroEx','ability_thdots_kokoroEx_2'}) do
		local a=unit:GetAbilityByName(name)
		if a and (a:IsInAbilityPhase() or a:IsChanneling()) then return true end
	end
	return false
end

function A.Protected(unit, owner, lifecycleOnly)
	if unit == nil or unit:IsNull() or not unit:IsAlive() then return true end
	if InitialLifecycle.Protected(unit) then return true end
	if owner~='kokoro' and A.KokoroProtected(unit) then return true end
	if A.YasakaProtected(unit) then return true end
	if owner~='ran' and A.RanProtected(unit) then return true end
	if owner ~= 'mystia_charge' and unit.THD_MystiaCharge and MystiaCharge.Active(unit) then return true end
	if NeutralLifecycle.Protected(unit) then return true end
	if A.EllenProtected(unit) then return true end
	if owner~='larva' and A.LarvaProtected(unit) then return true end
	if A.MedicineProtected(unit) then return true end
	if A.RemiliaProtected(unit,owner=='remilia_inventory') then return true end
	if A.ShikieikiProtected(unit) then return true end
	if owner ~= 'hina' and A.HinaProtected(unit) then return true end
	if owner ~= 'kaguya' and A.KaguyaProtected(unit) then return true end
	if A.YuyukoProtected(unit,owner=='yuyuko_inventory') then return true end
	if A.DaiyouseiProtected(unit) then return true end
	if A.TeiBurstProtected(unit) then return true end
	if owner ~= 'tei_engagement' and A.TeiEngagementProtected(unit) then return true end
	-- 妖梦Q/R由游戏侧定时modifier驱动；保护R前摇与斩击，E/Ex增益不持整段锁。
	if unit:GetUnitName()=='npc_dota_hero_juggernaut' then
		if unit:HasModifier('modifier_thdots_youmu01_think_interval')
		or unit:HasModifier('modifier_thdots_youmu04_states') then return true end
		local ultimate=unit:GetAbilityByName('ability_thdots_youmu04')
		if ultimate and (ultimate:IsInAbilityPhase() or ultimate:IsChanneling()) then return true end
	end
	if not lifecycleOnly and A.RunePickupProtected(unit) then return true end
	-- 莲花已发单到消耗确认之间保持有界保护，确认轮询本身不经过动作入口。
	local lotus=unit.THD_LotusCast
	if lotus then
		if DotaTime()<lotus.untilAt and unit:GetHealth()>=lotus.health-1 then return true end
		unit.THD_LotusCast=nil
	end
	if A.KasenProtected(unit) then return true end
	if A.MokouProtected(unit) then return true end
	if unit:IsCastingAbility() or unit:IsChanneling() then return true end
	-- 队列仅阻止普通动作覆盖；未来的技能/施法接近不能无限抬高模式评分或暂停进展预算。
	if not lifecycleOnly then
		if unit:IsUsingAbility() then return true end
		-- 团队评估会传入其他英雄；沿用J.HasQueuedAction的自机边界，不以同队/同PlayerID推断控制权。
		-- 召唤物仍检查正在施法的状态；此通用查询不尝试枚举或猜测其队列权限。
		if unit==GetBot() then
			if unit:GetCurrentActionType() == BOT_ACTION_TYPE_USE_ABILITY then return true end
			for index=0,unit:NumQueuedActions()-1 do
				if unit:GetQueuedActionType(index)==BOT_ACTION_TYPE_USE_ABILITY then return true end
			end
		end
	end
	local ability = unit:GetCurrentActiveAbility()
	if ability ~= nil and not ability:IsNull()
	and (ability:IsInAbilityPhase() or ability:IsChanneling()) then return true end
	local now = DotaTime()
	-- 英雄模块的已提交启动窗口独立于模式；只保护pending，不锁住普攻增益期。
	local flandre,sunny=unit.flandreUltimateState,unit.sunnyUltimateState
	if flandre~=nil and flandre.phase=='pending' and now<=(flandre.pendingUntil or -90) then return true end
	if sunny~=nil and sunny.phase=='pending' and now<=(sunny.pendingUntil or -90) then return true end
	local protection = unit.THD_ActionProtection
	if protection ~= nil then
		local protectedAbility = protection.ability
		if now < protection.untilTime or (protectedAbility ~= nil and not protectedAbility:IsNull()
		and (protectedAbility:IsInAbilityPhase() or protectedAbility:IsChanneling())) then return true end
		unit.THD_ActionProtection = nil
	end
	return now < (unit.THD_SagumeActionUntil or -90)
		or now < (unit.THD_TeiActionUntil or -90)
		or (owner ~= 'tei_turn' and unit.THD_TeiBackstep ~= nil and now <= unit.THD_TeiBackstep.expires)
end

function A.TeiEngagementProtected(unit)
	local state=unit and unit.THD_TeiEngagement
	if state==nil or not unit:IsAlive() then return false end
	-- 普通站位等待不锁攻击、物品和其他模式；只保护已开始的爆发跟进。
	if state.phase=='wait' then return false end
	if DotaTime()<=state.expires then return true end
	local pending=state.pendingJump
	return pending~=nil and pending.handle~=nil and not pending.handle:IsNull()
		and (DotaTime()<=pending.expires or pending.handle:IsInAbilityPhase() or pending.handle:IsChanneling())
end

-- 只保护幽幽子的已提交跳大/真实施法及死亡灵魂阶段，不保护未提交候选。
function A.YuyukoProtected(unit,ignoreInventory)
	if unit==nil or unit:GetUnitName()~='npc_dota_hero_necrolyte' or not unit:IsAlive() then return false end
	if unit:HasModifier('modifier_thdots_yuyukoEx') then return true end
	local r=unit:GetAbilityByName('ability_thdots_yuyuko04')
	if r and (r:IsInAbilityPhase() or r:IsChanneling()) then return true end
	local s=unit.THD_Yuyuko
	local now=DotaTime()
	return (s~=nil and ((s.phase~=nil and now<=(s.deadline or -90)) or now<(s.actionUntil or -90)))
		or (not ignoreInventory and now<(unit.THD_YuyukoInventoryUntil or -90))
end

-- 因幡帝爆发准备跨越多个动作；步骤之间同样受保护，不向普通移动/物品让出空隙。
function A.TeiBurstProtected(unit)
	local state = unit and unit.THD_TeiBurst
	if state == nil or not unit:IsAlive() then return false end
	if DotaTime() <= state.expires then return true end
	local step = state.pending
	return step ~= nil and step.handle ~= nil and not step.handle:IsNull()
		and (DotaTime() <= step.confirmUntil or step.handle:IsInAbilityPhase() or step.handle:IsChanneling())
end

-- 强化攻击只持有一个短窗口；失去目标、被缴械或进入撤退即放开普通模式。
function A.DaiyouseiAttackProtected(unit)
	if unit == nil or unit:IsNull() or unit:GetUnitName() ~= 'npc_dota_hero_nyx_assassin' or not unit:IsAlive() then return false end
	local attack=unit.THD_Daiyousei and unit.THD_Daiyousei.attack
	if not attack or DotaTime()>=attack.untilAt or unit:IsDisarmed() or unit:IsStunned() or unit:IsHexed() then return false end
	local target=attack.target
	return A.ValidTarget(target) and target:GetTeam()~=unit:GetTeam() and not target:IsInvulnerable()
		and not target:IsAttackImmune() and GetUnitToUnitDistance(unit,target)<=unit:GetAttackRange()+80
		and unit:GetActiveMode()~=BOT_MODE_RETREAT
end

-- 大妖精仅保护已发单确认、真实施法及单次普攻前摇；R隐身增益不禁止普通行动。
function A.DaiyouseiProtected(unit)
	if unit == nil or unit:IsNull() or unit:GetUnitName() ~= 'npc_dota_hero_nyx_assassin' or not unit:IsAlive() then return false end
	local state = unit.THD_Daiyousei
	local pending = state and state.pending
	if pending and DotaTime() < pending.untilAt then return true end
	for _, name in ipairs({'ability_thdots_daiyousei01', 'ability_thdots_daiyousei05',
		'ability_thdots_daiyousei03', 'ability_thdots_daiyousei04'}) do
		local ability = unit:GetAbilityByName(name)
		if ability and (ability:IsInAbilityPhase() or ability:IsChanneling()) then return true end
	end
	return A.DaiyouseiAttackProtected(unit)
end

-- 妹红只保护已提交的启动窗口和真实位移/变蛋/冲锋，不锁住大招普攻增益。
function A.MokouProtected(unit)
	if unit == nil or unit:GetUnitName() ~= 'npc_dota_hero_chaos_knight' or not unit:IsAlive() then return false end
	local state = unit.THD_MokouAction
	if state ~= nil and state.phase == 'issued' and DotaTime() <= state.expires then return true end
	for _, name in ipairs({'ability_thdots_mokou01', 'ability_thdots_mokou03', 'ability_thdots_mokouEx', 'ability_thdots_mokou04'}) do
		local ability = unit:GetAbilityByName(name)
		if ability ~= nil and (ability:IsInAbilityPhase() or ability:IsChanneling()) then return true end
	end
	return unit:HasModifier('modifier_thdots_Mokou01_think_interval')
		or unit:HasModifier('modifier_phenx_egg_caster')
end

-- 只锁华扇已提交动作，不锁候选接管或鬼脉结束后的普攻增益。
function A.KasenProtected(unit)
	if unit == nil or unit:GetUnitName() ~= 'npc_dota_hero_bristleback' or not unit:IsAlive() then return false end
	if DotaTime() < (unit.THD_KasenActionUntil or -90)
	or unit:HasModifier('modifier_thdots_kasen04ex_takedamage') then return true end
	local q = unit:GetAbilityByName('ability_thdots_kasen01')
	return q ~= nil and (q:IsInAbilityPhase() or q:IsChanneling())
end

local function Distance(a, b)
	return math.sqrt((a.x-b.x)^2 + (a.y-b.y)^2)
end

function A.Forget(unit)
	if unit ~= nil then unit.THD_ActionIntent = nil end
end

-- 可选执行凭据只限制携带它的任务动作；旧英雄入口保持原有接口和优先级。
function A.CheckExecutionCredential(unit, credential)
	if credential == nil then return true end
	local state = unit and unit.THD_ModeTasks and unit.THD_ModeTasks[credential.owner]
	local task = state and state.active
	if not task or task.executionVersion ~= 2 or unit.THD_ExecutionOwner ~= credential.owner then return false,'owner_lost' end
	if unit:GetActiveMode() ~= credential.mode or task.mode ~= credential.mode then return false,'mode_changed' end
	if task.key ~= credential.key or task.generation ~= credential.generation or task.missionId ~= credential.missionId then return false,'generation_changed' end
	if not unit:IsAlive() or DotaTime() >= (task.deadline or math.huge) then return false,'dead_or_expired' end
	local objective = task.objective
	if objective and (objective:IsNull() or not objective:IsAlive()) then return false,'objective_lost' end
	return true,'owned'
end
local function TaskActionLog(unit, credential, kind, result, reason, protected, owner)
	if credential == nil or not ExecutionConfig.DEBUG then return end
	local now = DotaTime()
	local signature = credential.key..':'..tostring(credential.generation)..':'..result..':'..tostring(reason)
	local old = unit.THD_TaskActionLog
	if result ~= 'issued' and old and old.signature == signature and now-old.at < 1 then return end
	unit.THD_TaskActionLog = {signature=signature,at=now}
	local function Token(value) return tostring(value):gsub('%s','_') end
	print(string.format('[BOT][TaskAction] schema=1 run_id=%s time=%.3f pid=%d team=%d owner=%s effective_owner=%s mission_id=%s key=%s generation=%s mode=%d action=%s result=%s reason=%s credential_valid=%s protected=%s',
		ExecutionConfig.RUN_ID,now,unit:GetPlayerID(),unit:GetTeam(),Token(credential.owner),Token(owner),Token(credential.missionId),
		Token(credential.key),Token(credential.generation),unit:GetActiveMode(),kind,result,Token(reason),tostring(result~='credential_rejected'),tostring(protected==true)))
end

function A.Attack(unit, target, once, owner, credential)
	local valid, reason = A.CheckExecutionCredential(unit, credential)
	if not valid then TaskActionLog(unit,credential,'attack','credential_rejected',reason,false,owner);return false,false end
	if not A.ValidTarget(target) then TaskActionLog(unit,credential,'attack','blocked','target_invalid',false,owner);return false,false end
	if A.Protected(unit, owner) then TaskActionLog(unit,credential,'attack','blocked','protected_lifecycle',true,owner);return false,false end
	if target:IsInvulnerable() or target:IsAttackImmune() or target:HasModifier('modifier_fountain_glyph') then
		TaskActionLog(unit,credential,'attack','blocked','target_immune',false,owner);return false,false
	end
	-- 与原生Attack同用短时驻留代价；只拒绝本次普通攻击，不发STOP或替换移动。
	if not Clown.AttackAllowed(unit,target) then TaskActionLog(unit,credential,'attack','blocked','attack_safety',false,owner);return false,false end
	-- 动作仍然存活时复用；一次攻击完成回到空闲后才允许下一次攻击。
	if unit:GetCurrentActionType() == BOT_ACTION_TYPE_ATTACK and unit:GetAttackTarget() == target then
		TaskActionLog(unit,credential,'attack','reused','matching_action',false,owner)
		return true, false
	end
	unit:Action_AttackUnit(target, once == true)
	A.NoteIssued(unit,'attack',target)
	unit.THD_ActionIntent = nil
	TaskActionLog(unit,credential,'attack','issued','submitted',false,owner)
	return true, true
end

function A.Move(unit, location, tolerance, kind, force, owner, credential)
	local valid, reason = A.CheckExecutionCredential(unit, credential)
	if not valid then TaskActionLog(unit,credential,kind or 'move','credential_rejected',reason,false,owner);return false,false end
	if location == nil then TaskActionLog(unit,credential,kind or 'move','blocked','location_missing',false,owner);return false,false end
	if A.Protected(unit, owner) then TaskActionLog(unit,credential,kind or 'move','blocked','protected_lifecycle',true,owner);return false,false end
	local requested=location
	local held
	location,held=Clown.MoveGoal(unit,location,owner)
	-- 已持有的显式生命周期仍由原所有者推进；普通再入用原移动入口停在圈外。
	if held and A.Protected(unit,nil,true) then location,held=requested,false end
	if held then kind,force,owner='move',false,'clown_reentry' end
	kind = kind or 'move'
	local actionType = kind == 'direct' and BOT_ACTION_TYPE_MOVE_TO_DIRECTLY
		or kind == 'attack_move' and BOT_ACTION_TYPE_ATTACKMOVE or BOT_ACTION_TYPE_MOVE_TO
	local previous = unit.THD_ActionIntent
	local now, current = DotaTime(), unit:GetLocation()
	local mode = unit==GetBot() and unit:GetActiveMode() or BOT_MODE_NONE
	if not force and previous ~= nil and previous.kind == kind and previous.mode == mode and previous.owner==owner
	and (credential==nil or (previous.executionKey==credential.key and previous.executionGeneration==credential.generation))
	and unit:GetCurrentActionType() == actionType and Distance(previous.location, location) <= (tolerance or 100) then
		local remaining = Distance(current, previous.location)
		if previous.bestDistance - remaining >= 32 then
			previous.bestDistance, previous.progressAt = remaining, now
		end
		-- API不暴露原生移动目的地；无位移时有限重试，任务层另行判定无进展退出。
		if now - previous.progressAt < 1.2 or Distance(current, location) <= 32 then
			TaskActionLog(unit,credential,kind,'reused',held and 'clown_reentry' or 'matching_action',false,owner)
			return not held, false
		end
	end
	if kind == 'direct' then unit:Action_MoveDirectly(location)
	elseif kind == 'attack_move' then unit:Action_AttackMove(location)
	else unit:Action_MoveToLocation(location) end
	A.NoteIssued(unit,kind,nil,location)
	unit.THD_ActionIntent = {kind=kind, mode=mode, owner=owner, location=Vector(location.x,location.y,location.z),
		bestDistance=Distance(current,location), progressAt=now, executionKey=credential and credential.key,
		executionGeneration=credential and credential.generation}
	TaskActionLog(unit,credential,kind,'issued',held and 'clown_reentry' or 'submitted',false,owner)
	return not held, true
end

function A.GuardDesire(unit, mode, callback)
	return function(...)
		-- 每个英雄仅记一次版本，不扫描额外目标或打印逐帧诊断。
		if unit.THD_ModeLifecycleVersion~='MODE-LIFECYCLE-20260920-R2' then
			unit.THD_ModeLifecycleVersion='MODE-LIFECYCLE-20260920-R2'
			print(string.format('[BOT][ModeLifecycle] version=%s event=loaded team=%d player=%d dota_time=%.3f',
				unit.THD_ModeLifecycleVersion,unit:GetTeam(),unit:GetPlayerID(),DotaTime()))
		end
		local turn=unit.THD_TeiBackstep
		if A.TeiBurstProtected(unit) then return BOT_MODE_DESIRE_NONE end
		if A.TeiEngagementProtected(unit) then return BOT_MODE_DESIRE_NONE end
		if turn~=nil and (turn.phase=='await_mode' or turn.phase=='turn') and DotaTime()<=turn.expires then return BOT_MODE_DESIRE_NONE end
		-- 仅在已提交动作的生命周期内保护当前模式，不给普通收益增加全局倍率。
		if unit:IsAlive() and A.Protected(unit,nil,true) then
			return unit:GetActiveMode()==mode and BOT_MODE_DESIRE_ABSOLUTE or BOT_MODE_DESIRE_NONE
		end
		return callback(...)
	end
end

return A
