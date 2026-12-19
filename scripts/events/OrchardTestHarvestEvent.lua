OrchardTestHarvestEvent = {}

local OrchardTestHarvestEvent_mt = Class(OrchardTestHarvestEvent, Event)
InitEventClass(OrchardTestHarvestEvent, "OrchardTestHarvestEvent")

OrchardTestHarvestEvent.TYPE_REQUEST = 0
OrchardTestHarvestEvent.TYPE_CHANGE = 1
OrchardTestHarvestEvent.TYPE_SNAPSHOT = 2

function OrchardTestHarvestEvent.emptyNew()
    return Event.new(OrchardTestHarvestEvent_mt)
end

function OrchardTestHarvestEvent.newRequest()
    local self = OrchardTestHarvestEvent.emptyNew()
    self.type = OrchardTestHarvestEvent.TYPE_REQUEST
    self.period = 0
    return self
end

function OrchardTestHarvestEvent.newChange(period)
    local self = OrchardTestHarvestEvent.emptyNew()
    self.type = OrchardTestHarvestEvent.TYPE_CHANGE
    self.period = OrchardTestHarvest.sanitizePeriod(period) or 0
    return self
end

function OrchardTestHarvestEvent.newSnapshot()
    local self = OrchardTestHarvestEvent.emptyNew()
    self.type = OrchardTestHarvestEvent.TYPE_SNAPSHOT
    self.period = OrchardTestHarvest.getPeriod() or 0
    return self
end

function OrchardTestHarvestEvent:writeStream(streamId, connection)
    streamWriteUIntN(streamId, self.type, 2)
    streamWriteUIntN(streamId, self.period or 0, 4)
end

function OrchardTestHarvestEvent:readStream(streamId, connection)
    self.type = streamReadUIntN(streamId, 2)
    self.period = streamReadUIntN(streamId, 4)
    self:run(connection)
end

local function getIsAdmin(connection)
    local user = g_currentMission.userManager:getUserByConnection(connection)
    return user ~= nil and user:getIsMasterUser()
end

function OrchardTestHarvestEvent:run(connection)
    if connection:getIsServer() then
        if self.type == OrchardTestHarvestEvent.TYPE_SNAPSHOT then
            OrchardTestHarvest.applyPeriod(self.period)
        end
    elseif self.type == OrchardTestHarvestEvent.TYPE_REQUEST then
        connection:sendEvent(OrchardTestHarvestEvent.newSnapshot())
    elseif self.type == OrchardTestHarvestEvent.TYPE_CHANGE then
        if getIsAdmin(connection) then
            OrchardTestHarvest.changeOnServer(self.period)
        else
            Logging.warning("FruitOrchard: test harvest request from a player without admin rights was ignored")
            connection:sendEvent(OrchardTestHarvestEvent.newSnapshot())
        end
    end
end
