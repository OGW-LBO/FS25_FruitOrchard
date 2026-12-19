OrchardCalendar = {}

OrchardCalendar.NUM_PERIODS = 12
OrchardCalendar.FIRST_YIELD_AGE = 0
OrchardCalendar.FULL_YIELD_AGE = 12
OrchardCalendar.YIELD_BY_YEAR = { 0.3, 0.7 }
OrchardCalendar.FULL_SIZE_AGE = 36
OrchardCalendar.MIN_SCALE = 0.6

OrchardCalendar.LEAVES_NONE = 0
OrchardCalendar.LEAVES_GREEN_SPARSE = 1
OrchardCalendar.LEAVES_GREEN = 2
OrchardCalendar.LEAVES_AUTUMN = 3
OrchardCalendar.LEAVES_AUTUMN_SPARSE = 4

-- Period 1 is March, period 12 is February.
OrchardCalendar.LEAVES_BY_PERIOD = {
    OrchardCalendar.LEAVES_GREEN_SPARSE,
    OrchardCalendar.LEAVES_GREEN,
    OrchardCalendar.LEAVES_GREEN,
    OrchardCalendar.LEAVES_GREEN,
    OrchardCalendar.LEAVES_GREEN,
    OrchardCalendar.LEAVES_GREEN,
    OrchardCalendar.LEAVES_GREEN,
    OrchardCalendar.LEAVES_AUTUMN,
    OrchardCalendar.LEAVES_AUTUMN_SPARSE,
    OrchardCalendar.LEAVES_NONE,
    OrchardCalendar.LEAVES_NONE,
    OrchardCalendar.LEAVES_NONE
}

function OrchardCalendar.parsePeriods(text)
    local periods = {}
    if text == nil then
        return periods
    end

    for _, value in ipairs(string.split(text, " ")) do
        local period = tonumber(value)
        if period ~= nil and period >= 1 and period <= OrchardCalendar.NUM_PERIODS then
            periods[period] = true
        end
    end

    return periods
end

function OrchardCalendar.getCurrentPeriod()
    if FruitOrchard.previewPeriod ~= nil then
        return FruitOrchard.previewPeriod
    end

    if OrchardTestHarvest.period ~= nil then
        return OrchardTestHarvest.period
    end

    local environment = g_currentMission ~= nil and g_currentMission.environment or nil
    if environment == nil or environment.currentPeriod == nil then
        return nil
    end

    return environment.currentPeriod
end

function OrchardCalendar.getYieldFactor(age)
    if age < OrchardCalendar.FIRST_YIELD_AGE then
        return 0
    end

    local year = math.floor(age / OrchardCalendar.NUM_PERIODS) + 1
    return OrchardCalendar.YIELD_BY_YEAR[year] or 1
end

function OrchardCalendar.getScale(age)
    local growth = math.min(age / OrchardCalendar.FULL_SIZE_AGE, 1)
    return OrchardCalendar.MIN_SCALE + (1 - OrchardCalendar.MIN_SCALE) * growth
end

function OrchardCalendar.getVisualState(fruit, period, age)
    local isBearing = OrchardCalendar.getYieldFactor(age) > 0

    return {
        leaves = OrchardCalendar.LEAVES_BY_PERIOD[period] or OrchardCalendar.LEAVES_GREEN,
        blossoms = isBearing and fruit.blossomPeriods[period] == true,
        youngFruits = isBearing and fruit.youngFruitPeriods[period] == true,
        ripeFruits = isBearing and fruit.ripePeriods[period] == true,
        scale = OrchardCalendar.getScale(age)
    }
end

function OrchardCalendar.getIsRipe(fruit, period, age)
    return OrchardCalendar.getYieldFactor(age) > 0 and fruit.ripePeriods[period] == true
end
