
local Illusion = dofile(GetScriptDirectory()..'/thd2_illusion')
local npcBot = GetBot()

local function IsNullMinion(hMinionUnit)
	if hMinionUnit == nil then return true end
	if hMinionUnit.IsNull == nil then return false end
	local ok, result = pcall(function() return hMinionUnit:IsNull() end)
	return ok and result == true
end

local function IsLiveMinion(hMinionUnit)
	if IsNullMinion(hMinionUnit) then return false end
	if hMinionUnit.IsAlive ~= nil then
		local ok, alive = pcall(function() return hMinionUnit:IsAlive() end)
		if not ok or alive ~= true then return false end
	end
	return true
end

function THD2MinionThink( hMinionUnit )
	if not IsLiveMinion(hMinionUnit) then return end
	Illusion.IllusionThink(npcBot, hMinionUnit)
	Illusion.DemonThink(npcBot, hMinionUnit)
end

function THD2DemonThink( hMinionUnit )
	if not IsLiveMinion(hMinionUnit) then return end
	Illusion.DemonThink(npcBot, hMinionUnit)
end
