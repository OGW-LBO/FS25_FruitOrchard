OrchardHandpicking = {}

OrchardHandpicking.PICK_LITERS = 25
OrchardHandpicking.PLAYER_REACH = 2.5
OrchardHandpicking.DECANT_REACH = 3

OrchardHandpicking.MODE_NONE = 0
OrchardHandpicking.MODE_FELL = 1
OrchardHandpicking.MODE_PICK = 2
OrchardHandpicking.MODE_FULL = 3
OrchardHandpicking.MODE_OTHER_FRUIT = 4
OrchardHandpicking.MODE_HELPERS_ON = 5
OrchardHandpicking.HINTS = {
    [OrchardHandpicking.MODE_FULL] = "fruitOrchard_action_binFull",
    [OrchardHandpicking.MODE_OTHER_FRUIT] = "fruitOrchard_action_otherFruit",
    [OrchardHandpicking.MODE_HELPERS_ON] = "fruitOrchard_action_helpersOn"
}

OrchardHandpicking.activatable = nil

OrchardDecantActivatable = {}
local OrchardDecantActivatable_mt = Class(OrchardDecantActivatable)

function OrchardDecantActivatable.new()
    local self = setmetatable({}, OrchardDecantActivatable_mt)

    self.crate = nil
    self.bin = nil
    self.activateText = g_i18n:getText("fruitOrchard_action_decant")
    self.isRegistered = false

    return self
end

function OrchardDecantActivatable:getHasTarget()
    return self.crate ~= nil and not self.crate.isDeleted and self.bin ~= nil and not self.bin.isDeleted
end

function OrchardDecantActivatable:getIsActivatable()
    return g_gui.currentGui == nil and OrchardHandpicking.getIsDecantPreferred()
end

function OrchardDecantActivatable:getDistance(x, y, z)
    if not self:getHasTarget() or not entityExists(self.crate.rootNode) then
        return math.huge
    end

    local cx, cy, cz = getWorldTranslation(self.crate.rootNode)
    return MathUtil.vector3Length(x - cx, y - cy, z - cz)
end

function OrchardDecantActivatable:run()
    if self:getHasTarget() then
        OrchardHandpickEvent.sendDecant(self.crate, self.bin)
    end
end

function OrchardDecantActivatable:setTarget(crate, bin)
    self.crate = crate
    self.bin = bin

    local system = g_currentMission ~= nil and g_currentMission.activatableObjectsSystem or nil
    if system == nil then
        self.isRegistered = false
    elseif crate ~= nil and not self.isRegistered then
        system:addActivatable(self)
        self.isRegistered = true
    elseif crate == nil and self.isRegistered then
        system:removeActivatable(self)
        self.isRegistered = false
    end
end

function OrchardHandpicking.findPickBin(placeable, tree)
    local fillTypeIndex = OrchardHarvest.getFillTypeIndex(tree.fruit)
    if fillTypeIndex == nil or tree.node == nil then
        return nil
    end

    local farmId = placeable:getOwnerFarmId()
    local x, _, z = getWorldTranslation(tree.node)
    return OrchardBins.findWithSpace(farmId, fillTypeIndex, x, z, OrchardHarvest.BIN_REACH, true)
        or OrchardBins.findWithSpace(farmId, fillTypeIndex, x, z, OrchardHarvest.BIN_REACH, false)
end

function OrchardHandpicking.getIsRipe(tree)
    return OrchardHarvest.getHasRipeFruit(tree, OrchardCalendar.getCurrentPeriod())
end

function OrchardHandpicking.getCanPick(placeable, tree)
    return not OrchardHelpers.getIsEnabled(placeable:getOwnerFarmId())
        and OrchardHandpicking.getIsRipe(tree)
        and OrchardHandpicking.findPickBin(placeable, tree) ~= nil
end

function OrchardHandpicking.getBinsAtTree(placeable, tree)
    local bins = {}
    local hasCrate = false
    local farmId = placeable:getOwnerFarmId()
    local x, _, z = getWorldTranslation(tree.node)
    local reach = OrchardHarvest.BIN_REACH * OrchardHarvest.BIN_REACH
    for _, bin in ipairs(OrchardBins.getAll()) do
        if bin:getOwnerFarmId() == farmId and OrchardBins.getDistanceSq(bin, x, z) <= reach then
            table.insert(bins, bin)
            hasCrate = hasCrate or bin:getIsOrchardCrate()
        end
    end

    return bins, hasCrate
end

function OrchardHandpicking.getTreeMode(placeable, tree)
    local bins, hasCrate = OrchardHandpicking.getBinsAtTree(placeable, tree)
    local isRipe = OrchardHandpicking.getIsRipe(tree)
    if OrchardHelpers.getIsEnabled(placeable:getOwnerFarmId()) then
        return hasCrate and isRipe and OrchardHandpicking.MODE_HELPERS_ON or OrchardHandpicking.MODE_FELL
    end

    if #bins == 0 then
        return OrchardHandpicking.MODE_FELL
    end

    if not isRipe then
        return OrchardHandpicking.MODE_NONE
    end

    if OrchardHandpicking.findPickBin(placeable, tree) ~= nil then
        return OrchardHandpicking.MODE_PICK
    end

    local fillTypeIndex = OrchardHarvest.getFillTypeIndex(tree.fruit)
    for _, bin in ipairs(bins) do
        local _, binFillType = OrchardBins.getContent(bin)
        if binFillType == fillTypeIndex then
            return OrchardHandpicking.MODE_FULL
        end
    end

    return OrchardHandpicking.MODE_OTHER_FRUIT
end

function OrchardHandpicking.pickOnServer(placeable, treeIndex)
    local trees = placeable:getOrchardTrees()
    local tree = trees ~= nil and trees[treeIndex] or nil
    if tree == nil or tree.isFelled or not OrchardHandpicking.getCanPick(placeable, tree) then
        return
    end

    local bin = OrchardHandpicking.findPickBin(placeable, tree)
    local liters = math.min(tree.remaining, OrchardHandpicking.PICK_LITERS)
    local picked = OrchardBins.addLiters(bin, placeable:getOwnerFarmId(), OrchardHarvest.getFillTypeIndex(tree.fruit), liters)
    if picked > 0 then
        placeable:setOrchardTreeFruit(treeIndex, tree.remaining - picked)
        OrchardNotices.onPicked(placeable)
    end
end

function OrchardHandpicking.findDecantBin(crate)
    local liters, fillTypeIndex = OrchardBins.getContent(crate)
    if liters <= 0 then
        return nil
    end

    local x, _, z = getWorldTranslation(crate.rootNode)
    return OrchardBins.findWithSpace(crate:getOwnerFarmId(), fillTypeIndex, x, z, OrchardHandpicking.DECANT_REACH, false)
end

function OrchardHandpicking.findDecantTarget(x, z)
    local farmId = g_currentMission:getFarmId()
    local bestCrate, bestBin = nil, nil
    local bestDistance = OrchardHandpicking.PLAYER_REACH * OrchardHandpicking.PLAYER_REACH
    for _, crate in ipairs(OrchardBins.getAll()) do
        if crate:getIsOrchardCrate() and crate:getOwnerFarmId() == farmId then
            local distance = OrchardBins.getDistanceSq(crate, x, z)
            if distance < bestDistance then
                local bin = OrchardHandpicking.findDecantBin(crate)
                if bin ~= nil then
                    bestCrate, bestBin, bestDistance = crate, bin, distance
                end
            end
        end
    end

    return bestCrate, bestBin
end

function OrchardHandpicking.decantOnServer(crate, bin)
    local liters, fillTypeIndex = OrchardBins.getContent(crate)
    local farmId = crate:getOwnerFarmId()
    if liters <= 0 or bin:getOwnerFarmId() ~= farmId or not OrchardBins.getHasSpace(bin, fillTypeIndex) then
        return
    end

    local x, _, z = getWorldTranslation(crate.rootNode)
    if OrchardBins.getDistanceSq(bin, x, z) > (OrchardHandpicking.DECANT_REACH + 1) ^ 2 then
        return
    end

    local moved = OrchardBins.addLiters(bin, farmId, fillTypeIndex, liters)
    if moved > 0 then
        OrchardBins.addLiters(crate, farmId, fillTypeIndex, -moved)
    end
end

-- One key serves picking and decanting: a full crate is emptied first, ripe fruit is picked next.
function OrchardHandpicking.getIsDecantPreferred()
    local activatable = OrchardHandpicking.activatable
    if activatable == nil or not activatable:getHasTarget() then
        return false
    end

    local treeActivatable = OrchardFelling.activatable
    if treeActivatable == nil or treeActivatable:getTree() == nil or treeActivatable.mode ~= OrchardHandpicking.MODE_PICK then
        return true
    end

    return activatable.crate:getFillUnitFreeCapacity(OrchardBin.FILL_UNIT_INDEX) < OrchardBins.MIN_LITERS
end

function OrchardHandpicking.updateTarget(x, z)
    if OrchardHandpicking.activatable == nil then
        OrchardHandpicking.activatable = OrchardDecantActivatable.new()
    end

    local crate, bin = nil, nil
    if x ~= nil then
        crate, bin = OrchardHandpicking.findDecantTarget(x, z)
    end
    OrchardHandpicking.activatable:setTarget(crate, bin)
end

function OrchardHandpicking.reset()
    if OrchardHandpicking.activatable ~= nil then
        OrchardHandpicking.activatable:setTarget(nil, nil)
    end

    OrchardHandpicking.activatable = nil
end
