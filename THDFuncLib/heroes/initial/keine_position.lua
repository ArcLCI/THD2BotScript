-- 只为慧音给出一步可以执行的走位，抵达或战况变化后重新交给模式仲裁。
local P={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local K=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/keine_tactics')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Tasks=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/mode_task')
local Defense=require(GetScriptDirectory()..'/THDFuncLib/modes/defend/defend_responders')
local objectives={[BOT_MODE_PUSH_TOWER_TOP]=true,[BOT_MODE_PUSH_TOWER_MID]=true,[BOT_MODE_PUSH_TOWER_BOT]=true,
    [BOT_MODE_DEFEND_TOWER_TOP]=true,[BOT_MODE_DEFEND_TOWER_MID]=true,[BOT_MODE_DEFEND_TOWER_BOT]=true}

local function Available(bot)
    if bot:IsRooted() or bot:IsStunned() or bot:IsHexed() or bot:IsChanneling()
    or bot:GetActiveMode()==BOT_MODE_RETREAT and bot:GetActiveModeDesire()>=BOT_MODE_DESIRE_VERYHIGH
    or J.Retreat.ShouldYield(bot,J.Retreat.HIGH) or J.IsTowerEscapeActive(bot) then return false end
    local siege=Defense.KeineRecallBuilding(bot)
    return not siege or C.Distance(bot,siege)<=900
end

local function Team(c)
    if c.now>=(c.s.keineTeamAt or -90) then
        local heroes,dead={},0
        for _,id in ipairs(GetTeamPlayers(c.bot:GetTeam())) do
            if id~=c.bot:GetPlayerID() and not IsHeroAlive(id) then dead=dead+1 end
        end
        for i=1,5 do
            local u=GetTeamMember(i)
            if u and u~=c.bot and not u:IsNull() then heroes[#heroes+1]=u end
        end
        c.s.keineTeam,c.s.keineDead,c.s.keineTeamAt=heroes,dead,c.now+0.65
    end
    local nearest,distance=nil,math.huge
    for _,u in ipairs(c.s.keineTeam) do
        if C.Valid(u) then
            local d=C.Distance(c.bot,u)
            if d<distance then nearest,distance=u,d end
        end
    end
    return nearest,distance,c.s.keineDead
end

local function PickPair(c,objective)
    local best,threat,rank
    for _,t in ipairs(c.enemies) do
        if C.Enemy(t) then
            for _,u in ipairs(c.allies) do
                if u~=c.bot and C.Valid(u) and not u:IsInvulnerable() then
                    local gap=C.Distance(u,t)
                    local attacked=t:GetAttackTarget()==u
                    local following=K.Follow(c,u,t,true)
                    local closing=t:IsFacingLocation(u:GetLocation(),35) and t:GetMovementDirectionStability()>0.75
                        and GetUnitToLocationDistance(u,t:GetExtrapolatedLocation(0.45))+50<gap
                    if gap<1150 and (following or attacked or closing and (objective or #c.allies>=3 or gap<650)) then
                        local score=(attacked and 3 or 0)+(following and 2 or 0)+math.min(2,u:GetAttackDamage()/180)
                            -gap/1800-C.Distance(c.bot,u)/2200
                        if not rank or score>rank then best,threat,rank=u,t,score end
                    end
                end
            end
        end
    end
    return best,threat
end

local function Candidate(c)
    local bot=c.bot
    local enemyBase=GetAncient(GetOpposingTeam())
    local home=GetAncient(bot:GetTeam())
    local advanced=C.Valid(home) and enemyBase and not enemyBase:IsNull()
        and C.Distance(bot,home)>C.Distance(bot,enemyBase)
    local recent=c.now-(c.s.keineHeadbuttAt or -90)<3.5
    if #c.enemies==0 and not (advanced and c.now>600 or recent) then return end
    local nearest,gap,dead=Team(c)
    local prior=c.s.keinePosition
    local mode=bot:GetActiveMode()
    local objective=objectives[mode] or mode==BOT_MODE_ROAM and prior and prior.objective
    local ally,t=PickPair(c,objective)
    local regroup=advanced and c.now>600 and gap>1150 and (dead>=3 or #c.enemies>=2)
        or recent and not ally and nearest and gap>400
    if nearest and ally and t and gap>500 then
        -- 比较敌方第二人和己方接应到达慧音附近所需的时间。
        local arrival=math.max(0,gap-350)/math.max(1,nearest:GetCurrentMovementSpeed())
        for _,enemy in ipairs(c.enemies) do
            if enemy~=t and C.Enemy(enemy) and
            math.max(0,C.Distance(bot,enemy)-enemy:GetAttackRange())/math.max(1,enemy:GetCurrentMovementSpeed())+0.4<arrival then
                regroup=true;break
            end
        end
    end
    local anchor,point,kind,score
    if regroup then
        anchor=nearest or home
        if not C.Valid(anchor) then return end
        -- 远处队友与回家路线背离时，先走向能守住的己方建筑。
        if C.Valid(home) and gap>1500 and GetUnitToLocationDistance(home,anchor:GetLocation())>C.Distance(home,bot) then anchor=home end
        if gap>1500 and C.Valid(home) then
            if c.now>=(c.s.keineTowersAt or -90) then
                c.s.keineTowers=bot:GetNearbyTowers(1599,false);c.s.keineTowersAt=c.now+0.6
            end
            for _,tower in ipairs(c.s.keineTowers) do
                if C.Valid(tower) and C.Distance(tower,home)<C.Distance(bot,home)
                and C.Distance(bot,tower)<C.Distance(bot,anchor) and C.Count(c.enemies,tower:GetLocation(),500)==0 then anchor=tower end
            end
        end
        point=anchor:GetLocation();kind='regroup';score=0.977
    elseif ally and not c.retreat then
        if C.Distance(bot,t)<=bot:GetAttackRange()+60 and K.AllyFollowing(c,t,false) then return end
        local w=C.Ability(c,'ability_thdots_keine02')
        local e=C.Ability(c,'ability_thdots_keine03')
        local d=t:GetLocation()-ally:GetLocation()
        local length=d:Length2D()
        if length<1 then return end
        local reach=math.min(w:GetCastRange()-55,length*0.55)
        local offset=math.min(reach,math.max(120,length-e:GetCastRange()+45))
        if reach<65 then return end
        point=ally:GetLocation()+d*(offset/length);anchor=ally;kind='cover'
        if C.Count(c.enemies,point,550)>C.Count(c.allies,point,800) then return end
        score=(t:GetAttackTarget()==ally or C.Distance(bot,ally)>w:GetCastRange()) and 0.97 or 0.88
    else return end
    local delta=point-bot:GetLocation()
    local distance=delta:Length2D()
    if distance<(prior and prior.kind==kind and 85 or 145) then return end
    point=bot:GetLocation()+delta*(math.min(460,distance)/distance)
    if not K.ClearPoint(c,point) then return end
    if kind=='regroup' and C.Count(c.enemies,point,420)>C.Count(c.enemies,bot:GetLocation(),420) then return end
    return kind,anchor,t,point,score,objective
end

local function Live(c,task)
    if not task or c.now>=task.deadline or not C.Valid(task.anchor) or not K.ClearPoint(c,task.location) then return false end
    if task.kind=='cover' then
        if not C.Enemy(task.threat) or C.Distance(task.anchor,task.threat)>1250
        or GetUnitToLocationDistance(task.anchor,task.anchorAt)>200 then return false end
        if C.Distance(c.bot,task.threat)<=c.bot:GetAttackRange()+60 and K.Follow(c,task.anchor,task.threat,false) then return false end
    end
    return true
end

function P.Prepare(bot)
    local previous=bot.THD_Initial
    if previous and not previous.keinePosition and DotaTime()<(previous.keinePositionAt or -90) then return end
    if not Available(bot) then
        if bot.THD_Initial then bot.THD_Initial.keinePosition=nil end
        return
    end
    local c=C.Context(bot)
    local s=c.s
    if c.now>=(s.keinePositionAt or -90) then
        local old=s.keinePosition
        local kind,anchor,threat,point,score,objective=Candidate(c)
        s.keinePositionAt=c.now+0.18
        if kind and old and kind==old.kind and anchor==old.anchor and (kind=='regroup' or threat==old.threat)
        and Live(c,old) and (old.location-point):Length2D()<220 and GetUnitToLocationDistance(bot,old.location)>65 then
            old.score=score
        elseif kind then
            s.keinePositionSerial=(s.keinePositionSerial or 0)+1
            s.keinePosition={key='keine:'..kind..':'..s.keinePositionSerial,provider='keine_position',
                kind=kind,anchor=anchor,threat=threat,location=point,anchorAt=anchor:GetLocation(),objective=objective,
                actor=bot,executionVersion=2,mode=BOT_MODE_ROAM,intent='move',score=score,reason='keine_'..kind,
                tolerance=65,stallSeconds=0.9,preparedAt=c.now,deadline=c.now+2.2}
        else s.keinePosition=nil end
    end
    local task=s.keinePosition
    if Live(c,task) and GetUnitToLocationDistance(bot,task.location)>65 then
        task.validUntil=math.min(task.deadline,s.keinePositionAt+0.04)
        return task,task.score
    end
end

function P.Execute(bot,task)
    if Actions.Protected(bot) then return {status='PROTECTED',reason='keine_cast'} end
    if GetUnitToLocationDistance(bot,task.location)<=65 then return {status='COMPLETE',reason='keine_arrived'} end
    local live=P.Prepare(bot)
    if not live or live.key~=task.key then return {status='INVALID',reason='keine_position_lost'} end
    local before=Tasks.Capture(bot)
    Actions.Move(bot,task.location,48,'move',false,'roam')
    return Tasks.ResultAfter(bot,task,before)
end
function P.End(bot,task)
    local s=bot.THD_Initial
    if s and task and s.keinePosition and s.keinePosition.key==task.key then
        s.keinePosition=nil;s.keinePositionAt=DotaTime()+0.22
    end
end
return P
