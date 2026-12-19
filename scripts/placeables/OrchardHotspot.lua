OrchardHotspot = {}

OrchardHotspot.TELEPORT_KEY = "placeable.hotspots.hotspot(0)#teleportNode"

function OrchardHotspot.loadTeleportNode(placeable)
    if placeable.spec_hotspots == nil or placeable.xmlFile == nil then
        return nil
    end

    return placeable.xmlFile:getValue(OrchardHotspot.TELEPORT_KEY, nil, placeable.components, placeable.i3dMappings)
end

function OrchardHotspot.placeTeleportOnTerrain(placeable, teleportNode)
    local hotspots = placeable.spec_hotspots ~= nil and placeable.spec_hotspots.mapHotspots or nil
    if teleportNode == nil or hotspots == nil or g_terrainNode == nil or g_terrainNode == 0 then
        return
    end

    local x, _, z = getWorldTranslation(teleportNode)
    local y = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z)
    for _, hotspot in ipairs(hotspots) do
        hotspot:setTeleportWorldPosition(x, y, z)
    end
end
