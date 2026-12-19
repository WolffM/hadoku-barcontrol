-- Bar Control: rules that put the main action bar on a chosen page when
-- something happens. Rules are saved per character; /bc opens the settings
-- page (Settings.lua) and the other /bc commands edit them from chat.
local ADDON, ns = ...

local MAX_PAGE = NUM_ACTIONBAR_PAGES or 6
local PREFIX = "|cff7fd4ffBar Control|r: "

-- Listed in this order by /bc.
local TRIGGERS = {
    { key = "shapeshift", text = "any form or stance change" },
    { key = "combat",     text = "entering combat" },
    { key = "nocombat",   text = "leaving combat" },
    { key = "mount",      text = "mounting" },
    { key = "dismount",   text = "dismounting" },
    { key = "stealth",    text = "entering stealth" },
    { key = "unstealth",  text = "leaving stealth" },
}
ns.TRIGGERS = TRIGGERS
ns.MAX_PAGE = MAX_PAGE
local TRIGGER_BY_KEY = {}
for _, trigger in ipairs(TRIGGERS) do
    TRIGGER_BY_KEY[trigger.key] = trigger
end

local function defaults()
    -- rules[trigger] = page. forms[index] = page for entering that one form
    -- (0 is no form); a form's own page wins over the "shapeshift" rule.
    return { rules = { shapeshift = 1 }, forms = {} }
end

local db                 -- also ns.db, for the settings page
local last = {}          -- form / mounted / stealthed as last seen
local attempting         -- page of the call in flight, for the blocked check
local pending            -- page to apply once combat ends
local combatBlocked      -- this client refuses page changes in combat
local warnedBlocked

local function say(message)
    print(PREFIX .. message)
end

local function setPage(page)
    if not page or GetActionBarPage() == page then
        return
    end
    if combatBlocked and InCombatLockdown() then
        pending = page
        return
    end
    attempting = page
    ChangeActionBarPage(page)
    attempting = nil
end

local function formName(index)
    if index == 0 then
        return "no form"
    end
    local _, _, _, spellID = GetShapeshiftFormInfo(index)
    local name
    if spellID then
        if C_Spell and C_Spell.GetSpellName then
            name = C_Spell.GetSpellName(spellID)
        elseif GetSpellInfo then
            name = GetSpellInfo(spellID)
        end
    end
    return name or ("form " .. index)
end
ns.FormName = formName

local handlers = {}

function handlers.ADDON_LOADED(name)
    if name ~= ADDON then
        return
    end
    BarControlDB = BarControlDB or defaults()
    db = BarControlDB
    db.rules = db.rules or {}
    db.forms = db.forms or {}
    ns.db = db
    ns.RegisterSettings()
end

function handlers.PLAYER_ENTERING_WORLD()
    last.form = GetShapeshiftForm()
    last.mounted = IsMounted()
    last.stealthed = IsStealthed()
end

-- Also fires when nothing changed (cooldowns, usability), hence the compare.
function handlers.UPDATE_SHAPESHIFT_FORM()
    local form = GetShapeshiftForm()
    if form == last.form then
        return
    end
    last.form = form
    setPage(db.forms[form] or db.rules.shapeshift)
end

function handlers.PLAYER_MOUNT_DISPLAY_CHANGED()
    local mounted = IsMounted()
    if mounted == last.mounted then
        return
    end
    last.mounted = mounted
    setPage(mounted and db.rules.mount or db.rules.dismount)
end

function handlers.UPDATE_STEALTH()
    local stealthed = IsStealthed()
    if stealthed == last.stealthed then
        return
    end
    last.stealthed = stealthed
    setPage(stealthed and db.rules.stealth or db.rules.unstealth)
end

function handlers.PLAYER_REGEN_DISABLED()
    setPage(db.rules.combat)
end

function handlers.PLAYER_REGEN_ENABLED()
    local page = db.rules.nocombat or pending
    pending = nil
    setPage(page)
end

-- If the client protects page changes in combat, hold the page until combat
-- ends instead of failing on every shift.
function handlers.ADDON_ACTION_BLOCKED(name, func)
    if name ~= ADDON or not attempting then
        return
    end
    combatBlocked = true
    pending = attempting
    if not warnedBlocked then
        warnedBlocked = true
        say("this client blocks page changes in combat (" .. tostring(func)
            .. "); rules that fire mid-fight will apply when combat ends.")
    end
end

local frame = CreateFrame("Frame")
for event in pairs(handlers) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event, ...)
    handlers[event](...)
end)

-- Slash commands ------------------------------------------------------------

local function pageText(page)
    return page and ("page " .. page) or "off"
end

-- "off" -> nil, "1".."6" -> number, anything else -> false.
local function parsePage(word)
    if word == "off" then
        return nil
    end
    local page = tonumber(word)
    if page and page >= 1 and page <= MAX_PAGE and page == math.floor(page) then
        return page
    end
    return false
end

local function listRules()
    say("rules for this character (currently on page " .. GetActionBarPage() .. ")")
    for _, trigger in ipairs(TRIGGERS) do
        print(("  %s - %s: %s"):format(trigger.key, trigger.text, pageText(db.rules[trigger.key])))
    end
    for index = 0, GetNumShapeshiftForms() do
        print(("  form %d - entering %s: %s"):format(index, formName(index),
            db.forms[index] and pageText(db.forms[index]) or "follows shapeshift"))
    end
    print("  /bc (settings page)   /bc <rule> <1-" .. MAX_PAGE .. "|off>   /bc form <number> <1-"
        .. MAX_PAGE .. "|off>   /bc reset")
end

SLASH_BARCONTROL1 = "/bc"
SLASH_BARCONTROL2 = "/barcontrol"
SlashCmdList.BARCONTROL = function(input)
    local words = {}
    for word in input:lower():gmatch("%S+") do
        words[#words + 1] = word
    end

    if #words == 0 then
        ns.OpenSettings()
    elseif words[1] == "list" then
        listRules()
    elseif words[1] == "reset" then
        BarControlDB = defaults()
        db = BarControlDB
        ns.db = db
        say("rules reset: shapeshift goes to page 1, everything else off.")
    elseif words[1] == "form" then
        local index = tonumber(words[2])
        local page = parsePage(words[3])
        if not index or index < 0 or index > GetNumShapeshiftForms() or page == false then
            say("usage: /bc form <0-" .. GetNumShapeshiftForms() .. "> <1-" .. MAX_PAGE .. "|off>")
            return
        end
        db.forms[index] = page
        say("entering " .. formName(index) .. ": "
            .. (page and pageText(page) or "follows shapeshift"))
    elseif TRIGGER_BY_KEY[words[1]] then
        local page = parsePage(words[2])
        if page == false then
            say("usage: /bc " .. words[1] .. " <1-" .. MAX_PAGE .. "|off>")
            return
        end
        db.rules[words[1]] = page
        say(TRIGGER_BY_KEY[words[1]].text .. ": " .. pageText(page))
    else
        say("unknown rule '" .. words[1] .. "'. /bc lists them.")
    end
end
