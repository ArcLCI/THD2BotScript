-- 爱莲D：落点与观察方向独立求解；只使用调用方已有的可见目标和运动预测。
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local M={}
-- ELLEN_D_V1：XY是落点，整数Z=8192+方向桶(0..4095)。与地图桥接成对维护。
local Z_BASE,ANGLE_STEPS=8192,4096
local TAU=2*math.pi
local function Dist(a,b) local x,y=a.x-b.x,a.y-b.y;return math.sqrt(x*x+y*y) end
local function Unit(a,b)
    local d=Dist(a,b)
    return d>1 and Vector((b.x-a.x)/d,(b.y-a.y)/d,0) or Vector(0,0,0)
end
local function Dot(a,b) return a.x*b.x+a.y*b.y end
local function Value(a,key,fallback)
    local v=a:GetSpecialValueFloat(key)
    return v>0 and v or fallback
end
local function Projection(point,direction,target)
    local along=Dot(target-point,direction)
    return along,Dist(point+direction*along,target)
end

function M.Encode(point,direction)
    local angle=math.atan2(direction.y,direction.x)%TAU
    local step=math.floor(angle/TAU*ANGLE_STEPS+0.5)%ANGLE_STEPS
    return Vector(point.x,point.y,Z_BASE+step),step
end

function M.Plan(bot,ability,target,state,threat,predict)
    local origin,current=bot:GetLocation(),target:GetLocation()
    local range=ability:GetCastRange()-30
    local watch=Value(ability,'remnant_watch_distance',450)
    local width=Value(ability,'remnant_watch_radius',130)-20
    local speed=Value(ability,'projectile_speed',900)
    local baseDelay=ability:GetCastPoint()+Value(ability,'activation_delay',0.4)+0.05
    if range<64 or Dist(origin,current)>range+watch+150 then return nil end
    local seed=predict(state,target,baseDelay+math.min(range,Dist(origin,current))/speed)
    local radial=Unit(origin,seed)
    if Dot(radial,radial)<0.5 then return nil end
    local side=Vector(-radial.y,radial.x,0)
    local future=target:GetExtrapolatedLocation(0.3)
    local moving=Dist(current,future)>18
    local motion=moving and Unit(current,future) or radial
    local lead=math.min(220,watch*0.45)
    -- 六个落点模板含前后、两侧和移动轴；超距时裁到当前射程，不发接近指令。
    local offsets={radial*lead,radial*(-lead),side*lead,side*(-lead),motion*lead,motion*(-lead)}
    local stability=target:GetMovementDirectionStability()
    local targetSpeed=target:GetCurrentMovementSpeed()
    local control=Control.Query(target).movement
    local best,seen=nil,{}
    for _,offset in ipairs(offsets) do
        local point=seed+offset
        if Dist(origin,point)>range then point=origin+Unit(origin,point)*range end
        local distance=Dist(origin,point)
        local duplicate=false
        for _,prior in ipairs(seen) do if Dist(prior,point)<30 then duplicate=true;break end end
        if distance>=32 and not duplicate then
            table.insert(seen,point)
            local delay=baseDelay+distance/speed
            local first,forecast=predict(state,target,delay)
            local last=predict(state,target,delay+0.20)
            local direction=Unit(point,(first+last)*0.5)
            local along0,side0=Projection(point,direction,first)
            local along1,side1=Projection(point,direction,last)
            if along0>=24 and along1>=24 and along0<=watch-24 and along1<=watch-24 then
                local error=math.max(side0,side1)
                local fixed=control and control.active and not control.unknown and control.remaining>=delay+0.20
                if moving and not fixed then
                    error=error+(1-stability)*targetSpeed*delay*0.35
                    if forecast and forecast.native then
                        local _,nativeSide=Projection(first,direction,forecast.native)
                        error=error+nativeSide
                    end
                end
                -- 几何质量只作候选筛选，不代表命中概率；不稳定目标没有可靠观察线时不放。
                local quality=math.max(0,1-error/math.max(1,width))
                if quality>=0.35 then
                    local gain=Dist(origin,point)-Dist(origin,first)
                    local merit=quality*100-delay*12
                    if threat.reposition or threat.urgent then
                        merit=merit+math.max(-250,math.min(250,gain))*0.12
                    end
                    if not best or merit>best.merit then
                        local dot=Dot(Unit(origin,point),direction)
                        best={ability=ability,location=Vector(point.x,point.y,origin.z),direction=direction,
                            target=target,kind='d',score=720,arrival=delay,distance=Dist(origin,first),
                            quality=quality,merit=merit,forecast=forecast,
                            orientation=dot< -0.35 and 'reverse' or (dot<0.70 and 'side' or 'outward'),
                            emergency=(target:IsChanneling() and delay<0.8) or (threat.urgent and threat.distance<1100)}
                    end
                end
            end
        end
    end
    return best
end

return M
