require(GetScriptDirectory()..'/thd2_item_purchase')
local Y = require(GetScriptDirectory()..'/THDFuncLib/heroes/yuyuko/yuyuko_state')
local Inventory = require(GetScriptDirectory()..'/THDFuncLib/heroes/yuyuko/yuyuko_inventory')

-- 每阶段保留累积前缀；购买成功但尚未到货/合成时只等确认，不重买。
local stages={
 {buy='item_9ball',result='item_9ball'},
 {buy='item_phoenix_wing',result='item_phoenix_wing'},
 {buy='item_ice_block',result='item_ice_block'},
 {buy='item_recipe_wanmeitiaoyuezhuangzhi',result='item_wanmeitiaoyuezhuangzhi'},
 {buy='item_tsundere',result='item_tsundere'},
 {buy='item_nuclear_stick',result='item_nuclear_stick'},
 {buy='item_sss',result='item_sss'},
 {buy='item_wanbaochui',result='item_wanbaochui'},
 {buy='item_recipe_wanbaochui2',result='item_wanbaochui2',permanent=true},
 {buy='item_xuenvdeweijin',result='item_xuenvdeweijin'},
 -- 先形成六件套，再补升级底材；不重新购买已有完美跳跃或七星剑。
 {buy='item_horse_king',result='item_horse_king',sixSlotGate=true},
 {buy='item_gap_creator',result='item_nb9ball'},
 -- KV允许七星剑+卷轴；不能按共享表默认的饕餮叉勺分支再买底材。
 {buy='item_recipe_trinity',result='item_trinity',sixSlotGate=true,components={'item_sss','item_recipe_trinity'}},
}
local prefixes,ends={},{}
local cumulative={}
for i,stage in ipairs(stages) do
 cumulative[#cumulative+1]=stage.buy;prefixes[i]={}
 for _,name in ipairs(cumulative) do prefixes[i][#prefixes[i]+1]=name end
 ends[i]=#GetFullPurchaseList(prefixes[i])
end
local seed
local function Slot(bot,name)
 for i=0,14 do local a=bot:GetItemInSlot(i);if a and a:GetName()==name then return i,a end end
 return -1
end
local function Permanent(bot)
 local i=bot:GetModifierByName('modifier_item_wanbaochui')
 return i~=nil and i>=0 and bot:GetModifierStackCount(i)==99
end
local function SixCoreItems(bot)
 for _,name in ipairs({'item_phoenix_wing','item_tsundere','item_nuclear_stick','item_sss','item_xuenvdeweijin'}) do
  local slot=Slot(bot,name);if slot<0 or slot>8 then return false end
 end
 local jump=Slot(bot,'item_nb9ball')
 if jump<0 or jump>8 then jump=Slot(bot,'item_wanmeitiaoyuezhuangzhi') end
 return jump>=0 and jump<=8 and Permanent(bot)
end
function ItemPurchaseThink()
 local bot=GetBot()
 if not Y.IsHero(bot) then return end
 Y.Update(bot)
 -- 已提交库存任务先推进确认/续租，不能被自己的短动作锁挡住。
 if Inventory.Active(bot) then Inventory.Think(bot);return end
 if Y.Protected(bot) then return end
 bot.THD_YuyukoPurchase=bot.THD_YuyukoPurchase or {stage=1}
 local state=bot.THD_YuyukoPurchase
 local i=state.stage
 if i>#stages then return end
 local slot=Slot(bot,stages[i].result)
 local confirmed=stages[i].permanent and Permanent(bot) or (not stages[i].permanent and slot>=0 and slot<=8)
 local cursor=GetNowEquipment(bot:GetPlayerID()*100+bot:GetTeam())
 if stages[i].sixSlotGate and cursor<=((ends[i-1] or 0)+1) and not SixCoreItems(bot) then return end
 if cursor>ends[i] then
  if confirmed then state.stage=i+1;return end
 else
  if seed==nil then seed=RandomInt(1,999999999) end
  -- 先允许缺少的材料继续购买；材料未齐的整理不会反复抢在购买之前。
  ConsiderItemPurchase(prefixes[i],seed)
 end
 Inventory.TryStart(bot,{stage=i,result=stages[i].result,components=stages[i].components,
  permanent=stages[i].permanent,confirm=function() return Permanent(bot) end,onPromote=Y.NoteSwap})
end
