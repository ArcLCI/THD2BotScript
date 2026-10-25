-- 全英雄装备对策先验；每项由真实 hero.txt 与技能 KV/Lua 逐个核对。
-- 数值是静态优先级，不代表当前技能可用；条件/证据见同名 txt 与 sources.json。
-- 原版槽位只作身份映射，保留实际自定义名（包括 lyrica）作为别名。
local entries = {
	{slot='npc_dota_hero_slark', custom='npc_dota_hero_Aya', spell=0.6, mobility=1}, -- aya
	{slot='npc_dota_hero_dark_seer', custom='npc_dota_hero_Byakuren', spell=0.8, mobility=0.75}, -- byakuren
	{slot='npc_dota_hero_terrorblade', custom='npc_dota_hero_cheng', spell=0.6, mobility=1}, -- chen
	{slot='npc_dota_hero_luna', custom='npc_dota_hero_child', spell=0.6, mobility=0}, -- child
	{slot='npc_dota_hero_axe', custom='npc_dota_hero_cirno', spell=1, mobility=0.25}, -- cirno
	{slot='npc_dota_hero_doom_bringer', custom='npc_dota_hero_clown', spell=1, mobility=0}, -- clown
	{slot='npc_dota_hero_nyx_assassin', custom='npc_dota_hero_daiyousei', spell=0.8, mobility=1}, -- daiyousei
	{slot='npc_dota_hero_silencer', custom='npc_dota_hero_eirin', spell=1, mobility=0.25}, -- eirin
	{slot='npc_dota_hero_arc_warden', custom='npc_dota_hero_ellen', spell=1, mobility=0}, -- ellen
	{slot='npc_dota_hero_naga_siren', custom='npc_dota_hero_flandre', spell=0.4, mobility=0.5}, -- flandre
	{slot='npc_dota_hero_vengefulspirit', custom='npc_dota_hero_hatate', spell=0.6, mobility=1}, -- hatate
	{slot='npc_dota_hero_witch_doctor', custom='npc_dota_hero_hina', spell=1, mobility=0.5}, -- hina
	{slot='npc_dota_hero_razor', custom='npc_dota_hero_iku', spell=0.6, mobility=0.25}, -- iku
	{slot='npc_dota_hero_meepo', custom='npc_dota_hero_Jyoon', spell=0.6, mobility=0.25}, -- jyoon
	{slot='npc_dota_hero_lycan', custom='npc_dota_hero_kagerou', spell=0.8, mobility=1}, -- kagerou
	{slot='npc_dota_hero_furion', custom='npc_dota_hero_kaguya', spell=0.8, mobility=0}, -- kaguya
	{slot='npc_dota_hero_bristleback', custom='npc_dota_hero_kasen', spell=0.8, mobility=0.25}, -- kasen
	{slot='npc_dota_hero_void_spirit', custom='npc_dota_hero_keine', spell=0.8, mobility=1}, -- keine
	{slot='npc_dota_hero_omniknight', custom='npc_dota_hero_kisume', spell=0.8, mobility=0.75}, -- kisume
	{slot='npc_dota_hero_lich', custom='npc_dota_hero_koakuma', spell=1, mobility=0}, -- koakuma
	{slot='npc_dota_hero_riki', custom='npc_dota_hero_kogasa', spell=0.8, mobility=0.25}, -- kogasa
	{slot='npc_dota_hero_drow_ranger', custom='npc_dota_hero_koishi', spell=0.4, mobility=0.5}, -- koishi
	{slot='npc_dota_hero_legion_commander', custom='npc_dota_hero_kokoro', spell=0.8, mobility=1}, -- kokoro
	{slot='npc_dota_hero_elder_titan', custom='npc_dota_hero_komachi', spell=0.6, mobility=1}, -- komachi
	{slot='npc_dota_hero_dark_willow', custom='npc_dota_hero_larva', spell=0.8, mobility=1}, -- larva
	{slot='npc_dota_hero_winter_wyvern', custom='npc_dota_hero_letty', spell=1, mobility=0}, -- letty
	{slot='npc_dota_hero_leshrac', custom='npc_dota_hero_lily', spell=1, mobility=0}, -- lilywhite
	{slot='npc_dota_hero_dazzle', custom='npc_dota_hero_Lunasa', spell=0.8, mobility=0}, -- lunasa
	{slot='npc_dota_hero_weaver', custom='lyrica', spell=0.8, mobility=1}, -- lyrica
	{slot='npc_dota_hero_visage', custom='npc_dota_hero_Margatroid', spell=1, mobility=0.5}, -- margatroid
	{slot='npc_dota_hero_crystal_maiden', custom='npc_dota_hero_marisa', spell=1, mobility=1}, -- marisa
	{slot='npc_dota_hero_viper', custom='npc_dota_hero_medicine', spell=1, mobility=0}, -- medicine
	{slot='npc_dota_hero_dragon_knight', custom='npc_dota_hero_meirin', spell=0.8, mobility=1}, -- meirin
	{slot='npc_dota_hero_earth_spirit', custom='npc_dota_hero_merlin', spell=0.8, mobility=0.25}, -- merlin
	{slot='npc_dota_hero_dawnbreaker', custom='npc_dota_hero_miko', spell=0.8, mobility=1}, -- miko
	{slot='npc_dota_hero_kunkka', custom='npc_dota_hero_minamitsu', spell=0.8, mobility=0.5}, -- minamitsu
	{slot='npc_dota_hero_huskar', custom='npc_dota_hero_Minoriko', spell=1, mobility=0}, -- minoriko
	{slot='npc_dota_hero_undying', custom='npc_dota_hero_miyako', spell=0.4, mobility=0.75}, -- miyako
	{slot='npc_dota_hero_chaos_knight', custom='npc_dota_hero_Mokou', spell=0.6, mobility=1}, -- mokou
	{slot='npc_dota_hero_bounty_hunter', custom='npc_dota_hero_momiji', spell=0.6, mobility=0.5}, -- momiji
	{slot='npc_dota_hero_night_stalker', custom='npc_dota_hero_mystia', spell=0.8, mobility=0.75}, -- mystia
	{slot='npc_dota_hero_ursa', custom='npc_dota_hero_nazrin', spell=0.6, mobility=1}, -- nazrin
	{slot='npc_dota_hero_spectre', custom='npc_dota_hero_nitori', spell=0.8, mobility=1}, -- nitori
	{slot='npc_dota_hero_phantom_assassin', custom='npc_dota_hero_nue', spell=0.8, mobility=0.75}, -- nue
	{slot='npc_dota_hero_pugna', custom='npc_dota_hero_parsee', spell=1, mobility=0.5}, -- parsee
	{slot='npc_dota_hero_invoker', custom='npc_dota_hero_patchouli', spell=1, mobility=0.5}, -- patchouli
	{slot='npc_dota_hero_puck', custom='npc_dota_hero_ran', spell=0.8, mobility=0.75}, -- ran
	{slot='npc_dota_hero_lina', custom='npc_dota_hero_reimu', spell=1, mobility=0.5}, -- reimu
	{slot='npc_dota_hero_mirana', custom='npc_dota_hero_reisen', spell=0.6, mobility=0}, -- reisen
	{slot='npc_dota_hero_phantom_lancer', custom='npc_dota_hero_Reisen_2', spell=0.6, mobility=0.75}, -- reisen02
	{slot='npc_dota_hero_warlock', custom='npc_dota_hero_remilia', spell=0.8, mobility=0.75}, -- remilia
	{slot='npc_dota_hero_marci', custom='npc_dota_hero_renko', spell=1, mobility=0.75}, -- renko
	{slot='npc_dota_hero_abyssal_underlord', custom='npc_dota_hero_rin', spell=0.8, mobility=1}, -- rin
	{slot='npc_dota_hero_life_stealer', custom='npc_dota_hero_Rumia', spell=0.4, mobility=0.5}, -- rumia
	{slot='npc_dota_hero_queenofpain', custom='npc_dota_hero_sagume', spell=0.8, mobility=1}, -- sagume
	{slot='npc_dota_hero_templar_assassin', custom='npc_dota_hero_sakuya', spell=1, mobility=1}, -- sakuya
	{slot='npc_dota_hero_lion', custom='npc_dota_hero_sanae', spell=1, mobility=0}, -- sanae
	{slot='npc_dota_hero_rubick', custom='npc_dota_hero_satori', spell=1, mobility=0.5}, -- satori
	{slot='npc_dota_hero_grimstroke', custom='npc_dota_hero_seiga', spell=0.8, mobility=0.75}, -- seiga
	{slot='npc_dota_hero_batrider', custom='npc_dota_hero_seija', spell=1, mobility=0.5}, -- seija
	{slot='npc_dota_hero_storm_spirit', custom='npc_dota_hero_shikieiki', spell=0.8, mobility=0}, -- shikieiki
	{slot='npc_dota_hero_bane', custom='npc_dota_hero_shinki', spell=1, mobility=0.25}, -- shinki
	{slot='npc_dota_hero_death_prophet', custom='npc_dota_hero_shion', spell=0.8, mobility=0.5}, -- shion
	{slot='npc_dota_hero_lone_druid', custom='npc_dota_hero_shizuha', spell=0.8, mobility=0.25}, -- shizuha
	{slot='npc_dota_hero_mars', custom='npc_dota_hero_shou', spell=0.8, mobility=0.75}, -- shou
	{slot='npc_dota_hero_chen', custom='npc_dota_hero_star', spell=1, mobility=0}, -- star
	{slot='npc_dota_hero_tidehunter', custom='npc_dota_hero_Suika', spell=0.6, mobility=0.5}, -- suika
	{slot='npc_dota_hero_skywrath_mage', custom='npc_dota_hero_sumireko', spell=1, mobility=0.75}, -- sumireko
	{slot='npc_dota_hero_rattletrap', custom='npc_dota_hero_sunny', spell=1, mobility=0.5}, -- sunny
	{slot='npc_dota_hero_ogre_magi', custom='npc_dota_hero_suwako', spell=0.8, mobility=0.5}, -- suwako
	{slot='npc_dota_hero_gyrocopter', custom='npc_dota_hero_tei', spell=0.6, mobility=0.75}, -- tei
	{slot='npc_dota_hero_earthshaker', custom='npc_dota_hero_Tensi', spell=0.6, mobility=0}, -- tensi
	{slot='npc_dota_hero_disruptor', custom='npc_dota_hero_tojiko', spell=1, mobility=0}, -- tojiko
	{slot='npc_dota_hero_oracle', custom='npc_dota_hero_toyohime', spell=1, mobility=0.75}, -- toyohime
	{slot='npc_dota_hero_sniper', custom='npc_dota_hero_utsuho', spell=1, mobility=0}, -- utsuho
	{slot='npc_dota_hero_clinkz', custom='npc_dota_hero_wriggle', spell=0.6, mobility=0.5}, -- wriggle
	{slot='npc_dota_hero_broodmother', custom='npc_dota_hero_yamame', spell=0.8, mobility=1}, -- yamame
	{slot='npc_dota_hero_zuus', custom='npc_dota_hero_Yakasa', spell=1, mobility=0}, -- yasaka
	{slot='npc_dota_hero_sven', custom='npc_dota_hero_yorihime', spell=0.8, mobility=1}, -- yorihime
	{slot='npc_dota_hero_juggernaut', custom='npc_dota_hero_youmu', spell=0.6, mobility=1}, -- youmu
	{slot='npc_dota_hero_enchantress', custom='npc_dota_hero_youmu2', spell=0.8, mobility=1}, -- youmu2
	{slot='npc_dota_hero_centaur', custom='npc_dota_hero_Yugi', spell=0.6, mobility=0}, -- yugi
	{slot='npc_dota_hero_obsidian_destroyer', custom='npc_dota_hero_yukari', spell=1, mobility=0.75}, -- yukari
	{slot='npc_dota_hero_tinker', custom='npc_dota_hero_yumemi', spell=1, mobility=1}, -- yumemi
	{slot='npc_dota_hero_venomancer', custom='npc_dota_hero_yuuka', spell=0.8, mobility=0.75}, -- yuuka
	{slot='npc_dota_hero_necrolyte', custom='npc_dota_hero_yuyuko', spell=1, mobility=0}, -- yuyuko
	{slot='npc_dota_hero_monkey_king', custom='npc_dota_hero_observer', spell=0, mobility=0}, -- 非战斗观察者
}

local Traits = {}
for _, entry in ipairs(entries) do
	local value = {spell=entry.spell, mobility=entry.mobility}
	Traits[entry.slot] = value
	Traits[entry.custom] = value
end

return Traits
