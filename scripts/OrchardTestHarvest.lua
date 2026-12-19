OrchardTestHarvest = {}

OrchardTestHarvest.period = nil

function OrchardTestHarvest.getPeriod()
    return OrchardTestHarvest.period
end

function OrchardTestHarvest.getIsServer()
    return g_currentMission ~= nil and g_currentMission:getIsServer()
end

function OrchardTestHarvest.sanitizePeriod(period)
    period = math.floor(tonumber(period) or 0)
    if period < 1 or period > OrchardCalendar.NUM_PERIODS then
        return nil
    end

    return period
end

function OrchardTestHarvest.applyPeriod(period)
    OrchardTestHarvest.period = OrchardTestHarvest.sanitizePeriod(period)

    if g_currentMission ~= nil and g_currentMission:getIsClient() then
        FruitOrchard.refreshAllOrchards()
    end
end

function OrchardTestHarvest.clearUnripeFruit(placeable, period)
    for index, tree in ipairs(placeable:getOrchardTrees()) do
        if not tree.isFelled and tree.fruitState ~= OrchardTreeState.FRUIT_NONE
            and (period == nil or tree.fruit.ripePeriods[period] ~= true) then
            placeable:setOrchardTreeFruit(index, nil)
        end
    end
end

function OrchardTestHarvest.changeOnServer(period)
    local testPeriod = OrchardTestHarvest.sanitizePeriod(period)
    OrchardTestHarvest.applyPeriod(testPeriod)

    local effectivePeriod = OrchardCalendar.getCurrentPeriod()
    local startedFruits = {}
    for placeable in pairs(FruitOrchard.orchards) do
        OrchardTestHarvest.clearUnripeFruit(placeable, effectivePeriod)
        if testPeriod ~= nil then
            OrchardHarvest.startWindow(placeable, testPeriod, startedFruits)
        end
    end

    if g_server ~= nil then
        g_server:broadcastEvent(OrchardTestHarvestEvent.newSnapshot(), false)
    end

    local names = {}
    for name in pairs(startedFruits) do
        table.insert(names, name)
    end
    table.sort(names)

    if testPeriod == nil then
        Logging.info("FruitOrchard: test harvest ended, orchards follow the current month again")
    else
        Logging.info("FruitOrchard: test harvest in month %d started for: %s", testPeriod, #names > 0 and table.concat(names, ", ") or "none")
    end

    return names
end

function OrchardTestHarvest.request(period)
    if OrchardTestHarvest.getIsServer() then
        local names = OrchardTestHarvest.changeOnServer(period)
        if OrchardTestHarvest.period == nil then
            return "Test harvest ended"
        end
        if #names == 0 then
            return string.format("Test month %d set, no orchard fruit is ripe in this month", OrchardTestHarvest.period)
        end
        return string.format("Test month %d set, harvest started for: %s", OrchardTestHarvest.period, table.concat(names, ", "))
    end

    if g_currentMission == nil or g_currentMission.isMasterUser ~= true then
        return "orchardTestHarvest needs admin rights on this server"
    end

    if g_client == nil then
        return "No server connection"
    end

    g_client:getServerConnection():sendEvent(OrchardTestHarvestEvent.newChange(period))
    return "Test harvest request sent to the server, the server log confirms it"
end

function OrchardTestHarvest.onMissionLoaded()
    if not OrchardTestHarvest.getIsServer() and g_client ~= nil then
        g_client:getServerConnection():sendEvent(OrchardTestHarvestEvent.newRequest())
    end
end

function OrchardTestHarvest.reset()
    OrchardTestHarvest.period = nil
end
