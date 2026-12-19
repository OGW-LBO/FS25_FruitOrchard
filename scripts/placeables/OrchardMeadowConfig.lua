OrchardMeadowConfig = {}

OrchardMeadowConfig.NAME = "fruitOrchardFruit"
OrchardMeadowConfig.XML_KEY = "fruitOrchard"

function OrchardMeadowConfig.register()
    if g_placeableConfigurationManager:getConfigurationDescByName(OrchardMeadowConfig.NAME) ~= nil then
        return
    end

    g_placeableConfigurationManager:addConfigurationType(OrchardMeadowConfig.NAME, g_i18n:getText("fruitOrchard_configuration_fruit"), OrchardMeadowConfig.XML_KEY, PlaceableConfigurationItem)
end

function OrchardMeadowConfig.registerXMLPaths(schema, basePath)
    local key = string.format("%s.%s.%sConfigurations.%sConfiguration(?)#fruit", basePath, OrchardMeadowConfig.XML_KEY, OrchardMeadowConfig.NAME, OrchardMeadowConfig.NAME)
    schema:register(XMLValueType.STRING, key, "Fruit of all trees, the mixed fruits of the trees stay when not set")
end

function OrchardMeadowConfig.getFruitName(placeable)
    local configId = placeable.configurations ~= nil and placeable.configurations[OrchardMeadowConfig.NAME] or nil
    if configId == nil then
        return nil
    end

    local _, configurationKey = g_placeableConfigurationManager:getConfigurationKeys(OrchardMeadowConfig.NAME)
    if configurationKey == nil then
        return nil
    end

    return placeable.xmlFile:getValue(string.format("%s(%d)#fruit", configurationKey, configId - 1))
end
