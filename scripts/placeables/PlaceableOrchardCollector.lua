PlaceableOrchardCollector = {}

PlaceableOrchardCollector.SPEC_NAME = g_currentModName .. ".orchardCollector"
PlaceableOrchardCollector.SPEC_TABLE_NAME = "spec_" .. PlaceableOrchardCollector.SPEC_NAME
PlaceableOrchardCollector.ROOF_CONFIG = "orchardCollectorRoof"
PlaceableOrchardCollector.MAX_NODE_DEPTH = 16

function PlaceableOrchardCollector.prerequisitesPresent(specializations)
    return true
end

function PlaceableOrchardCollector.initSpecialization()
    local name = PlaceableOrchardCollector.ROOF_CONFIG
    if g_placeableConfigurationManager:getConfigurationDescByName(name) == nil then
        g_placeableConfigurationManager:addConfigurationType(name, g_i18n:getText("fruitOrchard_configuration_roof"), "orchardCollector", PlaceableConfigurationItem)
    end
end

function PlaceableOrchardCollector.registerFunctions(placeableType)
    SpecializationUtil.registerFunction(placeableType, "getCollectorPosition", PlaceableOrchardCollector.getCollectorPosition)
    SpecializationUtil.registerFunction(placeableType, "getCollectorBins", PlaceableOrchardCollector.getCollectorBins)
    SpecializationUtil.registerFunction(placeableType, "fillCollectorBins", PlaceableOrchardCollector.fillCollectorBins)
    SpecializationUtil.registerFunction(placeableType, "getCollectorOrder", PlaceableOrchardCollector.getCollectorOrder)
    SpecializationUtil.registerFunction(placeableType, "setCollectorOrder", PlaceableOrchardCollector.setCollectorOrder)
    SpecializationUtil.registerFunction(placeableType, "getCollectorNumber", PlaceableOrchardCollector.getCollectorNumber)
    SpecializationUtil.registerFunction(placeableType, "setCollectorNumber", PlaceableOrchardCollector.setCollectorNumber)
end

function PlaceableOrchardCollector.registerOverwrittenFunctions(placeableType)
    SpecializationUtil.registerOverwrittenFunction(placeableType, "setPreviewPosition", PlaceableOrchardCollector.setPreviewPosition)
    SpecializationUtil.registerOverwrittenFunction(placeableType, "getName", PlaceableOrchardCollector.getName)
end

function PlaceableOrchardCollector.registerEventListeners(placeableType)
    SpecializationUtil.registerEventListener(placeableType, "onLoad", PlaceableOrchardCollector)
    SpecializationUtil.registerEventListener(placeableType, "onDelete", PlaceableOrchardCollector)
    SpecializationUtil.registerEventListener(placeableType, "onFinalizePlacement", PlaceableOrchardCollector)
    SpecializationUtil.registerEventListener(placeableType, "onPostFinalizePlacement", PlaceableOrchardCollector)
    SpecializationUtil.registerEventListener(placeableType, "onReadStream", PlaceableOrchardCollector)
    SpecializationUtil.registerEventListener(placeableType, "onWriteStream", PlaceableOrchardCollector)
end

function PlaceableOrchardCollector.registerXMLPaths(schema, basePath)
    schema:setXMLSpecializationType("OrchardCollector")
    schema:register(XMLValueType.NODE_INDEX, basePath .. ".orchardCollector#collectNode", "Center of the bin places")
    schema:register(XMLValueType.FLOAT, basePath .. ".orchardCollector#collectRadius", "Bins within this radius around the center are filled", 5)
    schema:register(XMLValueType.NODE_INDEX, basePath .. ".orchardCollector#roofNode", "Roof with its own areas, removed when the roof configuration is not chosen")
    schema:register(XMLValueType.NODE_INDEX, basePath .. ".orchardCollector#deckNode", "Deck that stays free of snow below the roof")
    local name = PlaceableOrchardCollector.ROOF_CONFIG
    schema:register(XMLValueType.BOOL, string.format("%s.orchardCollector.%sConfigurations.%sConfiguration(?)#roof", basePath, name, name), "Configuration has a roof", false)
    schema:setXMLSpecializationType()
end

function PlaceableOrchardCollector.registerSavegameXMLPaths(schema, basePath)
    schema:register(XMLValueType.INT, basePath .. "#order", "Placement order, the oldest collection point in reach serves an orchard")
    schema:register(XMLValueType.INT, basePath .. "#number", "Number in the default name, shown in the language of each player")
end

function PlaceableOrchardCollector:onLoad(savegame)
    local spec = self[PlaceableOrchardCollector.SPEC_TABLE_NAME]
    local key = "placeable.orchardCollector"

    spec.collectNode = self.xmlFile:getValue(key .. "#collectNode", self.rootNode, self.components, self.i3dMappings)
    spec.collectRadius = self.xmlFile:getValue(key .. "#collectRadius", 5)
    spec.teleportNode = OrchardHotspot.loadTeleportNode(self)
    spec.isNew = savegame == nil
    spec.order = nil
    spec.number = nil
    spec.rangeRing = nil
    if OrchardRangeMarkers.getIsPreview(self) then
        spec.rangeRing = OrchardRangeMarkers.createRing(OrchardCollectors.REACH)
    end

    local hasRoof = PlaceableOrchardCollector.getHasRoof(self)
    local roofNode = self.xmlFile:getValue(key .. "#roofNode", nil, self.components, self.i3dMappings)
    if roofNode ~= nil and not hasRoof then
        PlaceableOrchardCollector.removeRoofAreas(self, roofNode)
        delete(roofNode)
    end

    local deckNode = self.xmlFile:getValue(key .. "#deckNode", nil, self.components, self.i3dMappings)
    if deckNode ~= nil and hasRoof and self.isClient then
        setShaderParameterRecursive(deckNode, "snowScale", 0, nil, nil, nil, false)
    end
end

function PlaceableOrchardCollector.getHasRoof(placeable)
    local name = PlaceableOrchardCollector.ROOF_CONFIG
    local configId = placeable.configurations ~= nil and placeable.configurations[name] or nil
    if configId == nil then
        return false
    end

    local _, configurationKey = g_placeableConfigurationManager:getConfigurationKeys(name)
    if configurationKey == nil then
        return false
    end

    return placeable.xmlFile:getValue(string.format("%s(%d)#roof", configurationKey, configId - 1), false)
end

function PlaceableOrchardCollector.getIsBelow(node, parent)
    for _ = 1, PlaceableOrchardCollector.MAX_NODE_DEPTH do
        if node == nil or node == 0 then
            return false
        end
        if node == parent then
            return true
        end
        node = getParent(node)
    end

    return false
end

function PlaceableOrchardCollector.filterAreas(areas, roofNode)
    if areas == nil then
        return
    end

    for index = #areas, 1, -1 do
        local area = areas[index]
        if PlaceableOrchardCollector.getIsBelow(area.start or area.startNode, roofNode) then
            table.remove(areas, index)
        end
    end
end

function PlaceableOrchardCollector.removeRoofAreas(placeable, roofNode)
    local filter = PlaceableOrchardCollector.filterAreas
    if placeable.spec_placement ~= nil then
        filter(placeable.spec_placement.testAreas, roofNode)
    end
    if placeable.spec_clearAreas ~= nil then
        filter(placeable.spec_clearAreas.areas, roofNode)
    end
    if placeable.spec_leveling ~= nil then
        filter(placeable.spec_leveling.levelAreas, roofNode)
    end
    if placeable.spec_indoorAreas ~= nil then
        filter(placeable.spec_indoorAreas.areas, roofNode)
    end
    if placeable.spec_ai ~= nil then
        filter(placeable.spec_ai.areas, roofNode)
    end
    if placeable.spec_tipOcclusionAreas ~= nil then
        filter(placeable.spec_tipOcclusionAreas.areas, roofNode)
    end
end

function PlaceableOrchardCollector:loadFromXMLFile(xmlFile, key)
    local spec = self[PlaceableOrchardCollector.SPEC_TABLE_NAME]
    local order = xmlFile:getValue(key .. "#order")
    if order ~= nil and order > 0 then
        spec.order = order
    end

    local number = xmlFile:getValue(key .. "#number")
    if number ~= nil and number > 0 then
        spec.number = number
    end
end

function PlaceableOrchardCollector:saveToXMLFile(xmlFile, key, usedModNames)
    local spec = self[PlaceableOrchardCollector.SPEC_TABLE_NAME]
    if spec.order ~= nil then
        xmlFile:setValue(key .. "#order", spec.order)
    end
    if spec.number ~= nil then
        xmlFile:setValue(key .. "#number", spec.number)
    end
end

function PlaceableOrchardCollector:onWriteStream(streamId, connection)
    local spec = self[PlaceableOrchardCollector.SPEC_TABLE_NAME]
    streamWriteInt32(streamId, spec.order or 0)
    streamWriteInt32(streamId, spec.number or 0)
end

function PlaceableOrchardCollector:onReadStream(streamId, connection)
    local order = streamReadInt32(streamId)
    if order > 0 then
        self:setCollectorOrder(order)
    end

    local number = streamReadInt32(streamId)
    if number > 0 then
        self:setCollectorNumber(number)
    end
end

function PlaceableOrchardCollector:getCollectorOrder()
    return self[PlaceableOrchardCollector.SPEC_TABLE_NAME].order
end

function PlaceableOrchardCollector:setCollectorOrder(order)
    self[PlaceableOrchardCollector.SPEC_TABLE_NAME].order = order
    OrchardCollectors.onOrderChanged(order)
end

function PlaceableOrchardCollector:getCollectorNumber()
    return self[PlaceableOrchardCollector.SPEC_TABLE_NAME].number
end

function PlaceableOrchardCollector:setCollectorNumber(number)
    self[PlaceableOrchardCollector.SPEC_TABLE_NAME].number = number
end

function PlaceableOrchardCollector:getName(superFunc)
    local spec = self[PlaceableOrchardCollector.SPEC_TABLE_NAME]
    if self.nameCustom == nil and spec ~= nil and spec.number ~= nil then
        return OrchardCollectors.getDefaultName(spec.number)
    end

    return superFunc(self)
end

function PlaceableOrchardCollector:onDelete()
    local spec = self[PlaceableOrchardCollector.SPEC_TABLE_NAME]

    OrchardCollectors.unregister(self)
    OrchardRangeMarkers.removeRing(spec.rangeRing)
    spec.rangeRing = nil
    spec.collectNode = nil
    spec.isNew = false
    spec.order = nil
    spec.number = nil
end

function PlaceableOrchardCollector:onFinalizePlacement()
    local spec = self[PlaceableOrchardCollector.SPEC_TABLE_NAME]

    OrchardCollectors.register(self)
    if self.isServer and spec.isNew and g_currentMission.isMissionStarted then
        OrchardCollectors.queuePlacedNotice(self)
    end
    spec.isNew = false
end

function PlaceableOrchardCollector:onPostFinalizePlacement()
    OrchardHotspot.placeTeleportOnTerrain(self, self[PlaceableOrchardCollector.SPEC_TABLE_NAME].teleportNode)
end

function PlaceableOrchardCollector:setPreviewPosition(superFunc, x, y, z, rotX, rotY, rotZ)
    superFunc(self, x, y, z, rotX, rotY, rotZ)

    local spec = self[PlaceableOrchardCollector.SPEC_TABLE_NAME]
    if spec.rangeRing ~= nil then
        OrchardRangeMarkers.placeRing(spec.rangeRing, self:getCollectorPosition())
    end
end

function PlaceableOrchardCollector:getCollectorPosition()
    local spec = self[PlaceableOrchardCollector.SPEC_TABLE_NAME]
    local node = spec.collectNode or self.rootNode
    if node == nil or not entityExists(node) then
        return nil, nil
    end

    local x, _, z = getWorldTranslation(node)
    return x, z
end

function PlaceableOrchardCollector:getCollectorBins(bins)
    local spec = self[PlaceableOrchardCollector.SPEC_TABLE_NAME]
    local cx, cz = self:getCollectorPosition()
    local found = {}
    if cx == nil then
        return found
    end

    local farmId = self:getOwnerFarmId()
    local reach = spec.collectRadius * spec.collectRadius
    for _, bin in ipairs(bins) do
        local distance = (bin.x - cx) ^ 2 + (bin.z - cz) ^ 2
        if distance <= reach and bin.vehicle:getOwnerFarmId() == farmId then
            table.insert(found, { vehicle = bin.vehicle, distance = distance })
        end
    end
    table.sort(found, function(a, b) return a.distance < b.distance end)

    return found
end

function PlaceableOrchardCollector:fillCollectorBins(farmId, fillTypeIndex, liters, bins)
    if farmId ~= self:getOwnerFarmId() then
        return 0
    end

    local candidates = self:getCollectorBins(bins)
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
