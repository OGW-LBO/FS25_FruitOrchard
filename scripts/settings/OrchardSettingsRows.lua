OrchardSettingsRows = {}

OrchardSettingsRows.MAX_ATTEMPTS = 60

OrchardSettingsRows.numAttempts = 0
OrchardSettingsRows.header = nil
OrchardSettingsRows.row = nil
OrchardSettingsRows.helpersRow = nil
OrchardSettingsRows.helpersFarmId = nil
OrchardSettingsRows.isHooked = false
OrchardSettingsRows.canEdit = nil

local function getTexts(keys)
    local texts = {}
    for index, key in ipairs(keys) do
        texts[index] = g_i18n:getText(key)
    end
    return texts
end

local function assignFocusIds(element)
    element.focusId = FocusManager:serveAutoFocusId()
    for _, child in ipairs(element.elements) do
        assignFocusIds(child)
    end
end

local function createHeader(page, layout)
    for _, element in ipairs(layout.elements) do
        if element.name == "sectionHeader" then
            local header = element:clone(layout)
            header.focusId = FocusManager:serveAutoFocusId()
            table.insert(page.controlsList, header)
            return header
        end
    end
    return nil
end

local function createRow(page, layout, name, textKeys, onClick)
    local box = page.multiVolumeVoiceBox:clone(layout)
    assignFocusIds(box)
    box.id = "fruitOrchard_" .. name .. "Box"

    local option, title = box.elements[1], box.elements[2]
    option.id = "fruitOrchard_" .. name
    option.target = OrchardSettingsRows
    option.onClickCallback = function(_, state)
        onClick(state)
    end
    option:setTexts(getTexts(textKeys))
    option.elements[1]:setText(g_i18n:getText("fruitOrchard_setting_" .. name .. "_tooltip"))
    title:setText(g_i18n:getText("fruitOrchard_setting_" .. name .. "_title"))

    table.insert(page.controlsList, box)
    return { box = box, option = option }
end

local function getRows()
    return { OrchardSettingsRows.row, OrchardSettingsRows.helpersRow }
end

local function updateRowColor()
    for index, row in ipairs(getRows()) do
        row.box:setImageColor(nil, unpack(InGameMenuSettingsFrame.COLOR_ALTERNATING[index % 2 == 1]))
    end
end

local function registerFocus()
    local data = FocusManager.currentFocusData
    if data == nil or data.idToElementMapping == nil then
        return
    end

    for _, row in ipairs(getRows()) do
        if data.idToElementMapping[row.box.focusId] == nil then
            FocusManager:loadElementFromCustomValues(row.box, nil, nil, false, false)
        end
    end
end

function OrchardSettingsRows.refresh()
    local row = OrchardSettingsRows.row
    if row == nil then
        return
    end

    local canEdit = OrchardSettings.getCanEdit()
    OrchardSettingsRows.canEdit = canEdit
    row.option:setState(OrchardSettings.yieldLevel)
    row.option:setDisabled(not canEdit)
    row.option:setCanChangeState(canEdit)
    OrchardSettingsRows.refreshHelpers()
end

function OrchardSettingsRows.refreshHelpers()
    local row = OrchardSettingsRows.helpersRow
    if row == nil then
        return
    end

    local farmId = OrchardHelpers.getLocalFarmId()
    local canEdit = OrchardHelpers.getCanEdit()
    OrchardSettingsRows.helpersFarmId = farmId
    row.option:setState(OrchardHelpers.getState(farmId))
    row.option:setDisabled(not canEdit)
    row.option:setCanChangeState(canEdit)
end

function OrchardSettingsRows.create()
    local menu = g_gui.screenControllers[InGameMenu]
    local page = menu ~= nil and menu.pageSettings or nil
    local layout = page ~= nil and page.generalSettingsLayout or nil
    if layout == nil or page.multiVolumeVoiceBox == nil then
        return false
    end

    OrchardSettingsRows.name = page.name
    OrchardSettingsRows.header = createHeader(page, layout)
    if OrchardSettingsRows.header == nil then
        return false
    end

    OrchardSettingsRows.header:setText(g_i18n:getText("fruitOrchard_setting_section"))
    OrchardSettingsRows.row = createRow(page, layout, "yield", OrchardSettings.YIELD_TEXTS, OrchardSettings.requestChange)
    OrchardSettingsRows.helpersRow = createRow(page, layout, "helpers", OrchardHelpers.TEXTS, OrchardHelpers.requestChange)

    updateRowColor()
    layout:invalidateLayout()
    OrchardSettingsRows.refresh()

    if not OrchardSettingsRows.isHooked then
        OrchardSettingsRows.isHooked = true
        FocusManager.setGui = Utils.appendedFunction(FocusManager.setGui, registerFocus)
        InGameMenuSettingsFrame.onFrameOpen = Utils.appendedFunction(InGameMenuSettingsFrame.onFrameOpen, function()
            updateRowColor()
            OrchardSettingsRows.refresh()
        end)
    end

    return true
end

function OrchardSettingsRows.update()
    if g_dedicatedServer ~= nil then
        return
    end

    if OrchardSettingsRows.header ~= nil then
        if OrchardSettings.getCanEdit() ~= OrchardSettingsRows.canEdit
            or OrchardHelpers.getLocalFarmId() ~= OrchardSettingsRows.helpersFarmId then
            OrchardSettingsRows.refresh()
        end
        return
    end

    if OrchardSettingsRows.numAttempts >= OrchardSettingsRows.MAX_ATTEMPTS then
        return
    end

    OrchardSettingsRows.numAttempts = OrchardSettingsRows.numAttempts + 1
    if not OrchardSettingsRows.create() and OrchardSettingsRows.numAttempts == OrchardSettingsRows.MAX_ATTEMPTS then
        Logging.warning("FruitOrchard: the settings could not be added to the menu")
    end
end
