-- Bar Control: rules that put the main action bar on a chosen page when
-- something happens, and the weapons a form puts on. Rules are saved per
-- character; /bc opens the settings page (Settings.lua) and the other /bc
-- commands edit them from chat.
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
    -- weapons[index] = { [slot] = item link } to put on when entering it.
    return { rules = { shapeshift = 1 }, forms = {}, weapons = {} }
end

local db                 -- also ns.db, for the settings page
local last = {}          -- form / mounted / stealthed as last seen
local attempting         -- page of the call in flight, for the blocked check
local pending            -- page to apply once combat ends
local combatBlocked      -- this client refuses page changes in combat
local warnedBlocked
local equipping          -- a weapon swap is in flight, for the blocked check
local weaponsHeld        -- swap the weapons once combat ends
local equipBlocked       -- this client refuses weapon swaps in combat
local warnedEquip
local swapTurn = 0       -- bumped by each change of form; a retry of an older one stops
local missingSaid        -- the turn whose missing weapons were said
local heldDead           -- swap the weapons once alive again

local function say(message)
    print(PREFIX .. message)
end

-- The last steps of changing form and swapping weapons, kept in the saved file
-- (BarControlDB.trace) to see why a swap did not happen in game. Drop it once
-- swaps are seen working.
local TRACE_STEPS = 40
local traceUntil = 0     -- equipment changes and errors are noted until then
local function trace(text)
    if not db then
        return
    end
    db.trace = db.trace or {}
    table.insert(db.trace, ("%.2f %s"):format(GetTime(), text))
    while #db.trace > TRACE_STEPS do
        table.remove(db.trace, 1)
    end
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

-- Weapons ---------------------------------------------------------------------

-- Main hand first: a two-hander put there empties the off hand by itself.
-- No ranged slot: a bow saved with a form would come back after an upgrade.
local WEAPON_SLOTS = { INVSLOT_MAINHAND or 16, INVSLOT_OFFHAND or 17 }
ns.WEAPON_SLOTS = WEAPON_SLOTS
-- A swap is checked on the next pass and tried again until it took: the game
-- refuses one mid-cast (a mount) or in the instant after another ("You can't do
-- that right now"), as the trace showed on 2026-12-29. 40 passes is 10 seconds.
local RETRY_SECONDS = 0.25
-- A druid going from bear to cat leaves bear first: the game reports no form
-- for a moment. Swapping then put the no-form weapons on mid-shift and left the
-- druid in caster form, so the swap waits for the form to settle, and is for
-- the form held by then.
local SETTLE_SECONDS = 0.1  -- the user's choice, 2026-12-29
local RETRIES = 40

local function itemID(link)
    return link and tonumber(link:match("item:(%d+)"))
end

local function itemName(link)
    return link and link:match("%[(.-)%]") or "?"
end

-- "Arcanite Reaper", "Sword / Shield", or nil for none saved.
local function weaponsText(set)
    if not set then
        return nil
    end
    local names = {}
    for _, slot in ipairs(WEAPON_SLOTS) do
        if set[slot] then
            names[#names + 1] = itemName(set[slot])
        end
    end
    return #names > 0 and table.concat(names, " / ") or nil
end
ns.WeaponsText = weaponsText

-- What is in the weapon slots now, or nil with nothing in either.
local function equippedWeapons()
    local set, any = {}, false
    for _, slot in ipairs(WEAPON_SLOTS) do
        set[slot] = GetInventoryItemLink("player", slot)
        any = any or set[slot] ~= nil
    end
    return any and set or nil
end

function ns.SaveWeapons(index)
    db.weapons[index] = equippedWeapons()
    return db.weapons[index]
end

-- The bag and slot of an item, the exact copy (same enchant) first.
local function findInBags(link)
    local id, sameID = itemID(link), nil
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.hyperlink == link then
                return bag, slot, info.isLocked
            elseif info and info.itemID == id and not sameID then
                sameID = { bag, slot, info.isLocked }
            end
        end
    end
    if sameID then
        return sameID[1], sameID[2], sameID[3]
    end
end

-- Put one saved weapon in its slot: "done", "wait" (something is locked or in
-- hand; try again shortly) or "missing".
local function equipSlot(slot, link)
    local id = itemID(link)
    local now = GetInventoryItemID("player", slot)
    if now == id then
        trace(("slot %d: %d already on"):format(slot, id))
        return "done"
    end
    if IsInventoryItemLocked(slot) then
        trace(("slot %d: locked, wait"):format(slot))
        return "wait"
    end
    local bag, bagSlot, locked = findInBags(link)
    local fromSlot
    if not bag then
        -- Held in the other hand: swap hands.
        for _, other in ipairs(WEAPON_SLOTS) do
            if other ~= slot and GetInventoryItemID("player", other) == id then
                fromSlot = other
            end
        end
        if not fromSlot then
            trace(("slot %d: %d not found"):format(slot, id))
            return "missing"
        end
        locked = IsInventoryItemLocked(fromSlot)
    end
    if locked then
        trace(("slot %d: %d locked, wait"):format(slot, id))
        return "wait"
    end
    equipping = true
    traceUntil = GetTime() + 3
    if bag then
        C_Container.PickupContainerItem(bag, bagSlot)
    else
        PickupInventoryItem(fromSlot)
    end
    local picked, fits, left = CursorHasItem(), nil, nil
    if picked then
        fits = C_PaperDollInfo.CursorCanGoInSlot(slot)
        if fits then
            PickupInventoryItem(slot)
        end
        -- Still in hand if the slot would not take it or the swap was refused.
        left = CursorHasItem()
        if left then
            ClearCursor()
        end
    end
    equipping = nil
    trace(("slot %d: %s -> %d from %s, picked %s, fits %s, left in hand %s"):format(slot,
        tostring(now), id, bag and ("bag " .. bag .. "/" .. bagSlot) or ("slot " .. fromSlot),
        tostring(picked), tostring(fits), tostring(left)))
    return "tried"
end

local function busy()
    return UnitCastingInfo("player") or UnitChannelInfo("player")
end

-- One pass: the first slot not yet right is tried, and the pass after checks
-- it took before going on to the next, main hand first.
local function equipWeapons(turn, tries)
    if turn ~= swapTurn then
        return
    end
    local form = GetShapeshiftForm()
    local set = db.weapons[form]
    if not set then
        trace(("swap: form %d has no weapons"):format(form))
        return
    end
    -- Dying drops a form, and the game refuses every swap of the dead: on
    -- 2026-12-29 each retry drew "You can't do that when you're dead".
    if UnitIsDeadOrGhost("player") then
        trace("swap: held while dead")
        heldDead = true
        return
    end
    if equipBlocked and InCombatLockdown() then
        trace("swap: held for combat")
        weaponsHeld = true
        return
    end
    -- An item the player is holding is theirs: never drop it to swap.
    local cursor, casting = CursorHasItem(), busy()
    local again = cursor or casting
    trace(("swap: form %d, try %d%s%s%s%s"):format(form, tries,
        cursor and ", cursor busy" or "", casting and ", casting" or "",
        InCombatLockdown() and ", in combat" or "", IsMounted() and ", mounted" or ""))
    local missing = {}
    if not again then
        for _, slot in ipairs(WEAPON_SLOTS) do
            local link = set[slot]
            if link then
                local result = equipSlot(slot, link)
                if weaponsHeld then
                    return
                end
                if result == "wait" or result == "tried" then
                    again = true
                    break
                end
                if result == "missing" then
                    missing[#missing + 1] = itemName(link)
                end
            end
        end
    end
    if again then
        if tries < RETRIES then
            C_Timer.After(RETRY_SECONDS, function()
                equipWeapons(turn, tries + 1)
            end)
        else
            trace("swap: given up")
        end
    end
    if #missing > 0 and missingSaid ~= turn then
        missingSaid = turn
        say("not in your bags: " .. table.concat(missing, ", ") .. ".")
    end
end

local function swapWeapons(settle)
    swapTurn = swapTurn + 1
    weaponsHeld = nil
    heldDead = nil
    local turn = swapTurn
    if settle then
        C_Timer.After(SETTLE_SECONDS, function()
            equipWeapons(turn, 0)
        end)
    else
        equipWeapons(turn, 0)
    end
end

local handlers = {}

function handlers.ADDON_LOADED(name)
    if name ~= ADDON then
        return
    end
    BarControlDB = BarControlDB or defaults()
    db = BarControlDB
    db.rules = db.rules or {}
    db.forms = db.forms or {}
    db.weapons = db.weapons or {}
    ns.db = db
    ns.RegisterSettings()
end

function handlers.PLAYER_ENTERING_WORLD()
    last.form = GetShapeshiftForm()
    last.mounted = IsMounted()
    last.stealthed = IsStealthed()
end

local function formChanged(form, how)
    trace(("form %s -> %d (%s)"):format(tostring(last.form), form, how))
    last.form = form
    setPage(db.forms[form] or db.rules.shapeshift)
    swapWeapons(true)
end

local recheckPending

-- Also fires when nothing changed (cooldowns, usability), hence the compare.
-- The form is read again a moment later too, in case the event came before
-- the game had the new form.
function handlers.UPDATE_SHAPESHIFT_FORM()
    local form = GetShapeshiftForm()
    if form ~= last.form then
        formChanged(form, "event")
    end
    if not recheckPending then
        recheckPending = true
        C_Timer.After(SETTLE_SECONDS, function()
            recheckPending = nil
            local now = GetShapeshiftForm()
            if now ~= last.form then
                formChanged(now, "read after its event")
            end
        end)
    end
end

-- PLAYER_ALIVE also fires on releasing to a ghost, hence the check.
local function revived()
    if heldDead and not UnitIsDeadOrGhost("player") then
        swapWeapons()
    end
end
handlers.PLAYER_ALIVE = revived
handlers.PLAYER_UNGHOST = revived

function handlers.PLAYER_EQUIPMENT_CHANGED(slot)
    if GetTime() < traceUntil and (slot == WEAPON_SLOTS[1] or slot == WEAPON_SLOTS[2]) then
        trace(("equipped: slot %d now %s"):format(slot, tostring(GetInventoryItemID("player", slot))))
    end
end

function handlers.UI_ERROR_MESSAGE(_, message)
    if GetTime() < traceUntil then
        trace("game error: " .. tostring(message))
    end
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
    if weaponsHeld then
        swapWeapons()
    end
end

-- If the client protects page changes or weapon swaps in combat, hold them
-- until combat ends instead of failing on every shift.
function handlers.ADDON_ACTION_BLOCKED(name, func)
    if name ~= ADDON then
        return
    end
    if equipping then
        trace(("blocked: %s%s"):format(tostring(func), InCombatLockdown() and ", in combat" or ""))
        -- Out of combat a refusal is for the moment only: tried again next pass.
        if not InCombatLockdown() then
            return
        end
        equipBlocked = true
        weaponsHeld = true
        if not warnedEquip then
            warnedEquip = true
            say("this client blocks weapon swaps in combat (" .. tostring(func)
                .. "); a form's weapons will go on when combat ends.")
        end
        return
    end
    if not attempting then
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
        local weapons = weaponsText(db.weapons[index])
        print(("  form %d - entering %s: %s%s"):format(index, formName(index),
            db.forms[index] and pageText(db.forms[index]) or "follows shapeshift",
            weapons and (", puts on " .. weapons) or ""))
    end
    print("  /bc (settings page)   /bc <rule> <1-" .. MAX_PAGE .. "|off>   /bc form <number> <1-"
        .. MAX_PAGE .. "|off>   /bc weapons <number> [off]   /bc reset")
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
    elseif words[1] == "weapons" then
        local index = tonumber(words[2])
        if not index or index < 0 or index > GetNumShapeshiftForms()
            or (words[3] and words[3] ~= "off") then
            say("usage: /bc weapons <0-" .. GetNumShapeshiftForms() .. "> [off]")
            return
        end
        if words[3] == "off" then
            db.weapons[index] = nil
            say("entering " .. formName(index) .. ": weapons left as they are")
            return
        end
        local saved = ns.SaveWeapons(index)
        say("entering " .. formName(index) .. ": "
            .. (saved and ("puts on " .. weaponsText(saved)) or "no weapons on to save"))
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
