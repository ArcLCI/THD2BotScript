-- 装备对策人工验收日志：只读观察，任何失败由调用方 pcall 隔离。
local T = {ENABLED=true, REVISION='ITEM-COUNTERPLAY-R4'}
local modifiers = {
	item_pomojinlingli='modifier_item_pomojinlingli_silence',
	item_tingshiyice='modifier_item_heavens_halberd_datadriven_disarm',
	item_morenjingjuan='modifier_item_morenjingjuan_antiblink',
	item_ghost_balloon='modifier_item_ghost_balloon_active',
	item_tuzhushen='modifier_item_tuzhushen_onspell_add',
	item_qijizhixing='none', -- 延迟治疗/驱散没有持续modifier，单独观察可见状态变化。
}
local function Read(object,method,fallback,...)
	if object==nil then return fallback end
	local args={...}
	local ok,value=pcall(function()
		if object[method]==nil then return nil end
		return object[method](object,unpack(args))
	end)
	if ok and value~=nil then return value end
	return fallback
end
local function Token(value)
	return tostring(value==nil and 'unknown' or value):gsub('%s+','_')
end
local function Ref(unit)
	if Read(unit,'IsNull',true) or not Read(unit,'CanBeSeen',false) then return 'unseen_or_invalid' end
	return Token(Read(unit,'GetPlayerID',nil))..':'..Token(Read(unit,'GetUnitName',nil))
end
local function State(bot)
	if not T.ENABLED or bot==nil or Read(bot,'IsNull',true)
		or not Read(bot,'IsHero',false) or Read(bot,'IsIllusion',true) then return nil end
	local now=DotaTime()
	-- 与其它自机观察状态一致，挂在Bot上，让模式与技能作用域共享同一批待结算订单。
	local s=bot.THD_ItemCounterplayTrace
	if s==nil or s.revision~=T.REVISION or now<s.last then
		s={revision=T.REVISION,last=now, decisions={}, pending={}, completed={}, overflow=0, selection={}, entries={}, entryNext={}, sequence=0, dropped=0}
		bot.THD_ItemCounterplayTrace=s
	end
	s.last=now
	return s,now
end
local function Emit(bot,s,now,event,fields)
	local second=math.floor(now)
	if s.second~=second then s.second,s.count=second,0 end
	-- 每个真实 Bot 总计至多四行/游戏秒；不建立逐帧输出。
	if s.count>=4 then s.dropped=s.dropped+1;return false end
	s.count=s.count+1
	local text='[BOT][ItemCounterplay] revision='..T.REVISION..' event='..event
		..' time='..string.format('%.2f',now)..' pid='..Token(Read(bot,'GetPlayerID',nil))
		..' hero='..Token(Read(bot,'GetUnitName',nil))..' dropped='..s.dropped
	local keys={}
	for key in pairs(fields or {}) do keys[#keys+1]=key end
	table.sort(keys)
	for _,key in ipairs(keys) do text=text..' '..key..'='..Token(fields[key]) end
	print(text)
	s.dropped=0
	return true
end
local function Parts(detail)
	local values={}
	for _,key in ipairs({'base','prior','pressure','attack','pursuit','melee','preferred','casting','interrupt','retreat','mana_advantage','heal','shield','cleanse','coverage','physical','magic'}) do
		if detail and detail[key]~=nil then values[#values+1]=key..':'..string.format('%.1f',detail[key]) end
	end
	return #values>0 and table.concat(values,',') or 'none'
end
local function Counts(rejected)
	local keys,values={},{}
	for key in pairs(rejected or {}) do keys[#keys+1]=key end
	table.sort(keys)
	for _,key in ipairs(keys) do values[#values+1]=key..':'..rejected[key] end
	return #values>0 and table.concat(values,',') or 'none'
end
function T.Decision(bot,item,current,best,runner,rejected,range)
	local name=Read(item,'GetName','')
	if not modifiers[name] then return end
	local s,now=State(bot);if not s then return end
	local chosen=best and Ref(best.target) or 'none'
	local second=runner and Ref(runner.target) or 'none'
	local reason=best and best.reason or 'no_target'
	local skips=Counts(rejected)
	local signature=chosen..'|'..second..'|'..reason..'|'..skips
		..'|'..tostring(best and math.floor(best.score/20) or -1)
	s.selection[name]={at=now,target=best and best.target,reason=reason,score=best and best.score}
	local previous=s.decisions[name]
	if previous and (previous.signature==signature or now-previous.at<2) then return end
	if Emit(bot,s,now,'decision',{item=name,current=Ref(current),best=chosen,runner=second,
		mode=Read(bot,'GetActiveMode',nil),
		best_score=best and string.format('%.1f',best.score) or 'none',
		runner_score=runner and string.format('%.1f',runner.score) or 'none',reason=reason,
		best_parts=Parts(best and best.detail),runner_parts=Parts(runner and runner.detail),
		spell_prior=best and best.detail.spell_prior or 'none',mobility_prior=best and best.detail.mobility_prior or 'none',
		pressure_level=best and best.detail.pressure_level or 'none',witness=best and Ref(best.detail.witness) or 'none',
		rejects=skips,range=range or 'unknown',evidence='decision_only'}) then
		s.decisions[name]={signature=signature,at=now}
	end
end
function T.Skip(bot,item,reason)
	T.Decision(bot,item,nil,nil,nil,{[reason]=1},nil)
end
-- 结算与打印分离：终态一旦确定便冻结，日志限频不延长观测窗口。
local function Finish(s,now,name,pending,result,replacedBy)
	local fields={item=name,target=Ref(pending.target),target_at_order=pending.targetRef,
		sequence=pending.sequence,age=string.format('%.2f',now-pending.at),
		completed_at=string.format('%.2f',now),modifier=modifiers[name],result=result,
		observation_kind=name=='item_qijizhixing' and 'health_or_control_change' or 'modifier',
		samples=pending.samples,known_samples=pending.known,unknown_samples=pending.unknown,
		first_sample=pending.firstSample and string.format('%.2f',pending.firstSample) or 'none',
		first_present=pending.firstPresent and string.format('%.2f',pending.firstPresent) or 'none',
		cooldown=Read(pending.item,'GetCooldownTimeRemaining',nil),replaced_by=replacedBy,
		evidence='visible_state_only',causality='unproven'}
	-- 异常持续重发时仍有界；溢出显式报告，不能静默伪装成完整覆盖。
	if #s.completed>=64 then table.remove(s.completed,1);s.overflow=s.overflow+1 end
	s.completed[#s.completed+1]={at=now,fields=fields}
	s.pending[name]=nil
end
local function Flush(bot,s,now)
	local function Available() return s.second~=math.floor(now) or s.count<4 end
	if s.overflow>0 and Available() then
		if Emit(bot,s,now,'observation_overflow',{lost_terminal_records=s.overflow,evidence='incomplete_log'}) then s.overflow=0 end
	end
	while #s.completed>0 and Available() do
		local row=s.completed[1]
		row.fields.emit_delay=string.format('%.2f',now-row.at)
		if not Emit(bot,s,now,'observation',row.fields) then return end
		table.remove(s.completed,1)
	end
end
function T.Order(bot,item,target,site)
	local name=Read(item,'GetName','')
	if not modifiers[name] then return end
	local s,now=State(bot);if not s then return end
	s.sequence=s.sequence+1
	local old=s.pending[name]
	if old then Finish(s,now,name,old,'superseded_by_new_order',s.sequence) end
	Flush(bot,s,now)
	local selected=s.selection[name]
	local matched=selected and selected.target==target and now-selected.at<=1
	Emit(bot,s,now,'order',{item=name,target=Ref(target),site=site,sequence=s.sequence,
		reason=matched and selected.reason or 'caller_owned_or_unmatched',
		score=matched and selected.score or 'unknown',evidence='action_call_returned_not_hit'})
	s.pending[name]={item=item,target=target,targetRef=Ref(target),at=now,sequence=s.sequence,samples=0,known=0,unknown=0}
	if name=='item_qijizhixing' then
		local pending=s.pending[name]
		pending.health=Read(target,'GetHealth',nil)
		pending.regen=Read(target,'GetHealthRegen',0)
		pending.control={}
		for _,method in ipairs({'IsStunned','IsHexed','IsRooted','IsSilenced','IsDisarmed'}) do
			pending.control[method]=Read(target,method,false)
		end
	end
end
-- 模式欲望入口死后仍被调用；只推进既有订单，不扫描装备、不创建决策或发单。
function T.Poll(bot)
	if bot==nil or bot~=GetBot() or bot.THD_ItemCounterplayTrace==nil then return end
	local existing=bot.THD_ItemCounterplayTrace
	if existing.revision==T.REVISION and next(existing.pending)==nil
		and #existing.completed==0 and existing.overflow==0 then return end
	local s,now=State(bot);if not s then return end
	local alive=Read(bot,'IsAlive',false)
	if not alive or not s.nextPoll or now>=s.nextPoll then
		s.nextPoll=now+0.25
		for name,pending in pairs(s.pending) do
			local age=now-pending.at
			if not alive then
				Finish(s,now,name,pending,'caster_died')
			elseif age>=3 then
				-- 不把超时后的新状态算进三秒观测样本。
				Finish(s,now,name,pending,pending.known>0 and 'not_observed_in_window' or 'target_state_unknown')
			else
				local target=pending.target
				local visible=Read(target,'IsNull',true)==false and Read(target,'CanBeSeen',false) and Read(target,'IsAlive',false)
				local present=nil
				local positive='visible_modifier_present'
				if visible then
					if name=='item_qijizhixing' then
						present=false
						-- 0.5秒后才评价状态变化；其它治疗或自然控制结束仍可能贡献，因果保持未知。
						if age>=0.5 then
							local health=Read(target,'GetHealth',nil)
							if health and pending.health and health-pending.health>math.max(5,pending.regen*age+5) then
								present=true;positive='visible_health_increased'
							end
							for method,was in pairs(pending.control) do
								if was and Read(target,method,nil)==false then present=true;positive='visible_control_ended' end
							end
						end
					else present=Read(target,'HasModifier',nil,modifiers[name]) end
				end
				pending.samples=pending.samples+1
				pending.firstSample=pending.firstSample or age
				if present==nil then pending.unknown=pending.unknown+1 else pending.known=pending.known+1 end
				if present==true then
					pending.firstPresent=age
					Finish(s,now,name,pending,positive)
				end
			end
		end
	end
	Flush(bot,s,now)
end
function T.Pump(bot,entry)
	local s,now=State(bot);if not s then return end
	T.Poll(bot)
	-- 分别证明通用物品回调与英雄共享入口到达，不能用一个 ready 代替全部入口。
	entry=entry or 'unspecified'
	if not s.entries[entry] and now>=(s.entryNext[entry] or -1000) then
		s.entryNext[entry]=now+1
		if Emit(bot,s,now,'entry',{source=entry,evidence='callback_reached'}) then s.entries[entry]=true end
	end
	if s.nextPump and now<s.nextPump then return end
	s.nextPump=now+0.25
	if not s.ready then
		s.ready=Emit(bot,s,now,'ready',{evidence='entry_reached',decision_min_interval=2,total_line_limit=4})
	end
	if s.nextInventory and now<s.nextInventory then return end
	s.nextInventory=now+1
	local inventory={}
	for slot=0,5 do
		local item=Read(bot,'GetItemInSlot',nil,slot)
		local name=Read(item,'GetName','')
		if modifiers[name] then inventory[#inventory+1]=slot..':'..name end
	end
	local held=#inventory>0 and table.concat(inventory,',') or 'none'
	local blocked='none'
	if #inventory>0 then
		if Read(bot,'IsMuted',false) then blocked='muted'
		elseif Read(bot,'IsStunned',false) or Read(bot,'IsHexed',false) then blocked='disabled'
		elseif Read(bot,'IsCastingAbility',false) or Read(bot,'IsChanneling',false) then blocked='casting_or_channeling'
		elseif Read(bot,'NumQueuedActions',0)>0 then blocked='queued_actions' end
	end
	local signature=held..'|'..blocked
	if signature~=s.inventory and Emit(bot,s,now,'inventory',{items=held,blocked=blocked,evidence='entry_state_only'}) then s.inventory=signature end
end
return T
