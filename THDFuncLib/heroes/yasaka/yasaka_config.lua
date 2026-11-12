-- 神奈子R1.5.5双路线阈值；定位、购买和战斗只读取同一锁定结果。
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local C={
    REVISION='R1.5.5', SLOT='npc_dota_hero_zuus',
    Q='ability_thdots_yasaka01', W='ability_thdots_yasaka02', E='ability_thdots_yasaka03',
    R='ability_thdots_yasaka04_release', QUIT='ability_thdots_yasaka04_quit',
    AQ='ability_thdots_yasaka41', AW='ability_thdots_yasaka42', AE='ability_thdots_yasaka43',
    ARENA='modifier_thdots_yasaka04_buff', RAIN='modifier_thdots_yasaka43_aura',
    SCAN_INTERVAL=0.2, ARENA_RADIUS=520, NO_VALUE_SECONDS=2, REOPEN_SECONDS=3,
    CAST_MARGIN=0.35, STABLE_SECONDS=0.8, FIGHT_SECONDS=0.6, ATTACK_DRIFT=32,
    TOWER_RISK_SECONDS=2.5,
    OPEN_HEALTH=0.55, EMERGENCY_HEALTH=0.40, RAIN_DONE_HEALTH=0.90, RAIN_DONE_SECONDS=1,
    SUPPORT_RAIN_SINGLE=0.70, SUPPORT_RAIN_GROUP=0.85,
    DAMAGE_RAIN_SINGLE=0.40, DAMAGE_RAIN_GROUP=0.60,
    ARENA_DESIRE=0.98, CAST_DESIRE=1.01,
    OBJECTIVE_RADIUS=1050, OBJECTIVE_CENTER_RANGE=650, OBJECTIVE_MEMORY=2, OBJECTIVE_STEP=240, OBJECTIVE_STEP_SECONDS=0.85,
    OBJECTIVE_STEPS=2, OBJECTIVE_RESERVE=0.30, OBJECTIVE_LOST_SECONDS=0.65,
    OBJECTIVE_ESCAPE_RANGE=1200, OBJECTIVE_ESCAPE_SECONDS=4,
}
function C.GetProfile(bot)
    if bot.THD_YasakaProfile then return bot.THD_YasakaProfile end
    local profile=Profile.GetProfile(bot)
    if profile=='support' or profile=='damage' then bot.THD_YasakaProfile=profile
    elseif DotaTime()>=0 then bot.THD_YasakaProfile='support' end
    return bot.THD_YasakaProfile
end
return C
