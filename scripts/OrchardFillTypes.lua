OrchardFillTypes = {}

OrchardFillTypes.isLoaded = false

function OrchardFillTypes.loadMissingFillTypes(fillTypeManager)
    for _, fruit in ipairs(FruitOrchard.fruitList) do
        if fillTypeManager:getFillTypeByName(fruit.name) == nil then
            local xmlFile = XMLFile.load("orchardFillType", fruit.fillTypeFilename, FillTypeManager.xmlSchema)
            if xmlFile ~= nil then
                fillTypeManager:loadFillTypes(xmlFile, FruitOrchard.MOD_DIRECTORY, false, FruitOrchard.MOD_NAME, true)
                xmlFile:delete()
                Logging.info("FruitOrchard: added fill type %s", fruit.name)
            else
                Logging.warning("FruitOrchard: could not load fill type file '%s'", fruit.fillTypeFilename)
            end
        else
            Logging.info("FruitOrchard: fill type %s is provided by the map or another mod", fruit.name)
        end
    end

    OrchardFillTypes.isLoaded = true
end

FillTypeManager.loadModFillTypes = Utils.appendedFunction(FillTypeManager.loadModFillTypes, OrchardFillTypes.loadMissingFillTypes)
