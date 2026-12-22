OrchardFillTypes = {}

OrchardFillTypes.isLoaded = false

function OrchardFillTypes.loadIfMissing(fillTypeManager, entry)
    if fillTypeManager:getFillTypeByName(entry.name) ~= nil then
        Logging.info("FruitOrchard: fill type %s is provided by the map or another mod", entry.name)
        return
    end

    local xmlFile = XMLFile.load("orchardFillType", entry.fillTypeFilename, FillTypeManager.xmlSchema)
    if xmlFile == nil then
        Logging.warning("FruitOrchard: could not load fill type file '%s'", entry.fillTypeFilename)
        return
    end

    fillTypeManager:loadFillTypes(xmlFile, FruitOrchard.MOD_DIRECTORY, false, FruitOrchard.MOD_NAME, true)
    xmlFile:delete()
    Logging.info("FruitOrchard: added fill type %s", entry.name)
end

function OrchardFillTypes.loadMissingFillTypes(fillTypeManager)
    for _, fruit in ipairs(FruitOrchard.fruitList) do
        OrchardFillTypes.loadIfMissing(fillTypeManager, fruit)
    end

    for _, product in ipairs(OrchardProducts.list) do
        OrchardFillTypes.loadIfMissing(fillTypeManager, product)
    end

    for _, supply in ipairs(OrchardProducts.supplies) do
        OrchardFillTypes.loadIfMissing(fillTypeManager, supply)
    end

    OrchardFillTypes.isLoaded = true
end

FillTypeManager.loadModFillTypes = Utils.appendedFunction(FillTypeManager.loadModFillTypes, OrchardFillTypes.loadMissingFillTypes)
