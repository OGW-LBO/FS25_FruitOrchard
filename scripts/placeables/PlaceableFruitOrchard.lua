PlaceableFruitOrchard = {}

PlaceableFruitOrchard.SPEC_NAME = g_currentModName .. ".fruitOrchard"
PlaceableFruitOrchard.SPEC_TABLE_NAME = "spec_" .. PlaceableFruitOrchard.SPEC_NAME
PlaceableFruitOrchard.MAX_TREES = 255
PlaceableFruitOrchard.SAVEGAME_VERSION = 4
PlaceableFruitOrchard.PART_NAMES = {
    "fillTwigs", "leavesGreen", "leavesAutumn", "leavesGreenSparse", "leavesAutumnSparse", "blossoms", "fruitsYoung",
    "fruitsRipe", "twigsWinter"
}
PlaceableFruitOrchard.missingFillTypesReported = false

function PlaceableFruitOrchard.prerequisitesPresent(specializations)
    return true
end

function PlaceableFruitOrchard.initSpecialization()
    OrchardMeadowConfig.register()
end

function PlaceableFruitOrchard.registerFunctions(placeableType)
    SpecializationUtil.registerFunction(placeableType, "onOrchardTreeI3DLoaded", PlaceableFruitOrchard.onOrchardTreeI3DLoaded)
    SpecializationUtil.registerFunction(placeableType, "alignOrchardTreesToTerrain", PlaceableFruitOrchard.alignOrchardTreesToTerrain)
    SpecializationUtil.registerFunction(placeableType, "updateOrchardVisuals", PlaceableFruitOrchard.updateOrchardVisuals)
    SpecializationUtil.registerFunction(placeableType, "updateOrchardTreeVisual", PlaceableFruitOrchard.updateOrchardTreeVisual)
    SpecializationUtil.registerFunction(placeableType, "getOrchardTrees", PlaceableFruitOrchard.getOrchardTrees)
    SpecializationUtil.registerFunction(placeableType, "getOrchardTreeYieldFactor", PlaceableFruitOrchard.getOrchardTreeYieldFactor)
    SpecializationUtil.registerFunction(placeableType, "getOrchardBounds", PlaceableFruitOrchard.getOrchardBounds)
    SpecializationUtil.registerFunction(placeableType, "getNumStandingOrchardTrees", PlaceableFruitOrchard.getNumStandingOrchardTrees)
    SpecializationUtil.registerFunction(placeableType, "setOrchardTreeCare", PlaceableFruitOrchard.setOrchardTreeCare)
    SpecializationUtil.registerFunction(placeableType, "setOrchardTreeFruit", PlaceableFruitOrchard.setOrchardTreeFruit)
    SpecializationUtil.registerFunction(placeableType, "fellOrchardTree", OrchardFelling.fellOrchardTree)
end

function PlaceableFruitOrchard.registerEventListeners(placeableType)
    SpecializationUtil.registerEventListener(placeableType, "onLoad", PlaceableFruitOrchard)
    SpecializationUtil.registerEventListener(placeableType, "onDelete", PlaceableFruitOrchard)
    SpecializationUtil.registerEventListener(placeableType, "onFinalizePlacement", PlaceableFruitOrchard)
    SpecializationUtil.registerEventListener(placeableType, "onPostFinalizePlacement", PlaceableFruitOrchard)
    SpecializationUtil.registerEventListener(placeableType, "onPeriodChanged", PlaceableFruitOrchard)
    SpecializationUtil.registerEventListener(placeableType, "onReadStream", PlaceableFruitOrchard)
    SpecializationUtil.registerEventListener(placeableType, "onWriteStream", PlaceableFruitOrchard)
    SpecializationUtil.registerEventListener(placeableType, "onReadUpdateStream", PlaceableFruitOrchard)
    SpecializationUtil.registerEventListener(placeableType, "onWriteUpdateStream", PlaceableFruitOrchard)
end

function PlaceableFruitOrchard.registerXMLPaths(schema, basePath)
    schema:setXMLSpecializationType("FruitOrchard")
    schema:register(XMLValueType.STRING, basePath .. ".fruitOrchard.tree(?)#fruit", "Fruit of the tree")
    schema:register(XMLValueType.VECTOR_TRANS, basePath .. ".fruitOrchard.tree(?)#position", "Tree position relative to the placeable")
    schema:register(XMLValueType.ANGLE, basePath .. ".fruitOrchard.tree(?)#rotY", "Tree rotation around the Y axis", 0)
    OrchardMeadowConfig.registerXMLPaths(schema, basePath)
    schema:setXMLSpecializationType()
end

function PlaceableFruitOrchard.registerSavegameXMLPaths(schema, basePath)
    schema:register(XMLValueType.INT, basePath .. "#version", "Savegame data version of the orchard")
    schema:register(XMLValueType.INT, basePath .. ".tree(?)#age", "Tree age in periods", 0)
    schema:register(XMLValueType.INT, basePath .. ".tree(?)#care", "Care level of the tree in percent", 100)
    schema:register(XMLValueType.BOOL, basePath .. ".tree(?)#felled", "Tree has been felled", false)
    schema:register(XMLValueType.FLOAT, basePath .. ".tree(?)#remaining", "Fruit left on the tree in liters", 0)
    schema:register(XMLValueType.INT, basePath .. ".tree(?)#fruitState", "Fruit state of the tree", 0)
end

local function findChildByName(node, name)
    for index = 0, getNumOfChildren(node) - 1 do
        local child = getChildAt(node, index)
        if getName(child) == name then
            return child
        end

        local found = findChildByName(child, name)
        if found ~= nil then
            return found
        end
    end

    return nil
end

function PlaceableFruitOrchard:onLoad(savegame)
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]

    spec.trees = {}
    spec.sharedLoadRequestIds = {}
    spec.teleportNode = OrchardHotspot.loadTeleportNode(self)
    spec.isInPhysics = false
    spec.bounds = nil
    spec.careDirtyFlag = self:getNextDirtyFlag()
    spec.fruitDirtyFlag = self:getNextDirtyFlag()
    spec.rangeRings = nil
    if OrchardRangeMarkers.getIsPreview(self) then
        spec.rangeRings = OrchardRangeMarkers.createCollectorRings(g_currentMission:getFarmId(), OrchardCollectors.REACH)
    end

    if not OrchardFillTypes.isLoaded and not PlaceableFruitOrchard.missingFillTypesReported then
        PlaceableFruitOrchard.missingFillTypesReported = true
        Logging.warning("FruitOrchard: fill types were not checked before the first orchard was loaded")
    end

    local configuredFruitName = OrchardMeadowConfig.getFruitName(self)
    self.xmlFile:iterate("placeable.fruitOrchard.tree", function(_, key)
        if #spec.trees >= PlaceableFruitOrchard.MAX_TREES then
            Logging.xmlWarning(self.xmlFile, "Too many orchard trees, ignoring '%s'", key)
            return
        end

        local fruitName = configuredFruitName or self.xmlFile:getValue(key .. "#fruit")
        local fruit = FruitOrchard.getFruit(fruitName)
        if fruit == nil then
            Logging.xmlWarning(self.xmlFile, "Unknown orchard fruit '%s' at '%s'", tostring(fruitName), key)
            return
        end

        local x, y, z = self.xmlFile:getValue(key .. "#position")
        if x == nil then
            Logging.xmlWarning(self.xmlFile, "Missing position for orchard tree '%s'", key)
            return
        end

        local node = createTransformGroup("orchardTree" .. (#spec.trees + 1))
        link(self.rootNode, node)
        setTranslation(node, x, y, z)
        setRotation(node, 0, self.xmlFile:getValue(key .. "#rotY", 0), 0)

        local tree = OrchardTreeState.newTree(fruit, node, #spec.trees + 1)
        table.insert(spec.trees, tree)

        local args = {
            tree = tree,
            model = fruit.models[tree.variant],
            loadingTask = self:createLoadingTask(spec)
        }
        local sharedLoadRequestId = g_i3DManager:loadSharedI3DFileAsync(args.model, true, true, self.onOrchardTreeI3DLoaded, self, args)
        table.insert(spec.sharedLoadRequestIds, sharedLoadRequestId)
    end)

    if #spec.trees == 0 then
        Logging.xmlWarning(self.xmlFile, "Orchard has no valid trees")
    end

    FruitOrchard.registerOrchard(self)
end

function PlaceableFruitOrchard:onOrchardTreeI3DLoaded(i3dNode, failedReason, args)
    local tree = args.tree

    if tree.isFelled or tree.node == nil then
        if i3dNode ~= 0 then
            delete(i3dNode)
        end
        self:finishLoadingTask(args.loadingTask)
        return
    end

    if i3dNode == 0 then
        Logging.warning("FruitOrchard: could not load tree model '%s'", args.model)
        self:finishLoadingTask(args.loadingTask)
        return
    end

    if getNumOfChildren(i3dNode) == 0 then
        Logging.warning("FruitOrchard: tree model '%s' is empty", args.model)
        delete(i3dNode)
        self:finishLoadingTask(args.loadingTask)
        return
    end

    local modelNode = getChildAt(i3dNode, 0)
    removeFromPhysics(modelNode)
    setTranslation(modelNode, 0, 0, 0)
    link(tree.node, modelNode)
    delete(i3dNode)

    tree.modelNode = modelNode
    tree.parts = {}
    for _, partName in ipairs(PlaceableFruitOrchard.PART_NAMES) do
        tree.parts[partName] = findChildByName(modelNode, partName)
    end

    self:updateOrchardTreeVisual(tree, OrchardCalendar.getVisualPeriod())
    self:finishLoadingTask(args.loadingTask)
end

function PlaceableFruitOrchard:onFinalizePlacement()
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]
    spec.isInPhysics = true

    self:alignOrchardTreesToTerrain()
    self:updateOrchardVisuals()
end

function PlaceableFruitOrchard:onPostFinalizePlacement()
    OrchardHotspot.placeTeleportOnTerrain(self, self[PlaceableFruitOrchard.SPEC_TABLE_NAME].teleportNode)
end

function PlaceableFruitOrchard:alignOrchardTreesToTerrain()
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]

    if g_terrainNode == nil or g_terrainNode == 0 then
        return
    end

    local _, rootY, _ = getWorldTranslation(self.rootNode)
    for _, tree in ipairs(spec.trees) do
        if tree.node ~= nil and entityExists(tree.node) then
            local x, _, z = getWorldTranslation(tree.node)
            local terrainY = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z)
            local lx, _, lz = getTranslation(tree.node)
            if spec.isInPhysics then
                removeFromPhysics(tree.node)
            end
            setTranslation(tree.node, lx, terrainY - rootY, lz)
            if spec.isInPhysics then
                addToPhysics(tree.node)
            end
        end
    end

    spec.bounds = OrchardCare.computeBounds(spec.trees)
end

function PlaceableFruitOrchard:onPeriodChanged(period)
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]

    for _, tree in ipairs(spec.trees) do
        tree.age = math.min(tree.age + 1, OrchardTreeState.MAX_AGE)
    end

    if self.isServer then
        OrchardCare.decayPlaceable(self, period)
        OrchardHarvest.onPeriodChanged(self, period)
        OrchardNotices.checkCare(self, period)
    end

    self:updateOrchardVisuals()
end

function PlaceableFruitOrchard:updateOrchardVisuals()
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]
    if spec.trees == nil then
        return
    end

    local period = OrchardCalendar.getVisualPeriod()
    for _, tree in ipairs(spec.trees) do
        self:updateOrchardTreeVisual(tree, period)
    end
end

function PlaceableFruitOrchard:updateOrchardTreeVisual(tree, period)
    if tree.modelNode == nil or period == nil or not entityExists(tree.modelNode) then
        return
    end

    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]
    local state = OrchardCalendar.getVisualState(tree.fruit, period, tree.age)
    local scale = state.scale * tree.fruit.scale * tree.sizeFactor
    if tree.scale == nil or math.abs(tree.scale - scale) > 0.001 then
        -- The trunk is a static collision; the engine only accepts a new scale while it is out of physics.
        if spec.isInPhysics then
            removeFromPhysics(tree.modelNode)
        end
        setScale(tree.modelNode, scale, scale, scale)
        if spec.isInPhysics then
            addToPhysics(tree.modelNode)
        end
        tree.scale = scale
    end

    local leaves = state.leaves
    local visibility = {
        fillTwigs = leaves == OrchardCalendar.LEAVES_GREEN or leaves == OrchardCalendar.LEAVES_GREEN_SPARSE
            or leaves == OrchardCalendar.LEAVES_AUTUMN,
        leavesGreen = leaves == OrchardCalendar.LEAVES_GREEN,
        leavesAutumn = leaves == OrchardCalendar.LEAVES_AUTUMN,
        leavesGreenSparse = leaves == OrchardCalendar.LEAVES_GREEN_SPARSE,
        leavesAutumnSparse = leaves == OrchardCalendar.LEAVES_AUTUMN_SPARSE,
        twigsWinter = leaves == OrchardCalendar.LEAVES_NONE,
        blossoms = state.blossoms,
        fruitsYoung = state.youngFruits,
        fruitsRipe = OrchardHarvest.getHasRipeFruit(tree, period)
    }

    for partName, isVisible in pairs(visibility) do
        local node = tree.parts[partName]
        if node ~= nil then
            setVisibility(node, isVisible)
        end
    end
end

function PlaceableFruitOrchard:onDelete()
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]

    FruitOrchard.unregisterOrchard(self)
    OrchardRangeMarkers.removeRings(spec.rangeRings)
    spec.rangeRings = nil
    spec.isInPhysics = false

    if spec.sharedLoadRequestIds ~= nil then
        for _, sharedLoadRequestId in ipairs(spec.sharedLoadRequestIds) do
            g_i3DManager:releaseSharedI3DFile(sharedLoadRequestId)
        end
        spec.sharedLoadRequestIds = nil
    end

    if spec.trees ~= nil then
        for _, tree in ipairs(spec.trees) do
            if tree.node ~= nil and entityExists(tree.node) then
                delete(tree.node)
            end
            tree.node = nil
            tree.modelNode = nil
            tree.parts = nil
        end
        spec.trees = nil
    end
end

function PlaceableFruitOrchard:loadFromXMLFile(xmlFile, key)
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]

    local isHarvestLegacy = OrchardTreeState.loadTrees(spec.trees, xmlFile, key, xmlFile:getValue(key .. "#version"))
    if isHarvestLegacy and self.isServer then
        OrchardHarvest.onLegacyLoaded(self)
    end

    self:updateOrchardVisuals()
end

function PlaceableFruitOrchard:saveToXMLFile(xmlFile, key, usedModNames)
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]

    xmlFile:setValue(key .. "#version", PlaceableFruitOrchard.SAVEGAME_VERSION)
    OrchardTreeState.saveTrees(spec.trees or {}, xmlFile, key)
end

function PlaceableFruitOrchard:onWriteStream(streamId, connection)
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]
    OrchardTreeState.writeStream(streamId, spec.trees or {})
end

function PlaceableFruitOrchard:onReadStream(streamId, connection)
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]

    OrchardTreeState.readStream(streamId, spec.trees or {})
    self:updateOrchardVisuals()
end

function PlaceableFruitOrchard:getOrchardTrees()
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]
    return spec.trees
end

function PlaceableFruitOrchard:onWriteUpdateStream(streamId, connection, dirtyMask)
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]

    if not connection:getIsServer() then
        if streamWriteBool(streamId, bitAND(dirtyMask, spec.careDirtyFlag) ~= 0) then
            OrchardCare.writeCareStream(streamId, spec.trees or {})
        end
        if streamWriteBool(streamId, bitAND(dirtyMask, spec.fruitDirtyFlag) ~= 0) then
            OrchardTreeState.writeFruitStream(streamId, spec.trees or {})
        end
    end
end

function PlaceableFruitOrchard:onReadUpdateStream(streamId, timestamp, connection)
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]

    if connection:getIsServer() then
        if streamReadBool(streamId) then
            OrchardCare.readCareStream(streamId, spec.trees or {})
        end
        if streamReadBool(streamId) then
            OrchardTreeState.readFruitStream(streamId, spec.trees or {})
            self:updateOrchardVisuals()
        end
    end
end

function PlaceableFruitOrchard:getOrchardTreeYieldFactor(tree)
    if tree.isFelled then
        return 0
    end

    return OrchardCalendar.getYieldFactor(tree.age) * OrchardCare.getYieldFactor(tree.care) * OrchardBees.getYieldFactor(tree)
end

function PlaceableFruitOrchard:getOrchardBounds()
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]
    return spec.bounds
end

function PlaceableFruitOrchard:getNumStandingOrchardTrees()
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]
    return OrchardCare.countStandingTrees(spec.trees or {})
end

function PlaceableFruitOrchard:setOrchardTreeCare(treeIndex, care)
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]

    local tree = spec.trees ~= nil and spec.trees[treeIndex] or nil
    if tree == nil or not self.isServer then
        return
    end

    care = OrchardCare.clampCare(care)
    if tree.care ~= care then
        tree.care = care
        self:raiseDirtyFlags(spec.careDirtyFlag)
    end
end

function PlaceableFruitOrchard:setOrchardTreeFruit(treeIndex, liters)
    local spec = self[PlaceableFruitOrchard.SPEC_TABLE_NAME]

    local tree = spec.trees ~= nil and spec.trees[treeIndex] or nil
    if tree == nil or not self.isServer then
        return
    end

    local fruitState = OrchardTreeState.FRUIT_NONE
    local oldSteps = OrchardTreeState.getRemainingSteps(tree.remaining)
    tree.remaining = 0
    if liters ~= nil and liters >= OrchardHarvest.MIN_LITERS then
        fruitState = OrchardTreeState.FRUIT_HANGING
        tree.remaining = liters
    elseif liters ~= nil then
        fruitState = OrchardTreeState.FRUIT_PICKED
    end

    if tree.fruitState ~= fruitState then
        tree.fruitState = fruitState
        self:raiseDirtyFlags(spec.fruitDirtyFlag)
        self:updateOrchardTreeVisual(tree, OrchardCalendar.getVisualPeriod())
    elseif OrchardTreeState.getRemainingSteps(tree.remaining) ~= oldSteps then
        self:raiseDirtyFlags(spec.fruitDirtyFlag)
    end
end
