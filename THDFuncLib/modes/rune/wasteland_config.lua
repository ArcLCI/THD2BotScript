-- Wasteland群内打法特调；关闭总开关后仍保留通用Bot策略。
local C = {
	ENABLED = true,
	OPENING_LOWER_RIVER_DEFENSE = true, -- 防范开局多人直奔下河道提前埋伏。
	OPENING_MID_CHASE_DEFENSE = true, -- 中路开局允许就地还击，限制被玩家诱导追出等待区。
}

function C.UseOpeningLowerRiverDefense()
	return C.ENABLED and C.OPENING_LOWER_RIVER_DEFENSE
end

function C.UseOpeningMidChaseDefense()
	return C.ENABLED and C.OPENING_MID_CHASE_DEFENSE
end

return C
