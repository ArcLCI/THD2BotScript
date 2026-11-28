# Bot 库目录

`THDFuncLib` 按“通用基础库、模式职责、英雄专属实现”分类。Dota 要求的 `mode_*_generic.lua`、`ability_item_usage_*.lua`、`item_purchase_*.lua` 等入口仍放在 Bot 脚本根目录。

```text
THDFuncLib/
├── modes/
│   ├── push/       推线、建筑接近、塔伤预算与推进进度
│   ├── defend/     守线与回防
│   ├── roam/       游走、Gank、辅助任务路由与执行
│   ├── retreat/    撤退判断、逃生能力资料与原生TP入口
│   ├── laning/     分路分配、基础兵线、局部后备任务及诊断
│   ├── evasive/    技能避让、路径几何、危险区及原生路径发布
│   ├── rune/       开局符点路线、交战、观察与开局特调配置
│   └── shared/     跨模式执行契约、战略、地图资源与模式诊断
├── heroes/         以游戏侧canonical目录标识归属；完整列表见下表
└── 通用基础库       根目录26个Lua，按下表职责维护
```

## 通用基础库

根目录库为多个英雄、模式或技能/物品入口提供基础服务。它们没有单一模式或英雄所有权，保留一个共享实现；不能仅因“多人共用”就全部放入 `modes/shared`。

| 职责 | 文件 |
| --- | --- |
| 原有基础能力、配置和动作/库存服务（9） | `thd_func.lua`、`utils.lua`、`action_intent.lua`、`combat_power.lua`、`consumable_inventory.lua`、`bot_profile.lua`、`bot_diagnostics_config.lua`、`aba_site.lua`、`thd_ward_util.lua` |
| 通用感知、控制、选点和预测（5） | `control_advice.lua`、`self_control_flight.lua`、`hero_aoe.lua`、`movement_prediction.lua`、`illusion.lua` |
| 装备决策与库存/动作生命周期（6） | `backpack_guard.lua`、`neutral_items.lua`、`neutral_lifecycle.lua`、`item_counterplay.lua`、`item_counterplay_entry.lua`、`item_rescue.lua` |
| TP目标、角色落点、本次读条与短观察 | `teleport.lua`、`teleport_engagement.lua`、`teleport_observation.lua` |
| 跨英雄机制先验（1） | `hero_counterplay_traits.lua` |
| 跨技能、物品和模式入口的运行观察（5） | `acceptance_build.lua`、`acceptance_observer.lua`、`control_trace.lua`、`item_counterplay_trace.lua`、`motion_cast_trace.lua` |

`modes/shared` 的公共依赖具有模式执行与策略语义，例如任务契约、战略阶段、资源任务和模式候选观察。英雄脚本可以引用这些模块，不需要复制到英雄目录。根目录的通用控制、装备、预测和跨入口观察服务继续保持独立于某个模式。

`thd_ward_util.lua` 及根 AGENTS.md 指定的其他待复核Lua仍按原路径保留；本次目录整理不做删除或行为调整。

## 模式归属

- `modes/evasive/native_skill_path.lua` 随避让入口与危险区查询共用，负责原生技能避让路径发布。
- 天辉保留按分路争符，`modes/rune/wasteland_config.lua` 控制下河道防埋伏和中路防诱追。夜魇全队从己方遗迹读取游戏侧 `bot_wards.lua` 发布的开局符点，在 `opening_rune.lua` 中集结、接敌和就近拾取。首抢河道散团后，按回线绕路距离至多派两名 Bot 各查一次己方赏金和另一河道，补查到 0:45 截止。
- 模式专属实现归入对应目录；共享模式任务/策略归入 `modes/shared`，不在根目录或不同模式目录维护重复实现。

## 英雄归属

英雄目录采用游戏侧 `scripts/npc/heroes/<名称>/` 的canonical标识。原版槽位只用于查找 Bot 入口，不决定英雄行为。下表依据当前游戏 `hero.txt` 的顶层ID与 `override_hero` 核对，保留ID实际大小写。

| 目录 | 游戏英雄标识 | Bot 槽位 |
| --- | --- | --- |
| `daiyousei` | `npc_dota_hero_daiyousei` | `nyx_assassin` |
| `ellen` | `npc_dota_hero_ellen` | `arc_warden` |
| `flandre` | `npc_dota_hero_flandre` | `naga_siren` |
| `hina` | `npc_dota_hero_hina` | `witch_doctor` |
| `kasen` | `npc_dota_hero_kasen` | `bristleback` |
| `koakuma` | `npc_dota_hero_koakuma` | `lich` |
| `larva` | `npc_dota_hero_larva` | `dark_willow` |
| `lilywhite` | `npc_dota_hero_lily` | `leshrac` |
| `medicine` | `npc_dota_hero_medicine` | `viper` |
| `mokou` | `npc_dota_hero_Mokou` | `chaos_knight` |
| `nitori` | `npc_dota_hero_nitori` | `spectre` |
| `ran` | `npc_dota_hero_ran` | `puck` |
| `remilia` | `npc_dota_hero_remilia` | `warlock` |
| `sagume` | `npc_dota_hero_sagume` | `queenofpain` |
| `shikieiki` | `npc_dota_hero_shikieiki` | `storm_spirit` |
| `sunny` | `npc_dota_hero_sunny` | `rattletrap` |
| `tei` | `npc_dota_hero_tei` | `gyrocopter` |
| `youmu` | `npc_dota_hero_youmu` | `juggernaut` |
| `yumemi` | `npc_dota_hero_yumemi` | `tinker` |
| `yuuka` | `npc_dota_hero_yuuka` | `venomancer` |
| `yuyuko` | `npc_dota_hero_yuyuko` | `necrolyte` |

`koakuma_position.lua` 属于小恶魔专用状态/站位服务，放在 `heroes/koakuma/`；即使由游走执行器调用，也不把它误归为所有英雄的通用站位逻辑。

## 引用约定

保留原文件名、导出接口、状态字段、provider键及原生桥名称，只更新真实加载路径。例如：

```lua
local Tasks = require(GetScriptDirectory() .. '/THDFuncLib/modes/shared/mode_task')
local BuildingAccess = require(GetScriptDirectory() .. '/THDFuncLib/modes/push/building_access')
local Kasen = require(GetScriptDirectory() .. '/THDFuncLib/heroes/kasen/kasen_state')
local KoakumaPosition = require(GetScriptDirectory() .. '/THDFuncLib/heroes/koakuma/koakuma_position')
```

当前 `modes/push` 没有 `aba_push.lua`，不要为了兼容旧文档示例新增空代理模块。

移动模块时同步所有 `require`、`pcall(require, ...)`、`dofile` 等实际加载者。同一个有状态模块只保留一个位置与同一个加载键，不同时保留旧路径副本或代理，以免形成两份状态。

历史审计/验收记录里的旧路径代表当时的源码位置，不自动改写历史证据或验收状态。项目不创建、维护或运行自动化/unit/mock/回归测试；语法和引用核对是静态证据，不代替用户在Dota中的行为验收。阶段性整理清单与核对记录放在工作区外归档，必要入口见根 `ARCHIVE_INDEX.json`。
