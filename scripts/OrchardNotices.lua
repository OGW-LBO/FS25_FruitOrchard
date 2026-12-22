OrchardNotices = {}

OrchardNotices.TYPE_CARE = 0
OrchardNotices.TYPE_NO_BIN = 1
OrchardNotices.TYPE_COLLECTOR = 2
OrchardNotices.TYPE_BIN_WORN_OUT = 3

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

function OrchardNotices.onNoBin(placeable, fruit)
    if OrchardNotices.noBinShown[placeable] then
        return
    end

    local fruitIndex = 0
    for index, entry in ipairs(FruitOrchard.fruitList) do
        if entry == fruit then
            fruitIndex = index
        end
    end

    OrchardNotices.noBinShown[placeable] = true
    OrchardNotices.send(placeable, OrchardNotices.TYPE_NO_BIN, fruitIndex)
end

function OrchardNotices.getFruitTitle(fruitIndex)
    local fruit = FruitOrchard.fruitList[fruitIndex]
    local fillTypeIndex = fruit ~= nil and OrchardHarvest.getFillTypeIndex(fruit) or nil
    local fillType = fillTypeIndex ~= nil and g_fillTypeManager:getFillTypeByIndex(fillTypeIndex) or nil

    return fillType ~= nil and fillType.title or nil
end

function OrchardNotices.getNoBinText(placeable, title)
    local name = placeable:getName()
    if title == nil then
        return string.format(g_i18n:getText("fruitOrchard_notice_noBin"), name)
    end

    local collector = OrchardCollectors.getCollector(placeable)
    if collector == nil then
        return string.format(g_i18n:getText("fruitOrchard_notice_noBinTree"), name, title)
    end

    return string.format(g_i18n:getText("fruitOrchard_notice_noBinAt"), name, title, collector:getName())
end

function OrchardNotices.send(placeable, noticeType, value)
    local farmId = placeable:getOwnerFarmId()
    value = math.max(0, math.min(math.floor(value), 255))

    g_currentMission:broadcastEventToFarm(OrchardNoticeEvent.new(placeable, noticeType, value), farmId, false)
    OrchardNotices.show(placeable, noticeType, value)
end

function OrchardNotices.sendBinWornOut(farmId, isCrate)
    local value = isCrate and 1 or 0
    g_currentMission:broadcastEventToFarm(OrchardNoticeEvent.new(nil, OrchardNotices.TYPE_BIN_WORN_OUT, value), farmId, false)
    if g_currentMission:getFarmId() == farmId then
        OrchardNotices.showBinWornOut(isCrate)
    end
end

function OrchardNotices.showBinWornOut(isCrate)
    if g_dedicatedServer ~= nil or g_currentMission == nil then
        return
    end

    local textKey = isCrate and "fruitOrchard_notice_crateWornOut" or "fruitOrchard_notice_binWornOut"
    g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, g_i18n:getText(textKey))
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
        local text = OrchardNotices.getNoBinText(placeable, OrchardNotices.getFruitTitle(value))
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_CRITICAL, text)
    elseif noticeType == OrchardNotices.TYPE_COLLECTOR then
        OrchardCollectors.showPlacedNotice(placeable)
    end
end

function OrchardNotices.onOrchardRemoved(placeable)
    OrchardNotices.noBinShown[placeable] = nil
end

function OrchardNotices.reset()
    OrchardNotices.noBinShown = {}
end
