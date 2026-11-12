local BotProfile = {}

BotProfile.DAMAGE = "damage"
BotProfile.DAMAGE_SPELL = "damage_spell"
BotProfile.FRONTLINE = "frontline"
BotProfile.SUPPORT = "support"

local PROFILE_MARKER_ABILITY = "ability_thd2_bot_profile"
local profilesByLevel = {
	[1] = BotProfile.DAMAGE,
	[2] = BotProfile.FRONTLINE,
	[3] = BotProfile.SUPPORT,
}

-- Bot 侧只读取地图添加的隐藏能力等级，不依赖地图脚本中的注册表实现。
function BotProfile.GetProfile(bot)
	if bot == nil then return nil end
	local marker = bot:GetAbilityByName(PROFILE_MARKER_ABILITY)
	-- 神奈子购买、分路和战斗共用同一锁定结果；开局仍缺标记才落到辅助。
	if bot:GetUnitName()=="npc_dota_hero_zuus" then
		if bot.THD_YasakaProfile then return bot.THD_YasakaProfile end
		local profile=marker and profilesByLevel[marker:GetLevel()]
		if profile==BotProfile.SUPPORT or profile==BotProfile.DAMAGE then bot.THD_YasakaProfile=profile
		elseif DotaTime()>=0 then bot.THD_YasakaProfile=BotProfile.SUPPORT end
		return bot.THD_YasakaProfile
	end
	-- 霍青娥在共用开局等待标记，开局仍缺失时纯辅；购买、分路和战斗读同一结果。
	if bot:GetUnitName() == "npc_dota_hero_grimstroke" then
		if bot.THD_SeigaProfile then return bot.THD_SeigaProfile end
		local profile = marker and profilesByLevel[marker:GetLevel()]
		if profile == BotProfile.SUPPORT or profile == BotProfile.DAMAGE then
			bot.THD_SeigaProfile = profile
		elseif DotaTime() >= 0 then
			bot.THD_SeigaProfile = BotProfile.SUPPORT
		end
		return bot.THD_SeigaProfile
	end
	if marker == nil then return nil end
	if marker:GetLevel() == 2 then
		local unitName = bot.GetUnitName ~= nil and bot:GetUnitName() or nil
		-- 夜雀的标记 2 编码为早槌输出，分路和战斗均按同一定位读取。
		if unitName == "npc_dota_hero_night_stalker" then return BotProfile.DAMAGE_SPELL end
		-- 兼容旧法系标记2；新局法系辅助统一使用support标记3。
		if unitName == "npc_dota_hero_spectre" then return BotProfile.SUPPORT end
	end
	return profilesByLevel[marker:GetLevel()]
end

function BotProfile.GetProfileOrDefault(bot, defaultProfile)
	return BotProfile.GetProfile(bot) or defaultProfile or BotProfile.DAMAGE
end

function BotProfile.IsDamage(bot)
	return BotProfile.GetProfile(bot) == BotProfile.DAMAGE
end

function BotProfile.IsFrontline(bot)
	return BotProfile.GetProfile(bot) == BotProfile.FRONTLINE
end

function BotProfile.IsSupport(bot)
	return BotProfile.GetProfile(bot) == BotProfile.SUPPORT
end

function BotProfile.SelectByProfile(bot, valuesByProfile, defaultProfile)
	if type(valuesByProfile) ~= "table" then return nil, BotProfile.GetProfile(bot) end
	local profile = BotProfile.GetProfileOrDefault(bot, defaultProfile)
	return valuesByProfile[profile] or valuesByProfile[defaultProfile], profile
end

return BotProfile
