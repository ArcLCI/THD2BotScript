-- 友方救援候选评分：只读可见信息，不发单、不跨Bot预约，不改变英雄调用顺序。
local R = {}
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Trace = require(GetScriptDirectory()..'/THDFuncLib/item_counterplay_trace')
local Traits = require(GetScriptDirectory()..'/THDFuncLib/hero_counterplay_traits')
local names={item_ghost_balloon=true,item_qijizhixing=true,item_tuzhushen=true}
local GHOST='modifier_item_ghost_balloon_active'
local TUZHU='modifier_item_tuzhushen_onspell_add'
local POISON='modifier_ability_thdots_ellen04_debuff'
local function Read(o,key,fallback,...)
	if o==nil then return fallback end
	local args={...};local ok,v=pcall(function() return o[key](o,unpack(args)) end)
	if ok and v~=nil then return v end
	return fallback
end
local function Distance(a,b) return GetUnitToUnitDistance(a,b) end
local function Special(item,key,fallback)
	local value=Read(item,'GetSpecialValueFloat',0,key)
	return value>0 and value or fallback
end
local function Valid(bot,ally)
	return ally~=nil and not Read(ally,'IsNull',true) and Read(ally,'CanBeSeen',false)
		and Read(ally,'IsAlive',false) and Read(ally,'IsHero',false)
		and Read(ally,'GetTeam',-1)==bot:GetTeam() and not Read(ally,'IsIllusion',true)
		and not Read(ally,'IsInvulnerable',true)
end
local function Remaining(unit,name)
	if not Read(unit,'HasModifier',false,name) then return 0 end
	local index=Read(unit,'GetModifierByName',-1,name)
	if index<0 then return 0 end
	return math.max(0,Read(unit,'GetModifierRemainingDuration',0,index))
end
function R.Supports(item) return item~=nil and names[Read(item,'GetName','')]==true end

local function Pressure(ally,enemies)
	local physical,magic,witness=0,0,nil
	for _,enemy in ipairs(enemies) do
		if Read(enemy,'IsAlive',false) and Read(enemy,'CanBeSeen',false) then
			local distance=Distance(enemy,ally)
			if Read(enemy,'GetAttackTarget',nil)==ally and not Read(enemy,'IsDisarmed',true)
				and not Read(enemy,'IsStunned',true) and distance<=Read(enemy,'GetAttackRange',0)+150 then
				physical=physical+math.min(400,Read(enemy,'GetAttackDamage',0)*1.5/math.max(0.3,Read(enemy,'GetSecondsPerAttack',1)))
				witness=enemy
			end
			-- 邻近施法仅作魔法压力估计，不声称知道敌方施法目标或未公开冷却。
			local active=Read(enemy,'GetCurrentActiveAbility',nil)
			if distance<=900 and (Read(enemy,'IsCastingAbility',false) or Read(enemy,'IsChanneling',false))
				and Read(active,'GetDamageType',nil)==DAMAGE_TYPE_MAGICAL then
				magic=magic+100*(Traits[Read(enemy,'GetUnitName','')] or {spell=0.5}).spell
				witness=witness or enemy
			end
		end
	end
	local attackProjectile,magicProjectile=false,false
	for _,projectile in ipairs(Read(ally,'GetIncomingTrackingProjectiles',{})) do
		local source=projectile.caster
		if Read(source,'CanBeSeen',false) and Read(source,'GetTeam',ally:GetTeam())~=ally:GetTeam() then
			if projectile.is_attack then attackProjectile=true
			elseif Read(projectile.ability,'GetDamageType',nil)==DAMAGE_TYPE_MAGICAL then magicProjectile=true end
			witness=witness or source
		end
	end
	-- 同一攻击者和其弹道不叠加成两份伤害。
	if attackProjectile then physical=math.max(physical,100) end
	if magicProjectile then magic=math.max(magic,180) end
	return physical,magic,witness
end

local function Cleanse(ally,delay,pressured)
	local state=Control.Query(ally)
	if not state.valid then return 0 end
	local active=Read(ally,'GetCurrentActiveAbility',nil)
	local castLock=state.castLocked or Read(active,'IsInAbilityPhase',false) or Read(active,'IsChanneling',false)
	local value=0
	for _,kind in ipairs({'stun','hex','root','silence','disarm'}) do
		local s=state.kinds[kind]
		-- 未识别剩余时间不冒充长控制；自身施法锁不作为驱散理由。
		if s.active and s.remaining>delay+0.15 and not castLock then
			local hard=kind=='stun' or kind=='hex'
			if hard or pressured then value=math.max(value,hard and 150 or 85) end
		end
	end
	if pressured and Remaining(ally,'modifier_item_morenjingjuan_antiblink')>delay+0.15 then value=math.max(value,85) end
	return value
end

function R.Select(bot,item,allies,enemies)
	local name=item:GetName();local range=item:GetCastRange()
	local delay=name=='item_qijizhixing' and 0.5 or 0
	local radius=name=='item_tuzhushen' and Special(item,'target_radius',400) or 0
	local heal=name=='item_qijizhixing' and Special(item,'heal_constant',275)+bot:GetMaxMana()*0.25
		or name=='item_tuzhushen' and Special(item,'bonu_heal',350) or 0
	local block=name=='item_ghost_balloon' and Special(item,'barrier_block',200) or Special(item,'barrier_block',300)
	local pool,seen={},{}
	local function Add(unit) if Valid(bot,unit) and not seen[unit] then seen[unit]=true;pool[#pool+1]=unit end end
	Add(bot);for _,ally in ipairs(allies or {}) do Add(ally) end
	local values={}
	for _,ally in ipairs(pool) do
		local physical,magic,witness=Pressure(ally,enemies or {})
		local hp=ally:GetHealth()/math.max(1,ally:GetMaxHealth())
		local missing=math.max(0,ally:GetMaxHealth()-ally:GetHealth()-Read(ally,'GetHealthRegen',0)*delay)
		local recent=(ally==bot or ally:IsBot()) and ally:WasRecentlyDamagedByAnyHero(2.5)
		local pressed=physical>0 or magic>0 or recent
		local cleanse=name~='item_ghost_balloon' and Cleanse(ally,delay,pressed) or 0
		local effective=math.min(heal,missing)
		local healing=0
		if effective>=math.min(heal*0.35,200) and (pressed or (hp<0.75 and effective>=heal*0.8)) then
			healing=effective*0.18*(1+(1-hp)*2)
		end
		local shield=0
		if name=='item_ghost_balloon' and not Read(ally,'HasModifier',false,GHOST) then
			shield=math.min(block,physical)*0.6*(1+(1-hp)*2)
		elseif name=='item_tuzhushen' and not Read(ally,'HasModifier',false,TUZHU) then
			shield=math.min(block,magic)*0.6*(1+(1-hp)*2)
		end
		values[ally]={score=healing+shield+cleanse,heal=healing,shield=shield,cleanse=cleanse,
			physical=physical,magic=magic,witness=witness,
			-- 艾莲毒层OnDestroy会引爆，不能把高层数当作安全救援收益。
			unsafe=name~='item_ghost_balloon' and Read(ally,'HasModifier',false,POISON)}
	end
	local best,runner=nil,nil;local rejected={}
	local function Reject(reason) rejected[reason]=(rejected[reason] or 0)+1 end
	for _,center in ipairs(pool) do
		local distance=Distance(bot,center)
		if distance>range then Reject('out_of_range') else
			local score,unsafe=0,false
			local detail={heal=0,shield=0,cleanse=0,physical=0,magic=0,coverage=0}
			for _,ally in ipairs(pool) do
				if ally==center or radius>0 and Distance(center,ally)<=radius then
					local v=values[ally];unsafe=unsafe or v.unsafe
					score=score+v.score
					for _,key in ipairs({'heal','shield','cleanse','physical','magic'}) do detail[key]=detail[key]+v[key] end
					if v.score>0 then detail.coverage=detail.coverage+1;detail.witness=detail.witness or v.witness end
				end
			end
			if unsafe then Reject('poison_detonates_on_dispel')
			elseif score<45 then Reject('no_effective_rescue_value')
			else
				local reason=detail.cleanse>0 and 'cleanse_ally' or detail.heal>=detail.shield and 'effective_heal' or name=='item_ghost_balloon' and 'physical_shield' or 'magic_shield'
				if detail.coverage>1 then reason='group_'..reason end
				local candidate={target=center,score=score,reason=reason,detail=detail,distance=distance}
				if not best or score>best.score or score==best.score and distance<best.distance then runner=best;best=candidate
				elseif not runner or score>runner.score then runner=candidate end
			end
		end
	end
	pcall(Trace.Decision,bot,item,nil,best,runner,rejected,range)
	if not best then return BOT_ACTION_DESIRE_NONE,nil,'no_rescue_target' end
	return BOT_ACTION_DESIRE_HIGH,best.target,best.reason,best.score
end
return R
