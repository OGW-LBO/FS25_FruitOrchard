OrchardBinSale = {}

OrchardBinSale.BIN_FILENAME = "xml/bins/orchardBin.xml"
OrchardBinSale.binFilename = nil
OrchardBinSale.running = {}
OrchardBinSale.broken = {}

function OrchardBinSale.getIsOrchardBin(object)
    if object == nil or object.configFileName == nil or object.getFillUnits == nil then
        return false
    end

    if OrchardBinSale.binFilename == nil then
        local filename = Utils.getFilename(OrchardBinSale.BIN_FILENAME, FruitOrchard.MOD_DIRECTORY)
        OrchardBinSale.binFilename = OrchardBinSale.normalizePath(filename)
    end

    return OrchardBinSale.normalizePath(object.configFileName) == OrchardBinSale.binFilename
end

function OrchardBinSale.normalizePath(path)
    local normalized = string.gsub(path, "\\", "/")
    return string.lower(normalized)
end

function OrchardBinSale.sellBin(trigger, bin, farmId)
    local sellerFarmId = farmId or bin:getOwnerFarmId()

    for fillUnitIndex in pairs(bin:getFillUnits()) do
        local fillLevel = bin:getFillUnitFillLevel(fillUnitIndex)
        local fillTypeIndex = bin:getFillUnitFillType(fillUnitIndex)
        if fillLevel > 0 and fillTypeIndex ~= FillType.UNKNOWN and trigger:getIsFillTypeSupported(fillTypeIndex) then
            local applied = trigger:addFillUnitFillLevel(sellerFarmId, 1, fillLevel, fillTypeIndex, ToolType.UNDEFINED, nil, nil)
            if applied > 0 then
                bin:addFillUnitFillLevel(sellerFarmId, fillUnitIndex, -applied, fillTypeIndex, ToolType.UNDEFINED, nil)
            end
        end
    end
end

function OrchardBinSale.takeOrchardBins(trigger, farmId)
    local pallets = trigger.palletsInRange
    if pallets == nil then
        return
    end

    for index = #pallets, 1, -1 do
        local pallet = pallets[index]
        if OrchardBinSale.getIsOrchardBin(pallet) and not pallet.isDeleted then
            OrchardBinSale.sellBin(trigger, pallet, farmId)
            table.remove(pallets, index)
            pallet:removeDeleteListener(trigger, "onObjectDeleted")
        end
    end
end

function OrchardBinSale.beforeUnloadPallets(trigger, farmId)
    if not trigger.isServer or OrchardBinSale.broken[trigger] then
        return
    end

    if OrchardBinSale.running[trigger] then
        OrchardBinSale.broken[trigger] = true
        OrchardBinSale.running[trigger] = nil
        Logging.warning("FruitOrchard: selling fruit bins failed, bins are sold as a whole at this selling point")
        return
    end

    OrchardBinSale.running[trigger] = true
    OrchardBinSale.takeOrchardBins(trigger, farmId)
    OrchardBinSale.running[trigger] = nil
end

function OrchardBinSale.reset()
    OrchardBinSale.running = {}
    OrchardBinSale.broken = {}
end

if PalletUnloadTrigger ~= nil and PalletUnloadTrigger.unloadPallets ~= nil then
    PalletUnloadTrigger.unloadPallets = Utils.prependedFunction(PalletUnloadTrigger.unloadPallets, OrchardBinSale.beforeUnloadPallets)
else
    Logging.warning("FruitOrchard: pallet selling not found, fruit bins are sold as a whole")
end
