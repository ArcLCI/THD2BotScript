
require(GetScriptDirectory() ..  "/bot_generic")

----------------------------------------------------------------------------------------------------

function MinionThink( hMinionUnit )
	-- 原生幻象查询仅限同队，回调入口先排除无效和敌方句柄。
	if hMinionUnit == nil or hMinionUnit:IsNull() or hMinionUnit:GetTeam() ~= GetTeam() then return end

	if hMinionUnit:IsIllusion() then
        THD2MinionThink( hMinionUnit )
    end
end
