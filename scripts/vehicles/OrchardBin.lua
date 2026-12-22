OrchardBin = {}

OrchardBin.SPEC_NAME = g_currentModName .. ".orchardBin"
OrchardBin.SPEC_TABLE_NAME = "spec_" .. OrchardBin.SPEC_NAME
OrchardBin.FILL_UNIT_INDEX = 1
OrchardBin.DEFAULT_FILLINGS = 20
OrchardBin.CRATE_BREAK_FORCE_FACTOR = 4

function OrchardBin.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(FillUnit, specializations) and SpecializationUtil.hasSpecialization(Pallet, specializations)
end

function OrchardBin.initSpecialization()
    local schema = Vehicle.xmlSchema
    schema:setXMLSpecializationType("OrchardBin")
    schema:register(XMLValueType.INT, "vehicle.orchardBin#fillings", "Number of fillings until the bin is worn out", OrchardBin.DEFAULT_FILLINGS)
    schema:register(XMLValueType.BOOL, "vehicle.orchardBin#isCrate", "Small crate for picking by hand, pickers do not fill it", false)
    schema:setXMLSpecializationType()

    local savegameKey = "vehicles.vehicle(?)." .. OrchardBin.SPEC_NAME
    Vehicle.xmlSchemaSavegame:register(XMLValueType.FLOAT, savegameKey .. "#deliveredLiters", "Liters taken out of the bin so far", 0)
end

function OrchardBin.registerFunctions(vehicleType)
    SpecializationUtil.registerFunction(vehicleType, "getIsOrchardCrate", OrchardBin.getIsOrchardCrate)
    SpecializationUtil.registerFunction(vehicleType, "getOrchardBinMaxLiters", OrchardBin.getOrchardBinMaxLiters)
    SpecializationUtil.registerFunction(vehicleType, "getOrchardBinFillingsLeft", OrchardBin.getOrchardBinFillingsLeft)
    SpecializationUtil.registerFunction(vehicleType, "getIsOrchardBinWornOut", OrchardBin.getIsOrchardBinWornOut)
    SpecializationUtil.registerFunction(vehicleType, "setOrchardBinFillingsLeft", OrchardBin.setOrchardBinFillingsLeft)
    SpecializationUtil.registerFunction(vehicleType, "getHandsJointBreakForceFactor", OrchardBin.getHandsJointBreakForceFactor)
end

function OrchardBin.registerOverwrittenFunctions(vehicleType)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "showInfo", OrchardBin.showInfo)
end

function OrchardBin.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", OrchardBin)
    SpecializationUtil.registerEventListener(vehicleType, "onPostLoad", OrchardBin)
    SpecializationUtil.registerEventListener(vehicleType, "onFillUnitFillLevelChanged", OrchardBin)
    SpecializationUtil.registerEventListener(vehicleType, "onReadStream", OrchardBin)
    SpecializationUtil.registerEventListener(vehicleType, "onWriteStream", OrchardBin)
    SpecializationUtil.registerEventListener(vehicleType, "onReadUpdateStream", OrchardBin)
    SpecializationUtil.registerEventListener(vehicleType, "onWriteUpdateStream", OrchardBin)
end

function OrchardBin:onLoad(savegame)
    local spec = self[OrchardBin.SPEC_TABLE_NAME]

    spec.fillings = math.max(self.xmlFile:getValue("vehicle.orchardBin#fillings", OrchardBin.DEFAULT_FILLINGS), 1)
    spec.isCrate = self.xmlFile:getValue("vehicle.orchardBin#isCrate", false)
    spec.deliveredLiters = 0
    spec.dirtyFlag = self:getNextDirtyFlag()
end

function OrchardBin:onPostLoad(savegame)
    if savegame == nil or not self.isServer then
        return
    end

    local spec = self[OrchardBin.SPEC_TABLE_NAME]
    local liters = savegame.xmlFile:getValue(savegame.key .. "." .. OrchardBin.SPEC_NAME .. "#deliveredLiters", 0)
    spec.deliveredLiters = math.max(0, math.min(liters, self:getOrchardBinMaxLiters()))

    if self:getIsOrchardBinWornOut() then
        OrchardBins.queueRemoval(self)
    end
end

function OrchardBin:saveToXMLFile(xmlFile, key, usedModNames)
    local spec = self[OrchardBin.SPEC_TABLE_NAME]
    xmlFile:setValue(key .. "#deliveredLiters", spec.deliveredLiters)
end

function OrchardBin:onWriteStream(streamId, connection)
    streamWriteFloat32(streamId, self[OrchardBin.SPEC_TABLE_NAME].deliveredLiters)
end

function OrchardBin:onReadStream(streamId, connection)
    self[OrchardBin.SPEC_TABLE_NAME].deliveredLiters = streamReadFloat32(streamId)
end

function OrchardBin:onWriteUpdateStream(streamId, connection, dirtyMask)
    if not connection:getIsServer() then
        local spec = self[OrchardBin.SPEC_TABLE_NAME]
        if streamWriteBool(streamId, bitAND(dirtyMask, spec.dirtyFlag) ~= 0) then
            streamWriteFloat32(streamId, spec.deliveredLiters)
        end
    end
end

function OrchardBin:onReadUpdateStream(streamId, timestamp, connection)
    if connection:getIsServer() and streamReadBool(streamId) then
        self[OrchardBin.SPEC_TABLE_NAME].deliveredLiters = streamReadFloat32(streamId)
    end
end

function OrchardBin:onFillUnitFillLevelChanged(fillUnitIndex, fillLevelDelta, fillTypeIndex, toolType, fillPositionData, appliedDelta)
    if not self.isServer or fillUnitIndex ~= OrchardBin.FILL_UNIT_INDEX or appliedDelta == nil or appliedDelta >= 0 then
        return
    end

    local spec = self[OrchardBin.SPEC_TABLE_NAME]
    spec.deliveredLiters = math.min(spec.deliveredLiters - appliedDelta, self:getOrchardBinMaxLiters())
    self:raiseDirtyFlags(spec.dirtyFlag)

    if self:getIsOrchardBinWornOut() then
        OrchardBins.queueRemoval(self)
    end
end

function OrchardBin:getIsOrchardCrate()
    return self[OrchardBin.SPEC_TABLE_NAME].isCrate
end

function OrchardBin:getOrchardBinMaxLiters()
    return self[OrchardBin.SPEC_TABLE_NAME].fillings * self:getFillUnitCapacity(OrchardBin.FILL_UNIT_INDEX)
end

function OrchardBin:getOrchardBinFillingsLeft()
    local spec = self[OrchardBin.SPEC_TABLE_NAME]
    local capacity = self:getFillUnitCapacity(OrchardBin.FILL_UNIT_INDEX)
    return math.max(spec.fillings - spec.deliveredLiters / capacity, 0)
end

function OrchardBin:getIsOrchardBinWornOut()
    return self[OrchardBin.SPEC_TABLE_NAME].deliveredLiters >= self:getOrchardBinMaxLiters() - OrchardBins.MIN_LITERS
end

function OrchardBin:setOrchardBinFillingsLeft(fillings)
    if not self.isServer then
        return
    end

    local spec = self[OrchardBin.SPEC_TABLE_NAME]
    local used = math.max(spec.fillings - fillings, 0)
    spec.deliveredLiters = used * self:getFillUnitCapacity(OrchardBin.FILL_UNIT_INDEX)
    self:raiseDirtyFlags(spec.dirtyFlag)
end

function OrchardBin:getHandsJointBreakForceFactor()
    return self:getIsOrchardCrate() and OrchardBin.CRATE_BREAK_FORCE_FACTOR or 1
end

function OrchardBin:showInfo(superFunc, box)
    superFunc(self, box)

    local fillingsLeft = self:getOrchardBinFillingsLeft()
    local text = string.format(g_i18n:getText("fruitOrchard_info_fillingsLeft"), g_i18n:formatNumber(fillingsLeft, 1))
    box:addLine(g_i18n:getText("fruitOrchard_info_durability"), text, fillingsLeft <= 1)
end
