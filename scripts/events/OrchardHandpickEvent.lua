OrchardHandpickEvent = {}

local OrchardHandpickEvent_mt = Class(OrchardHandpickEvent, Event)
InitEventClass(OrchardHandpickEvent, "OrchardHandpickEvent")

function OrchardHandpickEvent.emptyNew()
    return Event.new(OrchardHandpickEvent_mt)
end

function OrchardHandpickEvent.newPick(placeable, treeIndex)
    local self = OrchardHandpickEvent.emptyNew()
    self.isPick = true
    self.placeable = placeable
    self.treeIndex = treeIndex
    return self
end

function OrchardHandpickEvent.newDecant(crate, bin)
    local self = OrchardHandpickEvent.emptyNew()
    self.isPick = false
    self.crate = crate
    self.bin = bin
    return self
end

function OrchardHandpickEvent:writeStream(streamId, connection)
    if streamWriteBool(streamId, self.isPick) then
        NetworkUtil.writeNodeObject(streamId, self.placeable)
        streamWriteUInt8(streamId, self.treeIndex)
    else
        NetworkUtil.writeNodeObject(streamId, self.crate)
        NetworkUtil.writeNodeObject(streamId, self.bin)
    end
end

function OrchardHandpickEvent:readStream(streamId, connection)
    self.isPick = streamReadBool(streamId)
    if self.isPick then
        self.placeable = NetworkUtil.readNodeObject(streamId)
        self.treeIndex = streamReadUInt8(streamId)
    else
        self.crate = NetworkUtil.readNodeObject(streamId)
        self.bin = NetworkUtil.readNodeObject(streamId)
    end
    self:run(connection)
end

function OrchardHandpickEvent.getIsOwner(object, connection)
    local userId = g_currentMission.userManager:getUserIdByConnection(connection)
    local farm = userId ~= nil and g_farmManager:getFarmByUserId(userId) or nil
    return farm ~= nil and farm.farmId == object:getOwnerFarmId()
end

function OrchardHandpickEvent:run(connection)
    if connection:getIsServer() then
        return
    end

    if self.isPick then
        local placeable = self.placeable
        if placeable ~= nil and not placeable.isDeleted and placeable.getOrchardTrees ~= nil
            and OrchardHandpickEvent.getIsOwner(placeable, connection) then
            OrchardHandpicking.pickOnServer(placeable, self.treeIndex)
        end
        return
    end

    local crate, bin = self.crate, self.bin
    if OrchardBins.getIsCrate(crate) and not crate.isDeleted and OrchardBins.getIsOrchardBin(bin) and not bin.isDeleted
        and not bin:getIsOrchardCrate() and OrchardHandpickEvent.getIsOwner(crate, connection) then
        OrchardHandpicking.decantOnServer(crate, bin)
    end
end

function OrchardHandpickEvent.sendPick(placeable, treeIndex)
    if g_client ~= nil then
        g_client:getServerConnection():sendEvent(OrchardHandpickEvent.newPick(placeable, treeIndex))
    end
end

function OrchardHandpickEvent.sendDecant(crate, bin)
    if g_client ~= nil then
        g_client:getServerConnection():sendEvent(OrchardHandpickEvent.newDecant(crate, bin))
    end
end
