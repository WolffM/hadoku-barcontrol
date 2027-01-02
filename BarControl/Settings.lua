-- Bar Control's page under Options > AddOns: one dropdown per rule, and a row
-- per form with its page and the weapons it puts on.
local _, ns = ...

local ROW_HEIGHT = 30
local LABEL_X = 16
local DROPDOWN_X = 300
local DROPDOWN_WIDTH = 190
-- A form's row is narrower in each part: the canvas is about 680 wide.
local FORM_DROPDOWN_X = 180
local FORM_DROPDOWN_WIDTH = 170
local WEAPONS_X = 362
local WEAPONS_WIDTH = 130
local SAVE_X = 495
local SAVE_WIDTH = 95
local CLEAR_X = 593
local CLEAR_WIDTH = 50

local panel, category
local formRows = {}
local formsTop       -- y of the first form row

local function pageLabel(page)
    return "Page " .. page
end

-- A label with a dropdown of "nothing" plus every page. get() returns the
-- page or nil; set(page) stores it.
local function createRow(nothingLabel, get, set, x, width)
    x, width = x or DROPDOWN_X, width or DROPDOWN_WIDTH
    local row = CreateFrame("Frame", nil, panel)
    row:SetSize(x + width, ROW_HEIGHT)

    row.label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.label:SetPoint("LEFT", LABEL_X, 0)

    row.build = function(_, root)
        root:CreateRadio(nothingLabel, function()
            return get() == nil
        end, function()
            set(nil)
        end)
        for page = 1, ns.MAX_PAGE do
            root:CreateRadio(pageLabel(page), function()
                return get() == page
            end, function()
                set(page)
            end)
        end
    end

    row.dropdown = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
    row.dropdown:SetWidth(width)
    row.dropdown:SetPoint("LEFT", x, 0)
    row.dropdown:SetupMenu(row.build)
    return row
end

local function placeRow(row, y)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -y)
end

local function heading(text, y)
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
    title:SetPoint("TOPLEFT", LABEL_X, -y)
    title:SetText(text)
end

local function column(text, x, y)
    local label = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    label:SetPoint("TOPLEFT", x, -y)
    label:SetText(text)
end

local function button(row, text, x, width, onClick)
    local b = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetPoint("LEFT", x, 0)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function formRow(index)
    local row = formRows[index]
    if not row then
        row = createRow("Same as any form", function()
            return ns.db.forms[index]
        end, function(page)
            ns.db.forms[index] = page
            ns.PagesChanged()
        end, FORM_DROPDOWN_X, FORM_DROPDOWN_WIDTH)
        row:SetSize(CLEAR_X + CLEAR_WIDTH, ROW_HEIGHT)
        row.weapons = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.weapons:SetPoint("LEFT", WEAPONS_X, 0)
        row.weapons:SetWidth(WEAPONS_WIDTH)
        row.weapons:SetJustifyH("LEFT")
        row.weapons:SetWordWrap(false)
        row.showWeapons = function()
            row.weapons:SetText(ns.WeaponsText(ns.db.weapons[index]) or "Leave as they are")
        end
        row.save = button(row, "Use equipped", SAVE_X, SAVE_WIDTH, function()
            ns.SaveWeapons(index)
            row.showWeapons()
        end)
        row.clear = button(row, "Clear", CLEAR_X, CLEAR_WIDTH, function()
            ns.ClearWeapons(index)
            row.showWeapons()
        end)
        placeRow(row, formsTop + index * ROW_HEIGHT)
        formRows[index] = row
    end
    return row
end

-- Forms come and go with talents and level, and the rules can change from
-- chat, so every row is set up again each time the page is shown.
local function refresh()
    panel.mute:SetChecked(not ns.db.drawSound)
    for _, row in ipairs(panel.rows) do
        row.dropdown:SetupMenu(row.build)
    end
    local count = GetNumShapeshiftForms()
    for index = 0, math.max(count, #formRows) do
        local row = index <= count and formRow(index) or formRows[index]
        if row then
            row:SetShown(index <= count)
            if index <= count then
                local name = ns.FormName(index)
                row.label:SetText(index == 0 and "No form" or name)
                row.dropdown:SetupMenu(row.build)
                row.showWeapons()
            end
        end
    end
end

function ns.RegisterSettings()
    panel = CreateFrame("Frame")
    panel.rows = {}

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", LABEL_X, -16)
    title:SetText("Bar Control")

    local intro = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    intro:SetPoint("TOPLEFT", LABEL_X, -46)
    intro:SetText("Choose the action bar page to switch to when each thing happens. Saved per character.")

    local mute = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    mute:SetPoint("TOPLEFT", 400, -72)
    mute.Text:SetText("Mute the weapon draw sound")
    mute:SetScript("OnClick", function(self)
        ns.SetDrawSound(not self:GetChecked())
    end)
    panel.mute = mute

    local y = 78
    heading("When this happens", y)
    y = y + 26
    for _, trigger in ipairs(ns.TRIGGERS) do
        local key = trigger.key
        local row = createRow("Do nothing", function()
            return ns.db.rules[key]
        end, function(page)
            ns.db.rules[key] = page
            ns.PagesChanged()
        end)
        row.label:SetText(trigger.text:sub(1, 1):upper() .. trigger.text:sub(2))
        placeRow(row, y)
        panel.rows[#panel.rows + 1] = row
        y = y + ROW_HEIGHT
    end

    y = y + 12
    heading("One form in particular", y)
    column("Page", FORM_DROPDOWN_X, y + 26)
    column("Weapons it puts on", WEAPONS_X, y + 26)
    formsTop = y + 42

    panel:SetScript("OnShow", refresh)

    category = Settings.RegisterCanvasLayoutCategory(panel, "Bar Control")
    Settings.RegisterAddOnCategory(category)
end

function ns.OpenSettings()
    Settings.OpenToCategory(category:GetID())
end
