-- A路线普通六格与有条件的后期升级；原版槽位决定同一套技能和采购。
return {
    ["npc_dota_hero_kunkka"] = {
        folder="minamitsu", profile="damage",
        purchase={"item_broom","item_wanbaochui","item_wind_amulet","item_recipe_horse_green","item_cirno_claymore","item_anchor","item_dragon_star","item_recipe_wanbaochui2","item_loneliness","item_laevateinn"},
    },
    ["npc_dota_hero_sniper"] = {
        folder="utsuho", profile="damage",
        purchase={"item_broom","item_third_eyes","item_wanbaochui","item_recipe_gap_creator","item_jeweled_branch","item_dragon_star","item_bagua","item_recipe_wanbaochui2","item_nuclear_stick","item_hakurei_amulet"},
        sellBefore={item_bagua="item_third_eyes"},
        late={"item_horse_king","item_wanmeitiaoyuezhuangzhi"},
        -- 两套都在万宝槌后用开局扫把合隙间，全肉接八辐法轮。
        frontline={
            folder="utsuho", profile="frontline",
            purchase={"item_broom","item_third_eyes","item_wanbaochui","item_recipe_gap_creator","item_esdw","item_flower_umbrella","item_loneliness","item_recipe_wanbaochui2","item_green_dam","item_hakurei_amulet"},
            sellBefore={item_loneliness="item_third_eyes"},
            assemblyAfter={item_recipe_umbrella="item_umbrella",item_recipe_ghost_balloon="item_ghost_balloon",item_recipe_flower_umbrella="item_flower_umbrella"},
        },
    },
    ["npc_dota_hero_obsidian_destroyer"] = {
        folder="yukari", profile="support",
        purchase={"item_broom","item_qijizhixing","item_pocket_watch","item_recipe_gap_creator","item_hakurei_amulet","item_nuclear_stick","item_green_dam"},
        late={"item_horse_king","item_wanmeitiaoyuezhuangzhi"},
    },
    ["npc_dota_hero_visage"] = {
        folder="margatroid", profile="support",
        purchase={"item_broom","item_flower_umbrella","item_wanbaochui","item_recipe_gap_creator","item_nuclear_stick","item_hakurei_amulet","item_recipe_wanbaochui2","item_darkred_umbrella","item_bone_flute"},
        late={"item_horse_king","item_wanmeitiaoyuezhuangzhi"},
    },
    ["npc_dota_hero_lycan"] = {
        folder="kagerou", profile="damage",
        purchase={"item_broom","item_naginata","item_wind_amulet","item_recipe_horse_green","item_hoshiguma_cup","item_wanbaochui","item_cirno_claymore","item_hakurei_amulet","item_recipe_wanbaochui2","item_camera","item_laevateinn"},
        late={"item_recipe_trinity"},
    },
    ["npc_dota_hero_void_spirit"] = {
        folder="keine", profile="frontline",
        purchase={"item_broom","item_ghost_balloon","item_hakurei_ticket","item_wind_amulet","item_recipe_horse_red","item_loneliness","item_umbrella","item_violin","item_recipe_flower_umbrella","item_nuclear_stick","item_green_dam"},
    },
    ["npc_dota_hero_riki"] = {
        folder="kogasa", profile="damage",
        purchase={"item_broom","item_wind_amulet","item_recipe_horse_green","item_luna_chip","item_cirno_claymore","item_bird","item_recipe_cishidaishouji","item_frozen_frog","item_dragon_star","item_hakurei_amulet"},
    },
    ["npc_dota_hero_winter_wyvern"] = {
        folder="letty", profile="support",
        purchase={"item_broom","item_tentacle","item_darkred_umbrella","item_shanbibu","item_nuclear_stick","item_dragon_star","item_recipe_gap_creator"},
        late={"item_eyunzhifu","item_recipe_morenjingjuan"},
    },
    ["npc_dota_hero_phantom_assassin"] = {
        folder="nue", profile="damage",
        -- 共享配方会将火箭连续升到五级；完成后只决定一次后续装备的先后。
        choicePrefix=2,
        -- 龙星后用万宝槌加强团战 W，补永久槌卷轴腾出格子，再合八卦炉。
        purchase={"item_broom","item_rocket","item_yukkuri_stick","item_recipe_gap_creator","item_darkred_umbrella","item_dragon_star","item_wanbaochui","item_recipe_wanbaochui2","item_bagua"},
        late={"item_horse_king","item_wanmeitiaoyuezhuangzhi"},
        damage_spell={
            folder="nue", profile="damage_spell",
            purchase={"item_broom","item_wanbaochui","item_moon_bow","item_bagua","item_recipe_gap_creator","item_nuclear_stick","item_recipe_wanbaochui2","item_hakurei_amulet","item_pomojinlingli"},
            late={"item_horse_king","item_wanmeitiaoyuezhuangzhi"},
        },
    },
    ["npc_dota_hero_pugna"] = {
        folder="parsee", profile="damage",
        purchase={"item_broom","item_tentacle","item_darkred_umbrella","item_yukkuri_stick","item_hakurei_amulet","item_nuclear_stick","item_wind_amulet","item_recipe_horse_red"},
        late={"item_eyunzhifu","item_recipe_morenjingjuan"},
    },
    ["npc_dota_hero_abyssal_underlord"] = {
        folder="rin", profile="frontline",
        purchase={"item_broom","item_darkred_umbrella","item_recipe_gap_creator","item_jeweled_branch","item_dragon_star","item_third_eyes","item_nuclear_stick"},
        late={"item_horse_king","item_wanmeitiaoyuezhuangzhi"},
    },
    ["npc_dota_hero_rubick"] = {
        folder="satori", profile="support",
        purchase={"item_broom","item_flower_umbrella","item_pocket_watch","item_recipe_gap_creator","item_green_dam","item_hakurei_ticket","item_bone_flute"},
        late={"item_horse_king","item_wanmeitiaoyuezhuangzhi"},
    },
    ["npc_dota_hero_bane"] = {
        folder="shinki", profile="damage",
        purchase={"item_broom","item_jeweled_branch","item_wind_amulet","item_recipe_horse_red","item_darkred_umbrella","item_frozen_frog","item_loneliness","item_bagua"},
    },
    ["npc_dota_hero_skywrath_mage"] = {
        folder="sumireko", profile="damage",
        purchase={"item_broom","item_tentacle","item_bagua","item_recipe_gap_creator","item_pomojinlingli","item_dragon_star","item_moon_bow"},
        late={"item_horse_king","item_wanmeitiaoyuezhuangzhi"},
    },
    ["npc_dota_hero_oracle"] = {
        folder="toyohime", profile="support",
        purchase={"item_broom","item_green_dam","item_jeweled_branch","item_qijizhixing","item_hakurei_amulet","item_nuclear_stick","item_recipe_gap_creator"},
        late={"item_horse_king","item_wanmeitiaoyuezhuangzhi"},
    },
    ["npc_dota_hero_broodmother"] = {
        folder="yamame", profile="frontline",
        purchase={"item_broom","item_glutton_spork","item_wanbaochui","item_cirno_claymore","item_wind_amulet","item_recipe_horse_red","item_dragon_star","item_loneliness","item_recipe_wanbaochui2","item_smash_stick"},
        late={"item_recipe_trinity"},
    },
    ["npc_dota_hero_sven"] = {
        folder="yorihime", profile="support",
        purchase={"item_broom","item_wind_amulet","item_recipe_horse_red","item_god_hand","item_qijizhixing","item_god_hand","item_recipe_loneliness","item_flower_umbrella","item_bone_flute","item_hakurei_amulet"},
        -- 制作书可能与材料分处英雄、储藏栏和信使；见到对应成装后才买下一组。
        assemblyAfter={
            item_recipe_umbrella="item_umbrella", item_recipe_ghost_balloon="item_ghost_balloon",
            item_recipe_flower_umbrella="item_flower_umbrella", item_recipe_mushroom_kebab="item_mushroom_kebab",
            item_recipe_mystia_wings="item_mystia_wings", item_recipe_bone_flute="item_bone_flute",
        },
    },
}
