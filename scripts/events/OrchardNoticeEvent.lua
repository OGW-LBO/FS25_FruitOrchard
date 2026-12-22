OrchardNoticeEvent = {}

local OrchardNoticeEvent_mt = Class(OrchardNoticeEvent, Event)
InitEventClass(OrchardNoticeEvent, "OrchardNoticeEvent")

function OrchardNoticeEvent.emptyNew()
    return Event.new(OrchardNoticeEvent_mt)
end

function OrchardNoticeEvent.new(placeable, noticeType, value)
    local self = OrchardNoticeEvent.emptyNew()

    self.placeable = placeable
    self.noticeType = noticeType
    self.value = value

    return self
end

function OrchardNoticeEvent:readStream(streamId, connection)
    self.placeable = streamReadBool(streamId) and NetworkUtil.readNodeObject(streamId) or nil
    self.noticeType = streamReadUIntN(streamId, 2)
    self.value = streamReadUInt8(streamId)
    self:run(connection)
end

function OrchardNoticeEvent:writeStream(streamId, connection)
    if streamWriteBool(streamId, self.placeable ~= nil) then
        NetworkUtil.writeNodeObject(streamId, self.placeable)
    end
    streamWriteUIntN(streamId, self.noticeType, 2)
    streamWriteUInt8(streamId, self.value)
end

function OrchardNoticeEvent:run(connection)
    if not connection:getIsServer() then
        return
    end

    if self.noticeType == OrchardNotices.TYPE_BIN_WORN_OUT then
        OrchardNotices.showBinWornOut(self.value == 1)
    else
        OrchardNotices.show(self.placeable, self.noticeType, self.value)
    end
end
