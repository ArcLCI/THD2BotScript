-- 小恶魔站位R2：常态只约束危险追击，明显越线才提交短退；交接不清队列、不另起控制器。
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Illusions=require(GetScriptDirectory()..'/THDFuncLib/illusion')
local Geometry=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local Towers=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Defend=require(GetScriptDirectory()..'/THDFuncLib/modes/defend/aba_defend')
local P={}
local INTERVAL,TTL,HOLD=0.25,0.55,1.0
local ENTER_RISK,EXIT_RISK,URGENT_RISK=0.30,0.14,0.75
local inactive={active=false,needsMove=false,bridgeReady=false,safeForCast=true}
local function State(bot)
	bot.THD_KoakumaPosition=bot.THD_KoakumaPosition or {sequence=0,serial=0,nextAt=-90,retryAt=-90}
	return bot.THD_KoakumaPosition
end
local function Copy(p) return Geometry.MakeVector(p.x,p.y,p.z) end
local function Distance(a,b) return Geometry.Distance(a,b) end
local function Visible(unit)
	return unit~=nil and not unit:IsNull() and unit:IsAlive() and unit:CanBeSeen()
end
local function Hero(bot)
	return bot~=nil and bot==GetBot() and not bot:IsNull() and bot:IsAlive()
		and bot:GetUnitName()=='npc_dota_hero_lich' and bot:GetAbilityByName('ability_thdots_koakuma01')~=nil
end
function P.IsHero(bot) return Hero(bot) end
local function Range(bot)
	local range,ready,castable=0,false,{}
	local w=bot:GetAbilityByName('ability_thdots_koakuma02')
	local reserve=0.25*(w and w:GetLevel()>0 and w:GetManaCost() or 0)
	for _,name in ipairs({'ability_thdots_koakuma01','ability_thdots_koakuma02'}) do
		local ability=bot:GetAbilityByName(name)
		if ability and ability:GetLevel()>0 then
			range=math.max(range,math.max(0,ability:GetCastRange()))
			if not bot:IsSilenced() and ability:IsFullyCastable()
			and bot:GetMana()-ability:GetManaCost()>=reserve then
				ready=true;castable[#castable+1]={ability=ability,name=name,range=math.max(0,ability:GetCastRange())}
			end
		end
	end
	return range,ready,castable
end
local function Publish(bot,s,active,relocating,point,deadline)
	local bridge=_G.__THDKoakumaPositionR1
	if type(bridge)~='function' then s.bridgeReady=false;return false end
	local now,origin=DotaTime(),bot:GetLocation()
	point=point or origin
	if active and Distance(origin,point)>320 then s.bridgeReady=false;return false end
	local ttl=relocating and math.min(TTL,math.max(0.01,(deadline or now+TTL)-now)) or TTL
	s.sequence=s.sequence+1
	local c=s.snapshot
	local threats=active and not relocating and c and c.threats or {}
	local front=c and c.front or origin
	local back=c and c.back or {x=0,y=0}
	local payload=string.format('2 %.0f %.6f %.3f %d %d %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.6f %.6f %d',
		s.sequence,now,ttl,active and 1 or 0,active and relocating and 1 or 0,
		origin.x,origin.y,point.x,point.y,48,math.max(0,bot:GetAttackRange()),front.x,front.y,back.x,back.y,#threats)
	for _,threat in ipairs(threats) do
		payload=payload..string.format(' %.3f %.3f %.3f %.3f',threat.point.x,threat.point.y,threat.radius,threat.weight)
	end
	local ok,result=pcall(bridge,payload)
	s.bridgeReady=ok and result==5
	s.bridgeUntil=s.bridgeReady and now+ttl or -90
	if s.bridgeReady then s.publishedActive=active end
	return s.bridgeReady
end
local function Note(bot,event,task,reason)
	print(string.format('[KoakumaPositionR1] revision=R2 time=%.3f pid=%d event=%s key=%s reason=%s',
		DotaTime(),bot:GetPlayerID(),event,task and task.key or 'none',reason or 'none'))
end
local function Release(bot,s,reason)
	local task=s.lease or s.plan
	if task then
		Note(bot,'ended',task,reason)
		s.retryAt=DotaTime()+HOLD
		s.handoffUntil=DotaTime()+0.35
	end
	s.lease,s.plan,s.point=nil,nil,nil
	if task or s.publishedActive then s.nextAt=-90 end
	-- 先撤销已提交短退的原生租约；再入预算只属于本provider，不冻结其它ROAM任务。
	if s.publishedActive then Publish(bot,s,false,false) end
	if s.advice then s.advice.needsMove=false;s.advice.relocating=false end
end
local function Clear(bot,s,reason)
	Release(bot,s,reason)
	s.lease,s.plan,s.anchor,s.snapshot,s.point,s.target=nil,nil,nil,nil,nil,nil
	s.frontUnit=nil;s.frontUntil=nil
	if reason=='clock_reset' then s.contextUntil=-90;s.spellOpportunityUntil=-90;s.handoffUntil=-90 end
	s.advice={active=false,needsMove=false,bridgeReady=false,safeForCast=true,reason=reason}
	if s.publishedActive then Publish(bot,s,false,false) end
	s.publishedActive=false
	return s.advice
end
local function Snapshot(bot,now,s)
	local c={at=now,origin=Copy(bot:GetLocation()),enemies={},heroes={},allies={},engaged=false}
	c.range,c.spellReady,c.castable=Range(bot)
	local friends={}
	-- 2019接口只给可见单位，半径严格小于1600；幻象仍保留为实际近身威胁。
	for _,ally in ipairs(bot:GetNearbyHeroes(1599,false,BOT_MODE_NONE)) do
		if ally~=bot and Visible(ally) and not ally:IsIllusion() then friends[ally]=true end
	end
	for _,enemy in ipairs(bot:GetNearbyHeroes(1599,true,BOT_MODE_NONE)) do
		if Visible(enemy) and enemy:GetTeam()~=bot:GetTeam() then
			if #c.enemies<16 then
				c.enemies[#c.enemies+1]={unit=enemy,point=Copy(enemy:GetLocation()),range=math.max(0,enemy:GetAttackRange()),target=enemy:GetAttackTarget()}
			else c.overflow=true end
			if #c.heroes<10 and Illusions.IsEnemyHeroCandidate(bot,enemy) and not enemy:IsInvulnerable() then c.heroes[#c.heroes+1]=enemy end
			-- 不能反查敌方受伤；自身攻击接触与敌方攻击友军共同表示接战。
			if enemy:GetAttackTarget()==bot or friends[enemy:GetAttackTarget()]
			or (bot:GetAttackTarget()==enemy
				and GetUnitToUnitDistance(bot,enemy)<=bot:GetAttackRange()+200) then c.engaged=true end
		end
	end
	for ally in pairs(friends) do
		local target=ally:GetAttackTarget()
		local fighting=ally:WasRecentlyDamagedByAnyHero(2)
			or (Visible(target) and target:IsHero() and target:GetTeam()~=bot:GetTeam())
		if fighting and ally:GetHealth()/math.max(1,ally:GetMaxHealth())>=0.45 then
			c.allies[#c.allies+1]={unit=ally,point=Copy(ally:GetLocation())}
			c.engaged=true
		end
	end
	c.engaged=c.engaged or bot:WasRecentlyDamagedByAnyHero(2)
	local supported=#c.heroes>=2 and #c.allies>=1 and c.engaged
	if supported then s.contextUntil=now+1 end
	-- 前排刚撤开时仍容许一次降险短退；不把失去掩护误判成已安全。
	c.active=not c.overflow and #c.heroes>=2 and c.engaged and c.range>0
		and (supported or now<(s.contextUntil or -90))
	if not c.active then return c end
	local observation=Towers.Observe(bot,'koakuma_position')
	c.towers=observation.towers;c.available=observation.available
	-- 复用现有可见来源注册，不启动另一个避让/移动控制器。
	c.zones=Zones.Get(bot)
	c.margin=math.max(24,bot:GetBoundingRadius())+32
	return c
end
local function PickTarget(bot,s,c,now)
	local best,value=nil,math.huge
	local preferred=J.GetProperTarget(bot)
	for _,enemy in ipairs(c.heroes) do
		local score=Distance(c.origin,enemy:GetLocation())-(enemy==preferred and 40 or 0)
		if score<value then best,value=enemy,score end
	end
	if s.target and Visible(s.target) and now<(s.targetUntil or -90) then
		for _,enemy in ipairs(c.heroes) do
			if enemy==s.target and Distance(c.origin,enemy:GetLocation())<=value+180 then return enemy end
		end
	end
	if best~=s.target then s.targetUntil=now+HOLD end
	s.target=best
	return best
end
local function Covered(point,enemy,allies)
	local length=Distance(point,enemy.point)
	if length<1 then return false end
	for _,ally in ipairs(allies) do
		local gap=Distance(ally.point,enemy.point)
		if gap+80<length and gap<850 and Distance(point,ally.point)<750
		and Geometry.SegmentDistanceToPoint(point,enemy.point,ally.point)<280 then return true end
	end
	return false
end
local function Boundary(bot,s,c,now)
	local friend,best=nil,math.huge
	for _,ally in ipairs(c.allies) do
		local value=Distance(ally.point,c.target:GetLocation())
		if ally.unit==s.frontUnit and now<(s.frontUntil or -90) then value=value-120 end
		if value<best then friend,best=ally,value end
	end
	if friend then
		if s.frontUnit~=friend.unit then s.frontUnit=friend.unit;s.frontUntil=now+HOLD end
		c.front=Copy(friend.point)
		local target=c.target:GetLocation()
		local length=Distance(c.front,target)
		if length>0.001 then c.back={x=(c.front.x-target.x)/length,y=(c.front.y-target.y)/length} end
	end
	c.threats={}
	local function Add(point,radius,weight)
		if radius<=0 or radius>4096 or #c.threats>=24 then c.guardOverflow=true;return end
		c.threats[#c.threats+1]={point=point,radius=radius,weight=weight}
	end
	for _,enemy in ipairs(c.enemies) do
		Add(enemy.point,math.max(300,enemy.range+96),(enemy.target==bot and 1.35 or 1)
			*(Covered(c.origin,enemy,c.allies) and 0.72 or 1))
	end
	for _,zone in ipairs(c.zones) do
		if zone.expiresAt>now and zone.center then Add(zone.center,(tonumber(zone.effectiveRadius or zone.radius) or 0)+c.margin,2) end
	end
	for _,tower in ipairs(c.towers) do
		if tower.center then Add(tower.center,(tonumber(tower.effectiveRadius or tower.radius) or 0)+96,2) end
	end
end
local function OutputAvailable(bot,c)
	local canCast,canAttack=false,false
	for _,enemy in ipairs(c.heroes) do
		local distance=GetUnitToUnitDistance(bot,enemy)
		if not bot:IsDisarmed() and not enemy:IsAttackImmune() and distance<=bot:GetAttackRange() then canAttack=true end
		if not enemy:IsMagicImmune() and not enemy:HasModifier('modifier_item_sphere_target') then
			for _,spell in ipairs(c.castable) do
				if distance<=spell.range and (spell.name~='ability_thdots_koakuma01'
					or not enemy:HasModifier('modifier_item_green_dam_barrier')
					or bot:HasModifier('modifier_item_pomojinlingli')) then canCast=true end
			end
		end
	end
	return canCast,canCast or canAttack
end
local function Evaluate(c,point)
	local risk,nearest,pressure,cover=0,math.huge,0,0
	local targetPoint=c.target:GetLocation()
	local tx,ty=targetPoint.x-point.x,targetPoint.y-point.y
	local targetDistance=math.max(1,math.sqrt(tx*tx+ty*ty))
	for _,enemy in ipairs(c.enemies) do
		local gap=Distance(point,enemy.point)
		local radius=math.max(300,enemy.range+96)
		local protected=Covered(point,enemy,c.allies)
		local weight=enemy.target==c.bot and 1.35 or 1
		local near=math.max(0,(radius-gap)/radius)
		risk=risk+near*weight*(protected and 0.72 or 1)
		if protected then cover=cover+1 end
		if enemy.target==c.bot and gap<=radius+100 then pressure=pressure+1 end
		if gap<750 and gap>1 then
			local facing=((enemy.point.x-point.x)*tx+(enemy.point.y-point.y)*ty)/(gap*targetDistance)
			if facing<0.25 then risk=risk+(750-gap)/750*0.35 end
		end
		nearest=math.min(nearest,gap)
	end
	for _,zone in ipairs(c.zones) do
		if zone.expiresAt>c.at and Geometry.PointInCircle(point,zone,c.margin) then risk=risk+1.5 end
	end
	for _,tower in ipairs(c.towers) do
		if Geometry.PointInCircle(point,tower,96) then risk=risk+1.5 end
	end
	local upper=math.max(100,c.range-65)
	local lower=math.min(upper-50,math.max(350,c.range-250))
	local working=math.max(0,targetDistance-upper)/220*0.7+math.max(0,lower-targetDistance)/250*0.35
	return {risk=risk,nearest=nearest,pressure=pressure,cover=cover,distance=targetDistance,
		score=risk*1.3+working+(cover==0 and 0.12 or 0)}
end
local function PathSafe(c,point)
	return c.available and IsLocationVisible(point) and IsLocationPassable(point)
		and Geometry.ValidateMovementSegment(c.origin,point,c.zones,c.margin,true)
		and Geometry.ValidateMovementSegment(c.origin,point,c.towers,96,true)
		and Geometry.ValidateLocalTerrainSegment(c.origin,point,true)
end
local function Project(origin,point,step)
	local distance=Distance(origin,point)
	if distance<=step then return Copy(point) end
	return Geometry.MakeVector(origin.x+(point.x-origin.x)*step/distance,
		origin.y+(point.y-origin.y)*step/distance,origin.z)
end
local function ChoosePoint(bot,s,c,current,now)
	local step=math.min(180,bot:GetCurrentMovementSpeed()*0.35)
	if step<80 then return nil end
	local origin,target=c.origin,c.target:GetLocation()
	local candidates={}
	local function Add(point)
		if #candidates<12 and Distance(origin,point)>=80 and Distance(origin,point)<=step+1
		and Distance(point,target)>=current.distance-16 then candidates[#candidates+1]=point end
	end
	if s.anchor and Distance(origin,s.anchor)<=step then Add(Copy(s.anchor)) end
	local angle=math.atan2(origin.y-target.y,origin.x-target.x)
	for index=0,7 do
		local a=angle+index*math.pi/4
		Add(Geometry.MakeVector(origin.x+math.cos(a)*step,origin.y+math.sin(a)*step,origin.z))
	end
	local ally,best=nil,math.huge
	for _,friend in ipairs(c.allies) do
		local distance=Distance(origin,friend.point)
		if distance<best then ally,best=friend,distance end
	end
	if ally then
		local ax,ay=ally.point.x-target.x,ally.point.y-target.y
		local length=math.max(1,math.sqrt(ax*ax+ay*ay));ax,ay=ax/length,ay/length
		for _,side in ipairs({0,160,-160}) do
			Add(Project(origin,Geometry.MakeVector(ally.point.x+ax*250-ay*side,
				ally.point.y+ay*250+ax*side,origin.z),step))
		end
	end
	local bestPoint,bestValue,bestStats=nil,current.risk-0.08,current
	for _,point in ipairs(candidates) do
		if PathSafe(c,point) then
			local stats=Evaluate(c,point)
			-- 只购买实际降险收益；射程更理想不再产生独立ROAM候选。
			local value=stats.risk+Distance(origin,point)/4000
			if stats.risk<=current.risk-0.10 and value<bestValue then
				bestPoint,bestValue,bestStats=point,value,stats
			end
		end
	end
	-- 保留短时有效旧点；风险恶化时立即放弃，不为迟滞硬撑危险落点。
	if s.point and now<(s.pointUntil or -90) and Distance(origin,s.point)>=80
	and Distance(origin,s.point)<=step+1 and Distance(s.point,target)>=current.distance-16 and PathSafe(c,s.point) then
		local old=Evaluate(c,s.point)
		if old.risk<=current.risk-0.10 and old.risk<=bestStats.risk+0.04
		and old.risk+Distance(origin,s.point)/4000<=bestValue+0.04 then
			bestPoint,bestStats,bestValue=s.point,old,old.risk+Distance(origin,s.point)/4000
		end
	end
	if not bestPoint or current.risk-bestStats.risk<0.10 then return nil end
	if not s.point or Distance(bestPoint,s.point)>64 then s.pointUntil=now+HOLD end
	s.point=Copy(bestPoint)
	return s.point,bestStats
end
function P.Update(bot)
	if not Hero(bot) then return inactive end
	local s,now=State(bot),DotaTime()
	if s.lastAt and now<s.lastAt then Clear(bot,s,'clock_reset');s.nextAt=-90;s.retryAt=-90 end
	s.lastAt=now
	if J.IsRetreating(bot) or J.IsSeriouslyRetreating(bot) then return Clear(bot,s,'retreat') end
	if s.lease and now>=s.lease.deadline then Release(bot,s,'lease_deadline') end
	local defend=Defend.GetPositionMission(bot)
	local defendKey=defend and (tostring(defend.lane)..':'..defend.key) or nil
	if now<s.nextAt and s.advice and s.defendKey==defendKey and (not s.advice.target or Visible(s.advice.target))
	and (not s.snapshot or Distance(bot:GetLocation(),s.snapshot.origin)<=192) then
		s.advice.bridgeReady=s.bridgeReady and now<(s.bridgeUntil or -90)
		return s.advice
	end
	s.nextAt,s.defendKey=now+INTERVAL,defendKey
	local c=Snapshot(bot,now,s);c.bot=bot
	if not c.active then return Clear(bot,s,'no_teamfight') end
	c.target=PickTarget(bot,s,c,now)
	if not c.target then return Clear(bot,s,'no_target') end
	-- 目标身份改变就废弃旧任务，不能把旧位置租约套在新交战目标上。
	if (s.plan and s.plan.positionTarget~=c.target) or (s.lease and s.lease.positionTarget~=c.target) then
		Release(bot,s,'target_changed')
	end
	local current=Evaluate(c,c.origin)
	c.canCast,c.canOutput=OutputAvailable(bot,c)
	local enter=bot:HasModifier('modifier_koakuma04') and 0.22 or ENTER_RISK
	local danger=current.risk>=enter or (current.pressure>0 and current.risk>=0.18)
		or (current.nearest<300 and current.cover==0)
	local urgent=current.risk>=URGENT_RISK or current.pressure>=2 or current.nearest<250
	local opportunity=c.canCast or now<(s.spellOpportunityUntil or -90)
	local point,stats
	if (danger or (s.lease and current.risk>EXIT_RISK) or defend)
	and (not opportunity or urgent or defend) then point,stats=ChoosePoint(bot,s,c,current,now) end
	Boundary(bot,s,c,now)
	s.snapshot=c
	if defend then
		-- 有效防线仍由守塔持有任务和锚点，R2不另起模式拉扯。
		if s.lease or s.plan then Release(bot,s,'defend_anchor_handoff') end
		if point and current.risk>=0.20 and stats.risk<=current.risk-0.08
		and Defend.TryPositionCover(bot,defend,point) then
			defend=Defend.GetPositionMission(bot)
			s.defendKey=defend and (tostring(defend.lane)..':'..defend.key) or nil
		end
		local anchor=defend and defend.location or c.origin
		s.anchor=Distance(c.origin,anchor)<=320 and Copy(anchor) or Copy(c.origin)
		point,stats=nil,nil
	end
	if s.lease and (not Visible(s.lease.positionTarget)
		or not PathSafe(c,s.lease.location) or Evaluate(c,s.lease.location).risk>s.lease.risk+0.15
		or current.risk<=EXIT_RISK or (opportunity and not urgent)) then
		Release(bot,s,current.risk<=EXIT_RISK and 'safe_again' or opportunity and not urgent and 'spell_opportunity' or 'lease_invalid')
		point,stats=nil,nil
	end
	local relocating=s.lease~=nil
	if relocating then point=s.lease.location;stats=Evaluate(c,point) end
	-- 没有可输出的原地动作，也没有已提交短退时不封原生入口；候选不能提前取得控制权。
	local nativeActive=relocating or (c.canOutput and not c.guardOverflow)
	local accepted=Publish(bot,s,nativeActive,relocating,relocating and point or c.origin,s.lease and s.lease.deadline)
	s.advice={active=true,target=c.target,point=point and Copy(point) or Copy(c.origin),needsMove=point~=nil,
		bridgeReady=accepted,safeForCast=current.nearest>=250 and current.risk<=0.80 and current.pressure<2,
		risk=current.risk,candidateRisk=stats and stats.risk or current.risk,range=c.range,spellReady=c.spellReady,sampledAt=now,
		urgent=urgent,danger=danger,canCast=opportunity,canOutput=c.canOutput,relocating=relocating,
		defendMission=defend~=nil,reason=defend and ('defend_'..defend.phase) or (point and 'safer_spell_band' or 'hold_spell_band')}
	return s.advice
end
function P.GetAdvice(bot) return P.Update(bot) end
local function Eligible(bot,advice)
	return advice.active and advice.bridgeReady and advice.needsMove and not advice.defendMission
		and not Actions.Protected(bot) and not J.CanNotUseAction(bot) and not bot:IsRooted()
		and not J.IsRetreating(bot) and not J.IsSeriouslyRetreating(bot)
end
function P.Prepare(bot)
	local advice=P.Update(bot)
	if not Hero(bot) or not Eligible(bot,advice) then return nil,0 end
	local s,now=State(bot),DotaTime()
	if now<s.retryAt then return nil,0 end
	if not advice.danger and not s.lease then return nil,0 end
	if (advice.canCast or now<(s.spellOpportunityUntil or -90)) and not advice.urgent then return nil,0 end
	if advice.candidateRisk>advice.risk-0.10 then return nil,0 end
	if s.plan and now>=s.plan.deadline then Release(bot,s,'candidate_deadline');return nil,0 end
	if not s.plan then
		local distance=GetUnitToLocationDistance(bot,advice.point)
		local seconds=distance/math.max(1,bot:GetCurrentMovementSpeed())+0.08
		if distance<80 or distance>180 or seconds>0.5 then return nil,0 end
		s.serial=s.serial+1
		s.plan={executionVersion=2,key='koakuma_position:'..s.serial,provider='koakuma_position',intent='move',
			positionTarget=advice.target,location=Copy(advice.point),risk=advice.candidateRisk,preparedAt=now,
			positionDefensive=true,positionScore=advice.urgent and 0.985 or 0.965,
			deadline=now+seconds,stallSeconds=0.30,tolerance=40,arrivalRadius=40,
			progressPolicy='distance',mode=BOT_MODE_ROAM,reason='koakuma_danger_step'}
		Note(bot,'prepared',s.plan,'bounded_correction')
	end
	if s.plan.positionTarget~=advice.target or not Visible(s.plan.positionTarget) or not PathSafe(s.snapshot,s.plan.location)
	or Evaluate(s.snapshot,s.plan.location).risk>s.plan.risk+0.15 then return nil,0 end
	local task={};for key,value in pairs(s.plan) do task[key]=value end
	task.validUntil=math.min(now+0.30,task.deadline)
	return task,task.positionScore
end
function P.Start(bot,task)
	local advice=P.Update(bot)
	if not task or task.positionTarget~=advice.target or not Eligible(bot,advice) or DotaTime()>=task.deadline then return false end
	local s=State(bot)
	if not s.plan or task.key~=s.plan.key then return false end
	if s.lease and s.lease.key==task.key then
		-- 模式每次提交都会回到Start，同一任务不续期、不逐帧重发桥或日志。
		task.deadline=math.min(task.deadline,s.lease.deadline)
		return advice.bridgeReady and DotaTime()<task.deadline
	end
	if not PathSafe(s.snapshot,task.location) or not Visible(task.positionTarget)
	or Evaluate(s.snapshot,task.location).risk>task.risk+0.15 then return false end
	if not Publish(bot,s,true,true,task.location,task.deadline) then return false end
	s.lease=task
	Note(bot,'started',task,'native_lease_accepted')
	return true
end
function P.Execute(bot,task)
	if Actions.Protected(bot) or J.CanNotUseAction(bot) then return {status='PROTECTED',reason='protected_lifecycle'} end
	local advice=P.Update(bot)
	local s,now=State(bot),DotaTime()
	if not s.lease or s.lease.key~=task.key or task.positionTarget~=advice.target
		or not Eligible(bot,advice) or now>=task.deadline then
		return {status='COMPLETE',reason='koakuma_position_handoff'}
	end
	local distance=GetUnitToLocationDistance(bot,task.location)
	if distance<=40 or Evaluate(s.snapshot,bot:GetLocation()).risk<=EXIT_RISK then
		return {status='COMPLETE',reason='koakuma_position_arrived'}
	end
	if not PathSafe(s.snapshot,task.location) then return {status='BLOCKED',reason='koakuma_position_path_changed'} end
	local before=Tasks.Capture(bot)
	-- 复用普通动作意图；同一短步不强制重发，不清施法队列，也不发STOP。
	Actions.Move(bot,task.location,40,'move',false,'roam')
	return Tasks.ResultAfter(bot,task,before)
end
function P.End(bot,task,reason)
	if not Hero(bot) then return end
	local s=State(bot)
	if task and (not s.lease or s.lease.key~=task.key) and (not s.plan or s.plan.key~=task.key) then return end
	Release(bot,s,reason)
end
function P.NoteSpellOpportunity(bot,available)
	if Hero(bot) then State(bot).spellOpportunityUntil=available and DotaTime()+0.20 or -90 end
end
function P.OnCast(bot)
	if not Hero(bot) then return end
	local s=State(bot)
	-- 已发单技能沿用Actions保护；只交还位置任务，不清队列或重放旧移动。
	if s.lease or s.plan then Release(bot,s,'cast_handoff') end
	s.nextAt=-90
end
function P.YieldToCombat(bot)
	if not Hero(bot) then return false end
	local s=State(bot)
	return DotaTime()<(s.handoffUntil or -90) and s.advice and s.advice.active and s.advice.canOutput
end
function P.SafePoint(bot,point)
	-- 普通射程跳跃也不能另起前压点；紧急逃生另有入口，保持原有生存优先级。
	local defend=Hero(bot) and Defend.GetPositionMission(bot) or nil
	if defend and (point==nil or Distance(point,defend.location)>80) then return false end
	local advice=P.Update(bot)
	if not advice.active then return true end
	local c=State(bot).snapshot
	if not point or not c or not c.available or not IsLocationVisible(point) or not IsLocationPassable(point) then return false end
	for _,zone in ipairs(c.zones) do if Geometry.PointInCircle(point,zone,c.margin) then return false end end
	for _,tower in ipairs(c.towers) do if Geometry.PointInCircle(point,tower,96) then return false end end
	local stats=Evaluate(c,point)
	-- 跳跃只验落点；沿用同份威胁和掩护，避免另起追击目的地。
	return stats.nearest>=400 and stats.risk<=math.min(0.65,advice.risk+0.05)
		and stats.distance<=c.range and stats.cover>0
end
function P.CanCast(bot,target)
	local advice=P.Update(bot)
	-- 首跳已在当前Q/W射程就允许输出；剥离/斩杀不经此普通目标建议入口。
	return not advice.active or (Visible(target) and GetUnitToUnitDistance(bot,target)<=advice.range)
end
return P
