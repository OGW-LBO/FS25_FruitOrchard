OrchardBins = {}

OrchardBins.MIN_LITERS = 0.1
OrchardBins.TEST_FILLINGS_LEFT = 1

OrchardBins.wornOut = {}

function OrchardBins.getIsOrchardBin(object)
    return object ~= nil and object.getIsOrchardCrate ~= nil and object.getFillUnits ~= nil
end

function OrchardBins.getIsCrate(object)
    return OrchardBins.getIsOrchardBin(object) and object:getIsOrchardCrate()
end

function OrchardBins.getIsWornOut(object)
    return OrchardBins.getIsOrchardBin(object) and object:getIsOrchardBinWornOut()
end

function OrchardBins.getAll()
    local bins = {}
    local vehicleSystem = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    if vehicleSystem == nil or vehicleSystem.vehicles == nil then
        return bins
    end

    for _, vehicle in pairs(vehicleSystem.vehicles) do
        if OrchardBins.getIsOrchardBin(vehicle) and not vehicle.isDeleted and vehicle.rootNode ~= nil and entityExists(vehicle.rootNode) then
            table.insert(bins, vehicle)
        end
    end

    return bins
end

function OrchardBins.getContent(bin)
    return bin:getFillUnitFillLevel(OrchardBin.FILL_UNIT_INDEX), bin:getFillUnitFillType(OrchardBin.FILL_UNIT_INDEX)
end

function OrchardBins.getHasSpace(bin, fillTypeIndex)
    local liters, currentFillType = OrchardBins.getContent(bin)
    return not bin:getIsOrchardBinWornOut()
        and (liters <= 0 or currentFillType == fillTypeIndex)
        and bin:getFillUnitAllowsFillType(OrchardBin.FILL_UNIT_INDEX, fillTypeIndex)
        and bin:getFillUnitFreeCapacity(OrchardBin.FILL_UNIT_INDEX) >= OrchardBins.MIN_LITERS
end

function OrchardBins.getDistanceSq(bin, x, z)
    local bx, _, bz = getWorldTranslation(bin.rootNode)
    return (bx - x) ^ 2 + (bz - z) ^ 2
end

-- Started bins come first, then the nearest one.
function OrchardBins.findWithSpace(farmId, fillTypeIndex, x, z, reach, isCrate)
    local best, bestIsStarted, bestDistance = nil, false, reach * reach
    for _, bin in ipairs(OrchardBins.getAll()) do
        if bin:getIsOrchardCrate() == isCrate and bin:getOwnerFarmId() == farmId and OrchardBins.getHasSpace(bin, fillTypeIndex) then
            local distance = OrchardBins.getDistanceSq(bin, x, z)
            local isStarted = OrchardBins.getContent(bin) > 0
            if distance <= reach * reach and (best == nil or (isStarted and not bestIsStarted)
                or (isStarted == bestIsStarted and distance < bestDistance)) then
                best, bestIsStarted, bestDistance = bin, isStarted, distance
            end
        end
    end

    return best
end

function OrchardBins.addLiters(bin, farmId, fillTypeIndex, liters)
    return bin:addFillUnitFillLevel(farmId, OrchardBin.FILL_UNIT_INDEX, liters, fillTypeIndex, ToolType.UNDEFINED, nil) or 0
end

function OrchardBins.queueRemoval(bin)
    OrchardBins.wornOut[bin] = true
end

function OrchardBins.update()
    if next(OrchardBins.wornOut) == nil or not g_currentMission:getIsServer() or not g_currentMission.isMissionStarted then
        return
    end

    local queue = OrchardBins.wornOut
    OrchardBins.wornOut = {}
    for bin in pairs(queue) do
        if not bin.isDeleted and bin:getIsOrchardBinWornOut() and OrchardBins.getContent(bin) <= 0 then
            OrchardNotices.sendBinWornOut(bin:getOwnerFarmId(), bin:getIsOrchardCrate())
            bin:delete()
        end
    end
end

function OrchardBins.wearOnServer()
    local bins = OrchardBins.getAll()
    for _, bin in ipairs(bins) do
        bin:setOrchardBinFillingsLeft(OrchardBins.TEST_FILLINGS_LEFT)
    end

    Logging.info("FruitOrchard: %d fruit bins and crates set to one filling left", #bins)
    return #bins
end

function OrchardBins.requestWear()
    if g_currentMission ~= nil and g_currentMission:getIsServer() then
        return string.format("%d fruit bins and crates have one filling left", OrchardBins.wearOnServer())
    end

    if g_currentMission == nil or g_currentMission.isMasterUser ~= true then
        return "orchardWearBins needs admin rights on this server"
    end

    if g_client == nil then
        return "No server connection"
    end

    g_client:getServerConnection():sendEvent(OrchardWearBinsEvent.new())
    return "Request sent to the server, the server log confirms it"
end

function OrchardBins.reset()
    OrchardBins.wornOut = {}
end
