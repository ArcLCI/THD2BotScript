# THD Bot 核心

Dota 2 7.38 的 THD 自定义英雄 Bot 运行脚本。原版英雄槽位名是引擎入口标识，英雄机制以游戏仓库的实际 KV/Lua 为准。

- 根目录保留引擎约定的 `bot_*`、`ability_item_usage_*`、`item_purchase_*`、`mode_*` 和选人/共享入口。
- `THDFuncLib/` 按英雄、模式和共享职责组织功能库；`ts_libs/` 保留当前加载依赖。
- 仍被加载的观测/诊断模块属于功能代码，不能仅凭 debug/trace 名称删除。
- Tracker、物品目录、离线日志工具位于相邻 [THD_Bot_Workbench](../THD_Bot_Workbench/README.md)，不再放在核心仓库中。
- 四个无当前入引用的 Lua 按用户要求保留待复核，见根 AGENTS.md。

本仓库有独立 Git 历史。遵循根 AGENTS.md；阶段性文档、日志、一次性工具和旧交付物在阶段结束后实际移入工作区外归档。行为验收由用户手动在 Dota 中进行。
