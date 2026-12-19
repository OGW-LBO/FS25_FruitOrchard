OrchardBees = {}

OrchardBees.MAX_BONUS = 0.1
OrchardBees.CACHE_TIME = 5000

function OrchardBees.getInfluence(tree)
    local mission = g_currentMission
    local beehiveSystem = mission ~= nil and mission.beehiveSystem or nil
    if beehiveSystem == nil or beehiveSystem.getBeehiveInfluenceFactorAt == nil or tree.node == nil or tree.isFelled then
        return 0
    end

    if tree.beeInfluence ~= nil and tree.beeInfluenceTime ~= nil and g_time - tree.beeInfluenceTime < OrchardBees.CACHE_TIME then
        return tree.beeInfluence
    end

    local x, _, z = getWorldTranslation(tree.node)
    tree.beeInfluence = math.clamp(beehiveSystem:getBeehiveInfluenceFactorAt(x, z), 0, 1)
    tree.beeInfluenceTime = g_time

    return tree.beeInfluence
end

function OrchardBees.getYieldFactor(tree)
    return 1 + OrchardBees.MAX_BONUS * OrchardBees.getInfluence(tree)
end

function OrchardBees.getBonusPercent(tree)
    return math.floor(OrchardBees.MAX_BONUS * OrchardBees.getInfluence(tree) * 100 + 0.5)
end
