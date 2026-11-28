-- 共用可见信息、发单与装备条件；不持采购游标，也不代替英雄技能合同。
local C = {}
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Inventory=require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
-- ROAM与技能入口都会维护持续施法；直接调用同一实现，避免依赖另一个入口的全局包装。
local Illusion=require(GetScriptDirectory()..'/THDFuncLib/illusion')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
function C.Valid(u) return u~=nil and not u:IsNull() and u:IsAlive() and u:CanBeSeen() end
function C.Enemy(u) return C.Valid(u) and u:GetTeam()~=GetTeam() and u:IsHero()
    and not u:IsInvulnerable() and not Illusion.IsSuspected(u) end
function C.HP(u) return u:GetHealth()/math.max(1,u:GetMaxHealth()) end
function C.Has(u,name) return C.Valid(u) and SafeHasModifier(u,name) end
function C.Stack(u,name)
    local i=u:GetModifierByName(name)
    return i and i>=0 and u:GetModifierStackCount(i) or 0
end
function C.Ready(c,a,inChannel)
    return a~=nil and not a:IsNull() and not a:IsHidden() and a:IsActivated() and not a:IsPassive()
        and a:IsFullyCastable() and not c.bot:IsStunned() and not c.bot:IsHexed()
        and (inChannel or not c.bot:IsChanneling())
        and ((a:IsItem() and not c.bot:IsMuted() and Inventory.IsBackpackReady(c.bot,a))
            or (not a:IsItem() and a:GetLevel()>0 and (not c.bot:IsSilenced() or c.allowSilencedAbility==a)))
end
function C.Ability(c,name) return c.bot:GetAbilityByName(name) end
function C.Item(c,name)
    -- 多种救援与连招共用本次决策的主栏快照；发单前仍由Cast复核可用性。
    if not c.items then
        c.items={}
        for i=0,5 do
            local a=c.bot:GetItemInSlot(i)
            if a then c.items[a:GetName()]=a end
        end
    end
    local a=c.items[name]
    if a and C.Ready(c,a) then return a end
end
function C.Distance(a,b) return GetUnitToUnitDistance(a,b) end
function C.Range(c,a,t,limit)
    return a and C.Valid(t) and C.Distance(c.bot,t)<=(limit or a:GetCastRange())
end
function C.Predict(t,delay)
    if t:IsStunned() or t:IsRooted() or t:GetMovementDirectionStability()<0.8 then return t:GetLocation() end
    return t:GetExtrapolatedLocation(delay)
end
function C.Count(units,point,radius)
    local n=0
    for _,u in ipairs(units) do if C.Valid(u) and GetUnitToLocationDistance(u,point)<=radius then n=n+1 end end
    return n
end
function C.Attackers(c,unit)
    local n=0
    for _,u in ipairs(c.enemies) do
        if C.Enemy(u) and u:GetAttackTarget()==unit and C.Distance(u,unit)<=u:GetAttackRange()+160 then n=n+1 end
    end
    for _,u in ipairs(c.towers) do if C.Valid(u) and u:GetAttackTarget()==unit then n=n+1 end end
    return n
end
function C.Pressured(c,u)
    -- 真人队友也可救援，用可见攻击者判断受压；近期伤害记录只向己方 Bot 查询。
    return C.Attackers(c,u)>0 or ((u==c.bot or u:IsBot()) and u:WasRecentlyDamagedByAnyHero(1.5))
end
function C.Stable(t) return t:IsStunned() or t:IsRooted() or t:GetMovementDirectionStability()>=0.85 end
function C.Followup(c,t)
    for _,u in ipairs(c.allies) do if u~=c.bot and C.Valid(u) and u:GetAttackTarget()==t
        and C.Distance(u,t)<=u:GetAttackRange()+200 then return true end end
    return false
end
function C.Safe(c,point,aggressive)
    if not IsLocationVisible(point) or not IsLocationPassable(point) then return false end
    for _,tower in ipairs(c.towers) do
        if C.Valid(tower) and GetUnitToLocationDistance(tower,point)<tower:GetAttackRange()+180 then return false end
    end
    local enemies=C.Count(c.enemies,point,700)
    local allies=C.Count(c.allies,point,850)
    return aggressive and enemies<=allies and C.HP(c.bot)>0.45 or not aggressive and enemies==0
end
function C.Escape(c,distance)
    local ancient=GetAncient(c.bot:GetTeam());if not ancient then return nil end
    local origin=c.bot:GetLocation();local direction=(ancient:GetLocation()-origin):Normalized()
    for _,scale in ipairs({1,0.7,0.4}) do
        local p=origin+direction*distance*scale
        if C.Safe(c,p,false) then return p end
    end
end
function C.ClearLine(c,target,point,width,heroesOnly)
    -- 仅在准备发钩/拉索时检查局部遮挡，不读全图或不可见单位。
    local origin=c.bot:GetLocation();local delta=point-origin;local length=delta:Length2D()
    if length<1 then return false end
    local dir=delta/length
    local groups={c.enemies,c.allies}
    if not heroesOnly then
        groups[#groups+1]=c.bot:GetNearbyCreeps(math.min(1599,length+150),true)
        groups[#groups+1]=c.bot:GetNearbyCreeps(math.min(1599,length+150),false)
    end
    for _,units in ipairs(groups) do for _,u in ipairs(units) do
        if u~=c.bot and u~=target and C.Valid(u) then
            local offset=u:GetLocation()-origin;local along=offset.x*dir.x+offset.y*dir.y
            if along>30 and along<length-40 and (offset-dir*along):Length2D()<width+35 then return false end
        end
    end end
    return true
end
function C.Context(bot,build)
    bot.THD_Initial=bot.THD_Initial or {}
    local s=bot.THD_Initial;local now=DotaTime()
    if not s.scanAt or now-s.scanAt>=0.15 then
        s.enemies={};for _,u in ipairs(bot:GetNearbyHeroes(1599,true,BOT_MODE_NONE)) do
            if C.Enemy(u) then s.enemies[#s.enemies+1]=u end
        end
        s.allies={bot};for _,u in ipairs(bot:GetNearbyHeroes(1599,false,BOT_MODE_NONE)) do
            if u~=bot and C.Valid(u) and not u:IsIllusion() then s.allies[#s.allies+1]=u end
        end
        s.towers=bot:GetNearbyTowers(1599,true);s.scanAt=now
    end
    local mode=bot:GetActiveMode()
    local c={bot=bot,build=build,s=s,now=now,enemies=s.enemies,allies=s.allies,towers=s.towers}
    c.retreat=J.IsRetreating(bot,'initial')
    c.lane=mode==BOT_MODE_LANING
    c.farm=mode==BOT_MODE_FARM or mode==BOT_MODE_PUSH_TOWER_TOP or mode==BOT_MODE_PUSH_TOWER_MID
        or mode==BOT_MODE_PUSH_TOWER_BOT or mode==BOT_MODE_DEFEND_TOWER_TOP
        or mode==BOT_MODE_DEFEND_TOWER_MID or mode==BOT_MODE_DEFEND_TOWER_BOT
    c.target=bot:GetTarget()
    if not C.Enemy(c.target) then c.target=bot:GetAttackTarget() end
    if not C.Enemy(c.target) then
        c.target=nil
        for _,u in ipairs(c.enemies) do if C.Enemy(u) and (c.retreat or c.lane or C.Followup(c,u)) then c.target=u;break end end
    end
    c.engage=not c.retreat and C.Enemy(c.target) and (mode==BOT_MODE_ATTACK or C.Followup(c,c.target))
    return c
end
function C.Cast(c,a,kind,target,range,inChannel)
    if not C.Ready(c,a,inChannel) then return false end
    if kind=='entity' and not C.Range(c,a,target,range) then return false end
    if kind=='location' and (not target or GetUnitToLocationDistance(c.bot,target)>(range or a:GetCastRange())) then return false end
    -- 明确允许的引导内技能不得清队列或替换受保护的主引导句柄。
    if not inChannel then
        if Actions.Protected(c.bot,'initial') then return false end
        if a:GetChannelTime()>0 then c.bot:Action_ClearActions(false) end
        c.s.pending={ability=a,untilAt=c.now+math.max(0.15,a:GetCastPoint()+0.2)}
        Actions.Protect(c.bot,a,math.max(0.15,a:GetCastPoint()+0.2))
    end
    if kind=='entity' then c.bot:Action_UseAbilityOnEntity(a,target)
    elseif kind=='location' then c.bot:Action_UseAbilityOnLocation(a,target)
    else c.bot:Action_UseAbility(a) end
    Actions.NoteIssued(c.bot,'initial:'..a:GetName(),kind=='entity' and target or nil,kind=='location' and target or nil)
    c.s.lastCast={name=a:GetName(),at=c.now,target=target}
    return true
end
function C.Stop(c)
    -- 仅由英雄明确的退出条件调用，普通模式变化不能终止引导。
    c.bot:Action_ClearActions(true);c.s.pending=nil;c.s.holdUntil=nil;c.bot.THD_ActionProtection=nil
    return true
end
function C.Offensive(c,a,kind,range,delay)
    local t=c.target
    if not (c.engage or c.retreat or c.lane) or not C.Enemy(t) or t:IsMagicImmune() then return false end
    if kind=='none' then
        if C.Distance(c.bot,t)>(range or a:GetAOERadius()) then return false end
        return C.Cast(c,a,'none')
    end
    if kind=='entity' then return C.Cast(c,a,'entity',t,range) end
    return C.Cast(c,a,'location',C.Predict(t,delay or 0.3),range)
end
function C.Interrupt(c,a,kind,range,delay)
    if not C.Ready(c,a) then return false end
    for _,t in ipairs(c.enemies) do if C.Enemy(t) and t:IsChanneling() and not t:IsMagicImmune()
        and C.Distance(c.bot,t)<=(range or a:GetCastRange()) then
        return C.Cast(c,a,kind,kind=='location' and C.Predict(t,delay or 0.2) or t,range)
    end end
    return false
end
function C.Farm(c,a,kind,radius,range)
    if not c.farm or c.retreat or #c.enemies>0 or not C.Ready(c,a) or c.bot:GetMana()<a:GetManaCost()+150 then return false end
    local creeps=c.bot:GetNearbyLaneCreeps(math.min(1599,range or a:GetCastRange()),true)
    for _,u in ipairs(creeps) do
        if C.Valid(u) and C.Count(creeps,u:GetLocation(),radius)>=3 then
            if c.build.profile=='support' then
                for _,ally in ipairs(c.allies) do if ally~=c.bot and C.Distance(ally,u)<700 then return false end end
            end
            return C.Cast(c,a,kind,kind=='entity' and u or u:GetLocation(),range)
        end
    end
    return false
end
function C.Defense(c)
    local pressure=C.Pressured(c,c.bot)
    local dragon=C.Item(c,'item_dragon_star')
    if dragon and not C.Has(c.bot,'modifier_item_dragon_star_buff') and
        (c.bot:IsSilenced() or c.bot:IsRooted() or pressure and C.HP(c.bot)<0.65) then return C.Cast(c,dragon,'none') end
    local shield=C.Item(c,'item_trinity') or C.Item(c,'item_esdw')
    if shield and pressure and C.HP(c.bot)<0.7 and not C.Has(c.bot,'modifier_item_trinity_active_shield')
        and not C.Has(c.bot,'modifier_item_esdw_active_shield') then return C.Cast(c,shield,'none') end
    local umbrella=C.Item(c,'item_flower_umbrella')
    if umbrella then
        local n,critical=0,false
        for _,u in ipairs(c.allies) do
            if C.Valid(u) and not u:IsInvulnerable() and C.Distance(c.bot,u)<=umbrella:GetSpecialValueInt('aura_radius')
            and not C.Has(u,'modifier_item_flower_umbrella_spellstart_buff')
            and not C.Has(u,'modifier_item_ghost_balloon_active') and C.Attackers(c,u)>0 then
                n=n+1
                if C.HP(u)<0.55 then critical=true end
            end
        end
        if n>=2 or critical then return C.Cast(c,umbrella,'none') end
    end
    if c.retreat and pressure and not c.bot:IsRooted() then
        local jump=C.Item(c,'item_nb9ball') or C.Item(c,'item_wanmeitiaoyuezhuangzhi')
        if jump then
            local p=C.Escape(c,C.JumpRange(jump))
            if p then return C.Cast(c,jump,'location',p) end
        end
    end
    return false
end
function C.JumpRange(jump)
    local key=jump:GetName()=='item_nb9ball' and 'AbilityCastRange' or 'distance'
    return math.min(jump:GetSpecialValueInt(key),jump:GetCastRange())
end
function C.PrepareChannel(c)
    if not c.engage then return false end
    local dragon=C.Item(c,'item_dragon_star')
    if dragon and #c.enemies>0 and not C.Has(c.bot,'modifier_item_dragon_star_buff') then return C.Cast(c,dragon,'none') end
    local shield=C.Item(c,'item_trinity') or C.Item(c,'item_esdw')
    if shield and not C.Has(c.bot,'modifier_item_trinity_active_shield') and not C.Has(c.bot,'modifier_item_esdw_active_shield')
        then return C.Cast(c,shield,'none') end
    return false
end
function C.MaintainItems(c)
    local horse=C.Item(c,'item_horse_king')
    if horse then
        local active=c.bot:GetMana()>c.bot:GetMaxMana()*0.2 and #c.enemies>0
            and (c.engage and C.Enemy(c.target) and C.Distance(c.bot,c.target)<750
                or c.retreat and C.Pressured(c,c.bot))
        if horse:GetToggleState()~=active then return C.Cast(c,horse,'none') end
    end
    return false
end
-- 普通交战和英雄连招共用施法距离、免疫及已有控制的判定。
function C.CastRoot(c,root,target,impactDelay)
    if not C.Enemy(target) or target:IsMagicImmune() or not C.Range(c,root,target)
    or target:IsHexed() or C.Has(target,'modifier_knockback') or C.Has(target,'modifier_item_morenjingjuan_antiblink') then return false end
    local delay=root:GetCastPoint()
    if root:GetName()=='item_tentacle' then
        delay=impactDelay or (delay+C.Distance(c.bot,target)/1200)
    elseif C.Has(target,'modifier_ability_thdots_rin02') then return false end
    return Control.Evaluate(target,{ability=root,dimension='movement',impactDelay=delay}).decision=='ALLOW'
        and C.Cast(c,root,'entity',target)
end
function C.ControlItems(c,combo)
    if not (c.engage or c.retreat or combo and c.lane) or not C.Enemy(c.target) then return false end
    local root=C.Item(c,'item_morenjingjuan') or C.Item(c,'item_tentacle')
    return root and C.CastRoot(c,root,c.target) or false
end
function C.OffensiveItems(c)
    if not c.engage or not C.Enemy(c.target) or c.target:IsMagicImmune() then return false end
    local field=C.Item(c,'item_zaiezhizhurenxing') or C.Item(c,'item_jiao_shou')
    if field and not C.Has(c.target,'modifier_item_zaiezhizhurenxing_play_debuff')
        and not C.Has(c.target,'modifier_item_jiao_shou_play_debuff') then return C.Cast(c,field,'location',C.Predict(c.target,0.2)) end
    return false
end
return C
