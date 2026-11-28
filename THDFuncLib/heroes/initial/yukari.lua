-- A：可观察库存决定落物；放逐先救人/打断，不移除正在被集火的敌人。
local H={}
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local E=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
function H.Emergency(c)
    local w=C.Ability(c,'ability_thdots_yukari02')
    for _,ally in ipairs(c.allies) do
        if C.Valid(ally) and C.HP(ally)<0.28 and C.Pressured(c,ally)
        and not C.Has(ally,'modifier_thdots_yukari02_hidden') then
            if E.Mirror(c,ally) or E.Wish(c,ally) then return true end
            if C.Cast(c,w,'entity',ally) then return true end
        end
    end
    -- E是真实2.7秒前摇；只从尚有距离且无近身攻击者的位置撤离。
    local e=C.Ability(c,'ability_thdots_yukari03')
    if c.retreat and not c.bot:IsRooted() and C.HP(c.bot)>0.3 and C.Count(c.enemies,c.bot:GetLocation(),600)==0 and C.Ready(c,e) then
        local point=C.Escape(c,1100)
        if point then return C.Cast(c,e,'location',point,1200) end
    end
    return false
end
function H.Interrupt(c) return C.Interrupt(c,C.Ability(c,'ability_thdots_yukari02'),'entity') end
function H.Think(c)
    local q=C.Ability(c,'ability_thdots_yukari01')
    local w=C.Ability(c,'ability_thdots_yukari02')
    local ex=C.Ability(c,'ability_thdots_yukariEx')
    local stock=C.Stack(c.bot,'modifier_thdots_yukari02_counter')
    if (stock>0 or c.retreat) and E.HardControl(c,'item_pocket_watch') then return true end
    if stock>0 and C.Offensive(c,q,'location',nil,0.5) then return true end
    if c.retreat and C.Enemy(c.target) and not C.Followup(c,c.target)
    and C.Offensive(c,w,'entity') then return true end
    if stock>=3 and c.engage and C.Enemy(c.target) and C.Count(c.enemies,c.target:GetLocation(),400)>=2 then
        return C.Cast(c,ex,'location',C.Predict(c.target,0.5))
    end
    if stock>0 and C.Farm(c,q,'location',200) then return true end
    -- R移动友军且中断仍传送，团队运输按设计不在首版执行。
    return false
end
return H
