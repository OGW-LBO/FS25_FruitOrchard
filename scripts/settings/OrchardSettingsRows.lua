OrchardSettingsRows = {}

OrchardSettingsRows.MAX_ATTEMPTS = 60

OrchardSettingsRows.numAttempts = 0
OrchardSettingsRows.header = nil
OrchardSettingsRows.row = nil
OrchardSettingsRows.isHooked = false
OrchardSettingsRows.loggedState = nil
OrchardSettingsRows.canEdit = nil

local function getTexts()
    local texts = {}
    for index, key in ipairs(OrchardSettings.YIELD_TEXTS) do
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

local function createRow(page, layout)
    local box = page.multiVolumeVoiceBox:clone(layout)
    assignFocusIds(box)
    box.id = "fruitOrchard_yieldBox"

    local option, title = box.elements[1], box.elements[2]
    option.id = "fruitOrchard_yield"
    option.target = OrchardSettingsRows
    option.onClickCallback = function(_, state)
        Logging.info("FruitOrchard: yield row clicked, new state %s", tostring(state))
        OrchardSettings.requestChange(state)
    end
    option:setTexts(getTexts())
    option.elements[1]:setText(g_i18n:getText("fruitOrchard_setting_yield_tooltip"))
    title:setText(g_i18n:getText("fruitOrchard_setting_yield_title"))

    table.insert(page.controlsList, box)
    return { box = box, option = option }
end

local function updateRowColor()
    local row = OrchardSettingsRows.row
    if row ~= nil then
        row.box:setImageColor(nil, unpack(InGameMenuSettingsFrame.COLOR_ALTERNATING[true]))
    end
end

local function registerFocus()
    local row = OrchardSettingsRows.row
    local data = FocusManager.currentFocusData
    if row ~= nil and data ~= nil and data.idToElementMapping ~= nil
            and data.idToElementMapping[row.box.focusId] == nil then
        FocusManager:loadElementFromCustomValues(row.box, nil, nil, false, false)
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
    OrchardSettingsRows.logState(canEdit)
end

function OrchardSettingsRows.logState(canEdit)
    local row = OrchardSettingsRows.row
    local parent = row.box.parent
    local isAttached = false
    if parent ~= nil and parent.elements ~= nil then
        for _, element in ipairs(parent.elements) do
            if element == row.box then
                isAttached = true
                break
            end
        end
    end

    local state = string.format("can edit %s, server %s, admin %s, level %d, row in menu %s, disabled %s",
        tostring(canEdit), tostring(OrchardSettings.getIsServer()), tostring(g_currentMission ~= nil and g_currentMission.isMasterUser == true),
        OrchardSettings.yieldLevel, tostring(isAttached), tostring(row.option.disabled))
    if state ~= OrchardSettingsRows.loggedState then
        OrchardSettingsRows.loggedState = state
        Logging.info("FruitOrchard: yield row %s", state)
    end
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
    OrchardSettingsRows.row = createRow(page, layout)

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
        if OrchardSettings.getCanEdit() ~= OrchardSettingsRows.canEdit then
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
