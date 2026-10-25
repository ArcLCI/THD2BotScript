-- 映姬只有一个执行器：候选低频扫描，实际前摇、显隐与物品确认由自然回调推进。
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Illusions=require(GetScriptDirectory()..'/THDFuncLib/illusion')
local Control=require(GetScriptDirectory()..'/THDFuncLib/control_advice')
local Power=require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local G=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local Tower=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Inventory=require(GetScriptDirectory()..'/THDFuncLib/heroes/shikieiki/shikieiki_inventory')
local M={}
local Q,W,E,R='ability_thdots_shikieiki01','ability_thdots_shikieiki02','ability_thdots_shikieiki03','ability_thdots_shikieiki04'
local SIN='modifier_thdots_shikieiki1_accusation'
local JUDGMENT='modifier_thdots_shikieiki04_debuff'
local HORSE='modifier_item_horse_king_open'
local JUMP='modifier_item_nb9ball'
local function Now() return DotaTime() end
local function HP(bot) return bot:GetHealth()/math.max(1,bot:GetMaxHealth()) end
local function Valid(unit) return Actions.ValidTarget(unit) end
local function Copy(point) return Vector(point.x,point.y,point.z) end
local function Special(a,key,fallback)
    local value=a and a:GetSpecialValueFloat(key) or 0
    return value>0 and value or fallback
end
local function Ready(a)
    return a and not a:IsNull() and not a:IsHidden() and not a:IsPassive()
        and (a:IsItem() or a:GetLevel()>0) and a:IsFullyCastable()
end
local function Busy(bot)
    local a=bot:GetCurrentActiveAbility()
    return bot:IsUsingAbility() or bot:IsCastingAbility() or bot:IsChanneling()
        or (a and (a:IsInAbilityPhase() or a:IsChanneling()))
end
local function Disabled(bot) return bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() end
function M.IsHero(bot)
    return bot~=nil and not bot:IsNull() and bot:GetUnitName()=='npc_dota_hero_storm_spirit'
        and bot:IsHero() and not bot:IsIllusion()
end
local function State(bot)
    if not bot.THD_Shikieiki then
        bot.THD_Shikieiki={nextScan=-90,nextOrdinary=-90,retryAt=-90,generation=0,ambiguousUntil=-90,
            retry={},minions=setmetatable({}, {__mode='k'})}
    end
    return bot.THD_Shikieiki
end
local function Log(bot,s,event,reason,extra,diagnostic)
    -- 诊断按事件独立限频；普通动作不能耗尽后半局的加点、撤退Q和幻象证据。
    local bucket=diagnostic and event or 'ordinary'
    s.logBudgets=s.logBudgets or {}
    local budget=s.logBudgets[bucket]
    local window=math.floor(Now()/60)
    if not budget or budget.window~=window then budget={window=window,count=0};s.logBudgets[bucket]=budget end
    local limit=bucket=='minion_focus' and 120 or bucket=='ordinary' and 60 or 32
    budget.count=budget.count+1
    if budget.count>limit then
        if budget.count==limit+1 then
            print(string.format('[BOT][Shikieiki] revision=R4 pid=%d t=%.3f event=log_throttled bucket=%s window_seconds=60 limit=%d',
                bot:GetPlayerID(),Now(),bucket,limit))
        end
        return
    end
    print(string.format('[BOT][Shikieiki] revision=R4 pid=%d t=%.3f generation=%d phase=%s event=%s reason=%s %s',
        bot:GetPlayerID(),Now(),s.generation,s.phase or 'idle',event,reason or '-',extra or ''))
end
local function UnitFields(unit,prefix)
    if not Valid(unit) then return prefix..'_valid=false' end
    return string.format('%s_valid=true %s_pid=%d %s_name=%s %s_handle=%s',prefix,prefix,unit:GetPlayerID(),
        prefix,unit:GetUnitName(),prefix,(tostring(unit):gsub('%s','')))
end
local function ObserveSkills(bot,s)
    if Now()<(s.nextSkillScan or -90) then return end
    s.nextSkillScan=Now()+0.5
    local levels={}
    for _,name in ipairs({Q,W,E,R,'ability_thd2_bot_profile'}) do
        local a=bot:GetAbilityByName(name)
        levels[#levels+1]=a and not a:IsNull() and a:GetLevel() or 0
    end
    local signature=string.format('hero_level=%d ability_points=%d q=%d w=%d e=%d r=%d profile_marker=%d',
        bot:GetLevel(),bot:GetAbilityPoints(),unpack(levels))
    if signature~=s.skillSignature then
        s.skillSignature=signature
        Log(bot,s,'skill_snapshot','actual_levels',signature,true)
    end
end
function M.Protected(bot) return Actions.ShikieikiProtected(bot) end
function M.IsActive(bot)
    if not M.IsHero(bot) then return false end
    local s=State(bot)
    return s.phase~=nil or s.pending~=nil or (s.resumeTrade and s.resumeTarget and Now()<(s.resumeUntil or -90))
        or Now()<(s.tradeAttackUntil or -90)
        or M.Protected(bot)
end
local function SpellTarget(bot,u,allowIllusions)
    return Illusions.IsEnemyHeroCandidate(bot,u,allowIllusions) and not u:IsInvulnerable() and not u:IsMagicImmune()
end
local function Target(bot)
    local u=bot:GetTarget()
    if not SpellTarget(bot,u,false) then u=bot:GetAttackTarget() end
    return SpellTarget(bot,u,false) and u or nil
end
function M.Focus(bot)
    if not M.IsHero(bot) or not bot:IsAlive() then return nil end
    -- 普攻仍可集火魔免目标；技能候选另走SpellTarget，不把魔免当成不能攻击。
    local u=bot:GetTarget()
    if Illusions.IsEnemyHeroCandidate(bot,u,false) and not u:IsInvulnerable() then return u end
    u=bot:GetAttackTarget()
    if Illusions.IsEnemyHeroCandidate(bot,u,false) and not u:IsInvulnerable() then return u end
end
function M.ObserveMinion(bot,unit)
    local s=State(bot)
    s.ambiguousUntil=math.max(s.ambiguousUntil,Now()+9.8)
    if not s.minions[unit] then
        s.nextMinionId=(s.nextMinionId or 0)+1
        s.minions[unit]=s.nextMinionId;s.minionSeenAt=Now()
        Log(bot,s,'minion_observed','own_same_hero_illusion',
            'minion_id='..s.minions[unit]..' permanent_upgrade_not_inferred=true',true)
    end
end
function M.TraceMinion(bot,unit,reason,target,handled,issued)
    local s=State(bot)
    local attack=unit:GetAttackTarget()
    local bodyAttack=bot:GetAttackTarget()
    Log(bot,s,'minion_focus',reason,string.format(
        'minion_id=%s command_handled=%s command_issued=%s minion_matches_focus=%s body_matches_focus=%s %s %s %s',
        tostring(s.minions[unit]),tostring(handled==true),tostring(issued==true),
        tostring(target~=nil and attack==target),tostring(target~=nil and bodyAttack==target),
        UnitFields(target,'focus'),UnitFields(attack,'minion_attack'),UnitFields(bodyAttack,'body_attack')),true)
end
local function Context(bot,s)
    if s.context and Now()<s.nextScan then return s.context end
    s.nextScan=Now()+0.2;Inventory.ObserveSlots(bot)
    local mode=bot:GetActiveMode()
    local c={at=Now(),enemies={},targets={},allies={},near=0,attackers=0,nearest=math.huge,peerSource=false}
    local candidate=s.candidate
    local ownWindow=mode==BOT_MODE_EVASIVE_MANEUVERS and Now()<(s.deadline or -90)
    c.target=Target(bot);c.retreat=mode==BOT_MODE_RETREAT or (ownWindow and candidate and candidate.retreat==true)
    -- 只延续本执行器刚取得的短施法窗口，不把其它EVASIVE任务当成对线换血。
    c.laning=mode==BOT_MODE_LANING or (mode==BOT_MODE_EVASIVE_MANEUVERS
        and ((ownWindow and candidate and candidate.lane==true) or (s.tradeLane and Now()<(s.tradeUntil or -90))))
    c.combat=mode==BOT_MODE_ATTACK or mode==BOT_MODE_ROAM
        or (mode==BOT_MODE_EVASIVE_MANEUVERS and Now()<(s.engageUntil or -90) and c.target~=nil)
    c.recent=bot:WasRecentlyDamagedByAnyHero(2) or bot:WasRecentlyDamagedByTower(2)
    for _,u in ipairs(bot:GetNearbyHeroes(1500,true,BOT_MODE_NONE)) do
        if Valid(u) then
            local distance=GetUnitToUnitDistance(bot,u)
            c.enemies[#c.enemies+1]=u;c.nearest=math.min(c.nearest,distance)
            if distance<=900 then c.near=c.near+1 end
            if distance<=750 and u:GetAttackTarget()==bot then c.attackers=c.attackers+1 end
            if SpellTarget(bot,u,c.retreat) then c.targets[#c.targets+1]=u end
        end
    end
    for _,u in ipairs(bot:GetNearbyHeroes(1500,false,BOT_MODE_NONE)) do
        if u~=bot and Valid(u) then
            if u:GetUnitName()==bot:GetUnitName() or u:GetAbilityByName(Q)~=nil then c.peerSource=true end
            if not u:IsIllusion() then c.allies[#c.allies+1]=u end
        end
    end
    c.seriousRetreat=(c.retreat and (bot:GetActiveModeDesire()>=0.95 or HP(bot)<0.45))
        or (HP(bot)<0.25 and c.near>0)
    if c.retreat or Now()>=(s.tradeUntil or -90) then
        s.tradeTarget=nil;s.tradeAttackAt=nil;s.tradeLane=nil
    end
    s.context=c
    return c
end
local function AlliesAt(c,point,radius)
    local n=0;for _,u in ipairs(c.allies) do if Valid(u) and G.Distance(u:GetLocation(),point)<=radius then n=n+1 end end
    return n
end
local function Path(bot,c,origin,point,escape)
    if not IsLocationPassable(point) then return false end
    if not c.towers then c.towers=Tower.Observe(bot,'shikieiki').towers end
    if not c.zones then c.zones=Zones.Get(bot) end
    if escape then
        return G.ValidateMovementSegment(origin,point,c.towers,100) and G.ValidateMovementSegment(origin,point,c.zones,64)
    end
    for _,zone in ipairs(c.towers) do if G.SegmentIntersectsCircle(origin,point,zone,100) then return false end end
    for _,zone in ipairs(c.zones) do if G.SegmentIntersectsCircle(origin,point,zone,64) then return false end end
    return true
end
local function ContactSafe(bot,c,point)
    return not c.retreat and HP(bot)>=0.5 and c.near<=2
        and c.near<=AlliesAt(c,point,950)+1 and Path(bot,c,bot:GetLocation(),point,false)
end
-- Bot API没有modifier施法者getter；同名、多来源或替身歧义窗口内不借用层数。
local function OwnSins(bot,s,c,u)
    if not Valid(u) then return nil,'target_invalid' end
    if Now()<s.ambiguousUntil or c.peerSource then return nil,'illusion_or_peer_window' end
    local count,found=0,nil
    local total=u:NumModifiers()
    if total>256 then return nil,'modifier_count_budget' end
    for index=0,total-1 do
        if u:GetModifierName(index)==SIN then count=count+1;found=index end
    end
    if count==0 then return 0,'no_visible_sins' end
    if count~=1 then return nil,'source_unconfirmed' end
    -- 2019参考有此接口，但7.38实局对象可能未导出；缺失或读取失败时保持来源未知。
    if type(u.GetModifierSourceAbility)~='function' then
        if not s.sourceGetterMissing then
            s.sourceGetterMissing=true
            Log(bot,s,'source_api','unavailable','method=GetModifierSourceAbility fallback=unknown',true)
        end
        return nil,'source_api_unavailable'
    end
    local ok,source=pcall(u.GetModifierSourceAbility,u,found)
    if not ok then return nil,'source_query_failed' end
    if source~=bot:GetAbilityByName(Q) then return nil,'source_unconfirmed' end
    -- 游戏DelAccusation默认只清99层；永久槌后的高层也不能全计入一次W。
    return math.max(0,math.min(99,u:GetModifierStackCount(found))),'source_ability_matches'
end
local function Allowed(w,u,reason)
    return Control.Evaluate(u,{ability=w,impactDelay=w:GetCastPoint()+Special(w,'delay_action',0.1),purpose=reason}).decision=='ALLOW'
end
local function WCandidate(bot,s,c,ordinary)
    local w=bot:GetAbilityByName(W)
    if not Ready(w) or bot:IsSilenced() then return nil end
    local range=w:GetCastRange()
    local best
    for _,u in ipairs(c.targets) do
        local distance=GetUnitToUnitDistance(bot,u)
        if SpellTarget(bot,u,c.retreat) and distance<=range-15 then
            local sins,source=OwnSins(bot,s,c,u)
            local impact=w:GetCastPoint()+Special(w,'delay_action',0.1)
            local raw=(Special(w,'damage_base',50*w:GetLevel())+(sins or 0)*Special(w,'damage_accusation',50+10*w:GetLevel()))
                *(1+bot:GetSpellAmp())
            local damage=Power.EstimateIncomingDamage(u,raw,DAMAGE_TYPE_MAGICAL,0)
            local reason,priority
            if u:IsChanneling() then reason='interrupt';priority=4
            elseif damage>u:GetHealth()+u:GetHealthRegen()*impact+math.max(15,u:GetHealth()*0.03) then reason='kill';priority=3
            elseif c.retreat and (distance<500 or u:GetAttackTarget()==bot) then reason='emergency';priority=2
            elseif ordinary and c.combat and u==c.target and sins and sins>0 and distance>bot:GetAttackRange()*0.75
                and GetUnitToLocationDistance(bot,u:GetExtrapolatedLocation(impact+0.15))>math.min(bot:GetAttackRange()+60,range+50)
                and GetUnitToLocationDistance(bot,u:GetExtrapolatedLocation(impact+0.15))>distance+50 then
                reason='lost_contact';priority=1
            end
            if reason and Allowed(w,u,reason) and (not best or priority>best.priority) then
                best={kind='w',ability=w,target=u,reason=reason,priority=priority,sins=sins,source=source,escape=c.retreat}
            end
        end
    end
    return best
end
local function Point(origin,angle,distance)
    local r=math.rad(angle)
    return Vector(origin.x+math.cos(r)*distance,origin.y+math.sin(r)*distance,origin.z)
end
local function Direction(origin,point) return math.deg(math.atan2(point.y-origin.y,point.x-origin.x)) end
local function EnemiesAt(c,point,radius)
    local count,nearest=0,math.huge
    for _,u in ipairs(c.enemies) do
        if Valid(u) then local d=G.Distance(point,u:GetLocation());nearest=math.min(nearest,d);if d<=radius then count=count+1 end end
    end
    return count,nearest
end
local function Landing(bot,c,origin,point,escape)
    if not IsLocationVisible(point) or not IsRadiusVisible(point,180) or GetHeightLevel(point)~=GetHeightLevel(origin) then return false end
    for _,angle in ipairs({0,90,180,270}) do
        local edge=Point(point,angle,96)
        if not IsLocationPassable(edge) or GetHeightLevel(edge)~=GetHeightLevel(point) then return false end
    end
    return Path(bot,c,origin,point,escape)
end
local function JumpCandidate(bot,s,c,escape)
    if bot:IsMuted() or bot:IsRooted() or Now()<(s.retry.jump or -90) then return nil end
    local item=Inventory.Item(bot,'item_nb9ball')
    if not Ready(item) then item=Inventory.Item(bot,'item_wanmeitiaoyuezhuangzhi') end
    if not Ready(item) then return nil end
    local nb=item:GetName()=='item_nb9ball'
    if nb and bot:HasModifier(JUMP) then return nil end
    -- 两件跳跃的服务端GetCastRange可返回99999，只读KV基础999/499。
    local range=(nb and Special(item,'AbilityCastRange',999) or Special(item,'distance',499))-40
    local origin=Copy(bot:GetLocation())
    local landing
    if escape then
        if not ((c.retreat and (c.nearest<1100 or c.recent)) or (HP(bot)<0.35 and c.recent)) then return nil end
        local home=GetShopLocation(bot:GetTeam(),SHOP_HOME)
        local distance=G.Distance(origin,home)
        if distance<350 then return nil end
        local best=-math.huge
        for _,offset in ipairs({0,-30,30,-60,60,-90,90}) do
            local point=Point(origin,Direction(origin,home)+offset,math.min(range,distance-100))
            local count,nearest=EnemiesAt(c,point,700)
            local progress=distance-G.Distance(point,home)
            if progress>=100 and G.Distance(origin,point)>=250 and count<=c.near
                and (c.nearest==math.huge or nearest>=c.nearest+200) and nearest>=550
                and Landing(bot,c,origin,point,true) then
                local score=math.min(nearest,1800)+progress*0.2
                if score>best then best=score;landing=point end
            end
        end
    elseif c.combat and not c.retreat and c.target and HP(bot)>=0.65 then
        local distance=GetUnitToUnitDistance(bot,c.target)
        local gap=math.min(500,bot:GetAttackRange()-30)
        if distance>gap+250 then
            local predicted=c.target:GetExtrapolatedLocation(item:GetCastPoint()+0.1)
            local point=Point(origin,Direction(origin,predicted),math.min(range,G.Distance(origin,predicted)-gap))
            local enemies=EnemiesAt(c,point,800)
            if enemies<=2 and enemies<=AlliesAt(c,point,950)+1
                and (AlliesAt(c,point,950)>0 or c.target:GetHealth()/math.max(1,c.target:GetMaxHealth())<0.45 or c.target:IsStunned())
                and Landing(bot,c,origin,point,false) then landing=point end
        end
    end
    if not landing then return nil end
    return {kind='jump',ability=item,point=landing,reason=escape and 'escape' or 'chase',
        modifier=nb and JUMP or nil,origin=origin,escape=escape}
end
local function Defense(bot,s,c,urgent)
    if not bot:IsMuted() then
        if urgent then
            local jump=JumpCandidate(bot,s,c,true);if jump then return jump end
            local doll=Inventory.Item(bot,'item_dummy_doll1')
            if Ready(doll) and c.near>0 and (HP(bot)<0.45 or bot:IsRooted() or bot:IsSilenced()) then
                return {kind='doll',ability=doll,reason='survival',escape=true}
            end
        end
        local shield=Inventory.Item(bot,'item_trinity')
        if Ready(shield) and not bot:HasModifier('modifier_item_trinity_active_shield')
            and c.recent and c.near>0 and HP(bot)<(urgent and 0.4 or 0.8) then
            return {kind='shield',ability=shield,modifier='modifier_item_trinity_active_shield',reason='incoming_damage',escape=true}
        end
    end
end
local function EarlyTrade(bot)
    local e,w=bot:GetAbilityByName(E),bot:GetAbilityByName(W)
    return e and w and e:GetLevel()>0 and e:GetLevel()<4 and w:GetLevel()>0
end
local function ManaBudget(bot,ability,c,target)
    local reserve=0
    local w,r=bot:GetAbilityByName(W),bot:GetAbilityByName(R)
    -- 普通Q留一次W的蓝；只在已经进入大招战斗窗口时再预算R，避免整段对线囤蓝。
    if ability:GetName()==Q and w and w:GetLevel()>0 then reserve=w:GetManaCost() end
    if r and r:GetLevel()>0 and r:IsCooldownReady() and c.combat and target==c.target
        and not target:HasModifier(JUDGMENT) and GetUnitToUnitDistance(bot,target)<=r:GetCastRange()-15 then
        reserve=reserve+r:GetManaCost()
    end
    return bot:GetMana()>=ability:GetManaCost()+reserve
end
local function TradeSafe(bot,s,c,target)
    return EarlyTrade(bot) and (c.laning or c.combat) and not c.retreat and not c.seriousRetreat
        and SpellTarget(bot,target,false) and not target:IsAttackImmune() and not bot:IsDisarmed()
        and HP(bot)>=0.55 and c.attackers<=1 and not bot:WasRecentlyDamagedByTower(2)
        and (not c.target or c.target==target)
        and GetUnitToUnitDistance(bot,target)<=math.min(bot:GetAttackRange()+60,bot:GetAbilityByName(W):GetCastRange()-15)
        and ContactSafe(bot,c,target:GetLocation())
end
local function TradeAttackSafe(bot,s,c,target)
    return TradeSafe(bot,s,c,target) and GetUnitToUnitDistance(bot,target)<=bot:GetAttackRange()-15
        and GetUnitToLocationDistance(bot,target:GetExtrapolatedLocation(bot:GetAttackPoint()))<=bot:GetAttackRange()
end
local function TradeAttackPending(bot,s,c)
    if not s.tradeAttackUntil then return false end
    local launched=bot:GetLastAttackTime()>(s.tradeLastAttack or math.huge)
    if launched then Log(bot,s,'observation','early_attack_launch','evidence=last_attack_time_not_hit') end
    if launched or Now()>=s.tradeAttackUntil or not TradeAttackSafe(bot,s,c,s.tradeTarget) then
        s.tradeAttackUntil=nil;return false
    end
    return true
end
local function TradeTarget(bot,s,c)
    if c.target then return TradeSafe(bot,s,c,c.target) and c.target or nil end
    if not c.laning then return nil end
    if s.tradeTarget and TradeSafe(bot,s,c,s.tradeTarget) then return s.tradeTarget end
    local best,score
    for _,u in ipairs(c.targets) do
        if TradeSafe(bot,s,c,u) then
            local value=1000-GetUnitToUnitDistance(bot,u)+(1-HP(u))*150
                +(u:GetAttackTarget()==bot and 120 or 0)
            if not score or value>score then best=u;score=value end
        end
    end
    return best
end
local function QPoint(bot,q,target)
    local origin=bot:GetLocation()
    local point=target:GetExtrapolatedLocation(q:GetCastPoint())
    local range=math.max(0,q:GetCastRange()-15)
    local distance=G.Distance(origin,point)
    -- 点选AOE可覆盖施法距离外的追兵；只裁剪落点，不为Q下追赶移动命令。
    if distance>range+math.max(0,Special(q,'AOE',250)-40) then return nil end
    return distance>range and Point(origin,Direction(origin,point),range) or point
end
local function QCandidate(bot,s,c,target,chain,trade)
    local q=bot:GetAbilityByName(Q)
    if not Ready(q) or bot:IsSilenced() or not SpellTarget(bot,target,false) then return nil end
    if not ManaBudget(bot,q,c,target) then return nil end
    local distance=GetUnitToUnitDistance(bot,target)
    local point=QPoint(bot,q,target)
    if not point then return nil end
    local sins=OwnSins(bot,s,c,target)
    local mark=target:GetModifierByName('modifier_thdots_shikieiki01_mark')
    local marked=mark~=nil and mark>=0 and target:GetModifierRemainingDuration(mark)>q:GetCastPoint()+0.5
    if trade then
        if marked or distance>bot:GetAttackRange()-15 then return nil end
        return {kind='q',ability=q,point=point,target=target,reason='early_q',trade=true,lane=c.laning,sins=sins}
    end
    local many=0;for _,u in ipairs(c.targets) do if G.Distance(u:GetLocation(),point)<=Special(q,'AOE',250)-30 then many=many+1 end end
    local stable=bot:GetAttackTarget()==target and distance<=bot:GetAttackRange()+25
    if chain or (not marked and ((sins~=nil and sins<=2) or not stable)) or (many>=2 and not stable) then
        return {kind='q',ability=q,point=point,target=target,reason=chain and 'chain_mark' or 'mark_or_chase'}
    end
end
local function RetreatQCandidate(bot,s,c)
    local q=bot:GetAbilityByName(Q)
    if not c.retreat or not Ready(q) or bot:IsSilenced() then return nil end
    local best,score
    for _,u in ipairs(c.targets) do
        if SpellTarget(bot,u,true) then
            local distance=GetUnitToUnitDistance(bot,u)
            local closing=GetUnitToLocationDistance(bot,u:GetExtrapolatedLocation(0.45))<distance-20
            local attacking=u:GetAttackTarget()==bot
            local point=QPoint(bot,q,u)
            if point and (attacking or closing or (c.recent and distance<600))
                and Control.Evaluate(u,{ability=q,dimension='movement',impactDelay=q:GetCastPoint()+0.1,
                    purpose='retreat_slow'}).decision=='ALLOW' then
                local value=1000-distance+(attacking and 500 or 0)+(closing and 150 or 0)
                if not score or value>score then
                    score=value;best={kind='q',ability=q,point=point,target=u,reason='retreat_slow',escape=true,retreat=true}
                end
            end
        end
    end
    return best
end
local function EarlyTradeCandidate(bot,s,c)
    if not EarlyTrade(bot) or c.retreat or c.seriousRetreat or bot:IsSilenced() then return nil end
    local target=TradeTarget(bot,s,c)
    if not target then return nil end
    local w,q,e=bot:GetAbilityByName(W),bot:GetAbilityByName(Q),bot:GetAbilityByName(E)
    local distance=GetUnitToUnitDistance(bot,target)
    local sins,source=OwnSins(bot,s,c,target)
    local impact=w:GetCastPoint()+Special(w,'delay_action',0.1)
    local leaving=GetUnitToLocationDistance(bot,target:GetExtrapolatedLocation(impact+0.15))>distance+35
    local allyFollow=false
    for _,ally in ipairs(c.allies) do
        if GetUnitToUnitDistance(ally,target)<=ally:GetAttackRange()+100 and ally:GetAttackTarget()==target then allyFollow=true;break end
    end
    local attacked=s.tradeTarget==target and s.tradeAttackAt and Now()-s.tradeAttackAt>=0.65
        and (sins==nil or sins>=2)
    -- E低级时短换血就兑现W；E三级后稳定普攻更值钱，普通W偏向反打、接队友或离场结算。
    local shortTrade=e:GetLevel()<=2 and ((sins and sins>=2) or attacked
        or (not Ready(q) and w:GetLevel()>=2 and bot:GetAttackTarget()==target and s.tradeTarget~=target))
    local controlValue=target:GetAttackTarget()==bot or allyFollow or leaving
    if Ready(w) and (shortTrade or controlValue) and ManaBudget(bot,w,c,target) and Allowed(w,target,'early_trade') then
        return {kind='w',ability=w,target=target,reason='early_w',trade=true,lane=c.laning,sins=sins,source=source}
    end
    return QCandidate(bot,s,c,target,false,true)
end
local function Select(bot,s,c)
    local candidate=Defense(bot,s,c,true);if candidate then return candidate end
    candidate=WCandidate(bot,s,c,false);if candidate then return candidate end
    candidate=Defense(bot,s,c,false);if candidate then return candidate end
    candidate=RetreatQCandidate(bot,s,c);if candidate then return candidate end
    if c.seriousRetreat then return nil end
    -- Context可跨0.2秒复用；缓存句柄在R/物品读取modifier前必须重新确认仍可见且有效。
    local target=SpellTarget(bot,c.target,false) and c.target or nil
    c.target=target
    if s.chainTarget and (s.chainTarget~=target or not c.combat or c.retreat) then s.chainTarget=nil;s.chainStep=nil end
    if c.laning and not c.combat then
        candidate=EarlyTradeCandidate(bot,s,c);if candidate then return candidate end
    end
    if c.combat and not c.retreat and target then
        local r=bot:GetAbilityByName(R)
        local distance=GetUnitToUnitDistance(bot,target)
        if Ready(r) and not bot:IsSilenced() and not target:HasModifier(JUDGMENT) and Now()>=(s.retry.r or -90) then
            if distance<=r:GetCastRange()-15 then return {kind='r',ability=r,target=target,reason='native_combat_target'} end
            if distance<=r:GetCastRange()+200 and Now()>=s.retryAt and ContactSafe(bot,c,target:GetLocation()) then
                return {kind='r_position',target=target,ability=r,needCast=true,reason='enter_cast_range'}
            end
        end
        local doll=Inventory.Item(bot,'item_dummy_doll1')
        if (not s.chainStep or s.chainStep=='doll') and Ready(doll) and not bot:IsMuted()
            and distance<=bot:GetAttackRange()+150 and HP(bot)>=0.45 then
            return {kind='doll',ability=doll,target=target,reason='attack_chain'}
        end
        if s.chainStep=='doll' then s.chainStep='q' end
        candidate=QCandidate(bot,s,c,target,s.chainStep=='q');if candidate then return candidate end
        if s.chainStep=='q' then s.resumeTarget=target;s.resumeUntil=Now()+0.8;s.chainStep=nil;s.chainTarget=nil end
        local moren=Inventory.Item(bot,'item_morenjingjuan')
        if Ready(moren) and not bot:IsMuted() and distance<=moren:GetCastRange()-15
            and not target:HasModifier('modifier_item_morenjingjuan_antiblink')
            and bot:GetMaxMana()>=target:GetMaxMana() then
            return {kind='moren',ability=moren,target=target,reason='attack_speed_or_contact'}
        end
        candidate=WCandidate(bot,s,c,true);if candidate then return candidate end
        if target==s.rTarget and target:HasModifier(JUDGMENT) and Now()>=s.retryAt then
            local radius=Special(r,'radius_keep_duration',600)
            if distance>=radius-40 and distance<=radius+220 and ContactSafe(bot,c,target:GetLocation()) then
                return {kind='r_position',target=target,ability=r,needCast=false,reason='keep_judgment_range'}
            end
        end
        candidate=JumpCandidate(bot,s,c,false);if candidate then return candidate end
    end
    if c.combat then candidate=EarlyTradeCandidate(bot,s,c);if candidate then return candidate end end
    local horse=Inventory.Item(bot,'item_horse_king')
    if horse and not bot:IsMuted() and Now()>=(s.retry.horse or -90) then
        local wanted=(c.combat or c.retreat) and c.nearest<=1100
            and bot:GetMana()>=bot:GetMaxMana()*Special(horse,'onopen_spend_mana_percent',3)/100
            -- 升级材料实际到手才关闭彗星；物品使用不再依赖购买游标或采购任务。
            and not Inventory.HorseUpgradeReady(bot)
        if horse:GetToggleState()~=wanted and (wanted and Ready(horse) or not wanted and horse:IsCooldownReady()) then
            return {kind='horse',ability=horse,wanted=wanted,reason=wanted and 'combat_mobility' or 'stop_drain'}
        end
    end
    local broom=Inventory.Item(bot,'item_horse_red')
    if Ready(broom) and not bot:IsMuted() and c.near==0 and not bot:WasRecentlyDamagedByAnyHero(4)
        and HP(bot)<0.85 and not bot:HasModifier('modifier_item_horse_red_active') then
        return {kind='broom',ability=broom,modifier='modifier_item_horse_red_active',reason='safe_recovery'}
    end
end
local function Release(bot,s,reason)
    if s.phase then Log(bot,s,'release',reason) end
    s.phase=nil;s.candidate=nil;s.target=nil;s.committed=false;s.deadline=nil;s.expires=nil;s.acquireUntil=nil
    s.retryAt=Now()+0.8
end
local function Acquire(bot,s,c)
    if s.phase or s.pending or Busy(bot) or Disabled(bot) or Actions.Protected(bot) then return end
    if Now()<s.nextOrdinary then return end
    s.nextOrdinary=Now()+0.2
    local candidate=Select(bot,s,c)
    if not candidate or Now()<(s.retry[candidate.kind] or -90) then return end
    s.generation=s.generation+1;s.candidate=candidate;s.target=candidate.target;s.phase=candidate.kind
    if c.combat and candidate.target then s.engageUntil=Now()+2 end
    s.deadline=Now()+(candidate.kind=='r_position' and 1.2 or 0.6);s.expires=s.deadline;s.acquireUntil=Now()+0.4
    s.startDistance=candidate.target and GetUnitToUnitDistance(bot,candidate.target) or nil
    s.progressAt=Now();s.moveAt=-90
end
local function Submit(bot,s,candidate)
    local a=candidate.ability
    if Busy(bot) or Disabled(bot) or Actions.Protected(bot) or not a or a:IsNull() then return false end
    if a:IsItem() and bot:IsMuted() or not a:IsItem() and bot:IsSilenced() then return false end
    if candidate.wanted~=false and not Ready(a) then return false end
    if candidate.wanted==false and not a:IsCooldownReady() then return false end
    local target=candidate.target
    -- 下单边界重扫可见危险；普通0.2秒缓存不能跨过模式切换继续换血。
    s.context=nil;s.nextScan=-90
    local c=Context(bot,s)
    local unitTarget=candidate.kind=='w' or candidate.kind=='r' or candidate.kind=='moren'
    if target and not SpellTarget(bot,target,candidate.escape==true or candidate.reason=='emergency') then return false end
    if (c.retreat or c.seriousRetreat) and not candidate.escape and candidate.reason~='interrupt'
        and candidate.reason~='kill' and candidate.reason~='emergency' then return false end
    if candidate.trade and (not TradeSafe(bot,s,c,target) or not ManaBudget(bot,a,c,target)) then return false end
    if candidate.trade and candidate.kind=='w' and not Allowed(a,target,'early_trade') then return false end
    if candidate.reason=='retreat_slow' then
        local fresh=RetreatQCandidate(bot,s,c)
        if not fresh or fresh.target~=target then return false end
    end
    if target and candidate.reason~='interrupt' and candidate.reason~='kill' and candidate.reason~='emergency'
        and not candidate.escape and not candidate.trade and Target(bot)~=target then return false end
    if unitTarget and (not target or GetUnitToUnitDistance(bot,target)>a:GetCastRange()) then return false end
    if candidate.kind=='q' then
        candidate.point=QPoint(bot,a,target)
        if not candidate.point or (not candidate.escape and not ManaBudget(bot,a,c,target)) then return false end
    end
    local duration=candidate.kind=='w' and Special(a,'delay_action',0.1) or candidate.kind=='doll' and 0.15 or 0.03
    local p={handle=a,kind=candidate.kind,target=target,point=candidate.point,modifier=candidate.modifier,wanted=candidate.wanted,
        issuedAt=Now(),before=a:GetCooldownTimeRemaining(),settleUntil=Now()+a:GetCastPoint()+duration,
        untilAt=Now()+math.max(0.65,a:GetCastPoint()+0.7),candidate=candidate}
    if candidate.kind=='doll' then
        -- 即使未确认生成，也先保留保守歧义窗口；不能提前把幻象罪名当成本体。
        s.ambiguousUntil=math.max(s.ambiguousUntil,Now()+0.1+Special(a,'illusions_duration',25)+9.8)
    end
    if candidate.kind=='jump' then p.origin=Copy(bot:GetLocation());p.hadModifier=candidate.modifier and bot:HasModifier(candidate.modifier) end
    s.resumeTarget=nil;s.resumeTrade=nil;s.tradeAttackUntil=nil
    if candidate.escape then
        s.chainTarget=nil;s.chainStep=nil
        s.tradeTarget=nil;s.tradeAttackAt=nil;s.tradeLane=nil;s.tradeUntil=-90
    elseif candidate.trade then
        if s.tradeTarget~=target or Now()>=(s.tradeUntil or -90) then
            s.tradeTarget=target;s.tradeUntil=Now()+2.8;s.tradeAttackAt=nil
        end
        s.tradeLane=candidate.lane==true
    end
    s.pending=p;s.committed=true;s.phase=candidate.kind;s.deadline=p.untilAt;s.expires=p.untilAt
    if target and c and c.combat then s.engageUntil=Now()+2 end
    if candidate.point then bot:Action_UseAbilityOnLocation(a,candidate.point)
    elseif unitTarget then bot:Action_UseAbilityOnEntity(a,target)
    else bot:Action_UseAbility(a) end
    Actions.NoteIssued(bot,'ability',target,candidate.point)
    Log(bot,s,'order',candidate.kind,string.format('reason=%s sins=%s source=%s',candidate.reason or '-',tostring(candidate.sins),candidate.source or '-'))
    if candidate.reason=='retreat_slow' then
        Log(bot,s,'retreat_q_order','retreat_slow',string.format(
            'q_level=%d point_x=%.1f point_y=%.1f target_ms=%.1f evidence=order_only %s',
            a:GetLevel(),candidate.point.x,candidate.point.y,target:GetCurrentMovementSpeed(),UnitFields(target,'target')),true)
    end
    return true
end
local function ObservePending(bot,s)
    local p=s.pending
    if not p then return false end
    local a=p.handle
    if a:IsNull() then s.pending=nil;Release(bot,s,'handle_lost');return true end
    local live=a:IsInAbilityPhase() or a:IsChanneling()
    p.phaseSeen=p.phaseSeen or live
    p.cooldownSeen=p.cooldownSeen or a:GetCooldownTimeRemaining()>p.before+0.01
    local observed=p.cooldownSeen
    if p.wanted~=nil then observed=a:GetToggleState()==p.wanted end
    if p.modifier then observed=bot:HasModifier(p.modifier) end
    if p.kind=='r' then observed=Valid(p.target) and p.target:HasModifier(JUDGMENT) end
    if p.kind=='doll' then observed=(s.minionSeenAt or -90)>=p.issuedAt end
    if p.kind=='moren' then observed=Valid(p.target) and p.target:HasModifier('modifier_item_morenjingjuan_antiblink') end
    if p.kind=='jump' then
        p.moved=G.Distance(p.origin,bot:GetLocation());p.error=G.Distance(p.point,bot:GetLocation())
        observed=p.moved>=180 and p.error<=160 and (not p.modifier or (not p.hadModifier and bot:HasModifier(p.modifier)))
    end
    if not live and Now()>=p.settleUntil and observed then
        local evidence=(p.kind=='q' or p.kind=='w') and 'cooldown_only_not_hit_proof'
            or p.kind=='jump' and 'position_and_required_buff' or p.kind=='doll' and 'own_minion_observed'
            or p.wanted~=nil and 'toggle_state' or p.target and 'visible_debuff' or 'self_modifier'
        Log(bot,s,p.kind=='jump' and 'jump_arrived' or 'observation',p.kind,
            string.format('evidence=%s cooldown_edge=%s phase_seen=%s moved=%s error=%s',
                evidence,tostring(p.cooldownSeen==true),tostring(p.phaseSeen==true),tostring(p.moved),tostring(p.error)))
        if p.kind=='r' then s.rTarget=p.target;s.chainTarget=p.target;s.chainStep='doll'
        elseif p.kind=='doll' and p.candidate.reason=='attack_chain' then s.chainTarget=p.target;s.chainStep='q'
        elseif p.kind=='q' and s.chainTarget==p.target then
            s.resumeTarget=p.target;s.resumeUntil=Now()+0.8;s.chainStep=nil;s.chainTarget=nil
        elseif p.candidate.trade then
            -- 对线只补一次有界普攻，不改原生目标；危险/撤退可随时取消尚未执行的补攻。
            s.resumeTarget=p.target;s.resumeUntil=Now()+0.8;s.resumeTrade=true
            if p.kind=='w' then s.tradeUntil=math.min(s.tradeUntil or Now()+0.8,Now()+0.8) end
        end
        s.pending=nil;Release(bot,s,'observation_complete');s.context=nil;s.nextScan=-90
    elseif not live and Now()>=p.untilAt then
        Log(bot,s,'unconfirmed',p.kind,'cooldown_edge='..tostring(p.cooldownSeen==true))
        s.retry[p.kind]=Now()+(p.kind=='jump' and 2 or 0.8)
        if p.kind=='doll' and p.candidate.reason=='attack_chain' then s.chainStep='q' end
        s.pending=nil;Release(bot,s,'confirmation_deadline')
    end
    return true
end
local function Position(bot,s,c)
    local plan=s.candidate
    local target=plan and plan.target
    if not target or target~=Target(bot) or not SpellTarget(bot,target,false) or not c.combat or c.retreat
        or not ContactSafe(bot,c,target:GetLocation()) or Now()>s.deadline then Release(bot,s,'position_invalid_or_unsafe');return false end
    if bot:GetActiveMode()~=BOT_MODE_EVASIVE_MANEUVERS then
        if Now()>s.acquireUntil then Release(bot,s,'mode_not_acquired');return false end
        return true
    end
    local distance=GetUnitToUnitDistance(bot,target)
    if plan.needCast and Ready(plan.ability) and distance<=plan.ability:GetCastRange()-15 then
        s.phase=nil;s.candidate=nil
        return Submit(bot,s,{kind='r',ability=plan.ability,target=target,reason='position_reached'})
    end
    local radius=Special(plan.ability,'radius_keep_duration',600)
    if not plan.needCast and (target~=s.rTarget or not target:HasModifier(JUDGMENT)) then Release(bot,s,'judgment_lost');return false end
    if distance<=radius-80 then Release(bot,s,'inside_release_radius');return false end
    if s.startDistance-distance>=35 then s.startDistance=distance;s.progressAt=Now()
    elseif Now()-s.progressAt>=0.55 then Release(bot,s,'no_distance_progress');return false end
    local origin=bot:GetLocation()
    local point=Point(origin,Direction(origin,target:GetLocation()),math.min(180,math.max(25,distance-(radius-90))))
    if not Path(bot,c,origin,point,false) then Release(bot,s,'unsafe_segment');return false end
    if Now()>=s.moveAt then Actions.Move(bot,point,70);s.moveAt=Now()+0.15 end
    return true
end
function M.GetDesire(bot)
    if not M.IsHero(bot) or not bot:IsAlive() then return 0 end
    local s=State(bot)
    if M.Protected(bot) then return 1.01 end
    local c=Context(bot,s)
    if s.resumeTrade and (Now()>=(s.resumeUntil or -90) or not TradeAttackSafe(bot,s,c,s.resumeTarget)) then
        s.resumeTarget=nil;s.resumeTrade=nil
    end
    if s.phase and (Now()>(s.deadline or -90) or (c.seriousRetreat and not (s.candidate and s.candidate.escape))) then Release(bot,s,'candidate_expired_or_retreat') end
    Acquire(bot,s,c)
    if s.phase then return 0.98 end
    -- 补攻只争取一次立即可执行的动作，最多0.8秒；不保护站桩，危险到来即让出。
    if TradeAttackPending(bot,s,c) then return 0.98 end
    if s.resumeTrade and s.resumeTarget and Now()<(s.resumeUntil or -90)
        and TradeAttackSafe(bot,s,c,s.resumeTarget) then return 0.98 end
    return 0
end
function M.Think(bot)
    if not M.IsHero(bot) then return false end
    local s=State(bot)
    ObserveSkills(bot,s)
    if not bot:IsAlive() then
        s.pending=nil;s.chainTarget=nil;s.chainStep=nil;s.resumeTarget=nil;s.resumeTrade=nil
        s.tradeTarget=nil;s.tradeAttackAt=nil;s.tradeAttackUntil=nil;s.tradeLane=nil;s.tradeUntil=-90;Release(bot,s,'death');return true
    end
    if s.lastThink==Now() then return s.lastHandled==true end
    s.lastThink=Now();s.lastHandled=true
    if ObservePending(bot,s) then return true end
    if Busy(bot) or Disabled(bot) or M.Protected(bot) or Actions.Protected(bot) then return true end
    local c=Context(bot,s)
    if s.phase and Now()>(s.deadline or -90) then Release(bot,s,'candidate_deadline') end
    if s.phase=='r_position' then if Position(bot,s,c) then return true end end
    Acquire(bot,s,c)
    if s.phase=='r_position' then return Position(bot,s,c) end
    local candidate=s.candidate
    if candidate then
        -- 下单前重读目标/危险；普通连招不能在已转入严重撤退后继续占用动作。
        if c.seriousRetreat and not candidate.escape and candidate.reason~='emergency' and candidate.reason~='interrupt' then Release(bot,s,'yield_retreat')
        elseif Submit(bot,s,candidate) then return true
        else Release(bot,s,'candidate_no_longer_executable') end
    end
    if TradeAttackPending(bot,s,c) then return true end
    if s.resumeTarget then
        local target=s.resumeTarget;local trade=s.resumeTrade;s.resumeTarget=nil;s.resumeTrade=nil
        if Now()<s.resumeUntil and not c.retreat and not c.seriousRetreat and HP(bot)>=0.45
            and SpellTarget(bot,target,false)
            and ((trade and TradeAttackSafe(bot,s,c,target)) or (not trade and c.combat and target==Target(bot))) then
            local before=trade and bot:GetLastAttackTime()
            local handled,issued=Actions.Attack(bot,target,trade==true)
            if handled then
                if trade then
                    s.tradeAttackAt=Now();s.tradeLastAttack=before
                    s.tradeAttackUntil=math.min(s.resumeUntil,Now()+math.max(0.35,bot:GetAttackPoint()+0.2))
                    Log(bot,s,issued and 'order' or 'observation','early_attack','bounded_followup=true reused='..tostring(not issued))
                end
                return true
            end
        end
    end
    s.lastHandled=false;return false
end
function M.OnEnd(bot)
    if not M.IsHero(bot) then return false end
    local s=State(bot)
    if s.phase and not s.pending then Release(bot,s,'mode_end') end
    return s.pending~=nil or M.Protected(bot)
end
return M
