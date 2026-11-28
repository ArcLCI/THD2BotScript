-- 对英雄施法的选点与命中复核；农兵、清幻象和救命用途由调用者单独保留。
local Illusion = require(GetScriptDirectory()..'/THDFuncLib/illusion')
local Motion = require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local A = {}
local unitSnapshots = {}
local solutions = setmetatable({}, {__mode = 'k'})
local PAIR_LIMIT = 12

local function DistanceSqr(a, b)
	local x, y = a.x - b.x, a.y - b.y
	return x*x + y*y
end

local function Project(origin, point, range)
	local d = math.sqrt(DistanceSqr(origin, point))
	if d <= range then return point end
	if d == 0 then return origin end
	return origin + (point - origin) * (range / d)
end

local function Candidates(bot, allowIllusions)
	local team, now = GetTeam(), GameTime()
	local snapshot = unitSnapshots[team]
	if not snapshot or now < snapshot.at or now - snapshot.at > 0.05 then
		snapshot = {at = now, units = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}}
		unitSnapshots[team] = snapshot
	end
	-- 缓存候选句柄，不缓存本次可见性和幻象结论。
	return Illusion.FilterEnemies(bot, snapshot.units, allowIllusions)
end

local function HitDistanceSqr(point, center, origin, options)
	if options.shape ~= 'line' then return DistanceSqr(point, center) end
	local startPoint, endPoint
	if options.lineFromCaster then
		startPoint, endPoint = origin, Project(origin, center, options.length)
	else
		-- 屠自古 Q 从落点向外延伸，游戏侧会把起点夹在 castRange-length 内。
		startPoint = Project(origin, center, math.max(0, options.castRange - options.length))
		local d = math.sqrt(DistanceSqr(origin, center))
		if d < 0.01 then return math.huge end
		endPoint = startPoint + (center - origin) * (options.length / d)
	end
	local dx, dy = endPoint.x - startPoint.x, endPoint.y - startPoint.y
	local len = dx*dx + dy*dy
	if len < 0.0001 then return math.huge end
	local t = math.max(0, math.min(1, ((point.x-startPoint.x)*dx + (point.y-startPoint.y)*dy) / len))
	local x, y = point.x-startPoint.x-t*dx, point.y-startPoint.y-t*dy
	return x*x + y*y
end

local function Collect(bot, origin, range, radius, delay, maxHealth, options)
	local records = {}
	for _, unit in ipairs(Candidates(bot, options.allowIllusions)) do
		if not unit:IsInvulnerable() and (not options.filter or options.filter(unit))
		and (maxHealth <= 0 or unit:GetHealth() <= maxHealth) then
			-- delay 表示从本次查询到本次几何选人的剩余时间；锁定名单后的伤害延迟另计。
			local prediction = Motion.Predict(bot, unit, delay)
			local point = prediction and prediction.point
			if point and DistanceSqr(origin, point) <= (range + radius)*(range + radius) then
				records[#records + 1] = {unit = unit, point = point, prediction = prediction,
					errorRadius = prediction.errorRadius, distance = DistanceSqr(origin, point)}
			end
		end
	end
	table.sort(records, function(a, b) return a.distance < b.distance end)
	return records
end

-- 第二、第三近的命中目标各距圈边多远。人数不足时不参与相应一档的比较。
function A.CircleDepths(radius, squaredDistances)
	table.sort(squaredDistances)
	return squaredDistances[2] and radius-math.sqrt(squaredDistances[2]) or -1,
		squaredDistances[3] and radius-math.sqrt(squaredDistances[3]) or -1
end

local function Count(records, center, origin, options)
	local count, marginCount, witness = 0, 0, options.target == nil
	local distances = options.preferCore and {} or nil
	for _, record in ipairs(records) do
		local distance = HitDistanceSqr(record.point, center, origin, options)
		if distance <= options.radius*options.radius then
			count = count + 1
			if distances then distances[count] = distance end
			if record.unit == options.target then witness = true end
			local inner = options.radius-record.errorRadius
			if inner >= 0 and distance <= inner*inner then marginCount = marginCount+1 end
		end
	end
	if distances and witness then return count, marginCount, A.CircleDepths(options.radius, distances) end
	return witness and count or 0, witness and marginCount or 0, -1, -1
end

function A.Count(bot, center, radius, delay, options)
	if bot == nil or center == nil then return 0 end
	options = options or {}
	local origin = options.origin or center
	local range = options.castRange or 0
	local geometry = {radius = math.max(0, radius), shape = options.shape, length = options.length or range,
		castRange = range, lineFromCaster = options.lineFromCaster, target = options.target}
	local records = Collect(bot, origin, range, geometry.radius, math.max(0, delay or 0), 0, options)
	local count = Count(records, center, origin, geometry)
	return count
end

function A.Find(bot, tag, origin, range, radius, delay, maxHealth, options)
	options = options or {}
	range, radius, delay, maxHealth = math.max(0, range), math.max(0, radius), math.max(0, delay or 0), maxHealth or 0
	local geometry = {radius = radius, shape = options.shape, length = options.length or range,
		castRange = range, lineFromCaster = options.lineFromCaster, target = options.target, preferCore = options.preferCore}
	local empty = {count = 0, marginCount = 0, targetloc = origin}
	if bot == nil or origin == nil then return empty end
	local records = Collect(bot, origin, range, radius, delay, maxHealth, options)
	if #records == 0 then return empty end
	-- 大范围查询复用候选落点，再以本轮几何和预测重新计数；局部查询仍匹配完整输入。
	local parts = {tostring(GetTeam()), tostring(origin.x), tostring(origin.y), tostring(origin.z), tostring(range),
		tostring(radius), tostring(delay), tostring(maxHealth), tostring(options.shape), tostring(geometry.length),
		tostring(options.lineFromCaster), tostring(options.target), tostring(options.filter), tostring(options.allowIllusions)}
	for _, record in ipairs(records) do
		parts[#parts+1] = tostring(record.unit)..':'..tostring(record.point.x)..':'..tostring(record.point.y)
			..':'..tostring(record.errorRadius)
	end
	local key, now = table.concat(parts, '|'), GameTime()
	local cache = solutions[bot]
	if not cache then cache = {}; solutions[bot] = cache end
	local saved = cache[tag]
	local function Result(point)
		local count, marginCount = Count(records, point, origin, geometry)
		local witness = records[1]
		for _, record in ipairs(records) do
			if record.unit == options.target then witness = record; break end
			if options.target == nil and HitDistanceSqr(record.point, point, origin, geometry) <= radius*radius then
				witness = record; break
			end
		end
		-- 仅记录一个有限频率的候选预测；选点不是发单，位置误差不是实际命中。
		Motion.Compare(bot, witness.unit, witness.prediction, {tag = tag, count = count,
			marginCount = marginCount, radius = radius, shape = options.shape, center = point})
		return {count = count, marginCount = marginCount, targetloc = point,
			prediction = {at = now, tag = tag, radius = radius, delay = delay, records = records}}
	end
	if saved and saved.preferCore == options.preferCore and now >= saved.at and now - saved.at <= 0.1
	and (saved.key == key or range + radius > 1600) then
		return Result(Project(origin, saved.point, range))
	end
	local bestPoint = origin
	local bestCount, bestMargin, bestSecond, bestThird = Count(records, origin, origin, geometry)
	local function Consider(point)
		point = Project(origin, point, range)
		local count, marginCount, second, third = Count(records, point, origin, geometry)
		-- 只有选择了圈内余量的调用方才会得到非负深度，其他技能仍按既有误差余量解平局。
		if count > bestCount or (count == bestCount and (second > bestSecond or
			(second == bestSecond and (third > bestThird or (third == bestThird and marginCount > bestMargin))))) then
			bestPoint, bestCount, bestMargin = point, count, marginCount
			bestSecond, bestThird = second, third
		end
	end
	for _, record in ipairs(records) do Consider(record.point) end
	-- 成对中点和圆交点只对最近的有限候选计算，所有候选仍参与单点选取及命中计数。
	local limit = math.min(#records, PAIR_LIMIT)
	for i = 1, limit do
		for j = i + 1, limit do
			local a, b = records[i].point, records[j].point
			local midpoint = (a+b)*0.5
			Consider(midpoint)
			local d2 = DistanceSqr(a,b)
			if geometry.shape ~= 'line' and d2 > 0 and d2 <= 4*radius*radius then
				local scale = math.sqrt(math.max(0, radius*radius-d2*0.25)/d2)
				local offset = Vector(-(b.y-a.y)*scale, (b.x-a.x)*scale, 0)
				Consider(midpoint+offset)
				Consider(midpoint-offset)
			end
		end
	end
	cache[tag] = {key = key, at = now, point = bestPoint, preferCore = options.preferCore}
	return Result(bestPoint)
end

-- 单目标分支同样返回实际采用的预测快照，发单日志不在 Action 后重新推算一次。
function A.Target(bot, unit, delay, radius, tag, castRange)
	local prediction = Motion.Predict(bot, unit, delay)
	if not prediction then return nil end
	-- 只有前摇提前量时，不把落点放到射程外再让引擎先走近；仍按真实半径复核目标。
	local point = castRange and Project(bot:GetLocation(), prediction.point, math.max(0, castRange)) or prediction.point
	if DistanceSqr(point, prediction.point) > radius*radius then return nil end
	return {count = 1, targetloc = point,
		prediction = {at = prediction.at, tag = tag, radius = radius, delay = delay,
			records = {{unit = unit, prediction = prediction}}}}
end

return A
