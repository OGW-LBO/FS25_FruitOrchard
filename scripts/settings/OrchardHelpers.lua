OrchardHelpers = {}

OrchardHelpers.MAX_FARM_ID = 15
OrchardHelpers.STATE_OFF = 1
OrchardHelpers.STATE_ON = 2
OrchardHelpers.TEXTS = { "fruitOrchard_setting_helpersOff", "fruitOrchard_setting_helpersOn" }

OrchardHelpers.disabledFarms = {}

function OrchardHelpers.getIsEnabled(farmId)
    return OrchardHelpers.disabledFarms[farmId] ~= true
end

function OrchardHelpers.getState(farmId)
    return OrchardHelpers.getIsEnabled(farmId) and OrchardHelpers.STATE_ON or OrchardHelpers.STATE_OFF
end

function OrchardHelpers.getIsValidFarm(farmId)
    return farmId ~= nil and farmId >= 1 and farmId <= OrchardHelpers.MAX_FARM_ID
end

function OrchardHelpers.getLocalFarmId()
    return g_currentMission ~= nil and g_currentMission:getFarmId() or nil
end

function OrchardHelpers.getCanEdit()
    return OrchardHelpers.getIsValidFarm(OrchardHelpers.getLocalFarmId())
end

function OrchardHelpers.load(xmlFile, key)
    OrchardHelpers.disabledFarms = {}
    local text = xmlFile:getString(key .. "#disabledFarms", "")
    for _, value in ipairs(string.split(text, " ")) do
        local farmId = tonumber(value)
        if OrchardHelpers.getIsValidFarm(farmId) then
            OrchardHelpers.disabledFarms[farmId] = true
        end
    end
end

function OrchardHelpers.save(xmlFile, key)
    local farmIds = {}
    for farmId = 1, OrchardHelpers.MAX_FARM_ID do
        if not OrchardHelpers.getIsEnabled(farmId) then
            table.insert(farmIds, tostring(farmId))
        end
    end
    xmlFile:setString(key .. "#disabledFarms", table.concat(farmIds, " "))
end

function OrchardHelpers.applyDisabledFarms(disabledFarms)
    OrchardHelpers.disabledFarms = disabledFarms
    OrchardSettingsRows.refresh()
end

function OrchardHelpers.changeOnServer(farmId, isEnabled)
    if not OrchardHelpers.getIsValidFarm(farmId) or OrchardHelpers.getIsEnabled(farmId) == isEnabled then
        return
    end

    if isEnabled then
        OrchardHelpers.disabledFarms[farmId] = nil
    else
        OrchardHelpers.disabledFarms[farmId] = true
    end
    Logging.info("FruitOrchard: pickers of farm %d switched %s", farmId, isEnabled and "on" or "off")

    if g_server ~= nil then
        g_server:broadcastEvent(OrchardHelpersEvent.newSnapshot(), false)
    end
    OrchardSettingsRows.refresh()
end

function OrchardHelpers.requestChange(state)
    local isEnabled = state == OrchardHelpers.STATE_ON
    if g_currentMission ~= nil and g_currentMission:getIsServer() then
        OrchardHelpers.changeOnServer(OrchardHelpers.getLocalFarmId(), isEnabled)
    elseif g_client ~= nil and OrchardHelpers.getCanEdit() then
        g_client:getServerConnection():sendEvent(OrchardHelpersEvent.newChange(isEnabled))
    else
        OrchardSettingsRows.refresh()
    end
end

function OrchardHelpers.reset()
    OrchardHelpers.disabledFarms = {}
end
