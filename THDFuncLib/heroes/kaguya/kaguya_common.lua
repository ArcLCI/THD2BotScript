local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Prediction=require(GetScriptDirectory()..'/THDFuncLib/movement_prediction')
local Tower=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local G=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local C={Q='ability_thdots_kaguya01',W='ability_thdots_kaguya02',E='ability_thdots_kaguya03',
    R='ability_thdots_kaguya04',EX='ability_thdots_kaguyaEx',
    ACTIVE='modifier_thdots_kaguya01_think',HITS='modifier_thdots_kaguya01_exdamage',
    STORE='modifier_thdots_kaguya04_passive',TREASURE='ability_thd2_kaguya_treasure_state',REVISION='KAGUYA-R2.1'}

function C.IsHero(bot)
    return bot~=nil and not bot:IsNull() and bot:GetUnitName()=='npc_dota_hero_furion' and not bot:IsIllusion()
end
function C.Valid(unit)
    return unit~=nil and not unit:IsNull() and unit:CanBeSeen() and unit:IsAlive()
end
function C.Enemy(bot,unit)
    return C.Valid(unit) and unit:GetTeam()~=bot:GetTeam() and not unit:IsBuilding()
        and not unit:IsInvulnerable() and not unit:IsMagicImmune()
end
function C.Ready(a)
    return a~=nil and not a:IsNull() and not a:IsHidden() and a:IsActivated()
        and (a:IsItem() or a:GetLevel()>0) and a:IsFullyCastable()
end
function C.Value(a,key,fallback)
    local value=a and a:GetSpecialValueFloat(key) or 0
    return value>0 and value or fallback
end
function C.Copy(point) return Vector(point.x,point.y,point.z) end
function C.Distance(a,b) return G.Distance(a,b) end
function C.HP(bot) return bot:GetHealth()/math.max(1,bot:GetMaxHealth()) end
function C.MP(bot) return bot:GetMana()/math.max(1,bot:GetMaxMana()) end
function C.Speed(bot)
    local velocity=bot:GetVelocity()
    return math.sqrt(velocity.x*velocity.x+velocity.y*velocity.y)
end
function C.Disabled(bot) return bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() end
function C.Busy(bot)
    local a=bot:GetCurrentActiveAbility()
    return bot:IsCastingAbility() or bot:IsChanneling() or bot:IsUsingAbility()
        or (a~=nil and (a:IsInAbilityPhase() or a:IsChanneling()))
end
function C.Remaining(unit,name)
    local index=unit:GetModifierByName(name)
    if index==nil or index<0 then return nil end
    return math.max(0,unit:GetModifierRemainingDuration(index))
end
function C.Stacks(unit,name)
    local index=unit:GetModifierByName(name)
    if index==nil or index<0 then return nil end
    return unit:GetModifierStackCount(index)
end
function C.Item(bot,name)
    for slot=0,5 do
        local item=bot:GetItemInSlot(slot)
        if item and item:GetName()==name then return item end
    end
end
function C.Angle(point,origin) return math.deg(math.atan2(point.y-origin.y,point.x-origin.x))%360 end
function C.Delta(wanted,actual) return (wanted-actual+540)%360-180 end
function C.Direction(angle)
    local rad=math.rad(angle)
    return Vector(math.cos(rad),math.sin(rad),0)
end
function C.Forecast(bot,target,delay)
    if not C.Valid(target) then return nil end
    return Prediction.Predict(bot,target,math.max(0,delay))
end
function C.Data(bot)
    bot.THD_KaguyaData=bot.THD_KaguyaData or {nextOrdinary=-90,retryAt=-90,sequence=0}
    return bot.THD_KaguyaData
end
function C.Log(bot,event,detail)
    print(string.format('[BOT][Kaguya] revision=%s t=%.3f pid=%d event=%s %s',
        C.REVISION,DotaTime(),bot:GetPlayerID(),event,detail or ''))
end

-- 邻近搜索保持低频；Q逐回调只复核已选目标、自身及这些可见句柄。
function C.Context(bot)
    local d,now=C.Data(bot),DotaTime()
    if d.context and now<d.context.at+0.20 then return d.context end
    local c={at=now,enemies={},friends={bot},creeps={},pressure=0,physicalDPS=0,physicalPressure=false,
        towers=Tower.Observe(bot,'kaguya')}
    for _,u in ipairs(bot:GetNearbyHeroes(1200,true,BOT_MODE_NONE)) do
        if C.Enemy(bot,u) and (type(IsEnemyHeroCandidate)~='function' or IsEnemyHeroCandidate(u,bot)) then
            c.enemies[#c.enemies+1]=u
            local attacking=u:GetAttackTarget()==bot and not u:IsDisarmed() and not u:IsStunned()
            if attacking and C.Distance(bot:GetLocation(),u:GetLocation())<u:GetAttackRange()+200 then c.physicalPressure=true end
            if attacking or bot:WasRecentlyDamagedByHero(u,1.5) then
                c.pressure=c.pressure+1
                c.physicalDPS=c.physicalDPS+bot:GetActualIncomingDamage(u:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL)
                    /math.max(0.4,u:GetSecondsPerAttack())
            end
        end
    end
    for _,u in ipairs(bot:GetNearbyHeroes(1200,false,BOT_MODE_NONE)) do
        if C.Valid(u) and u~=bot then c.friends[#c.friends+1]=u end
    end
    for _,u in ipairs(bot:GetNearbyLaneCreeps(1000,true)) do
        if C.Enemy(bot,u) then c.creeps[#c.creeps+1]=u end
    end
    if bot:GetActiveMode()==BOT_MODE_FARM then
        for _,u in ipairs(bot:GetNearbyNeutralCreeps(1000)) do
            if C.Enemy(bot,u) then c.creeps[#c.creeps+1]=u end
        end
    end
    d.context=c
    return c
end

function C.Safe(bot,c,point)
    if not bot:IsAlive() or C.Disabled(bot) or J.IsSeriouslyRetreating(bot) then return false,'emergency' end
    if J.IsTowerEscapeActive(bot) then return false,'tower_escape' end
    if not IsLocationPassable(point) then return false,'actual_position_impassable' end
    for _,tower in ipairs(c.towers.towers or {}) do
        if C.Valid(tower.unit) and C.Distance(point,tower.center)<tower.attackRange+60
            and (tower.unit:GetAttackTarget()==bot or #c.enemies>=#c.friends) then return false,'tower_pressure' end
    end
    if C.HP(bot)<0.22 and c.pressure>0 then return false,'low_health_under_pressure' end
    return true
end

-- 跳跃用于撤退时不能复用“当前正在严重撤退则拒绝”的施法准入，只检查落点。
function C.LandingSafe(bot,c,point)
    if not IsLocationPassable(point) then return false end
    for _,tower in ipairs(c.towers.towers or {}) do
        if C.Valid(tower.unit) and C.Distance(point,tower.center)<tower.attackRange+120 then return false end
    end
    return true
end

-- 自伤按真实减伤核算；天生只计现有蓝量能支付的直接转血，不预支吸血/六连回蓝。
function C.CanPay(bot,fraction,seconds,c,firstFraction)
    local maxhp=bot:GetMaxHealth()
    local amp=1+math.max(0,bot:GetSpellAmp())
    local cost=bot:GetActualIncomingDamage(maxhp*fraction*amp,DAMAGE_TYPE_MAGICAL)
    local first=bot:GetActualIncomingDamage(maxhp*(firstFraction or fraction)*amp,DAMAGE_TYPE_MAGICAL)
    local ex=bot:GetAbilityByName(C.EX)
    local manaPerHP=C.Value(ex,'cost_mana',2.5)
    local missing=math.max(0,maxhp-bot:GetHealth())
    local available=math.max(0,bot:GetMana()*0.8-math.min(missing,48)*manaPerHP)
    local recovery=math.min(cost,available/math.max(1,manaPerHP),16*math.floor(seconds/0.1))
    if ex==nil or ex:GetLevel()<=0 then recovery=0 end
    local incoming=(c and c.physicalDPS or 0)*math.min(seconds,1.5)*0.6
    local safe=bot:GetHealth()-first>maxhp*0.16
        and bot:GetHealth()-cost+recovery-incoming>maxhp*0.25
    return safe,{selfDamage=cost,recovery=recovery,incoming=incoming}
end
function C.OtherProtection(bot)
    return Actions.Protected(bot,'kaguya',true) or bot:NumQueuedActions()>0
end
return C
