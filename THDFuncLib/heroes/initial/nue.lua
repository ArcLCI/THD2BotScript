local H = {}
local C = require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E = require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
local Gank = require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/nue_gank')
local Motion = require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local Actions = require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Control = require(GetScriptDirectory()..'/THDFuncLib/control_advice')

local function Launch(c,r,t,point,team,itemEntry)
    if IsYugi04NoDisplacementActive(c.bot) or c.bot:IsRooted() or not C.Cast(c,r,'location',point) then return false end
    local deadline=c.now+r:GetCastPoint()+1.7
    c.s.ufo={point=point,target=t,targetPid=t and t:GetPlayerID() or -1,team=team,expected=team and team.hits,
        opening=team and team.quality,itemEntry=itemEntry,start=c.now,untilAt=deadline}
    -- 发单与实际效果分别验收；只在提交时记录选用的团控半径或道具切入目标。
    if team then
        print(string.format('[BOT][NueR] event=team_order time=%.2f expected=%d radius=%.0f tower_follow=%s x=%.0f y=%.0f depth2=%.0f depth3=%.0f',
            c.now,team.hits,team.radius,tostring(team.underTower),point.x,point.y,team.quality.second,team.quality.third))
    elseif itemEntry then
        print(string.format('[BOT][NueR] event=item_entry_order time=%.2f target_pid=%d',c.now,t:GetPlayerID()))
    end
    c.s.holdUntil=deadline
    c.s.spacing=nil
    return true
end

function H.Lifecycle(c)
    local flight=c.s.ufo
    if not flight then return end
    local r=C.Ability(c,'ability_thdots_nue04')
    -- 击杀可在落地当帧刷新 R，用已经观察到的起飞区分刷新与前摇中断。
    local inPhase=r:IsInAbilityPhase()
    local airborne=c.bot:HasModifier('modifier_thdots_nue04_states')
    local gank=c.build.profile=='damage'
    if not inPhase and (airborne or not r:IsCooldownReady()) then flight.launched=true end
    if inPhase and not flight.launched and gank and Gank.AbortWindup(c,r,flight) then
        if flight.team or flight.itemEntry then
            local event=flight.team and 'team_cancel' or 'item_entry_cancel'
            print(string.format('[BOT][NueR] event=%s time=%.2f start=%.2f reason=%s',event,c.now,flight.start,flight.cancelReason or 'item_recheck'))
        end
        c.s.ufo=nil
        c.s.globalTarget=nil
        return C.Stop(c)
    end
    if gank and airborne then
        flight.wasAirborne=true
        c.s.holdUntil=math.max(flight.untilAt,c.now+0.1)
        return true
    end
    -- 飞行状态已结束且到达锁点时立即交接；未观察到状态切换时仍按原保护时限核对。
    local checkLanding=c.now>=flight.untilAt or (gank and flight.wasAirborne and not inPhase
        and c.now>=flight.start+r:GetCastPoint()+1.5)
    local landed=checkLanding and flight.launched and c.now<flight.untilAt+0.8
        and GetUnitToLocationDistance(c.bot,flight.point)<350
    if not landed and c.now<flight.untilAt and (flight.launched or c.now<=flight.start+r:GetCastPoint()+0.35 or inPhase) then
        return
    end
    c.s.ufo=nil
    c.s.holdUntil=nil
    if landed then
        c.s.landedTarget=flight.target
        c.s.landedUntil=c.now+(gank and 4.5 or 3.5)
        if gank then
            -- 先释放本次 R 的保护，再在同一次回调发火箭，避免等下个技能 Think 时目标已丢视野。
            local fired=Gank.LandingRocket(c,flight)
            local plan=c.bot.THD_InitialPurchase
            if plan and plan.chooseAt then
                c.s.landedPoint=flight.point
                c.s.previousEscapes=c.s.escapeLandings or 0
                c.s.escapeLandings=0
                c.s.targetWasNear=false
                H.ObserveLanding(c.bot)
            end
            return fired
        end
    end
end

-- 保护时间刚到时，普通技能入口也要完成落地交接，不依赖 ROAM 的回调顺序。
H.Maintain=H.Lifecycle

local function ArrowPoint(c,w,enemy,reach,hammer)
    if not C.Enemy(enemy) or enemy:IsMagicImmune() or C.Distance(c.bot,enemy)>reach then return nil end
    if not (C.Stable(enemy) or enemy:GetAttackTarget()~=nil or enemy:IsChanneling() or (hammer and enemy:IsHexed())) then return nil end
    local aim=Motion.Predict(c.bot,enemy,w:GetCastPoint()+C.Distance(c.bot,enemy)/3000)
    if aim and GetUnitToLocationDistance(c.bot,aim.point)<=reach then return aim.point end
end

local function ArrowClearance(offset,dir,reach,radius)
    local along=dir.x*offset.x+dir.y*offset.y
    if along<0 or along>reach then return -math.huge end
    return radius-(offset-dir*along):Length2D()
end

local function Arrow(c,w)
    if not C.Ready(c,w) then return nil end
    local reach=math.min(w:GetCastRange(),w:GetSpecialValueInt('max_lenth'))
    if c.now<(c.s.arrowAt or -math.huge) then
        return ArrowPoint(c,w,c.s.arrowTarget,reach),c.s.arrowTarget
    end
    c.s.arrowAt=c.now+0.18
    local lines={}
    for _,enemy in ipairs(c.enemies) do
        local point=ArrowPoint(c,w,enemy,reach)
        if point then
            table.insert(lines,{unit=enemy,offset=point-c.bot:GetLocation(),point=point})
        end
    end
    local best,point,target
    -- 穿透箭比较同一直线上的敌人，分数接近时优先续槌标记和队伍当前目标。
    for _,line in ipairs(lines) do
        local dir=line.offset:Normalized()
        local score=1-C.HP(line.unit)
        if line.unit==c.target then score=score+0.25 end
        if C.Has(line.unit,'modifier_nue_wanbaochui_debuff') then score=score+0.5 end
        for _,other in ipairs(lines) do
            if ArrowClearance(other.offset,dir,reach,w:GetSpecialValueInt('collision_radius'))>=0 then
                score=score+1
            end
        end
        if not best or score>best then best=score;point=line.point;target=line.unit end
    end
    c.s.arrowTarget=target
    return point,target
end

-- 持槌团战只用本次近敌快照。比较直瞄和两人之间的方向；收头时每条候选都必须穿过主目标。
local function HammerArrow(c,w,primary)
    local reach=math.min(w:GetCastRange(),w:GetSpecialValueInt('max_lenth'))
    local radius=w:GetSpecialValueInt('collision_radius')
    local origin=c.bot:GetLocation()
    if not c.hammerLines then
        c.hammerLines={}
        for _,enemy in ipairs(c.enemies) do
            if not C.Has(enemy,'modifier_ability_thdots_keine02_invincible') then
                local point=ArrowPoint(c,w,enemy,reach,true)
                if point then
                    table.insert(c.hammerLines,{unit=enemy,offset=Vector(point.x-origin.x,point.y-origin.y,0)})
                end
            end
        end
    end
    local lines=c.hammerLines
    if #lines<2 then return end
    local bestDir,bestCount,bestMargin=nil,1,-math.huge
    local function Consider(offset)
        if offset:Length2D()<0.01 then return end
        local dir=offset:Normalized()
        local count,inner,primaryMargin=0,math.huge,nil
        for _,line in ipairs(lines) do
            local margin=ArrowClearance(line.offset,dir,reach,radius)
            if margin>=0 then
                count=count+1
                inner=math.min(inner,margin)
                if line.unit==primary then primaryMargin=margin end
            end
        end
        if count<2 or (primary and not primaryMargin) then return end
        local margin=primaryMargin or inner
        if count>bestCount or (count==bestCount and margin>bestMargin) then
            bestDir,bestCount,bestMargin=dir,count,margin
        end
    end
    for i,line in ipairs(lines) do
        Consider(line.offset)
        for j=i+1,#lines do Consider(line.offset+lines[j].offset) end
    end
    -- 箭按 KV 的固定长度贯穿，瞄准点只决定方向。
    if bestDir then return origin+bestDir*(reach*0.5) end
end

local function SpaceAfterArrow(c,t,w)
    if not C.Enemy(t) or c.retreat or c.bot:IsRooted() or C.HP(c.bot)<0.45 then return end
    local dist=C.Distance(c.bot,t)
    local reach=math.min(w:GetCastRange(),w:GetSpecialValueInt('max_lenth'))
    local desired=math.min(reach-80,math.max(reach*0.68,t:GetAttackRange()+230))
    if dist<1 or dist>desired-100 then return end
    local point=c.bot:GetLocation()+(c.bot:GetLocation()-t:GetLocation()):Normalized()*math.min(400,desired-dist)
    if IsLocationVisible(point) and IsLocationPassable(point) then
        for _,tower in ipairs(c.towers) do
            if C.Valid(tower) and GetUnitToLocationDistance(tower,point)<tower:GetAttackRange()+160 then return end
        end
        c.s.spacing={target=t,point=point,desired=desired,untilAt=c.now+2.2}
    end
end

function H.Space(bot,issue)
    local move=bot and bot.THD_Initial and bot.THD_Initial.spacing
    if not move then return false end
    if DotaTime()>=move.untilAt or not C.Enemy(move.target) or not bot:IsAlive() or bot:IsRooted()
        or C.HP(bot)<0.45 or bot:GetActiveMode()==BOT_MODE_RETREAT
        or C.Distance(bot,move.target)>=move.desired or GetUnitToLocationDistance(bot,move.point)<75
        or GetUnitToLocationDistance(move.target,move.point)<=C.Distance(bot,move.target) then
        bot.THD_Initial.spacing=nil
        return false
    end
    if Actions.Protected(bot,'nue_spacing') then return false end
    if issue then Actions.Move(bot,move.point,70,'move',false,'nue_spacing') end
    return true
end

local function Poke(c)
    local q=C.Ability(c,'ability_thdots_nue01')
    local w=C.Ability(c,'ability_thdots_nue02')
    local ex=C.Ability(c,'ability_thdots_nueEx')
    local r=C.Ability(c,'ability_thdots_nue04')
    local t=c.target
    if E.Silence(c) then return true end
    local arrow,arrowTarget=Arrow(c,w)
    if arrow then
        if C.Ready(c,q) and c.bot:GetMana()>=w:GetManaCost()+q:GetManaCost() then return C.Cast(c,q,'none') end
        if C.Cast(c,w,'location',arrow) then
            SpaceAfterArrow(c,arrowTarget,w)
            return true
        end
    end
    if C.Enemy(t) and not t:IsMagicImmune() then
        if C.Offensive(c,ex,'entity') then return true end
        -- 远射仅对队友正在跟进且控制能覆盖下落的目标用 R。
        if c.engage and C.Ready(c,r) and C.Distance(c.bot,t)<1200 and (t:IsStunned() or t:IsRooted())
            and C.Followup(c,t) and C.Safe(c,t:GetLocation(),true) then
            local hold=Control.Query(t).movement
            if hold and hold.remaining>=r:GetCastPoint()+1.4 then return Launch(c,r,t,t:GetLocation()) end
        end
    end
    return C.Farm(c,w,'location',140,math.min(w:GetCastRange(),w:GetSpecialValueInt('max_lenth')))
end

function H.Think(c)
    if c.build.profile=='damage_spell' then return Poke(c) end
    return Gank.Think(c,Launch,HammerArrow)
end

-- 火箭成形时由现有共享采购回调一次性选择后续顺序，不另记购买进度。
function H.ChooseOrder(bot,build)
    local items={}
    for i=build.choicePrefix+1,#build.purchase do table.insert(items,build.purchase[i]) end
    local s=bot.THD_Initial or {}
    -- 默认火箭后直接出杖。连续两次留不住人时，即使自己也常受控，龙星仍按原序购买。
    if (s.controlLandings or 0)>=2 and (s.escapeLandings or 0)<2 then
        for i,id in ipairs(items) do
            if id=='item_dragon_star' then table.insert(items,1,table.remove(items,i));break end
        end
    end
    return build,items
end

-- 每次落地只累计一次可见情况；受控时技能入口会早退，采购回调仍能观察本体。
function H.ObserveLanding(bot)
    local s=bot.THD_Initial
    if not s or not s.landedUntil or DotaTime()>=s.landedUntil or not bot:IsAlive() then return end
    if s.controlSeen~=s.landedUntil and (bot:IsStunned() or bot:IsHexed() or bot:IsSilenced() or bot:IsRooted()) then
        s.controlSeen=s.landedUntil
        s.controlLandings=(s.controlLandings or 0)+1
    end
    local t=s.landedTarget
    if not s.landedPoint or not t or t:IsNull() or not t:CanBeSeen() then return end
    if not t:IsAlive() then s.escapeLandings=0;return end
    if not C.Enemy(t) then return end
    -- 参照固定落点，避免把鵺自己后撤误算成目标逃脱。视野丢失本身不记次数。
    local distance=GetUnitToLocationDistance(t,s.landedPoint)
    if distance<=600 then
        s.targetWasNear=true
        s.escapeLandings=0
    elseif distance>800 and s.targetWasNear then
        s.escapeLandings=s.previousEscapes+1
    end
end
return H
