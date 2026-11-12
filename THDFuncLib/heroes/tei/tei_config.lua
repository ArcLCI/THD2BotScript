local C = {}

-- 独立转向 W 的单次手动入口，默认关闭；仅在用户手动新局验收时开启。
-- 聊天格式：-tei_w <Bot玩家ID> abs|rel <角度>，或 -tei_w <Bot玩家ID> cancel。
C.TURN_W_MANUAL_ENABLED = false
C.TURN_W_MANUAL_CONTROLLER_PLAYER_ID = 0

-- 后手切入的等待、跟进走位和跳跃任务；默认关闭，优先交给普通模式接敌输出。
-- 不影响射程内R10爆发或独立W战术调用。修改后由新局加载。
C.ENGAGEMENT_POSITIONING_ENABLED = false

-- R12仅因幡帝应用；本项和宿主NativeModePolicy.Mode同时为2才生效。
C.BURST_POLICY = {
	MODE=2, PUBLISH_INTERVAL=0.10, ESTIMATE_INTERVAL=0.25, TTL=0.35,
	WINDOW=0.60, FADE_WINDOW=0.60, CONTACT_GRACE=0.25, HANDOFF_GRACE=0.40,
	-- 已对同一射程内目标执行攻击时，允许一次固定起手余量；心跳不延长原出手期限。
	ATTACK_START_GRACE=0.25,
	OPENING_SCORE=0.20, ASSAULT_SCORE=0.45, SUSTAIN_RATIO=1.05, SUSTAIN_CONTACT=0.70,
	HEAL_CREDIT=0.75, INCOMING_MARGIN=1.15, MAX_ENEMIES=5, MAX_TOWERS=4,
	ATTACK_CEILING=1.20,
	OPENING={mul=1.10,floor=0.85,retreat=0.75},
	ASSAULT={mul=1.25,floor=1.02,retreat=0.45},
	SUSTAIN={mul=1.40,floor=1.08,retreat=0.20},
}

return C
