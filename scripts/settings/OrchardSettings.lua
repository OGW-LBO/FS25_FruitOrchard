OrchardSettings = {}

OrchardSettings.FILE_NAME = "fruitOrchard.xml"
OrchardSettings.ROOT = "fruitOrchard"
OrchardSettings.YIELD_SCALES = { 0.7, 1.0, 1.3 }
OrchardSettings.YIELD_TEXTS = { "fruitOrchard_setting_yieldLow", "fruitOrchard_setting_yieldNormal", "fruitOrchard_setting_yieldHigh" }
OrchardSettings.DEFAULT_YIELD_LEVEL = 2

OrchardSettings.yieldLevel = OrchardSettings.DEFAULT_YIELD_LEVEL

function OrchardSettings.sanitizeLevel(level)
    level = math.floor(tonumber(level) or OrchardSettings.DEFAULT_YIELD_LEVEL)
    if OrchardSettings.YIELD_SCALES[level] == nil then
        return OrchardSettings.DEFAULT_YIELD_LEVEL
    end

    return level
end

function OrchardSettings.getYieldScale()
    return OrchardSettings.YIELD_SCALES[OrchardSettings.yieldLevel] or 1
end

function OrchardSettings.getIsServer()
    return g_currentMission ~= nil and g_currentMission:getIsServer()
end

function OrchardSettings.getCanEdit()
    return OrchardSettings.getIsServer() or (g_currentMission ~= nil and g_currentMission.isMasterUser == true)
end

function OrchardSettings.getPath()
    local missionInfo = g_currentMission ~= nil and g_currentMission.missionInfo or nil
    local directory = missionInfo ~= nil and missionInfo.savegameDirectory or nil
    if directory == nil then
        return nil
    end

    return directory .. "/" .. OrchardSettings.FILE_NAME
end

function OrchardSettings.load()
    OrchardSettings.yieldLevel = OrchardSettings.DEFAULT_YIELD_LEVEL

    local path = OrchardSettings.getPath()
    local xmlFile = path ~= nil and XMLFile.loadIfExists("fruitOrchardSettings", path) or nil
    if xmlFile == nil then
        return
    end

    OrchardSettings.yieldLevel = OrchardSettings.sanitizeLevel(xmlFile:getInt(OrchardSettings.ROOT .. ".yieldLevel", OrchardSettings.DEFAULT_YIELD_LEVEL))
    OrchardHelpers.load(xmlFile, OrchardSettings.ROOT .. ".helpers")
    xmlFile:delete()
end

function OrchardSettings.save()
    if not OrchardSettings.getIsServer() then
        return
    end

    OrchardWages.flush()

    local path = OrchardSettings.getPath()
    local xmlFile = path ~= nil and XMLFile.create("fruitOrchardSettings", path, OrchardSettings.ROOT) or nil
    if xmlFile == nil then
        return
    end

    xmlFile:setInt(OrchardSettings.ROOT .. ".yieldLevel", OrchardSettings.yieldLevel)
    OrchardHelpers.save(xmlFile, OrchardSettings.ROOT .. ".helpers")
    xmlFile:save()
    xmlFile:delete()
end

function OrchardSettings.applyLevel(level)
    OrchardSettings.yieldLevel = OrchardSettings.sanitizeLevel(level)
    OrchardSettingsRows.refresh()
end

function OrchardSettings.changeOnServer(level)
    local newLevel = OrchardSettings.sanitizeLevel(level)
    if newLevel == OrchardSettings.yieldLevel then
        return false
    end

    OrchardSettings.applyLevel(newLevel)
    if g_server ~= nil then
        g_server:broadcastEvent(OrchardSettingsEvent.newSnapshot(), false)
    end

    return true
end

function OrchardSettings.requestChange(level)
    if not OrchardSettings.getCanEdit() then
        Logging.info("FruitOrchard: yield change to level %s not sent, no admin rights", tostring(level))
        OrchardSettingsRows.refresh()
        return
    end

    if OrchardSettings.getIsServer() then
        OrchardSettings.changeOnServer(level)
    else
        Logging.info("FruitOrchard: yield change to level %s sent to the server", tostring(level))
        g_client:getServerConnection():sendEvent(OrchardSettingsEvent.newChange(level))
    end
end

function OrchardSettings.onMissionLoaded()
    if not OrchardSettings.getIsServer() and g_client ~= nil then
        g_client:getServerConnection():sendEvent(OrchardSettingsEvent.newRequest())
    end
end

function OrchardSettings.reset()
    OrchardSettings.yieldLevel = OrchardSettings.DEFAULT_YIELD_LEVEL
end

FSCareerMissionInfo.saveToXMLFile = Utils.appendedFunction(FSCareerMissionInfo.saveToXMLFile, OrchardSettings.save)
