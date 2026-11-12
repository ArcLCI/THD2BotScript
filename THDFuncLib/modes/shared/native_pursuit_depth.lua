-- 原生追击只读输入：固定九座塔每秒采样，不扫描敌军、不接管模式或动作。
local Opening=require(GetScriptDirectory()..'/THDFuncLib/modes/rune/opening_rune')
local M={REVISION='PURSUIT-DEPTH-20261109-R2'}
-- 队伍VM共享require缓存；每个Bot独立节流，不能让同伴刷新心跳后饿死本人的输入。
local states=setmetatable({}, {__mode='k'})
local function State(bot)
	local s=states[bot]
	if not s then s={sequence=0,nextPublish=-math.huge,nextTowers=-math.huge};states[bot]=s end
	return s
end
local ids={{TOWER_TOP_1,TOWER_TOP_2,TOWER_TOP_3},{TOWER_MID_1,TOWER_MID_2,TOWER_MID_3},{TOWER_BOT_1,TOWER_BOT_2,TOWER_BOT_3}}
local function Live(unit) return unit~=nil and not unit:IsNull() and unit:IsAlive() end
local function Point(unit)
	if unit==nil or unit:IsNull() then return nil end
	local p=unit:GetLocation()
	return p and {x=p.x,y=p.y} or nil
end
local function Pump(bot)
	local bridge=_G.__THDPursuitDepthR1
	if type(bridge)~='function' or bot==nil or bot:IsNull() then return end
	local s=State(bot)
	local now=DotaTime()
	if now<s.nextPublish and s.nextPublish-now<=0.2 then return end
	s.nextPublish=now+0.2
	local team=GetOpposingTeam()
	if s.cachedTeam~=team or now<s.nextTowers-1 then s.towers=nil;s.ancient=nil;s.nextTowers=-math.huge end
	if now>=s.nextTowers then
		s.cachedTeam=team;s.nextTowers=now+1;s.towers=s.towers or {{},{},{}}
		s.ancient=Point(GetAncient(team)) or s.ancient
		for lane=1,3 do
			local row=s.towers[lane]
			for tier=1,3 do
				local tower=GetTower(team,ids[lane][tier])
				-- 塔死后保留首次读到的位置；缺少位置时不猜地图坐标。
				row[tier]=Point(tower) or row[tier]
				row['alive'..tier]=Live(tower)
			end
		end
	end
	if not s.ancient then return end
	local seed=bot.THD_NativePursuitSeed
	local seeded=Live(bot) and seed~=nil and now<seed.expiresAt and Live(seed.target) and seed.target:CanBeSeen()
	local anchor=seeded and seed.anchor or {x=0,y=0}
	s.sequence=s.sequence+1
	local mid=Opening.MidBoundary(bot)
	local protocol=mid and 'PDP2' or 'PDP1'
	local rows={string.format('%s %.0f %.6f %.3f %.3f %.3f %d %.3f %.3f',protocol,s.sequence,now,
		bot:GetAttackRange(),s.ancient.x,s.ancient.y,seeded and 1 or 0,anchor.x,anchor.y)}
	for lane=1,3 do
		local r=s.towers[lane];local valid=r[1]~=nil and r[2]~=nil and r[3]~=nil
		local a,b,c=r[1] or {x=0,y=0},r[2] or {x=0,y=0},r[3] or {x=0,y=0}
		rows[#rows+1]=string.format('%d %d %d %.3f %.3f %.3f %.3f %.3f %.3f',valid and 1 or 0,
			r.alive1 and 1 or 0,r.alive2 and 1 or 0,a.x,a.y,b.x,b.y,c.x,c.y)
	end
	if mid then
		-- 只发布首轮固定锚点与原截止0秒；没有敌人扫描、动作或新的计时任务。
		rows[#rows+1]=string.format('%.0f %.3f %.3f %.3f %.3f %.3f %.3f',mid.plan,
			mid.center.x,mid.center.y,mid.home.x,mid.home.y,mid.radius,mid.untilAt)
	end
	local status=bridge(table.concat(rows,' '),seeded and seed.target or bot)
	bot.THD_NativePursuitDepthStatus={revision=M.REVISION,at=now,status=status,protocol=protocol,midPlan=mid and mid.plan}
end
function M.Pump(bot)
	local ok,err=pcall(Pump,bot)
	if not ok and bot~=nil then
		local now=DotaTime()
		if now>=(bot.THD_NativePursuitErrorAt or -math.huge) then
			bot.THD_NativePursuitErrorAt=now+30
			print('[BOT][NativePursuitDepth] revision='..M.REVISION..' error='..tostring(err))
		end
	end
end
return M
