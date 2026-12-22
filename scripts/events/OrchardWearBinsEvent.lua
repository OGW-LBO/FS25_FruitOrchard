OrchardWearBinsEvent = {}

local OrchardWearBinsEvent_mt = Class(OrchardWearBinsEvent, Event)
InitEventClass(OrchardWearBinsEvent, "OrchardWearBinsEvent")

function OrchardWearBinsEvent.emptyNew()
    return Event.new(OrchardWearBinsEvent_mt)
end

function OrchardWearBinsEvent.new()
    return OrchardWearBinsEvent.emptyNew()
end

function OrchardWearBinsEvent:writeStream(streamId, connection)
end

function OrchardWearBinsEvent:readStream(streamId, connection)
    self:run(connection)
end

function OrchardWearBinsEvent:run(connection)
    if connection:getIsServer() then
        return
    end

    local user = g_currentMission.userManager:getUserByConnection(connection)
    if user ~= nil and user:getIsMasterUser() then
        OrchardBins.wearOnServer()
    else
        Logging.warning("FruitOrchard: bin wear request from a player without admin rights was ignored")
    end
end
