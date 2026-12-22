OrchardProducts = {}

OrchardProducts.FILENAME = "xml/orchardProducts.xml"
OrchardProducts.SUGAR_STORE_ITEMS = { "xml/products/sugarPallet.xml", "xml/products/multiPurchase_sugarPallet.xml" }
OrchardProducts.AMOUNT_CONFIG = "multipleItemPurchaseAmount"
OrchardProducts.SUGAR_BASE_PRICE = 500

OrchardProducts.list = {}
OrchardProducts.supplies = {}
OrchardProducts.isMissionLoaded = false
OrchardProducts.sugarDifficulty = nil

function OrchardProducts.loadEntries(xmlFile, path, entries)
    xmlFile:iterate(path, function(_, key)
        local name = xmlFile:getString(key .. "#name")
        local fillTypeFile = xmlFile:getString(key .. "#fillTypeFile")
        if name == nil or fillTypeFile == nil then
            Logging.warning("FruitOrchard: incomplete product definition at '%s'", key)
            return
        end

        table.insert(entries, {
            name = string.upper(name),
            fillTypeIndex = nil,
            fillTypeFilename = Utils.getFilename(fillTypeFile, FruitOrchard.MOD_DIRECTORY)
        })
    end)
end

function OrchardProducts.load()
    local filename = Utils.getFilename(OrchardProducts.FILENAME, FruitOrchard.MOD_DIRECTORY)
    local xmlFile = XMLFile.load("orchardProducts", filename)
    if xmlFile == nil then
        Logging.error("FruitOrchard: could not load '%s'", filename)
        return
    end

    OrchardProducts.loadEntries(xmlFile, "orchardProducts.product", OrchardProducts.list)
    OrchardProducts.loadEntries(xmlFile, "orchardProducts.supply", OrchardProducts.supplies)
    xmlFile:delete()
end

function OrchardProducts.setStorePrice(xmlFilename, price)
    local filename = Utils.getFilename(xmlFilename, FruitOrchard.MOD_DIRECTORY)
    local storeItem = g_storeManager:getItemByXMLFilename(filename)
    if storeItem == nil then
        return
    end

    storeItem.price = price

    local amounts = storeItem.configurations ~= nil and storeItem.configurations[OrchardProducts.AMOUNT_CONFIG] or nil
    if amounts ~= nil then
        for index, amount in ipairs(amounts) do
            amount.price = (index - 1) * price
        end
    end
end

function OrchardProducts.onMissionLoaded()
    OrchardProducts.isMissionLoaded = true
    OrchardProducts.update()
end

-- Same factor as for the borrowed vehicles of base game contracts: 1.0, 1.3 and 1.6 from easy to hard.
-- A price below the value of normal sugar is only safe because no selling point takes the jam sugar.
-- The economic difficulty can change while the game is running.
function OrchardProducts.update()
    if not OrchardProducts.isMissionLoaded then
        return
    end

    local difficulty = g_currentMission.missionInfo.economicDifficulty
    if difficulty == nil or difficulty == OrchardProducts.sugarDifficulty then
        return
    end

    OrchardProducts.sugarDifficulty = difficulty
    local price = MathUtil.round(OrchardProducts.SUGAR_BASE_PRICE * (0.7 + 0.3 * difficulty), 0)

    for _, xmlFilename in ipairs(OrchardProducts.SUGAR_STORE_ITEMS) do
        OrchardProducts.setStorePrice(xmlFilename, price)
    end
end

function OrchardProducts.reset()
    OrchardProducts.isMissionLoaded = false
    OrchardProducts.sugarDifficulty = nil
end

OrchardProducts.load()
