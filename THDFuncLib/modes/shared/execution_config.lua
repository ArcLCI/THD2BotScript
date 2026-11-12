-- 原生推进常驻；可独立关闭事实采样或普通任务避让。
local C = {
	NATIVE_PROGRESS_ENABLED=true, NATIVE_PROGRESS_AVOID_INTERRUPTS=true,
	NATIVE_PROGRESS_SAMPLE_INTERVAL=0.5, NATIVE_PROGRESS_FRESH_SECONDS=2,
	NATIVE_PUSH_THD_PROTECTION = true, -- 只否决已确认的THD保护目标，其余返回原生评分。
	ENABLED = true, ROAM = true,
	CUSTOM_DEFEND_ENABLED = true, -- 自定义防守总开关；关闭后不注册三路回调，也不提供旧防线/告警/站位交接。
	DEFEND_V2 = true, DEFEND_TEAM = nil, -- V2子流程保留；仅总开关开启时使用，nil表示双方。
	DEBUG = false, RUN_ID = 'DEFEND-BUILDING-R21-PROD-20261030',
	PROGRESS_VALUE_SECONDS=2, PROGRESS_VALUE_BONUS=0.04, PROGRESS_VALUE_CAP=0.92,
	LEAVE_PROGRESS_COST=0.15, ORDINARY_DEFEND_CREEPS_CAP=0.62, ORDINARY_DEFEND_HEROES_CAP=0.88,
	CROSS_LANE_PROGRESS_COST=0.10, RESOURCE_RETURN_DESIRE=0.18,
	RUNE_RESUME_SECONDS=2,
	MAP_RESOURCES_ENABLED=true, MAP_RESOURCE_OBSERVATION_TTL=2.5,
	LOTUS_DESIRE=0.30, LOTUS_MAX_DISTANCE=2500, LOTUS_TASK_SECONDS=15,
	LOTUS_NEAR_DESIRE=0.72, LOTUS_CLAIM_DESIRE=0.97, LOTUS_MAX_CLAIMS=2,
	GAP_SECONDS=1.0, PLAN_INTERVAL = 0.75, CANDIDATE_TTL = 1.0, LOG_INTERVAL = 2.0,
}
function C.RoamEnabled() return C.ENABLED and C.ROAM end
function C.DefendEnabled(bot)
	-- 限队时绑定玩家原始阵营；生产不设限队，临时改实体队伍不改变归属。
	return C.CUSTOM_DEFEND_ENABLED ~= false and C.ENABLED and C.DEFEND_V2 and (C.DEFEND_TEAM == nil or GetTeamForPlayer(bot:GetPlayerID()) == C.DEFEND_TEAM)
end
-- 评估身份只用于日志关联；不向决策层传递游戏侧全局事实。
local EvaluationBuild=require(GetScriptDirectory()..'/THDFuncLib/acceptance_build')
if string.find(EvaluationBuild.BUILD_ID or '', '^THD%-EVAL%-') then C.RUN_ID=EvaluationBuild.RUN_ID end
return C
