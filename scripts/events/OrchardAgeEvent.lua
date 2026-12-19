OrchardAgeEvent = {}

local OrchardAgeEvent_mt = Class(OrchardAgeEvent, Event)
InitEventClass(OrchardAgeEvent, "OrchardAgeEvent")

function OrchardAgeEvent.emptyNew()
    return Event.new(OrchardAgeEvent_mt)
end

function OrchardAgeEvent.newRequest(months)
    local self = OrchardAgeEvent.emptyNew()
    self.months = OrchardAging.sanitizeMonths(months) or 0
    return self
end

function OrchardAgeEvent.newApply(months)
    return OrchardAgeEvent.newRequest(months)
end

function OrchardAgeEvent:writeStream(streamId, connection)
    streamWriteUIntN(streamId, self.months, 7)
end

function OrchardAgeEvent:readStream(streamId, connection)
    self.months = streamReadUIntN(streamId, 7)
    self:run(connection)
end

function OrchardAgeEvent:run(connection)
    if connection:getIsServer() then
        OrchardAging.apply(self.months)
        return
    end

    local user = g_currentMission.userManager:getUserByConnection(connection)
    if user ~= nil and user:getIsMasterUser() then
        OrchardAging.applyOnServer(self.months)
    else
        Logging.warning("FruitOrchard: tree growth request from a player without admin rights was ignored")
    end
end
