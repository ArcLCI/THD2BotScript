-- R13：效果检测只记录真实可见状态，不推断技能是否已经执行，也不发出动作。
local O = {
	R='modifier_ability_thdots_tei04', E='modifier_ability_thdots_tei03',
	TEETH='modifier_item_teeth_berserk_buff', DRAGON='modifier_item_dragon_star_buff',
	HORSE='modifier_item_horse_king_open', TRINITY='modifier_item_trinity_active_shield',
}

function O.Read(bot)
	local now=DotaTime()
	local old=bot.THD_TeiBurstObserved
	if old~=nil and old.at==now then return old end
	local snapshot={at=now,remaining={[O.R]=0,[O.E]=0,[O.TEETH]=0,[O.DRAGON]=0},active={}}
	for index=0,bot:NumModifiers()-1 do
		local name=bot:GetModifierName(index)
		if snapshot.remaining[name]~=nil then
			local remaining=bot:GetModifierRemainingDuration(index)
			snapshot.remaining[name]=remaining<0 and math.huge or math.max(0,remaining)
			snapshot.active[name]=snapshot.remaining[name]>0
		elseif name==O.HORSE or name==O.TRINITY then snapshot.active[name]=true
		elseif name=='modifier_ability_thdots_tei01_count' then
			snapshot.mooncakeGuaranteed=bot:GetModifierStackCount(index)>=2
		end
	end
	snapshot.mooncakeSafe=snapshot.active[O.R]==true or snapshot.mooncakeGuaranteed==true
	snapshot.bothCoreReady=snapshot.remaining[O.R]>=1 and snapshot.remaining[O.E]>=1
	-- 乳牙可见主动增益与吸血01由同次OnSpellStart施加；隐藏01不属于Bot可观察门槛。
	snapshot.teethLifesteal=snapshot.remaining[O.TEETH]>0
	bot.THD_TeiBurstObserved=snapshot
	return snapshot
end

return O
