local E={}
local Builds=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/builds')
local Lifecycle=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/lifecycle')
local C=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/common')
local Items=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/equipment')
local Actions=require(GetScriptDirectory()..'/THDFuncLib/action_intent')
local Inventory=require(GetScriptDirectory()..'/THDFuncLib/consumable_inventory')
local Profile=require(GetScriptDirectory()..'/THDFuncLib/bot_profile')
local modules={}
local function BuildFor(bot)
    local build=bot and Builds[bot:GetUnitName()]
    if build and build.damage_spell then
        local profile=Profile.GetProfile(bot)
        if not profile then return nil end
        if profile==Profile.DAMAGE_SPELL then return build.damage_spell end
    end
    if build and build.frontline and Profile.IsFrontline(bot) then return build.frontline end
    return build
end
local function Module(build)
    if not modules[build.folder] then modules[build.folder]=require(GetScriptDirectory()..'/THDFuncLib/heroes/initial/'..build.folder) end
    return modules[build.folder]
end
function E.Protected(bot) return Lifecycle.Protected(bot) end
function E.LifecycleThink(bot)
    local build=BuildFor(bot)
    if not build or not bot:IsAlive() then return end
    local hero=Module(build)
    if hero.Lifecycle then hero.Lifecycle(C.Context(bot,build)) end
end
function E.Think(bot)
    if bot==nil or bot:IsNull() or bot:IsIllusion() or not bot:IsAlive() then return end
    local build=BuildFor(bot);if not build then return end
    if Lifecycle.Protected(bot) then E.LifecycleThink(bot);return end
    if Inventory.IsCastConfirmationPending(bot) then ConsiderSharedResourceItems(bot);return end
    if Actions.Protected(bot,'initial') or not IsBotAwake(bot,true) then return end
    Inventory.ObserveInventory(bot)
    local c=C.Context(bot,build);local hero=Module(build)
    if hero.Maintain and hero.Maintain(c) then return end
    if hero.Emergency and hero.Emergency(c) then return end
    if Items.Mirror(c) or Items.Balloon(c) or C.Defense(c) or Items.Components(c) then return end
    if ConsiderNeutralEmergencyItems(bot,nil,type(ItemUsageThink)~='function') then return end
    if hero.Interrupt and hero.Interrupt(c) then return end
    if hero.Priority and hero.Priority(c) then return end
    if Items.Wish(c) then return end
    if C.MaintainItems(c) then return end
    if hero.allowRoot~=false and C.ControlItems(c) then return end
    if hero.Think(c) then return end
    if Items.RedBroom(c) or Items.Bow(c) or Items.Reposition(c) or C.OffensiveItems(c) then return end
    if ConsiderSharedResourceItems(bot) then return end
    if ConsiderNeutralItems() then return end
    ConsiderSharedCounterplayItems()
end
return E
