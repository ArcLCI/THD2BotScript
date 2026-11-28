local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
-- 幽幽子只有本模块拥有跳大准备；候选不占动作，发单后逐步确认。
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Illusion = require(GetScriptDirectory()..'/THDFuncLib/illusion')
local G = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Towers = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Zones = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local SkillMovement = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_avoidance')
local Utils = require(GetScriptDirectory()..'/THDFuncLib/utils')
local Profiles = require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Consumables = require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local Backpack = require(GetScriptDirectory()..'/THDFuncLib/backpack_guard')
local Inventory = require(GetScriptDirectory()..'/THDFuncLib/heroes/yuyuko/yuyuko_inventory')
local Y = {}
Y.HERO = 'npc_dota_hero_necrolyte'
local Q,W,E,R = 'ability_thdots_yuyuko01','ability_thdots_yuyuko02','ability_thdots_yuyuko03','ability_thdots_yuyuko04'
local END = 'ability_thdots_yuyuko02_end'
local SLEEP,SPIRIT = 'modifier_thdots_yuyuko02_buff','modifier_thdots_yuyukoEx'
local LAMP,GHOST = 'modifier_item_tsundere_invulnerable','modifier_thdots_yuyuko03_aura_lyz'
local JUMP,UPGRADED_JUMP = 'item_wanmeitiaoyuezhuangzhi','item_nb9ball'
local SHIELDS={item_trinity='modifier_item_trinity_active_shield'}
local CONFIRM,PREPARE = 0.35,1.5

local function Read(unit,method,fallback,...)
	local args={...}
	local ok,value=pcall(function() return unit[method](unit,unpack(args)) end)
	if ok and value~=nil then return value end
	return fallback
end
local function Valid(unit)
	return unit~=nil and not unit:IsNull() and unit:CanBeSeen() and unit:IsAlive()
end
function Y.IsHero(bot) return bot~=nil and bot:GetUnitName()==Y.HERO and not bot:IsIllusion() end
function Y.IsSpirit(bot) return Y.IsHero(bot) and bot:IsAlive() and bot:HasModifier(SPIRIT) end
local function State(bot)
	bot.THD_Yuyuko=bot.THD_Yuyuko or {nextEntryScan=-90,retryAt=-90,itemReady={},nextLog={}}
	return bot.THD_Yuyuko
end
local function Ability(bot,name) return bot:GetAbilityByName(name) end
local function Ready(a) return a~=nil and not a:IsNull() and (a:IsItem() or a:GetLevel()>0)
	and not a:IsHidden() and a:IsActivated() and a:IsFullyCastable() end
local function Value(a,key,fallback)
	local v=Read(a,'GetSpecialValueFloat',0,key)
	return v>0 and v or fallback
end
local function Remaining(unit,name)
	local i=unit:GetModifierByName(name)
	if i==nil or i<0 then return 0 end
	return math.max(0,Read(unit,'GetModifierRemainingDuration',0,i))
end
function Y.Log(bot,event,reason)
	local s=State(bot); local key=event..':'..tostring(reason)
	if event=='reject' and DotaTime()<(s.nextLog[key] or -90) then return end
	s.nextLog[key]=DotaTime()+5
	print(string.format('[BOT][Yuyuko] run=R3 pid=%d t=%.3f event=%s reason=%s phase=%s',
		bot:GetPlayerID(),DotaTime(),event,tostring(reason),s.phase or 'idle'))
end
function Y.Item(bot,name)
	local s=State(bot)
	for slot=0,5 do
		local a=bot:GetItemInSlot(slot)
		if a and a:GetName()==name and DotaTime()>=(s.itemReady[name] or -90) then return a end
	end
end
function Y.Jump(bot) return Y.Item(bot,UPGRADED_JUMP) or Y.Item(bot,JUMP) end
local function JumpRange(jump)
	if jump==nil then return 0 end
	-- 牛逼跳服务端GetCastRange返回99999；按实际位移截断的special取保守距离。
	if jump:GetName()==UPGRADED_JUMP then return Value(jump,'AbilityCastRange',999) end
	return Value(jump,'distance',499)
end
-- 七星剑是被动过渡件；只有完成三位一体才加入主动护盾准备。
local function Shield(bot) return Y.Item(bot,'item_trinity') end
local function ShieldRemaining(bot,name)
	local modifier=SHIELDS[name]
	if not modifier or Remaining(bot,modifier)<=0 then return 0 end
	local index=bot:GetModifierByName(modifier)
	return index and index>=0 and math.max(0,bot:GetModifierStackCount(index)) or 0
end
function Y.NoteSwap(bot,item)
	if item then State(bot).itemReady[item:GetName()]=DotaTime()+6.25 end
end
function Y.Protected(bot) return Actions.YuyukoProtected(bot) end
local function CanSpell(bot)
	return bot:IsAlive() and not bot:IsStunned() and not bot:IsHexed() and not bot:IsNightmared() and not bot:IsSilenced()
end
local function RAreaBlocked(bot)
	local s=State(bot);local now=DotaTime()
	-- 只读取自身已有标记；不从游戏侧同步区域，也不把未读到解释为区域不存在。
	local marked=bot:HasModifier('modifier_ability_thdots_child02_thinker_sign')
	if marked then
		s.rAreaUntil=now+0.25
		if not s.rAreaObserved then s.rAreaObserved=true;Y.Log(bot,'r_area_seen','child02_self_modifier') end
	end
	if now<(s.rAreaUntil or -90) then
		Y.Log(bot,'reject','r_child02_area');return true
	end
	if s.rAreaObserved then s.rAreaObserved=nil;Y.Log(bot,'r_area_clear','self_marker_grace_elapsed') end
	return false
end
local function CanJump(bot)
	return CanSpell(bot) and not bot:IsMuted() and not bot:IsRooted()
		and not bot:HasModifier('modifier_item_morenjingjuan_antiblink')
end
-- 诊断只读取自身句柄；不把拆分结果接回Ready或任何决策条件。
local function GateAbilityFields(bot,a,prefix,fields)
	local exists=a~=nil;local valid=exists and not Read(a,'IsNull',true)
	local level,item,hidden,activated,full,cooldown,cost='unknown','unknown','unknown','unknown','unknown','unknown','unknown'
	if valid then
		level=Read(a,'GetLevel','unknown');item=Read(a,'IsItem','unknown')
		hidden=Read(a,'IsHidden','unknown');activated=Read(a,'IsActivated','unknown')
		full=Read(a,'IsFullyCastable','unknown');cooldown=Read(a,'GetCooldownTimeRemaining','unknown')
		cost=Read(a,'GetManaCost','unknown')
	end
	local blocked={}
	if not exists then blocked[#blocked+1]='missing_handle'
	elseif not valid then blocked[#blocked+1]='invalid_handle' end
	if valid and item~=true and type(level)=='number' and level<=0 then blocked[#blocked+1]='unlearned' end
	if hidden==true then blocked[#blocked+1]='hidden' end
	if activated==false then blocked[#blocked+1]='inactive' end
	if type(cooldown)=='number' and cooldown>0 then blocked[#blocked+1]='cooldown' end
	if type(cost)=='number' and bot:GetMana()<cost then blocked[#blocked+1]='mana' end
	if full==false then blocked[#blocked+1]='not_fully_castable' end
	if valid and (level=='unknown' or item=='unknown' or hidden=='unknown' or activated=='unknown'
	or full=='unknown' or cooldown=='unknown' or cost=='unknown') then blocked[#blocked+1]='getter_unknown' end
	local ready=valid and (item==true or (type(level)=='number' and level>0))
		and hidden==false and activated==true and full==true
	local function Add(key,value) fields[#fields+1]=prefix..'_'..key..'='..tostring(value) end
	Add('exists',exists);Add('valid',valid);Add('level',level)
	Add('hidden',hidden);Add('activated',activated)
	Add('cooldown',cooldown);Add('mana_cost',cost);Add('fully_castable',full)
	Add('ready_observed',ready);Add('blockers',#blocked>0 and table.concat(blocked,'|') or 'none')
	return ready
end
local function GateReasonCounts(reasons)
	local values={}
	for reason,count in pairs(reasons) do values[#values+1]=reason..':'..count end
	table.sort(values)
	return #values>0 and table.concat(values,',') or 'none'
end
local function BenefitPointDiagnostic(bot,record,reason)
	-- 每个真实十秒采样最多八点、每点五个目标；只序列化本轮评估已留下的值。
	local prefix=string.format('[BOT][YuyukoBenefitTrace] revision=ENTRY-BENEFIT-1 evidence=bot_visible_readonly pid=%d t=%.3f scan_id=%d point=%d',
		bot:GetPlayerID(),record.at,record.scanId,record.index)
	local function Add(fields,key,value)
		if value==nil then value='not_evaluated'
		elseif type(value)=='number' and value~=math.floor(value) then value=string.format('%.3f',value) end
		fields[#fields+1]=key..'='..tostring(value)
	end
	local fields={}
	for _,entry in ipairs({{'result_reason',reason},{'benefit_evaluated',record.benefitReached==true},
		{'no_benefit_subreason',record.subreason},{'landing_x',record.point.x},{'landing_y',record.point.y},
		{'origin_distance',record.originDistance},{'points_total',record.pointsTotal},
		{'cast_point',record.cast},{'channel_time',record.channel},{'prediction_delay',record.delay},
		{'effect_radius',record.radius},{'explosion_radius',record.explosionRadius},{'damage_multi',record.multi},
		{'effective_targets',record.n},{'single_hit_kill',record.kill},{'effective_explosions',record.explosions},
		{'hero_coverage_ok',record.heroCoverage},{'kill_ok',record.kill},{'creep_explosion_ok',record.creepBenefit},
		{'heroes_required',2},{'explosions_required',2},{'kill_damage_margin',1.15},
		{'creeps_snapshot',record.creeps},{'targets_processed',record.targetsTotal},
		{'targets_recorded',#record.targets},{'targets_omitted',record.targetsTotal-#record.targets},
		{'target_exclusions',GateReasonCounts(record.exclusions)}}) do Add(fields,entry[1],entry[2]) end
	print(prefix..' event=point '..table.concat(fields,' '))
	for index,target in ipairs(record.targets) do
		fields={}
		for _,entry in ipairs({{'target_index',index},{'target_pid',target.pid},{'target_valid',target.valid},
			{'included',target.included},{'exclude_reason',target.exclude},
			{'current_distance',target.distance},{'predicted_distance',target.predictedDistance},
			{'prediction_source',target.predictionSource},{'invulnerable',target.invulnerable},
			{'magic_immune',target.magicImmune},{'magic_immune_used',target.magicImmuneUsed},
			{'prediction_distance_used',target.predictionDistanceUsed},{'sleep_remaining',target.sleep},
			{'move_locked_remaining',target.moveLocked},{'move_lock_unknown',target.moveLockUnknown},
			{'move_lock_raw_remaining',target.moveLockRemaining},{'disabled_remaining',target.disabled},
			{'hp_for_damage',target.hp},{'max_hp_for_damage',target.maxHp},{'hp_for_comparison',target.comparisonHp},
			{'kill_damage',target.damage},{'kill_required_damage',target.requiredDamage},
			{'kill_damage_ok',target.damageOk},{'kill_lock_ok',target.lockOk},
			{'kill_ok',target.kill},{'kill_subreason',target.killSubreason}}) do Add(fields,entry[1],entry[2]) end
		print(prefix..' event=target '..table.concat(fields,' '))
	end
end
local function GateDiagnostic(bot,site,reason,snapshot,scan)
	local s=State(bot);local fields={}
	local function Add(key,value) fields[#fields+1]=key..'='..tostring(value) end
	Add('phase',s.phase or 'idle');Add('hero_level',bot:GetLevel());Add('mana',bot:GetMana())
	local rReady=GateAbilityFields(bot,Ability(bot,R),'r',fields)
	GateAbilityFields(bot,Ability(bot,W),'w',fields)
	local heroes=0
	for _,v in ipairs(snapshot.enemies) do if v.hero then heroes=heroes+1 end end
	Add('visible_enemies',#snapshot.enemies);Add('eligible_heroes',heroes)
	if scan then
		-- 只在十秒采样帧检查自有0..14槽；主包、背包、仓库及换槽等待分别保留。
		local items={}
		for slot=0,14 do
			local a=bot:GetItemInSlot(slot);local name=a and Read(a,'GetName','unknown')
			if (name==JUMP or name==UPGRADED_JUMP or name=='item_tsundere') and not items[name] then
				items[name]={ability=a,slot=slot,wait=math.max(0,(s.itemReady[name] or -90)-DotaTime())}
			end
		end
		local jumpName=scan.jump and Read(scan.jump,'GetName','unknown')
		local jump=items[jumpName] or items[UPGRADED_JUMP] or items[JUMP]
		if not scan.jump and items[JUMP] and (not jump or items[JUMP].slot<jump.slot) then jump=items[JUMP] end
		local lamp=items['item_tsundere']
		local function Availability(selected,observed)
			if selected then return 'main_selected' end
			if not observed then return 'missing' end
			if observed.slot>=9 then return 'stash' end
			if observed.slot>=6 then return 'backpack' end
			if observed.wait>0 then return 'swap_wait' end
			return 'not_selected'
		end
		Add('jump_selected',scan.jump~=nil);Add('jump_name',jumpName or (jump and Read(jump.ability,'GetName','unknown')) or 'none')
		Add('jump_base_slot',items[JUMP] and items[JUMP].slot or -1)
		Add('jump_upgraded_slot',items[UPGRADED_JUMP] and items[UPGRADED_JUMP].slot or -1)
		Add('jump_base_swap_wait',items[JUMP] and items[JUMP].wait or 0)
		Add('jump_upgraded_swap_wait',items[UPGRADED_JUMP] and items[UPGRADED_JUMP].wait or 0)
		Add('jump_slot',jump and jump.slot or -1);Add('jump_swap_wait',jump and jump.wait or 0)
		Add('lamp_selected',scan.lamp~=nil);Add('lamp_slot',lamp and lamp.slot or -1);Add('lamp_swap_wait',lamp and lamp.wait or 0)
		Add('jump_availability',Availability(scan.jump,jump));Add('lamp_availability',Availability(scan.lamp,lamp))
		local jumpReady=GateAbilityFields(bot,scan.jump or (jump and jump.ability),'jump',fields)
		local lampReady=GateAbilityFields(bot,scan.lamp or (lamp and lamp.ability),'lamp',fields)
		local blocked={}
		if not rReady then blocked[#blocked+1]='r' end
		if not scan.jump or not jumpReady then blocked[#blocked+1]='jump' end
		if not scan.lamp or not lampReady then blocked[#blocked+1]='lamp' end
		if not CanJump(bot) then blocked[#blocked+1]='can_jump' end
		Add('entry_blockers',#blocked>0 and table.concat(blocked,'|') or 'none')
		for _,entry in ipairs({{'stunned','IsStunned'},{'hexed','IsHexed'},{'nightmared','IsNightmared'},
			{'silenced','IsSilenced'},{'muted','IsMuted'},{'rooted','IsRooted'}}) do Add(entry[1],Read(bot,entry[2],'unknown')) end
		Add('antiblink',bot:HasModifier('modifier_item_morenjingjuan_antiblink'))
		Add('scan_started',scan.generated~=nil)
		Add('points_generated',scan.generated or 'not_scanned');Add('skipped_under_120',scan.skipped or 'not_scanned')
		Add('evaluated',scan.evaluated or 'not_scanned');Add('evaluate_accepted',scan.accepted or 'not_scanned')
		Add('evaluate_rejects',scan.rejects and GateReasonCounts(scan.rejects) or 'not_scanned')
		Add('selected_reason',scan.selectedReason or 'none')
		Add('scan_id',scan.sequence);Add('benefit_revision','ENTRY-BENEFIT-1')
		Add('benefit_point_limit',8);Add('benefit_target_limit',5)
		Add('benefit_points_logged',scan.generated~=nil and scan.benefitLogged or 'not_scanned')
		Add('benefit_points_omitted',scan.generated~=nil and scan.benefitOmitted or 'not_scanned')
	end
	print(string.format('[BOT][YuyukoGateTrace] revision=ENTRY-GATES-1 evidence=bot_visible_readonly pid=%d t=%.3f site=%s reason=%s %s',
		bot:GetPlayerID(),DotaTime(),site,reason,table.concat(fields,' ')))
end
local function Enemies(bot,range)
	local units={}
	-- 原始威胁列表保留幻象；进攻计数另行过滤，敌人不可见时不读其属性。
	for _,u in ipairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
		if Valid(u) and GetUnitToUnitDistance(bot,u)<=range then units[#units+1]=u end
	end
	return units
end
local function Snapshot(bot)
	local jumpRange=JumpRange(Y.Jump(bot))
	local heroRange=math.max(1600,jumpRange+1200)
	local creepRange=math.max(1600,jumpRange+Value(Ability(bot,R),'effect_radius',650))
	local result={enemies={},allies={},creeps={},towers={},zones=Zones.Get(bot),at=DotaTime(),incoming=false}
	for _,p in ipairs(bot:GetIncomingTrackingProjectiles()) do
		if not p.is_attack and (not Valid(p.caster) or p.caster:GetTeam()~=bot:GetTeam()) then result.incoming=true end
	end
	for _,u in ipairs(Enemies(bot,heroRange)) do
		local c=Control.Query(u)
		local disabled=c.valid and not c.casting.unknown and c.casting.remaining or 0
		local sleep=Remaining(u,SLEEP)
		result.enemies[#result.enemies+1]={unit=u,location=u:GetLocation(),disabled=math.max(disabled,sleep),
			moveLocked=c.valid and not c.movement.unknown and c.movement.remaining or 0,
			-- 保留控制查询的原始未知标记供限频诊断，不改变moveLocked的既有取值。
			moveLockUnknown=not c.valid or c.movement.unknown,moveLockRemaining=c.valid and c.movement.remaining or 'unknown',
			hero=Illusion.IsEnemyHeroCandidate(bot,u),sleep=sleep,
			-- 原生估计可能不了解自定义技能，仅作伤害风险下界，另加未知法术余量。
			dps=math.max(u:GetAttackDamage()/math.max(0.2,u:GetSecondsPerAttack()),
				Read(u,'GetEstimatedDamageToTarget',0,false,bot,1,DAMAGE_TYPE_ALL))}
	end
	-- 升级跳跃后的落点威胁可能在1600以外；先按距离过滤可见列表，不能把Nearby半径传大。
	for _,u in ipairs(UnitScan.Units(UNIT_LIST_ALLIED_HEROES)) do
		if u~=bot and Valid(u) and GetUnitToUnitDistance(bot,u)<=heroRange and not u:IsIllusion() then result.allies[#result.allies+1]=u end
	end
	local seen={}
	local creepLists=creepRange>1600 and {UnitScan.Nearby(bot,UNIT_LIST_ENEMY_CREEPS,creepRange),UnitScan.Nearby(bot,UNIT_LIST_NEUTRAL_CREEPS,creepRange)}
		or {bot:GetNearbyCreeps(1600,true),bot:GetNearbyNeutralCreeps(1600)}
	for _,list in ipairs(creepLists) do
		for _,u in ipairs(list) do
			if Valid(u) and not seen[u] and GetUnitToUnitDistance(bot,u)<=creepRange then result.creeps[#result.creeps+1]=u;seen[u]=true end
		end
	end
	local obs=Towers.Observe(bot,'yuyuko_entry')
	result.available=obs.available
	result.towers=obs.towers
	return result
end
local function SafePoint(bot,point,snapshot)
	if not IsLocationPassable(point) or not IsLocationVisible(point) then return false,'terrain_or_fog' end
	if G.Distance(point,Utils.GetEnemyFountainTpPoint())<1600 then return false,'enemy_fountain' end
	if not snapshot.available then return false,'tower_unknown' end
	for _,tower in ipairs(snapshot.towers) do if G.PointInCircle(point,tower,96) then return false,'tower' end end
	for _,zone in ipairs(snapshot.zones) do
		if zone.expiresAt>DotaTime() and G.PointInCircle(point,zone,96) then return false,'observed_skill_zone' end
	end
	return true
end
local function Evaluate(bot,point,snapshot,preparing,spirit,benefitTrace)
	local r=Ability(bot,R)
	local cast=Read(r,'GetCastPoint',2)
	local channel=Read(r,'GetChannelTime',2)
	local delay=cast+(preparing and 0.4 or 0)
	local result={landing=point,targets={},damageRisk=0,interruptRisk=0,
		protectionRemaining=Remaining(bot,LAMP),requiredWindow=delay+channel+0.3,reason='no_benefit'}
	if benefitTrace then benefitTrace.cast=cast;benefitTrace.channel=channel;benefitTrace.delay=delay end
	local shield=Shield(bot)
	result.shieldBudget=shield and ShieldRemaining(bot,shield:GetName()) or 0
	-- 候选允许计划使用可用护盾；发单后必须确认剩余护盾，不能凭冷却开始算成功。
	if preparing and shield and result.shieldBudget<=0 and Ready(shield) then
		result.shieldBudget=Value(shield,'active_shield_value',0);result.shieldPlanned=true
	end
	if not spirit then
		local safe,why=SafePoint(bot,point,snapshot)
		if not safe then return nil,why end
		if snapshot.incoming then return nil,'incoming_spell' end
	end
	local radius=Value(r,'effect_radius',650)-80
	local multi=Value(r,'damage_multi',0.5)
	if benefitTrace then benefitTrace.radius=radius;benefitTrace.multi=multi;benefitTrace.creeps=#snapshot.creeps end
	local allies,kill,explosions,free=0,false,0,0
	for _,u in ipairs(snapshot.allies) do
		if Valid(u) and G.Distance(point,u:GetLocation())<=900 and not u:IsStunned() and u:GetHealth()/u:GetMaxHealth()>0.25
		and (u:WasRecentlyDamagedByAnyHero(3) or (Valid(u:GetAttackTarget()) and u:GetAttackTarget():IsHero())) then allies=allies+1 end
	end
	for _,v in ipairs(snapshot.enemies) do
		local u=v.unit
		local valid=Valid(u);local targetTrace
		if benefitTrace and v.hero then
			benefitTrace.targetsTotal=benefitTrace.targetsTotal+1
			if #benefitTrace.targets<5 then
				targetTrace={valid=valid,pid='unknown',included=false,exclude=valid and 'not_evaluated' or 'invalid_or_unseen',
					sleep=v.sleep,moveLocked=v.moveLocked,moveLockUnknown=v.moveLockUnknown,moveLockRemaining=v.moveLockRemaining,disabled=v.disabled}
				if valid then targetTrace.pid=Read(u,'GetPlayerID','unknown') end
				benefitTrace.targets[#benefitTrace.targets+1]=targetTrace
			end
			if not valid then benefitTrace.exclusions.invalid_or_unseen=(benefitTrace.exclusions.invalid_or_unseen or 0)+1 end
		end
		if valid then
			local distance=G.Distance(point,u:GetLocation())
			local active=u:GetCurrentActiveAbility()
			-- 不能把原版槽位的技能类别当作THD控制；近处可见施法统一保守避让。
			if not spirit and distance<1200 and active~=nil
			and (active:IsInAbilityPhase() or active:IsChanneling()) then return nil,'visible_enemy_cast' end
			local projected=v.moveLocked>=delay and u:GetLocation() or u:GetExtrapolatedLocation(delay)
			-- 按原短路顺序保存判定输入；日志补读只写诊断，不回流到收益条件。
			local invulnerable,magicImmune,predictedDistance
			if v.hero then
				invulnerable=u:IsInvulnerable()
				if not invulnerable then
					magicImmune=u:IsMagicImmune()
					if not magicImmune then predictedDistance=G.Distance(point,projected) end
				end
			end
			if targetTrace then
				targetTrace.distance=distance;targetTrace.invulnerable=invulnerable
				targetTrace.magicImmune=magicImmune;targetTrace.magicImmuneUsed=not invulnerable
				if invulnerable then targetTrace.magicImmune=Read(u,'IsMagicImmune','unknown') end
				targetTrace.predictedDistance=predictedDistance or G.Distance(point,projected)
				targetTrace.predictionDistanceUsed=not invulnerable and not magicImmune
				targetTrace.predictionSource=v.moveLocked>=delay and 'locked_current' or 'extrapolated'
			end
			if benefitTrace and v.hero then
				local excluded=invulnerable and 'invulnerable' or magicImmune and 'magic_immune'
					or predictedDistance>radius and 'predicted_out_of_radius' or nil
				if excluded then benefitTrace.exclusions[excluded]=(benefitTrace.exclusions[excluded] or 0)+1 end
				if targetTrace then targetTrace.exclude=excluded or 'none' end
			end
			if v.hero and not invulnerable and not magicImmune and predictedDistance<=radius then
				result.targets[#result.targets+1]=u
				-- 只使用一次命中的保守斩杀量，不预订所有随机伤害次数。
				local maxHp,hp=u:GetMaxHealth(),u:GetHealth()
				local damage=u:GetActualIncomingDamage((maxHp-hp)*multi,DAMAGE_TYPE_PURE)
				local comparisonHp=u:GetHealth()
				if damage>=comparisonHp*1.15 and v.moveLocked>=delay then kill=true end
				if targetTrace then
					targetTrace.included=true;targetTrace.hp=hp;targetTrace.maxHp=maxHp;targetTrace.comparisonHp=comparisonHp
					targetTrace.damage=damage;targetTrace.requiredDamage=comparisonHp*1.15
					targetTrace.damageOk=damage>=comparisonHp*1.15;targetTrace.lockOk=v.moveLocked>=delay
					targetTrace.kill=targetTrace.damageOk and targetTrace.lockOk
					targetTrace.killSubreason=not targetTrace.damageOk and (not targetTrace.lockOk and 'damage_and_move_lock_short' or 'damage_short')
						or not targetTrace.lockOk and 'move_lock_short' or 'none'
				end
			end
			if distance<=1000 then
				local exposure=math.max(0,result.requiredWindow-v.disabled)
				if exposure>0.3 then
					free=free+1
					result.interruptRisk=result.interruptRisk+exposure/result.requiredWindow
				end
				-- 提灯只扣除已确认的剩余防伤时间，不把龙星/E换算成全程免控。
				-- 控制与提灯都从现在起计时，重叠部分不能当作串行保护相加。
				local uncovered=math.max(0,result.requiredWindow-math.max(v.disabled,result.protectionRemaining))
				result.damageRisk=result.damageRisk+v.dps*uncovered*0.65
					+bot:GetMaxHealth()*0.08*math.min(1,exposure)
			end
		end
	end
	for _,creep in ipairs(snapshot.creeps) do
		if Valid(creep) and not creep:IsInvulnerable() and not creep:IsAncientCreep()
		and G.Distance(point,creep:GetLocation())<=radius then
			for _,target in ipairs(result.targets) do
				if GetUnitToUnitDistance(creep,target)<=Value(r,'damage_radius',550)-80 then explosions=explosions+1;break end
			end
		end
	end
	local n=#result.targets
	if benefitTrace then
		benefitTrace.benefitReached=true;benefitTrace.n=n;benefitTrace.kill=kill;benefitTrace.explosions=explosions
		benefitTrace.heroCoverage=n>=2;benefitTrace.creepBenefit=explosions>=2
		benefitTrace.explosionRadius=Value(r,'damage_radius',550)-80
		benefitTrace.subreason=n==0 and 'zero_effective_targets'
			or n<2 and not kill and explosions<2 and 'single_target_no_kill_insufficient_explosions' or 'none'
	end
	if n==0 or (n<2 and not kill and explosions<2) then return nil,'no_benefit' end
	if not spirit then
		if free>=2 then return nil,'multiple_uncovered_enemies' end
		if allies==0 and not (kill and free==0) then return nil,'no_engaged_support' end
		if free>0 and (allies<2 or result.interruptRisk>0.65) then return nil,'control_window_short' end
		if bot:GetHealth()+result.shieldBudget-result.damageRisk<bot:GetMaxHealth()*0.25 then return nil,'damage_budget' end
	end
	result.reason=kill and 'single_hit_kill' or n>=2 and 'hero_coverage' or 'creep_explosion'
	result.benefit=n*100+math.min(explosions,3)*20+(kill and 80 or 0)
	return result
end
local function Better(a,b,origin)
	if b==nil then return true end
	if math.abs(a.interruptRisk-b.interruptRisk)>0.05 then return a.interruptRisk<b.interruptRisk end
	if math.abs(a.damageRisk-b.damageRisk)>100 then return a.damageRisk<b.damageRisk end
	if a.benefit~=b.benefit then return a.benefit>b.benefit end
	return G.Distance(origin,a.landing)<G.Distance(origin,b.landing)
end
local function Toward(a,b,distance)
	local len=G.Distance(a,b)
	if len<1 then return a end
	return a+(b-a)*(math.min(distance,len)/len)
end
local function GhostUseful(bot,snapshot)
	local physical,casters=0,0
	for _,v in ipairs(snapshot.enemies) do
		local u=v.unit
		if Valid(u) and GetUnitToUnitDistance(bot,u)<800 then
			if u:GetAttackTarget()==bot then physical=physical+1 end
			if u:IsUsingAbility() or u:IsChanneling() then casters=casters+1 end
		end
	end
	return physical>0 and casters==0
end
function Y.FindEntry(bot,snapshot,diagnosticSimulation)
	local r,jump,lamp=Ability(bot,R),Y.Jump(bot),Y.Item(bot,'item_tsundere')
	-- 隔离模拟会临时改快照，不占真实进场诊断额度；原因变化也不绕过十秒节流。
	local s=State(bot);local diagnostic
	if not diagnosticSimulation and DotaTime()>=(s.nextEntryGateDiagnostic or -90) then
		s.nextEntryGateDiagnostic=DotaTime()+10;s.entryGateDiagnosticSequence=(s.entryGateDiagnosticSequence or 0)+1
		diagnostic={jump=jump,lamp=lamp,sequence=s.entryGateDiagnosticSequence,at=DotaTime(),benefitLogged=0,benefitOmitted=0}
	end
	if not Ready(r) or not Ready(jump) or not Ready(lamp) or not CanJump(bot) then
		if diagnostic then GateDiagnostic(bot,'entry','entry_items_not_ready',snapshot,diagnostic) end
		return nil,'entry_items_not_ready'
	end
	local origin=bot:GetLocation()
	-- 使用实际物品special，不把服务端GetCastRange=0解释为不能跳跃。
	local range=JumpRange(jump)
	local points={}
	for i,v in ipairs(snapshot.enemies) do
		if v.hero then
			points[#points+1]=Toward(origin,v.location,range-24)
			points[#points+1]=Toward(origin,Toward(v.location,origin,380),range-24)
			for j=i+1,math.min(#snapshot.enemies,i+4) do
				local other=snapshot.enemies[j]
				if other.hero then points[#points+1]=Toward(origin,Toward((v.location+other.location)*0.5,origin,240),range-24) end
			end
		end
	end
	if diagnostic then diagnostic.generated=#points;diagnostic.skipped=0;diagnostic.evaluated=0;diagnostic.accepted=0;diagnostic.rejects={} end
	local best,reason=nil,'no_landing'
	for pointIndex,point in ipairs(points) do
		if G.Distance(origin,point)>=120 then
			local benefitTrace
			if diagnostic then
				if diagnostic.benefitLogged<8 then
					diagnostic.benefitLogged=diagnostic.benefitLogged+1
					benefitTrace={at=diagnostic.at,scanId=diagnostic.sequence,index=pointIndex,point=point,pointsTotal=#points,
						originDistance=G.Distance(origin,point),targets={},targetsTotal=0,exclusions={}}
				else diagnostic.benefitOmitted=diagnostic.benefitOmitted+1 end
			end
			local candidate,why=Evaluate(bot,point,snapshot,true,false,benefitTrace)
			if benefitTrace then BenefitPointDiagnostic(bot,benefitTrace,candidate and candidate.reason or why) end
			if diagnostic then
				diagnostic.evaluated=diagnostic.evaluated+1
				if candidate then diagnostic.accepted=diagnostic.accepted+1
				else local rejected=why or 'unknown';diagnostic.rejects[rejected]=(diagnostic.rejects[rejected] or 0)+1 end
			end
			if candidate and Better(candidate,best,origin) then best=candidate else reason=why or reason end
		elseif diagnostic then diagnostic.skipped=diagnostic.skipped+1
		end
	end
	if best then
		best.jumpItem=jump:GetName()
		local shield=Shield(bot)
		best.shieldItem=shield and Ready(shield) and ShieldRemaining(bot,shield:GetName())<=0 and shield:GetName() or nil
		best.ghost=bot:HasModifier('modifier_item_aghanims_shard') and Ready(Ability(bot,E)) and GhostUseful(bot,snapshot)
		local mana=r:GetManaCost()+(best.ghost and Ability(bot,E):GetManaCost() or 0)
		if bot:GetMana()<mana then
			if diagnostic then GateDiagnostic(bot,'entry','mana_reserve',snapshot,diagnostic) end
			return nil,'mana_reserve'
		end
	end
	if diagnostic then
		diagnostic.selectedReason=best and best.reason
		GateDiagnostic(bot,'entry',best and 'candidate_selected' or reason,snapshot,diagnostic)
	end
	return best,reason
end
local function Release(bot,reason,failed)
	local s=State(bot)
	Y.Log(bot,'release',reason)
	if failed then s.retryAt=DotaTime()+2;s.failedPoint=s.candidate and s.candidate.landing end
	if s.jumped and failed then s.recoverUntil=DotaTime()+2;s.recoverPoint=s.entryOrigin end
	s.phase,s.pending,s.candidate,s.jumped,s.channelAt,s.phaseSeen,s.effectSeen=nil,nil,nil,nil,nil,nil,nil
	s.deadline=nil;s.lane=nil;s.rCheckAt=nil;s.rCheckPoint=nil
	Backpack.Release(bot,'yuyuko_cast')
end
local function Issue(bot,a,kind,target)
	local s=State(bot)
	if kind=='location' then bot:Action_UseAbilityOnLocation(a,target)
	elseif kind=='entity' then bot:Action_UseAbilityOnEntity(a,target)
	else bot:Action_UseAbility(a) end
	Actions.NoteIssued(bot,'ability',kind=='entity' and target or nil,kind=='location' and target or nil)
	if Trace.ENABLED then
		pcall(Trace.FinalSite,bot,a,'yuyuko_state.lua:Issue',
			kind=='entity' and 'Action_UseAbilityOnEntity' or kind=='location' and 'Action_UseAbilityOnLocation' or 'Action_UseAbility',target,nil,'yuyuko_R3')
	end
	s.orderAt=DotaTime()
	-- 仅用于退出诊断关联，不参与动作选择；计数只覆盖本模块发单。
	s.issueSequence=(s.issueSequence or 0)+1;s.lastIssuedName=a:GetName()
	if a:GetName()==R then s.rOrderSequence=(s.rOrderSequence or 0)+1;s.rOrderAt=DotaTime() end
	Y.Log(bot,'order',a:GetName())
end
local R_TRACE_MODIFIERS={
	'modifier_ability_thdots_Jyoon_2_stunned','modifier_ability_thdots_Jyoon_2_silence',
	'modifier_ability_thdots_Jyoon_2_rooted','modifier_fear','modifier_ability_thdots_Jyoon_2_fear',
	'modifier_ability_thdots_Jyoon_2_disarm','modifier_ability_thdots_tojiko05_debuff',
	'modifier_ability_thdots_child02_thinker_sign','modifier_ability_thdots_child02_thinker_debuff','modifier_silence',
}
local function RTraceSnapshot(bot,event,record)
	local s=State(bot);local r=Ability(bot,R);local active=bot:GetCurrentActiveAbility()
	local fields={}
	local function Add(k,v) fields[#fields+1]=k..'='..tostring(v) end
	Add('alive',bot:IsAlive());Add('action',Read(bot,'GetCurrentActionType','unknown'))
	Add('queued',Read(bot,'NumQueuedActions','unknown'));Add('active',active and Read(active,'GetName','unknown') or 'none')
	for _,entry in ipairs({{'stunned','IsStunned'},{'silenced','IsSilenced'},{'hexed','IsHexed'},
		{'nightmared','IsNightmared'},{'rooted','IsRooted'},{'using','IsUsingAbility'},{'unit_channel','IsChanneling'}}) do
		Add(entry[1],Read(bot,entry[2],'unknown'))
	end
	Add('r_phase',Read(r,'IsInAbilityPhase','unknown'));Add('r_channel',Read(r,'IsChanneling','unknown'))
	Add('r_cd',Read(r,'GetCooldownTimeRemaining','unknown'));Add('mana',bot:GetMana())
	Add('effect',bot:HasModifier('modifier_thdots_yuyuko04_think_interval'));Add('spirit',bot:HasModifier(SPIRIT))
	Add('r_order_seq',s.rOrderSequence or 0);Add('exit_r_order_seq',record.orderSequence)
	Add('new_local_r_order',(s.rOrderSequence or 0)>record.orderSequence)
	Add('local_issue_seq',s.issueSequence or 0);Add('last_local_issue',s.lastIssuedName or 'none')
	Add('r_order_at',s.rOrderAt or -90)
	local modifiers={}
	for _,name in ipairs(R_TRACE_MODIFIERS) do
		if bot:HasModifier(name) then modifiers[#modifiers+1]=name..':'..string.format('%.3f',Remaining(bot,name)) end
	end
	Add('modifiers',#modifiers>0 and table.concat(modifiers,'|') or 'none_observed')
	print(string.format('[BOT][YuyukoRTrace] revision=R-EXIT-1 pid=%d t=%.3f exit_id=%d event=%s elapsed=%.3f %s',
		bot:GetPlayerID(),DotaTime(),record.id,event,DotaTime()-record.at,table.concat(fields,' ')))
end
local function BeginRExitTrace(bot)
	local s=State(bot)
	if s.rExitTrace then RTraceSnapshot(bot,'superseded',s.rExitTrace) end
	s.rExitId=(s.rExitId or 0)+1
	s.rExitTrace={id=s.rExitId,at=DotaTime(),orderSequence=s.rOrderSequence or 0,nextCheck=DotaTime()+0.1,
		nextSample=DotaTime()+0.25,sample=1,lastPhase=false,lastChannel=false}
	RTraceSnapshot(bot,'phase_exit',s.rExitTrace)
end
local function PollRExitTrace(bot)
	local s=State(bot);local record=s.rExitTrace;local now=DotaTime()
	if not record or now<record.nextCheck then return end
	-- 最多观察10秒，每0.1秒只读；固定稀疏采样并单独记录恢复边沿，不占用动作。
	record.nextCheck=now+0.1
	local r=Ability(bot,R);local phase=r and r:IsInAbilityPhase() or false;local channel=r and r:IsChanneling() or false
	if phase and not record.lastPhase then RTraceSnapshot(bot,'phase_reappeared',record) end
	if channel and not record.lastChannel then RTraceSnapshot(bot,'channel_reappeared',record) end
	record.lastPhase=phase;record.lastChannel=channel
	if not bot:IsAlive() or now-record.at>=10 then
		RTraceSnapshot(bot,bot:IsAlive() and 'observation_end' or 'death',record);s.rExitTrace=nil;return
	end
	if now>=record.nextSample then
		RTraceSnapshot(bot,'followup',record);record.sample=record.sample+1
		local offsets={0.25,0.5,1,2,4,8}
		record.nextSample=record.at+(offsets[record.sample] or 10)
	end
end
local function CommitR(bot)
	local s=State(bot);local r=Ability(bot,R)
	if not Ready(r) or not CanSpell(bot) then Release(bot,'r_unavailable',true);return end
	if bot:IsUsingAbility() or bot:IsChanneling() then Release(bot,'r_check_other_cast',true);return end
	if RAreaBlocked(bot) then Release(bot,'r_child02_area',true);return end
	-- R可能延迟进入前摇；独立的有限启动窗口不能复用物品的0.35秒确认。
	local startup=Read(r,'GetCastPoint',2)+CONFIRM
	s.phase='r_pending';s.pendingUntil=DotaTime()+startup
	s.deadline=s.pendingUntil+Read(r,'GetCastPoint',2)+Read(r,'GetChannelTime',2)+0.65
	if s.lane then Y.Log(bot,'lane_r_commit',string.format('sleep=%.2f',Remaining(s.lane.target,SLEEP))) end
	Issue(bot,r)
	Y.Log(bot,'r_start_wait',string.format('limit=%.2f',startup))
end
local function StartR(bot)
	local s=State(bot)
	if RAreaBlocked(bot) then Release(bot,'r_child02_area',true);return end
	-- 区域标记每0.1秒刷新；正式发R前短暂观察，覆盖刚跳入区域的情况。
	s.phase='r_area_check';s.rCheckAt=DotaTime()+0.15;s.deadline=DotaTime()+0.5
	s.rCheckPoint=bot:GetLocation()
end
function Y.Update(bot)
	if not Y.IsHero(bot) then return end
	-- 评分回调只维护租约和截止时间；实际换槽由Think推进。
	Inventory.Update(bot)
	PollRExitTrace(bot)
	local s=State(bot);local now=DotaTime()
	if s.inventoryAt~=now then
		s.inventoryAt=now
		local current={}
		for slot=0,8 do
			local item=bot:GetItemInSlot(slot)
			if item then
				local previous=s.slots and s.slots[item]
				if slot<=5 and previous and previous>=6 then Y.NoteSwap(bot,item) end
				current[item]=slot
			end
		end
		s.slots=current
	end
	if not bot:IsAlive() then
		if s.phase then Release(bot,'death',false) end
		s.spiritAt,s.sleep,s.recoverUntil,s.recoverPoint=nil,nil,nil,nil
		Backpack.Release(bot,'yuyuko_cast')
		return
	end
	local spirit=Y.IsSpirit(bot)
	if spirit and not s.spiritAt then s.spiritAt=now;Y.Log(bot,'spirit','entered')
	elseif not spirit and s.spiritAt then s.spiritAt=nil;Y.Log(bot,'spirit','ended') end
	if (s.phase or spirit) and now>=(s.backpackAt or -90) then
		s.backpackAt=now+0.5;Backpack.Touch(bot,'yuyuko_cast')
	end
	local r=Ability(bot,R)
	if r and (r:IsInAbilityPhase() or r:IsChanneling()) then
		if not s.phase then s.phase='r_pending';s.deadline=now+Read(r,'GetCastPoint',2)+Read(r,'GetChannelTime',2)+0.65 end
		if r:IsInAbilityPhase() and not s.phaseSeen then
			s.phaseSeen=true;s.phase='r_phase';s.deadline=now+Read(r,'GetCastPoint',2)+Read(r,'GetChannelTime',2)+0.65
			Y.Log(bot,'phase_seen','R')
		end
		if r:IsChanneling() and not s.channelAt then
			s.channelAt=now;s.phase='r_channel';s.deadline=now+Read(r,'GetChannelTime',2)+0.65
			Y.Log(bot,'channel_seen','effect_not_proven')
		end
		if bot:HasModifier('modifier_thdots_yuyuko04_think_interval') and not s.effectSeen then
			s.effectSeen=true;Y.Log(bot,'effect_window_seen','modifier_only_not_hit_proof')
		end
		return
	end
	if s.phase=='r_channel' then
		local completed=now-(s.channelAt or now)>=Read(r,'GetChannelTime',2)-0.15
		Release(bot,completed and 'channel_end_duration_met' or 'channel_ended_early',not completed)
	elseif s.phase=='r_phase' then BeginRExitTrace(bot);Release(bot,'phase_ended_before_channel',true)
	elseif s.phase=='r_pending' and now>(s.pendingUntil or -90) then Release(bot,'r_not_started',true)
	elseif s.phase=='r_area_check' and now>s.deadline then Release(bot,'r_area_check_timeout',true)
	elseif (s.phase=='prepare' or s.phase=='lane_sleep') and (now>s.deadline or spirit) then Release(bot,spirit and 'spirit_transition' or 'prepare_timeout',true) end
end
-- 前期Q沿用普通消耗入口；只按消耗后的可见血量启动短W-R任务。
local function LaneWindow(bot,target,snapshot)
	local r=Ability(bot,R)
	if RAreaBlocked(bot) then return nil,'r_child02_area' end
	if not Valid(target) or not Illusion.IsEnemyHeroCandidate(bot,target) or target:IsMagicImmune()
	or (target:IsInvulnerable() and not target:HasModifier(SLEEP)) then return nil,'lane_target_lost' end
	if not CanSpell(bot) or bot:GetHealth()<bot:GetMaxHealth()*0.55 or snapshot.incoming then return nil,'lane_danger' end
	local safe,why=SafePoint(bot,bot:GetLocation(),snapshot)
	if not safe then return nil,why end
	local radius=Value(r,'effect_radius',650)
	if GetUnitToUnitDistance(bot,target)>radius-120 then return nil,'lane_range' end
	local extra,support=0,0
	for _,v in ipairs(snapshot.enemies) do
		if v.unit~=target and GetUnitToUnitDistance(bot,v.unit)<1200 then
			extra=extra+1
			local active=v.unit:GetCurrentActiveAbility()
			if active and (active:IsInAbilityPhase() or active:IsChanneling()) then return nil,'lane_other_enemy_cast' end
		end
	end
	for _,ally in ipairs(snapshot.allies) do
		if ally:GetAttackTarget()==target then return nil,'lane_ally_focus' end
		if GetUnitToUnitDistance(bot,ally)<=900 and ally:GetHealth()>ally:GetMaxHealth()*0.35
		and not ally:IsStunned() and not ally:IsNightmared() then support=support+1 end
	end
	-- 允许一个额外敌人；是否需要支援在下方结合目标血线判断，不放开多人包围。
	if extra>1 then return nil,'lane_enemy_pressure' end
	-- 区分可覆盖目标的爆炸来源和纯竞争单位；外围单位不再直接占用次数。
	local creeps,useful,wasted=0,0,0
	for _,u in ipairs(snapshot.creeps) do
		if Valid(u) and not u:IsInvulnerable() and GetUnitToUnitDistance(bot,u)<=radius then
			if u:IsAncientCreep() then return nil,'lane_ancient' end
			creeps=creeps+1
			if GetUnitToUnitDistance(u,target)<=Value(r,'damage_radius',550)-80 then useful=useful+1
			else wasted=wasted+1 end
		end
	end
	if creeps>6 or wasted>2 then return nil,'lane_creep_competition' end
	local cast=Read(r,'GetCastPoint',2)
	local window=cast+0.2*(wasted+1)+0.2+0.15
	local hp=math.min(target:GetMaxHealth(),target:GetHealth()+math.max(0,target:GetHealthRegen())*window)
	-- 残血目标允许单人尝试；35%是试行机会线，不等同单次R必杀。
	local soloLow=extra==1 and support==0 and hp<=target:GetMaxHealth()*0.35
	if extra==1 and support==0 and not soloLow then return nil,'lane_support_or_low_health' end
	-- 这是试行机会线，不是必杀伤害预测；不预订全部爆炸或醒来后的连续命中。
	if hp>target:GetMaxHealth()*0.60 then return nil,'lane_health_not_ready' end
	return window,nil,string.format('trial_hp=%.2f_extra=%d_support=%d_solo_low=%s_creeps=%d_useful=%d_wasted=%d',
		hp/target:GetMaxHealth(),extra,support,tostring(soloLow),creeps,useful,wasted)
end
local function AdvanceLane(bot)
	local s=State(bot);local record=s.lane;local now=DotaTime()
	if not record then Release(bot,'lane_record_lost',true);return true end
	local target=record.target;local w,r=Ability(bot,W),Ability(bot,R)
	-- W尚在前摇时不发替代动作；失败靠短截止时间释放。
	if w and (w:IsInAbilityPhase() or w:IsChanneling()) then return true end
	if not Valid(target) then Release(bot,'lane_target_lost',true);return true end
	if not target:HasModifier(SLEEP) then
		if record.confirmedAt or now>record.issued+Read(w,'GetCastPoint',0.2)+0.5 then Release(bot,'lane_sleep_not_confirmed_or_lost',true) end
		return true
	end
	if not record.confirmedAt then
		record.confirmedAt=now;s.sleep.confirmed=true;Y.Log(bot,'lane_sleep_confirmed','visible_modifier')
	end
	if now<(record.nextCheck or -90) then return true end
	record.nextCheck=now+0.1
	local window,why=LaneWindow(bot,target,Snapshot(bot))
	if not window or not Ready(r) then Release(bot,why or 'lane_r_unavailable',true);return true end
	-- 基础前摇用于最长预算；已知装备缩短前摇仅用于避开W最初一秒无敌。
	local reduction=0
	for slot=0,5 do
		local item=bot:GetItemInSlot(slot)
		if item and (item:GetName()=='item_sss' or item:GetName()=='item_trinity') then
			reduction=reduction+Value(item,'bonus_cast_speed',item:GetName()=='item_sss' and 25 or 33)
		end
	end
	local earliest=Read(r,'GetCastPoint',2)*math.max(0,1-reduction/100)
	local wait=math.max(0,record.confirmedAt+1.1-earliest-now)
	if Remaining(target,SLEEP)<window+wait then Release(bot,'lane_sleep_window_short',true);return true end
	if wait>0 then return true end
	if bot:IsUsingAbility() or bot:IsChanneling() then return true end
	Y.Log(bot,'lane_r_prepare',string.format('sleep=%.2f_need=%.2f',Remaining(target,SLEEP),window))
	StartR(bot)
	return true
end
-- 只报告实际走到候选入口的拒绝；每Bot十秒最多一条，不因原因变化绕过节流。
local function LaneDiagnostic(bot,reasons,snapshot)
	if DotaTime()>20*60 then return end
	local s=State(bot)
	s.laneRejectedScans=(s.laneRejectedScans or 0)+1
	if DotaTime()<(s.nextLaneDiagnostic or -90) then return end
	s.nextLaneDiagnostic=DotaTime()+10
	local keys={};for reason,count in pairs(reasons) do keys[#keys+1]=reason..':'..count end
	table.sort(keys)
	local nearest=nil
	for _,v in ipairs(snapshot.enemies) do
		if v.hero and Valid(v.unit) and (not nearest or GetUnitToUnitDistance(bot,v.unit)<GetUnitToUnitDistance(bot,nearest)) then nearest=v.unit end
	end
	Y.Log(bot,'lane_reject',string.format('%s_scans=%d_selfhp=%.2f_mana=%.0f_nearhp=%.2f_distance=%.0f',
		table.concat(keys,','),s.laneRejectedScans,bot:GetHealth()/math.max(1,bot:GetMaxHealth()),bot:GetMana(),
		nearest and nearest:GetHealth()/math.max(1,nearest:GetMaxHealth()) or -1,nearest and GetUnitToUnitDistance(bot,nearest) or -1))
	-- 沿用前期入口已有十秒额度，拆分技能状态时不重复做候选搜索。
	GateDiagnostic(bot,'lane',GateReasonCounts(reasons),snapshot)
	s.laneRejectedScans=0
end
local function BeginLane(bot,snapshot)
	local w,r=Ability(bot,W),Ability(bot,R)
	if DotaTime()>20*60 then return false end
	local reasons={}
	if not Ready(w) then reasons.w_not_ready=1 end
	if not Ready(r) then reasons.r_not_ready=1 end
	if next(reasons) then LaneDiagnostic(bot,reasons,snapshot);return false end
	if bot:GetMana()<w:GetManaCost()+r:GetManaCost() then LaneDiagnostic(bot,{mana_reserve=1},snapshot);return false end
	local candidates=0
	for _,v in ipairs(snapshot.enemies) do
		local target=v.unit
		if v.hero and Valid(target) then
			candidates=candidates+1
			local why,context
			if target:IsInvulnerable() then why='target_invulnerable'
			elseif target:HasModifier(SLEEP) then why='already_asleep'
			elseif GetUnitToUnitDistance(bot,target)>w:GetCastRange()-24 then why='w_range'
			else local window;window,why,context=LaneWindow(bot,target,snapshot) end
			if not why then
				local advice=Control.Evaluate(target,{purpose='normal',dimension='casting',impactDelay=w:GetCastPoint()})
				if advice.decision~='ALLOW' then why='control_'..tostring(advice.decision) end
			end
			if not why then
				local s=State(bot);local now=DotaTime()
				s.phase='lane_sleep';s.deadline=now+Read(w,'GetCastPoint',0.2)+2
				s.lane={target=target,issued=now}
				s.sleep={target=target,issued=now,expires=now+2*Value(w,'duration',4.5)+2,purpose='lane_kill'}
				Backpack.Touch(bot,'yuyuko_cast')
				bot:Action_ClearActions(false)
				Y.Log(bot,'lane_candidate','trial_opportunity')
				Y.Log(bot,'lane_context',context)
				Issue(bot,w,'entity',target)
				return true
			end
			reasons[why]=(reasons[why] or 0)+1
		end
	end
	if candidates==0 then reasons.no_visible_candidate=1 end
	LaneDiagnostic(bot,reasons,snapshot)
	return false
end
local function Advance(bot)
	local s=State(bot);local now=DotaTime()
	if s.phase=='r_area_check' then
		if RAreaBlocked(bot) then Release(bot,'r_child02_area',true);return true end
		if not CanSpell(bot) then Release(bot,'r_check_disabled',true);return true end
		if now<s.rCheckAt then return true end
		if G.Distance(bot:GetLocation(),s.rCheckPoint)>32 then Release(bot,'r_check_moved',true);return true end
		if s.lane then
			local window,why=LaneWindow(bot,s.lane.target,Snapshot(bot))
			if not window or Remaining(s.lane.target,SLEEP)<window then Release(bot,why or 'lane_sleep_window_short',true);return true end
		end
		Y.Log(bot,'r_area_check_clear','no_self_marker_observed')
		CommitR(bot);return true
	end
	if s.phase=='lane_sleep' then return AdvanceLane(bot) end
	if s.phase~='prepare' then return s.phase~=nil end
	if not CanSpell(bot) or bot:IsMuted() then Release(bot,'prepare_disabled',true);return true end
	if s.pending then
		local p=s.pending
		local confirmed=p.modifier and bot:HasModifier(p.modifier)
		if p.name=='jump' then
			confirmed=G.Distance(bot:GetLocation(),s.candidate.landing)<=100 and G.Distance(bot:GetLocation(),p.origin)>=80
		end
		if not confirmed then
			if now>p.untilAt then Release(bot,p.name..'_not_confirmed',true) end
			return true
		end
		Y.Log(bot,'confirmed',p.name)
		s.pending=nil;s.step=s.step+1
		if p.name=='jump' then
			s.jumped=true
			-- 落地仅复核原候选附近信息，不重新枚举落点或走普通技能入口。
			local candidate,why=Evaluate(bot,bot:GetLocation(),Snapshot(bot),false,false)
			if not candidate or Remaining(bot,LAMP)<=0
			or (s.candidate.shieldItem and ShieldRemaining(bot,s.candidate.shieldItem)<=0) then
				Release(bot,why or 'landing_protection_lost',true);return true
			end
			StartR(bot);return true
		end
	end
	if s.step<=#s.steps then
		local step=s.steps[s.step]
		local a=step.name=='ghost' and Ability(bot,E) or Y.Item(bot,step.item)
		if not Ready(a) then Release(bot,step.name..'_unavailable',true);return true end
		if step.name=='jump' then
			local fresh,why=Evaluate(bot,s.candidate.landing,Snapshot(bot),true,false)
			if not fresh or not CanJump(bot) or Remaining(bot,LAMP)<0.5
			or (s.candidate.shieldItem and ShieldRemaining(bot,s.candidate.shieldItem)<=0)
			or (s.candidate.ghost and not bot:HasModifier(GHOST)) then Release(bot,why or 'protection_lost',true);return true end
		end
		s.pending={name=step.name,modifier=step.modifier,untilAt=now+CONFIRM,origin=bot:GetLocation()}
		Issue(bot,a,step.name=='jump' and 'location' or nil,s.candidate.landing)
	end
	return true
end
local function Begin(bot,candidate)
	local s=State(bot)
	s.candidate=candidate;s.phase='prepare';s.deadline=DotaTime()+PREPARE;s.step=1;s.steps={}
	s.entryOrigin=bot:GetLocation()
	if candidate.shieldItem then s.steps[#s.steps+1]={name='shield',item=candidate.shieldItem,modifier=SHIELDS[candidate.shieldItem]} end
	if candidate.ghost then s.steps[#s.steps+1]={name='ghost',modifier=GHOST} end
	s.steps[#s.steps+1]={name='lamp',item='item_tsundere',modifier=LAMP}
	s.steps[#s.steps+1]={name='jump',item=candidate.jumpItem}
	Y.Log(bot,'candidate',candidate.reason)
	Y.Log(bot,'entry_budget',string.format('risk=%.2f_damage=%.0f_window=%.2f_x=%.0f_y=%.0f',
		candidate.interruptRisk,candidate.damageRisk,candidate.requiredWindow,candidate.landing.x,candidate.landing.y))
	Backpack.Touch(bot,'yuyuko_cast')
	-- 仅真正提交连招时清旧动作，候选扫描不影响当前模式。
	bot:Action_ClearActions(false)
	return Advance(bot)
end

local function SleepEnd(bot)
	local s=State(bot);local a=Ability(bot,END);local record=s.sleep
	if not record or not Ready(a) then return false end
	if DotaTime()>record.expires then s.sleep=nil;return false end
	if not record.confirmed then
		if Valid(record.target) and record.target:HasModifier(SLEEP) then record.confirmed=true
		elseif DotaTime()>record.issued+0.5 then s.sleep=nil end
		return false
	end
	if not bot:HasModifier(SLEEP) and DotaTime()<(s.nextSleepCheck or -90) then return false end
	s.nextSleepCheck=DotaTime()+0.1
	-- Bot不暴露modifier施法者；有另一幽幽子在场时不推定全局梦境归属。
	for _,list in ipairs({UnitScan.Units(UNIT_LIST_ALLIED_HEROES),UnitScan.Units(UNIT_LIST_ENEMY_HEROES)}) do
		for _,u in ipairs(list) do
			if u~=bot and Valid(u) and u:GetUnitName()==Y.HERO then s.otherYuyuko=true end
		end
	end
	if s.otherYuyuko then return false end
	local transferred=bot:HasModifier(SLEEP)
	for _,u in ipairs(UnitScan.Units(UNIT_LIST_ALLIED_HEROES)) do
		if Valid(u) and u:HasModifier(SLEEP) then transferred=true end
	end
	local focus=false
	if record.purpose~='retreat' and Valid(record.target) and record.target:HasModifier(SLEEP)
	and not record.target:IsInvulnerable() then
		for _,ally in ipairs(bot:GetNearbyHeroes(1600,false,BOT_MODE_NONE)) do
			if ally~=bot and Valid(ally) and ally:GetAttackTarget()==record.target then focus=true end
		end
	end
	if (transferred or focus) and not bot:IsChanneling() and not bot:IsUsingAbility() then
		Issue(bot,a);s.sleep=nil;return true
	end
	return false
end
local function UseW(bot,snapshot,retreat,tpOnly)
	local w=Ability(bot,W)
	if not Ready(w) then return false end
	for _,v in ipairs(snapshot.enemies) do
		local u=v.unit
		if v.hero and Valid(u) and not u:IsInvulnerable() and not u:IsMagicImmune()
		and GetUnitToUnitDistance(bot,u)<=w:GetCastRange() and not u:HasModifier(SLEEP) then
			-- TP不一定由IsChanneling完整反映，沿用共享物品的可见传送标记。
			local teleporting=u:HasModifier('modifier_teleporting') or u:HasModifier('modifier_teleporting_root_logic')
			local interrupt=teleporting or u:IsChanneling()
			local chasing=retreat and u:GetAttackTarget()==bot
			local focused=false
			for _,ally in ipairs(snapshot.allies) do if ally:GetAttackTarget()==u then focused=true end end
			local advice=Control.Evaluate(u,{purpose=interrupt and 'interrupt' or chasing and 'emergency' or 'normal',dimension='casting',impactDelay=w:GetCastPoint()})
			-- TP打断不因队友普攻集火而放弃；普通睡眠仍避让集火目标。
			if (not tpOnly or teleporting) and (interrupt or chasing)
			and (teleporting or not focused) and advice.decision=='ALLOW' then
				State(bot).sleep={target=u,issued=DotaTime(),expires=DotaTime()+2*Value(w,'duration',6)+2,
					purpose=teleporting and 'tp_interrupt' or chasing and 'retreat' or 'interrupt'}
				Issue(bot,w,'entity',u);Actions.Protect(bot,w,0.35);return true
			end
		end
	end
	return false
end
local function IsolateForEntry(bot,snapshot)
	local w=Ability(bot,W)
	if not Ready(w) or not Ready(Ability(bot,R)) or not Ready(Y.Jump(bot)) or not Ready(Y.Item(bot,'item_tsundere')) then return false end
	if bot:GetMana()<w:GetManaCost()+Ability(bot,R):GetManaCost() then return false end
	for _,v in ipairs(snapshot.enemies) do
		local u=v.unit
		if v.hero and Valid(u) and v.disabled<=0 and not u:IsInvulnerable() and not u:IsMagicImmune()
		and GetUnitToUnitDistance(bot,u)<=w:GetCastRange() and GetUnitToUnitDistance(bot,u)>500 then
			local focused=false
			for _,ally in ipairs(snapshot.allies) do if ally:GetAttackTarget()==u then focused=true end end
			if not focused then
				-- 仅模拟一次隔离是否能产生合格落点，实际跳跃仍须下一轮观察到睡眠。
				local oldDisabled,oldHero=v.disabled,v.hero
				v.disabled=Value(w,'duration',4.5)-0.5;v.hero=false
				local candidate=Y.FindEntry(bot,snapshot,true)
				v.disabled,v.hero=oldDisabled,oldHero
				if candidate and G.Distance(candidate.landing,u:GetLocation())>800 then
					State(bot).sleep={target=u,issued=DotaTime(),expires=DotaTime()+2*Value(w,'duration',6)+2,purpose='isolate'}
					Issue(bot,w,'entity',u);Actions.Protect(bot,w,0.35);return true
				end
			end
		end
	end
	return false
end
local function UseQ(bot,snapshot,retreat)
	local q=Ability(bot,Q);if not Ready(q) then return false end
	local range=Value(q,'range',810);local speed=Value(q,'speed',1100)
	local targets={}
	for _,v in ipairs(snapshot.enemies) do if v.hero then targets[#targets+1]=v.unit end end
	local farming=#targets==0 and not retreat and not Y.IsSpirit(bot)
	if farming then
		if bot:GetMana()/bot:GetMaxMana()<0.55 then return false end
		for _,u in ipairs(snapshot.creeps) do targets[#targets+1]=u end
	end
	local best,score=nil,0
	for _,u in ipairs(targets) do
		if Valid(u) and not u:IsInvulnerable() and not u:IsMagicImmune() and not u:HasModifier(SLEEP) then
			local delay=q:GetCastPoint()+GetUnitToUnitDistance(bot,u)/speed
			local point=u:GetExtrapolatedLocation(delay)
			local distance=G.Distance(bot:GetLocation(),point)
			if distance<=range and distance>24 then
				local finish=bot:GetLocation()+(point-bot:GetLocation())*(range/distance)
				-- 穿透行为未验收：存在更近的遮挡单位时，不把远处英雄当可靠命中。
				local blocked=false
				for _,creep in ipairs(snapshot.creeps) do
					local d=GetUnitToUnitDistance(bot,creep)
					if creep~=u and d<distance-64 and G.SegmentDistanceToPoint(bot:GetLocation(),finish,creep:GetLocation())<110+190*d/range then blocked=true;break end
				end
				for _,v in ipairs(snapshot.enemies) do
					local other=v.unit
					if other~=u and Valid(other) and GetUnitToUnitDistance(bot,other)<distance-64
					and G.SegmentDistanceToPoint(bot:GetLocation(),finish,other:GetLocation())<200 then blocked=true end
				end
				local damage=u:GetActualIncomingDamage(q:GetAbilityDamage(),DAMAGE_TYPE_MAGICAL)
				local kill=damage>=u:GetHealth()*1.1
				local reserve=0
				if not Y.IsSpirit(bot) then
					local w,r=Ability(bot,W),Ability(bot,R)
					if w and w:GetLevel()>0 and #snapshot.enemies>0 then reserve=w:GetManaCost() end
					if r and r:GetLevel()>0 and r:IsCooldownReady() and #snapshot.enemies>0 then reserve=reserve+r:GetManaCost() end
				end
				local value=(kill and 100 or 30)-distance/100
				if not farming and not blocked and (kill or bot:GetMana()-q:GetManaCost()>=reserve) and value>score then best=point;score=value end
				-- 清线不依赖穿透保证多杀，只在近处兵线成团时提高一次Q收益。
				if farming and not blocked and value>score then
					local count,kills=0,0
					for _,creep in ipairs(snapshot.creeps) do
						if Valid(creep) and GetUnitToUnitDistance(bot,creep)<=range
						and G.SegmentDistanceToPoint(bot:GetLocation(),finish,creep:GetLocation())<=200 then
							count=count+1
							if creep:GetActualIncomingDamage(q:GetAbilityDamage(),DAMAGE_TYPE_MAGICAL)>=creep:GetHealth() then kills=kills+1 end
						end
					end
					if count>=3 or kills>=2 then best=point;score=value end
				end
			end
		end
	end
	if best then Issue(bot,q,'location',best);Actions.Protect(bot,q,0.35);return true end
	return false
end
function Y.Think(bot)
	if not Y.IsHero(bot) then return false end
	Y.Update(bot)
	local s=State(bot);local now=DotaTime()
	if not bot:IsAlive() then return true end
	if s.lastThink==now then return s.consumed==true or Y.Protected(bot) end
	s.lastThink=now;s.consumed=false
	if s.phase then s.consumed=Advance(bot);return true end
	if Inventory.Active(bot) then s.consumed=Inventory.Think(bot);return true end
	-- 梦境解除必须先于普通眩晕/睡眠门禁。
	if SleepEnd(bot) then s.consumed=true;return true end
	if not CanSpell(bot) or bot:IsUsingAbility() or bot:IsChanneling() then return true end
	if now<(s.actionUntil or -90) then return true end
	if not Y.IsSpirit(bot) and Actions.Protected(bot) then return true end
	if not Y.IsSpirit(bot) and Consumables.GetState(bot)~=nil then return false end
	-- 炽热彗星仅作升级底材，不持续耗蓝抢占反魂蝶预算；外部开启后在空闲窗口关闭。
	local horse=Y.Item(bot,'item_horse_king')
	if not bot:IsMuted() and Ready(horse) and horse:GetToggleState() then
		Issue(bot,horse);s.actionUntil=now+0.2;s.consumed=true;return true
	end
	-- profile接口保持固定damage，未知/旧标记不会切换到另一套购买行为。
	s.observedProfile=Profiles.GetProfileOrDefault(bot,Profiles.DAMAGE);s.profile=Profiles.DAMAGE
	local snapshot=Snapshot(bot)
	local retreat=bot:GetActiveMode()==BOT_MODE_RETREAT or now<(s.recoverUntil or -90)
	-- 只把TP打断提前到新R/跳大候选之前，已提交连招和真实施法仍由上方保护。
	if UseW(bot,snapshot,retreat,true) then s.consumed=true;return true end
	if Y.IsSpirit(bot) then
		local r=Ability(bot,R)
		if Ready(r) and now-(s.spiritAt or now)+0.15+r:GetCastPoint()+r:GetChannelTime()<9.8 then
			local candidate=Evaluate(bot,bot:GetLocation(),snapshot,false,true)
			if candidate and now>=s.retryAt then StartR(bot);s.consumed=true;return true end
		end
		if UseQ(bot,snapshot,false) or UseW(bot,snapshot,false) then s.consumed=true end
		return true
	end
	-- 跳大及隔离模拟需要搜索多组落点；其余施法和紧急打断继续逐回调判断。
	local scanEntry=not retreat and now>=s.retryAt and now>=s.nextEntryScan
	if scanEntry then s.nextEntryScan=now+0.25 end
	if not retreat and now>=s.retryAt then
		if BeginLane(bot,snapshot) then s.consumed=true;return true end
		-- 未形成跳大装备时仍允许原地跟进完整控制窗口，不把R一直留到三件套。
		if Ready(Ability(bot,R)) then
			local standing=Evaluate(bot,bot:GetLocation(),snapshot,false,false)
			if standing and standing.interruptRisk==0 then StartR(bot);s.consumed=true;return true end
		end
		if scanEntry then
			local candidate,why=Y.FindEntry(bot,snapshot)
			if candidate then s.consumed=Begin(bot,candidate);return true end
			if why~='entry_items_not_ready' then Y.Log(bot,'reject',why) end
		end
	else
		LaneDiagnostic(bot,{[retreat and 'retreat_or_recovery' or 'retry_backoff']=1},snapshot)
	end
	if UseW(bot,snapshot,retreat) then s.consumed=true;return true end
	if scanEntry and IsolateForEntry(bot,snapshot) then s.consumed=true;return true end
	local lamp=Y.Item(bot,'item_tsundere')
	if not bot:IsMuted() and Ready(lamp) and #snapshot.enemies>0 and bot:GetHealth()/bot:GetMaxHealth()<0.35 then
		Issue(bot,lamp);s.actionUntil=now+0.2;s.consumed=true;return true
	end
	local shield=Shield(bot)
	if not bot:IsMuted() and Ready(shield) and #snapshot.enemies>0
	and bot:WasRecentlyDamagedByAnyHero(2) and bot:GetHealth()/bot:GetMaxHealth()<0.6
	and ShieldRemaining(bot,shield:GetName())<=0 then
		Issue(bot,shield);s.actionUntil=now+0.2;s.consumed=true;return true
	end
	local jump=Y.Jump(bot)
	if retreat and Ready(jump) and CanJump(bot) then
		local point=Toward(bot:GetLocation(),Utils.GetTeamFountainTpPoint(),JumpRange(jump))
		if SafePoint(bot,point,snapshot) then Issue(bot,jump,'location',point);s.actionUntil=now+0.35;s.consumed=true;return true end
	end
	if now<(s.recoverUntil or -90) and s.recoverPoint then
		if G.Distance(bot:GetLocation(),s.recoverPoint)<=100 then s.recoverUntil=nil;s.recoverPoint=nil
		elseif SafePoint(bot,s.recoverPoint,snapshot) then
			local point=SkillMovement.ResolveMove(bot,'yuyuko_recovery',s.recoverPoint)
			if point and Actions.Move(bot,point,64,'move',false,'yuyuko_recovery') then s.consumed=true;return true end
		else s.recoverUntil=nil;s.recoverPoint=nil end
	end
	local e=Ability(bot,E)
	if bot:HasModifier('modifier_item_aghanims_shard') and Ready(e) and GhostUseful(bot,snapshot) then
		Issue(bot,e);Actions.Protect(bot,e,0.35);s.consumed=true;return true
	end
	local scarf=Y.Item(bot,'item_xuenvdeweijin')
	if not bot:IsMuted() and Ready(scarf) and #snapshot.enemies>0 and GetUnitToUnitDistance(bot,snapshot.enemies[1].unit)<650 then
		Issue(bot,scarf);s.actionUntil=now+0.2;s.consumed=true;return true
	end
	if UseQ(bot,snapshot,retreat) then s.consumed=true;return true end
	return false
end
function Y.GetDesire(bot)
	if not Y.IsHero(bot) then return 0 end
	Y.Update(bot)
	if Y.Protected(bot) then return BOT_MODE_DESIRE_ABSOLUTE+0.01 end
	local s=State(bot)
	-- 失败后的原路撤离只有两秒，低于紧急撤退；不持有长期战斗/追击所有权。
	if bot:IsAlive() and s.recoverPoint and DotaTime()<(s.recoverUntil or -90)
	and G.Distance(bot:GetLocation(),s.recoverPoint)>100 then return BOT_MODE_DESIRE_ABSOLUTE*0.98 end
	return 0
end
return Y
