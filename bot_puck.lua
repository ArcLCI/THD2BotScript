require(GetScriptDirectory()..'/bot_generic')
function MinionThink(unit)
    -- 旗帜是不可移动的阵地锚点，不向它发通用召唤物订单。
    if unit==nil or unit:IsNull() or unit:GetUnitName()=='npc_thdots_unit_ran01_flag' then return end
    THD2MinionThink(unit)
end
