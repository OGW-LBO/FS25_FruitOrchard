OrchardAging = {}

OrchardAging.MAX_MONTHS = 120

function OrchardAging.sanitizeMonths(months)
    months = math.floor(tonumber(months) or 0)
    if months < 1 or months > OrchardAging.MAX_MONTHS then
        return nil
    end

    return months
end

function OrchardAging.apply(months)
    months = OrchardAging.sanitizeMonths(months)
    if months == nil then
        return
    end

    for placeable in pairs(FruitOrchard.orchards) do
        for _, tree in ipairs(placeable:getOrchardTrees()) do
            tree.age = math.min(tree.age + months, OrchardTreeState.MAX_AGE)
        end
        placeable:updateOrchardVisuals()
    end
end

function OrchardAging.applyOnServer(months)
    OrchardAging.apply(months)

    if g_server ~= nil then
        g_server:broadcastEvent(OrchardAgeEvent.newApply(months), false)
    end
end

function OrchardAging.request(months)
    months = OrchardAging.sanitizeMonths(months)
    if months == nil then
        return string.format("Usage: orchardAddAge <1-%d>, number of months all orchard trees grow older", OrchardAging.MAX_MONTHS)
    end

    if g_currentMission ~= nil and g_currentMission:getIsServer() then
        OrchardAging.applyOnServer(months)
        return string.format("All orchard trees are %d months older", months)
    end

    if g_currentMission == nil or g_currentMission.isMasterUser ~= true then
        return "orchardAddAge needs admin rights on this server"
    end

    if g_client == nil then
        return "No server connection"
    end

    g_client:getServerConnection():sendEvent(OrchardAgeEvent.newRequest(months))
    return string.format("Requested %d months of growth from the server", months)
end
