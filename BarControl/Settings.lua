-- Bar Control's page under Options > AddOns: one dropdown per rule.
local _, ns = ...

local ROW_HEIGHT = 30
local LABEL_X = 16
local DROPDOWN_X = 300
local DROPDOWN_WIDTH = 190

local panel, category
local formRows = {}
local formsTop       -- y of the first form row

local function pageLabel(page)
    return "Page " .. page
end

-- A label with a dropdown of "nothing" plus every page. get() returns the
-- page or nil; set(page) stores it.
local function createRow(nothingLabel, get, set)
    local row = CreateFrame("Frame", nil, panel)
    row:SetSize(DROPDOWN_X + DROPDOWN_WIDTH, ROW_HEIGHT)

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
    row.dropdown:SetWidth(DROPDOWN_WIDTH)
    row.dropdown:SetPoint("LEFT", DROPDOWN_X, 0)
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

local function formRow(index)
    local row = formRows[index]
    if not row then
        row = createRow("Same as any form change", function()
            return ns.db.forms[index]
        end, function(page)
            ns.db.forms[index] = page
        end)
        placeRow(row, formsTop + index * ROW_HEIGHT)
        formRows[index] = row
    end
    return row
end

-- Forms come and go with talents and level, and the rules can change from
-- chat, so every dropdown is set up again each time the page is shown.
local function refresh()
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
                row.label:SetText("Entering " .. (index == 0 and name or name:lower()))
                row.dropdown:SetupMenu(row.build)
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

    local y = 78
    heading("When this happens", y)
    y = y + 26
    for _, trigger in ipairs(ns.TRIGGERS) do
        local key = trigger.key
        local row = createRow("Do nothing", function()
            return ns.db.rules[key]
        end, function(page)
            ns.db.rules[key] = page
        end)
        row.label:SetText(trigger.text:sub(1, 1):upper() .. trigger.text:sub(2))
        placeRow(row, y)
        panel.rows[#panel.rows + 1] = row
        y = y + ROW_HEIGHT
    end

    y = y + 12
    heading("One form in particular", y)
    formsTop = y + 26

    panel:SetScript("OnShow", refresh)

    category = Settings.RegisterCanvasLayoutCategory(panel, "Bar Control")
    Settings.RegisterAddOnCategory(category)
end

function ns.OpenSettings()
    Settings.OpenToCategory(category:GetID())
end
