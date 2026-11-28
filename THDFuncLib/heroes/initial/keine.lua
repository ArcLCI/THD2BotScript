-- 三号位慧音：拦截切入、保护队友，并在能兑现刷新或承伤收益时变身。
local H={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
local K=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/keine_tactics')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')

local function Spells(c)
    if not c.keineSpells then
        c.keineSpells={q=C.Ability(c,'ability_thdots_keine01'),w=C.Ability(c,'ability_thdots_keine02'),
            e=C.Ability(c,'ability_thdots_keine03'),r=C.Ability(c,'ability_thdots_keine04')}
    end
    return c.keineSpells
end

local function Shielded(u,p)
    if p.count~=1 or p.other or p.loss>=u:GetHealth()*0.55 then return false end
    if p.magic and not p.physical then
        return K.Remaining(u,'modifier_item_green_dam_barrier')>0.35
            and not C.Has(p.source,'modifier_item_pomojinlingli')
    end
    if not p.physical or p.magic then return false end
    local hit=math.max(p.burst,u:GetActualIncomingDamage(p.source:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL))
    for _,name in ipairs({'modifier_item_ghost_balloon_active','modifier_item_flower_umbrella_spellstart_buff'}) do
        if K.Remaining(u,name)>0.35 and C.Stack(u,name)>=hit then return true end
    end
    return false
end

local function Rescue(c,w,lead)
    if not w or w:GetLevel()==0 then return end
    local own=K.Threat(c,c.bot)
    local paid=c.bot:GetHealth()*(1-w:GetSpecialValueInt('percent_health')/100)
    local best,bestScore=nil,0
    for _,u in ipairs(c.allies) do
        if C.Range(c,w,u) and not u:IsInvulnerable() and K.Remaining(u,K.guard)<=lead then
            local p=K.Threat(c,u)
            local hp,ratio=u:GetHealth(),C.HP(u)
            local urgent=p.pressed and (ratio<0.35 or hp<=p.burst+1.6*p.rate
                or K.Disabled(u) and (p.count>=2 or p.magic or p.other or p.loss>0.14*u:GetMaxHealth()))
            -- 自用和援友都会保护慧音；两人均有危险时，一次援友 W 可以护住两人。
            local canPay=u==c.bot or not own.pressed or paid>own.rate*0.9 or hp<=p.burst+0.8*p.rate
            if urgent and canPay and not Shielded(u,p) then
                local score=(1-ratio)+math.min(2,(p.burst+p.rate)/math.max(1,hp))
                    +(K.Disabled(u) and 0.35 or 0)+(u~=c.bot and 3 or 0)
                if score>bestScore then best,bestScore=u,score end
            end
        end
    end
    return best
end

local function CheaperSave(c,u,p)
    -- 气球只挡单一、撑得过当次的普攻；真澄之镜只处理明确的纯魔法压力。
    if p.count==1 and p.physical and not p.magic and not p.other
    and p.burst+p.dps*0.65<u:GetHealth() and p.loss<u:GetHealth()*0.55 then
        local balloon=C.Item(c,'item_ghost_balloon')
        local hit=math.max(p.burst,u:GetActualIncomingDamage(p.source:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL))
        if balloon and hit<=balloon:GetSpecialValueInt('barrier_block') and E.Balloon(c,u) then return true end
    elseif p.magic and not p.physical and not p.other and p.count==1 and p.loss<u:GetHealth()*0.55 then
        if not C.Has(p.source,'modifier_item_pomojinlingli') and E.Mirror(c,u) then return true end
    end
    return false
end

local function Peels(c,t)
    local saved=c.s.keineSaved
    if saved and c.now-saved.at<2 and C.Valid(saved.unit) and C.Distance(t,saved.unit)<420
    and (t:GetAttackTarget()==saved.unit or t:GetAttackTarget()==c.bot or t==saved.source) then return true end
    local victim=t:GetAttackTarget()
    if not C.Valid(victim) or not victim:IsHero() or victim:GetTeam()~=c.bot:GetTeam() then
        if t:IsCastingAbility() or t:IsChanneling() then victim=t:GetAbilityTarget() end
    end
    if not C.Valid(victim) or not victim:IsHero() or victim:GetTeam()~=c.bot:GetTeam() then return false end
    if C.Distance(t,victim)>math.max(450,t:GetAttackRange()+100) then return false end
    return victim~=c.bot or c.retreat or K.AllyFollowing(c,t,false)~=nil
end

local function Headbutt(c,e,t,lead)
    if not C.Enemy(t) or t:IsMagicImmune() or c.bot:IsRooted() or not C.Range(c,e,t) then return end
    local delta=c.bot:GetLocation()-t:GetLocation()
    local distance=delta:Length2D()
    local point=distance>1 and t:GetLocation()+delta*(100/distance) or t:GetLocation()
    if not K.ClearPoint(c,point) then return end
    local allies=C.Count(c.allies,point,830)
    local enemies=C.Count(c.enemies,point,730)
    local interrupt=t:IsChanneling()
    local peel=Peels(c,t)
    local follow=K.AllyFollowing(c,t,true)
    local damage=e:GetSpecialValueInt('damage')+c.bot:GetAttackDamage()*e:GetSpecialValueFloat('attack_bonus')
    local kill=not t:IsAttackImmune() and t:GetHealth()<t:GetActualIncomingDamage(damage,DAMAGE_TYPE_PHYSICAL)*0.9
    if not (interrupt or peel or follow or kill) then return end
    local step=GetUnitToLocationDistance(c.bot,point)
    local short=step<=150
    if enemies>allies or c.retreat or C.HP(c.bot)<=0.45 then
        -- 低血反顶必须贴身、有完整保护并留有退路；落点朝向己方，不能钻入敌群。
        if not short or not (interrupt or peel) then return end
        if C.HP(c.bot)<=0.45 and K.Remaining(c.bot,K.guard)<e:GetCastPoint()+lead+0.25 then return end
        local exit=follow or GetAncient(c.bot:GetTeam())
        if not C.Valid(exit) or GetUnitToLocationDistance(exit,point)>C.Distance(exit,c.bot)+60 then return end
        local back=exit:GetLocation()-point
        if back:Length2D()>1 and not K.ClearPoint(c,point+back:Normalized()*130) then return end
        if enemies>allies+1 or C.Count(c.enemies,point,325)>C.Count(c.enemies,c.bot:GetLocation(),325) then return end
    elseif not short then
        if not (follow or kill or (interrupt or peel) and allies>=2) then return end
        if follow and not kill then
            local eta=math.max(0,C.Distance(follow,t)-follow:GetAttackRange())/math.max(1,follow:GetCurrentMovementSpeed())
            for _,v in ipairs(c.enemies) do
                if v~=t and C.Enemy(v) and math.max(0,GetUnitToLocationDistance(v,point)-v:GetAttackRange())
                    /math.max(1,v:GetCurrentMovementSpeed())+0.4<eta and not K.Follow(c,follow,t,false) then return end
            end
        end
    end
    if not interrupt and not kill and K.Disabled(t)
    and Control.Evaluate(t,{ability=e,dimension='hard',impactDelay=e:GetCastPoint()+lead}).decision~='ALLOW' then return end
    local score=(interrupt and 8 or 0)+(peel and 4 or 0)+(kill and 3 or 0)+(follow and 2 or 0)-step/1600
    return score,interrupt,peel
end

local function BestE(c,e,lead)
    if lead==0 and c.keineE then return c.keineE.target,c.keineE.urgent end
    local best,rank,urgent
    if e and e:GetLevel()>0 and not c.bot:IsRooted() then
        for _,t in ipairs(c.enemies) do
            local score,interrupt,peel=Headbutt(c,e,t,lead)
            if score and (not rank or score>rank) then best,rank,urgent=t,score,interrupt or peel end
        end
    end
    if lead==0 then c.keineE={target=best,urgent=urgent} end
    return best,urgent
end

local function CastE(c,e,t)
    if C.Enemy(t) and not t:IsMagicImmune() and not c.bot:IsRooted() and C.Cast(c,e,'entity',t) then
        c.s.keineHeadbuttAt=c.now
        return true
    end
    return false
end

local function CanRefresh(c,r,a)
    return C.Ready(c,r) and not C.Has(c.bot,K.moon) and a and a:GetLevel()>0
        and c.bot:GetMana()>=r:GetManaCost()+a:GetManaCost()
end

function H.Emergency(c)
    local a=Spells(c)
    local wReady=C.Ready(c,a.w)
    local refresh=not wReady and CanRefresh(c,a.r,a.w)
    local lead=refresh and a.r:GetCastPoint()+a.w:GetCastPoint()+0.2 or a.w:GetCastPoint()
    local u=(wReady or refresh) and Rescue(c,a.w,lead)
    if u then
        local p=K.Threat(c,u)
        local own=K.Threat(c,c.bot)
        local doubleSave=u~=c.bot and own.pressed and not Shielded(c.bot,own)
            and (C.HP(c.bot)<0.35 or c.bot:GetHealth()<=own.burst+own.rate*1.6)
        if not doubleSave and CheaperSave(c,u,p) then return true end
        -- 未飞出的唯一来源可打断；已有弹道或能直接致死时优先兑现保护。
        if not doubleSave and p.count==1 and not p.flying and p.burst<u:GetHealth() and C.Ready(c,a.e)
        and C.Enemy(p.source) and p.source:IsChanneling() and Headbutt(c,a.e,p.source,0)
        and CastE(c,a.e,p.source) then return true end
        if wReady and C.Cast(c,a.w,'entity',u) then
            if u~=c.bot then c.s.keineSaved={at=c.now,unit=u,source=p.source} end
            return true
        end
        if refresh and a.w:GetCooldownTimeRemaining()>lead+0.25 then
            local ticket=C.Item(c,'item_hakurei_ticket')
            if ticket and not C.Has(u,'modifier_item_hakurei_ticket_feast_buff') and C.Distance(c.bot,u)<=ticket:GetSpecialValueInt('feast_radius')
            and p.burst+lead*p.rate>=u:GetHealth() and E.Heal(c) then return true end
            return C.Cast(c,a.r,'none')
        end
    end
    if C.Ready(c,a.e) then
        local t,urgent=BestE(c,a.e,0)
        if urgent and CastE(c,a.e,t) then return true end
    end
    -- E落地后，只要新的控制窗口来得早于自然冷却，W仍在手也可以刷新。
    if c.now-(c.s.keineHeadbuttAt or -90)<4 and CanRefresh(c,a.r,a.e)
    and a.e:GetCooldownTimeRemaining()>1.25 then
        local t=BestE(c,a.e,a.r:GetCastPoint()+0.25)
        if t then return C.Cast(c,a.r,'none') end
    end
    return false
end

local function NormalQ(c,q,reserve)
    if not C.Ready(c,q) or c.bot:GetMana()<q:GetManaCost()+(reserve or 0) then return false end
    local best,score=nil,0
    for _,u in ipairs(c.allies) do
        if C.Range(c,q,u) and C.HP(u)>0.72 and not u:IsInvulnerable() and not C.Has(u,'modifier_ability_thdots_keine01') then
            local p=K.Threat(c,u)
            if p.pressed and not (K.Disabled(u) and (p.count>=2 or p.magic or p.other))
            and p.burst+p.rate*q:GetSpecialValueFloat('duration')<u:GetHealth()*0.9 then
                local value=C.HP(u)+(u~=c.bot and 0.15 or 0)+p.rate/u:GetMaxHealth()
                if value>score then best,score=u,value end
            end
        end
    end
    return best~=nil and C.Cast(c,q,'entity',best)
end

function H.Priority(c)
    local a=Spells(c)
    if not C.Ready(c,a.r) or C.Has(c.bot,K.moon) or c.retreat then return false end
    local own=K.Threat(c,c.bot)
    local recent=c.now-(c.s.keineHeadbuttAt or -90)<3
    for _,t in ipairs(c.enemies) do
        if C.Enemy(t) and C.Distance(c.bot,t)<=math.max(530,t:GetAttackRange()+90) then
            local following=K.AllyFollowing(c,t,true)
            local approaching=t:GetMovementDirectionStability()>0.75 and t:IsFacingLocation(c.bot:GetLocation(),35)
                and GetUnitToLocationDistance(c.bot,t:GetExtrapolatedLocation(0.5))+60<C.Distance(c.bot,t)
            local front=following and (own.count>0 or approaching)
            if not front and approaching and not recent then
                -- 正面团接触前，己方输出已站在火力范围，允许在双方尚未点名时先变身。
                for _,u in ipairs(c.allies) do
                    if u~=c.bot and C.Valid(u) and not K.Disabled(u) and not u:IsDisarmed()
                    and C.Distance(c.bot,u)<=450 and C.Distance(u,t)<u:GetAttackRange()+180
                    and u:IsFacingLocation(t:GetLocation(),45) then front=true;break end
                end
            end
            if front and (recent or C.Count(c.enemies,c.bot:GetLocation(),950)>=2) then
                local reserve=a.r:GetManaCost()+math.max(a.e:GetManaCost(),a.w:GetManaCost())
                if c.bot:GetMana()>=reserve then
                    if not recent and own.count==0 and C.Distance(c.bot,t)>400 and NormalQ(c,a.q,reserve) then return true end
                    return C.Cast(c,a.r,'none')
                end
            end
        end
    end
    return false
end

function H.Think(c)
    local a=Spells(c)
    if E.Heal(c) then return true end
    if C.Ready(c,a.e) then
        local t=BestE(c,a.e,0)
        if CastE(c,a.e,t) then return true end
    end
    local moon=C.Has(c.bot,K.moon)
    if moon and C.Ready(c,a.q) then
        local best,score=nil,0
        for _,t in ipairs(c.enemies) do
            if C.Enemy(t) and not t:IsMagicImmune() and C.Range(c,a.q,t)
            and not C.Has(t,'modifier_ability_thdots_keine01_sawa') then
                local ally=K.AllyFollowing(c,t,false)
                local loss=K.Loss(c,t)
                if ally and loss>=-0.02*t:GetMaxHealth() then
                    local net=loss
                    if ally:GetAttackTarget()==t and not ally:IsDisarmed() and C.Distance(ally,t)<=ally:GetAttackRange()+40 then
                        local hit=t:GetActualIncomingDamage(ally:GetAttackDamage(),DAMAGE_TYPE_PHYSICAL)
                        net=math.max(net,hit/math.max(0.3,ally:GetSecondsPerAttack())-t:GetHealthRegen())
                    end
                    local weight=1+net*a.q:GetSpecialValueFloat('duration')/t:GetMaxHealth()+(t==c.target and 0.1 or 0)
                    if weight>score then best,score=t,weight end
                end
            end
        end
        if best and C.Cast(c,a.q,'entity',best) then return true end
    elseif not moon and NormalQ(c,a.q) then return true end
    -- 撤离时仍可对追兵用 W，自身获得保护并给对方减益。
    if c.retreat and C.Ready(c,a.w) and C.HP(c.bot)>0.35 and K.Remaining(c.bot,K.guard)<=0 then
        for _,t in ipairs(c.enemies) do
            if C.Enemy(t) and not t:IsMagicImmune() and t:GetAttackTarget()==c.bot
            and C.Distance(c.bot,t)<550 and C.Cast(c,a.w,'entity',t) then return true end
        end
    end
    return false
end
return H
