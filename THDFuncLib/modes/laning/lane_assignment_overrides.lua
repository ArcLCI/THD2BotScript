-- 此表只保存 THD 特例；未列出的分数继续使用 hero.txt 自动生成值。
-- scores 在通用 profile 增量之后覆盖，profiles 则在英雄 scores 之后按实际 profile 覆盖。
--[[
return {
	["npc_dota_hero_lina"] = {
		scores = {mid = 20},
		profiles = {
			support = {hard_support = 24},
		},
	},
}
]]
return {
	["npc_dota_hero_dark_willow"] = {
		-- 固定辅助；标记未到达也不沿用原版槽位或旧核心先验。
		scores = {safe_core=0, mid=0, off_core=4, soft_support=24, hard_support=28},
	},
	["npc_dota_hero_viper"] = {
		-- 默认五号辅助，前排三号；只覆盖岗位先验，不抢团队分路所有权。
		scores = {safe_core=0, mid=0, off_core=8, soft_support=22, hard_support=28},
		profiles = {
			support = {safe_core=0, mid=0, off_core=8, soft_support=22, hard_support=28},
			frontline = {safe_core=0, mid=0, off_core=28, soft_support=12, hard_support=4},
		},
	},
	["npc_dota_hero_lich"] = {
		-- 小恶魔固定中路法术核心；标记未到达时使用同一先验，最终分路仍归团队分配器。
		scores = {mid=26, safe_core=18, off_core=5, soft_support=2, hard_support=0},
	},
	["npc_dota_hero_storm_spirit"] = {
		-- 映姬单一持续输出，一号位优先、中路次选；最终分路仍归团队分配器。
		scores = {safe_core=26, mid=16, off_core=6, soft_support=3, hard_support=1},
	},
	["npc_dota_hero_warlock"] = {
		-- 标记尚未到达先用默认前排；实际岗位仍由团队分路器决定。
		scores = {off_core=28, soft_support=10, safe_core=8, mid=3, hard_support=1},
		profiles = {
			frontline = {off_core=28, soft_support=10, safe_core=8, mid=3, hard_support=1},
			damage = {mid=26, off_core=18, safe_core=12, soft_support=4, hard_support=1},
		},
	},
	["npc_dota_hero_nyx_assassin"] = {
		-- 单一输出：标记尚未到达时也使用同一先验，团队分配器持有最终分路。
		scores = {safe_core=22, mid=20, off_core=8, soft_support=3, hard_support=1},
	},
	["npc_dota_hero_necrolyte"] = {
		-- 幽幽子只有输出路线；marker未到达也不沿用旧辅助先验。
		scores = {mid=22, off_core=19, safe_core=10, soft_support=5, hard_support=2},
	},
	["npc_dota_hero_queenofpain"] = {
		-- 只覆盖探女的先验，最终分路仍由团队分配器决定。
		profiles = {
			damage = {mid=22, safe_core=20, off_core=6, soft_support=4, hard_support=1},
			support = {mid=3, safe_core=2, off_core=2, soft_support=22, hard_support=18},
		},
	},
	["npc_dota_hero_bristleback"] = {
		-- 华扇单一前排先验；不强行覆盖团队最终分路。
		profiles = {
			frontline = {off_core=22, safe_core=8, soft_support=6, mid=3, hard_support=1},
		},
	},
}
