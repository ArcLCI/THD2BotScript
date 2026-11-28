local root = GetScriptDirectory()..'/THDFuncLib/'
local J = require(root..'thd_func')
local Actions = require(root..'action_intent')
local Tasks = require(root..'modes/shared/mode_task')
local Base = require(root..'modes/shared/base_threat')
local Push = require(root..'modes/shared/native_push_progress')
local Roles = require(root..'modes/laning/lane_assignment')
local Debug = require(root..'modes/shared/mode_candidate_debug')
local WaveLog = require(root..'modes/farm/chen_wave_log')
local Handoff = require(root..'modes/farm/chen_handoff')

local Farm = {}
local SCAN_INTERVAL, WAVE_PERIOD = 0.75, 30
local CAMP_RADIUS, ARRIVAL, SCOUT_ARRIVAL = 560, 200, 75
local RETURN_MARGIN = 2
local distance = J.GetLocationToLocationDistance

local function State(bot)
    if not bot.thdOrangeFarm then
        bot.thdOrangeFarm = {camps={}, seen={}, retry={}}
    end
    return bot.thdOrangeFarm
end

local function Attackable(unit)
    return Actions.ValidTarget(unit) and not unit:IsInvulnerable() and not unit:IsAttackImmune()
        and not unit:HasModifier('modifier_fountain_glyph')
end

local function OrangeCasting(bot)
    local ability = bot:GetCurrentActiveAbility()
    return bot:HasModifier('modifier_ability_thdots_chen01')
        or (ability and not ability:IsNull() and (ability:IsInAbilityPhase() or ability:IsChanneling()))
        or DotaTime() - (bot.thdOrangeLastActionTime or -90) < 0.15
end

local function Busy(bot)
    local mode = bot:GetActiveMode()
    local combo = bot.thdOrangeCombo
    if not bot:IsAlive() then return 'dead' end
    if bot:IsInvulnerable() then return 'invulnerable' end
    if bot:GetHealth() < bot:GetMaxHealth()*0.35 then return 'low_hp' end
    if bot:WasRecentlyDamagedByAnyHero(3) then return 'recent_hero_damage' end
    if bot:WasRecentlyDamagedByTower(3) then return 'recent_tower_damage' end
    if combo and combo.expiresAt >= DotaTime() and Actions.ValidTarget(combo.target) then return 'combat_combo' end
    for _,enemy in ipairs(bot:GetNearbyHeroes(1000,true,BOT_MODE_NONE)) do
        if enemy:GetAttackTarget()==bot or GetUnitToUnitDistance(bot,enemy)<=math.max(400,enemy:GetAttackRange()+160) then
            return 'threatening_enemy',enemy
        end
    end
    if mode==BOT_MODE_RETREAT and J.Retreat.ShouldYield(bot,J.Retreat.HIGH) then return 'high_retreat' end
    if mode==BOT_MODE_ROSHAN then return 'roshan' end
    if mode==BOT_MODE_EVASIVE_MANEUVERS then return 'evading' end
end

local function Travel(bot, a, b)
    -- 留出转身和绕树余量；实际接近没有进展时，任务层会提前释放。
    return 1.2 * distance(a, b) / math.max(100, bot:GetCurrentMovementSpeed())
end

local function SegmentNear(a, b, point, radius)
    local dx, dy = b.x-a.x, b.y-a.y
    local fraction = ((point.x-a.x)*dx + (point.y-a.y)*dy) / math.max(1, dx*dx+dy*dy)
    fraction = math.max(0, math.min(1, fraction))
    local x, y = a.x+fraction*dx-point.x, a.y+fraction*dy-point.y
    return x*x+y*y < radius*radius
end

local function SafeRoute(state, a, b)
    for _, hazard in ipairs(state.hazards) do
        if SegmentNear(a, b, hazard.point, hazard.radius) then return false end
    end
    return true
end

local function RefreshSafety(bot, state)
    local hazards = {}
    local enemy = GetOpposingTeam()
    for _, tower in pairs(GetUnitList(UNIT_LIST_ENEMY_BUILDINGS)) do
        if Actions.ValidTarget(tower) and tower:IsTower() then
            hazards[#hazards+1] = {point=tower:GetLocation(), radius=tower:GetAttackRange()+160}
        end
    end
    local visible={}
    for _,unit in pairs(GetUnitList(UNIT_LIST_ENEMY_HEROES)) do
        if Actions.ValidTarget(unit) then
            visible[unit:GetPlayerID()]=true
            hazards[#hazards+1]={point=unit:GetLocation(),radius=math.max(400,unit:GetAttackRange()+160)}
        end
    end
    for _, id in ipairs(GetTeamPlayers(enemy)) do
        local last = GetHeroLastSeenInfo(id)
        if not visible[id] and IsHeroAlive(id) and last and last[1] and last[1].time_since_seen < 7 then
            hazards[#hazards+1] = {point=last[1].location, radius=750}
        end
    end
    for _, tp in pairs(GetIncomingTeleports() or {}) do
        if tp.playerid ~= nil and tp.playerid >= 0 and GetTeamForPlayer(tp.playerid) == enemy and tp.location then
            hazards[#hazards+1] = {point=tp.location, radius=1100}
        end
    end
    state.hazards = hazards
    state.allies=GetUnitList(UNIT_LIST_ALLIED_HEROES)
    local mission,target=Handoff.Mission(bot,DotaTime(),state.allies)
    if mission then return mission,target end
    local base = Base.GetBaseThreatSnapshot(nil, bot)
    if base and base.hardEmergency and Handoff.CanReachBase(bot) then return 'base_emergency',GetAncient(bot:GetTeam()) end
    if J.Retreat.ShouldYield(bot,J.Retreat.HIGH) then return 'high_retreat' end
    if J.IsRoshanCommitmentActive(bot) then return 'roshan_commitment' end
    if Push.ShouldPreserve(bot) then return 'native_push' end
end

local function ReadCamps(bot, state, now)
    if now < (state.catalogAt or -90) then return end
    state.camps = {}
    local catalog = {total=0,own=0,size=0}
    state.campCatalog = catalog
    for _, camp in pairs(GetNeutralSpawners() or {}) do
        catalog.total = catalog.total+1
        if camp.team == bot:GetTeam() then
            catalog.own = catalog.own+1
            if camp.type == 'small' or camp.type == 'medium' or camp.type == 'large' then
                catalog.size = catalog.size+1
                -- 优先在营心看怪；营心有树时，选仍在营内的可走点。
                if camp.location then
                    local center = camp.location
                    camp.entries = {center}
                    for i=0,7 do
                        local angle = i*math.pi/4
                        camp.entries[#camp.entries+1] = center+Vector(120*math.cos(angle),120*math.sin(angle),0)
                    end
                    state.camps[#state.camps+1] = camp
                end
            end
        end
    end
    state.catalogAt = #state.camps > 0 and math.huge or now+10
end

-- 地形结果短暂缓存（含全不可走）；按当波接近方向选营口。
local function Entrance(bot, camp, from, now)
    if now >= (camp.checkAt or -90) then
        camp.checkAt, camp.open = now+10, {}
        for _, p in ipairs(camp.entries) do
            if IsLocationPassable(p) then camp.open[#camp.open+1] = p end
        end
    end
    local best, bestDist
    for _, p in ipairs(camp.open) do
        local d = distance(from,p)
        if (not camp.blockedEntry or (camp.blockedEntry[p] or -90)<=now) and (not bestDist or d<bestDist) then
            best,bestDist=p,d
            if p==camp.location then break end
        end
    end
    if not camp.logged then
        WaveLog.Catalog(bot,camp,best)
        camp.logged=true
    end
    return best
end

local function ReturnPoint(bot,state)
    local front=GetLaneFrontLocation(bot:GetTeam(),state.lane,-100)
    if front and IsLocationPassable(front) then return front end
    return state.anchor
end

local function LaneCoordinates(lane, point)
    local info, offset = GetAmountAlongLane(lane, point)
    if type(info) == 'table' then return info.amount,info.distance end
    return info,offset
end

local function IsLaneUnit(unit)
    if not Actions.ValidTarget(unit) then return false end
    local name=unit:GetUnitName()
    return name:find('npc_dota_creep_goodguys_',1,true)==1 or name:find('npc_dota_creep_badguys_',1,true)==1
        or name:find('npc_dota_goodguys_siege',1,true)==1 or name:find('npc_dota_badguys_siege',1,true)==1
end

local function Marker(unit,name)
    local index=unit:GetModifierByName(name)
    return type(index)=='number' and index>=0 and unit:GetModifierStackCount(index) or 0
end

-- 只在可见兵上读出兵队列；路点尚未初始化时以本路曲线判断位置。
local function Formation(unit,lane)
    local value=Marker(unit,'modifier_thd_chen_farm_wave')
    local nativeLane=value%4
    if nativeLane~=0 and nativeLane~=lane then return nil end
    local amount,offset=LaneCoordinates(lane,unit:GetLocation())
    if amount and (nativeLane==lane or (offset and offset<520)) then
        return amount,value>=4 and math.floor(value/4)-1 or nil
    end
end

-- 从本队视野找下一批敌兵及其将接触的友兵。沿兵线插值，避免把弯道的野区中点当成接线点。
local function VisibleMeeting(state,oldUnits,now,expected,allowLater)
    local enemy,enemyAmount,nearest,bestBatch,engaged
    for _,u in ipairs(GetUnitList(UNIT_LIST_ENEMY_CREEPS)) do
        if IsLaneUnit(u) then
            local p=u:GetLocation()
            local amount,batch=Formation(u,state.lane)
            local d=distance(state.anchor,p)
            local eligible=expected and batch and (batch==expected or (allowLater and batch>expected))
                or (not expected and not oldUnits[u])
            local priority=batch or 0
            if amount and eligible then
                local victim=u:GetAttackTarget()
                local fighting=Actions.ValidTarget(victim) and victim:GetTeam()==GetTeam()
                    and GetUnitToUnitDistance(u,victim)<=u:GetAttackRange()+120
                if not nearest or priority<bestBatch or (priority==bestBatch
                    and ((fighting and not engaged) or (fighting==engaged and d<nearest))) then
                    enemy,enemyAmount,nearest,bestBatch,engaged=u,amount,d,priority,fighting
                end
            end
        end
    end
    if not enemy then return end
    local ep=enemy:GetLocation()
    if engaged then
        return {point=ep,due=now,source='engaged',enemy=enemy,batch=bestBatch}
    end
    local ally,allyAmount
    nearest=nil
    for _,u in ipairs(GetUnitList(UNIT_LIST_ALLIED_CREEPS)) do
        if IsLaneUnit(u) then
            local ap=u:GetLocation()
            local amount=Formation(u,state.lane)
            local d=distance(ap,ep)
            local victim=u:GetAttackTarget()
            if amount and IsLaneUnit(victim) and victim:GetTeam()==enemy:GetTeam()
                and GetUnitToUnitDistance(u,victim)<=u:GetAttackRange()+120 then
                local _,batch=Formation(victim,state.lane)
                if victim==enemy or (batch and batch==bestBatch) then
                    return {point=victim:GetLocation(),due=now,source='engaged',enemy=victim,batch=bestBatch}
                end
            end
            -- 已经擦身而过的友兵不会折返交锋，近到能出手的除外。
            if amount and ((enemyAmount-amount)*state.laneDirection>=0
                or d<=math.max(enemy:GetAttackRange(),u:GetAttackRange())) and (not nearest or d<nearest) then
                ally,allyAmount,nearest=u,amount,d
            end
        end
    end
    if not ally then
        local front=GetLaneFrontLocation(GetTeam(),state.lane,0)
        return {point=front or ep,source='visible_wave',enemy=enemy,batch=bestBatch}
    end
    local ap=ally:GetLocation()
    local reach=math.max(enemy:GetAttackRange(),ally:GetAttackRange())
    if nearest<=reach then return {point=ep,due=now,source='engaged',enemy=enemy,batch=bestBatch} end
    local es=math.max(1,enemy:GetCurrentMovementSpeed())
    local as=math.max(1,ally:GetCurrentMovementSpeed())
    local mid=GetLocationAlongLane(state.lane,(enemyAmount+allyAmount)*0.5)
    local length=math.max(1,distance(ep,mid)+distance(ap,mid))
    local eta=math.max(0,length-reach)/(es+as)
    local point=GetLocationAlongLane(state.lane,enemyAmount+(allyAmount-enemyAmount)*es*eta/length)
    return {point=point,due=now+eta,source='converging',enemy=enemy,batch=bestBatch}
end

local function WaveTargets(bot, state)
    local target, bestHits = nil, math.huge
    local choices = {}
    local claimed = {}
    for _, ally in ipairs(bot:GetNearbyHeroes(1500,false,BOT_MODE_NONE)) do
        local victim = ally:GetAttackTarget()
        if ally ~= bot and victim then claimed[victim] = true end
    end
    for creep in pairs(state.seen) do
        if Attackable(creep) and not claimed[creep] then
            local hits = math.ceil(creep:GetHealth()/math.max(1,creep:GetActualIncomingDamage(bot:GetAttackDamage(), DAMAGE_TYPE_PHYSICAL)))
            choices[creep]=hits
            if not target or hits < bestHits or (hits == bestHits and GetUnitToUnitDistance(bot,creep)<GetUnitToUnitDistance(bot,target)) then
                target, bestHits = creep, hits
            end
        end
    end
    -- 能一击收走的先收。否则从安全的攻击距离接近聚集的兵，优先处理耐打目标。
    local fastTarget=target
    if target and bestHits>1 then
        local bestCoverage,bestDurability,bestDistance=0,0,math.huge
        local e=bot:GetAbilityByName('ability_thdots_chen03')
        local ready=e and e:GetLevel()>0 and e:GetCooldownTimeRemaining()<=2 and bot:GetMana()>=0.55*bot:GetMaxMana()
        local radius=ready and math.max(0,2*e:GetSpecialValueInt('radius')-bot:GetAttackRange()) or 0
        for creep,hits in pairs(choices) do
            local coverage=0
            if radius>0 then
                for other in pairs(choices) do
                    if GetUnitToUnitDistance(creep,other)<=radius then coverage=coverage+1 end
                end
            end
            local d=GetUnitToUnitDistance(bot,creep)
            if coverage>bestCoverage or (coverage==bestCoverage and (hits>bestDurability or (hits==bestDurability and d<bestDistance))) then
                fastTarget,bestCoverage,bestDurability,bestDistance=creep,coverage,hits,d
            end
        end
    end
    return target, fastTarget
end

-- 观察只读己方可见信息；交战、撤退和守塔不影响同一波的观察时钟。
local function ObserveWave(bot, state, lane, now)
    local closest, closestDist = nil, math.huge
    local seen,batches,newUnit={}, {}, false
    local same,sameDist=nil,math.huge
    for _,creep in ipairs(bot:GetNearbyLaneCreeps(1500,true)) do
        local amount,batch
        if IsLaneUnit(creep) then amount,batch=Formation(creep,lane) end
        if amount and (not state.waveBatch or not batch or batch>=state.waveBatch) then
            seen[creep]=true
            batches[creep]=batch
            local dist=GetUnitToUnitDistance(bot,creep)
            if dist<closestDist then closest,closestDist=creep,dist end
            if batch and batch==state.waveBatch and dist<sameDist then same,sameDist=creep,dist end
        end
    end
    closest=same or closest
    local batch=closest and batches[closest]
    for u in pairs(seen) do
        if batch and batches[u]~=batch then seen[u]=nil
        elseif not state.seen[u] then newUnit=true end
    end
    state.seen=seen
    if closest then
        local freshAfterClear=state.waveAt and state.clearWave==state.waveAt
            and not state.waveUnits[closest]
        local changed=batch and state.waveBatch and batch~=state.waveBatch
        local heuristic=state.waveAt and not (batch and state.waveBatch) and (freshAfterClear
            or (newUnit and now-state.waveAt>=WAVE_PERIOD-2 and not state.waveUnits[closest]))
        if not state.waveAt or changed or heuristic then
            -- 刚回到线上可能只看见半波兵。只有在附近持续观察时才按完整波间隔预算。
            local watching = state.waveSampleAt and now-state.waveSampleAt<1.5
                and distance(state.waveSampleFrom,closest:GetLocation())<1500
            state.waveAt,state.waveUnits,state.waveBatch = now,{},batch
            state.fallbackDue = now + WAVE_PERIOD - (watching and 0 or 8)
            state.waveDue = state.fallbackDue
            WaveLog.Start(bot,state,now,state.waveDue,lane,closest)
        elseif state.clearWave and state.clearWave==state.waveAt then
            WaveLog.Block(bot,state,now,'lane_creeps_visible_again')
        end
        state.waveBatch=state.waveBatch or batch
        for unit in pairs(seen) do state.waveUnits[unit]=true end
        state.anchor = closest:GetLocation()
        state.lastWaveSeen, state.clearWave = now, nil
    elseif state.anchor then
        -- 用实际观察门槛记录失联原因；已经确认为清线的窗口保留原来的有效期。
        if now-state.lastWaveSeen >= 3 then
            if state.clearWave~=state.waveAt then WaveLog.Note(state,'last_seen_too_old') end
        elseif GetUnitToLocationDistance(bot,state.anchor)>=900 then
            if state.clearWave~=state.waveAt then WaveLog.Note(state,'away_from_wave') end
        elseif not IsRadiusVisible(state.anchor,180) then
            if state.clearWave~=state.waveAt then WaveLog.Note(state,'wave_out_of_vision') end
        else
            if state.clearWave~=state.waveAt then state.clearedAt=now end
            state.clearWave = state.waveAt
            WaveLog.Confirmed(bot,state,now)
        end
    end
    -- 只比较同一波连续可见的血量；离开视野不能算作清兵。技能已经打出的伤害也反映在剩余血量里。
    local hp={}
    for u in pairs(seen) do hp[u]=u:GetHealth() end
    local sample=state.waveHP
    if sample and sample.wave==state.waveAt and now-sample.at<1.6 and next(sample.hp) then
        local lost,observed=0,false
        for u,before in pairs(sample.hp) do
            local after=hp[u]
            if not after and (u:IsNull() or not u:IsAlive()) then after=0 end
            if after~=nil then lost=lost+math.max(0,before-after); observed=true end
        end
        if observed then
            sample.seconds=sample.seconds+now-sample.at
            sample.loss=sample.loss+lost
            if sample.seconds>=1.5 and sample.loss>0 then
                state.clearRate,state.rateAt=sample.loss/sample.seconds,now
            end
        end
    else
        sample={wave=state.waveAt,seconds=0,loss=0}
    end
    sample.hp,sample.at=hp,now
    state.waveHP=sample
    state.waveSampleAt, state.waveSampleFrom = now, bot:GetLocation()
    return closest
end

-- 未知营先按可击杀的小怪估算；看见同类营后用实际耐久校准。只用本队视野。
local scoutHealth={small=250,medium=350,large=500}
local function FirstKill(bot,state,camp,target,walk)
    local attack=math.max(1,bot:GetAttackDamage())
    local interval=bot:GetSecondsPerAttack()
    local hp=target and target:GetHealth() or (state.knownHealth and state.knownHealth[camp.type]) or scoutHealth[camp.type]
    local hit=target and math.max(1,target:GetActualIncomingDamage(attack,DAMAGE_TYPE_PHYSICAL)) or attack
    local hits=math.ceil(hp/hit)
    local first=math.min(interval,bot:GetAttackPoint())
    local normal=first+(hits-1)*interval
    local e=target and bot:GetAbilityByName('ability_thdots_chen03')
    if e and e:GetLevel()>0 and not bot:IsSilenced() and not target:IsMagicImmune()
        and bot:GetMana()>=math.max(e:GetManaCost(),0.55*bot:GetMaxMana()) and e:GetCooldownTimeRemaining()<=walk
        and state.farmSpellSafe and (bot:GetAttackRange()<=2*e:GetSpecialValueInt('radius')
            or GetUnitToUnitDistance(bot,target)<=2*e:GetSpecialValueInt('radius')) then
        local damage=target:GetActualIncomingDamage(2*e:GetSpecialValueInt('damage'),DAMAGE_TYPE_MAGICAL)
        local remaining=math.ceil(math.max(0,hp-damage)/hit)
        if remaining<hits then
            local withE=e:GetCastPoint()+(remaining>0 and (first+(remaining-1)*interval) or 0)
            if withE<normal then return withE,true end
        end
    end
    return normal,false
end

local function CampBudget(bot,state,camp,from,point,home,target)
    local stop=point
    if target then
        local d=distance(from,point)
        local reach=bot:GetAttackRange()
        stop=d<=reach and from or point+(from-point)*(reach/d)
    end
    local out,back=Travel(bot,from,stop),Travel(bot,stop,home)
    local kill,useE=FirstKill(bot,state,camp,target,out)
    return out+back+kill+RETURN_MARGIN,out,back,kill,useE
end

local function ScanNeutrals(bot,state,now)
    -- 同一帧到达营口时，可直接复用刚从当前位置取得的扫描。
    local origin=bot:GetLocation()
    if state.neutralScanAt==now and distance(state.scannedFrom,origin)==0 then return end
    state.scannedFrom=origin
    state.neutrals=bot:GetNearbyNeutralCreeps(1500)
    state.farmSpellSafe=#bot:GetNearbyHeroes(1000,true,BOT_MODE_NONE)==0
    state.neutralScanAt=now
end

local function CampContents(bot,state,camp,from)
    local target, bestTime, occupied = nil, math.huge, false
    local weakest
    for _, unit in ipairs(state.neutrals) do
        if Actions.ValidTarget(unit) and unit:GetTeam()==TEAM_NEUTRAL and distance(camp.location,unit:GetLocation()) <= CAMP_RADIUS then
            occupied = true
            if Attackable(unit) and not unit:IsAncientCreep() and not unit:IsDominated()
                and not J.IsRoshan(unit) and not J.IsTormentor(unit) then
                -- 谁能先拿到补刀看接敌时间、护甲和所需刀数；这个估算只用来选怪。
                local d=math.max(0,distance(from,unit:GetLocation())-bot:GetAttackRange())
                local hit=math.max(1,unit:GetActualIncomingDamage(bot:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL))
                local equivalent=unit:GetMaxHealth()*bot:GetAttackDamage()/hit
                weakest=math.min(weakest or equivalent,equivalent)
                local walk=1.2*d/math.max(100,bot:GetCurrentMovementSpeed())
                local time=walk+FirstKill(bot,state,camp,unit,walk)
                if not target or time<bestTime or (time==bestTime and unit:GetHealth()<target:GetHealth()) then
                    target,bestTime=unit,time
                end
            end
        end
    end
    if weakest then
        state.knownHealth=state.knownHealth or {}
        state.knownHealth[camp.type]=weakest
    end
    return target,occupied
end

-- 只有刷怪区域在本轮视野内才能判空；未知营可以从营口观察。
local function Surveyed(state,camp)
    local p,radius=camp.location,CAMP_RADIUS
    local lo,hi=camp.min,camp.max
    if lo and hi and lo.x and hi.x and distance(lo,p)<850 and distance(hi,p)<850 then
        p=(lo+hi)*0.5
        radius=math.max(100,distance(lo,hi)*0.5)
    end
    return distance(state.scannedFrom,p)+radius<=1500 and IsRadiusVisible(p,radius)
end

local function CampTaken(bot, state, point)
    for _, ally in ipairs(state.allies) do
        if ally ~= bot and Actions.ValidTarget(ally) and GetUnitToLocationDistance(ally, point) <= CAMP_RADIUS then
            local target = ally:GetAttackTarget()
            if Actions.ValidTarget(target) and target:GetTeam()==TEAM_NEUTRAL
                and GetUnitToLocationDistance(target,point)<=CAMP_RADIUS then return true end
        end
    end
    return false
end

-- 用正在打这波兵的友军和当前可用的E估算清线，不把一大波兵固定折算成几秒。
local function WaveSeconds(bot,state,contact)
    local position=contact:GetLocation()
    local walk=1.2*math.max(0,distance(state.scannedFrom,position)-bot:GetAttackRange())/math.max(100,bot:GetCurrentMovementSpeed())
    local e=bot:GetAbilityByName('ability_thdots_chen03')
    local ready=e and e:GetLevel()>0 and not bot:IsSilenced() and e:GetCooldownTimeRemaining()<=walk
        and bot:GetMana()>=math.max(e:GetManaCost(),bot:GetMaxMana()*0.55)
    local range=ready and math.max(0,2*e:GetSpecialValueInt('radius')-bot:GetAttackRange()) or 0
    local hp,credit,covered,kills,saved=0,0,0,0,0
    for u in pairs(state.seen) do
        if Attackable(u) then
            local health=u:GetHealth()
            hp=hp+health
            if ready and not u:IsMagicImmune() and GetUnitToUnitDistance(u,contact)<=range then
                local damage=math.min(health,u:GetActualIncomingDamage(2*e:GetSpecialValueInt('damage'),DAMAGE_TYPE_MAGICAL))
                local hit=math.max(1,u:GetActualIncomingDamage(bot:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL))
                credit,covered=credit+damage,covered+1
                if damage>=health then kills=kills+1 end
                saved=saved+math.ceil(health/hit)-math.ceil((health-damage)/hit)
            end
        end
    end
    if kills<2 and (covered<3 or saved*bot:GetSecondsPerAttack()<2) then credit=0 end
    local dps=contact:GetActualIncomingDamage(bot:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL)/math.max(0.2,bot:GetSecondsPerAttack())
    for _,ally in ipairs(bot:GetNearbyLaneCreeps(1500,false)) do
        local victim=ally:GetAttackTarget()
        if victim and state.seen[victim] and Attackable(victim) then
            dps=dps+victim:GetActualIncomingDamage(ally:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL)/math.max(0.2,ally:GetSecondsPerAttack())
        end
    end
    if state.clearRate and DotaTime()-state.rateAt<=60 then
        -- 当前波的实际掉血速度优先；刚接触时保留当前攻击力、友兵和装备变化的影响。
        local observed=state.waveHP.seconds>=1.5 and 0.75 or 0.5
        dps=dps*(1-observed)+state.clearRate*observed
    end
    return walk+math.max(0,hp-credit)/math.max(1,dps)
end

local function FindCamp(bot,state,now,preview,from,home,laneSeconds)
    local best
    local scan = {time=now,catalog=state.campCatalog,passable=0,rejects={},laneSeconds=laneSeconds}
    for _,camp in ipairs(state.camps) do
        local entry = Entrance(bot,camp,from,now)
        local center = camp.location
        local target,occupied = CampContents(bot,state,camp,from)
        local point = target and target:GetLocation() or entry
        local gate
        if entry then scan.passable=scan.passable+1 end
        if not point then gate='no_entrance'
        elseif (state.retry[camp] or -90)>now then gate='retry_cooldown'
        elseif not SafeRoute(state,from,point) then gate='outbound_unsafe'
        elseif not SafeRoute(state,point,home) then gate='return_unsafe'
        elseif CampTaken(bot,state,center) then gate='ally_claim'
        elseif not target and occupied then gate='no_attackable_neutral'
        elseif not target and distance(state.scannedFrom,entry)<=SCOUT_ARRIVAL and Surveyed(state,camp) then
            gate='visible_empty'
            state.retry[camp]=(math.floor(now/60)+1)*60
        else
            local budget,out,back,swing=CampBudget(bot,state,camp,from,point,home,target)
            local total=laneSeconds+budget
            if now+total>=state.waveDue then
                gate=now+total-swing>=state.waveDue and 'travel_exceeds_window' or 'no_first_kill_window'
            end
            local item={camp=camp,entry=entry or point,canScout=entry~=nil,target=target,home=home,outward=out,
                killBasis=target and 'visible_hp' or (state.knownHealth and state.knownHealth[camp.type] and 'observed_type' or 'scout_estimate'),
                back=back,total=total,swing=swing,gate=gate}
            if not gate and (not best or total<best.total) then best=item end
            if not scan.cost or total<scan.cost.total then scan.cost=item end
        end
        if gate then scan.rejects[gate]=(scan.rejects[gate] or 0)+1 end
        if point then
            local d=distance(from,point)
            if not scan.nearestDist or d<scan.nearestDist then
                scan.nearest,scan.nearestDist,scan.nearestLane,scan.nearestGate=camp,d,distance(point,home),gate or 'eligible'
            end
        end
    end
    if best then scan.cost=best end
    if state.waveLog then
        if preview then state.waveLog.preview=scan else state.waveLog.scan=scan end
    end
    if best then return best,'camp_selected' end
    if #state.camps==0 then return nil,'no_own_normal_camps' end
    if scan.cost then return nil,scan.cost.gate end
    return nil,scan.nearestGate or 'no_entrance'
end

local function Task(reason, key, point, target, score, deadline)
    return {provider='farm', mode=BOT_MODE_FARM, reason=reason, key=key, intent=target and 'attack' or 'move',
        location=point, target=target, score=score, deadline=deadline, validUntil=DotaTime()+1, tolerance=100}
end

-- 同一趟路只借用最近一次扫描的候选。野怪阵亡和回程截止在每次 Think 重新判断。
local function EndTrip(bot,state,now,reason)
    if state.trip then
        WaveLog.Trip(bot,state.trip,now,'end',reason)
        state.trip=nil
        state.plan=nil
    end
end

local function BeginReturn(bot,trip,now,reason)
    if not trip.returning then
        trip.returning=true
        WaveLog.Trip(bot,trip,now,'return',reason)
    end
end

-- 接线凭据独立于模式所有权。读的是橙本人对可见线兵的实际伤害，普攻和范围技能共用。
local function CheckLaneHit(bot,state,now)
    local pending=state.receive
    if not pending then return end
    local token=Marker(bot,'modifier_thd_chen_farm_hit_'..pending.lane)
    local batch=math.floor(token/256)-1
    if token==pending.hitBaseline or batch<pending.nextBatch then return end
    pending.hitBatch=batch
    local reason=batch==pending.nextBatch and 'next_wave_hit' or 'later_wave_hit'
    WaveLog.Trip(bot,pending,now,'lane_hit',reason)
    -- 下一拨已错过时，实际接到更晚一拨才能开始新的循环；旧波保持漏接。
    state.receive,state.plan,state.plannedAt=nil,nil,nil
    state.order=nil
    if state.trip==pending then EndTrip(bot,state,now,reason) end
end

local function ReceiveAction(bot,state,trip,now)
    local origin,home=bot:GetLocation(),trip.home
    local m=state.receiveMeeting
    local wave=m and m.enemy
    if Attackable(wave) and GetUnitToUnitDistance(bot,wave)<=1500 and
        (m.source=='engaged' or m.source=='visible_wave' or distance(origin,home)<=ARRIVAL or GetUnitToUnitDistance(bot,wave)<=bot:GetAttackRange()+100)
        and SafeRoute(state,origin,wave:GetLocation()) then
        return Task('receive_wave',trip.key..'/receive/'..tostring(wave),wave:GetLocation(),wave,0.54,math.huge)
    end
    if not SafeRoute(state,origin,home) then EndTrip(bot,state,now,'return_unsafe'); return nil end
    if distance(origin,home)<=ARRIVAL then
        if not trip.atMeeting then
            trip.atMeeting=true
            WaveLog.Trip(bot,trip,now,'at_meeting','awaiting_lane_hit')
        end
        EndTrip(bot,state,now,'awaiting_lane_hit')
        return nil
    end
    return Task('return_lane',trip.key..'/return',home,nil,0.54,math.huge)
end

local function TripAction(bot,state,now)
    local trip=state.trip
    local origin,home=bot:GetLocation(),trip.home
    local leaveAt=trip.waveDue-Travel(bot,origin,home)-RETURN_MARGIN
    local camp,entry=trip.camp,trip.entry
    if not trip.returning then
        local target,occupied=CampContents(bot,state,camp,origin)
        local atEntry=trip.canScout and distance(origin,entry)<=SCOUT_ARRIVAL
        -- 到营心附近复扫一次；路上已见到可打野怪就直接切换攻击。
        local rescan=atEntry and not target
        if rescan then
            ScanNeutrals(bot,state,now)
            target,occupied=CampContents(bot,state,camp,origin)
        end
        local goal=target and target:GetLocation() or entry
        local d=distance(origin,goal)
        if not trip.arrived and (atEntry or (target and d<=bot:GetAttackRange()+90)) then
            trip.arrived=true
            WaveLog.Trip(bot,trip,now,'arrive','in_range')
        end
        if rescan then
            WaveLog.Trip(bot,trip,now,'camp_rescan',target and 'target_visible' or occupied and 'occupied' or 'none_visible')
        end
        if state.wave and not (trip.laneRelease and trip.oldUnits[state.wave])
            and (trip.oldUnits[state.wave] or not state.meeting) then BeginReturn(bot,trip,now,'lane_wave_visible')
        elseif now>=leaveAt then BeginReturn(bot,trip,now,'return_due')
        elseif trip.taken then BeginReturn(bot,trip,now,'ally_claim')
        elseif not SafeRoute(state,origin,goal) or not SafeRoute(state,origin,home) then
            EndTrip(bot,state,now,'jungle_route_threat'); return nil
        elseif not target and not trip.canScout then BeginReturn(bot,trip,now,'no_scout_point')
        elseif not target and atEntry then
            local empty=not occupied and Surveyed(state,camp)
            state.retry[camp]=empty and (math.floor(now/60)+1)*60 or now+6
            BeginReturn(bot,trip,now,empty and 'camp_empty' or 'no_visible_target')
        else
            -- 窗口内能收到几只就收几只；上面的回线截止每次按当前位置计算。
            local need,_,_,_,useE=CampBudget(bot,state,camp,origin,goal,home,target)
            if now+need>=trip.waveDue then
                BeginReturn(bot,trip,now,'no_first_kill_window')
            elseif not trip.paused and now-trip.progressAt>3 and d>(target and bot:GetAttackRange()+90 or SCOUT_ARRIVAL) then
                camp.blockedEntry=camp.blockedEntry or {}
                camp.blockedEntry[trip.entry]=now+60
                BeginReturn(bot,trip,now,'no_approach_progress')
            else
                if (target and d<=bot:GetAttackRange()+90) or d+64<trip.bestDist or target~=trip.lastTarget then
                    trip.progressAt,trip.bestDist=now,d
                end
                trip.lastTarget=target
                trip.eTarget=useE and target or nil
                local task=Task(target and 'clear_camp' or 'approach_camp',trip.key..'/'..tostring(target or 'approach'),
                    goal,target,0.51,leaveAt)
                if not target then task.tolerance=SCOUT_ARRIVAL end
                return task
            end
        end
    end
    return ReceiveAction(bot,state,trip,now)
end

local function SampleLane(bot, state, now)
    if now<0 or not bot:IsAlive() or now<(state.nextObservation or -90) then return end
    state.nextObservation,state.observedAt=now+SCAN_INTERVAL,now
    state.plan,state.rush=nil,nil
    local lane = bot:GetAssignedLane()
    local role = Roles.GetAssignedPosition(bot)
    local validLane = lane==LANE_TOP or lane==LANE_MID or lane==LANE_BOT
    if not validLane or (role~=Roles.POSITION_SAFE_CORE and role~=Roles.POSITION_MID and role~=Roles.POSITION_OFF_CORE) then
        state.laneGate=validLane and 'not_core' or 'no_assigned_lane'
        EndTrip(bot,state,now,state.laneGate)
        return
    end
    state.laneGate=nil
    if state.lane ~= lane then
        EndTrip(bot,state,now,'lane_changed')
        WaveLog.Finish(bot,state,now,'lane_changed')
        state.lane, state.trip, state.waveAt, state.anchor, state.seen = lane, nil, nil, nil, {}
        state.receive,state.receiveMeeting,state.waveBatch=nil,nil,nil
        state.clearWave,state.waveSampleAt,state.waveHP,state.clearRate=nil,nil,nil,nil
        local base=J.GetTeamFountain()
        state.laneDirection=distance(base,GetLocationAlongLane(lane,0))<distance(base,GetLocationAlongLane(lane,1)) and 1 or -1
        WaveLog.Lane(bot,lane)
    end
    state.wave = ObserveWave(bot,state,lane,now)
    local trip=state.receive
    state.meeting=nil
    local activeWave=state.waveAt and (state.wave or (state.clearWave==state.waveAt
        and now<=math.max(state.waveDue,state.fallbackDue)+SCAN_INTERVAL))
    if trip then
        state.receiveMeeting=VisibleMeeting(state,trip.oldUnits,now,trip.nextBatch,
            now>=trip.fallbackDue+WAVE_PERIOD or (state.waveBatch and state.waveBatch>trip.nextBatch))
        if trip.waveAt==state.waveAt then state.meeting=state.receiveMeeting end
    elseif activeWave then
        state.meeting=VisibleMeeting(state,state.waveUnits,now,state.waveBatch and state.waveBatch+1,false)
    end
    local m=state.meeting
    if trip then
        local meeting=state.receiveMeeting
        if meeting and meeting.due then trip.lastPoint,trip.lastPointAt=meeting.point,now end
        if meeting and meeting.source=='engaged' and not trip.contactAt then trip.contactAt=now end
        local recent=trip.lastPointAt and now-trip.lastPointAt<=3 and trip.lastPoint
        local front=GetLaneFrontLocation(bot:GetTeam(),state.lane,-100)
        if front and not IsLocationPassable(front) then front=nil end
        if not meeting and not trip.returning and trip.laneRelease=='unsafe_lane'
            and front and not SafeRoute(state,bot:GetLocation(),front) then front=nil end
        trip.home=meeting and meeting.point or recent or front or trip.fallbackHome
        trip.waveDue=math.min(trip.contactAt or (meeting and meeting.due or trip.fallbackDue),trip.resumeDue or math.huge)
        trip.clock=trip.contactAt and 'engaged' or (meeting and meeting.due and meeting.source or 'fallback')
        trip.returnSource=meeting and meeting.source or (recent and 'last_meeting' or (front and 'lane_front' or 'fallback_home'))
        if state.trip==trip and trip.returning and now>=(trip.nextTargetLog or 0)
            and (trip.loggedSource~=trip.returnSource or not trip.loggedHome or distance(trip.loggedHome,trip.home)>300) then
            WaveLog.Trip(bot,trip,now,'return_target',trip.returnSource)
            trip.loggedSource,trip.loggedHome,trip.nextTargetLog=trip.returnSource,trip.home,now+2
        end
        if state.follow and state.follow.wave==trip.waveAt then state.follow.due=trip.waveDue end
    end
    if state.waveAt and (not trip or trip.waveAt==state.waveAt) then
        state.waveDue=m and m.due or state.fallbackDue
        if state.waveLog then
            state.waveLog.due,state.waveLog.clock=state.waveDue,m and m.due and m.source or 'fallback'
        end
    end
end

local function Plan(bot, state, now)
    local wave=state.wave
    if not wave and not state.waveLog then WaveLog.NoObservation(bot,state,now,'no_visible_lane_wave') end
    local gap = state.clearWave and state.clearWave == state.waveAt and state.usedWave ~= state.waveAt
        and now < state.waveDue
    if not wave and state.clearWave and state.clearWave==state.waveAt and not gap and not state.trip then
        local reason = state.usedWave==state.waveAt and 'already_used' or 'wave_deadline'
        WaveLog.Decision(bot,state,now,reason)
    end
    if not state.receive and not gap and not wave then return nil end
    local safety,objective = RefreshSafety(bot,state)
    if safety then
        WaveLog.Handoff(bot,state,now,safety,objective)
        WaveLog.Decision(bot,state,now,safety)
        EndTrip(bot,state,now,safety); return nil
    end
    if state.receive and not state.trip then
        WaveLog.Decision(bot,state,now,'awaiting_lane_hit')
        return ReceiveAction(bot,state,state.receive,now)
    end
    local creep,fast,laneRelease
    if wave and not state.trip then
        if not SafeRoute(state,bot:GetLocation(),wave:GetLocation()) then laneRelease='unsafe_lane'
        else
            for _,ally in pairs(state.allies) do
                if ally~=bot and Actions.ValidTarget(ally) and not ally:IsIllusion() and state.seen[ally:GetAttackTarget()] then
                    local role=Roles.GetAssignedPosition(ally)
                    if role==Roles.POSITION_SAFE_CORE or role==Roles.POSITION_MID or role==Roles.POSITION_OFF_CORE then
                        laneRelease='core_receiving_wave'; break
                    end
                end
            end
        end
        if laneRelease then
            gap=state.usedWave~=state.waveAt and now<state.waveDue
        else
            creep,fast=WaveTargets(bot,state)
            if not creep then return nil end
        end
    end
    ScanNeutrals(bot,state,now)
    if state.trip then
        if gap and state.trip.waveAt~=state.waveAt then WaveLog.Decision(bot,state,now,'previous_trip_active') end
        state.trip.taken = CampTaken(bot,state,state.trip.camp.location)
        return nil
    end
    ReadCamps(bot,state,now)
    local fallbackHome=ReturnPoint(bot,state)
    if laneRelease=='unsafe_lane' and not SafeRoute(state,state.scannedFrom,fallbackHome) then fallbackHome=state.scannedFrom end
    local home=state.meeting and state.meeting.point or fallbackHome
    if wave and not laneRelease then
        if fast and SafeRoute(state,state.scannedFrom,fast:GetLocation()) then
            -- 只要理想清线能腾出插营时间就提前接兵，清完还要按当时状态重新算整趟。
            local laneSeconds=WaveSeconds(bot,state,fast)
            local option=FindCamp(bot,state,now,true,fast:GetLocation(),home,laneSeconds)
            if option then
                state.rush={wave=state.waveAt,untilAt=now+SCAN_INTERVAL+0.05}
                if state.waveLog and not state.waveLog.rushAt then
                    state.waveLog.rushAt,state.waveLog.rushCamp,state.waveLog.rushClear=now,option.camp,laneSeconds
                end
                return Task('fast_wave','fast/'..state.waveAt..'/'..tostring(fast),fast:GetLocation(),fast,0.56,state.waveDue)
            end
        end
        if not J.IsInLaningPhase() and creep and SafeRoute(state,state.scannedFrom,creep:GetLocation()) then
            return Task('collect_wave','wave/'..tostring(creep)..'/'..state.waveAt,creep:GetLocation(),creep,0.49,now+10)
        end
        return nil
    end
    if not gap then return nil end
    if not state.waveBatch then WaveLog.Decision(bot,state,now,'wave_batch_unknown'); return nil end
    local choice,reason=FindCamp(bot,state,now,false,state.scannedFrom,home,0)
    WaveLog.Decision(bot,state,now,reason)
    if not choice then return nil end
    local key='camp/'..state.waveAt
    local target=choice.target
    local point=target and target:GetLocation() or choice.entry
    local task=Task(target and 'clear_camp' or 'approach_camp',key..'/'..tostring(target or 'approach'),point,target,0.51,state.waveDue)
    if not target then task.tolerance=SCOUT_ARRIVAL end
    task.newTrip={camp=choice.camp,entry=choice.entry,canScout=choice.canScout,home=home,waveAt=state.waveAt,waveDue=state.waveDue,key=key,
        lane=state.lane,sourceBatch=state.waveBatch,nextBatch=state.waveBatch+1,laneRelease=laneRelease,
        clearedAt=not laneRelease and state.clearedAt or nil,
        fallbackHome=fallbackHome,fallbackDue=state.fallbackDue,clock=state.meeting and state.meeting.due and state.meeting.source or 'fallback',
        returnSource=state.meeting and state.meeting.source or 'fallback_home'}
    task.budget=choice
    return task
end

local function Current(bot,state,now)
    local busy,objective
    if now>=60 then
        if state.laneGate then busy=state.laneGate else busy,objective=Busy(bot) end
    end
    if now < 60 or busy then
        if busy then
            WaveLog.Handoff(bot,state,now,busy,objective)
            WaveLog.Skipped(bot,state,now,busy)
        end
        EndTrip(bot,state,now,busy or 'opening'); state.plan,state.rush=nil,nil
        return nil
    end
    if state.plannedAt~=state.observedAt then
        state.plannedAt=state.observedAt
        state.plan = Plan(bot, state, now)
        WaveLog.Expire(bot,state,now)
    end
    local task
    if state.trip then task=TripAction(bot,state,now) else task=state.plan end
    if not task then return nil end
    if now >= task.deadline or not Tasks.Valid(bot,task) then
        if task.newTrip then WaveLog.Block(bot,state,now,now>=task.deadline and 'candidate_expired' or 'target_invalid') end
        return nil
    end
    if task.newTrip then
        if state.receive or state.usedWave==state.waveAt then return nil end
        -- 扫描间复用营地，真正报价或执行时仍按当前位置和已经消耗的时间验算。
        local b=task.budget
        local point=task.target and task.target:GetLocation() or b.entry
        if now+CampBudget(bot,state,b.camp,bot:GetLocation(),point,b.home,task.target)>=task.deadline then
            WaveLog.Block(bot,state,now,'attack_window_expired'); return nil
        end
    end
    if task.target then
        local team = task.reason=='clear_camp' and TEAM_NEUTRAL or GetOpposingTeam()
        local rejected
        if not Attackable(task.target) then rejected = 'target_not_attackable'
        elseif task.target:GetTeam()~=team then rejected = 'target_changed_team'
        elseif GetUnitToUnitDistance(bot,task.target)>1500 then rejected = 'target_out_of_range'
        elseif not SafeRoute(state,bot:GetLocation(),task.target:GetLocation()) then rejected = 'route_recheck_failed' end
        if rejected then
            if task.newTrip then WaveLog.Block(bot,state,now,rejected) end
            return nil
        end
    elseif not SafeRoute(state,bot:GetLocation(),task.location) then
        if task.newTrip then WaveLog.Block(bot,state,now,'route_recheck_failed') end
        return nil
    end
    return task
end

function Farm.Desire(bot,protectedDesire)
    local state,now=State(bot),DotaTime()
    SampleLane(bot,state,now)
    CheckLaneHit(bot,state,now)
    WaveLog.ObserveOwner(bot,state,now)
    if not bot:IsAlive() then
        EndTrip(bot,state,now,'dead')
        return Tasks.Offer(bot,'farm',0,nil)
    end
    local held=protectedDesire and protectedDesire()
    local casting=bot:IsAlive() and OrangeCasting(bot)
    if held~=nil or casting then
        state.rush=nil
        if now>=60 then WaveLog.Skipped(bot,state,now,casting and 'casting' or 'protected_lifecycle') end
        if held~=nil then return held end
        return bot:GetActiveMode()==BOT_MODE_FARM and BOT_MODE_DESIRE_ABSOLUTE or BOT_MODE_DESIRE_NONE
    end
    local task = Current(bot,state,now)
    if not task then Debug.Note('no_farm_window'); return Tasks.Offer(bot,'farm',0,nil) end
    Debug.Note(task.reason)
    Debug.Detail('deadline',task.deadline)
    local score, reason = Tasks.OfferExecutable(bot,'farm',Handoff.Desire(bot,task,state),task)
    if task.newTrip then WaveLog.Offer(bot,State(bot),task,score,reason) end
    return score
end

local function Release(bot, reason)
    local state = State(bot)
    -- 只停止本模式实际发出的、仍在执行的同一订单；技能、排队和其它模式接手后的订单归原入口。
    local last = bot.THD_LastIssuedAction
    if last and state.order == last and bot:IsAlive() and bot:GetActiveMode()==BOT_MODE_FARM
        and bot.THD_ExecutionOwner=='farm' and bot:NumQueuedActions()==0
        and not OrangeCasting(bot) and not Actions.Protected(bot) then
        local action = bot:GetCurrentActionType()
        if (action==BOT_ACTION_TYPE_MOVE_TO and bot.THD_ActionIntent and bot.THD_ActionIntent.owner=='farm' and last.kind=='move')
            or (action==BOT_ACTION_TYPE_ATTACK and last.kind=='attack' and bot:GetAttackTarget()==last.target) then
            bot:Action_ClearActions(true)
        end
    end
    state.order = nil
    Tasks.Release(bot,'farm',reason)
end

function Farm.Think(bot)
    local state,now=State(bot),DotaTime()
    SampleLane(bot,state,now)
    CheckLaneHit(bot,state,now)
    if not bot:IsAlive() then return end
    local casting=OrangeCasting(bot)
    if casting or Actions.Protected(bot) then
        state.rush=nil
        if now>=60 then WaveLog.Skipped(bot,state,now,casting and 'casting' or 'protected_lifecycle') end
        return
    end
    local plan = Current(bot,state,now)
    local score, reason
    if plan then
        score,reason = Tasks.OfferExecutable(bot,'farm',Handoff.Desire(bot,plan,state),plan)
        if plan.newTrip then WaveLog.Offer(bot,state,plan,score,reason) end
    end
    if not plan or score <= 0 then
        Release(bot,'farm_window_closed')
        return
    end
    local task, commitReason = Tasks.CommitExecutable(bot,'farm')
    if not task then
        if plan.newTrip then WaveLog.Block(bot,state,now,commitReason or 'commit_rejected') end
        Release(bot,'farm_commit_expired'); return
    end
    local before = Tasks.Capture(bot)
    local accepted
    if task.target then accepted = Actions.Attack(bot,task.target,true,'farm',task)
    else accepted = Actions.Move(bot,task.location,task.tolerance,'move',false,'farm',task) end
    if Tasks.Capture(bot) ~= before then state.order = bot.THD_LastIssuedAction end
    local result = accepted and Tasks.ResultAfter(bot,task,before,nil,task.reason) or {status='BLOCKED',reason='action_rejected'}
    result = Tasks.ReportExecution(bot,'farm',result)
    if state.trip and state.trip.paused and (result.status=='ISSUED' or result.status=='CONTINUING') then
        local trip=state.trip
        trip.paused,trip.progressAt,trip.bestDist=nil,DotaTime(),distance(bot:GetLocation(),trip.entry)
        WaveLog.Trip(bot,trip,DotaTime(),'resume',task.reason)
    end
    if (result.status=='ISSUED' or result.status=='CONTINUING') and state.waveLog
        and (task.reason=='fast_wave' or task.reason=='collect_wave') then
        state.waveLog.attackOrder=state.waveLog.attackOrder or DotaTime()
    end
    if task.newTrip and not state.trip and (result.status=='ISSUED' or result.status=='CONTINUING') then
        state.trip, state.usedWave = task.newTrip, state.waveAt
        state.receive=state.trip
        state.receiveMeeting=state.meeting
        state.trip.hitBaseline=Marker(bot,'modifier_thd_chen_farm_hit_'..state.trip.lane)
        state.trip.oldUnits={}
        for unit in pairs(state.waveUnits) do state.trip.oldUnits[unit]=true end
        state.trip.bestDist=distance(bot:GetLocation(),state.trip.entry)
        state.trip.progressAt=DotaTime()
        state.follow={wave=state.waveAt,due=state.trip.waveDue,lane=state.lane}
        WaveLog.Trip(bot,state.trip,DotaTime(),'depart',task.reason)
        WaveLog.Action(bot,state,task.newTrip,'departure_action',task.reason..'/'..result.status)
    elseif result.status=='BLOCKED' then
        if state.trip and task.reason~='return_lane' then
            BeginReturn(bot,state.trip,DotaTime(),result.reason or 'action_blocked')
        else
            EndTrip(bot,state,DotaTime(),result.reason or 'action_blocked')
            if task.newTrip then
                state.usedWave=state.waveAt
                WaveLog.Action(bot,state,task.newTrip,'blocked_action',result.reason or 'action_rejected')
            end
            Tasks.ReleaseExecution(bot,'farm',result.reason,DotaTime()+1.5)
        end
        state.plan = nil
    end
end

function Farm.End(bot)
    local state = State(bot)
    -- 放开引擎执行权，保留同一波、同一营和原始期限；危险或真实团队任务由当前观测终止。
    local trip=state.trip
    if trip and not trip.paused then
        trip.paused,trip.resumeDue,trip.eTarget=true,math.min(trip.waveDue,trip.resumeDue or math.huge),nil
        WaveLog.Trip(bot,trip,DotaTime(),'pause','mode_end')
    end
    state.plan=nil
    state.plannedAt=nil
    Release(bot,'mode_end')
end

return Farm
