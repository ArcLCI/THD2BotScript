-- 由唯一机制登记表生成；这里只保留覆盖信息，公式由原生服务执行。
return {
    version="CEM1",
    sha="2a971917e3d90341745abf12dea9ce7b81a82776412240d74b78974b09339b2e",
    models={
        ["ability_thdots_sunny02"]={route="single_cast",coverage="modeled",omissions=""},
        ["ability_thdots_momiji03"]={route="single_cast",coverage="modeled",omissions=""},
        ["ability_thdots_iku03"]={route="attack_addon",coverage="partial",omissions="first_target_base_only;Iku01_light;talent;electrified_chance;bounce_targets;unverified_no_inflictor_amplification"},
        ["ability_thdots_medicine01"]={route="deferred",coverage="deferred",omissions="refreshing_dot_requires_window_model"},
        ["ability_thdots_ikuEx"]={route="deferred",coverage="deferred",omissions="upgrade_damage_type_and_talent_not_registered"},
    },
}
