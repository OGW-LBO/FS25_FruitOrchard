OrchardCare = {}

OrchardCare.MAX_CARE = 100
OrchardCare.START_CARE = 50
OrchardCare.DECAY_PER_PERIOD = 15
OrchardCare.MIN_YIELD_FACTOR = 0.5
OrchardCare.TREE_MARGIN = 1.0
OrchardCare.CROWN_MARGIN = 2.5

-- Period 1 is March, period 7 is September.
OrchardCare.GROWTH_PERIODS = { true, true, true, true, true, true, true, false, false, false, false, false }

OrchardCare.isProcessing = false
OrchardCare.isDisabled = false

function OrchardCare.getIsGrowthPeriod(period)
    return period ~= nil and OrchardCare.GROWTH_PERIODS[period] == true
end

function OrchardCare.getYieldFactor(care)
    local share = math.clamp((tonumber(care) or 0) / OrchardCare.MAX_CARE, 0, 1)
    return OrchardCare.MIN_YIELD_FACTOR + (1 - OrchardCare.MIN_YIELD_FACTOR) * share
end

function OrchardCare.clampCare(care)
    return math.clamp(math.floor((tonumber(care) or OrchardCare.MAX_CARE) + 0.5), 0, OrchardCare.MAX_CARE)
end

function OrchardCare.computeBounds(trees)
    local bounds = nil

    for _, tree in ipairs(trees) do
        if tree.node ~= nil and entityExists(tree.node) then
            local x, _, z = getWorldTranslation(tree.node)
            if bounds == nil then
                bounds = { minX = x, maxX = x, minZ = z, maxZ = z }
            else
                bounds.minX = math.min(bounds.minX, x)
                bounds.maxX = math.max(bounds.maxX, x)
                bounds.minZ = math.min(bounds.minZ, z)
                bounds.maxZ = math.max(bounds.maxZ, z)
            end
        end
    end

    if bounds ~= nil then
        local margin = OrchardCare.CROWN_MARGIN
        bounds.minX, bounds.maxX = bounds.minX - margin, bounds.maxX + margin
        bounds.minZ, bounds.maxZ = bounds.minZ - margin, bounds.maxZ + margin
    end

    return bounds
end

function OrchardCare.getIsPointInArea(px, pz, sx, sz, ax, az, bx, bz)
    local det = ax * bz - az * bx
    if math.abs(det) < 0.0001 then
        return false
    end

    local dx, dz = px - sx, pz - sz
    local a = (dx * bz - dz * bx) / det
    local b = (ax * dz - az * dx) / det

    local marginA = OrchardCare.TREE_MARGIN / math.max(math.sqrt(ax * ax + az * az), 0.0001)
    local marginB = OrchardCare.TREE_MARGIN / math.max(math.sqrt(bx * bx + bz * bz), 0.0001)

    return a >= -marginA and a <= 1 + marginA and b >= -marginB and b <= 1 + marginB
end

function OrchardCare.fertilizeArea(sx, sz, wx, wz, hx, hz)
    local period = OrchardCalendar.getCurrentPeriod()
    if not OrchardCare.getIsGrowthPeriod(period) then
        return
    end

    local ax, az = wx - sx, wz - sz
    local bx, bz = hx - sx, hz - sz
    local cx, cz = wx + bx, wz + bz
    local minX = math.min(sx, wx, hx, cx) - OrchardCare.TREE_MARGIN
    local maxX = math.max(sx, wx, hx, cx) + OrchardCare.TREE_MARGIN
    local minZ = math.min(sz, wz, hz, cz) - OrchardCare.TREE_MARGIN
    local maxZ = math.max(sz, wz, hz, cz) + OrchardCare.TREE_MARGIN

    for placeable in pairs(FruitOrchard.orchards) do
        local bounds = placeable:getOrchardBounds()
        if bounds ~= nil and maxX >= bounds.minX and minX <= bounds.maxX and maxZ >= bounds.minZ and minZ <= bounds.maxZ then
            for index, tree in ipairs(placeable:getOrchardTrees()) do
                if not tree.isFelled and tree.node ~= nil and tree.care < OrchardCare.MAX_CARE then
                    local px, _, pz = getWorldTranslation(tree.node)
                    if OrchardCare.getIsPointInArea(px, pz, sx, sz, ax, az, bx, bz) then
                        placeable:setOrchardTreeCare(index, OrchardCare.MAX_CARE)
                    end
                end
            end
        end
    end
end

function OrchardCare.onSprayArea(sx, sz, wx, wz, hx, hz, sprayTypeIndex)
    if OrchardCare.isDisabled or next(FruitOrchard.orchards) == nil then
        return
    end

    if g_currentMission == nil or not g_currentMission:getIsServer() or g_sprayTypeManager == nil then
        return
    end

    local sprayType = g_sprayTypeManager:getSprayTypeByIndex(sprayTypeIndex)
    if sprayType == nil or not sprayType.isFertilizer then
        return
    end

    if OrchardCare.isProcessing then
        OrchardCare.isDisabled = true
        OrchardCare.isProcessing = false
        Logging.warning("FruitOrchard: fertilizing orchards failed and is disabled for this session")
        return
    end

    OrchardCare.isProcessing = true
    OrchardCare.fertilizeArea(sx, sz, wx, wz, hx, hz)
    OrchardCare.isProcessing = false
end

function OrchardCare.decayPlaceable(placeable, period)
    if not OrchardCare.getIsGrowthPeriod(period) then
        return
    end

    for index, tree in ipairs(placeable:getOrchardTrees()) do
        if not tree.isFelled then
            placeable:setOrchardTreeCare(index, tree.care - OrchardCare.DECAY_PER_PERIOD)
        end
    end
end

function OrchardCare.countStandingTrees(trees)
    local count = 0
    for _, tree in ipairs(trees) do
        if not tree.isFelled then
            count = count + 1
        end
    end

    return count
end

function OrchardCare.writeCareStream(streamId, trees)
    streamWriteUInt8(streamId, #trees)
    for _, tree in ipairs(trees) do
        streamWriteUInt8(streamId, OrchardCare.clampCare(tree.care))
    end
end

function OrchardCare.readCareStream(streamId, trees)
    local numTrees = streamReadUInt8(streamId)
    for index = 1, numTrees do
        local care = streamReadUInt8(streamId)
        if trees[index] ~= nil then
            trees[index].care = care
        end
    end
end

function OrchardCare.reset()
    OrchardCare.isProcessing = false
    OrchardCare.isDisabled = false
end

local function afterSprayArea(sx, sz, wx, wz, hx, hz, sprayTypeIndex, ...)
    OrchardCare.onSprayArea(sx, sz, wx, wz, hx, hz, sprayTypeIndex)
    return ...
end

local originalUpdateSprayArea = FSDensityMapUtil.updateSprayArea
FSDensityMapUtil.updateSprayArea = function(sx, sz, wx, wz, hx, hz, sprayTypeIndex, ...)
    return afterSprayArea(sx, sz, wx, wz, hx, hz, sprayTypeIndex, originalUpdateSprayArea(sx, sz, wx, wz, hx, hz, sprayTypeIndex, ...))
end
