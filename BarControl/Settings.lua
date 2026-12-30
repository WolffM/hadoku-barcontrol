-- Bar Control's page under Options > AddOns: one dropdown per rule, and a row
-- per form with its page and the weapons it puts on. Its Macros page has a
-- dropdown per macro for the form it is for.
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
local registerMacros -- the Macros page, below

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
    registerMacros()
end

-- The Macros page ---------------------------------------------------------------

local MACRO_DROPDOWN_X = 260
local MACRO_DROPDOWN_WIDTH = 220
local macroPanel, macroBody, macroKeys
local macroRows = {}
local spellSetRows = {}

-- The weapons for damage or healing spells, as a form's row has them.
local function spellSetRow(key, y)
    local row = CreateFrame("Frame", nil, macroPanel)
    row:SetSize(CLEAR_X + CLEAR_WIDTH, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -y)
    row.label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.label:SetPoint("LEFT", LABEL_X, 0)
    row.label:SetText(ns.SPELL_SETS[key])
    row.spellSet = key
    row.weapons = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.weapons:SetPoint("LEFT", WEAPONS_X - 182, 0)
    row.weapons:SetWidth(WEAPONS_WIDTH + 182)
    row.weapons:SetJustifyH("LEFT")
    row.weapons:SetWordWrap(false)
    row.showWeapons = function()
        row.weapons:SetText(ns.WeaponsText(ns.db.weapons[key]) or "No form's weapons")
    end
    row.save = button(row, "Use equipped", SAVE_X, SAVE_WIDTH, function()
        ns.SaveWeapons(key)
        row.showWeapons()
    end)
    row.clear = button(row, "Clear", CLEAR_X, CLEAR_WIDTH, function()
        ns.ClearWeapons(key)
        row.showWeapons()
    end)
    spellSetRows[#spellSetRows + 1] = row
end

local function macroRow(index)
    local row = macroRows[index]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, macroBody)
    row:SetSize(MACRO_DROPDOWN_X + MACRO_DROPDOWN_WIDTH, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    row.label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.label:SetPoint("LEFT", LABEL_X, 0)
    row.label:SetWidth(MACRO_DROPDOWN_X - LABEL_X - 8)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)
    row.build = function(_, root)
        local name = row.macro
        local function choice(label, value)
            root:CreateRadio(label, function()
                return ns.db.macros[name] == value
            end, function()
                ns.SetMacroForm(name, value)
            end)
        end
        choice("Found: " .. ns.MacroFormText(row.state.found, "set"), nil)
        choice("No form", 0)
        for form = 1, GetNumShapeshiftForms() do
            choice(ns.FormName(form), form)
        end
        for _, key in ipairs(ns.SPELL_SET_ORDER) do
            choice(ns.SPELL_SETS[key], key)
        end
        choice("Keep weapons out", false)
    end
    row.dropdown = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
    row.dropdown:SetWidth(MACRO_DROPDOWN_WIDTH)
    row.dropdown:SetPoint("LEFT", MACRO_DROPDOWN_X, 0)
    macroRows[index] = row
    return row
end

local function refreshMacros()
    local macros = ns.Macros()
    for index, macro in ipairs(macros) do
        local row = macroRow(index)
        row.macro = macro.name
        -- What it would be with nothing chosen: the form it casts, if any.
        local saved = ns.db.macros[macro.name]
        ns.db.macros[macro.name] = nil
        row.state = { found = (ns.MacroForm(macro.name, macro.body)) }
        ns.db.macros[macro.name] = saved
        row.label:SetText(macro.name)
        row.dropdown:SetupMenu(row.build)
        row:Show()
    end
    for index = #macros + 1, #macroRows do
        macroRows[index]:Hide()
    end
    macroBody:SetHeight(math.max(1, #macros * ROW_HEIGHT))
    for _, row in ipairs(spellSetRows) do
        row.showWeapons()
    end
    local keys = ns.KeysApplied()
    macroKeys:SetText("Form keys: " .. (#keys > 0 and table.concat(keys, ", ")
        or "the game's own (no form has weapons)"))
end

function registerMacros()
    macroPanel = CreateFrame("Frame")
    local title = macroPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", LABEL_X, -16)
    title:SetText("Macros")
    local intro = macroPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    intro:SetPoint("TOPLEFT", LABEL_X, -46)
    intro:SetWidth(600)
    intro:SetJustifyH("LEFT")
    intro:SetText("Each macro gets the weapons of the form it is for, so it swaps them in combat"
        .. " too. Rewritten at every login and /reload. Damage and healing spells can have"
        .. " weapons of their own.")
    macroKeys = macroPanel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    macroKeys:SetPoint("TOPLEFT", LABEL_X, -70)
    macroKeys:SetWidth(600)
    macroKeys:SetJustifyH("LEFT")

    spellSetRow("damage", 92)
    spellSetRow("healing", 92 + ROW_HEIGHT)

    local scroll = CreateFrame("ScrollFrame", nil, macroPanel, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -(100 + 2 * ROW_HEIGHT))
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    macroBody = CreateFrame("Frame", nil, scroll)
    macroBody:SetSize(MACRO_DROPDOWN_X + MACRO_DROPDOWN_WIDTH, 1)
    scroll:SetScrollChild(macroBody)

    macroPanel:SetScript("OnShow", refreshMacros)
    Settings.RegisterCanvasLayoutSubcategory(category, macroPanel, "Macros")
end

function ns.OpenSettings()
    Settings.OpenToCategory(category:GetID())
end
