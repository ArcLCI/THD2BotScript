local Config = require(GetScriptDirectory()..'/THDFuncLib/heroes/tei/tei_config')
local Action = require(GetScriptDirectory()..'/THDFuncLib/heroes/tei/tei_turn_w_action')
local M = {}
local installed = false

function M.Install(bot)
	if installed or bot == nil or bot ~= GetBot() or bot:IsNull() or bot:GetTeam() ~= GetTeam()
	or bot:GetUnitName() ~= 'npc_dota_hero_gyrocopter' or bot:IsIllusion() then return end
	installed = true
	print(string.format('[BOT][TeiTurnWManual] event=loaded enabled=%s player=%d controller=%d',
		tostring(Config.TURN_W_MANUAL_ENABLED),bot:GetPlayerID(),Config.TURN_W_MANUAL_CONTROLLER_PLAYER_ID))
	if not Config.TURN_W_MANUAL_ENABLED then return end
	-- 2019 Bot API 的聊天回调；只消费配置中的人类控制者发给本体的一次请求。
	InstallChatCallback(function(message)
		if not Config.TURN_W_MANUAL_ENABLED or message == nil
		or message.player_id ~= Config.TURN_W_MANUAL_CONTROLLER_PLAYER_ID or IsPlayerBot(message.player_id)
		or type(message.string) ~= 'string' then return end
		local player, mode, value = message.string:match('^%-tei_w%s+(%d+)%s+(%a+)%s*([%+%-]?[%d%.]*)%s*$')
		if tonumber(player) ~= bot:GetPlayerID() then return end
		local accepted, result
		if mode == 'cancel' and value == '' then accepted,result = Action.Cancel(bot)
		elseif mode == 'abs' or mode == 'rel' then
			local angle = tonumber(value)
			if angle == nil then accepted,result = false,'invalid_angle'
			else
				-- 相对角度只在收到指令时换算一次，后续回调不得追着当前朝向累加。
				accepted,result = Action.StartFacing(bot,mode == 'rel' and bot:GetFacing()+angle or angle)
			end
		else accepted,result = false,'use_abs_rel_or_cancel' end
		print(string.format('[BOT][TeiTurnWManual] event=request player=%d controller=%d mode=%s value=%s accepted=%s result=%s time=%.3f',
			bot:GetPlayerID(),message.player_id,tostring(mode),tostring(value),tostring(accepted),tostring(result),DotaTime()))
	end)
end

return M
