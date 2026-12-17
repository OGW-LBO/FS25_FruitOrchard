OrchardNotices = {}

OrchardNotices.TYPE_CARE = 0
OrchardNotices.TYPE_NO_BIN = 1

OrchardNotices.noBinShown = {}

function OrchardNotices.getLowestCare(placeable)
    local lowest = nil
    for _, tree in ipairs(placeable:getOrchardTrees()) do
        if not tree.isFelled and (lowest == nil or tree.care < lowest) then
            lowest = tree.care
        end
    end

    return lowest
end

function OrchardNotices.checkCare(placeable, period)
    if not OrchardCare.getIsGrowthPeriod(period) then
        return
    end

    local lowest = OrchardNotices.getLowestCare(placeable)
    if lowest ~= nil and lowest < OrchardCare.START_CARE then
        OrchardNotices.send(placeable, OrchardNotices.TYPE_CARE, lowest)
    end
end

function OrchardNotices.onPicked(placeable)
    OrchardNotices.noBinShown[placeable] = nil
end

function OrchardNotices.onNoBin(placeable)
    if OrchardNotices.noBinShown[placeable] then
        return
    end

    OrchardNotices.noBinShown[placeable] = true
    OrchardNotices.send(placeable, OrchardNotices.TYPE_NO_BIN, 0)
end

function OrchardNotices.send(placeable, noticeType, value)
    local farmId = placeable:getOwnerFarmId()
    value = math.max(0, math.min(math.floor(value), 255))

    g_currentMission:broadcastEventToFarm(OrchardNoticeEvent.new(placeable, noticeType, value), farmId, false)
    OrchardNotices.show(placeable, noticeType, value)
end

function OrchardNotices.show(placeable, noticeType, value)
    if g_dedicatedServer ~= nil or g_currentMission == nil or placeable == nil or placeable.isDeleted then
        return
    end

    if g_currentMission:getFarmId() ~= placeable:getOwnerFarmId() then
        return
    end

    if noticeType == OrchardNotices.TYPE_CARE then
        local text = string.format(g_i18n:getText("fruitOrchard_notice_care"), placeable:getName(), value)
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, text)
    elseif noticeType == OrchardNotices.TYPE_NO_BIN then
        local text = string.format(g_i18n:getText("fruitOrchard_notice_noBin"), placeable:getName())
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_CRITICAL, text)
    end
end

function OrchardNotices.onOrchardRemoved(placeable)
    OrchardNotices.noBinShown[placeable] = nil
end

function OrchardNotices.reset()
    OrchardNotices.noBinShown = {}
end
