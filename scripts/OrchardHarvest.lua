OrchardHarvest = {}

OrchardHarvest.SCAN_INTERVAL = 1000
OrchardHarvest.PICK_RATE = 25
OrchardHarvest.BIN_REACH = 5
OrchardHarvest.MIN_LITERS = 0.5
OrchardHarvest.REST_LITERS = 0.0001

OrchardHarvest.scanTimer = 0
OrchardHarvest.gameTime = 0
OrchardHarvest.sellCheckDone = false
OrchardHarvest.running = {}
OrchardHarvest.broken = {}

function OrchardHarvest.getRealPeriod()
    local environment = g_currentMission ~= nil and g_currentMission.environment or nil
    return environment ~= nil and environment.currentPeriod or nil
end

function OrchardHarvest.getIsWindowStart(fruit, period)
    local previous = (period + OrchardCalendar.NUM_PERIODS - 2) % OrchardCalendar.NUM_PERIODS + 1
    return fruit.ripePeriods[period] == true and fruit.ripePeriods[previous] ~= true
end

function OrchardHarvest.getStateForNewTree(fruit)
    local period = OrchardHarvest.getRealPeriod()
    if period ~= nil and fruit.ripePeriods[period] == true then
        return OrchardTreeState.FRUIT_PICKED
    end

    return OrchardTreeState.FRUIT_NONE
end

function OrchardHarvest.getFillTypeIndex(fruit)
    if fruit.fillTypeIndex == nil and g_fillTypeManager ~= nil then
        fruit.fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(fruit.name)
    end

    return fruit.fillTypeIndex
end

function OrchardHarvest.getTreeYield(placeable, tree)
    return tree.fruit.yieldLiters * placeable:getOrchardTreeYieldFactor(tree) * OrchardSettings.getYieldScale()
end

function OrchardHarvest.getHasRipeFruit(tree, period)
    return not tree.isFelled
        and tree.fruitState == OrchardTreeState.FRUIT_HANGING
        and period ~= nil
        and OrchardCalendar.getIsRipe(tree.fruit, period, tree.age)
end

function OrchardHarvest.startWindow(placeable, period, startedFruits)
    for index, tree in ipairs(placeable:getOrchardTrees()) do
        if not tree.isFelled and OrchardCalendar.getIsRipe(tree.fruit, period, tree.age) then
            local liters = OrchardHarvest.getTreeYield(placeable, tree)
            placeable:setOrchardTreeFruit(index, liters)
            startedFruits[tree.fruit.name] = true
        end
    end
end

function OrchardHarvest.endWindow(placeable)
    for index, tree in ipairs(placeable:getOrchardTrees()) do
        if tree.fruitState ~= OrchardTreeState.FRUIT_NONE then
            placeable:setOrchardTreeFruit(index, nil)
        end
    end
end

function OrchardHarvest.onPeriodChanged(placeable, period)
    for index, tree in ipairs(placeable:getOrchardTrees()) do
        if not tree.isFelled then
            if OrchardHarvest.getIsWindowStart(tree.fruit, period) then
                local liters = OrchardHarvest.getTreeYield(placeable, tree)
                placeable:setOrchardTreeFruit(index, liters)
            elseif tree.fruit.ripePeriods[period] ~= true and tree.fruitState ~= OrchardTreeState.FRUIT_NONE then
                placeable:setOrchardTreeFruit(index, nil)
            end
        end
    end
end

function OrchardHarvest.onLegacyLoaded(placeable)
    local period = OrchardHarvest.getRealPeriod()
    if period == nil then
        return
    end

    for index, tree in ipairs(placeable:getOrchardTrees()) do
        if not tree.isFelled and tree.fruit.ripePeriods[period] == true then
            placeable:setOrchardTreeFruit(index, OrchardHarvest.getTreeYield(placeable, tree))
        end
    end
end

function OrchardHarvest.getHasHangingFruit(placeable)
    for _, tree in ipairs(placeable:getOrchardTrees()) do
        if tree.fruitState == OrchardTreeState.FRUIT_HANGING then
            return true
        end
    end

    return false
end

function OrchardHarvest.onOrchardRemoved(placeable)
    OrchardHarvest.running[placeable] = nil
    OrchardHarvest.broken[placeable] = nil
end

function OrchardHarvest.collectBins()
    local bins = {}
    local vehicleSystem = g_currentMission.vehicleSystem
    if vehicleSystem == nil or vehicleSystem.vehicles == nil then
        return bins
    end

    for _, vehicle in pairs(vehicleSystem.vehicles) do
        if vehicle.spec_pallet ~= nil and vehicle.spec_fillUnit ~= nil and not vehicle.isDeleted and not OrchardBins.getIsCrate(vehicle)
            and vehicle.rootNode ~= nil and entityExists(vehicle.rootNode) then
            local x, _, z = getWorldTranslation(vehicle.rootNode)
            table.insert(bins, { vehicle = vehicle, x = x, z = z })
        end
    end

    return bins
end

function OrchardHarvest.getBinFillUnit(vehicle, fillTypeIndex)
    if OrchardBins.getIsWornOut(vehicle) then
        return nil
    end

    for fillUnitIndex, _ in ipairs(vehicle.spec_fillUnit.fillUnits) do
        local isSameFruit = vehicle:getFillUnitFillLevel(fillUnitIndex) <= 0 or vehicle:getFillUnitFillType(fillUnitIndex) == fillTypeIndex
        if isSameFruit and vehicle:getFillUnitAllowsFillType(fillUnitIndex, fillTypeIndex)
            and vehicle:getFillUnitFreeCapacity(fillUnitIndex) > 0 then
            return fillUnitIndex
        end
    end

    return nil
end

function OrchardHarvest.getBinHasFruit(vehicle, fillTypeIndex)
    for fillUnitIndex, _ in ipairs(vehicle.spec_fillUnit.fillUnits) do
        if vehicle:getFillUnitFillLevel(fillUnitIndex) > 0 and vehicle:getFillUnitFillType(fillUnitIndex) == fillTypeIndex then
            return true
        end
    end

    return false
end

function OrchardHarvest.sortBins(candidates, fillTypeIndex)
    for _, candidate in ipairs(candidates) do
        candidate.isStarted = OrchardHarvest.getBinHasFruit(candidate.vehicle, fillTypeIndex)
    end
    table.sort(candidates, function(a, b)
        if a.isStarted ~= b.isStarted then
            return a.isStarted
        end
        return a.distance < b.distance
    end)
end

function OrchardHarvest.fillBins(placeable, tree, bins, liters)
    local fillTypeIndex = OrchardHarvest.getFillTypeIndex(tree.fruit)
    if fillTypeIndex == nil then
        return 0
    end

    local farmId = placeable:getOwnerFarmId()
    local tx, _, tz = getWorldTranslation(tree.node)
    local reach = OrchardHarvest.BIN_REACH * OrchardHarvest.BIN_REACH

    local candidates = {}
    for _, bin in ipairs(bins) do
        local distance = (bin.x - tx) ^ 2 + (bin.z - tz) ^ 2
        if distance <= reach and bin.vehicle:getOwnerFarmId() == farmId then
            table.insert(candidates, { vehicle = bin.vehicle, distance = distance })
        end
    end
    OrchardHarvest.sortBins(candidates, fillTypeIndex)

    local filled = 0
    for _, candidate in ipairs(candidates) do
        local vehicle = candidate.vehicle
        local fillUnitIndex = OrchardHarvest.getBinFillUnit(vehicle, fillTypeIndex)
        if fillUnitIndex ~= nil then
            local delta = vehicle:addFillUnitFillLevel(farmId, fillUnitIndex, liters - filled, fillTypeIndex, ToolType.UNDEFINED, nil)
            filled = filled + math.max(delta or 0, 0)
            if liters - filled < OrchardHarvest.REST_LITERS then
                break
            end
        end
    end

    return filled
end

function OrchardHarvest.pickPlaceable(placeable, bins, gameHours)
    local bounds = placeable:getOrchardBounds()
    if bounds == nil then
        return
    end

    local reach = OrchardHarvest.BIN_REACH
    local hasBin = false
    for _, bin in ipairs(bins) do
        if bin.x > bounds.minX - reach and bin.x < bounds.maxX + reach and bin.z > bounds.minZ - reach and bin.z < bounds.maxZ + reach then
            hasBin = true
            break
        end
    end

    local collector = OrchardCollectors.getCollector(placeable)
    local farmId = placeable:getOwnerFarmId()
    local period = OrchardCalendar.getCurrentPeriod()
    local missingFruit = nil
    local pickedAny = false
    for index, tree in ipairs(placeable:getOrchardTrees()) do
        if tree.node ~= nil and OrchardHarvest.getHasRipeFruit(tree, period) then
            local amount = math.min(tree.remaining, OrchardHarvest.PICK_RATE * gameHours)
            if amount > 0 then
                local filled = hasBin and OrchardHarvest.fillBins(placeable, tree, bins, amount) or 0
                local fillTypeIndex = OrchardHarvest.getFillTypeIndex(tree.fruit)
                if collector ~= nil and fillTypeIndex ~= nil and amount - filled >= OrchardHarvest.REST_LITERS then
                    filled = filled + collector:fillCollectorBins(farmId, fillTypeIndex, amount - filled, bins)
                end
                if filled > 0 then
                    pickedAny = true
                    OrchardWages.addPicked(farmId, filled)
                    placeable:setOrchardTreeFruit(index, tree.remaining - filled)
                else
                    missingFruit = missingFruit or tree.fruit
                end
            end
        end
    end

    if pickedAny then
        OrchardNotices.onPicked(placeable)
    elseif missingFruit ~= nil then
        OrchardNotices.onNoBin(placeable, missingFruit)
    end
end

function OrchardHarvest.update(dt)
    if g_currentMission == nil or not g_currentMission:getIsServer() or next(FruitOrchard.orchards) == nil then
        return
    end

    if not OrchardHarvest.sellCheckDone and g_currentMission.isMissionStarted then
        OrchardHarvest.sellCheckDone = true
        OrchardHarvest.checkSellingStations()
    end

    OrchardHarvest.gameTime = OrchardHarvest.gameTime + dt * g_currentMission:getEffectiveTimeScale()
    OrchardHarvest.scanTimer = OrchardHarvest.scanTimer - dt
    if OrchardHarvest.scanTimer > 0 then
        return
    end
    OrchardHarvest.scanTimer = OrchardHarvest.SCAN_INTERVAL

    local gameHours = OrchardHarvest.gameTime / 3600000
    OrchardHarvest.gameTime = 0

    local bins = nil
    for placeable in pairs(FruitOrchard.orchards) do
        if OrchardHarvest.running[placeable] then
            OrchardHarvest.running[placeable] = nil
            OrchardHarvest.broken[placeable] = true
            Logging.warning("FruitOrchard: harvesting '%s' failed and is disabled for this orchard", tostring(placeable:getName()))
        end

        if not OrchardHarvest.broken[placeable] and OrchardHelpers.getIsEnabled(placeable:getOwnerFarmId())
            and OrchardHarvest.getHasHangingFruit(placeable) then
            bins = bins or OrchardHarvest.collectBins()
            OrchardHarvest.running[placeable] = true
            OrchardHarvest.pickPlaceable(placeable, bins, gameHours)
            OrchardHarvest.running[placeable] = nil
        end
    end
end

function OrchardHarvest.getIsSellable(fillTypeIndex)
    for _, placeable in ipairs(g_currentMission.placeableSystem.placeables) do
        local spec = placeable.spec_sellingStation
        local station = spec ~= nil and spec.sellingStation or nil
        if station ~= nil and station.acceptedFillTypes ~= nil and station.acceptedFillTypes[fillTypeIndex] then
            return true
        end
    end

    return false
end

function OrchardHarvest.checkSellingStations()
    local placeableSystem = g_currentMission.placeableSystem
    if placeableSystem == nil or placeableSystem.placeables == nil then
        return
    end

    local missing = {}
    for _, list in ipairs({FruitOrchard.fruitList, OrchardProducts.list}) do
        for _, entry in ipairs(list) do
            local fillTypeIndex = OrchardHarvest.getFillTypeIndex(entry)
            if fillTypeIndex == nil or not OrchardHarvest.getIsSellable(fillTypeIndex) then
                table.insert(missing, entry.name)
            end
        end
    end

    if #missing > 0 then
        Logging.warning("FruitOrchard: no selling point on this map accepts %s, the fruit selling point from the shop takes them", table.concat(missing, ", "))
    end
end

function OrchardHarvest.reset()
    OrchardHarvest.scanTimer = 0
    OrchardHarvest.gameTime = 0
    OrchardHarvest.sellCheckDone = false
    OrchardHarvest.running = {}
    OrchardHarvest.broken = {}
end
