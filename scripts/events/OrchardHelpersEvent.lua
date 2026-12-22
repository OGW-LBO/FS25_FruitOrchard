OrchardHelpersEvent = {}

local OrchardHelpersEvent_mt = Class(OrchardHelpersEvent, Event)
InitEventClass(OrchardHelpersEvent, "OrchardHelpersEvent")

function OrchardHelpersEvent.emptyNew()
    return Event.new(OrchardHelpersEvent_mt)
end

function OrchardHelpersEvent.newChange(isEnabled)
    local self = OrchardHelpersEvent.emptyNew()
    self.isSnapshot = false
    self.isEnabled = isEnabled
    return self
end

function OrchardHelpersEvent.newSnapshot()
    local self = OrchardHelpersEvent.emptyNew()
    self.isSnapshot = true
    return self
end

function OrchardHelpersEvent:writeStream(streamId, connection)
    if streamWriteBool(streamId, self.isSnapshot) then
        for farmId = 1, OrchardHelpers.MAX_FARM_ID do
            streamWriteBool(streamId, OrchardHelpers.getIsEnabled(farmId))
        end
    else
        streamWriteBool(streamId, self.isEnabled)
    end
end

function OrchardHelpersEvent:readStream(streamId, connection)
    self.isSnapshot = streamReadBool(streamId)
    if self.isSnapshot then
        self.disabledFarms = {}
        for farmId = 1, OrchardHelpers.MAX_FARM_ID do
            if not streamReadBool(streamId) then
                self.disabledFarms[farmId] = true
            end
        end
    else
        self.isEnabled = streamReadBool(streamId)
    end
    self:run(connection)
end

function OrchardHelpersEvent:run(connection)
    if connection:getIsServer() then
        if self.isSnapshot then
            OrchardHelpers.applyDisabledFarms(self.disabledFarms)
        end
        return
    end

    if self.isSnapshot then
        return
    end

    local userId = g_currentMission.userManager:getUserIdByConnection(connection)
    local farm = userId ~= nil and g_farmManager:getFarmByUserId(userId) or nil
    if farm ~= nil then
        OrchardHelpers.changeOnServer(farm.farmId, self.isEnabled)
    end
    connection:sendEvent(OrchardHelpersEvent.newSnapshot())
end
