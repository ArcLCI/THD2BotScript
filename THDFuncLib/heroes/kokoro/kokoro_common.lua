local UnitScan = require(GetScriptDirectory()..'/THDFuncLib/unit_scan')
-- 秦心R1.7：保留主动进攻，补斩击后收手、孤身Q退路与短前摇施放确认。
require(GetScriptDirectory()..'/thd2_item_usage')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local Consumables=require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local J=require(GetScriptDirectory()..'/THDFuncLib/thd_func')
local G=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/avoidance_geometry')
local Towers=require(GetScriptDirectory()..'/THDFuncLib/modes/shared/tower_safety')
local Zones=require(GetScriptDirectory()..'/THDFuncLib/modes/evasive/skill_zones')
local S={Q='ability_thdots_kokoro01',W='ability_thdots_kokoro02',E='ability_thdots_kokoro03',
    R='ability_thdots_kokoro04',RW='ability_thdots_kokoro04_WBC',
    D='ability_thdots_kokoroEx',F='ability_thdots_kokoroEx_2',
    MASK='modifier_ability_thdots_kokoroEx_2',FOLLOW='modifier_ability_thdots_kokoro03_release',
    RCAST='modifier_ability_thdots_kokoro04_caster',SLASH='modifier_ability_thdots_kokoro04_caster_wanbaochui'}
function S.Now() return DotaTime() end
function S.Copy(p) return Vector(p.x,p.y,p.z) end
function S.HP(u) return u:GetHealth()/math.max(1,u:GetMaxHealth()) end
S.Distance=G.Distance
function S.Visible(u) return u~=nil and not u:IsNull() and u:IsAlive() and u:CanBeSeen() end
function S.IsHero(bot)
    return bot~=nil and bot==GetBot() and bot:GetUnitName()=='npc_dota_hero_legion_commander'
        and bot:IsHero() and not bot:IsIllusion()
end
function S.Enemy(bot,u)
    return S.Visible(u) and u:GetTeam()~=bot:GetTeam() and not u:IsInvulnerable()
end
function S.HeroEnemy(bot,u) return S.Enemy(bot,u) and u:IsHero() and IsEnemyHeroCandidate(u,bot) end
function S.State(bot)
    bot.THD_Kokoro=bot.THD_Kokoro or {issuedAt=-90}
    return bot.THD_Kokoro
end
function S.Log(bot,event,reason)
    print(string.format('[BOT][Kokoro] revision=R1.7 pid=%d time=%.3f event=%s reason=%s',
        bot:GetPlayerID(),S.Now(),event,reason or 'none'))
end
function S.Special(a,key,fallback)
    local value=a and a:GetSpecialValueFloat(key) or 0
    return value>0 and value or fallback
end
function S.Remaining(bot,name)
    if not bot:HasModifier(name) then return 0 end
    local index=bot:GetModifierByName(name)
    return index and index>=0 and math.max(0,bot:GetModifierRemainingDuration(index)) or 0
end
function S.Mask(bot)
    local talent=bot:GetAbilityByName('special_bonus_unique_kokoro_5')
    local all=talent~=nil and talent:GetLevel()>0
    local index=bot:GetModifierByName(S.MASK)
    local stack=index and index>=0 and bot:GetModifierStackCount(index) or 0
    return {rage=all or stack==1,joy=all or stack==2,sorrow=all or stack==3,stack=stack,all=all}
end
function S.Item(bot,name)
    for i=0,5 do local a=bot:GetItemInSlot(i);if a and a:GetName()==name then return a end end
end
local buildItems={
    item_mushroom_kebab=true,item_horse_red=true,item_leiyunzhiyuchuan=true,item_camera=true,
    item_UFO=true,item_wanbaochui=true,item_dragon_star=true,item_horse_king=true,
    item_feixiangjian=true,item_glutton_spork=true,item_ganggenier=true,item_trinity=true,
    item_wanmeitiaoyuezhuangzhi=true,item_gap_creator=true,item_nb9ball=true,
}
-- 只读实际携带的成装；储藏室、信使上的装备与未合成散件不算已经占满六件。
function S.BuildInventory(bot)
    local count,kebabs=0,0
    for slot=0,8 do
        local item=bot:GetItemInSlot(slot)
        if item then
            local name=item:GetName()
            if buildItems[name] then count=count+1 end
            if name=='item_mushroom_kebab' then kebabs=kebabs+1 end
        end
    end
    return count,kebabs
end
function S.Ready(a)
    return a~=nil and not a:IsNull() and not a:IsHidden() and a:IsActivated()
        and (a:IsItem() or a:GetLevel()>0) and a:IsFullyCastable()
end
function S.MobilityAllowed(bot)
    return not bot:IsRooted() and not bot:HasModifier('modifier_item_morenjingjuan_antiblink')
        and not IsYugi04NoDisplacementActive(bot)
end
function S.CanCast(bot,a)
    if not S.Ready(a) or bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() or bot:IsChanneling() then return false end
    -- IsFullyCastable不覆盖背包换入禁用；按共享句柄记录放行后才允许建立动作保护。
    if a:IsItem() then return not bot:IsMuted() and Consumables.IsBackpackReady(bot,a) end
    return not bot:IsSilenced()
end
function S.Toward(origin,point,length)
    local distance=G.Distance(origin,point)
    if distance<1 then return S.Copy(origin) end
    return origin+(point-origin)*(math.min(length,distance)/distance)
end
function S.Count(bot,list,point,radius)
    local n=0
    for _,u in ipairs(list) do
        if S.Visible(u) and G.Distance(point,u:GetLocation())<=radius then n=n+1 end
    end
    return n
end
function S.Context(bot)
    local s,now=S.State(bot),S.Now()
    if not s.context or s.scanAt~=now then
        local c={enemies={},allies={bot},creeps={}}
        for _,u in ipairs(bot:GetNearbyHeroes(1599,true,BOT_MODE_NONE)) do
            if S.HeroEnemy(bot,u) then c.enemies[#c.enemies+1]=u end
        end
        for _,u in ipairs(bot:GetNearbyHeroes(1599,false,BOT_MODE_NONE)) do
            if u~=bot and S.Visible(u) and not u:IsIllusion() then c.allies[#c.allies+1]=u end
        end
        -- 2019 Bot API说明此列表已包含中立生物，不再次追加野怪造成回血/分流计数翻倍。
        for _,u in ipairs(bot:GetNearbyCreeps(1200,true)) do if S.Enemy(bot,u) then c.creeps[#c.creeps+1]=u end end
        c.towers=Towers.Observe(bot,'kokoro').towers;c.zones=Zones.Get(bot)
        s.context=c;s.scanAt=now
    end
    local c=s.context
    -- 列表复用不授权读取已失视敌人；压力与模式每次按当前状态计算。
    for _,list in ipairs({c.enemies,c.allies,c.creeps}) do
        for i=#list,1,-1 do if not S.Visible(list[i]) then table.remove(list,i) end end
    end
    c.profile=Profile.GetProfileOrDefault(bot,Profile.DAMAGE)
    c.front=c.profile==Profile.FRONTLINE;c.mask=S.Mask(bot)
    c.damage=c.profile==Profile.DAMAGE
    c.laning=J.IsInLaningPhase() or bot:GetActiveMode()==BOT_MODE_LANING
    c.retreat=bot:GetActiveMode()==BOT_MODE_RETREAT
    c.recent=bot:WasRecentlyDamagedByAnyHero(2) or bot:WasRecentlyDamagedByTower(1.5)
    c.nearest=math.huge;c.attackers=0
    for _,u in ipairs(c.enemies) do
        c.nearest=math.min(c.nearest,GetUnitToUnitDistance(bot,u))
        if u:GetAttackTarget()==bot and GetUnitToUnitDistance(bot,u)<=u:GetAttackRange()+180 then c.attackers=c.attackers+1 end
    end
    c.pressured=c.recent or c.attackers>0
    -- 前排近身续航保留喜面具；25级三面具常驻后不再限制正常换面动作。
    c.keepJoy=c.front and c.mask.joy and not c.mask.all and bot:GetMaxHealth()-bot:GetHealth()>=120
        and (c.nearest<500 or S.Count(bot,c.creeps,bot:GetLocation(),380)>=2)
    c.serious=(S.HP(bot)<0.3 and (c.pressured or c.nearest<800))
        or c.retreat and (S.HP(bot)<0.5 or bot:GetActiveModeDesire()>=0.95)
    local target=bot:GetTarget()
    if not S.HeroEnemy(bot,target) then target=bot:GetAttackTarget() end
    c.target=S.HeroEnemy(bot,target) and target or nil
    return c
end
local function CanWithdraw(bot,entry,reservedMana)
    if not S.MobilityAllowed(bot) then return false end
    local reserve=reservedMana or (entry and entry:GetManaCost() or 0)
    local q=bot:GetAbilityByName(S.Q)
    if q~=entry and S.CanCast(bot,q) and bot:GetMana()>=reserve+q:GetManaCost() then return true end
    local jump=S.Item(bot,'item_nb9ball') or S.Item(bot,'item_wanmeitiaoyuezhuangzhi')
    return jump~=entry and S.CanCast(bot,jump) and bot:GetMana()>=reserve+jump:GetManaCost()
end
local function SupportCount(bot,c,point)
    local count=0
    for _,ally in ipairs(c.allies) do
        if ally~=bot and S.Visible(ally) and S.HP(ally)>=0.35 and G.Distance(point,ally:GetLocation())<=1200 then
            count=count+1
        end
    end
    return count
end
function S.SoloQAllowed(bot,c,point,target)
    if SupportCount(bot,c,point)>0 then return true end
    -- 只补孤身进场：落点可能超出自身1599扫描圈，按2019 API枚举可见敌方英雄。
    local enemies=0
    for _,u in ipairs(UnitScan.Units(UNIT_LIST_ENEMY_HEROES)) do
        if S.HeroEnemy(bot,u) and G.Distance(point,u:GetLocation())<=1000 then enemies=enemies+1 end
    end
    local q,w=bot:GetAbilityByName(S.Q),bot:GetAbilityByName(S.W)
    if target and S.HeroEnemy(bot,target) and not target:IsMagicImmune() then
        local damage=S.Special(q,'damage',50)*(c.mask.rage and 2 or 1)
        if G.Distance(point,target:GetLocation())<=1000
            and S.Damage(bot,target,damage,DAMAGE_TYPE_MAGICAL)>target:GetHealth()+35 then enemies=enemies-1 end
    end
    -- 单挑/明确减员保留R1.6放行；孤身打多人须在QW之后还留有跳跃或可用斩击。
    if enemies<=1 then return true end
    local reserve=q:GetManaCost()+(S.Ready(w) and w:GetManaCost() or 0)
    if CanWithdraw(bot,q,reserve) then return true end
    local rw=bot:GetAbilityByName(S.RW)
    return S.CanCast(bot,rw) and bot:GetMana()>=reserve+rw:GetManaCost()
        and target~=nil and S.HeroEnemy(bot,target) and not target:IsMagicImmune() and not target:IsAttackImmune()
        and not IsMagicBlocking(target) and G.Distance(point,target:GetLocation())<=rw:GetCastRange()-20
        and S.Count(bot,c.creeps,point,600)<=2
end
local function SafePoint(bot,c,point,escape,skillDash,entry,killTarget)
    if not IsLocationPassable(point) then return false end
    if not escape and not IsLocationVisible(point) then return false end
    local foe=bot:GetTeam()==TEAM_RADIANT and TEAM_DIRE or TEAM_RADIANT
    if G.Distance(point,GetShopLocation(foe,SHOP_HOME))<1700 then return false end
    local origin=bot:GetLocation()
    -- 逃生仍沿用单调远离危险的规则；技能进攻只缩小塔外缓冲，已知技能危险区不变。
    skillDash=skillDash and not escape
    local health=S.HP(bot)
    -- 正要用于进场的Q不能同时算作退路，跳跃装备也须已度过背包换入禁用。
    local withdraw=skillDash and CanWithdraw(bot,entry)
    local towerEntries,towerContacts=0,0
    if skillDash then
        for _,tower in ipairs(c.towers) do
            local zone={center=tower.center,radius=tower.attackRange+50}
            if G.SegmentIntersectsCircle(origin,point,zone,0) then towerContacts=towerContacts+1 end
            if not G.ValidateMovementSegment(origin,point,{zone},0,false) then
                towerEntries=towerEntries+1
                -- 单座外塔可按下方的血量/退路/人数评估，高地与多塔仍不主动进入。
                if c.retreat or c.serious or tower.highGround or towerEntries>1 then return false end
            end
        end
        if towerEntries>0 and towerContacts>1 then return false end
    elseif not G.ValidateMovementSegment(origin,point,c.towers,100,escape) then return false end
    if not G.ValidateMovementSegment(origin,point,c.zones,64,escape) then return false end
    local enemies=S.Count(bot,c.enemies,point,750)
    if escape then
        return enemies<=S.Count(bot,c.enemies,origin,750)
    end
    -- 斩杀后的落点不把将被击杀的目标算作持续压力，健康且留有退路时可主动打人数劣势。
    if skillDash and killTarget and S.Visible(killTarget)
        and G.Distance(point,killTarget:GetLocation())<=750 then enemies=math.max(0,enemies-1) end
    local allyRadius=skillDash and 1200 or 1000
    local allies=S.Count(bot,c.allies,point,allyRadius)+(G.Distance(origin,point)>allyRadius and 1 or 0)
    if towerEntries>0 then
        local enter=killTarget and health>=0.6 or health>=0.7 and (withdraw or allies>enemies)
        if not enter or enemies>2 or enemies>allies+(withdraw and 1 or 0) then return false end
    end
    local extra=skillDash and health>=0.5 and enemies<=3 and 1 or 0
    if skillDash and health>=0.75 and withdraw and enemies<=3 then extra=2 end
    local minimum=skillDash and (c.front and 0.3 or 0.35) or (c.front and 0.4 or 0.5)
    return enemies<=allies+extra and health>=minimum
end
function S.SafePoint(bot,c,point,escape) return SafePoint(bot,c,point,escape,false) end
function S.SafeSkillPoint(bot,c,point,escape,entry,killTarget) return SafePoint(bot,c,point,escape,true,entry,killTarget) end
function S.EscapePoint(bot,c,range)
    local origin=bot:GetLocation()
    local home=GetShopLocation(bot:GetTeam(),SHOP_HOME)
    local delta=home-origin
    if delta:Length2D()<150 then return nil end
    local direction=delta/delta:Length2D()
    local best,score=nil,-math.huge
    for _,angle in ipairs({0,35,-35,70,-70}) do
        local r=math.rad(angle)
        local d=Vector(direction.x*math.cos(r)-direction.y*math.sin(r),direction.x*math.sin(r)+direction.y*math.cos(r),0)
        for _,scale in ipairs({1,0.65}) do
            local point=origin+d*math.min(range*scale,delta:Length2D())
            if S.SafePoint(bot,c,point,true) then
                local nearest=1600
                for _,u in ipairs(c.enemies) do nearest=math.min(nearest,G.Distance(point,u:GetLocation())) end
                local progress=G.Distance(origin,home)-G.Distance(point,home)
                local value=nearest+progress*0.5
                if progress>100 and (c.nearest==math.huge or nearest>=c.nearest+100) and value>score then best,score=point,value end
            end
        end
    end
    return best
end
function S.DisengagePoint(bot,c)
    local s,now=S.State(bot),S.Now()
    local post=s.postSlash
    if not post or now>=post.untilAt then s.postSlash=nil;s.disengage=nil;return nil end
    -- 仅为能立即执行的撤离点抬高ROAM，不覆盖施法、TP、控制或队列。
    if s.pending or s.aim or bot.THD_TP or bot:NumQueuedActions()>0 or Actions.Protected(bot,'kokoro')
        or bot:IsStunned() or bot:IsHexed() or bot:IsNightmared() or bot:IsRooted()
        or bot:HasModifier('modifier_thdots_medicine04_debuff') then s.disengage=nil;return nil end
    c=c or S.Context(bot)
    local origin,target=bot:GetLocation(),c.target
    if not target then
        local nearest=1200
        for _,u in ipairs(c.enemies) do
            local distance=GetUnitToUnitDistance(bot,u)
            if distance<nearest then target,nearest=u,distance end
        end
    end
    local danger=false
    for _,tower in ipairs(c.towers) do
        local distance=G.Distance(origin,tower.center)
        local zone={center=tower.center,radius=tower.attackRange+150}
        -- 斩击结束后不接管正常近战；只阻止继续追入高地或留在锁定自己的塔下。
        if distance<=zone.radius and (tower.highGround or tower.locked)
            or tower.highGround and target and S.HeroEnemy(bot,target)
            and G.Distance(target:GetLocation(),tower.center)<distance
            and G.SegmentIntersectsCircle(origin,target:GetLocation(),zone,0) then danger=true;break end
    end
    danger=danger or c.pressured and S.Count(bot,c.enemies,origin,750)>SupportCount(bot,c,origin)+1
    if not danger then s.disengage=nil;return nil end
    local plan=s.disengage
    if plan and G.Distance(origin,plan.point)>80 and S.SafePoint(bot,c,plan.point,true)
        and G.ValidateLocalTerrainSegment(origin,plan.point,false) then
        local remaining=G.Distance(origin,plan.point)
        if plan.bestDistance-remaining>=24 then plan.bestDistance,plan.progressAt=remaining,now end
        if now-plan.progressAt>=1 then
            s.postSlash=nil;s.disengage=nil;S.Log(bot,'release','post_slash_no_progress');return nil
        end
    else
        local point=S.EscapePoint(bot,c,450)
        if not point or not G.ValidateLocalTerrainSegment(origin,point,false) then s.disengage=nil;return nil end
        plan={point=point,bestDistance=G.Distance(origin,point),progressAt=now}
        s.disengage=plan
    end
    plan.untilAt=math.min(post.untilAt,now+0.25)
    return plan.point
end
function S.Damage(bot,target,raw,damageType)
    return target:GetActualIncomingDamage(raw*(1+math.max(0,bot:GetSpellAmp())),damageType)
end
local auditAbilities={{'Q',S.Q},{'W',S.W},{'E',S.E},{'R',S.R},{'RW',S.RW},{'D',S.D},{'F',S.F},
    {'stats','special_bonus_all_stats_5'},{'attack','special_bonus_attack_damage_25'},
    {'t1','special_bonus_unique_kokoro_1'},{'t2','special_bonus_unique_kokoro_2'},
    {'t3','special_bonus_unique_kokoro_3'},{'t4','special_bonus_unique_kokoro_4'},
    {'t5','special_bonus_unique_kokoro_5'},{'t6','special_bonus_unique_kokoro_6'}}
local function ObserveStatus(bot,s,now)
    if now<(s.nextAudit or -90) then return end
    s.nextAudit=now+1
    -- 每秒仅核对自身，等级/天赋/升级R可见性变化才输出，避免以估算等级代替实际加点。
    local parts={}
    for _,entry in ipairs(auditAbilities) do
        local a=bot:GetAbilityByName(entry[2])
        parts[#parts+1]=entry[1]..':'..tostring(a and a:GetLevel() or -1)
    end
    local rw=bot:GetAbilityByName(S.RW)
    local upgraded=rw~=nil and not rw:IsHidden() and rw:IsActivated()
    local profile=Profile.GetProfileOrDefault(bot,Profile.DAMAGE)
    local levels=table.concat(parts,',')
    local signature=table.concat({bot:GetLevel(),bot:GetAbilityPoints(),profile,tostring(upgraded),levels},'|')
    if signature~=s.auditSignature then
        s.auditSignature=signature
        print(string.format('[BOT][KokoroState] revision=R1.3 pid=%d time=%.3f level=%d points=%d profile=%s upgraded=%s skills=%s',
            bot:GetPlayerID(),now,bot:GetLevel(),bot:GetAbilityPoints(),profile,tostring(upgraded),levels))
    end
    local arrival=bot.THD_TPOutcome
    if not bot:IsAlive() or not arrival or now<arrival.at or now>arrival.at+8 then return end
    local step=math.floor((now-arrival.at)/2)
    if s.arrivalAuditAt==arrival.at and s.arrivalAuditStep==step then return end
    s.arrivalAuditAt,s.arrivalAuditStep=arrival.at,step
    local c=S.Context(bot)
    local point=bot:GetLocation()
    print(string.format('[BOT][KokoroArrival] revision=R1.3 pid=%d time=%.3f age=%.3f purpose=%s hp=%.3f mode=%d enemies=%d allies=%d nearest=%.0f target_pid=%d x=%.0f y=%.0f',
        bot:GetPlayerID(),now,now-arrival.at,arrival.purpose,S.HP(bot),bot:GetActiveMode(),#c.enemies,#c.allies,
        c.nearest==math.huge and -1 or c.nearest,c.target and c.target:GetPlayerID() or -1,point.x,point.y))
end
function S.Observe(bot)
    local s,now=S.State(bot),S.Now()
    -- 施法/死亡等提前返回前也观测库存，避免专属入口长期绕过通用物品Think而漏记换入。
    Consumables.ObserveInventory(bot)
    if not bot:IsAlive() then
        s.pending,s.eTarget,s.aim,s.context,s.comet=nil,nil,nil,nil,nil;s.scanAt=nil
        s.wFollow=nil;s.slashing=nil;s.postSlash=nil;s.disengage=nil
        ObserveStatus(bot,s,now)
        return
    end
    local p=s.pending
    if p and p.kind=='e' and bot:HasModifier(S.FOLLOW) and not p.confirmed then
        s.eTarget=p.target;s.eAt=now;p.confirmed=true
    end
    if not bot:HasModifier(S.FOLLOW) then s.eTarget=nil end
    if bot:HasModifier(S.RCAST) or bot:HasModifier(S.SLASH) then s.eTarget=nil;s.aim=nil end
    if bot:HasModifier(S.SLASH) then
        s.slashing=true;s.postSlash=nil;s.disengage=nil
    elseif s.slashing then
        -- 从真实斩击状态退出才开始六秒复核；普通战斗不强制后退，也不延长窗口。
        s.slashing=nil;s.postSlash={untilAt=now+6};s.wFollow=nil
    end
    if p and p.awaitReceipt and not p.handle:IsNull() then
        local received=p.kind=='e' and bot:HasModifier(S.FOLLOW)
            or p.kind=='e_follow' and not bot:HasModifier(S.FOLLOW)
            or p.kind=='slash' and bot:HasModifier(S.SLASH)
            or (p.kind=='f_combat' or p.kind=='f_survival') and bot:HasModifier('modifier_ability_thdots_kokoroEx_2_active')
            or p.handle:GetCooldownTimeRemaining()>0
        local casting=p.handle:IsInAbilityPhase() or p.handle:IsChanneling()
        if received and not casting then
            -- 回执到达立即释放，不把启动余量变成连招之间的固定停顿。
            S.Log(bot,'confirmed',p.kind);s.pending=nil;p=nil
        elseif now>=p.untilAt and not casting then
            S.Log(bot,'unconfirmed',p.kind);s.pending=nil;p=nil
        end
    end
    -- 普通R是0.9秒modifier执行，并非引导；冷却开始后保留完整执行窗，覆盖转身/起施延迟。
    if p and p.kind=='r' and not p.handle:IsNull() and not p.rStarted and p.handle:GetCooldownTimeRemaining()>0 then
        p.rStarted=true;p.untilAt=math.max(p.untilAt,now+1.05)
    end
    if p and p.kind=='r' and p.rStarted and p.target and not p.target:IsNull() and not p.target:IsAlive() then
        s.pending=nil;p=nil -- 本体在目标死亡时立即结束R，不继续占用模式。
    end
    if p and (p.handle:IsNull() or now>p.at and now>=p.untilAt
        and not p.handle:IsInAbilityPhase() and not p.handle:IsChanneling()) then
        s.pending=nil
    end
    if s.aim and now>=s.aim.untilAt then s.aim=nil end
    ObserveStatus(bot,s,now)
end
function S.Cast(bot,a,kind,target,point)
    local s,now=S.State(bot),S.Now()
    if not S.CanCast(bot,a) or s.pending or s.issuedAt==now
        or Actions.Protected(bot,'kokoro') or bot:NumQueuedActions()>0 then return false end
    if target and not S.Visible(target) then return false end
    local cp=math.max(0,a:GetCastPoint())
    local confirm=kind=='e' or kind=='e_follow' or kind=='slash' or kind=='f_combat' or kind=='f_survival'
    -- E/F/升级R等待引擎起施确认，覆盖转身和派单延迟；普通R仍保留完整执行期。
    local hold=kind=='r' and 1.1 or 0
    s.aim=nil;s.pending={handle=a,kind=kind,target=target,at=now,untilAt=now+cp+hold+(confirm and 0.45 or 0),awaitReceipt=confirm}
    if kind=='r' or kind=='slash' or kind=='e_follow' then s.eTarget=nil end
    s.issuedAt=now;s.context=nil
    Actions.Protect(bot,a,cp);bot.THD_CounterplayTailBlockAt=now
    if point then bot:Action_UseAbilityOnLocation(a,point)
    elseif target then bot:Action_UseAbilityOnEntity(a,target)
    else bot:Action_UseAbility(a) end
    Actions.NoteIssued(bot,'ability',target,point)
    S.Log(bot,'order',kind)
    return true
end
return S
