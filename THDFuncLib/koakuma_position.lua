-- 小恶魔团战共用站位建议：原生只限制危险追击，ROAM只执行有截止时间的短纠偏。
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Illusions=require(GetScriptDirectory()..'/THDFuncLib/illusion')
local Geometry=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local Towers=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local P={}
local INTERVAL,TTL,HOLD=0.25,0.55,0.60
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
local function Range(bot)
	local range,ready=0,false
	local w=bot:GetAbilityByName('ability_thdots_koakuma02')
	local reserve=0.25*(w and w:GetLevel()>0 and w:GetManaCost() or 0)
	for _,name in ipairs({'ability_thdots_koakuma01','ability_thdots_koakuma02'}) do
		local ability=bot:GetAbilityByName(name)
		if ability and ability:GetLevel()>0 then
			range=math.max(range,math.max(0,ability:GetCastRange()))
			if not bot:IsSilenced() and ability:IsFullyCastable()
			and bot:GetMana()-ability:GetManaCost()>=reserve then ready=true end
		end
	end
	return range,ready
end
local function Publish(bot,s,active,relocating,point,deadline)
	local bridge=_G.__THDKoakumaPositionR1
	if type(bridge)~='function' then s.bridgeReady=false;return false end
	local now,origin=DotaTime(),bot:GetLocation()
	point=point or origin
	if active and Distance(origin,point)>320 then s.bridgeReady=false;return false end
	local ttl=relocating and math.min(TTL,math.max(0.01,(deadline or now+TTL)-now)) or TTL
	s.sequence=s.sequence+1
	local payload=string.format('1 %.0f %.6f %.3f %d %d %.3f %.3f %.3f %.3f %.3f %.3f',
		s.sequence,now,ttl,active and 1 or 0,active and relocating and 1 or 0,
		origin.x,origin.y,point.x,point.y,48,math.max(0,bot:GetAttackRange()))
	local ok,result=pcall(bridge,payload)
	s.bridgeReady=ok and result==4
	s.bridgeUntil=s.bridgeReady and now+ttl or -90
	return s.bridgeReady
end
local function Note(bot,event,task,reason)
	print(string.format('[KoakumaPositionR1] time=%.3f pid=%d event=%s key=%s reason=%s',
		DotaTime(),bot:GetPlayerID(),event,task and task.key or 'none',reason or 'none'))
end
local function Clear(bot,s,reason)
	if s.lease then Note(bot,'release',s.lease,reason) end
	s.lease,s.plan,s.anchor,s.snapshot,s.point,s.target=nil,nil,nil,nil,nil,nil
	s.advice={active=false,needsMove=false,bridgeReady=false,safeForCast=true,reason=reason}
	if s.publishedActive then Publish(bot,s,false,false) end
	s.publishedActive=false
	return s.advice
end
local function Snapshot(bot,now)
	local c={at=now,origin=Copy(bot:GetLocation()),enemies={},heroes={},allies={},engaged=false}
	c.range,c.spellReady=Range(bot)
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
	c.active=not c.overflow and #c.heroes>=2 and #c.allies>=1 and c.engaged and c.range>0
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
	local step=math.min(230,bot:GetCurrentMovementSpeed()*0.65)
	if step<128 then return nil end
	local origin,target=c.origin,c.target:GetLocation()
	local candidates={}
	local function Add(point)
		if #candidates<12 and Distance(origin,point)>=128 and Distance(origin,point)<=step+1 then candidates[#candidates+1]=point end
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
	local bestPoint,bestValue,bestStats=nil,current.score-0.15,current
	for _,point in ipairs(candidates) do
		if PathSafe(c,point) then
			local stats=Evaluate(c,point)
			local value=stats.score+Distance(origin,point)/1600
			-- 冷却/缺蓝时仍可降低真实危险，但不为暂时无法输出的射程收益前压。
			if (c.spellReady or stats.risk<=current.risk-0.08) and value<bestValue then
				bestPoint,bestValue,bestStats=point,value,stats
			end
		end
	end
	-- 保留短时有效旧点；风险恶化时立即放弃，不为迟滞硬撑危险落点。
	if s.point and now<(s.pointUntil or -90) and Distance(origin,s.point)>=128
	and Distance(origin,s.point)<=step+1 and PathSafe(c,s.point) then
		local old=Evaluate(c,s.point)
		if (c.spellReady or old.risk<=current.risk-0.08)
		and old.risk<=bestStats.risk+0.08 and old.score+Distance(origin,s.point)/1600<=bestValue+0.10 then
			bestPoint,bestStats,bestValue=s.point,old,old.score+Distance(origin,s.point)/1600
		end
	end
	if not bestPoint or current.score-bestValue<0.18 then return nil end
	if bestStats.risk>current.risk+0.03 then return nil end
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
	if now<s.nextAt and s.advice and (not s.advice.target or Visible(s.advice.target)) then
		s.advice.bridgeReady=s.bridgeReady and now<(s.bridgeUntil or -90)
		return s.advice
	end
	s.nextAt=now+INTERVAL
	local c=Snapshot(bot,now);c.bot=bot
	if not c.active then return Clear(bot,s,'no_teamfight') end
	c.target=PickTarget(bot,s,c,now)
	if not c.target then return Clear(bot,s,'no_target') end
	-- 目标身份改变就废弃旧任务，不能把旧位置租约套在新交战目标上。
	if (s.plan and s.plan.positionTarget~=c.target) or (s.lease and s.lease.positionTarget~=c.target) then
		s.plan,s.lease=nil,nil;s.retryAt=now+HOLD
	end
	-- 原地安全圆不能随每次采样向前滑动；仅上下文重入或明显外部位移重建锚点。
	if not s.anchor or Distance(c.origin,s.anchor)>320 then s.anchor=Copy(c.origin) end
	local current=Evaluate(c,c.origin)
	local point,stats=ChoosePoint(bot,s,c,current,now)
	s.snapshot=c
	if s.lease and (now>=s.lease.deadline or not Visible(s.lease.positionTarget)
		or not PathSafe(c,s.lease.location) or Evaluate(c,s.lease.location).risk>s.lease.risk+0.15
		or (not c.spellReady and Distance(c.origin,s.lease.location)>48
			and Evaluate(c,s.lease.location).risk>current.risk-0.08)) then
		s.lease=nil;s.plan=nil;s.retryAt=now+HOLD
	end
	local relocating=s.lease~=nil
	if relocating then point=s.lease.location;stats=Evaluate(c,point) end
	local accepted=Publish(bot,s,true,relocating,relocating and point or s.anchor,s.lease and s.lease.deadline)
	s.publishedActive=true
	s.advice={active=true,target=c.target,point=point and Copy(point) or Copy(s.anchor),needsMove=point~=nil,
		bridgeReady=accepted,safeForCast=current.nearest>=250 and current.risk<=0.80 and current.pressure<2,
		risk=current.risk,candidateRisk=stats and stats.risk or current.risk,range=c.range,spellReady=c.spellReady,sampledAt=now,
		reason=point and 'safer_spell_band' or 'hold_spell_band'}
	return s.advice
end
function P.GetAdvice(bot) return P.Update(bot) end
local function Eligible(bot,advice)
	return advice.active and advice.bridgeReady and advice.needsMove
		and not Actions.Protected(bot) and not J.CanNotUseAction(bot) and not bot:IsRooted()
		and not J.IsRetreating(bot) and not J.IsSeriouslyRetreating(bot)
end
function P.Prepare(bot)
	local advice=P.Update(bot)
	if not Hero(bot) or not Eligible(bot,advice) then return nil,0 end
	local s,now=State(bot),DotaTime()
	if now<s.retryAt then return nil,0 end
	if not advice.spellReady and advice.candidateRisk>advice.risk-0.08 then return nil,0 end
	if s.plan and now>=s.plan.deadline then s.plan=nil;s.retryAt=now+HOLD;return nil,0 end
	if not s.plan then
		local distance=GetUnitToLocationDistance(bot,advice.point)
		local seconds=distance/math.max(1,bot:GetCurrentMovementSpeed())+0.12
		if distance<128 or distance>250 or seconds>0.8 then return nil,0 end
		s.serial=s.serial+1
		s.plan={executionVersion=2,key='koakuma_position:'..s.serial,provider='koakuma_position',intent='move',
			positionTarget=advice.target,location=Copy(advice.point),risk=advice.candidateRisk,preparedAt=now,
			positionDefensive=advice.risk>=0.20 and advice.candidateRisk<=advice.risk-0.08,
			deadline=now+math.min(0.8,seconds),stallSeconds=0.40,tolerance=48,arrivalRadius=48,
			progressPolicy='distance',mode=BOT_MODE_ROAM,reason='koakuma_safer_spell_band'}
		Note(bot,'prepared',s.plan,'bounded_correction')
	end
	if s.plan.positionTarget~=advice.target or not Visible(s.plan.positionTarget) or not PathSafe(s.snapshot,s.plan.location)
	or Evaluate(s.snapshot,s.plan.location).risk>s.plan.risk+0.15 then return nil,0 end
	local task={};for key,value in pairs(s.plan) do task[key]=value end
	task.validUntil=math.min(now+0.30,task.deadline)
	return task,0.98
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
		return {status='INVALID',reason='koakuma_position_lease_invalid'}
	end
	local distance=GetUnitToLocationDistance(bot,task.location)
	if distance<=48 then
		s.anchor=Copy(task.location)
		return {status='COMPLETE',reason='koakuma_position_arrived'}
	end
	if not PathSafe(s.snapshot,task.location) then return {status='BLOCKED',reason='koakuma_position_path_changed'} end
	local before=Tasks.Capture(bot)
	-- 复用普通动作意图；同一短步不强制重发，不清施法队列，也不发STOP。
	Actions.Move(bot,task.location,48,'move',false,'roam')
	return Tasks.ResultAfter(bot,task,before)
end
function P.End(bot,task,reason)
	if not Hero(bot) then return end
	local s=State(bot)
	if s.lease and (not task or s.lease.key==task.key) then s.lease=nil end
	if s.plan and (not task or s.plan.key==task.key) then s.plan=nil end
	s.retryAt=DotaTime()+HOLD
	if s.advice and s.advice.active then
		s.advice.bridgeReady=Publish(bot,s,true,false,s.anchor)
	else Publish(bot,s,false,false) end
	Note(bot,'ended',task,reason)
end
function P.SafePoint(bot,point)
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
