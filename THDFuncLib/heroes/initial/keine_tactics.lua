-- 站位和用技共用附近英雄快照；只把可见的出手、弹道和掉血算作交战依据。
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local K={}
K.guard='modifier_ability_thdots_keine02_invincible'
K.moon='modifier_ability_thdots_keine04'

function K.Remaining(u,name)
    local index=u:GetModifierByName(name)
    if index and index>=0 then return math.max(0,u:GetModifierRemainingDuration(index)) end
    return 0
end

function K.Loss(c,u)
    local history=c.s.keineHealth or {}
    c.s.keineHealth=history
    local id=u:GetPlayerID()
    local hp,maxHP=u:GetHealth(),u:GetMaxHealth()
    local row=history[id]
    if not row or row.unit~=u or row.maxHP~=maxHP or c.now-row.at>1.2 then
        history[id]={unit=u,hp=hp,maxHP=maxHP,at=c.now,rate=0}
        return 0
    end
    local dt=c.now-row.at
    if dt>=0.45 then
        row.rate=(row.hp-hp)/dt
        row.at,row.hp=c.now,hp
    end
    return row.rate
end

function K.Disabled(u) return u:IsStunned() or u:IsHexed() end
local function Targeted(source,target)
    return (source:IsCastingAbility() or source:IsChanneling()) and source:GetAbilityTarget()==target
end

-- 一个来源可以同时普攻、放技能并有弹道在飞，来源数量按单位去重。
function K.Threat(c,u)
    c.keineThreat=c.keineThreat or {}
    if c.keineThreat[u] then return c.keineThreat[u] end
    local p={count=0,physical=false,magic=false,other=false,flying=false,burst=0,dps=0}
    local seen={}
    local function Source(v)
        if not seen[v] then p.count=p.count+1;seen[v]=true;p.source=v end
    end
    local function Spell(a)
        local kind=a:GetDamageType()
        if kind==DAMAGE_TYPE_MAGICAL then p.magic=true else p.other=true end
        local damage=a:GetAbilityDamage()
        return damage>0 and math.max(0,u:GetActualIncomingDamage(damage,kind)) or 0
    end
    local function Attack(v)
        return u:GetActualIncomingDamage(v:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL)
    end
    for _,group in ipairs({c.enemies,c.towers}) do
        for _,v in ipairs(group) do
            if C.Valid(v) then
                if v:GetAttackTarget()==u and C.Distance(v,u)<=v:GetAttackRange()+120 then
                    Source(v);p.physical=true
                    p.dps=p.dps+Attack(v)/math.max(0.3,v:GetSecondsPerAttack())
                end
                if v:IsHero() and Targeted(v,u) then
                    local a=v:GetCurrentActiveAbility()
                    if a and not a:IsNull() then Source(v);p.burst=p.burst+Spell(a) end
                end
            end
        end
    end
    for _,shot in pairs(u:GetIncomingTrackingProjectiles() or {}) do
        local v=shot.caster
        if C.Valid(v) and v:GetTeam()~=u:GetTeam() then
            Source(v);p.flying=true
            if shot.is_attack then p.physical=true;p.burst=p.burst+Attack(v)
            elseif shot.ability and not shot.ability:IsNull() then p.burst=p.burst+Spell(shot.ability)
            else p.other=true end
        end
    end
    p.loss=K.Loss(c,u)
    -- W 自付生命不会形成后续持续伤害，保护期间从实际新血线重新采样。
    if u==c.bot and K.Remaining(u,K.guard)>0 then
        local row=c.s.keineHealth[u:GetPlayerID()]
        row.hp,row.at,row.rate=u:GetHealth(),c.now,0
        p.loss=0
    end
    p.rate=math.max(0,p.dps,p.loss)
    p.pressed=p.count>0 or p.loss>u:GetMaxHealth()*0.06
        or ((u==c.bot or u:IsBot()) and u:WasRecentlyDamagedByAnyHero(1.5))
    c.keineThreat[u]=p
    return p
end

-- 普攻、已指向目标的施法和可归属的持续伤害都能证明跟进；单纯朝向敌人不能。
function K.Follow(c,u,t,allowApproach)
    if u==c.bot or not C.Valid(u) or not C.Enemy(t) then return false end
    if Targeted(u,t) then return true end
    c.keineShots=c.keineShots or {}
    if not c.keineShots[t] then
        local shots={}
        for _,shot in pairs(t:GetIncomingTrackingProjectiles() or {}) do
            if not shot.is_attack and shot.ability and C.Valid(shot.caster) then shots[shot.caster]=true end
        end
        c.keineShots[t]=shots
    end
    if c.keineShots[t][u] then return true end
    if K.Loss(c,t)>0 then
        -- 只用能归属到队友的可见灼烧判断持续输出；空引导太阳本身不能证明命中。
        local i=t:GetModifierByName('modifier_thdots_Utsuho01_fire_damage')
        if i and i>=0 and type(t.GetModifierSourceAbility)=='function' then
            local a=t:GetModifierSourceAbility(i)
            if a and not a:IsNull() and a:GetCaster()==u then return true end
        end
    end
    if K.Disabled(u) or u:IsDisarmed() or t:IsAttackImmune() or u:GetAttackTarget()~=t then return false end
    local step=0
    if allowApproach and not u:IsRooted() and u:IsFacingLocation(t:GetLocation(),35) then
        local e=C.Ability(c,'ability_thdots_keine03')
        step=u:GetCurrentMovementSpeed()*math.max(0,e:GetSpecialValueFloat('act_stun')-u:GetAttackPoint())
    end
    return C.Distance(u,t)<=u:GetAttackRange()+step+40
end

function K.AllyFollowing(c,t,approach)
    for _,u in ipairs(c.allies) do if K.Follow(c,u,t,approach) then return u end end
end

function K.ClearPoint(c,point)
    if not IsLocationVisible(point) or not IsLocationPassable(point) then return false end
    for _,tower in ipairs(c.towers) do
        if C.Valid(tower) and GetUnitToLocationDistance(tower,point)<=tower:GetAttackRange()+120 then return false end
    end
    return true
end
return K
