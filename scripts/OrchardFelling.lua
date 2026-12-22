OrchardFelling = {}

OrchardFelling.SCAN_INTERVAL = 250
OrchardFelling.REACH = 2.5
OrchardFelling.BOUNDS_MARGIN = 3
OrchardFelling.HINT_DURATION = 2000

OrchardFelling.scanTimer = 0
OrchardFelling.isScanning = false
OrchardFelling.isDisabled = false
OrchardFelling.activatable = nil

OrchardTreeActivatable = {}
local OrchardTreeActivatable_mt = Class(OrchardTreeActivatable)

function OrchardTreeActivatable.new()
    local self = setmetatable({}, OrchardTreeActivatable_mt)

    self.placeable = nil
    self.treeIndex = nil
    self.mode = OrchardHandpicking.MODE_NONE
    self.activateText = ""
    self.isRegistered = false

    return self
end

function OrchardTreeActivatable:getTree()
    if self.placeable == nil or self.placeable.isDeleted or self.treeIndex == nil then
        return nil
    end

    local trees = self.placeable:getOrchardTrees()
    local tree = trees ~= nil and trees[self.treeIndex] or nil
    if tree == nil or tree.isFelled or tree.node == nil then
        return nil
    end

    return tree
end

function OrchardTreeActivatable:getIsActivatable()
    return g_gui.currentGui == nil and self.mode ~= OrchardHandpicking.MODE_NONE and self:getTree() ~= nil
        and not OrchardHandpicking.getIsDecantPreferred()
end

function OrchardTreeActivatable:getDistance(x, y, z)
    local tree = self:getTree()
    if tree == nil then
        return math.huge
    end

    local tx, ty, tz = getWorldTranslation(tree.node)
    return MathUtil.vector3Length(x - tx, y - ty, z - tz)
end

function OrchardTreeActivatable:run()
    local tree = self:getTree()
    if tree == nil then
        return
    end

    local mode = OrchardHandpicking.getTreeMode(self.placeable, tree)
    if mode == OrchardHandpicking.MODE_PICK then
        OrchardHandpickEvent.sendPick(self.placeable, self.treeIndex)
    elseif mode == OrchardHandpicking.MODE_FELL then
        self:askToFell(tree)
    elseif OrchardHandpicking.HINTS[mode] ~= nil then
        g_currentMission:showBlinkingWarning(g_i18n:getText(OrchardHandpicking.HINTS[mode]), OrchardFelling.HINT_DURATION)
    end
end

function OrchardTreeActivatable:askToFell(tree)
    local textKey = "fruitOrchard_dialog_fellTree"
    if self.placeable:getNumStandingOrchardTrees() <= 1 then
        textKey = "fruitOrchard_dialog_fellLastTree"
    end

    local text = string.format(g_i18n:getText(textKey), OrchardFelling.getTreeName(tree))
    YesNoDialog.show(self.onFellDialogClosed, self, text)
end

function OrchardTreeActivatable:onFellDialogClosed(yes)
    if yes and self:getTree() ~= nil then
        OrchardFellTreeEvent.sendRequest(self.placeable, self.treeIndex)
    end
end

function OrchardTreeActivatable:setTarget(placeable, treeIndex, tree)
    local mode = placeable ~= nil and OrchardHandpicking.getTreeMode(placeable, tree) or OrchardHandpicking.MODE_NONE
    if self.placeable == placeable and self.treeIndex == treeIndex and self.mode == mode then
        return
    end

    self:clearTarget()

    if placeable == nil then
        return
    end

    self.placeable = placeable
    self.treeIndex = treeIndex
    self.mode = mode
    self.activateText = self:getActionText(tree)
    g_currentMission.activatableObjectsSystem:addActivatable(self)
    self.isRegistered = true
end

function OrchardTreeActivatable:getActionText(tree)
    if OrchardHandpicking.HINTS[self.mode] ~= nil then
        return g_i18n:getText(OrchardHandpicking.HINTS[self.mode])
    end

    if self.mode == OrchardHandpicking.MODE_PICK then
        local fillType = g_fillTypeManager:getFillTypeByIndex(OrchardHarvest.getFillTypeIndex(tree.fruit))
        return string.format(g_i18n:getText("fruitOrchard_action_pick"), fillType.title)
    end

    return string.format(g_i18n:getText("fruitOrchard_action_fellTree"), OrchardFelling.getTreeName(tree))
end

function OrchardTreeActivatable:clearTarget()
    if self.isRegistered and g_currentMission ~= nil and g_currentMission.activatableObjectsSystem ~= nil then
        g_currentMission.activatableObjectsSystem:removeActivatable(self)
    end

    self.isRegistered = false
    self.placeable = nil
    self.treeIndex = nil
    self.mode = OrchardHandpicking.MODE_NONE
    self.activateText = ""
end

function OrchardFelling.getTreeName(tree)
    return g_i18n:getText(string.format("fruitOrchard_store_%sSingle", string.lower(tree.fruit.name)))
end

function OrchardFelling.getIsPlayerOnFoot()
    local player = g_localPlayer
    if player == nil or player.rootNode == nil or not entityExists(player.rootNode) then
        return false
    end

    return player:getCurrentVehicle() == nil
end

function OrchardFelling.findNearestTree(x, z)
    local farmId = g_currentMission:getFarmId()
    local reach = OrchardFelling.REACH
    local bestPlaceable, bestIndex, bestTree = nil, nil, nil
    local bestDistance = reach * reach

    for placeable in pairs(FruitOrchard.orchards) do
        local bounds = placeable:getOrchardBounds()
        if bounds ~= nil and placeable:getOwnerFarmId() == farmId
            and x > bounds.minX - OrchardFelling.BOUNDS_MARGIN and x < bounds.maxX + OrchardFelling.BOUNDS_MARGIN
            and z > bounds.minZ - OrchardFelling.BOUNDS_MARGIN and z < bounds.maxZ + OrchardFelling.BOUNDS_MARGIN then
            for index, tree in ipairs(placeable:getOrchardTrees()) do
                if not tree.isFelled and tree.node ~= nil then
                    local tx, _, tz = getWorldTranslation(tree.node)
                    local distance = (x - tx) ^ 2 + (z - tz) ^ 2
                    if distance < bestDistance then
                        bestDistance = distance
                        bestPlaceable, bestIndex, bestTree = placeable, index, tree
                    end
                end
            end
        end
    end

    return bestPlaceable, bestIndex, bestTree
end

function OrchardFelling.update(dt)
    if OrchardFelling.isDisabled or g_dedicatedServer ~= nil or g_currentMission == nil
        or g_currentMission.activatableObjectsSystem == nil then
        return
    end

    if OrchardFelling.isScanning then
        OrchardFelling.isDisabled = true
        Logging.warning("FruitOrchard: tree felling scan failed and is disabled for this session")
        OrchardFelling.reset()
        return
    end

    OrchardFelling.scanTimer = OrchardFelling.scanTimer - dt
    if OrchardFelling.scanTimer > 0 then
        return
    end
    OrchardFelling.scanTimer = OrchardFelling.SCAN_INTERVAL

    OrchardFelling.isScanning = true

    if OrchardFelling.activatable == nil then
        OrchardFelling.activatable = OrchardTreeActivatable.new()
    end

    local placeable, treeIndex, tree = nil, nil, nil
    local x, z = nil, nil
    if OrchardFelling.getIsPlayerOnFoot() then
        local playerX, _, playerZ = getWorldTranslation(g_localPlayer.rootNode)
        x, z = playerX, playerZ
        placeable, treeIndex, tree = OrchardFelling.findNearestTree(x, z)
    end
    OrchardHandpicking.updateTarget(x, z)
    OrchardFelling.activatable:setTarget(placeable, treeIndex, tree)

    OrchardFelling.isScanning = false
end

function OrchardFelling.removeTreeNode(tree)
    tree.isFelled = true
    if tree.node ~= nil and entityExists(tree.node) then
        delete(tree.node)
    end

    tree.node = nil
    tree.modelNode = nil
    tree.parts = {}
    tree.scale = nil
    tree.beeInfluence = nil
    tree.beeInfluenceTime = nil
end

function OrchardFelling.fellOrchardTree(placeable, treeIndex)
    local trees = placeable:getOrchardTrees()
    local tree = trees ~= nil and trees[treeIndex] or nil
    if tree == nil or tree.isFelled then
        return
    end

    OrchardFelling.removeTreeNode(tree)

    if placeable.isServer then
        g_server:broadcastEvent(OrchardFellTreeEvent.new(placeable, treeIndex), false, nil, placeable)

        if placeable:getNumStandingOrchardTrees() == 0 and not placeable:getIsPreplaced() then
            placeable:onSell()
            placeable:delete()
        end
    end
end

function OrchardFelling.onOrchardRemoved(placeable)
    local activatable = OrchardFelling.activatable
    if activatable ~= nil and activatable.placeable == placeable then
        activatable:clearTarget()
    end
end

function OrchardFelling.reset()
    if OrchardFelling.activatable ~= nil then
        OrchardFelling.activatable:clearTarget()
    end

    OrchardFelling.activatable = nil
    OrchardFelling.isScanning = false
    OrchardFelling.scanTimer = 0
end
