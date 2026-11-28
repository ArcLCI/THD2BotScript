-- 天辉按分路争符，夜魇全队争夺同一符点；个人动作仍由 mode_task 提交。
local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local LaneAssignment = require(GetScriptDirectory()..'/THDFuncLib/modes/laning/lane_assignment')
local Geometry = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local TowerSafety = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Wasteland = require(GetScriptDirectory()..'/THDFuncLib/modes/rune/wasteland_config')
local O = {VERSION='OPENING-DIRE-CONTEST-20261128-R3', DEADLINE=12, PICKUP_END=8, COMBAT_END=30, CHECK_END=45}
local HEALTH_TO_ADVANCE = 0.65
local OBSERVATION_INTERVAL = 0.25
local AMBUSH_CLEAR_SECONDS = 4

local function Copy(source)
	local result={};for key,value in pairs(source or {}) do result[key]=value end;return result
end
local function AllyValid(unit)
	return unit~=nil and not unit:IsNull() and unit:IsAlive() and unit:IsHero() and not unit:IsIllusion()
end
local function EnemyVisible(unit)
	-- 无敌敌人仍可能封路；威胁观察不复用会排除无敌目标的进攻筛选。
	-- Bot API不能对敌人查询IsIllusion；敌方人数在观察和争夺判断中按PlayerID去重。
	return unit~=nil and not unit:IsNull() and unit:GetTeam()~=GetTeam() and unit:CanBeSeen() and unit:IsAlive() and unit:IsHero()
end
local function UnavailableReason(unit)
	if J.GetHP(unit)<HEALTH_TO_ADVANCE then return 'low_health' end
	if unit:IsStunned() then return 'stunned' end
	if unit:IsHexed() then return 'hexed' end
	if unit:IsRooted() then return 'rooted' end
	if unit:IsNightmared() then return 'nightmared' end
	-- 规避短步本身不能把队友永远排除在支援人数外；明确进入原生Retreat才按撤退计。
	if unit:IsBot() and unit:GetActiveMode()==BOT_MODE_RETREAT then return 'retreating' end
end
local function Lane(unit)
	local lane=unit:GetAssignedLane()
	if lane==LANE_TOP or lane==LANE_MID or lane==LANE_BOT then return lane end
	local position=LaneAssignment.GetAssignedPosition(unit)
	local role=position==LaneAssignment.POSITION_MID and 'mid'
		or ((position==LaneAssignment.POSITION_SAFE_CORE or position==LaneAssignment.POSITION_HARD_SUPPORT) and 'safe' or 'off')
	return LaneAssignment.GetLaneForRole(GetTeam(),role)
end
local function Roster()
	local result={}
	-- GetTeamMember接收队内序号，不能传PlayerID；自机只加入一次。
	for index=1,#GetTeamPlayers(GetTeam()) do
		local member=GetTeamMember(index)
		if AllyValid(member) then result[#result+1]={unit=member,id=member:GetPlayerID(),lane=Lane(member)} end
	end
	return result
end
local function Anchor(lane)
	local tower=GetTower(GetTeam(),lane==LANE_TOP and TOWER_TOP_1 or (lane==LANE_BOT and TOWER_BOT_1 or TOWER_MID_1))
	return tower and tower:GetLocation() or GetAncient(GetTeam()):GetLocation()
end
local function Towards(origin,target,distance,lateral)
	local dx,dy=target.x-origin.x,target.y-origin.y
	local length=math.max(1,math.sqrt(dx*dx+dy*dy))
	return Vector(origin.x+dx/length*distance-dy/length*(lateral or 0),
		origin.y+dy/length*distance+dx/length*(lateral or 0),origin.z)
end
local function BankPoint(rune,anchor,distance,lateral)
	local preferred=Towards(rune,anchor,distance,lateral)
	local fallback=nil
	-- 只选静态地形落点；真正移动仍逐段检查视野、塔区和可通行性。
	for _,degrees in ipairs({0,25,-25,50,-50}) do
		local angle=math.rad(degrees)
		local dx,dy=preferred.x-rune.x,preferred.y-rune.y
		local point=Vector(rune.x+dx*math.cos(angle)-dy*math.sin(angle),rune.y+dx*math.sin(angle)+dy*math.cos(angle),rune.z)
		if IsLocationPassable(point) then
			fallback=fallback or point
			if GetHeightLevel(point)>GetHeightLevel(rune) then return point end
		end
	end
	return fallback or anchor
end
local function NearestRune(point,list)
	local best,distance=nil,math.huge
	for _,key in ipairs(list) do
		local location=GetRuneSpawnLocation(key)
		if location then
			local current=Geometry.Distance(point,location)
			if current<distance then best,distance=key,current end
		end
	end
	return best
end
local function NewPlan(bot,roster)
	local lane=Lane(bot)
	local role=LaneAssignment.GetLaneRole(GetTeam(),lane)
	local anchor=Anchor(lane)
	local plan={kind='opening',phase='travel',openingJourneyIndex=1,openingLane=lane,openingGroup=role,
		deadline=O.DEADLINE,arrivalRadius=120,stallSeconds=6,openingGroupIDs={},openingGroupCount=0}
	-- 分组是首轮计划的一部分；提交后不因实时分路或队友距离重新编组。
	for _,entry in ipairs(roster) do
		if entry.lane==lane then plan.openingGroupIDs[entry.id]=true;plan.openingGroupCount=plan.openingGroupCount+1 end
	end
	-- 沿用旧出门锚点；中路塔后落点不可用时也只回退到这条原生行程。
	local second=GetTower(GetTeam(),lane==LANE_TOP and TOWER_TOP_2 or (lane==LANE_BOT and TOWER_BOT_2 or TOWER_MID_2))
	plan.openingGoOut=second and J.Site.GetXUnitsTowardsLocation(second,anchor,300) or Towards(anchor,GetAncient(GetTeam()):GetLocation(),180)
	if role=='mid' then
		local home=GetAncient(GetTeam()):GetLocation()
		local ordinal=1
		for _,entry in ipairs(roster) do if entry.lane==lane and entry.id<bot:GetPlayerID() then ordinal=ordinal+1 end end
		local lateral=(ordinal%2==0 and 1 or -1)*math.min(3,math.ceil(ordinal/2))*180
		local guarded=Wasteland.UseOpeningMidChaseDefense()
		local distance=guarded and 450 or 350
		plan.key='mid';plan.openingStage=plan.openingGoOut
		-- 固定在己方一侧并错位等待，不做巡逻；一旦提交，不随敌人或模式切换改锚点。
		for _,offset in ipairs({lateral,0}) do
			local point=Towards(anchor,home,distance,offset)
			if IsLocationPassable(point) and GetHeightLevel(point)>=GetHeightLevel(anchor) then plan.openingStage=point;break end
		end
		plan.openingCover=plan.openingStage
		plan.openingMidRadius=guarded and 400 or nil
	else
		plan.key=role=='safe' and NearestRune(GetAncient(GetTeam()):GetLocation(),{RUNE_BOUNTY_1,RUNE_BOUNTY_2})
			or NearestRune(anchor,{RUNE_POWERUP_1,RUNE_POWERUP_2})
		if not plan.key then return nil end
		plan.openingRuneLocation=GetRuneSpawnLocation(plan.key)
		local ordinal=1
		for _,entry in ipairs(roster) do
			if entry.lane==lane and entry.id<bot:GetPlayerID() then ordinal=ordinal+1 end
		end
		local lateral=(ordinal%2==0 and 1 or -1)*math.min(3,math.ceil(ordinal/2))*140
		local assembly=Wasteland.UseOpeningLowerRiverDefense() and plan.key==RUNE_POWERUP_2 and 900 or 700
		plan.openingStage=BankPoint(plan.openingRuneLocation,anchor,assembly,lateral)
		plan.openingCover=BankPoint(plan.openingRuneLocation,anchor,350,lateral)
	end
	plan.openingLowerDefense=Wasteland.UseOpeningLowerRiverDefense() and plan.key==RUNE_POWERUP_2
	plan.openingRequired=plan.openingLowerDefense and 2 or math.min(2,plan.openingGroupCount)
	return plan
end
local function ApplyJourney(bot,plan)
	if plan.phase~='travel' then return end
	local now,distance=DotaTime(),GetUnitToLocationDistance(bot,plan.openingStage)
	-- 行程游标只前进；到位后交给等待/取符，离开集结点不会倒追回出门点。
	if distance<=(plan.arrivalRadius or 120) then
		plan.openingJourneyIndex=2;plan.phase='wait'
		plan.openingDepartedAt=plan.openingDepartedAt or now
		plan.openingAssembledAt=plan.openingAssembledAt or now
	elseif plan.openingJourneyIndex==1 then
		local passed=distance+500<Geometry.Distance(plan.openingGoOut,plan.openingStage)
		if GetUnitToLocationDistance(bot,plan.openingGoOut)<=500 or passed then
			plan.openingJourneyIndex=2;plan.openingDepartedAt=now
		end
	end
	plan.location=plan.openingJourneyIndex==1 and plan.openingGoOut or plan.openingStage
end
local function PickCollector(plan,roster)
	local best,priority=nil,math.huge
	for _,entry in ipairs(roster) do
		if plan.openingGroupIDs[entry.id] and (entry.unit:IsBot() or GetUnitToLocationDistance(entry.unit,plan.openingRuneLocation)<=500) then
			local position=LaneAssignment.GetAssignedPosition(entry.unit)
			local current=not entry.unit:IsBot() and 0
				or ((position==LaneAssignment.POSITION_SOFT_SUPPORT or position==LaneAssignment.POSITION_HARD_SUPPORT) and 1 or 2)
			-- 职责/PID决定固定人选；临时血量和控制只决定是否结束，不用于换人。
			if current<priority or (current==priority and (not best or entry.id<best)) then best,priority=entry.id,current end
		end
	end
	return best
end
local function Observe(bot,plan,fresh)
	local now=DotaTime()
	local old=bot.THD_OpeningRuneSight
	if old and old.key==plan.key and (now==old.at or (not fresh and now-old.at<OBSERVATION_INTERVAL)) then
		local usable=true
		for _,enemy in ipairs(old.enemies) do if not EnemyVisible(enemy) then usable=false;break end end
		if usable then return old end
	end
	local lower=GetRuneSpawnLocation(RUNE_POWERUP_2)
	local sight={at=now,key=plan.key,enemies={},enemyIDs={},visible={},recentIDs={},lowerIDs={},lowerCount=0,recentCount=0,nearest=math.huge}
	-- 只扫描Bot可见的英雄小表，整个观察只服务首轮；不读取游戏侧全局敌人。
	for _,enemy in pairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
		if EnemyVisible(enemy) and not sight.visible[enemy:GetPlayerID()] then
			local point,id=enemy:GetLocation(),enemy:GetPlayerID()
			if id>=0 then sight.visible[id]=point end
			if id>=0 and lower and Geometry.Distance(point,lower)<=1500 and not sight.lowerIDs[id] then
				sight.lowerIDs[id]=true;sight.lowerCount=sight.lowerCount+1
			end
			local distance=GetUnitToUnitDistance(bot,enemy)
			if distance<=1100 or (plan.openingRuneLocation and Geometry.Distance(point,plan.openingRuneLocation)<=1100) then
				sight.enemies[#sight.enemies+1]=enemy
				if id>=0 then sight.enemyIDs[id]=true end
				if distance<sight.nearest then sight.nearest,sight.focus=distance,enemy end
			end
		end
	end
	for _,id in ipairs(GetTeamPlayers(GetOpposingTeam())) do
		if not sight.visible[id] and IsHeroAlive(id) then
			local info=GetHeroLastSeenInfo(id)
			local last=info and info[1]
			if last and last.time_since_seen<5 then
				sight.recentIDs[id]=last.location
				if Geometry.Distance(last.location,bot:GetLocation())<=1100
				or (plan.openingRuneLocation and Geometry.Distance(last.location,plan.openingRuneLocation)<=1100) then
					sight.recentCount=sight.recentCount+1
				end
			end
		end
	end
	if Wasteland.UseOpeningLowerRiverDefense() then
		-- 这是可见敌情账本，不是候选任务或跨Bot预订；失去视野不会自动解除埋伏警戒。
		if sight.lowerCount>=3 then
			sight.ambushIDs=Copy(sight.lowerIDs);sight.ambushAt=now;sight.ambushLocations={}
			for id in pairs(sight.lowerIDs) do sight.ambushLocations[id]=sight.visible[id] end
		elseif old and old.ambushIDs then
			sight.ambushIDs,sight.ambushAt=old.ambushIDs,old.ambushAt
			sight.ambushLocations=old.ambushLocations
			local dispersed=now-(old.ambushAt or now)>=AMBUSH_CLEAR_SECONDS
			for id in pairs(old.ambushIDs) do
				if IsHeroAlive(id) and (not sight.visible[id] or Geometry.Distance(sight.visible[id],lower)<=1800) then dispersed=false end
			end
			if dispersed then sight.ambushIDs=nil end
		end
	end
	bot.THD_OpeningRuneSight=sight
	return sight
end
local function Contest(bot,point,sight,roster)
	-- 与可见敌情共用0.25秒快照；模式报价逐帧调用时不重复采样地形和支援成员。
	for _,cached in ipairs(sight.contests or {}) do
		if Geometry.Distance(cached.point,point)<=96 then return cached end
	end
	local result={point=point,allies=0,enemies=0,recent=0,remembered=0,locations={},members={},enemyIDs={},enemyMembers={}}
	local origin=bot:GetLocation()
	-- 只把已经到场、能从本机一侧及时支援的人计入人数；固定名单不能代替实际到场。
	for _,entry in ipairs(roster) do
		local unit=entry.unit
		local reason=UnavailableReason(unit)
		if not reason and GetUnitToUnitDistance(bot,unit)>650 then reason='outside_support_range' end
		if not reason and Geometry.Distance(unit:GetLocation(),point)>1100 then reason='outside_contest_range' end
		if not reason and unit~=bot then
			local safe,why=Geometry.ValidateLocalTerrainSegment(origin,unit:GetLocation(),true)
			if not safe then reason=why end
		end
		if not reason then result.allies=result.allies+1 end
		result.members[#result.members+1]=tostring(entry.id)..':'..(reason or 'ready')
	end
	local function Add(id,location,source)
		if result.enemyIDs[id] or not IsHeroAlive(id) then return end
		result.enemyIDs[id]=true;result.enemies=result.enemies+1
		result.locations[#result.locations+1]=location
		result.enemyMembers[#result.enemyMembers+1]=tostring(id)..':'..source
		if source=='recent' then result.recent=result.recent+1 end
		if source=='ambush' then result.remembered=result.remembered+1 end
	end
	for id,location in pairs(sight.visible) do
		if Geometry.Distance(location,point)<=1100 or Geometry.Distance(location,origin)<=700 then Add(id,location,'visible') end
	end
	for id,location in pairs(sight.recentIDs) do
		if Geometry.Distance(location,point)<=1100 or Geometry.Distance(location,origin)<=700 then Add(id,location,'recent') end
	end
	local lower=GetRuneSpawnLocation(RUNE_POWERUP_2)
	result.lower=Wasteland.UseOpeningLowerRiverDefense() and Geometry.Distance(point,lower)<=1800
	if result.lower then
		-- 埋伏是人数账本而非禁战开关；可见、近期与警戒中的同一玩家只算一次。
		for id in pairs(sight.ambushIDs or {}) do
			local visible=sight.visible[id]
			if not visible or Geometry.Distance(visible,lower)<=1800 then
				Add(id,visible or sight.ambushLocations[id],'ambush')
			end
		end
	end
	table.sort(result.members)
	table.sort(result.enemyMembers)
	result.outnumbered=result.enemies>result.allies
	sight.contests=sight.contests or {};sight.contests[#sight.contests+1]=result
	return result
end
local function GroupStatus(bot,plan,sight,roster)
	if sight.group then return sight.group end
	local result={staged=0,nearby=0,available=0,members={},pickerAvailable=false}
	local seen={}
	for _,entry in ipairs(roster) do
		if plan.openingGroupIDs[entry.id] then
			local unit=entry.unit
			seen[entry.id]=true
			local gap=GetUnitToUnitDistance(bot,unit)
			local runeDistance=plan.openingRuneLocation and GetUnitToLocationDistance(unit,plan.openingRuneLocation) or -1
			local health=J.GetHP(unit)
			local reason=UnavailableReason(unit)
			if not reason then
				reason='staged'
				result.available=result.available+1
				if entry.id==plan.openingPicker then result.pickerAvailable=true end
				if gap>650 then reason='outside_group_range'
				elseif runeDistance>1200 then reason='outside_rune_range'
				else
					result.nearby=result.nearby+1
					-- 地形只用于首次集合准入，进符后不重复集合检查或退回等待。
					if plan.phase~='take' then
						local safe,why=Geometry.ValidateLocalTerrainSegment(bot:GetLocation(),unit:GetLocation(),true)
						if not safe then reason=why end
					end
				end
			end
			if reason=='staged' then result.staged=result.staged+1 end
			result.members[#result.members+1]=string.format('%s:%s:hp%.2f:gap%.0f:rune%.0f',entry.id,reason,health,gap,runeDistance)
		end
	end
	for id in pairs(plan.openingGroupIDs) do
		if not seen[id] then result.members[#result.members+1]=tostring(id)..':unavailable' end
	end
	table.sort(result.members)
	sight.group=result
	return result
end
local function Outcome(status,reason) return {status=status,reason=reason} end

local openingSpots={RUNE_BOUNTY_1,RUNE_BOUNTY_2,RUNE_POWERUP_1,RUNE_POWERUP_2}
local function DireAssignment(bot)
	local fort=GetAncient(TEAM_DIRE)
	if not fort or fort:IsNull() then return nil end
	local marker=fort:GetModifierByName('modifier_thd2_dire_opening_rune')
	local layout=bot.THD_DireOpeningLayout
	local packet=marker and marker>=0 and fort:GetModifierStackCount(marker) or 0
	local slot=packet>0 and packet%4 or (layout and layout.slot or 1)
	local roster=math.floor(packet/4)
	if layout and layout.slot==slot then return layout,roster end
	local home=fort:GetLocation()
	local homeKey=NearestRune(home,{RUNE_BOUNTY_1,RUNE_BOUNTY_2})
	local key=slot==2 and RUNE_POWERUP_1 or slot==3 and RUNE_POWERUP_2 or homeKey
	local point=key and GetRuneSpawnLocation(key)
	if not point then return nil end
	-- 全员同点，在己方一侧错开站位；人类玩家不占用指定拾取者名额。
	local offset=(bot:GetPlayerID()%5-2)*40
	local stage=Towards(point,home,70,offset)
	layout={slot=slot,key=key,point=point,stage=IsLocationPassable(stage) and stage or point,homeKey=homeKey,
		otherRiver=slot==2 and RUNE_POWERUP_2 or RUNE_POWERUP_1}
	bot.THD_DireOpeningLayout=layout
	return layout,roster
end

-- 从队友散团时的实际位置出发，比较“经符点回分路线塔”比直接回线多走的距离。
local function AssignDireCheck(bot,layout,mask)
	local ownID=bot:GetPlayerID()
	if math.floor(mask/2^ownID)%2~=1 then layout.checkKey=false;return end
	local home=layout.homeKey and GetRuneSpawnLocation(layout.homeKey)
	local river=GetRuneSpawnLocation(layout.otherRiver)
	if not home or not river then return end
	local runners={}
	local remaining=mask
	for index=1,#GetTeamPlayers(TEAM_DIRE) do
		local member=GetTeamMember(index)
		local id=member and not member:IsNull() and member:GetPlayerID()
		if id and id>=0 and math.floor(remaining/2^id)%2==1 then
			local marker=member:GetModifierByName('modifier_thd2_dire_opening_check_origin')
			local packed=marker and marker>=0 and member:GetModifierStackCount(marker) or 0
			-- 名单和坐标可能先后可读；等坐标到齐再派单，避免两个 Bot 按不同的名单作决定。
			if packed<=0 then return end
			packed=packed-1
			local origin=Vector(packed%32768-16384,math.floor(packed/32768)-16384,0)
			local lane=Lane(member)
			local anchor=Anchor(lane)
			local direct=Geometry.Distance(origin,anchor)
			runners[#runners+1]={id=id,lane=lane,origin=origin,
				home=Geometry.Distance(origin,home)+Geometry.Distance(home,anchor)-direct,
				river=Geometry.Distance(origin,river)+Geometry.Distance(river,anchor)-direct}
			remaining=remaining-2^id
		end
	end
	if remaining~=0 then return end
	-- 平局按 PlayerID，避免各 Bot 的队内枚举顺序影响结果。
	table.sort(runners,function(a,b) return a.id<b.id end)
	local homeRunner,riverRunner,best=nil,nil,math.huge
	for _,a in ipairs(runners) do
		for _,b in ipairs(runners) do
			local cost=a.home+b.river
			if a~=b and cost<best then homeRunner,riverRunner,best=a,b,cost end
		end
	end
	if #runners==1 then
		local only=runners[1]
		local homeEmpty=IsLocationVisible(home) and GetRuneStatus(layout.homeKey)==RUNE_STATUS_MISSING
		local riverEmpty=IsLocationVisible(river) and GetRuneStatus(layout.otherRiver)==RUNE_STATUS_MISSING
		if not homeEmpty and (riverEmpty or only.home<=only.river) then homeRunner=only
		elseif not riverEmpty then riverRunner=only end
	end
	layout.checkKey=false
	local runner,detour
	if homeRunner and homeRunner.id==ownID then
		layout.checkKey,runner,detour=layout.homeKey,homeRunner,homeRunner.home
	elseif riverRunner and riverRunner.id==ownID then
		layout.checkKey,runner,detour=layout.otherRiver,riverRunner,riverRunner.river
	end
	if runner then
		layout.checkLane=runner.lane
		print(string.format('[BOT][DireOpeningCheck] event=assigned time=%.2f pid=%d lane=%d rune=%d origin_x=%.0f origin_y=%.0f detour=%.0f revision=%s',
			DotaTime(),ownID,runner.lane,layout.checkKey,runner.origin.x,runner.origin.y,detour,O.VERSION))
	end
end

function O.IsDireCheckSite(bot,key)
	local now=DotaTime()
	if GetTeam()~=TEAM_DIRE or now<O.PICKUP_END or now>=O.CHECK_END then return false end
	local layout=DireAssignment(bot)
	return layout and layout.slot~=1 and (key==layout.homeKey or key==layout.otherRiver)
end

local function CloseDireCheck(bot,layout,reason)
	if not layout or layout.checkDone or not layout.checkKey then return end
	layout.checkDone=true
	print(string.format('[BOT][DireOpeningCheck] event=end time=%.2f pid=%d lane=%d rune=%d reason=%s',
		DotaTime(),bot:GetPlayerID(),layout.checkLane,layout.checkKey,reason))
end

function O.CheckPlan(bot,active)
	if active and active.pickupIssuedAt then return Copy(active) end
	local now=DotaTime()
	if now>=O.CHECK_END or not bot:IsAlive() then return active,Outcome('COMPLETE','opening_check_ended') end
	local layout,mask=DireAssignment(bot)
	if not layout or layout.slot==1 or mask==0 or layout.checkDone then return active,Outcome('INVALID','opening_check_closed') end
	if layout.checkKey==nil then AssignDireCheck(bot,layout,mask) end
	if not layout.checkKey then return active,Outcome('INVALID','opening_check_unassigned') end
	local key=layout.checkKey
	local point=GetRuneSpawnLocation(key)
	local distance=GetUnitToLocationDistance(bot,point)
	local visible,status=IsLocationVisible(point),GetRuneStatus(key)
	if visible and (status==RUNE_STATUS_MISSING or (distance<=80 and status~=RUNE_STATUS_AVAILABLE)) then
		CloseDireCheck(bot,layout,'opening_check_no_rune')
		return active,Outcome('COMPLETE','opening_check_no_rune')
	end
	if visible and status==RUNE_STATUS_AVAILABLE then
		local kind=GetRuneType(key)
		if kind~=RUNE_BOUNTY and kind~=RUNE_INVALID then
			CloseDireCheck(bot,layout,'opening_check_other_rune')
			return active,Outcome('COMPLETE','opening_check_other_rune')
		end
	end
	if J.GetHP(bot)<0.55 or J.IsRetreating(bot) or bot:WasRecentlyDamagedByAnyHero(2)
	or bot:WasRecentlyDamagedByTower(2) or #bot:GetNearbyHeroes(950,true,BOT_MODE_NONE)>0
	or (visible and #J.GetEnemiesNearLoc(point,850)>0)
	or now+(distance-150)/math.max(1,bot:GetCurrentMovementSpeed())>=O.CHECK_END then
		return active,Outcome('INVALID','opening_check_unsafe_or_late')
	end
	local plan=Copy(active)
	plan.kind,plan.openingGroup,plan.openingRole='opening','dire_check','picker'
	plan.key,plan.openingRuneLocation,plan.location=key,point,point
	plan.openingLane,plan.openingPicker=layout.checkLane,bot:GetPlayerID()
	plan.deadline,plan.arrivalRadius,plan.stallSeconds=O.CHECK_END,32,6
	plan.openingJourneyIndex=2
	plan.phase=visible and status==RUNE_STATUS_AVAILABLE and distance<=150 and 'take' or 'travel'
	plan.reason,plan.score='opening_check_'..plan.phase,0.82
	return plan
end

function O.DireCanTake(bot,key,point)
	local now=DotaTime()
	if now<0 or now>=O.PICKUP_END or GetUnitToLocationDistance(bot,point)>150
	or not IsLocationVisible(point) or GetRuneStatus(key)~=RUNE_STATUS_AVAILABLE then return false end
	-- 7.38 首轮四点均刷赏金；API尚未给出类型时仍须看见这个点确有可用符。
	local kind=GetRuneType(key)
	return (kind==RUNE_BOUNTY or kind==RUNE_INVALID) and not bot:IsRooted() and not J.CanNotUseAction(bot)
		and Geometry.ValidateLocalTerrainSegment(bot:GetLocation(),point,true)
end
local function DirePlan(bot,active)
	if active and active.pickupIssuedAt then return Copy(active) end
	local layout=DireAssignment(bot)
	if not layout then return nil,Outcome('INVALID','opening_no_assignment') end
	local plan=Copy(active)
	local now=DotaTime()
	plan.kind,plan.openingGroup,plan.openingRole='opening','dire_all','picker'
	plan.openingLane,plan.openingPicker=LANE_MID,bot:GetPlayerID()
	plan.key,plan.openingRuneLocation=layout.key,layout.point
	plan.deadline,plan.arrivalRadius,plan.stallSeconds=O.DEADLINE,32,6
	plan.openingStage,plan.openingJourneyIndex=layout.stage,2
	if now>=O.PICKUP_END then return plan,Outcome('COMPLETE','opening_to_lane') end
	if J.IsSeriouslyRetreating(bot) or bot:WasRecentlyDamagedByTower(2) then
		return plan,Outcome('INVALID','opening_emergency_retreat')
	end
	local enemy,towers
	for _,unit in ipairs(bot:GetNearbyHeroes(1000,true,BOT_MODE_NONE)) do
		if EnemyVisible(unit) and J.CanBeAttacked(unit) then
			towers=towers or TowerSafety.Observe(bot,'rune_opening')
			if towers.available and Geometry.ValidateMovementSegment(bot:GetLocation(),unit:GetLocation(),towers.towers,96) then
				enemy=unit;break
			end
		end
	end
	-- 战斗只借脚下这一次拾取；符还没刷、还需绕路或正在施法就继续接敌。
	local take=O.DireCanTake(bot,layout.key,layout.point)
	if enemy and not take and now>=0 then
		for _,key in ipairs(openingSpots) do
			local point=GetRuneSpawnLocation(key)
			if key~=layout.key and point and O.DireCanTake(bot,key,point) then
				plan.key,plan.openingRuneLocation,take=key,point,true;break
			end
		end
	end
	plan.openingEnemy=enemy or false
	if take then
		plan.phase,plan.location,plan.score='take',plan.openingRuneLocation,0.99
	elseif enemy then
		-- 原生Attack可直接接管；尚未接管时由当前模式打可见目标。
		plan.phase,plan.location,plan.score='fight',enemy:GetLocation(),0.82
	elseif now>=1.5 and IsLocationVisible(layout.point) and GetRuneStatus(layout.key)==RUNE_STATUS_MISSING then
		return plan,Outcome('COMPLETE','opening_rune_absent')
	else
		plan.location=now>=0 and layout.point or layout.stage
		plan.phase=GetUnitToLocationDistance(bot,plan.location)<=plan.arrivalRadius and 'wait' or 'travel'
		plan.score=0.88
	end
	plan.reason='opening_dire_'..plan.phase
	return plan
end

function O.InWindow()
	return DotaTime()<O.DEADLINE and (GetGameState()==GAME_STATE_PRE_GAME or GetGameState()==GAME_STATE_GAME_IN_PROGRESS)
end
function O.Valid(task)
	if not task or task.kind~='opening' or not task.location then return false,'opening_invalid_plan' end
	if not task.pickupIssuedAt and DotaTime()>=task.deadline then return false,'opening_deadline' end
	if task.key~='mid' and (not task.openingRuneLocation or not task.snapshot or task.snapshot.rune~=task.key) then
		return false,'opening_invalid_rune'
	end
	return true
end
function O.Evaluate(bot,active,fresh)
	if active and active.openingGroup=='dire_check' then return O.CheckPlan(bot,active) end
	local memo=bot.THD_OpeningRune or {}
	local plan=Copy(active or memo.seed)
	if memo.done then return plan,Outcome('COMPLETE','opening_finished') end
	if not O.InWindow() and not plan.pickupIssuedAt then return plan,Outcome('COMPLETE','opening_deadline') end
	if GetTeam()==TEAM_DIRE and bot:IsAlive() then return DirePlan(bot,active) end
	if not bot:IsAlive() or (bot:GetLevel()>1 and not plan.pickupIssuedAt) then return plan,Outcome('COMPLETE','opening_finished') end
	local roster=Roster()
	if not plan.kind then plan=NewPlan(bot,roster) end
	if not plan then return nil,Outcome('INVALID','opening_no_assignment') end
	local now=DotaTime()
	-- 拾取者只在首次规划时选择；false也保留，不能以临时失能触发换人或重开任务。
	if plan.openingPicker==nil then
		plan.openingPicker=plan.key~='mid' and PickCollector(plan,roster) or false
		plan.openingRole=plan.key=='mid' and 'mid_cover' or (plan.openingPicker==bot:GetPlayerID() and 'picker' or 'cover')
	end
	plan.phase=plan.phase or 'travel';plan.openingJourneyIndex=plan.openingJourneyIndex or 1
	local sight=Observe(bot,plan,fresh)
	local group=GroupStatus(bot,plan,sight,roster)
	plan.openingEnemies,plan.openingRecent=#sight.enemies,sight.recentCount
	plan.openingStaged,plan.openingNearby,plan.openingAvailable=group.staged,group.nearby,group.available
	plan.openingMembers=table.concat(group.members,';')
	plan.openingLowerCount,plan.openingAmbush=sight.lowerCount,sight.ambushIDs~=nil
	local contest=Contest(bot,plan.openingRuneLocation or bot:GetLocation(),sight,roster)
	plan.openingSupport,plan.openingThreats=contest.allies,contest.enemies
	plan.openingRemembered,plan.openingOutnumbered=contest.remembered,contest.outnumbered
	plan.openingSupportMembers=table.concat(contest.members,';')
	plan.openingThreatMembers=table.concat(contest.enemyMembers,';')
	-- 普通接触和受击交给原生战斗；明确人数劣势、低血量或原生撤退才结束抢符。
	if J.IsRetreating(bot) or J.IsSeriouslyRetreating(bot) then return plan,Outcome('INVALID','opening_native_retreat') end
	if bot:WasRecentlyDamagedByTower(2) then return plan,Outcome('INVALID','opening_tower_contact') end
	local nearContest=sight.nearest<=1100 or (plan.openingRuneLocation and GetUnitToLocationDistance(bot,plan.openingRuneLocation)<=1400)
	if contest.outnumbered and nearContest then
		return plan,Outcome('INVALID',contest.lower and sight.ambushIDs and 'opening_lower_river_outnumbered' or 'opening_outnumbered')
	end
	-- 已发单继续沿用统一确认链的原期限；集合或进场规则不能重开拾取动作。
	if plan.pickupIssuedAt then return plan end
	if J.GetHP(bot)<HEALTH_TO_ADVANCE then return plan,Outcome('INVALID','opening_low_health') end
	if plan.key=='mid' and now>=0 then return plan,Outcome('COMPLETE','opening_mid_to_lane') end
	if now>=O.PICKUP_END then return plan,Outcome('COMPLETE','opening_to_lane') end
	if plan.key~='mid' then
		local status=GetRuneStatus(plan.key)
		if now>=1.5 and status==RUNE_STATUS_MISSING and IsLocationVisible(plan.openingRuneLocation) then
			return plan,Outcome('COMPLETE','opening_rune_absent')
		end
		if not plan.openingPicker or not group.pickerAvailable then return plan,Outcome('INVALID','opening_picker_unavailable') end
		if plan.phase=='take' and (group.available<plan.openingRequired or group.nearby<plan.openingRequired) then
			return plan,Outcome('INVALID','opening_support_lost')
		end
		if plan.phase=='take' and plan.openingLowerDefense
		and (status~=RUNE_STATUS_AVAILABLE or not IsLocationVisible(plan.openingRuneLocation)) then
			return plan,Outcome('INVALID','opening_lower_river_unavailable')
		end
	end
	ApplyJourney(bot,plan)
	if plan.phase=='wait' and plan.key~='mid' then
		local status=GetRuneStatus(plan.key)
		local eta=GetUnitToLocationDistance(bot,plan.openingRuneLocation)/math.max(1,bot:GetCurrentMovementSpeed())
		local allowed=now>=-math.min(10,math.max(6,eta+2)) and not contest.outnumbered
		if plan.openingLowerDefense then
			-- Wasteland下河道门槛仍是刷新后、可见可用，并至少两人能够支援。
			allowed=allowed and now>=0 and status==RUNE_STATUS_AVAILABLE and IsLocationVisible(plan.openingRuneLocation)
		end
		if allowed and group.staged>=plan.openingRequired and group.nearby>=plan.openingRequired then
			plan.phase='take';plan.openingAdvanceAt=now
		end
	end
	if plan.phase=='take' then
		plan.location=plan.openingRole=='picker' and plan.openingRuneLocation or plan.openingCover
	elseif plan.phase=='wait' then plan.location=plan.openingStage end
	plan.reason='opening_'..plan.phase
	plan.score=RemapValClamped(J.GetHP(bot),0.2,0.8,0,BOT_MODE_DESIRE_MODERATE)
	return plan
end
function O.MidBoundary(bot)
	local now=DotaTime()
	local seed=bot.THD_OpeningRune and bot.THD_OpeningRune.seed
	-- Rune结束仅关闭取符任务；固定边界在Attack接管后仍持续到0秒，不重领任务。
	if now<-60 or now>=0 or not bot:IsAlive() or not Wasteland.UseOpeningMidChaseDefense()
		or not seed or seed.key~='mid' or not seed.openingMidRadius then return nil end
	return {center=seed.openingStage,home=seed.openingGoOut,radius=seed.openingMidRadius,
		untilAt=0,plan=seed.openingPlanID}
end
function O.CombatContext(bot,heldArea)
	local now=DotaTime()
	local state=GetGameState()
	if now<-60 or now>=O.COMBAT_END or (state~=GAME_STATE_PRE_GAME and state~=GAME_STATE_GAME_IN_PROGRESS) then return nil end
	local seed=bot.THD_OpeningRune and bot.THD_OpeningRune.seed
	if not seed or not bot:IsAlive() then return nil end
	if seed.openingGroup=='dire_all' or seed.openingGroup=='dire_check' then return nil end
	local target=bot:GetAttackTarget()
	if not EnemyVisible(target) then target=bot:GetTarget() end
	local targetPoint=EnemyVisible(target) and target:GetLocation() or nil
	local mid=O.MidBoundary(bot)
	if mid then
		local status=bot.THD_NativePursuitDepthStatus
		-- 原生已接收本计划边界才配套回撤，避免单独Lua拉回后立刻又被同一目标带走。
		if not status or status.status~=1 or status.protocol~='PDP2' or status.midPlan~=mid.plan or now-status.at>=0.75 then return nil end
		local origin=bot:GetLocation()
		if Geometry.Distance(origin,mid.center)<=mid.radius
			or Geometry.Distance(origin,mid.home)<Geometry.Distance(mid.center,mid.home) then return nil end
		local sight=Observe(bot,seed,false)
		local result=Copy(Contest(bot,origin,sight,Roster()))
		result.area,result.point,result.anchor=mid.center,targetPoint or origin,mid.center
		result.midReturn,result.midRadius,result.midPlan=true,mid.radius,mid.plan
		return result
	end
	local area=heldArea
	local nearest=math.huge
	if not area then
		-- 交接警戒不改变首轮分配；中路等其他组也不能零散追进河道的人数劣势。
		local points={GetRuneSpawnLocation(RUNE_POWERUP_1),GetRuneSpawnLocation(RUNE_POWERUP_2)}
		if seed.openingRuneLocation then points[#points+1]=seed.openingRuneLocation end
		for _,point in ipairs(points) do
			local distance=Geometry.Distance(targetPoint or bot:GetLocation(),point)
			if distance<=1500 and distance<nearest then area,nearest=point,distance end
		end
	end
	if not area or GetUnitToLocationDistance(bot,area)>(heldArea and 2400 or 1800) then return nil end
	local point=targetPoint and Geometry.Distance(targetPoint,area)<=1500 and targetPoint or area
	local sight=Observe(bot,seed,false)
	local result=Copy(Contest(bot,point,sight,Roster()))
	result.area,result.point,result.ambush=area,point,sight.ambushIDs~=nil
	result.anchor=Anchor(seed.openingLane)
	return result
end
function O.Commit(bot,task)
	local memo=bot.THD_OpeningRune or {}
	if task.openingGroup=='dire_all' or task.openingGroup=='dire_check' then
		-- 夜魇只冻结已经提交的目标编号。敌情、战斗阶段和实际拾取点每次执行重新核实。
		if not memo.seed or memo.seed.key~=task.key or memo.seed.openingGroup~=task.openingGroup then
			memo.planSequence=(memo.planSequence or 0)+1
			memo.seed={openingGroup=task.openingGroup,key=task.key,openingLane=task.openingLane,openingPlanID=memo.planSequence}
			if task.openingGroup=='dire_check' then
				print(string.format('[BOT][DireOpeningCheck] event=start time=%.2f pid=%d lane=%d rune=%d',DotaTime(),bot:GetPlayerID(),task.openingLane,task.key))
			end
		end
	elseif not memo.seed then
		memo.planSequence=(memo.planSequence or 0)+1
		memo.seed={}
		for _,key in ipairs({'kind','key','deadline','arrivalRadius','stallSeconds','openingLane','openingGroup',
			'openingRuneLocation','openingStage','openingCover','openingPicker','openingRole','openingGoOut',
			'openingGroupIDs','openingGroupCount','openingRequired','openingLowerDefense','openingMidRadius'}) do memo.seed[key]=task[key] end
		memo.seed.openingPlanID=memo.planSequence
	end
	-- seed只存不可变分配；行程游标、阶段、进符标记始终留在同一活动任务上。
	for key,value in pairs(memo.seed) do task[key]=value end
	bot.THD_OpeningRune=memo
	if (task.openingCommittedPhase=='fight' and task.phase~='fight')
	or not task.openingLeg or Geometry.Distance(task.openingLeg,task.location)>100 then
		task.openingLeg=task.location;task.bestDistance=nil;task.progressAt=DotaTime()
		task.openingRoute=nil;task.openingWait='await_first_move'
	end
end
function O.Finish(bot,task,outcome)
	if not task or task.kind~='opening' then return end
	if task.openingGroup=='dire_check' then
		CloseDireCheck(bot,bot.THD_DireOpeningLayout,outcome.reason)
		return
	end
	-- 夜魇遇敌让原生战斗接手后，刷新瞬间仍可在同一开局窗口拾取脚下赏金。
	if task.openingGroup=='dire_all' and outcome.reason=='mode_end_unavailable' and not task.pickupIssuedAt then return end
	local memo=bot.THD_OpeningRune or {}
	-- 成功、危险、失效或模式切出都关闭首轮；没有受压恢复和第二次接管。
	memo.done=true;memo.reason=outcome.reason
	bot.THD_OpeningRune=memo
end

function O.ConfirmLatePickup(bot,task)
	local memo=bot.THD_OpeningRune
	local seed=memo and memo.seed
	if not task or task.kind~='opening' or not seed or not task.openingPlanID
		or task.openingPlanID~=seed.openingPlanID or task.key~=seed.key or task.openingLane~=seed.openingLane then return false end
	-- 迟到收据只补齐所属首轮计划的终态，不释放当前任务、清动作或覆盖后来普通符的会话。
	O.Finish(bot,task,{status='COMPLETE',reason='rune_self_activation_confirmed_late'})
	memo.completedSession=task.runeSession
	return true
end

return O
