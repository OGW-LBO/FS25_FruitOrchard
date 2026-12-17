OrchardTreeState = {}

OrchardTreeState.MAX_AGE = 65535
OrchardTreeState.MIN_SIZE = 0.9
OrchardTreeState.MAX_SIZE = 1.1

OrchardTreeState.FRUIT_NONE = 0
OrchardTreeState.FRUIT_HANGING = 1
OrchardTreeState.FRUIT_PICKED = 2

OrchardTreeState.REMAINING_STEP = 10
OrchardTreeState.MAX_REMAINING_STEPS = 255

local function getTreeHash(treeIndex)
    return (treeIndex * 2654435761 + 40503) % 4294967296
end

function OrchardTreeState.getVariant(treeIndex, numVariants)
    if numVariants <= 1 then
        return 1
    end

    return math.floor(getTreeHash(treeIndex) / 65536) % numVariants + 1
end

function OrchardTreeState.getSizeFactor(treeIndex)
    local share = (getTreeHash(treeIndex) % 65536) / 65535
    return OrchardTreeState.MIN_SIZE + (OrchardTreeState.MAX_SIZE - OrchardTreeState.MIN_SIZE) * share
end

function OrchardTreeState.newTree(fruit, node, treeIndex)
    return {
        fruit = fruit,
        node = node,
        modelNode = nil,
        parts = {},
        scale = nil,
        variant = OrchardTreeState.getVariant(treeIndex, #fruit.models),
        sizeFactor = OrchardTreeState.getSizeFactor(treeIndex),
        age = 0,
        care = OrchardCare.START_CARE,
        isFelled = false,
        remaining = 0,
        fruitState = OrchardHarvest.getStateForNewTree(fruit)
    }
end

function OrchardTreeState.getRemainingSteps(liters)
    local steps = math.ceil(math.max(tonumber(liters) or 0, 0) / OrchardTreeState.REMAINING_STEP)
    return math.min(steps, OrchardTreeState.MAX_REMAINING_STEPS)
end

local function writeFruit(streamId, tree)
    streamWriteUIntN(streamId, tree.fruitState or OrchardTreeState.FRUIT_NONE, 2)
    streamWriteUInt8(streamId, OrchardTreeState.getRemainingSteps(tree.remaining))
end

local function readFruit(streamId, tree)
    local fruitState = streamReadUIntN(streamId, 2)
    local steps = streamReadUInt8(streamId)
    if tree ~= nil then
        tree.fruitState = fruitState
        tree.remaining = steps * OrchardTreeState.REMAINING_STEP
    end
end

local function clampAge(age)
    return math.clamp(math.floor(tonumber(age) or 0), 0, OrchardTreeState.MAX_AGE)
end

function OrchardTreeState.loadTrees(trees, xmlFile, key, version)
    local isAgeLegacy = version == nil or version < 2
    local isHarvestLegacy = version == nil or version < 4

    local treeIndex = 0
    xmlFile:iterate(key .. ".tree", function(_, treeKey)
        treeIndex = treeIndex + 1
        local tree = trees[treeIndex]
        if tree ~= nil then
            local age = xmlFile:getValue(treeKey .. "#age", 0)
            if isAgeLegacy then
                age = math.max(age, OrchardCalendar.FULL_YIELD_AGE)
            end
            tree.age = clampAge(age)
            tree.care = OrchardCare.clampCare(xmlFile:getValue(treeKey .. "#care", OrchardCare.MAX_CARE))
            if xmlFile:getValue(treeKey .. "#felled", false) then
                OrchardFelling.removeTreeNode(tree)
            end
            if not isHarvestLegacy then
                tree.remaining = math.max(xmlFile:getValue(treeKey .. "#remaining", 0), 0)
                tree.fruitState = math.clamp(xmlFile:getValue(treeKey .. "#fruitState", 0), 0, OrchardTreeState.FRUIT_PICKED)
            end
        end
    end)

    return isHarvestLegacy
end

function OrchardTreeState.saveTrees(trees, xmlFile, key)
    for index, tree in ipairs(trees) do
        local treeKey = string.format("%s.tree(%d)", key, index - 1)
        xmlFile:setValue(treeKey .. "#age", clampAge(tree.age))
        xmlFile:setValue(treeKey .. "#care", OrchardCare.clampCare(tree.care))
        xmlFile:setValue(treeKey .. "#felled", tree.isFelled == true)
        xmlFile:setValue(treeKey .. "#remaining", math.max(tonumber(tree.remaining) or 0, 0))
        xmlFile:setValue(treeKey .. "#fruitState", tree.fruitState or OrchardTreeState.FRUIT_NONE)
    end
end

function OrchardTreeState.writeStream(streamId, trees)
    streamWriteUInt8(streamId, #trees)
    for _, tree in ipairs(trees) do
        streamWriteUInt16(streamId, clampAge(tree.age))
        streamWriteUInt8(streamId, OrchardCare.clampCare(tree.care))
        streamWriteBool(streamId, tree.isFelled == true)
        writeFruit(streamId, tree)
    end
end

function OrchardTreeState.readStream(streamId, trees)
    local numTrees = streamReadUInt8(streamId)
    for index = 1, numTrees do
        local age = streamReadUInt16(streamId)
        local care = streamReadUInt8(streamId)
        local isFelled = streamReadBool(streamId)
        local tree = trees[index]
        readFruit(streamId, tree)
        if tree ~= nil then
            tree.age = age
            tree.care = care
            if isFelled then
                OrchardFelling.removeTreeNode(tree)
            end
        end
    end
end

function OrchardTreeState.writeFruitStream(streamId, trees)
    streamWriteUInt8(streamId, #trees)
    for _, tree in ipairs(trees) do
        writeFruit(streamId, tree)
    end
end

function OrchardTreeState.readFruitStream(streamId, trees)
    local numTrees = streamReadUInt8(streamId)
    for index = 1, numTrees do
        readFruit(streamId, trees[index])
    end
end
