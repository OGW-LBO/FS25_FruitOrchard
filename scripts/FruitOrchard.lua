FruitOrchard = {}

FruitOrchard.MOD_NAME = g_currentModName
FruitOrchard.MOD_DIRECTORY = g_currentModDirectory
FruitOrchard.FRUITS_FILENAME = "xml/orchardFruits.xml"

FruitOrchard.fruits = {}
FruitOrchard.fruitList = {}
FruitOrchard.orchards = {}
FruitOrchard.previewPeriod = nil

function FruitOrchard.loadFruits()
    local filename = Utils.getFilename(FruitOrchard.FRUITS_FILENAME, FruitOrchard.MOD_DIRECTORY)
    local xmlFile = XMLFile.load("orchardFruits", filename)
    if xmlFile == nil then
        Logging.error("FruitOrchard: could not load '%s'", filename)
        return
    end

    xmlFile:iterate("orchardFruits.fruit", function(_, key)
        local name = xmlFile:getString(key .. "#name")
        local modelText = xmlFile:getString(key .. "#models")
        local fillTypeFile = xmlFile:getString(key .. "#fillTypeFile")

        local models = {}
        for _, model in ipairs(modelText ~= nil and string.split(modelText, " ") or {}) do
            if model ~= "" then
                local filename = Utils.getFilename(model, FruitOrchard.MOD_DIRECTORY)
                table.insert(models, filename)
            end
        end

        if name == nil or #models == 0 or fillTypeFile == nil then
            Logging.warning("FruitOrchard: incomplete fruit definition at '%s'", key)
            return
        end

        local fruit = {
            name = string.upper(name),
            models = models,
            scale = Utils.getNoNil(xmlFile:getFloat(key .. "#scale"), 1),
            yieldLiters = math.max(Utils.getNoNil(xmlFile:getFloat(key .. "#yieldLiters"), 0), 0),
            fillTypeIndex = nil,
            fillTypeFilename = Utils.getFilename(fillTypeFile, FruitOrchard.MOD_DIRECTORY),
            blossomPeriods = OrchardCalendar.parsePeriods(xmlFile:getString(key .. ".calendar#blossomPeriods")),
            youngFruitPeriods = OrchardCalendar.parsePeriods(xmlFile:getString(key .. ".calendar#youngFruitPeriods")),
            ripePeriods = OrchardCalendar.parsePeriods(xmlFile:getString(key .. ".calendar#ripePeriods"))
        }

        FruitOrchard.fruits[fruit.name] = fruit
        table.insert(FruitOrchard.fruitList, fruit)
    end)

    xmlFile:delete()
end

function FruitOrchard.getFruit(name)
    if name == nil then
        return nil
    end

    return FruitOrchard.fruits[string.upper(name)]
end

function FruitOrchard.registerOrchard(placeable)
    FruitOrchard.orchards[placeable] = true
end

function FruitOrchard.unregisterOrchard(placeable)
    FruitOrchard.orchards[placeable] = nil
    OrchardFelling.onOrchardRemoved(placeable)
    OrchardHarvest.onOrchardRemoved(placeable)
    OrchardNotices.onOrchardRemoved(placeable)
    OrchardCollectors.onOrchardRemoved(placeable)
end

function FruitOrchard.refreshAllOrchards()
    for placeable in pairs(FruitOrchard.orchards) do
        placeable:updateOrchardVisuals()
    end
end

function FruitOrchard:loadMap()
    if g_currentMission:getIsServer() then
        OrchardSettings.load()
    end
    g_messageCenter:subscribeOneshot(MessageType.CURRENT_MISSION_LOADED, OrchardSettings.onMissionLoaded)
    g_messageCenter:subscribeOneshot(MessageType.CURRENT_MISSION_LOADED, OrchardTestHarvest.onMissionLoaded)
    g_messageCenter:subscribeOneshot(MessageType.CURRENT_MISSION_LOADED, OrchardProducts.onMissionLoaded)

    if g_dedicatedServer == nil then
        addConsoleCommand("orchardShowPeriod", "Shows all orchard trees as in the given period (1 = March, 0 = reset)", "consoleCommandShowPeriod", FruitOrchard)
        addConsoleCommand("orchardCareInfo", "Lists the care level of all orchard trees", "consoleCommandCareInfo", FruitOrchard)
        addConsoleCommand("orchardSetCare", "Sets the care level of all orchard trees (0-100)", "consoleCommandSetCare", FruitOrchard)
        addConsoleCommand("orchardStartHarvest", "Lets orchard trees that are ripe in the current or test month bear their yearly yield now", "consoleCommandStartHarvest", FruitOrchard)
        addConsoleCommand("orchardTestHarvest", "Admin: sets a test month for all players and starts its harvest (1 = March, 0 = end)", "consoleCommandTestHarvest", FruitOrchard)
        addConsoleCommand("orchardWearBins", "Admin: leaves one filling of durability in all fruit bins and crates", "consoleCommandWearBins", FruitOrchard)
        addConsoleCommand("orchardAddAge", "Admin: lets all orchard trees grow older by the given number of months", "consoleCommandAddAge", FruitOrchard)
    end
end

function FruitOrchard:update(dt)
    OrchardFelling.update(dt)
    OrchardHarvest.update(dt)
    OrchardCollectors.update(dt)
    OrchardBinSale.update(dt)
    OrchardBins.update()
    OrchardProducts.update()
    OrchardSettingsRows.update()
end

function FruitOrchard:draw()
    OrchardInfo.draw()
end

function FruitOrchard:deleteMap()
    if g_dedicatedServer == nil then
        removeConsoleCommand("orchardShowPeriod")
        removeConsoleCommand("orchardCareInfo")
        removeConsoleCommand("orchardSetCare")
        removeConsoleCommand("orchardStartHarvest")
        removeConsoleCommand("orchardTestHarvest")
        removeConsoleCommand("orchardAddAge")
        removeConsoleCommand("orchardWearBins")
    end

    OrchardInfo.reset()
    OrchardBinSale.reset()
    OrchardWages.reset()
    OrchardNotices.reset()
    OrchardTestHarvest.reset()
    OrchardSettings.reset()
    OrchardFelling.reset()
    OrchardHandpicking.reset()
    OrchardBins.reset()
    OrchardProducts.reset()
    OrchardHelpers.reset()
    OrchardCare.reset()
    OrchardHarvest.reset()
    OrchardCollectors.reset()
    FruitOrchard.orchards = {}
    FruitOrchard.previewPeriod = nil
end

function FruitOrchard:consoleCommandShowPeriod(periodText)
    local period = tonumber(periodText)
    if period == nil or period < 0 or period > OrchardCalendar.NUM_PERIODS then
        return "Usage: orchardShowPeriod <1-12>, 0 resets to the current period"
    end

    if period == 0 then
        FruitOrchard.previewPeriod = nil
    else
        FruitOrchard.previewPeriod = math.floor(period)
    end

    FruitOrchard.refreshAllOrchards()

    return string.format("Orchard preview period: %s", tostring(FruitOrchard.previewPeriod or "current"))
end

function FruitOrchard:consoleCommandCareInfo()
    local lines = {}
    for placeable in pairs(FruitOrchard.orchards) do
        local values = {}
        for index, tree in ipairs(placeable:getOrchardTrees()) do
            if tree.isFelled then
                table.insert(values, string.format("%d: felled", index))
            else
                table.insert(values, string.format("%d: %d%% %dl", index, tree.care, math.floor(tree.remaining + 0.5)))
            end
        end
        table.insert(lines, string.format("%s (id %s): %s", placeable:getName(), tostring(placeable.id), table.concat(values, ", ")))
    end

    if #lines == 0 then
        return "No orchards placed"
    end

    return table.concat(lines, "\n")
end

function FruitOrchard:consoleCommandSetCare(careText)
    local care = tonumber(careText)
    if care == nil or care < 0 or care > OrchardCare.MAX_CARE then
        return "Usage: orchardSetCare <0-100>"
    end

    if g_currentMission == nil or not g_currentMission:getIsServer() then
        return "orchardSetCare is only available in single player or as host"
    end

    local numTrees = 0
    for placeable in pairs(FruitOrchard.orchards) do
        for index, tree in ipairs(placeable:getOrchardTrees()) do
            if not tree.isFelled then
                placeable:setOrchardTreeCare(index, care)
                numTrees = numTrees + 1
            end
        end
    end

    return string.format("Care level of %d orchard trees set to %d%%", numTrees, OrchardCare.clampCare(care))
end

function FruitOrchard:consoleCommandStartHarvest()
    if g_currentMission == nil or not g_currentMission:getIsServer() then
        return "orchardStartHarvest is only available in single player or as host"
    end

    local period = OrchardCalendar.getCurrentPeriod()
    if period == nil then
        return "No current month available"
    end

    local startedFruits = {}
    for placeable in pairs(FruitOrchard.orchards) do
        OrchardHarvest.startWindow(placeable, period, startedFruits)
    end

    local names = {}
    for name in pairs(startedFruits) do
        table.insert(names, name)
    end
    table.sort(names)

    if #names == 0 then
        return string.format("No orchard fruit is ripe in month %d", period)
    end

    return string.format("Harvest started in month %d for: %s", period, table.concat(names, ", "))
end

FruitOrchard.loadFruits()
addModEventListener(FruitOrchard)

function FruitOrchard:consoleCommandTestHarvest(periodText)
    local period = tonumber(periodText)
    if period == nil or period < 0 or period > OrchardCalendar.NUM_PERIODS then
        return "Usage: orchardTestHarvest <1-12>, 0 ends the test and returns to the current month"
    end

    if FruitOrchard.previewPeriod ~= nil then
        FruitOrchard.previewPeriod = nil
        FruitOrchard.refreshAllOrchards()
    end

    return OrchardTestHarvest.request(period)
end

function FruitOrchard:consoleCommandAddAge(monthsText)
    return OrchardAging.request(monthsText)
end

function FruitOrchard:consoleCommandWearBins()
    return OrchardBins.requestWear()
end
