-- CEM1统一门面：双方用同一潜在输出口径，缺原生服务时整轮退回同一基础分。
local Legacy=require(GetScriptDirectory()..'/THDFuncLib/combat_power')
local Models=require(GetScriptDirectory()..'/THDFuncLib/combat_estimation_models')
local C={Version=Models.version,ModelSHA=Models.sha}

local function Finite(value)
    return type(value)=='number' and value==value and math.abs(value)<math.huge
end
local function Valid(unit)
    return unit~=nil and (unit.IsNull==nil or not unit:IsNull()) and unit:IsAlive()
end
local function Readable(unit)
    return Valid(unit) and (unit:GetTeam()==GetTeam() or unit:CanBeSeen())
end
local function Failed(reason)
    return {status='unavailable',reason=reason,coverage='unavailable',version=C.Version}
end

function C.EstimateDamage(unit,target,options)
    options=options or {}
    local window=options.window or 3
    local types=options.damageTypes or DAMAGE_TYPE_ALL or 7
    local basis=options.basis or 'potential'
    if basis~='potential' and basis~='available' then return Failed('invalid_basis') end
    if not Readable(unit) or not Readable(target) then return Failed('not_observable') end
    if basis=='available' and unit:GetTeam()~=GetTeam() then return Failed('enemy_availability_forbidden') end
    if not Finite(window) or window<=0 or window>10 then return Failed('invalid_window') end
    local query,info=_G.__THDCombatEstimateR1,_G.__THDCombatEstimateInfoR1
    if type(query)~='function' or type(info)~='function' then return Failed('bridge_missing') end
    local ok,damage=pcall(query,unit,target,window,types,basis=='available')
    if not ok or not Finite(damage) or damage<0 then return Failed('native_query_unavailable') end
    local described,report=pcall(info)
    if not described or type(report)~='string' then return Failed('native_report_missing') end
    local fields={}
    for field in string.gmatch(report..'|','(.-)|') do fields[#fields+1]=field end
    if #fields~=13 or fields[1]~=C.Version or fields[2]~=C.ModelSHA or fields[3]~=basis then
        return Failed('model_contract_mismatch')
    end
    for index=4,13 do fields[index]=tonumber(fields[index]);if not Finite(fields[index]) then return Failed('native_report_invalid') end end
    if math.abs(fields[4]-window)>0.0001 or fields[7]~=damage then return Failed('native_report_mismatch') end
    -- nativeDamage已经包含适配后的主动技能；这里不再把THD主动伤害加第二次。
    return {status='ok',damage=damage,nativeDamage=fields[5],attackAddon=fields[6],window=fields[4],basis=basis,
        singleRequests=fields[8],addonModels=fields[9],unknownRequests=fields[10],partialRequests=fields[11],
        computationMicros=fields[12],cacheHit=fields[13]==1,
        coverage=(fields[10]>0 or fields[11]>0) and 'partial' or 'registered_effects',version=C.Version,sha=C.ModelSHA}
end

local function HealthWeight(unit)
    return 0.25+0.75*math.max(0,math.min(1,unit:GetHealth()/math.max(1,unit:GetMaxHealth())))
end
local function DistanceWeight(unit,point)
    local distance=GetUnitToLocationDistance(unit,point)
    if distance<=750 then return 1 end
    return math.max(0,(1500-distance)/750)
end

function C.CompareAt(bot,point,target,allies,enemies,towers)
    local ours,theirs,buildings={}, {}, {}
    local seen={[bot]=true}
    ours[1]={unit=bot,weight=HealthWeight(bot)}
    for _,unit in pairs(allies or {}) do
        if not seen[unit] and Readable(unit) and unit:GetTeam()==bot:GetTeam() and not unit:IsIllusion() then
            seen[unit]=true
            local weight=DistanceWeight(unit,point)*HealthWeight(unit)
            if weight>0 then ours[#ours+1]={unit=unit,weight=weight} end
        end
    end
    for _,unit in pairs(enemies or {}) do
        if Readable(unit) and unit:GetTeam()~=bot:GetTeam() then
            local weight=DistanceWeight(unit,point)*HealthWeight(unit)
            if weight>0 then theirs[#theirs+1]={unit=unit,weight=weight} end
        end
    end
    for _,tower in pairs(towers or {}) do
        if Readable(tower) and tower:GetTeam()~=bot:GetTeam() and tower:IsTower()
            and GetUnitToLocationDistance(tower,point)<=tower:GetAttackRange() then buildings[#buildings+1]={unit=tower,weight=1} end
    end
    local native=true
    local coverage='registered_effects'
    local fallbackReason
    local function Estimate(list,victim,types)
        for _,entry in ipairs(list) do
            if native then
                local estimate=C.EstimateDamage(entry.unit,victim,{basis='potential',window=3,damageTypes=types})
                if estimate.status~='ok' then native=false;fallbackReason=estimate.reason
                else entry.damage=estimate.damage;if estimate.coverage~='registered_effects' then coverage='partial' end end
            end
        end
    end
    Estimate(ours,target,DAMAGE_TYPE_ALL or 7)
    Estimate(theirs,bot,DAMAGE_TYPE_ALL or 7)
    Estimate(buildings,bot,DAMAGE_TYPE_PHYSICAL or 1)
    if not native then
        -- 不能把我方增强估伤与敌方旧分混加；服务不可用时整轮统一回退，不把失败当0伤害。
        coverage='legacy'
        for _,list in ipairs({ours,theirs}) do
            for _,entry in ipairs(list) do
                -- Legacy已含同一血量系数；先除去它，汇总时只应用一次，避免低血量被平方扣分。
                entry.damage=Legacy.Estimate(entry.unit)/HealthWeight(entry.unit)
            end
        end
        for _,entry in ipairs(buildings) do
            local period=entry.unit:GetSecondsPerAttack()
            entry.damage=period>0 and entry.unit:GetAttackDamage()/period or 0
        end
    end
    local function Sum(list)
        local value=0
        for _,entry in ipairs(list) do value=value+entry.damage*entry.weight end
        return value
    end
    local ourPower,enemyPower,towerPower=Sum(ours),Sum(theirs),Sum(buildings)
    return {ourPower=ourPower,enemyPower=enemyPower,towerPower=towerPower,
        ratio=ourPower/math.max(1,enemyPower+towerPower),basis=native and 'native_potential' or 'legacy_uniform',
        coverage=coverage,fallbackReason=fallbackReason,window=3,allies=#ours-1,enemies=#theirs,towers=#buildings}
end

return C
