OrchardSettingsEvent = {}

local OrchardSettingsEvent_mt = Class(OrchardSettingsEvent, Event)
InitEventClass(OrchardSettingsEvent, "OrchardSettingsEvent")

OrchardSettingsEvent.TYPE_REQUEST = 0
OrchardSettingsEvent.TYPE_CHANGE = 1
OrchardSettingsEvent.TYPE_SNAPSHOT = 2

function OrchardSettingsEvent.emptyNew()
    return Event.new(OrchardSettingsEvent_mt)
end

function OrchardSettingsEvent.newRequest()
    local self = OrchardSettingsEvent.emptyNew()
    self.type = OrchardSettingsEvent.TYPE_REQUEST
    self.level = 0
    return self
end

function OrchardSettingsEvent.newChange(level)
    local self = OrchardSettingsEvent.emptyNew()
    self.type = OrchardSettingsEvent.TYPE_CHANGE
    self.level = level
    return self
end

function OrchardSettingsEvent.newSnapshot()
    local self = OrchardSettingsEvent.emptyNew()
    self.type = OrchardSettingsEvent.TYPE_SNAPSHOT
    self.level = OrchardSettings.yieldLevel
    return self
end

function OrchardSettingsEvent:writeStream(streamId, connection)
    streamWriteUIntN(streamId, self.type, 2)
    streamWriteUIntN(streamId, self.level or 0, 3)
end

function OrchardSettingsEvent:readStream(streamId, connection)
    self.type = streamReadUIntN(streamId, 2)
    self.level = streamReadUIntN(streamId, 3)
    self:run(connection)
end

local function getIsAdmin(connection)
    local user = g_currentMission.userManager:getUserByConnection(connection)
    return user ~= nil and user:getIsMasterUser()
end

function OrchardSettingsEvent:run(connection)
    if connection:getIsServer() then
        if self.type == OrchardSettingsEvent.TYPE_SNAPSHOT then
            Logging.info("FruitOrchard: yield level %d received from the server", self.level)
            OrchardSettings.applyLevel(self.level)
        end
    elseif self.type == OrchardSettingsEvent.TYPE_REQUEST then
        connection:sendEvent(OrchardSettingsEvent.newSnapshot())
        connection:sendEvent(OrchardHelpersEvent.newSnapshot())
    elseif self.type == OrchardSettingsEvent.TYPE_CHANGE then
        local isAdmin = getIsAdmin(connection)
        local hasChanged = isAdmin and OrchardSettings.changeOnServer(self.level)
        if hasChanged then
            Logging.info("FruitOrchard: yield level changed to %d by an admin", OrchardSettings.yieldLevel)
        else
            Logging.info("FruitOrchard: yield change to level %d refused (%s)", self.level, isAdmin and "same level" or "no admin rights")
            connection:sendEvent(OrchardSettingsEvent.newSnapshot())
        end
    end
end
