OrchardInfo = {}

OrchardInfo.box = nil
OrchardInfo.isDrawing = false
OrchardInfo.isDisabled = false

function OrchardInfo.getTarget()
    local activatable = OrchardFelling.activatable
    if activatable == nil then
        return nil, nil, nil
    end

    local tree = activatable:getTree()
    if tree == nil then
        return nil, nil, nil
    end

    return activatable.placeable, activatable.treeIndex, tree
end

function OrchardInfo.getCollectorTarget()
    if next(OrchardCollectors.collectors) == nil or not OrchardFelling.getIsPlayerOnFoot() then
        return nil
    end

    local x, _, z = getWorldTranslation(g_localPlayer.rootNode)
    return OrchardCollectors.findNearCollector(x, z)
end

function OrchardInfo.getStatusText(tree, period)
    if OrchardHarvest.getHasRipeFruit(tree, period) then
        return string.format(g_i18n:getText("fruitOrchard_info_ripe"), math.floor(tree.remaining + 0.5))
    end

    local state = OrchardCalendar.getVisualState(tree.fruit, period, tree.age)
    if tree.fruit.ripePeriods[period] == true and tree.fruitState == OrchardTreeState.FRUIT_PICKED then
        return g_i18n:getText("fruitOrchard_info_picked")
    elseif state.leaves == OrchardCalendar.LEAVES_NONE then
        return g_i18n:getText("fruitOrchard_info_dormant")
    elseif state.blossoms then
        return g_i18n:getText("fruitOrchard_info_blossom")
    elseif state.youngFruits then
        return g_i18n:getText("fruitOrchard_info_youngFruits")
    end

    return g_i18n:getText("fruitOrchard_info_growing")
end

function OrchardInfo.getBox()
    if OrchardInfo.box == nil then
        local hud = g_currentMission.hud
        if hud == nil or hud.infoDisplay == nil then
            return nil
        end
        OrchardInfo.box = hud.infoDisplay:createBox(InfoDisplayKeyValueBox)
    end

    return OrchardInfo.box
end

function OrchardInfo.fillBox(box, placeable, treeIndex, tree)
    local period = OrchardCalendar.getCurrentPeriod()
    if period == nil then
        return
    end

    local year = math.floor(tree.age / OrchardCalendar.NUM_PERIODS) + 1

    box:clear()
    box:setTitle(placeable:getName())
    box:addLine(g_i18n:getText("fruitOrchard_info_tree"), string.format("%s %d / %d", OrchardFelling.getTreeName(tree), treeIndex, #placeable:getOrchardTrees()))
    box:addLine(g_i18n:getText("fruitOrchard_info_year"), string.format(g_i18n:getText("fruitOrchard_info_yearValue"), year))
    box:addLine(g_i18n:getText("fruitOrchard_info_care"), string.format("%d %%", tree.care), tree.care < OrchardCare.START_CARE)
    box:addLine(g_i18n:getText("fruitOrchard_info_status"), OrchardInfo.getStatusText(tree, period))
    local beeBonus = OrchardBees.getBonusPercent(tree)
    if beeBonus > 0 then
        box:addLine(g_i18n:getText("fruitOrchard_info_bees"), string.format("+%d %%", beeBonus))
    end
    OrchardCollectors.addTreeInfoLine(box, placeable)
    box:showNextFrame()
end

function OrchardInfo.draw()
    if OrchardInfo.isDisabled or g_dedicatedServer ~= nil or g_currentMission == nil or g_gui.currentGui ~= nil then
        return
    end

    if OrchardInfo.isDrawing then
        OrchardInfo.isDisabled = true
        Logging.warning("FruitOrchard: tree info failed and is disabled for this session")
        return
    end

    local placeable, treeIndex, tree = OrchardInfo.getTarget()
    local collector = nil
    if tree == nil then
        collector = OrchardInfo.getCollectorTarget()
        if collector == nil then
            return
        end
    end

    OrchardInfo.isDrawing = true
    local box = OrchardInfo.getBox()
    if box ~= nil then
        if tree ~= nil then
            OrchardInfo.fillBox(box, placeable, treeIndex, tree)
        else
            OrchardCollectors.fillCollectorBox(box, collector)
        end
    end
    OrchardInfo.isDrawing = false
end

function OrchardInfo.reset()
    if OrchardInfo.box ~= nil and g_currentMission ~= nil and g_currentMission.hud ~= nil and g_currentMission.hud.infoDisplay ~= nil then
        g_currentMission.hud.infoDisplay:destroyBox(OrchardInfo.box)
    end

    OrchardInfo.box = nil
    OrchardInfo.isDrawing = false
    OrchardInfo.isDisabled = false
end
