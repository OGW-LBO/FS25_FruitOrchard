OrchardCollectors = {}

OrchardCollectors.REACH = 75
OrchardCollectors.NOTICE_DELAY = 1000
OrchardCollectors.MAX_NOTICE_LINES = 4
OrchardCollectors.INFO_DISTANCE = 6
OrchardCollectors.BIN_COUNT_INTERVAL = 1000
OrchardCollectors.MAX_INFO_GROUPS = 6
OrchardCollectors.AT_ORCHARD_DISTANCE = 0.5

OrchardCollectors.collectors = {}
OrchardCollectors.version = 0
OrchardCollectors.nextOrder = 1
OrchardCollectors.links = {}
OrchardCollectors.pendingNotices = {}
OrchardCollectors.shownNotices = {}
OrchardCollectors.binCount = nil

function OrchardCollectors.register(collector)
    OrchardCollectors.collectors[collector] = true
    if collector:getCollectorOrder() == nil then
        collector:setCollectorOrder(OrchardCollectors.nextOrder)
    end
    if collector.isServer then
        OrchardCollectors.assignNumber(collector)
    end
    OrchardCollectors.version = OrchardCollectors.version + 1
end

function OrchardCollectors.onOrderChanged(order)
    OrchardCollectors.nextOrder = math.max(OrchardCollectors.nextOrder, order + 1)
    OrchardCollectors.version = OrchardCollectors.version + 1
end

function OrchardCollectors.unregister(collector)
    OrchardCollectors.collectors[collector] = nil
    OrchardCollectors.pendingNotices[collector] = nil
    OrchardCollectors.shownNotices[collector] = nil
    OrchardCollectors.version = OrchardCollectors.version + 1
end

function OrchardCollectors.onOrchardRemoved(placeable)
    OrchardCollectors.links[placeable] = nil
end

function OrchardCollectors.getEdgeDistance(bounds, x, z)
    local dx = math.max(bounds.minX - x, 0, x - bounds.maxX)
    local dz = math.max(bounds.minZ - z, 0, z - bounds.maxZ)
    return math.sqrt(dx * dx + dz * dz)
end

function OrchardCollectors.getDistanceTo(placeable, collector)
    local bounds = placeable:getOrchardBounds()
    local x, z = collector:getCollectorPosition()
    if bounds == nil or x == nil then
        return nil
    end

    return OrchardCollectors.getEdgeDistance(bounds, x, z)
end

function OrchardCollectors.findCollector(placeable)
    local farmId = placeable:getOwnerFarmId()
    local bestCollector, bestDistance, bestOrder = nil, nil, nil

    for collector in pairs(OrchardCollectors.collectors) do
        if not collector.isDeleted and collector:getOwnerFarmId() == farmId then
            local distance = OrchardCollectors.getDistanceTo(placeable, collector)
            local order = collector:getCollectorOrder() or math.huge
            if distance ~= nil and distance <= OrchardCollectors.REACH
                and (bestOrder == nil or order < bestOrder or (order == bestOrder and distance < bestDistance)) then
                bestCollector, bestDistance, bestOrder = collector, distance, order
            end
        end
    end

    return bestCollector, bestDistance
end

function OrchardCollectors.getCollector(placeable)
    local link = OrchardCollectors.links[placeable]
    if link == nil or link.version ~= OrchardCollectors.version or link.bounds ~= placeable:getOrchardBounds() then
        local collector, distance = OrchardCollectors.findCollector(placeable)
        link = { collector = collector, distance = distance, version = OrchardCollectors.version, bounds = placeable:getOrchardBounds() }
        OrchardCollectors.links[placeable] = link
    end

    return link.collector, link.distance
end

function OrchardCollectors.getLinkedOrchards(collector)
    local orchards = {}
    for placeable in pairs(FruitOrchard.orchards) do
        if OrchardCollectors.getCollector(placeable) == collector then
            table.insert(orchards, placeable)
        end
    end
    table.sort(orchards, function(a, b) return tostring(a:getName()) < tostring(b:getName()) end)

    return orchards
end

function OrchardCollectors.getUnlinkedOrchards(collector)
    local farmId = collector:getOwnerFarmId()
    local orchards = {}
    for placeable in pairs(FruitOrchard.orchards) do
        if placeable:getOwnerFarmId() == farmId and OrchardCollectors.getCollector(placeable) == nil then
            local distance = OrchardCollectors.getDistanceTo(placeable, collector)
            if distance ~= nil then
                table.insert(orchards, { placeable = placeable, distance = distance })
            end
        end
    end
    table.sort(orchards, function(a, b) return a.distance < b.distance end)

    return orchards
end

function OrchardCollectors.getServedElsewhere(collector)
    local farmId = collector:getOwnerFarmId()
    local orchards = {}
    for placeable in pairs(FruitOrchard.orchards) do
        if placeable:getOwnerFarmId() == farmId then
            local other = OrchardCollectors.getCollector(placeable)
            local distance = OrchardCollectors.getDistanceTo(placeable, collector)
            if other ~= nil and other ~= collector and distance ~= nil and distance <= OrchardCollectors.REACH then
                table.insert(orchards, { placeable = placeable, collector = other })
            end
        end
    end
    table.sort(orchards, function(a, b) return tostring(a.placeable:getName()) < tostring(b.placeable:getName()) end)

    return orchards
end

function OrchardCollectors.queuePlacedNotice(collector)
    OrchardCollectors.pendingNotices[collector] = OrchardCollectors.NOTICE_DELAY
end

function OrchardCollectors.update(dt)
    for collector, delay in pairs(OrchardCollectors.pendingNotices) do
        delay = delay - dt
        if delay > 0 then
            OrchardCollectors.pendingNotices[collector] = delay
        else
            OrchardCollectors.pendingNotices[collector] = nil
            if not collector.isDeleted then
                OrchardNotices.send(collector, OrchardNotices.TYPE_COLLECTOR, 0)
            end
        end
    end

    if next(OrchardCollectors.shownNotices) ~= nil and not g_gui:getIsGuiVisible() then
        for collector in pairs(OrchardCollectors.shownNotices) do
            OrchardCollectors.shownNotices[collector] = nil
            if not collector.isDeleted then
                OrchardCollectors.addPlacedNotices(collector)
            end
        end
    end
end

function OrchardCollectors.showPlacedNotice(collector)
    OrchardCollectors.shownNotices[collector] = true
end

function OrchardCollectors.getGroupName(name, count)
    if count > 1 then
        return string.format(g_i18n:getText("fruitOrchard_info_orchardGroup"), name, count)
    end

    return name
end

function OrchardCollectors.groupEntries(entries, getTarget)
    local groups, byKey = {}, {}
    for _, entry in ipairs(entries) do
        local name = tostring(entry.placeable:getName())
        local target = getTarget(entry)
        local key = name .. "|" .. tostring(target)
        local group = byKey[key]
        if group == nil then
            group = { name = name, target = target, count = 0, distance = entry.distance }
            byKey[key] = group
            table.insert(groups, group)
        end
        group.count = group.count + 1
        if entry.distance ~= nil and entry.distance < group.distance then
            group.distance = entry.distance
        end
    end

    return groups
end

function OrchardCollectors.addPlacedNotices(collector)
    local name = collector:getName()
    local linked = {}
    for _, placeable in ipairs(OrchardCollectors.getLinkedOrchards(collector)) do
        table.insert(linked, { placeable = placeable })
    end
    local elsewhere = OrchardCollectors.getServedElsewhere(collector)
    local info = FSBaseMission.INGAME_NOTIFICATION_INFO
    local critical = FSBaseMission.INGAME_NOTIFICATION_CRITICAL
    local noTarget = function() return "" end

    if #linked > 0 then
        local names = {}
        for _, group in ipairs(OrchardCollectors.groupEntries(linked, noTarget)) do
            table.insert(names, OrchardCollectors.getGroupName(group.name, group.count))
        end
        g_currentMission:addIngameNotification(info, string.format(g_i18n:getText("fruitOrchard_notice_collectorLinked"), name, table.concat(names, ", ")))
    elseif #elsewhere > 0 then
        local others, seen = {}, {}
        for _, entry in ipairs(elsewhere) do
            if not seen[entry.collector] then
                seen[entry.collector] = true
                table.insert(others, entry.collector:getName())
            end
        end
        g_currentMission:addIngameNotification(critical, string.format(g_i18n:getText("fruitOrchard_notice_collectorUnused"), name, table.concat(others, ", ")))
    else
        g_currentMission:addIngameNotification(critical, string.format(g_i18n:getText("fruitOrchard_notice_collectorNone"), name, OrchardCollectors.REACH))
    end

    local lines = 0
    if #linked > 0 then
        local groups = OrchardCollectors.groupEntries(elsewhere, function(entry) return entry.collector:getName() end)
        for _, group in ipairs(groups) do
            if lines >= OrchardCollectors.MAX_NOTICE_LINES then
                break
            end
            lines = lines + 1
            local text = string.format(g_i18n:getText("fruitOrchard_notice_collectorElsewhere"), OrchardCollectors.getGroupName(group.name, group.count), group.target)
            g_currentMission:addIngameNotification(info, text)
        end
    end

    for _, group in ipairs(OrchardCollectors.groupEntries(OrchardCollectors.getUnlinkedOrchards(collector), noTarget)) do
        if lines >= OrchardCollectors.MAX_NOTICE_LINES then
            break
        end
        lines = lines + 1
        local text = string.format(g_i18n:getText("fruitOrchard_notice_collectorOutside"), OrchardCollectors.getGroupName(group.name, group.count), math.ceil(group.distance))
        g_currentMission:addIngameNotification(info, text)
    end
end

function OrchardCollectors.getDefaultName(number)
    return string.format("%s %d", g_i18n:getText("fruitOrchard_store_collector"), number)
end

-- Earlier versions stored the default name in the language of the server.
function OrchardCollectors.convertStoredName(collector)
    if collector.nameCustom == nil then
        return
    end

    local base = g_i18n:getText("fruitOrchard_store_collector")
    local pattern = "^" .. base:gsub("%p", "%%%0") .. " (%d+)$"
    local number = tonumber(string.match(collector.nameCustom, pattern))
    if number ~= nil then
        collector.nameCustom = nil
        collector:setCollectorNumber(number)
    end
end

function OrchardCollectors.assignNumber(collector)
    if collector:getCollectorNumber() == nil then
        OrchardCollectors.convertStoredName(collector)
    end
    if collector:getCollectorNumber() ~= nil then
        return
    end

    local used = {}
    local farmId = collector:getOwnerFarmId()
    for other in pairs(OrchardCollectors.collectors) do
        if other ~= collector and not other.isDeleted and other:getOwnerFarmId() == farmId and other:getCollectorNumber() ~= nil then
            used[other:getCollectorNumber()] = true
        end
    end

    local number = 1
    while used[number] do
        number = number + 1
    end
    collector:setCollectorNumber(number)
end

function OrchardCollectors.addTreeInfoLine(box, placeable)
    local collector, distance = OrchardCollectors.getCollector(placeable)
    if collector == nil then
        box:addLine(g_i18n:getText("fruitOrchard_info_collector"), g_i18n:getText("fruitOrchard_info_collectorNone"))
    elseif distance < OrchardCollectors.AT_ORCHARD_DISTANCE then
        local value = string.format(g_i18n:getText("fruitOrchard_info_collectorAt"), collector:getName())
        box:addLine(g_i18n:getText("fruitOrchard_info_collector"), value)
    else
        local value = string.format(g_i18n:getText("fruitOrchard_info_collectorValue"), collector:getName(), math.floor(distance + 0.5))
        box:addLine(g_i18n:getText("fruitOrchard_info_collector"), value)
    end
end

function OrchardCollectors.findNearCollector(x, z)
    local farmId = g_currentMission:getFarmId()
    local reach = OrchardCollectors.INFO_DISTANCE * OrchardCollectors.INFO_DISTANCE
    local best, bestDistance = nil, reach

    for collector in pairs(OrchardCollectors.collectors) do
        if not collector.isDeleted and collector:getOwnerFarmId() == farmId then
            local cx, cz = collector:getCollectorPosition()
            if cx ~= nil then
                local distance = (x - cx) ^ 2 + (z - cz) ^ 2
                if distance < bestDistance then
                    best, bestDistance = collector, distance
                end
            end
        end
    end

    return best
end

function OrchardCollectors.fillCollectorBox(box, collector)
    box:clear()
    box:setTitle(collector:getName())
    box:addLine(g_i18n:getText("fruitOrchard_info_range"), string.format("%d m", OrchardCollectors.REACH))

    local count = OrchardCollectors.binCount
    if count == nil or count.collector ~= collector or g_time > count.time then
        count = { collector = collector, time = g_time + OrchardCollectors.BIN_COUNT_INTERVAL,
                  value = #collector:getCollectorBins(OrchardHarvest.collectBins()) }
        OrchardCollectors.binCount = count
    end
    box:addLine(g_i18n:getText("fruitOrchard_info_bins"), tostring(count.value))

    local linked = OrchardCollectors.getLinkedOrchards(collector)
    if #linked == 0 then
        box:addLine(g_i18n:getText("fruitOrchard_info_orchards"), g_i18n:getText("fruitOrchard_info_collectorNone"), true)
    end

    local groups = OrchardCollectors.groupOrchards(linked)
    local rest = nil
    for index, group in ipairs(groups) do
        if index <= OrchardCollectors.MAX_INFO_GROUPS then
            local name = group.name
            if group.count > 1 then
                name = string.format(g_i18n:getText("fruitOrchard_info_orchardGroup"), group.name, group.count)
            end
            box:addLine(name, string.format(g_i18n:getText("fruitOrchard_info_orchardValue"), group.trees, math.floor(group.liters + 0.5)))
        else
            rest = rest or { count = 0, trees = 0, liters = 0 }
            rest.count = rest.count + group.count
            rest.trees = rest.trees + group.trees
            rest.liters = rest.liters + group.liters
        end
    end
    if rest ~= nil then
        box:addLine(string.format(g_i18n:getText("fruitOrchard_info_moreOrchards"), rest.count),
            string.format(g_i18n:getText("fruitOrchard_info_orchardValue"), rest.trees, math.floor(rest.liters + 0.5)))
    end

    box:showNextFrame()
end

function OrchardCollectors.groupOrchards(orchards)
    local byName = {}
    local groups = {}
    for _, placeable in ipairs(orchards) do
        local name = tostring(placeable:getName())
        local group = byName[name]
        if group == nil then
            group = { name = name, count = 0, trees = 0, liters = 0 }
            byName[name] = group
            table.insert(groups, group)
        end
        group.count = group.count + 1
        group.trees = group.trees + placeable:getNumStandingOrchardTrees()
        for _, tree in ipairs(placeable:getOrchardTrees()) do
            if not tree.isFelled then
                group.liters = group.liters + tree.remaining
            end
        end
    end
    table.sort(groups, function(a, b) return a.trees > b.trees end)

    return groups
end

function OrchardCollectors.reset()
    OrchardCollectors.collectors = {}
    OrchardCollectors.links = {}
    OrchardCollectors.pendingNotices = {}
    OrchardCollectors.shownNotices = {}
    OrchardCollectors.binCount = nil
    OrchardCollectors.version = 0
    OrchardCollectors.nextOrder = 1
end
