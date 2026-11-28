local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
local Geometry = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local SkillGeometry = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_avoidance_geometry')
local SkillZones = require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local Towers = require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')

local S = {}

function S.Visible(unit)
	return unit ~= nil and not unit:IsNull() and unit:CanBeSeen() and unit:IsAlive()
end

function S.Ally(bot, unit)
	return S.Visible(unit) and unit:GetTeam() == bot:GetTeam() and unit:GetTeam() == GetTeam()
		and unit:IsHero() and not unit:IsIllusion()
end

function S.IsBot(unit)
	local player = unit:GetPlayerID()
	return player >= 0 and IsPlayerBot(player)
end

function S.Allies(bot)
	local allies = {}
	for _, unit in ipairs(UnitScan.Units(UNIT_LIST_ALLIED_HEROES)) do
		if unit ~= bot and S.Ally(bot, unit) then allies[#allies+1] = unit end
	end
	return allies
end

-- 召回、近战W和虫洞统一使用当前可见英雄、塔与已有危险区。
function S.Read(bot)
	local observation = Towers.Observe(bot, 'seiga')
	local enemies = {}
	for _, unit in ipairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
		if S.Visible(unit) and unit:GetTeam() ~= bot:GetTeam() then enemies[#enemies+1] = unit end
	end
	return {enemies=enemies, towers=observation.available and observation.towers or nil, zones=SkillZones.Get(bot)}
end

function S.SafePoint(space, point, enemyRadius, except)
	if point == nil or space.towers == nil or not IsLocationVisible(point) or not IsLocationPassable(point) then
		return false
	end
	for _, tower in ipairs(space.towers) do
		if Geometry.PointInCircle(point, tower, 96) then return false end
	end
	for _, zone in ipairs(space.zones) do
		if Geometry.PointInCircle(point, zone, 64) then return false end
	end
	if enemyRadius > 0 then
		for _, enemy in ipairs(space.enemies) do
			if enemy ~= except and S.Visible(enemy)
				and GetUnitToLocationDistance(enemy, point) < enemyRadius then return false end
		end
	end
	return true
end

function S.SafeSegment(space, origin, destination)
	return space.towers ~= nil and SkillGeometry.SafeSegment(origin, destination, space.zones, space.towers, 64)
end

function S.NoDisplacement(unit)
	return unit:HasModifier('modifier_thdots_yugi04_bot_no_displacement')
		or unit:HasModifier('modifier_thdots_yugi04_think_interval')
		or unit:HasModifier('modifier_koishi04_bonus')
		or unit:HasModifier('modifier_thdots_medicine04_debuff')
end

function S.LeavesRecallMana(bot, ability)
	local recall = bot:GetAbilityByName('ability_thdots_seiga04')
	return recall == nil or not recall:IsTrained() or not recall:IsCooldownReady()
		or bot:GetMana() - ability:GetManaCost() >= recall:GetManaCost()
end

function S.Toward(origin, goal, distance, angle)
	local delta = goal - origin
	local length = Geometry.Distance(origin, goal)
	if length <= 1 then return nil end
	local cos, sin = math.cos(angle or 0), math.sin(angle or 0)
	return Geometry.MakeVector(origin.x + (delta.x * cos - delta.y * sin) * distance / length,
		origin.y + (delta.x * sin + delta.y * cos) * distance / length, origin.z)
end

return S
