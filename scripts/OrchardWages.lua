OrchardWages = {}

OrchardWages.PRICE_PER_LITER = 0.15
OrchardWages.MIN_BOOKING = 20

OrchardWages.pending = {}

function OrchardWages.addPicked(farmId, liters)
    if g_currentMission == nil or not g_currentMission:getIsServer() or farmId == nil or liters <= 0 then
        return
    end

    local amount = (OrchardWages.pending[farmId] or 0) + liters * OrchardWages.PRICE_PER_LITER
    if amount >= OrchardWages.MIN_BOOKING then
        g_currentMission:addMoney(-amount, farmId, MoneyType.AI, true)
        amount = 0
    end

    OrchardWages.pending[farmId] = amount
end

function OrchardWages.flush()
    if g_currentMission == nil or not g_currentMission:getIsServer() then
        return
    end

    for farmId, amount in pairs(OrchardWages.pending) do
        if amount > 0 then
            g_currentMission:addMoney(-amount, farmId, MoneyType.AI, true)
        end
    end

    OrchardWages.pending = {}
end

function OrchardWages.reset()
    OrchardWages.pending = {}
end
