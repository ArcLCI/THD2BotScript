-- Extra 的三路原生 Push 共用入口判断。位置来自地图建筑，减员信号只含本队公开事实。
local Strategy=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/team_strategy')
local M={}
local lanes={
    {id=LANE_TOP,t1=TOWER_TOP_1,t2=TOWER_TOP_2,t3=TOWER_TOP_3,melee=BARRACKS_TOP_MELEE,ranged=BARRACKS_TOP_RANGED},
    {id=LANE_MID,t1=TOWER_MID_1,t2=TOWER_MID_2,t3=TOWER_MID_3,melee=BARRACKS_MID_MELEE,ranged=BARRACKS_MID_RANGED},
    {id=LANE_BOT,t1=TOWER_BOT_1,t2=TOWER_BOT_2,t3=TOWER_BOT_3,melee=BARRACKS_BOT_MELEE,ranged=BARRACKS_BOT_RANGED},
}
local defense={[BOT_MODE_RETREAT]=true,[BOT_MODE_DEFEND_ALLY]=true,[BOT_MODE_DEFEND_TOWER_TOP]=true,
    [BOT_MODE_DEFEND_TOWER_MID]=true,[BOT_MODE_DEFEND_TOWER_BOT]=true}
local pushing={[BOT_MODE_PUSH_TOWER_TOP]=true,[BOT_MODE_PUSH_TOWER_MID]=true,[BOT_MODE_PUSH_TOWER_BOT]=true}
local teams={}
local function live(u) return u and not u:IsNull() and u:IsAlive() end
local function dist(a,b) return (a-b):Length2D() end
local function openLane(team,row)
    return not live(GetTower(team,row.t1)) and not live(GetTower(team,row.t2))
end

local function makeGate(row,point,fort,home)
    local lane=row.id
    local amount=GetAmountAlongLane(lane,point).amount
    local towardHome=GetAmountAlongLane(lane,home).amount<amount and -1 or 1
    local axis=fort-point
    local len=axis:Length2D()
    if len<1 then return end
    local gate={lane=lane,point=point,axis=Vector(axis.x/len,axis.y/len,0)}
    for _,step in ipairs({0.05,0.065,0.08,0.095}) do
        local pos=GetLocationAlongLane(lane,math.max(0,math.min(1,amount+towardHome*step)))
        if dist(pos,point)>=850 and IsLocationPassable(pos) then gate.rally=pos;break end
    end
    return gate
end
local function teamState(team,now)
    local s=teams[team]
    if not s or now<s.at then s={at=-math.huge,gates={}};teams[team]=s end
    if now-s.at<(s.active and now>=1800 and 0.3 or 2) then return s end
    s.at=now
    local home=GetAncient(team)
    local index=live(home) and home:GetModifierByName('modifier_thd_extra_siege_signal')
    s.active=index and index>=0
    if not s.active then return s end
    s.signal=home:GetModifierStackCount(index)
    if not s.mapped then
        local other=GetOpposingTeam()
        local fort=GetAncient(other)
        if not live(fort) then return s end
        for i,row in ipairs(lanes) do
            if not s.gates[i] then
                local tower=GetTower(other,row.t3)
                local melee=GetBarracks(other,row.melee)
                local anchor=live(tower) and tower or live(melee) and melee or GetBarracks(other,row.ranged)
                if live(anchor) then
                    s.gates[i]=makeGate(row,anchor:GetLocation(),fort:GetLocation(),home:GetLocation())
                end
            end
        end
        s.mapped=s.gates[1] and s.gates[2] and s.gates[3]
    end
    return s
end
local function closest(gates,point)
    local best,d=nil,math.huge
    for i=1,3 do
        local g=gates[i]
        if g then
            local range=dist(g.point,point)
            if range<d then best,d=i,range end
        end
    end
    return best,d
end
local function roster(s)
    if s.own then return end
    s.own=GetTeamPlayers(GetTeam())
    s.enemy=GetTeamPlayers(GetOpposingTeam())
    -- 正常真人局保留所有参战者；只在单真人额外观战槽的布局中扣除 PID 0。
    local assignment=require(GetScriptDirectory()..'/THDFuncLib/modes/laning/lane_assignment')
    if #s.own==#s.enemy+1 then s.ownObserver=assignment.GetSoloObserverIndex(GetTeam(),s.own) end
    if #s.enemy==#s.own+1 then s.enemyObserver=assignment.GetSoloObserverIndex(GetOpposingTeam(),s.enemy) end
    if (s.ownObserver or s.enemyObserver) and GetHeroLevel(0)~=1 then s.ownObserver=nil;s.enemyObserver=nil end
end
local function readyAllies(bot,s,id,objective)
    local count,fallback=0,nil
    for index,pid in ipairs(s.own) do
        local ally=pid==bot:GetPlayerID() and bot or GetTeamMember(index)
        -- 自定义大队伍的槽位若缺句柄，按真实 PID 找同队英雄；每个槽位只计一次。
        if (not live(ally) or ally:GetPlayerID()~=pid) and IsHeroAlive(pid) then
            if not fallback then
                fallback={}
                for _,unit in ipairs(GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}) do
                    if live(unit) and not unit:IsIllusion() then fallback[unit:GetPlayerID()]=unit end
                end
            end
            ally=fallback[pid]
        end
        if index~=s.ownObserver and live(ally) and ally:GetHealth()>=0.30*ally:GetMaxHealth()
        and (not IsPlayerBot(pid) or not defense[ally:GetActiveMode()]) then
            local pos=ally:GetLocation()
            local lane,d=closest(s.gates,pos)
            if (lane==id and d<=1550) or dist(pos,objective)<=950 then count=count+1 end
        end
    end
    return count
end
local function defenders(s,gate,objective)
    local visible,rallyThreat={},false
    for _,hero in ipairs(GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}) do
        if hero and not hero:IsNull() and hero:CanBeSeen() and hero:IsAlive() then
            local pos=hero:GetLocation()
            local pid=hero:GetPlayerID()
            visible[pid]=visible[pid] or math.min(dist(pos,gate.point),dist(pos,objective))<=1550
            if gate.rally and dist(pos,gate.rally)<650 then rallyThreat=true end
        end
    end
    local count=0
    for index,pid in ipairs(s.enemy) do
        if index~=s.enemyObserver and IsHeroAlive(pid) then
            local seen=visible[pid]==nil and GetHeroLastSeenInfo(pid)
            local last=seen and seen[1]
            if visible[pid] or (last and last.location and last.time_since_seen<=3
            and math.min(dist(last.location,gate.point),dist(last.location,objective))<=1550) then count=count+1 end
        end
    end
    return count,rallyThreat
end
local function waveAt(s,now,gate,objective)
    -- 兵线可能已经过坡，集合点的局部视野半径不足以查到走到兵营/遗迹的己方兵。
    if not s.creepsAt or now-s.creepsAt>=0.75 then
        s.creepsAt=now
        s.creeps={}
        local side=GetTeam()==TEAM_RADIANT and 'goodguys' or 'badguys'
        for _,u in ipairs(GetUnitList(UNIT_LIST_ALLIED_CREEPS) or {}) do
            local name=live(u) and u:GetUnitName()
            if name and (name:find('^npc_dota_creep_'..side..'_') or name:find('^npc_dota_'..side..'_siege')) then
                s.creeps[#s.creeps+1]=u
            end
        end
    end
    for _,u in ipairs(s.creeps) do
        if live(u) then
            local pos=u:GetLocation()
            if dist(pos,objective)<=700 or (dist(pos,gate.point)<=1000
            and GetAmountAlongLane(gate.lane,pos).distance<=500) then return true end
        end
    end
    return false
end
local function protectedBuilding(unit)
    return live(unit) and unit:CanBeSeen() and unit:HasModifier('modifier_fountain_glyph')
end

function M.Sample(bot,now,old)
    local s=teamState(bot:GetTeam(),now)
    if not s.active or now<1800 or not live(bot) then return end
    local pos=bot:GetLocation()
    local id,d=closest(s.gates,pos)
    if not id then return end
    local other=GetOpposingTeam()
    local fort=GetAncient(other)
    if not live(fort) then return end
    local inner=dist(pos,fort:GetLocation())<=1450
    if d>1650 and not inner then return end
    if inner then
        local best=math.huge
        for i,g in pairs(s.gates) do
            if openLane(other,lanes[i]) then
                if old and old.lane==g.lane then id=i;break end
                local distance=dist(pos,g.point)
                if distance<best then id,best=i,distance end
            end
        end
    end
    local gate,row=s.gates[id],lanes[id]
    -- 只在已推到高地的线路介入；同一入口在三塔和兵营倒下后继续使用开局塔位。
    if not openLane(other,row) then return end
    local tower,melee,ranged=GetTower(other,row.t3),GetBarracks(other,row.melee),GetBarracks(other,row.ranged)
    local target=live(tower) and tower or live(melee) and melee or live(ranged) and ranged or fort
    local objective=inner and fort:GetLocation() or target:GetLocation()
    roster(s)
    local team=Strategy.Snapshot()
    local theirs=team.enemyAlive
    if s.enemyObserver and IsHeroAlive(s.enemy[s.enemyObserver]) then theirs=theirs-1 end
    local size=#s.own-(s.ownObserver and 1 or 0)
    local present=readyAllies(bot,s,id,objective)
    local guarding,rallyThreat=defenders(s,gate,objective)
    local wave=waveAt(s,now,gate,objective)
    local vision=IsLocationVisible(gate.point) or IsLocationVisible(objective)
    local glyph=protectedBuilding(tower) or protectedBuilding(melee) or protectedBuilding(ranged) or protectedBuilding(fort)
        or (inner and (protectedBuilding(GetTower(other,TOWER_BASE_1)) or protectedBuilding(GetTower(other,TOWER_BASE_2))))
    local needed=math.ceil(size/2)
    local enemySize=#s.enemy-(s.enemyObserver and 1 or 0)
    local finish=theirs<=2 and 2*theirs<enemySize
    if finish then needed=math.min(needed,theirs+1) end
    local lostAt=math.floor(s.signal/4)
    local ownAlive=team.alive
    if s.ownObserver and IsHeroAlive(s.own[s.ownObserver]) then ownAlive=ownAlive-1 end
    -- 刚损失前排而守军仍齐时，多等一名接应；超时后仍按实际到场与兵线重新判定。
    if s.signal>0 and s.signal%4==id and now-lostAt<=12 and size-ownAlive>=2 and theirs>=ownAlive and not finish then
        needed=math.min(size,needed+1)
    end
    local reason
    if glyph then reason='glyph'
    elseif not wave then reason='no_wave'
    elseif theirs>0 and not vision then reason='no_vision'
    elseif present<needed then reason='arrivals'
    elseif present<guarding then reason='defenders' end
    local readyAt=not reason and (old and old.lane==gate.lane and old.readyAt or now) or nil
    if readyAt and not finish and old and old.pause and now-readyAt<1 then reason='forming' end
    -- 后到者仍可由原生 Push 走到集合线。只在到线后否决该路，避免在计数半径外互等。
    local atLine=inner or dist(pos,gate.point)<=math.min(1450,(gate.rally and dist(gate.rally,gate.point) or 950)+100)
    local delta=pos-gate.point
    local along=delta.x*gate.axis.x+delta.y*gate.axis.y
    local same=old and old.lane==gate.lane
    local scene={extra=true,lane=gate.lane,gate=gate.point,axis=gate.axis,depth=-200,width=520,atLine=atLine,along=along,
        front={},wave=wave,glyph=glyph,pause=reason~=nil,reason=reason or 'open',readyAt=readyAt,
        finish=finish,present=present,needed=needed,guarding=guarding,enemyAlive=theirs,signal=s.signal,retryAt=same and old.retryAt or 0}
    if reason and gate.rally and not rallyThreat then
        local mode=bot:GetActiveMode()
        local entering=same and along-old.along>18
        local withdrawing=same and old.exit and dist(pos,gate.rally)>130
        if withdrawing or (along>=-500 and (pushing[mode] or mode==BOT_MODE_ATTACK or entering or bot:WasRecentlyDamagedByTower(1.2))) then
            local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
            local threat=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/base_threat').GetBaseThreatSnapshot(nil,bot)
            if not (threat and threat.hardEmergency) and not J.IsSeriouslyRetreating(bot) then
                -- 只有本任务实际下过移动才计无进展；路径受阻时让出动作，再重新选取。
                local intent=bot.THD_ActionIntent
                if intent and intent.owner=='siege_regroup' and mode==BOT_MODE_EVASIVE_MANEUVERS then
                    local remaining=dist(pos,gate.rally)
                    scene.progress=same and old.progress or nil
                    if not scene.progress or remaining<scene.progress.distance-40 then
                        scene.progress={distance=remaining,at=now}
                    elseif now-scene.progress.at>=3 then
                        scene.retryAt=now+2
                        scene.progress=nil
                    end
                end
                if now>=scene.retryAt then scene.rally=gate.rally end
            end
        end
    end
    return scene
end

function M.Exit(bot,scene)
    if scene.rally and not defense[bot:GetActiveMode()] and dist(bot:GetLocation(),scene.rally)>130 then return scene.rally end
end
return M
