OrchardRangeMarkers = {}

OrchardRangeMarkers.FILENAME = "placeables/collector/rangeMarker.i3d"
OrchardRangeMarkers.SPACING = 4
OrchardRangeMarkers.MIN_COUNT = 24
OrchardRangeMarkers.MOD_DIRECTORY = g_currentModDirectory
OrchardRangeMarkers.loadFailed = false

function OrchardRangeMarkers.getIsPreview(placeable)
    return placeable.isClient
        and placeable.propertyState == PlaceablePropertyState.CONSTRUCTION_PREVIEW
        and g_terrainNode ~= nil and g_terrainNode ~= 0
end

function OrchardRangeMarkers.createRing(radius)
    if OrchardRangeMarkers.loadFailed then
        return nil
    end

    local filename = Utils.getFilename(OrchardRangeMarkers.FILENAME, OrchardRangeMarkers.MOD_DIRECTORY)
    local i3dNode, sharedLoadRequestId = g_i3DManager:loadSharedI3DFile(filename, false, false)
    if i3dNode == nil or i3dNode == 0 then
        OrchardRangeMarkers.loadFailed = true
        Logging.warning("FruitOrchard: range marker '%s' could not be loaded, the range circle stays hidden", filename)
        if sharedLoadRequestId ~= nil then
            g_i3DManager:releaseSharedI3DFile(sharedLoadRequestId)
        end
        return nil
    end

    local ring = {
        root = createTransformGroup("orchardRangeRing"),
        nodes = {},
        sharedLoadRequestId = sharedLoadRequestId
    }
    link(getRootNode(), ring.root)

    local template = getChildAt(i3dNode, 0)
    local count = math.max(OrchardRangeMarkers.MIN_COUNT, math.ceil(2 * math.pi * radius / OrchardRangeMarkers.SPACING))
    for index = 1, count do
        local node = clone(template, false, false, false)
        link(ring.root, node)
        ring.nodes[index] = node
    end
    ring.radius = radius
    delete(i3dNode)

    return ring
end

function OrchardRangeMarkers.placeRing(ring, centerX, centerZ)
    if ring == nil or centerX == nil or centerZ == nil then
        return
    end

    local count = #ring.nodes
    for index, node in ipairs(ring.nodes) do
        local angle = 2 * math.pi * (index - 1) / count
        local x = centerX + ring.radius * math.cos(angle)
        local z = centerZ + ring.radius * math.sin(angle)
        local y = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z)
        setWorldTranslation(node, x, y, z)
        setWorldRotation(node, 0, -angle, 0)
    end
end

function OrchardRangeMarkers.removeRing(ring)
    if ring == nil then
        return
    end

    if ring.root ~= nil and entityExists(ring.root) then
        delete(ring.root)
    end
    if ring.sharedLoadRequestId ~= nil then
        g_i3DManager:releaseSharedI3DFile(ring.sharedLoadRequestId)
    end
    ring.root = nil
    ring.nodes = nil
    ring.sharedLoadRequestId = nil
end

function OrchardRangeMarkers.createCollectorRings(farmId, radius)
    local rings = {}
    for collector in pairs(OrchardCollectors.collectors) do
        if collector:getOwnerFarmId() == farmId then
            local x, z = collector:getCollectorPosition()
            if x ~= nil then
                local ring = OrchardRangeMarkers.createRing(radius)
                if ring == nil then
                    break
                end
                OrchardRangeMarkers.placeRing(ring, x, z)
                table.insert(rings, ring)
            end
        end
    end

    return rings
end

function OrchardRangeMarkers.removeRings(rings)
    if rings == nil then
        return
    end

    for _, ring in ipairs(rings) do
        OrchardRangeMarkers.removeRing(ring)
    end
end
