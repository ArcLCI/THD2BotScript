-- 活三塔围攻防诱追；Extra 另在后期使用可跨越三塔倒塌的集结线。
local M = {}
local Extra=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/extra_siege')
local states = setmetatable({}, {__mode='k'})
local lanes = {
    {LANE_TOP,TOWER_TOP_1,TOWER_TOP_2,TOWER_TOP_3},
    {LANE_MID,TOWER_MID_1,TOWER_MID_2,TOWER_MID_3},
    {LANE_BOT,TOWER_BOT_1,TOWER_BOT_2,TOWER_BOT_3},
}
local pushLane={[BOT_MODE_PUSH_TOWER_TOP]=LANE_TOP,[BOT_MODE_PUSH_TOWER_MID]=LANE_MID,[BOT_MODE_PUSH_TOWER_BOT]=LANE_BOT}
local function live(u) return u and not u:IsNull() and u:IsAlive() end
local function length(v) return math.sqrt(v.x*v.x+v.y*v.y) end
local function dot(v,w) return v.x*w.x+v.y*w.y end
local function pinned(u) return u:IsStunned() or u:IsRooted() or u:IsHexed() end

local function observe(bot,old)
    local difficulty=bot:GetAbilityByName('ability_common_bot_buff')
    if not live(bot) or not difficulty or difficulty:GetLevel()<3 then return end
    local team=GetOpposingTeam()
    local best,dist=nil,2000
    local advancingLane=pushLane[bot:GetActiveMode()]
    for _,row in ipairs(lanes) do
        local tower=GetTower(team,row[4])
        if (not advancingLane or advancingLane==row[1]) and live(tower)
        and not live(GetTower(team,row[2])) and not live(GetTower(team,row[3])) then
            local d=GetUnitToUnitDistance(bot,tower)
            if d<dist then best,dist={tower=tower,lane=row[1]},d end
        end
    end
    if not best then return end
    local tower=best.tower
    local ancient=GetAncient(team)
    if not live(ancient) then return end
    best.gate=tower:GetLocation()
    best.axis=(ancient:GetLocation()-best.gate):Normalized()
    local wave=false
    for _,creep in ipairs(bot:GetNearbyLaneCreeps(1550,false)) do
        if live(creep) and GetUnitToUnitDistance(creep,tower)<=900
        and GetAmountAlongLane(best.lane,creep:GetLocation()).distance<=480 then wave=true;break end
    end
    local front={}
    for _,ally in ipairs(bot:GetNearbyHeroes(1450,false,BOT_MODE_NONE)) do
        if ally~=bot and live(ally) and ally:GetTeam()==bot:GetTeam() and not ally:IsIllusion() and GetUnitToUnitDistance(ally,tower)<=850 then
            front[#front+1]=ally
        end
    end
    local now=DotaTime()
    local previous=old and old.tower==tower and old or nil
    local attacking=bot:GetAttackTarget()==tower
    local siegeSeen=previous and previous.siegeSeen or -math.huge
    if advancingLane==best.lane or attacking or (wave and #front>0 and dist<1250) then siegeSeen=now end
    if now-siegeSeen>12 then return end
    best.siegeSeen=siegeSeen
    best.lastWave=wave and now or previous and previous.lastWave or -math.huge
    best.lostFrontUntil=previous and previous.lostFrontUntil or -math.huge
    if #front==0 and previous then
        for _,ally in ipairs(previous.front) do
            if not ally:IsNull() and not ally:IsAlive() then best.lostFrontUntil=now+5;break end
        end
    end
    if #front>0 then best.lostFrontUntil=-math.huge end
    local lostFront=now<best.lostFrontUntil
    best.glyph=tower:CanBeSeen() and tower:HasModifier('modifier_fountain_glyph')
    best.wave,best.front=wave,front
    local exposed=best.glyph or not wave or lostFront
    best.pause=best.glyph or (not wave and now-best.lastWave<12) or lostFront
    best.depth=exposed and -200 or 48
    best.width=exposed and 520 or 720
    local pos=bot:GetLocation()-best.gate
    local range=tower:CanBeSeen() and tower:GetAttackRange() or 750
    local deep=dot(pos,best.axis)>50 or bot:WasRecentlyDamagedByTower(1.2) or (tower:CanBeSeen() and tower:GetAttackTarget()==bot)
    local continued=previous and previous.exit
    if exposed and dist<range+(continued and 160 or 0) and (deep or continued or not wave) then
        -- 按真实兵线向己方找塔外落点，避免边路沿基地中心直退撞树。
        local amount=GetAmountAlongLane(best.lane,best.gate).amount
        local base=GetAncient(bot:GetTeam())
        if live(base) then
            local sign=GetAmountAlongLane(best.lane,base:GetLocation()).amount<amount and -1 or 1
            for _,step in ipairs({0.025,0.04,0.06,0.085}) do
                local dest=GetLocationAlongLane(best.lane,math.max(0,math.min(1,amount+sign*step)))
                if length(dest-best.gate)>range+180 and IsLocationPassable(dest) then best.exit=dest;break end
            end
        end
    end
    return best
end

function M.Get(bot)
    if not bot or bot:IsNull() then return end
    local now=DotaTime()
    local s=states[bot]
    if not s then s={};states[bot]=s end
    if not s.at or now<s.at or now-s.at>=0.3 then
        s.scene=observe(bot,s.scene)
        local old=s.regroup
        s.regroup=Extra.Sample(bot,now,old)
        local r=s.regroup
        if r and (not old or old.lane~=r.lane or old.pause~=r.pause) then
            print(string.format('[BOT][ExtraSiege] time=%.2f pid=%d lane=%d reason=%s allies=%d required=%d defenders=%d enemy_alive=%d wave=%s loss=%d',
                now,bot:GetPlayerID(),r.lane,r.reason,r.present,r.needed,r.guarding,r.enemyAlive,tostring(r.wave),r.signal))
        end
        s.at=now
    end
    if not live(bot) then return end
    local r=s.regroup
    if r and r.pause then
        r.exit=Extra.Exit(bot,r)
        return r
    end
    if r and r.finish and s.scene and s.scene.lane==r.lane and not s.scene.glyph then
        -- 守方大幅减员且兵线与人都已到位，旧活塔场景的短时丢前排状态不拦连续收家。
        s.scene.pause=false
        s.scene.exit=nil
    end
    if s.scene and live(s.scene.tower) then return s.scene end
end

function M.FinishAllowed(scene,bot,target)
    if scene.depth<0 or not target:IsHero() or not pinned(target) then return false end
    if GetUnitToUnitDistance(bot,target)>bot:GetAttackRange()+300 then return false end
    for _,ally in ipairs(scene.front) do
        if live(ally) and GetUnitToUnitDistance(ally,target)<=ally:GetAttackRange()+160 then return true end
    end
    return false
end

-- 与原生准入使用相同的塔线与误差；已越界时仍可朝己方退回。
local function excess(scene,point,depth)
    local v=point-scene.gate
    return math.max(0,dot(v,scene.axis)-depth,math.abs(v.x*scene.axis.y-v.y*scene.axis.x)-scene.width)
end
function M.Hold(bot,target)
    if not live(target) or not target:CanBeSeen() then return false end
    local scene=M.Get(bot)
    if not scene then return false end
    local origin=bot:GetLocation()
    local delta=target:GetLocation()-origin
    local distance=length(delta)
    local step=distance-bot:GetAttackRange()
    if step<=0 or distance<1 then return false end
    local limit=M.FinishAllowed(scene,bot,target) and 260 or scene.depth
    local after=excess(scene,origin+delta*(step/distance),limit)
    return after>0 and after>=excess(scene,origin,limit)-12
end

-- 只登记当前可见的移动非兵线敌方生物，以及有队友接应的可收割目标。
function M.PublishTargets(scene,bot,bridge,sequence)
    local laneCreeps={}
    for _,unit in ipairs(bot:GetNearbyLaneCreeps(1550,true)) do laneCreeps[unit]=true end
    for _,unit in ipairs(bot:GetNearbyCreeps(1550,true)) do
        if live(unit) and unit:CanBeSeen() and unit:GetTeam()==GetOpposingTeam() and not laneCreeps[unit]
        and not unit:IsHero() and not unit:IsBuilding() and not unit:IsCourier() and unit:GetCurrentMovementSpeed()>0 then
            bridge('PST1 '..sequence..' summon',unit)
        end
    end
    if scene.wave and not scene.glyph and #scene.front>0 then
        for _,enemy in ipairs(bot:GetNearbyHeroes(1550,true,BOT_MODE_NONE)) do
            if live(enemy) and enemy:CanBeSeen() and M.FinishAllowed(scene,bot,enemy) then
                bridge('PST1 '..sequence..' finish',enemy)
            end
        end
    end
end
return M
