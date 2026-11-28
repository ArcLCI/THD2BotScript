local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local ControlTraceAll = require(GetScriptDirectory()..'/THDFuncLib/control_trace')
local Scheduler = require(GetScriptDirectory()..'/thd2_scheduler')
local J = require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local CombatPower = require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Illusion = require(GetScriptDirectory()..'/THDFuncLib/illusion')
local HeroAoE = require(GetScriptDirectory()..'/THDFuncLib/hero_aoe')
local MotionPrediction = require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local ItemCounterplay = require(GetScriptDirectory()..'/THDFuncLib/item_counterplay')
local CounterplayTrace = require(GetScriptDirectory()..'/THDFuncLib/item_counterplay_trace')

local NativeRetreatTPEntry
local SharedTeleport
local function PumpTeleport(bot)
	SharedTeleport=SharedTeleport or require(GetScriptDirectory()..'/THDFuncLib/teleport')
	return SharedTeleport.Pump(bot)
end
-- 独立的原生 TP 准入回调；不注册 ItemUsageThink，不覆盖英雄原有技能/物品入口。
function THD_NativeRetreatTP(request)
	NativeRetreatTPEntry = NativeRetreatTPEntry or require(GetScriptDirectory()..'/THDFuncLib/modes/retreat/native_retreat_tp_entry')
	return NativeRetreatTPEntry.Think(GetBot(), request)
end

-- 专用逐帧英雄通过已加载的共享入口上报节奏，避免各英雄重复持有 Scheduler 依赖。
function ObserveAbilityUsageTask(bot, taskName, configuredInterval)
	return Scheduler.ObserveTaskRun(bot, taskName, configuredInterval)
end

ModifierNamesTeleporting = {
	"modifier_teleporting",
	"modifier_teleporting_root_logic",

}

ModifierNamesMagicBlock = {
	"modifier_item_sphere_target",
}


ModifierNamesHexed = {
	"modifier_item_yukkuri_stick_debuff",

}

ModifierNamesStun = {
	"modifier_item_pocket_watch_pause",
	"modifier_item_yuetufensuijvren_pause",
	"modifier_stunsystem_pause",

}

ModifierNamesHighDebuff = {
	"modifier_item_yukkuri_stick_debuff",
	"modifier_item_pocket_watch_pause",
	"modifier_item_yuetufensuijvren_pause",
	"modifier_stunsystem_pause",
}

----------------------------------------------------------------------------------------------------

local RandomTimes = 10

--[[
	IsValidCastTarget(npcTarget, requireHero, rejectIllusion, options)

	用于统一 CanCast*OnTarget() 里的目标合法性判断，默认等价于：
	npcTarget ~= nil
		and npcTarget:CanBeSeen()
		and not npcTarget:IsMagicImmune()
		and not npcTarget:IsInvulnerable()

	参数说明：
	requireHero:
		true  = 目标必须满足 npcTarget:IsHero()
		false = 不要求目标是英雄

	rejectIllusion:
		true  = 排除 IsPossibleIllusion(npcTarget)
		false = 不额外排除幻象

	options 可不传；只有旧判断需要特殊语义时才传 table：
	{ allowMagicImmune = true }
		保留旧代码“没有检查 IsMagicImmune()”的效果。

	{ allowMagicImmune = GetBot():HasScepter() }
		保留旧代码“有神杖时允许魔免目标”的效果。

	{ requireVisible = false }
		保留旧代码“没有检查 CanBeSeen()”的效果。

	常见用法：
	IsValidCastTarget(npcTarget, false, false)
		等价于可见、非魔免、非无敌，不要求英雄，不排除幻象。

	IsValidCastTarget(npcTarget, true, false)
		在上面基础上要求 npcTarget:IsHero()。

	IsValidCastTarget(npcTarget, true, true)
		在上面基础上要求英雄，并排除疑似幻象。
]]
function IsValidCastTarget(npcTarget, requireHero, rejectIllusion, options)
	if npcTarget == nil then return false end
	local requireVisible = true
	local allowMagicImmune = false
	if type(options) == "table" then
		if options.requireVisible ~= nil then requireVisible = options.requireVisible end
		allowMagicImmune = options.allowMagicImmune == true
	end
	local ok, result = pcall(function()
		if (requireVisible and npcTarget.CanBeSeen == nil)
		or npcTarget.IsMagicImmune == nil
		or npcTarget.IsInvulnerable == nil then
			return false
		end
		if requireHero and npcTarget.IsHero == nil then return false end
		if requireVisible and not npcTarget:CanBeSeen() then return false end
		if requireHero and not npcTarget:IsHero() then return false end
		if not allowMagicImmune and npcTarget:IsMagicImmune() then return false end
		if npcTarget:IsInvulnerable() then return false end
		if rejectIllusion and IsPossibleIllusion(npcTarget) then return false end
		return true
	end)
	return ok and result == true
end

function SafeCanBeSeen(unit)
	if unit == nil or unit.CanBeSeen == nil then return false end
	-- 保留受保护查询，直接传入方法和自身，避免每次视野检查创建临时闭包。
	local ok, result = pcall(unit.CanBeSeen, unit)
	return ok and result == true
end

local function GetFallenSkySafeCastLocation(npcBot, vPreferredLocation, tEnemies, nCastRange)
	-- 空中碰撞交给原生修复；直接采用目标或AOE落点，后续仍检查通行与战斗风险。
	if vPreferredLocation ~= nil
	and GetUnitToLocationDistance(npcBot, vPreferredLocation) <= nCastRange then
		return vPreferredLocation
	end
	return nil
end

local function RandomChoose( tTargets, vBaseLocation, nMaxDistanceFromBase, nRadius, nMaxHealth )

	local RadiusSqr = nRadius * nRadius
	rd_best_result = {}

	rd_best_result.count = 0
	rd_best_result.targetloc = vBaseLocation

	local tTagers_InRange1 = {} --in nMaxDistanceFromBase - nRadius
	local tTagers_InRange2 = {} --in nMaxDistanceFromBase
	local tTagers_InRange3 = {} --in nMaxDistanceFromBase + nRadius

	local dis_sqr_1 = (nMaxDistanceFromBase - nRadius) * (nMaxDistanceFromBase - nRadius)
	if nMaxDistanceFromBase < nRadius then dis_sqr_1 = 0 end
	local dis_sqr_2 = nMaxDistanceFromBase * nMaxDistanceFromBase
	local dis_sqr_3 = (nMaxDistanceFromBase + nRadius) * (nMaxDistanceFromBase + nRadius)

	local vReservePoints = {}

	for _,unit in pairs( tTargets )
	do
		if SafeCanBeSeen(unit) and (nMaxHealth < 1 or unit:GetHealth() < nMaxHealth) then
			if GetUnitToLocationDistanceSqr( unit, vBaseLocation ) < dis_sqr_1 then
				table.insert(tTagers_InRange1, unit)
				table.insert(tTagers_InRange2, unit)
				table.insert(tTagers_InRange3, unit)
				rd_best_result.count = 1
				rd_best_result.targetloc = unit:GetLocation()
			elseif GetUnitToLocationDistanceSqr( unit, vBaseLocation ) < dis_sqr_2 then
				table.insert(tTagers_InRange2, unit)
				table.insert(tTagers_InRange3, unit)
				rd_best_result.count = 1
				rd_best_result.targetloc = unit:GetLocation()
				--special
				if #vReservePoints < 20 then
					table.insert(vReservePoints, unit:GetLocation())
				end
			elseif GetUnitToLocationDistanceSqr( unit, vBaseLocation ) < dis_sqr_3 then
				table.insert(tTagers_InRange3, unit)
			end
		end
	end

	if rd_best_result.count == 0 then
		if #tTagers_InRange3 > 0 then
			local unit = tTagers_InRange3[1]
			local distanceToBase = GetUnitToLocationDistance( unit, vBaseLocation )
			if distanceToBase <= 0 then return rd_best_result end
			rd_best_result.count = 1
			rd_best_result.targetloc = vBaseLocation + (unit:GetLocation() - vBaseLocation) * (nMaxDistanceFromBase / distanceToBase)
		else
			return rd_best_result
		end
	end

	--limited random
	if #tTagers_InRange1 > 0 then

		for i=1,RandomTimes do
			local vPoint = tTagers_InRange1[RandomInt( 1, #tTagers_InRange1 )]:GetLocation()
			vPoint = vPoint + RandomVector( nRadius ) * math.random(0, 1)

			table.insert(vReservePoints, vPoint)


		end
	end

	-- completely random
	for i=1,RandomTimes do

		local vPoint = RandomVector( nMaxDistanceFromBase ) * math.random(0, 1)
		vPoint = vBaseLocation + vPoint

		table.insert(vReservePoints, vPoint)

	end

	-- (20+10*2) * N times
	for _,vPoint in pairs( vReservePoints ) do

		local count=0

		for _,unit in pairs( tTagers_InRange3 )
		do
			if GetUnitToLocationDistanceSqr( unit, vPoint ) < RadiusSqr then
				count = count + 1
			end
		end

		if count > rd_best_result.count then
			rd_best_result.count = count
			rd_best_result.targetloc = vPoint
		end

	end

	return rd_best_result

end

-- 只在大范围选点刷新时收集该圈内的候选；回调间复核一个落点的命中数。
local function HitsAoE(unit, point, radius, delay, maxHealth, enemies)
	if unit:IsNull() or not SafeCanBeSeen(unit) or not unit:IsAlive()
	or (unit:GetTeam() ~= GetTeam()) ~= enemies or (maxHealth > 0 and unit:GetHealth() > maxHealth) then return false end
	if delay <= 0 then return GetUnitToLocationDistanceSqr(unit, point) <= radius * radius end
	local predicted = unit:GetExtrapolatedLocation(delay)
	local x, y = predicted.x - point.x, predicted.y - point.y
	return x*x + y*y <= radius*radius
end

local function AoEWitnesses(enemies, heroes, point, radius, delay, maxHealth)
	local candidates, seen = {}, {}
	local function Include(listType)
		for _, unit in ipairs(UnitScan.Units(listType)) do
			if not seen[unit] and HitsAoE(unit, point, radius, delay, maxHealth, enemies) then
				seen[unit] = true
				candidates[#candidates+1] = unit
			end
		end
	end
	if heroes then
		Include(enemies and UNIT_LIST_ENEMY_HEROES or UNIT_LIST_ALLIED_HEROES)
	else
		Include(enemies and UNIT_LIST_ENEMY_CREEPS or UNIT_LIST_ALLIED_CREEPS)
		if enemies then Include(UNIT_LIST_NEUTRAL_CREEPS) end
	end
	return candidates
end

local LastFindAoE = setmetatable({}, {__mode = 'k'})

--max for 200ms
local CacheAliveLimitNormal = 0.1
local CacheAliveLimitLooser = 0.2
--1000ms for full screen ability
local CacheAliveLimitWild = 1.0

local time_sum=0
local last_print_time=-6000

function CachedFindAoELocation( bot, nTag, bEnemies, bHeroes, vBaseLocation, nMaxDistanceFromBase, nRadius, fTimeInFuture, nMaxHealth, scanOwner)
    --[[
	local st=RealTime()
	if st - last_print_time >= 5.0 then
		print("-----CachedFindAoELocation-----")
		print(time_sum)
		print(st - last_print_time)
		print("-----CachedFindAoELocation-----")
		last_print_time = st
		time_sum = 0
	end
	]]--
	local CacheAliveLimit = CacheAliveLimitNormal
	if #GetTeamPlayers(TEAM_RADIANT) + #GetTeamPlayers(TEAM_DIRE) >=20 then
		CacheAliveLimit = CacheAliveLimitLooser
	end

	if not bHeroes then CacheAliveLimit = CacheAliveLimitWild end
	if nMaxDistanceFromBase >= 3000 then CacheAliveLimit = CacheAliveLimitWild end
	--if nMaxDistanceFromBase > 1500 and nMaxDistanceFromBase < 3000 then nMaxDistanceFromBase = 1500 end
	--if nRadius > 500 then nRadius = 500 end

	if bot == nil or vBaseLocation == nil then return {count = 0, targetloc = vBaseLocation} end
	local owner = scanOwner or bot
	local cache = LastFindAoE[owner]
	if not cache then cache = {}; LastFindAoE[owner] = cache end
	local now, saved = GameTime(), cache[nTag]
	local broad = nMaxDistanceFromBase + nRadius > 1600
	if broad and saved and now >= saved.at and now - saved.at <= CacheAliveLimit then
		local point, count = saved.point, 0
		if saved.heroes ~= bHeroes or saved.enemies ~= bEnemies then return {count=0, targetloc=vBaseLocation} end
		local delta = point - vBaseLocation
		local distance = math.sqrt(delta.x*delta.x + delta.y*delta.y)
		if distance > nMaxDistanceFromBase and distance > 0 then
			point = vBaseLocation + delta * (nMaxDistanceFromBase / distance)
		end
		for _, unit in ipairs(saved.candidates or {}) do
			if HitsAoE(unit, point, nRadius, fTimeInFuture, nMaxHealth, bEnemies) then count = count + 1 end
		end
		return {count=math.min(count, saved.count), targetloc=point}
	end
	-- 局部查询仍按完整输入命中缓存；大范围查询到期才再次选点。
	local query
	if not broad then
		query = table.concat({tostring(GetTeam()), tostring(bEnemies), tostring(bHeroes),
			tostring(vBaseLocation.x), tostring(vBaseLocation.y), tostring(vBaseLocation.z),
			tostring(nMaxDistanceFromBase), tostring(nRadius), tostring(fTimeInFuture), tostring(nMaxHealth)}, ':')
	end
	if not saved or saved.query ~= query or now < saved.at or now - saved.at > CacheAliveLimit then
		local result
		if fTimeInFuture > 0 or not bHeroes or RandomInt(1, 100) < 7 then
			result = bot:FindAoELocation(bEnemies, bHeroes, vBaseLocation, nMaxDistanceFromBase, nRadius, fTimeInFuture, nMaxHealth)
		else
			result = RandomChoose(UnitScan.Units(bEnemies and UNIT_LIST_ENEMY_HEROES or UNIT_LIST_ALLIED_HEROES),
				vBaseLocation, nMaxDistanceFromBase, nRadius, nMaxHealth)
		end
		saved = {query = query, at = now, count = result and result.count or 0,
			point = result and result.targetloc or vBaseLocation}
		if broad then
			saved.heroes, saved.enemies = bHeroes, bEnemies
			if saved.count > 0 then
				saved.candidates = AoEWitnesses(bEnemies, bHeroes, saved.point, nRadius, fTimeInFuture, nMaxHealth)
			end
		end
		cache[nTag] = saved
	end
	return {count = saved.count, targetloc = saved.point}

end

local LastGetNearbyHeroesDotaTime = {}
local LastGetNearbyHeroesResult = {}

local time_sum2=0
local last_print_time2=-6000

local function FilterVisibleNearbyHeroes(units, enemies, team, center, radiusSqr)
	local visible = nil
	for index, unit in ipairs(units) do
		-- 缓存只保存候选句柄；视野和生命周期必须在本次返回时重新确认。
		if not SafeCanBeSeen(unit) or not unit:IsAlive() or (team ~= nil and ((unit:GetTeam() ~= team) ~= (enemies == true)))
		or GetUnitToUnitDistanceSqr(center, unit) > radiusSqr then
			if visible == nil then
				visible = {}
				for previous = 1, index - 1 do
					visible[#visible + 1] = units[previous]
				end
			end
		elseif visible ~= nil then
			visible[#visible + 1] = unit
		end
	end
	-- 只有需要过滤时才构造新列表，不原地修改已交给其他调用者的缓存。
	return visible or units
end

function CachedGetNearbyHeroes( bot, nRadius, bEnemies, nMode )

	--[[
	local st=RealTime()
	if st - last_print_time2 >= 5.0 then
		print("----CachedGetNearbyHeroes----")
		print(time_sum2)
		print(st - last_print_time2)
		print("----CachedGetNearbyHeroes----")
		last_print_time2 = st
		time_sum2 = 0
	end
	]]--
	--special: reduce to avoid error
	local CacheAliveLimit = 0.12

	--if nRadius > 1600 then CacheAliveLimit = CacheAliveLimitWild end
	--if nRadius > 1600 and nRadius < 3000 then nRadius = 1600 end
	--nRadius = nRadius - (nRadius%200)

	local RadiusSqr = nRadius*nRadius

	local botPlayerId = -1
	if bot == nil or bot.GetPlayerID == nil then
		return {}
	end
	local okPlayerId, playerId = pcall(function() return bot:GetPlayerID() end)
	if not okPlayerId or playerId == nil then
		return {}
	end
	botPlayerId = playerId

	-- 玩家ID不能区分本体与幻象，浮点半径也不能与阵营标志做算术拼接。
	local team = GetTeam()
	local tag = tostring(team)..':'..tostring(bot)..':'..tostring(nRadius)..':'..tostring(bEnemies == true)..':'..tostring(nMode)

	if LastGetNearbyHeroesDotaTime[tag] == nil then
		LastGetNearbyHeroesDotaTime[tag] = -6000
		LastGetNearbyHeroesResult[tag] = {}
	end

	-- Update 
	if GameTime()-LastGetNearbyHeroesDotaTime[tag] > CacheAliveLimit then
		LastGetNearbyHeroesDotaTime[tag] = GameTime()
		local tmp = {}
		LastGetNearbyHeroesResult[tag] = {}
		if nRadius > 1600 then
			if bEnemies then
				tmp = UnitScan.Units(UNIT_LIST_ENEMY_HEROES)
			else
				tmp = UnitScan.Units(UNIT_LIST_ALLIED_HEROES)
			end
			for _,unit in pairs( tmp )
			do
				-- 全局单位列表不保证每个敌人当前可见，先过滤再读取距离。
				if SafeCanBeSeen(unit)
				and GetUnitToUnitDistanceSqr( bot, unit ) < RadiusSqr then
					table.insert(LastGetNearbyHeroesResult[tag], unit)
				end
			end
		else
			tmp = bot:GetNearbyHeroes(nRadius, bEnemies, nMode)
			if tmp == nil then tmp = {} end
			for _,v in pairs( tmp )
			do
				LastGetNearbyHeroesResult[tag][_] = v
			end
		end
	end

	--time_sum2 = time_sum2 + RealTime() - st

	-- 敌方实体作搜索中心的旧调用保留原生阵营语义，只过滤视野。
	return FilterVisibleNearbyHeroes(LastGetNearbyHeroesResult[tag], bEnemies, bot:GetTeam() == team and team or nil, bot, RadiusSqr)

end

local SharedLotus,SharedActions
local function SharedResourceItems(bot)
	MotionPrediction.Pump(bot) -- 保护窗口内只观察已登记目标，不提交动作。
	pcall(CounterplayTrace.Pump,bot,'shared_resources')
	-- 新通用对策物品的短发单窗口与英雄/中立入口共用，防止同帧覆盖。
	if bot and DotaTime()<(bot.THD_CounterplayItemUntil or -90) then return true end
	SharedActions=SharedActions or require(GetScriptDirectory()..'/THDFuncLib/action_intent')
	if SharedActions.KokoroProtected(bot) then return true end
	if SharedActions.YasakaProtected(bot) then return true end
	if SharedActions.LarvaProtected(bot) then return true end
	if SharedActions.MedicineProtected(bot) then return true end
	if SharedActions.EllenProtected(bot) then return true end
	-- 幽幽子准备、跳跃确认与R之间禁止共享物品插单。
	if SharedActions.HinaProtected(bot) then return true end
	if SharedActions.KaguyaProtected(bot) then return true end
	if SharedActions.YuyukoProtected(bot) then return true end
	-- 大妖精的已发单窗口同样覆盖独立资源/中立入口，不锁住隐身输出期。
	if SharedActions.DaiyouseiProtected(bot) then return true end
	-- 爆发确认由专属流程推进，共享物品在整段准备期不能插单。
	if SharedActions.TeiBurstProtected(bot) or SharedActions.TeiEngagementProtected(bot) then return true end
	if SharedActions.RunePickupProtected(bot) then return true end
	SharedLotus=SharedLotus or require(GetScriptDirectory()..'/THDFuncLib/modes/shared/map_resource_items')
	local consumed=SharedLotus.SharedThink(bot)
	if consumed then bot.THD_CounterplayTailBlockAt=DotaTime() end
	return consumed
end
function ConsiderSharedResourceItems(bot)
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderSharedResourceItems", "thd2_item_usage.lua:ConsiderSharedResourceItems:482") end; return SharedResourceItems(bot or GetBot())
end
-- Can this bot do anything now?
function IsBotAwake( bot, deferResourceItems )

	if bot == nil then bot = GetBot() end
	if bot == nil then return false end
	-- 本次 TP 的观察和取消先于通用保护。
	if PumpTeleport(bot) then return false end
	MotionPrediction.Pump(bot)
	pcall(CounterplayTrace.Pump,bot,'hero_awake')
	local mokou = bot.THD_MokouAction
	if bot:GetUnitName() == 'npc_dota_hero_chaos_knight' and
		((mokou ~= nil and DotaTime() <= mokou.expires) or bot:HasModifier('modifier_phenx_egg_caster')
		or bot:HasModifier('modifier_thdots_Mokou01_think_interval')) then return false end
	-- 防越塔移动租约由 EVASIVE 模式独占，旧英雄技能入口不得覆盖路径动作。
	if J.IsTowerEscapeActive(bot) then return false end
	Scheduler.ObserveTaskRun(bot, 'ability_usage_shared', 0)
	if not bot:IsAlive() or bot:IsIllusion() or bot:IsHexed() or bot:IsStunned() then return false end
	-- 允许英雄后置普通资源决策，已经发单的恢复品仍先收集确认。
	if bot==GetBot() and (not deferResourceItems or bot.THD_LotusCast ~= nil)
		and SharedResourceItems(bot) then return false end
	return true

end

function IsValid( nTarget )
	return nTarget ~= nil
			and not nTarget:IsNull()
			and nTarget:CanBeSeen()
			and nTarget:IsAlive()
			and not nTarget:IsBuilding()
end

function GetCenterOfUnits( nUnits )

	if #nUnits == 0
	then
		return Vector( 0.0, 0.0 )
	end

	local sum = Vector( 0.0, 0.0 )
	local num = 0

	for _, unit in pairs( nUnits )
	do
		if IsValid(unit)
		then
			sum = sum + unit:GetLocation()
			num = num + 1
		end
	end

	if num == 0 then return Vector( 0.0, 0.0 ) end

	return sum / num

end

function GetHP( unit )
	local nCurHealth, nMaxHealth = J.Utils.GetVisibleHealth(unit)
	if nCurHealth == nil then return 1 end
	if nCurHealth <= 0 then return 0 end
	return nCurHealth / nMaxHealth
end

function GetEnemyPlayersID() return GetTeamPlayers(GetOpposingTeam()) end

function HasSpecificEnemyHero( nHeroName )
	local tEnemyPlayers = GetEnemyPlayersID()
	for _, i in pairs(tEnemyPlayers) do
		if GetSelectedHeroName(i) == nHeroName then
			return true
		end
	end
	return false
end

function HasSpecificEnemyHeroList( tHeroNameList )
	if tHeroNameList == nil then return false end
	local tEnemyPlayers = GetEnemyPlayersID()
	for _, i in pairs(tEnemyPlayers) do
		local nSelectedHeroName = GetSelectedHeroName(i)
		for _, nHeroName in pairs(tHeroNameList) do
			if nSelectedHeroName == nHeroName then
				return true
			end
		end
	end
	return false
end

function IsKeyWordUnit( keyWord, uUnit )

	if string.find( uUnit:GetUnitName(), keyWord ) ~= nil
	then
		return true
	end

	return false
end
----------------------------------------------------------------------------------------------------

local function IsRocket(item_name)
	return item_name == "item_rocket" or
			item_name == "item_rocket_2" or
			item_name == "item_rocket_3" or
			item_name == "item_rocket_4" or
			item_name == "item_rocket_5"

end

function IsItemAvailable(item_name)
    local npcBot = GetBot()
    for i = 0, 5 do
        local item = npcBot:GetItemInSlot(i)
        if (item ~= nil) then
            if (item:GetName() == item_name) then
				return item
            end
        end
    end
    return nil
end

function SwapItemInBackpack(item_name)
	local npcBot = GetBot()
    for i = 6, 8 do
        local item = npcBot:GetItemInSlot(i)
        if (item ~= nil) then
            if (item:GetName() == item_name) then
				npcBot:ActionImmediate_SwapItems(i,5)
				return
            end
        end
    end
end

--战斗力估算(不包含主动技能)
function GetCapability( npcHero )
	return CombatPower.EstimateLegacyCapability(npcHero)
end

function GetPhysicalDamageRemain( fArmor )
	return CombatPower.PhysicalDamageMultiplier(fArmor) or 1
end

function SafeHasModifier(Target, ModifierName)
	if Target == nil or Target.HasModifier == nil then return false end
	local ok, result = pcall(function() return Target:HasModifier(ModifierName) end)
	return ok and result == true
end

function IsYugi04NoDisplacementActive(Target)
	-- 勇仪4期间禁止 bot 主动使用位移/突进，优先使用游戏侧给 bot 决策用的标记。
	return SafeHasModifier(Target, "modifier_thdots_yugi04_bot_no_displacement")
		or SafeHasModifier(Target, "modifier_thdots_yugi04_think_interval")
end

function GetModifierTimeLeft( Target, ModifierName )
	if not SafeHasModifier(Target, ModifierName) then
		return 0.0
	end

	local ok, duration = pcall(function()
		local mf_index = Target:GetModifierByName( ModifierName )
		return Target:GetModifierRemainingDuration( mf_index )
	end)
	if ok and duration ~= nil then return duration end
	return 0.0
end

function GetModifiersTimeLeft( Target, ModifierNames )
	local longest = 0.0
	for _,ModifierName in pairs( ModifierNames )
	do
		if SafeHasModifier(Target, ModifierName) then
			local ok, duration = pcall(function()
				local mf_index = Target:GetModifierByName( ModifierName )
				return Target:GetModifierRemainingDuration( mf_index )
			end)
			-- 保留原列表含义，同类多个状态只取最长剩余时间。
			if ok and type(duration) == 'number' then longest = math.max(longest, duration) end
		end
	end
	return longest
end

local function ShouldChainItemControl(target, ability, dimension, margin)
	-- 只给普通控制分支建议；撤退入口和实际施法入口仍由原调用方持有。
	local advice = Control.Evaluate(target, {
		ability = ability, dimension = dimension, impactDelay = ability:GetCastPoint(), margin = margin,
	})
	return advice.decision == 'ALLOW'
end

function IsTeleporting( Target )

	if ( SafeHasModifier(Target, ModifierNamesTeleporting[1]) or
			SafeHasModifier(Target, ModifierNamesTeleporting[2])
		)
	then
		return true
	end

	return false

end

function IsMagicBlocking( Target )

	if ( SafeHasModifier(Target, ModifierNamesMagicBlock[1]) )
	then
		return true
	end

	return false

end

function IsUnderAttack( Target , HeroOnly )
	if Target == nil then return false end
	--添加参数默认值以兼容旧代码
	if nil == HeroOnly then
		HeroOnly = false
	end

	local tableIncomingProjectiles = {}
	local okProjectiles, incomingProjectiles = pcall(function()
		if Target.GetIncomingTrackingProjectiles == nil then return {} end
		return Target:GetIncomingTrackingProjectiles()
	end)
	if okProjectiles and incomingProjectiles ~= nil then
		tableIncomingProjectiles = incomingProjectiles
	end

	for _,p in pairs( tableIncomingProjectiles )
	do
		if ( p.is_attack
			and GetUnitToLocationDistanceSqr(Target,p.location) < 200.0*200.0
			and (
					HeroOnly == nil
					or HeroOnly == false
					or ( p.caster ~=nil and p.caster:IsHero() )
				)
			)
		then
			return true
		end

	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( Target, 300 , true, BOT_MODE_NONE )
	if( tableNearbyEnemyHeroes == nil) then tableNearbyEnemyHeroes = { } end
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		local okAttackTarget, attackTarget = pcall(function()
			if npcEnemy == nil or npcEnemy.GetAttackTarget == nil then return nil end
			return npcEnemy:GetAttackTarget()
		end)
		if okAttackTarget and attackTarget == Target then
			return true
		end

	end

	return false

end

function IsRetreating( npcBot, abilityName, options )
	return J.IsRetreating(npcBot, abilityName, options)
end

function IsSeriouslyRetreating( npcBot, abilityName )
	return J.IsSeriouslyRetreating(npcBot, abilityName)
end

local function GetRetreatControlTarget(npcBot, enemies, minimumControlTime, castRange)
	if not J.IsSeriouslyRetreating(npcBot) then return nil end
	minimumControlTime = minimumControlTime or 0.2
	castRange = castRange or 1600
	local target = J.Retreat.GetControlTarget(npcBot, castRange, {
		minimumControlTime = minimumControlTime,
		blockedModifiers = { 'modifier_item_morenjingjuan_antiblink' },
	})
	if target == nil or not CanCastStunOnTarget(target) then return nil end
	for _, enemy in pairs(enemies or {}) do
		if enemy == target then return target end
	end
	return nil
end

----------------------------------------------------------------------------------------------------

function CanCastStunOnTarget( npcTarget )
	return IsValidCastTarget(npcTarget, false, true)
end

function IsPossibleIllusion(npcTarget)
	return Illusion.IsSuspected(npcTarget)
end

function IsEnemyHeroCandidate(npcTarget, bot)
	return Illusion.IsEnemyHeroCandidate(bot or GetBot(), npcTarget)
end

function GetEnemyHeroCandidates(bot, units)
	return Illusion.FilterEnemies(bot, units)
end

-- 只在英雄进攻分支使用；清兵/清幻象和救命分支继续使用原来的查询。
function FindEnemyHeroAoELocation(bot, tag, origin, range, radius, delay, maxHealth, options)
	return HeroAoE.Find(bot, tag, origin, range, radius, delay, maxHealth, options)
end

function CountEnemyHeroCandidatesAtLocation(bot, center, radius, delay, options)
	return HeroAoE.Count(bot, center, radius, delay, options)
end

function IsSpellVulnerable( npcTarget )
	return SafeHasModifier(npcTarget, "modifier_item_three_dimension_debuff")
	or SafeHasModifier(npcTarget, "modifier_item_ghost_spoon")
end

----------------------------------------------------------------------------------------------------

-- 对策与救援候选共用接入点；英雄仍决定调用位置和是否真正下单。
local ItemRescue = require(GetScriptDirectory()..'/THDFuncLib/item_rescue')
function ConsiderItemRescue(item)
	local bot=GetBot()
	if bot==nil or item==nil or not ItemRescue.Supports(item) then return BOT_ACTION_DESIRE_NONE,nil end
	if not item:IsFullyCastable() or bot:IsMuted() or J.CanNotUseAction(bot)
		or DotaTime()<(bot.THD_CounterplayItemUntil or -90) then return BOT_ACTION_DESIRE_NONE,nil end
	-- 自机显式加入候选；友军范围包含目标中心外的群体覆盖边缘，遵守Bot可见性。
	local radius=item:GetName()=='item_tuzhushen' and item:GetSpecialValueFloat('target_radius') or 0
	local allies=CachedGetNearbyHeroes(bot,math.min(1599,item:GetCastRange()+radius),false,BOT_MODE_NONE)
	local enemies=CachedGetNearbyHeroes(bot,1599,true,BOT_MODE_NONE)
	return ItemRescue.Select(bot,item,allies,enemies)
end
function UseRescueItem(bot,item,target)
	if not ItemRescue.Supports(item) or target==nil or not item:IsFullyCastable()
		or bot:IsMuted() or J.CanNotUseAction(bot) or not target:CanBeSeen() or not target:IsAlive()
		or GetUnitToUnitDistance(bot,target)>item:GetCastRange()
		or DotaTime()<(bot.THD_CounterplayItemUntil or -90) then return false end
	-- 只保护已提交的物品启动，不预约队友，也不跨越原技能连招。
	bot:Action_UseAbilityOnEntity(item,target)
	SharedActions=SharedActions or require(GetScriptDirectory()..'/THDFuncLib/action_intent')
	SharedActions.Protect(bot,item,0.15)
	bot.THD_CounterplayItemUntil=DotaTime()+0.15
	return true
end

local SharedCounterplayEntry
function ConsiderSharedCounterplayItems()
	SharedCounterplayEntry=SharedCounterplayEntry or require(GetScriptDirectory()..'/THDFuncLib/item_counterplay_entry')
	return SharedCounterplayEntry.Think(GetBot(),ConsiderItemCounterplay)
end

function ConsiderItemCounterplay(item, options)
	if ItemRescue.Supports(item) then return ConsiderItemRescue(item) end
	local bot=GetBot()
	if bot==nil or item==nil or not ItemCounterplay.Supports(item) then return BOT_ACTION_DESIRE_NONE,nil end
	if not item:IsFullyCastable() then
		pcall(CounterplayTrace.Skip,bot,item,'item_not_castable')
		return BOT_ACTION_DESIRE_NONE,nil
	end
	options=options or {}
	local query={}
	for key,value in pairs(options) do query[key]=value end
	if bot:IsMuted() or J.CanNotUseAction(bot) then
		pcall(CounterplayTrace.Skip,bot,item,'action_protected_or_muted')
		return BOT_ACTION_DESIRE_NONE,nil
	end
	if query.preferredTarget==nil then query.preferredTarget=J.GetProperTarget(bot) end
	if query.offensive==nil then query.offensive=J.IsGoingOnSomeone(bot) end
	if query.retreat==nil then query.retreat=IsSeriouslyRetreating(bot) end
	local enemies=query.enemies or CachedGetNearbyHeroes(bot,item:GetCastRange(),true,BOT_MODE_NONE)
	local allies=query.allies or CachedGetNearbyHeroes(bot,1599,false,BOT_MODE_NONE)
	return ItemCounterplay.Select(bot,item,enemies,allies,query)
end

function ConsiderItemStun( item_stun )
	-- 兼容已有破魔入口的相对顺序，但沉默不能再按 hard 维度选目标。
	if item_stun:GetName()=='item_pomojinlingli' then
		local desire,target,reason=ConsiderItemCounterplay(item_stun)
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch,'ConsiderItemStun','counterplay:'..tostring(reason)) end
		return desire,target,reason
	end

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_stun:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemStun", "thd2_item_usage.lua:ConsiderItemStun:797") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- Get some of its values
	local nCastRange = item_stun:GetCastRange()
	--print(nCastRange)

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	local retreatTarget = GetRetreatControlTarget(npcBot, tableNearbyEnemyHeroes, 0.2, nCastRange)
	if retreatTarget ~= nil then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemStun", "thd2_item_usage.lua:ConsiderItemStun:806") end; return BOT_ACTION_DESIRE_HIGH, retreatTarget, 'retreat_control' end
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		local j_time=0.2
		if IsRocket( item_stun:GetName() ) then j_time = 0.5 end
		if CanCastStunOnTarget( npcEnemy ) and ShouldChainItemControl(npcEnemy, item_stun, 'hard', j_time) then
			if ( npcBot:GetTarget() == npcEnemy )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemStun", "thd2_item_usage.lua:ConsiderItemStun:814") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy, 'current_target_chain'
			end

			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ))
			then
				if ( CanCastStunOnTarget( npcEnemy ) )
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemStun", "thd2_item_usage.lua:ConsiderItemStun:821") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy, 'recent_damage_chain'
				end
			end
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemStun", "thd2_item_usage.lua:ConsiderItemStun:827") end; return BOT_ACTION_DESIRE_NONE, nil

end

----------------------------------------------------------------------------------------------------

function ConsiderItemRoot( item_root )
	-- 普通触手保持原逻辑；魔人经卷单独评估突入、机动和保护队友收益。
	if item_root:GetName()=='item_morenjingjuan' then
		local desire,target,reason=ConsiderItemCounterplay(item_root)
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch,'ConsiderItemRoot','counterplay:'..tostring(reason)) end
		return desire,target,reason
	end

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_root:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemRoot", "thd2_item_usage.lua:ConsiderItemRoot:840") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- Get some of its values
	local nCastRange = item_root:GetCastRange()
	--print(nCastRange)

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 200 , true, BOT_MODE_NONE )
	local retreatTarget = GetRetreatControlTarget(npcBot, tableNearbyEnemyHeroes, 0.2, nCastRange + 200)
	if retreatTarget ~= nil then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemRoot", "thd2_item_usage.lua:ConsiderItemRoot:849") end; return BOT_ACTION_DESIRE_HIGH, retreatTarget end
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:GetTarget() == npcEnemy
		and CanCastStunOnTarget( npcEnemy )
		and ShouldChainItemControl(npcEnemy, item_root, 'movement', 0.2)
		and not SafeHasModifier(npcEnemy, "modifier_item_morenjingjuan_antiblink"))
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemRoot", "thd2_item_usage.lua:ConsiderItemRoot:857") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
		end

		if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ))
		then
			if ( CanCastStunOnTarget( npcEnemy ) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemRoot", "thd2_item_usage.lua:ConsiderItemRoot:864") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
			end
		end

	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemRoot", "thd2_item_usage.lua:ConsiderItemRoot:870") end; return BOT_ACTION_DESIRE_NONE, nil

end

----------------------------------------------------------------------------------------------------

function ConsiderItemSlow( item_slow )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_slow:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSlow", "thd2_item_usage.lua:ConsiderItemSlow:883") end; return BOT_ACTION_DESIRE_NONE,0
	end

	-- Get some of its values
	local nCastRange = 1000
	local nRadius = 600
	if item_slow:GetName() == "item_jiao_shou" then
		nCastRange = 600
		nRadius = 300
	end
	--print(nCastRange)
	-- 125 250

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange , true, BOT_MODE_NONE )
	local locationAoE = CachedFindAoELocation( npcBot, 60001, true, true, npcBot:GetLocation(), nCastRange, nRadius, 0, 0 )
	if ( (npcBot:GetActiveMode() == BOT_MODE_ATTACK or
			npcBot:GetActiveMode() == BOT_MODE_RETREAT )
			and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH
			and locationAoE.count > 2 ) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSlow", "thd2_item_usage.lua:ConsiderItemSlow:902") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
	end

	if ( (npcBot:GetActiveMode() == BOT_MODE_ATTACK or
			npcBot:GetActiveMode() == BOT_MODE_RETREAT )
			and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_VERYHIGH
			and locationAoE.count > 0 ) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSlow", "thd2_item_usage.lua:ConsiderItemSlow:909") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
	end

	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if SafeHasModifier(npcEnemy,"modifier_item_jiao_shou_play_debuff") or SafeHasModifier(npcEnemy,"modifier_item_zaiezhizhurenxing_play_debuff") then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSlow", "thd2_item_usage.lua:ConsiderItemSlow:915") end; return BOT_ACTION_DESIRE_NONE,0
		end
		if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK and
				npcBot:GetTarget() == npcEnemy and
				CanCastStunOnTarget( npcEnemy )
			)
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSlow", "thd2_item_usage.lua:ConsiderItemSlow:922") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
		end

		if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) )
		then
			if ( CanCastStunOnTarget( npcEnemy ) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSlow", "thd2_item_usage.lua:ConsiderItemSlow:929") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy:GetLocation()
			end
		end

	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSlow", "thd2_item_usage.lua:ConsiderItemSlow:935") end; return BOT_ACTION_DESIRE_NONE,0

end

----------------------------------------------------------------------------------------------------

function ConsiderItemSpeed( item_speed )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_speed:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSpeed", "thd2_item_usage.lua:ConsiderItemSpeed:948") end; return BOT_ACTION_DESIRE_NONE
	end

	if ( (npcBot:GetActiveMode() == BOT_MODE_ATTACK or
			npcBot:GetActiveMode() == BOT_MODE_RETREAT )
			and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH ) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSpeed", "thd2_item_usage.lua:ConsiderItemSpeed:954") end; return BOT_ACTION_DESIRE_HIGH
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1500 , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:GetTarget() == npcEnemy )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSpeed", "thd2_item_usage.lua:ConsiderItemSpeed:962") end; return BOT_ACTION_DESIRE_HIGH
		end

		if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSpeed", "thd2_item_usage.lua:ConsiderItemSpeed:967") end; return BOT_ACTION_DESIRE_MODERATE
		end

	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSpeed", "thd2_item_usage.lua:ConsiderItemSpeed:972") end; return BOT_ACTION_DESIRE_NONE

end

function ConsiderItemSpeedMulti( item_speed )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_speed:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSpeedMulti", "thd2_item_usage.lua:ConsiderItemSpeedMulti:983") end; return BOT_ACTION_DESIRE_NONE
	end

	if ( (npcBot:GetActiveMode() == BOT_MODE_ATTACK or
			npcBot:GetActiveMode() == BOT_MODE_RETREAT )
			and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH ) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSpeedMulti", "thd2_item_usage.lua:ConsiderItemSpeedMulti:989") end; return BOT_ACTION_DESIRE_HIGH
	end

	local tableNearbyFriendlyHeroes = CachedGetNearbyHeroes( npcBot, 650, false, BOT_MODE_NONE )
	if #tableNearbyFriendlyHeroes > 0 then
		for _,npcFriend in pairs( tableNearbyFriendlyHeroes )
		do
			if ( GetModifiersTimeLeft(npcFriend, ModifierNamesHighDebuff) > 0.5
				or (npcFriend:IsBot() and npcFriend:WasRecentlyDamagedByAnyHero( 1.0 ))
				or IsUnderAttack( npcFriend )
				) then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSpeedMulti", "thd2_item_usage.lua:ConsiderItemSpeedMulti:1000") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1500 , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:GetTarget() == npcEnemy )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSpeedMulti", "thd2_item_usage.lua:ConsiderItemSpeedMulti:1010") end; return BOT_ACTION_DESIRE_HIGH
		end

		if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSpeedMulti", "thd2_item_usage.lua:ConsiderItemSpeedMulti:1015") end; return BOT_ACTION_DESIRE_MODERATE
		end

	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemSpeedMulti", "thd2_item_usage.lua:ConsiderItemSpeedMulti:1020") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderItemStand( item_stand )

	local npcBot = GetBot()
	local nRange = math.max(npcBot:GetAttackRange(),650)

	-- Make sure it's castable
	if ( not item_stand:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemStand", "thd2_item_usage.lua:ConsiderItemStand:1034") end; return BOT_ACTION_DESIRE_NONE
	end

	local tableNearbyEnemyHeroes1200 = CachedGetNearbyHeroes( npcBot, 1200 , true, BOT_MODE_NONE )

	if IsSeriouslyRetreating(npcBot) and #tableNearbyEnemyHeroes1200 > 0 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemStand", "thd2_item_usage.lua:ConsiderItemStand:1040") end; return BOT_ACTION_DESIRE_HIGH
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nRange , true, BOT_MODE_NONE )

	if npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH then
		if #tableNearbyEnemyHeroes > 2 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemStand", "thd2_item_usage.lua:ConsiderItemStand:1047") end; return BOT_ACTION_DESIRE_HIGH
		end

		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if npcBot:GetTarget() == npcEnemy then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemStand", "thd2_item_usage.lua:ConsiderItemStand:1053") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemStand", "thd2_item_usage.lua:ConsiderItemStand:1057") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderItemTeeth( item_teeth )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_teeth:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemTeeth", "thd2_item_usage.lua:ConsiderItemTeeth:1070") end; return BOT_ACTION_DESIRE_NONE
	end

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, npcBot:GetAttackRange()+200, true, BOT_MODE_NONE )
		if ( #tableNearbyEnemyHeroes > 0 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemTeeth", "thd2_item_usage.lua:ConsiderItemTeeth:1078") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemTeeth", "thd2_item_usage.lua:ConsiderItemTeeth:1082") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderItemGhost(item_ghost)
	-- 保留英雄原调用位置，由共享救援评分选择友方目标。
	return ConsiderItemRescue(item_ghost)
end

function ConsiderItemWeiJin( item_weijin )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_weijin:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemWeiJin", "thd2_item_usage.lua:ConsiderItemWeiJin:1126") end; return BOT_ACTION_DESIRE_NONE
	end

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK or npcBot:GetActiveMode() == BOT_MODE_RETREAT )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 900-200, true, BOT_MODE_NONE )
		if ( #tableNearbyEnemyHeroes > 0 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemWeiJin", "thd2_item_usage.lua:ConsiderItemWeiJin:1134") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemWeiJin", "thd2_item_usage.lua:ConsiderItemWeiJin:1138") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderItemShield( item_shield )

	local npcBot = GetBot()

	if ( not item_shield:IsFullyCastable() ) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemShield", "thd2_item_usage.lua:ConsiderItemShield:1149") end; return BOT_ACTION_DESIRE_NONE
	end
	if IsSeriouslyRetreating(npcBot) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemShield", "thd2_item_usage.lua:ConsiderItemShield:1152") end; return BOT_ACTION_DESIRE_HIGH
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1200 , true, BOT_MODE_NONE )

	if npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH
	and (#tableNearbyEnemyHeroes > 1 or npcBot:GetHealth() < npcBot:GetMaxHealth() * 0.5) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemShield", "thd2_item_usage.lua:ConsiderItemShield:1159") end; return BOT_ACTION_DESIRE_MODERATE
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemShield", "thd2_item_usage.lua:ConsiderItemShield:1162") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderItemDouPeng( item_doupeng )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_doupeng:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDouPeng", "thd2_item_usage.lua:ConsiderItemDouPeng:1175") end; return BOT_ACTION_DESIRE_NONE
	end

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	local tableNearbyEnemyHeroes1000 = CachedGetNearbyHeroes( npcBot, 1000 , true, BOT_MODE_NONE )

	if ( npcBot:GetActiveMode() == BOT_MODE_RETREAT
			and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH
			and #tableNearbyEnemyHeroes1000 > 0
			) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDouPeng", "thd2_item_usage.lua:ConsiderItemDouPeng:1185") end; return BOT_ACTION_DESIRE_HIGH
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 550 , true, BOT_MODE_NONE )

	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:GetTarget() == npcEnemy )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDouPeng", "thd2_item_usage.lua:ConsiderItemDouPeng:1194") end; return BOT_ACTION_DESIRE_MODERATE
		end

		if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDouPeng", "thd2_item_usage.lua:ConsiderItemDouPeng:1199") end; return BOT_ACTION_DESIRE_HIGH
		end

	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDouPeng", "thd2_item_usage.lua:ConsiderItemDouPeng:1203") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderItemFeiXiangJian( item_feixiangjian )
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemFeiXiangJian", "thd2_item_usage.lua:ConsiderItemFeiXiangJian:1209") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderItemXinYan( item_xinyan )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_xinyan:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemXinYan", "thd2_item_usage.lua:ConsiderItemXinYan:1221") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- Get some of its values
	local nCastRange = item_xinyan:GetCastRange()
	--print(nCastRange)

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100 , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:GetTarget() == npcEnemy and CanCastStunOnTarget( npcEnemy )  )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemXinYan", "thd2_item_usage.lua:ConsiderItemXinYan:1233") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
		end

		if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) )
		then
			if ( CanCastStunOnTarget( npcEnemy ) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemXinYan", "thd2_item_usage.lua:ConsiderItemXinYan:1240") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemXinYan", "thd2_item_usage.lua:ConsiderItemXinYan:1244") end; return BOT_ACTION_DESIRE_NONE, nil
end

----------------------------------------------------------------------------------------------------

function ConsiderItemFan( item_fan )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_fan:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemFan", "thd2_item_usage.lua:ConsiderItemFan:1256") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	local nCastRange = item_fan:GetCastRange() - 100
	local nRadius = 100
	local nDamage = (200 + math.floor(GameTime()/60) * 4) * (1 + npcBot:GetSpellAmp())
	-- print("fan_damage")
	-- print(nDamage)

	if ( npcBot:GetActiveMode() == BOT_MODE_FARM ) then
		local locationAoE = CachedFindAoELocation( npcBot, 60002, true, false, npcBot:GetLocation(), nCastRange, nRadius, 0, nDamage )

		if ( locationAoE.count >= 1 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemFan", "thd2_item_usage.lua:ConsiderItemFan:1270") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end
	end

	-- If we're pushing or defending a lane and can hit 2+ creeps, go for it
	if ( npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_BOT or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_TOP or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_MID or
		 npcBot:GetActiveMode() == BOT_MODE_DEFEND_TOWER_BOT )
	then
		local locationAoE = CachedFindAoELocation( npcBot, 60003, true, false, npcBot:GetLocation(), nCastRange, nRadius, 0, 0 )

		if ( locationAoE.count >= 2 )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemFan", "thd2_item_usage.lua:ConsiderItemFan:1286") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end
	end
	if ( (npcBot:GetActiveMode() == BOT_MODE_ATTACK or
			npcBot:GetActiveMode() == BOT_MODE_RETREAT )
			and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE ) then

		local locationAoE = CachedFindAoELocation( npcBot, 60004, true, true, npcBot:GetLocation(), nCastRange, nRadius, 0, 0 )

		if ( locationAoE.count >= 1 )
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemFan", "thd2_item_usage.lua:ConsiderItemFan:1297") end; return BOT_ACTION_DESIRE_HIGH, locationAoE.targetloc
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemFan", "thd2_item_usage.lua:ConsiderItemFan:1300") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderItemQiJiZhiXing(item_qijizhixing)
	-- 保留英雄原调用位置，由共享救援评分选择友方目标。
	return ConsiderItemRescue(item_qijizhixing)
end

function ConsiderItemJump( item_jump, delta_min, delta_max, cast_range)

	delta_min = delta_min or 100
	-- 分别保留调用方传入的两端余量，避免把进攻距离窗口误压成delta_min。
	delta_max = delta_max or 600

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_jump:IsFullyCastable() or IsYugi04NoDisplacementActive(npcBot) )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemJump", "thd2_item_usage.lua:ConsiderItemJump:1355") end; return BOT_ACTION_DESIRE_NONE, 0
	end

	-- Get some of its values
	-- 自定义升级跳跃可显式传入真实距离；未传时保持现有装备的500距离语义。
	local nCastRange = cast_range or 500
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + delta_max, true, BOT_MODE_NONE )
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			local target1 = npcBot:GetTarget()
			if ( target1 == npcEnemy and
			GetUnitToUnitDistance(npcBot,npcEnemy) >= nCastRange - delta_min and
			GetUnitToUnitDistance(npcBot,npcEnemy) <= nCastRange - delta_min + delta_max and
			(target1:GetHealth() < target1:GetMaxHealth()*0.3 or target1:GetHealth() < npcBot:GetAttackDamage() * 3)
			)
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemJump", "thd2_item_usage.lua:ConsiderItemJump:1372") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end
	end
	if IsSeriouslyRetreating(npcBot) then
		local v_shop = GetShopLocation(npcBot:GetTeam(),SHOP_HOME)
		local v_target = - npcBot:GetLocation() + v_shop
		local dis = GetUnitToLocationDistance( npcBot,v_shop)
		local v_final = v_target/dis * nCastRange + npcBot:GetLocation()
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemJump", "thd2_item_usage.lua:ConsiderItemJump:1381") end; return BOT_ACTION_DESIRE_HIGH, v_final
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemJump", "thd2_item_usage.lua:ConsiderItemJump:1383") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderItemDuQun( item_duqun )

	local npcBot = GetBot()
	local nModifier = npcBot:GetModifierByName("modifier_ability_thdots_ellen04_debuff")

	-- Make sure it's castable
	if ( not item_duqun:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDuQun", "thd2_item_usage.lua:ConsiderItemDuQun:1396") end; return BOT_ACTION_DESIRE_NONE
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 1600 , true, BOT_MODE_NONE )
	if HasSpecificEnemyHero("npc_dota_hero_arc_warden") then
		if npcBot:GetModifierStackCount(nModifier) >= 5 and npcBot:GetModifierRemainingDuration(nModifier) <= 1.3 then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDuQun", "thd2_item_usage.lua:ConsiderItemDuQun:1402") end; return BOT_ACTION_DESIRE_VERYHIGH
		end
	else
		for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ) )
				then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDuQun", "thd2_item_usage.lua:ConsiderItemDuQun:1409") end; return BOT_ACTION_DESIRE_HIGH
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDuQun", "thd2_item_usage.lua:ConsiderItemDuQun:1413") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderItemMoonBow( item_moon_bow )
	--月弓 待优化
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_moon_bow:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemMoonBow", "thd2_item_usage.lua:ConsiderItemMoonBow:1425") end; return BOT_ACTION_DESIRE_NONE, 0
	end
	-- Get some of its values
	local nCastRange = item_moon_bow:GetCastRange()
	local nRadius = 150
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange - 500, true, BOT_MODE_NONE )
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK or  npcBot:GetActiveMode() == BOT_MODE_RETREAT then
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
		do
			if ( npcBot:GetTarget() == npcEnemy )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemMoonBow", "thd2_item_usage.lua:ConsiderItemMoonBow:1436") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy:GetLocation()
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemMoonBow", "thd2_item_usage.lua:ConsiderItemMoonBow:1440") end; return BOT_ACTION_DESIRE_NONE, 0
end

----------------------------------------------------------------------------------------------------

function ConsiderItemKafziel( item_kafziel )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_kafziel:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemKafziel", "thd2_item_usage.lua:ConsiderItemKafziel:1452") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- Get some of its values
	local nCastRange = item_kafziel:GetCastRange()
	--print(nCastRange)
	local max_hr = 0
	local target_cache = nil
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 100 , true, BOT_MODE_NONE )
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if npcEnemy:HasModifier("modifier_thdots_komachi_04_debuff")
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemKafziel", "thd2_item_usage.lua:ConsiderItemKafziel:1465") end; return BOT_ACTION_DESIRE_NONE, nil
		end
		if ( CanCastStunOnTarget( npcEnemy ) )
		then
			if (npcEnemy:GetHealthRegen() >= max_hr) then target_cache = npcEnemy end
			if (npcEnemy:GetUnitName() == "npc_dota_hero_drow_ranger" or
				npcEnemy:GetUnitName() == "npc_dota_hero_warlock" or
				npcEnemy:GetUnitName() == "npc_dota_hero_dark_seer" or
				npcEnemy:GetUnitName() == "npc_dota_hero_naga_siren" )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemKafziel", "thd2_item_usage.lua:ConsiderItemKafziel:1475") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
			end
		end
	end
	if (target_cache ~= nil)
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemKafziel", "thd2_item_usage.lua:ConsiderItemKafziel:1481") end; return BOT_ACTION_DESIRE_HIGH, target_cache
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemKafziel", "thd2_item_usage.lua:ConsiderItemKafziel:1483") end; return BOT_ACTION_DESIRE_NONE, nil
end
----------------------------------------------------------------------------------------------------

function ConsiderItemBlue( item_blue )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_blue:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemBlue", "thd2_item_usage.lua:ConsiderItemBlue:1494") end; return BOT_ACTION_DESIRE_NONE
	end
	if (npcBot:GetMana() < npcBot:GetMaxMana()* 0.3) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemBlue", "thd2_item_usage.lua:ConsiderItemBlue:1497") end; return BOT_ACTION_DESIRE_HIGH
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemBlue", "thd2_item_usage.lua:ConsiderItemBlue:1499") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderItemHorseRed( item_horse_red )

	local npcBot = GetBot()

	-- Make sure it's castable
	if (not item_horse_red:IsFullyCastable()) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseRed", "thd2_item_usage.lua:ConsiderItemHorseRed:1510") end; return BOT_ACTION_DESIRE_NONE
	end

	-- 框架开启时保留 CRITICAL 门槛；关闭时退回 Valve 的高欲望撤退判断。
	local shouldUseForRetreat = nil
	if J.Retreat.IsEnabled() then
		shouldUseForRetreat = J.Retreat.ShouldYield(npcBot, J.Retreat.CRITICAL)
	else
		shouldUseForRetreat = J.IsSeriouslyRetreating(npcBot)
	end
	if not shouldUseForRetreat then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseRed", "thd2_item_usage.lua:ConsiderItemHorseRed:1521") end; return BOT_ACTION_DESIRE_NONE
	end

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, 600, true, BOT_MODE_NONE )
	if #tableNearbyEnemyHeroes == 0
	and npcBot:TimeSinceDamagedByAnyHero() >= 2.5
	and npcBot:GetHealth()/npcBot:GetMaxHealth() <= 0.8
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseRed", "thd2_item_usage.lua:ConsiderItemHorseRed:1529") end; return BOT_ACTION_DESIRE_MODERATE
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseRed", "thd2_item_usage.lua:ConsiderItemHorseRed:1532") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderItemHorseGreen( item_horse_green )

	local npcBot = GetBot()

	-- Make sure it's castable
	if (not item_horse_green:IsFullyCastable()) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseGreen", "thd2_item_usage.lua:ConsiderItemHorseGreen:1544") end; return BOT_ACTION_DESIRE_NONE
	end

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if ( npcBot:GetActiveMode() == BOT_MODE_ATTACK )
	then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, npcBot:GetAttackRange(), true, BOT_MODE_NONE )
		if ( #tableNearbyEnemyHeroes > 0 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseGreen", "thd2_item_usage.lua:ConsiderItemHorseGreen:1552") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseGreen", "thd2_item_usage.lua:ConsiderItemHorseGreen:1556") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderItemHorseKing( item_horse_king )

	local npcBot = GetBot()
	local nRange = math.max(npcBot:GetAttackRange(),650)
	local manaPercent = npcBot:GetMana()/npcBot:GetMaxMana()

	-- Make sure it's castable
	if (not item_horse_king:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseKing", "thd2_item_usage.lua:ConsiderItemHorseKing:1571") end; return BOT_ACTION_DESIRE_NONE
	end

	-- If we're seriously retreating, see if we can land a stun on someone who's damaged us recently
	if npcBot:GetActiveMode() == BOT_MODE_ATTACK and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH and manaPercent > 0.2 then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nRange, true, BOT_MODE_NONE )
		if ( #tableNearbyEnemyHeroes > 0 ) then
			if npcBot:HasModifier("modifier_item_horse_king_open") then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseKing", "thd2_item_usage.lua:ConsiderItemHorseKing:1579") end; return BOT_ACTION_DESIRE_NONE
			end
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseKing", "thd2_item_usage.lua:ConsiderItemHorseKing:1581") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end

	if IsSeriouslyRetreating(npcBot) then
		if npcBot:HasModifier("modifier_item_horse_king_open") then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseKing", "thd2_item_usage.lua:ConsiderItemHorseKing:1587") end; return BOT_ACTION_DESIRE_NONE
		end
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseKing", "thd2_item_usage.lua:ConsiderItemHorseKing:1589") end; return BOT_ACTION_DESIRE_MODERATE
	end

	-- 想办法主动关掉
	if npcBot:HasModifier("modifier_item_horse_king_open") then
		local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nRange, true, BOT_MODE_NONE )
		if not ( #tableNearbyEnemyHeroes > 0 ) then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseKing", "thd2_item_usage.lua:ConsiderItemHorseKing:1596") end; return BOT_ACTION_DESIRE_MODERATE
		end
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemHorseKing", "thd2_item_usage.lua:ConsiderItemHorseKing:1600") end; return BOT_ACTION_DESIRE_NONE

end

----------------------------------------------------------------------------------------------------

function ConsiderItemYukkuriStick( item_yukkuri_stick )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_yukkuri_stick:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemYukkuriStick", "thd2_item_usage.lua:ConsiderItemYukkuriStick:1613") end; return BOT_ACTION_DESIRE_NONE
	end

	-- Get some of its values
	local nCastRange = item_yukkuri_stick:GetCastRange()
	--print(nCastRange)\

	local j_time=0.2
	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange + 200 , true, BOT_MODE_NONE )
	local retreatTarget = GetRetreatControlTarget(npcBot, tableNearbyEnemyHeroes, j_time, nCastRange + 200)
	if retreatTarget ~= nil then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemYukkuriStick", "thd2_item_usage.lua:ConsiderItemYukkuriStick:1623") end; return BOT_ACTION_DESIRE_HIGH, retreatTarget, 'retreat_control' end
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		-- 邻近英雄缓存可能短暂保留已移除句柄，先用 IsNull 链路淘汰后再读取状态。
		if IsValid(npcEnemy) then
			if npcEnemy:HasModifier("modifier_thdots_shikieiki04_debuff")
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemYukkuriStick", "thd2_item_usage.lua:ConsiderItemYukkuriStick:1630") end; return BOT_ACTION_DESIRE_NONE, nil
			end
			if ShouldChainItemControl(npcEnemy, item_yukkuri_stick, 'hard', j_time) then
				if ( npcBot:GetTarget() == npcEnemy and CanCastStunOnTarget( npcEnemy ))
				then
					if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemYukkuriStick", "thd2_item_usage.lua:ConsiderItemYukkuriStick:1635") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy, 'current_target_chain'
				end

				if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ))
				then
					if ( CanCastStunOnTarget( npcEnemy ) )
					then
						if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemYukkuriStick", "thd2_item_usage.lua:ConsiderItemYukkuriStick:1642") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy, 'recent_damage_chain'
					end
				end
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemYukkuriStick", "thd2_item_usage.lua:ConsiderItemYukkuriStick:1648") end; return BOT_ACTION_DESIRE_NONE, nil

end

----------------------------------------------------------------------------------------------------

function ConsiderItemTiDeng( item_tideng )
	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_tideng:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemTiDeng", "thd2_item_usage.lua:ConsiderItemTiDeng:1660") end; return BOT_ACTION_DESIRE_NONE
	end

	if (npcBot:GetHealth() < npcBot:GetMaxHealth()* 0.35) then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemTiDeng", "thd2_item_usage.lua:ConsiderItemTiDeng:1664") end; return BOT_ACTION_DESIRE_HIGH
	end

	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemTiDeng", "thd2_item_usage.lua:ConsiderItemTiDeng:1667") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------

function ConsiderItemBook( item_three_dimension )

	local npcBot = GetBot()

	-- Make sure it's castable
	if ( not item_three_dimension:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemBook", "thd2_item_usage.lua:ConsiderItemBook:1679") end; return BOT_ACTION_DESIRE_NONE, nil
	end

	-- Get some of its values
	local nCastRange = item_three_dimension:GetCastRange()
	--print(nCastRange)

	local tableNearbyEnemyHeroes = CachedGetNearbyHeroes( npcBot, nCastRange+200 , true, BOT_MODE_NONE )
	local retreatTarget = GetRetreatControlTarget(npcBot, tableNearbyEnemyHeroes, 0.2, nCastRange + 200)
	if retreatTarget ~= nil then if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemBook", "thd2_item_usage.lua:ConsiderItemBook:1688") end; return BOT_ACTION_DESIRE_HIGH, retreatTarget end
	for _,npcEnemy in pairs( tableNearbyEnemyHeroes )
	do
		if ( npcBot:GetTarget() == npcEnemy and CanCastStunOnTarget( npcEnemy ))
		then
			if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemBook", "thd2_item_usage.lua:ConsiderItemBook:1693") end; return BOT_ACTION_DESIRE_HIGH, npcEnemy
		end

		if ( npcBot:WasRecentlyDamagedByHero( npcEnemy, 2.0 ))
		then
			if ( CanCastStunOnTarget( npcEnemy ) )
			then
				if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemBook", "thd2_item_usage.lua:ConsiderItemBook:1700") end; return BOT_ACTION_DESIRE_MODERATE, npcEnemy
			end
		end
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemBook", "thd2_item_usage.lua:ConsiderItemBook:1704") end; return BOT_ACTION_DESIRE_NONE, nil

end

----------------------------------------------------------------------------------------------------


function ConsiderItemDoctorDoll(item_doctor_doll)
	local npcBot = GetBot()

	if ( not item_doctor_doll:IsFullyCastable() )
	then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDoctorDoll", "thd2_item_usage.lua:ConsiderItemDoctorDoll:1716") end; return BOT_ACTION_DESIRE_NONE
	end

	if IsSeriouslyRetreating(npcBot) or npcBot:GetHealth() < npcBot:GetMaxHealth()*0.25 then
		if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDoctorDoll", "thd2_item_usage.lua:ConsiderItemDoctorDoll:1720") end; return BOT_ACTION_DESIRE_HIGH
	end
	if ControlTraceAll.ENABLED then pcall(ControlTraceAll.Branch, "ConsiderItemDoctorDoll", "thd2_item_usage.lua:ConsiderItemDoctorDoll:1722") end; return BOT_ACTION_DESIRE_NONE
end

----------------------------------------------------------------------------------------------------


local NeutralItems
local neutralServices
local function GetNeutralServices()
    if not neutralServices then
        neutralServices={nearby=CachedGetNearbyHeroes,aoe=CachedFindAoELocation,
            fallenSafe=GetFallenSkySafeCastLocation,noDisplacement=IsYugi04NoDisplacementActive,
            speedMulti=ConsiderItemSpeedMulti,heal=ConsiderItemWeiJin}
    end
    return neutralServices
end

-- 紧急入口只检查中立，不推进普通资源物品；实际发单或已有中立生命周期时返回true。
function ConsiderNeutralEmergencyItems(bot,tBlacklist,nativeAvailable)
    bot=bot or GetBot()
    if PumpTeleport(bot) then return true,'teleport_lifecycle' end
    -- 回调存在与否由调用它的英雄脚本作用域判断，不在共享模块猜测VM环境。
    if bot and nativeAvailable~=nil then bot.THD_NeutralNativeAvailable=nativeAvailable end
    NeutralItems=NeutralItems or require(GetScriptDirectory()..'/THDFuncLib/neutral_items')
    return NeutralItems.Think(bot,'emergency',tBlacklist,GetNeutralServices())
end

function ConsiderNeutralItems(tBlacklist)
    local bot=GetBot()
    if bot==nil then return false end
    -- 保持原有资源入口的相对顺序，已提交的资源动作也要求调用者让出本轮。
    if SharedResourceItems(bot) then return true,'shared_resource' end
    NeutralItems=NeutralItems or require(GetScriptDirectory()..'/THDFuncLib/neutral_items')
    return NeutralItems.Think(bot,'normal',tBlacklist,GetNeutralServices())
end

function CanCastNeutralItemOnTarget(npcTarget)
	return IsValidCastTarget(npcTarget, true, true)
end
