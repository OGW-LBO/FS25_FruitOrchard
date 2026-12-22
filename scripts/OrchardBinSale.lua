OrchardBinSale = {}

OrchardBinSale.STRAP_CHECK_INTERVAL = 500

OrchardBinSale.strapTimer = 0
OrchardBinSale.strapped = {}
OrchardBinSale.running = {}
OrchardBinSale.broken = {}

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

function OrchardBinSale.getIsStrapped(bin)
    local carrier = bin.tensionMountObject
    return carrier ~= nil and not carrier.isDeleted
end

-- Bins under tension belts stay loaded and are kept away from the base game sale, which would take the bin as well.
function OrchardBinSale.takeOrchardBins(trigger, farmId)
    local strappedBins = {}
    local pallets = trigger.palletsInRange
    if pallets == nil then
        return strappedBins
    end

    for index = #pallets, 1, -1 do
        local pallet = pallets[index]
        if OrchardBins.getIsOrchardBin(pallet) and not pallet.isDeleted then
            table.remove(pallets, index)
            if OrchardBinSale.getIsStrapped(pallet) and not trigger.autoUnloadStrapped then
                table.insert(strappedBins, pallet)
            else
                OrchardBinSale.sellBin(trigger, pallet, farmId)
                pallet:removeDeleteListener(trigger, "onObjectDeleted")
            end
        end
    end

    return strappedBins
end

function OrchardBinSale.keepStrapped(trigger, strappedBins)
    for _, bin in ipairs(strappedBins) do
        table.insert(trigger.palletsInRange, bin)
        if trigger.autoUnload then
            OrchardBinSale.strapped[bin] = trigger
        end
    end
end

function OrchardBinSale.unloadPallets(trigger, superFunc, farmId, ...)
    if not trigger.isServer or OrchardBinSale.broken[trigger] then
        return superFunc(trigger, farmId, ...)
    end

    if OrchardBinSale.running[trigger] then
        OrchardBinSale.broken[trigger] = true
        OrchardBinSale.running[trigger] = nil
        Logging.warning("FruitOrchard: selling fruit bins failed, bins are sold as a whole at this selling point")
        return superFunc(trigger, farmId, ...)
    end

    OrchardBinSale.running[trigger] = true
    local strappedBins = OrchardBinSale.takeOrchardBins(trigger, farmId)
    OrchardBinSale.running[trigger] = nil

    local result = superFunc(trigger, farmId, ...)
    OrchardBinSale.keepStrapped(trigger, strappedBins)
    return result
end

function OrchardBinSale.getIsInRange(trigger, bin)
    for _, pallet in ipairs(trigger.palletsInRange or {}) do
        if pallet == bin then
            return true
        end
    end

    return false
end

function OrchardBinSale.update(dt)
    if next(OrchardBinSale.strapped) == nil then
        return
    end

    OrchardBinSale.strapTimer = OrchardBinSale.strapTimer - dt
    if OrchardBinSale.strapTimer > 0 then
        return
    end
    OrchardBinSale.strapTimer = OrchardBinSale.STRAP_CHECK_INTERVAL

    local released = {}
    for bin, trigger in pairs(OrchardBinSale.strapped) do
        if bin.isDeleted or not OrchardBinSale.getIsInRange(trigger, bin) then
            OrchardBinSale.strapped[bin] = nil
        elseif not OrchardBinSale.getIsStrapped(bin) then
            OrchardBinSale.strapped[bin] = nil
            released[trigger] = true
        end
    end

    for trigger in pairs(released) do
        OrchardBinSale.keepStrapped(trigger, OrchardBinSale.takeOrchardBins(trigger, nil))
    end
end

function OrchardBinSale.reset()
    OrchardBinSale.strapTimer = 0
    OrchardBinSale.strapped = {}
    OrchardBinSale.running = {}
    OrchardBinSale.broken = {}
end

if PalletUnloadTrigger ~= nil and PalletUnloadTrigger.unloadPallets ~= nil then
    PalletUnloadTrigger.unloadPallets = Utils.overwrittenFunction(PalletUnloadTrigger.unloadPallets, OrchardBinSale.unloadPallets)
else
    Logging.warning("FruitOrchard: pallet selling not found, fruit bins are sold as a whole")
end
