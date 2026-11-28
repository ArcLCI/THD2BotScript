-- A：减甲后近距风暴；R只在敌方尚未到达时准备，隐匿等待有明确上限。
local H={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
function H.Emergency(c)
    if C.Pressured(c,c.bot) and C.HP(c.bot)<0.5 then return C.Cast(c,C.Ability(c,'ability_thdots_kogasa03'),'none') end
    return false
end
function H.Lifecycle(c)
    local ambush=c.s.ambush;if not ambush then return end
    local r=C.Ability(c,'ability_thdots_kogasa04')
    if r and (r:IsInAbilityPhase() or r:IsChanneling()) then return end
    if c.now>ambush.start+1.4 and not C.Has(c.bot,'modifier_ability_thdots_kogasa04') then
        c.s.ambush=nil;c.s.holdUntil=nil;return
    end
    if c.now>=ambush.untilAt or not C.Enemy(ambush.target) or C.Distance(c.bot,ambush.target)>1050
    or C.HP(c.bot)<0.35 and C.Pressured(c,c.bot) then
        C.Stop(c);c.s.ambush=nil
        -- 真实移动触发游戏侧OnUnitMoved解除隐匿，Stop本身不假定能移除modifier。
        local point=C.Escape(c,140)
        if point then c.bot:Action_MoveToLocation(point) end
    end
end
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_kogasa01')
    local w=C.Ability(c,'ability_thdots_kogasa02')
    local r=C.Ability(c,'ability_thdots_kogasa04')
    local t=c.target
    if C.Enemy(t) and (c.engage or c.retreat) then
        if C.Offensive(c,q,'none',500) then return true end
        if C.Ready(c,w) and E.GreenBroom(c,250) then return true end
        if c.engage and C.Offensive(c,w,'none',250) then return true end
    end
    -- 只埋伏已经可见且正在接近的敌人；不创建全图等敌任务。
    if not c.retreat and C.HP(c.bot)>0.6 and not c.bot:WasRecentlyDamagedByAnyHero(2)
    and C.Ready(c,r) and C.Count(c.enemies,c.bot:GetLocation(),450)==0
    and #c.bot:GetNearbyCreeps(450,true)==0 then
        for _,enemy in ipairs(c.enemies) do
            local distance=C.Distance(c.bot,enemy)
            if distance>650 and distance<1000 and C.Stable(enemy)
            and GetUnitToLocationDistance(c.bot,enemy:GetExtrapolatedLocation(1.5))<distance-150
            and C.Cast(c,r,'none') then
                local deadline=c.now+r:GetChannelTime()+4
                c.s.ambush={target=enemy,start=c.now,untilAt=deadline};c.s.holdUntil=deadline+0.1;return true
            end
        end
    end
    if c.farm and #c.enemies==0 and #c.bot:GetNearbyLaneCreeps(250,true)>=3 then return C.Cast(c,w,'none') end
    return false
end
return H
