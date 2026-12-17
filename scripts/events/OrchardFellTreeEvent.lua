OrchardFellTreeEvent = {}

local OrchardFellTreeEvent_mt = Class(OrchardFellTreeEvent, Event)
InitEventClass(OrchardFellTreeEvent, "OrchardFellTreeEvent")

function OrchardFellTreeEvent.emptyNew()
    return Event.new(OrchardFellTreeEvent_mt)
end

function OrchardFellTreeEvent.new(placeable, treeIndex)
    local self = OrchardFellTreeEvent.emptyNew()

    self.placeable = placeable
    self.treeIndex = treeIndex

    return self
end

function OrchardFellTreeEvent:readStream(streamId, connection)
    self.placeable = NetworkUtil.readNodeObject(streamId)
    self.treeIndex = streamReadUInt8(streamId)
    self:run(connection)
end

function OrchardFellTreeEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.placeable)
    streamWriteUInt8(streamId, self.treeIndex)
end

function OrchardFellTreeEvent:run(connection)
    local placeable = self.placeable
    if placeable == nil or placeable.isDeleted or placeable.fellOrchardTree == nil then
        return
    end

    if connection:getIsServer() then
        placeable:fellOrchardTree(self.treeIndex)
        return
    end

    if OrchardFellTreeEvent.getIsAllowed(placeable, connection) then
        placeable:fellOrchardTree(self.treeIndex)
    end
end

function OrchardFellTreeEvent.getIsAllowed(placeable, connection)
    local userId = g_currentMission.userManager:getUserIdByConnection(connection)
    if userId == nil then
        return false
    end

    local farm = g_farmManager:getFarmByUserId(userId)
    if farm == nil or farm.farmId ~= placeable:getOwnerFarmId() then
        return false
    end

    if Farm.PERMISSION ~= nil and Farm.PERMISSION.CUT_TREES ~= nil then
        return g_currentMission:getHasPlayerPermission(Farm.PERMISSION.CUT_TREES, connection, farm.farmId)
    end

    return true
end

function OrchardFellTreeEvent.sendRequest(placeable, treeIndex)
    if g_client ~= nil then
        g_client:getServerConnection():sendEvent(OrchardFellTreeEvent.new(placeable, treeIndex))
    end
end
