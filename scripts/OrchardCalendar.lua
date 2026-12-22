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
    if OrchardTestHarvest.period ~= nil then
        return OrchardTestHarvest.period
    end

    local environment = g_currentMission ~= nil and g_currentMission.environment or nil
    if environment == nil or environment.currentPeriod == nil then
        return nil
    end

    return environment.currentPeriod
end

function OrchardCalendar.getVisualPeriod()
    if FruitOrchard.previewPeriod ~= nil then
        return FruitOrchard.previewPeriod
    end

    return OrchardCalendar.getCurrentPeriod()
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

-- Until the variety has flowered, its new foliage stays light: from the first green period up to and
-- including its blossom period, without full summer leaves in between.
function OrchardCalendar.getHasSpringFoliage(fruit, period)
    if period == nil then
        return false
    end

    for nextPeriod = period, OrchardCalendar.NUM_PERIODS do
        if OrchardCalendar.LEAVES_BY_PERIOD[nextPeriod] ~= OrchardCalendar.LEAVES_GREEN then
            return false
        end
        if fruit.blossomPeriods[nextPeriod] == true then
            return true
        end
    end

    return false
end

function OrchardCalendar.getVisualState(fruit, period, age)
    local isBearing = OrchardCalendar.getYieldFactor(age) > 0
    local leaves = OrchardCalendar.LEAVES_BY_PERIOD[period] or OrchardCalendar.LEAVES_GREEN
    if leaves == OrchardCalendar.LEAVES_GREEN and OrchardCalendar.getHasSpringFoliage(fruit, period) then
        leaves = OrchardCalendar.LEAVES_GREEN_SPARSE
    end

    return {
        leaves = leaves,
        blossoms = isBearing and fruit.blossomPeriods[period] == true,
        youngFruits = isBearing and fruit.youngFruitPeriods[period] == true,
        ripeFruits = isBearing and fruit.ripePeriods[period] == true,
        scale = OrchardCalendar.getScale(age)
    }
end

function OrchardCalendar.getIsRipe(fruit, period, age)
    return OrchardCalendar.getYieldFactor(age) > 0 and fruit.ripePeriods[period] == true
end
