-- Bar Control: rules that put the main action bar on a chosen page when
-- something happens, and the weapons a form puts on, swapped on a change of
-- form out of combat (in combat, once it ends). Rules are saved per character;
-- /bc opens the settings page (Settings.lua) and the other /bc commands edit
-- them from chat.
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
local pending            -- page to apply once combat ends
local weaponsHeld        -- swap the weapons once combat ends
local swapTurn = 0       -- bumped by each change of form; a retry of an older one stops
local missingSaid        -- the turn whose missing weapons were said
local heldDead           -- swap the weapons once alive again
local fullTurn           -- the turn the game said the bags were full in
local lastTry            -- GetTime() of the last swap tried
local settingsHeld       -- /bc in combat: open the settings page once it ends
local pressesHeld        -- set the form presses once combat ends

local function say(message)
    print(PREFIX .. message)
end

-- The sound of drawing a weapon, by its material (the game's Material table's
-- UnsheatheSoundID, as SoundKitEntry files): metal, wood, liquid and plate,
-- cloth. A swap draws the weapon put on, so the sound is muted unless asked for
-- (db.drawSound): the user, 2026-12-29, "the sword being drawn sound" is
-- annoying.
local DRAW_SOUNDS = { 567473, 567506, 567430, 569839 }

function ns.ApplyDrawSound()
    if not MuteSoundFile then
        return
    end
    for _, file in ipairs(DRAW_SOUNDS) do
        if db.drawSound then
            UnmuteSoundFile(file)
        else
            MuteSoundFile(file)
        end
    end
end

function ns.SetDrawSound(on)
    db.drawSound = on or nil
    ns.ApplyDrawSound()
end

local function setPage(page)
    if not page or GetActionBarPage() == page then
        return
    end
    -- The client refuses a page change in combat (ADDON_ACTION_BLOCKED, seen
    -- 2026-12-30 and again on 2027-01-01, when a form pressed in a fight drew
    -- BugSack's alarm): it waits for the fight's end, never tried.
    if InCombatLockdown() then
        pending = page
        return
    end
    ChangeActionBarPage(page)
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
-- that right now"), as a trace showed on 2026-12-29. 40 passes is 10 seconds.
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

function ns.ClearWeapons(index)
    db.weapons[index] = nil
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

-- Free slots of the bags any item may go in (a quiver's or an herb bag's do not count).
local function freeBagSlots()
    local free = 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local slots, family = C_Container.GetContainerNumFreeSlots(bag)
        if (family or 0) == 0 then
            free = free + (slots or 0)
        end
    end
    return free
end

-- Put one saved weapon in its slot: "done", "wait" (something is locked or in
-- hand; try again shortly), "missing" or "full" (no bag room for what comes off).
local function equipSlot(slot, link)
    local id = itemID(link)
    if GetInventoryItemID("player", slot) == id then
        return "done"
    end
    if IsInventoryItemLocked(slot) then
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
            return "missing"
        end
        locked = IsInventoryItemLocked(fromSlot)
    end
    if locked then
        return "wait"
    end
    -- A two-hander sends the off hand to a bag, and the main hand takes its
    -- place: with the bags full the game refuses, every try ("Inventory is
    -- full", the user, 2027-01-01).
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(link)
    if bag and equipLoc == "INVTYPE_2HWEAPON" and GetInventoryItemID("player", WEAPON_SLOTS[2])
        and GetInventoryItemID("player", slot) and freeBagSlots() == 0 then
        return "full"
    end
    if bag then
        C_Container.PickupContainerItem(bag, bagSlot)
    else
        PickupInventoryItem(fromSlot)
    end
    if CursorHasItem() then
        if C_PaperDollInfo.CursorCanGoInSlot(slot) then
            PickupInventoryItem(slot)
        end
        -- Still in hand if the slot would not take it or the swap was refused.
        if CursorHasItem() then
            ClearCursor()
        end
    end
    return "tried"
end

local function busy()
    return UnitCastingInfo("player") or UnitChannelInfo("player")
end

-- One pass: the first slot not yet right is tried, and the pass after checks
-- it took before going on to the next, main hand first.
local function equipWeapons(turn, tries)
    if turn ~= swapTurn or fullTurn == turn then
        return
    end
    local form = GetShapeshiftForm()
    local set = db.weapons[form]
    if not set then
        return
    end
    -- Dying drops a form, and the game refuses every swap of the dead: on
    -- 2026-12-29 each retry drew "You can't do that when you're dead".
    if UnitIsDeadOrGhost("player") then
        heldDead = true
        return
    end
    -- The game refuses an addon's swap in combat, every time (ItemRack's
    -- ItemRackEquip.lua says so too): trying drew ADDON_ACTION_BLOCKED, which
    -- BugSack sounds as an error (2026-12-30). Swapped once combat ends.
    if InCombatLockdown() then
        weaponsHeld = true
        return
    end
    -- An item the player is holding is theirs: never drop it to swap.
    local again = CursorHasItem() or busy()
    local missing = {}
    if not again then
        for _, slot in ipairs(WEAPON_SLOTS) do
            local link = set[slot]
            if link then
                local result = equipSlot(slot, link)
                if result == "tried" then
                    lastTry = GetTime()
                end
                if result == "wait" or result == "tried" then
                    again = true
                    break
                end
                if result == "missing" then
                    missing[#missing + 1] = itemName(link)
                end
                if result == "full" then
                    say("no room in your bags for the off hand: " .. itemName(link) .. " stays in them.")
                    break
                end
            end
        end
    end
    if again and tries < RETRIES then
        C_Timer.After(RETRY_SECONDS, function()
            equipWeapons(turn, tries + 1)
        end)
    end
    if #missing > 0 and missingSaid ~= turn then
        missingSaid = turn
        say("not in your bags: " .. table.concat(missing, ", ") .. ".")
    end
end

-- A game error within a second of a swap tried is the swap's.
local ERROR_SECONDS = 1
local function swapping()
    return lastTry ~= nil and GetTime() - lastTry < ERROR_SECONDS
end

-- The game's own refusal for full bags, in case the count above missed it:
-- this form change's swap stops.
function ns.BagsFull()
    if fullTurn ~= swapTurn then
        fullTurn = swapTurn
        say("your bags are full: the form's weapons were not put on.")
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

-- Old macros --------------------------------------------------------------------

-- A weapon swap in combat starts the GCD in this client, and the cast after it
-- was refused (the user's traces, 2026-12-30): the form keys and the swap lines
-- that development put in macros are gone (the user, the same day: "it's
-- nonsense"). Their lines come out of every macro, and the macros /bc
-- makemacros made are deleted (the user's choice), each spell first put back on
-- the buttons the macro held, in every spec: a spec's bars can be changed only
-- while it is the one in use, so the macros go once each spec has had its turn.
-- db.oldMacros = { specs = { [group] = true }, done = true }.
local OLD_LINE = "^/equipslot %[[%a,:%d/]*%] 1[67] "
local FIRST_CHARACTER_MACRO = Constants.MacroConsts.MAX_ACCOUNT_MACROS + 1
local MADE_ICON = 134400    -- the question mark, which /bc makemacros gave each
local MACRO_NAME_CHARS = 16
local ACTION_SLOTS = 180
local cleaning

-- The spell of a macro as /bc makemacros wrote it, a druid's: its name, the
-- question mark, "#showtooltip" (bare or naming it) and "/cast" it, nothing more.
local function madeSpell(name, icon, body)
    body = body:gsub("\r", ""):gsub("\n+$", "")
    local tooltip, spell = body:match("^#showtooltip ?([^\n]*)\n/cast ([^\n]+)$")
    if spell and (tooltip == "" or tooltip == spell) and name == spell:sub(1, MACRO_NAME_CHARS)
        and tostring(icon) == tostring(MADE_ICON) then
        return spell
    end
end

-- Every macro's index: account ones from 1, the character's from 121.
local function macroIndexes()
    local account, character = GetNumMacros()
    local indexes = {}
    for index = 1, account do
        indexes[#indexes + 1] = index
    end
    for index = FIRST_CHARACTER_MACRO, FIRST_CHARACTER_MACRO + character - 1 do
        indexes[#indexes + 1] = index
    end
    return indexes, character
end

-- The old lines out of every macro; how many changed.
local function stripLines(indexes)
    local edited = 0
    for _, index in ipairs(indexes) do
        local _, _, body = GetMacroInfo(index)
        if body then
            local kept, changed = {}, false
            for line in (body .. "\n"):gmatch("([^\n]*)\n") do
                if line:find(OLD_LINE) then
                    changed = true
                else
                    kept[#kept + 1] = line
                end
            end
            if changed then
                EditMacro(index, nil, nil, (table.concat(kept, "\n"):gsub("\n$", "")))
                edited = edited + 1
            end
        end
    end
    return edited
end

local function cleanOldMacros()
    if cleaning or InCombatLockdown() or db.oldMacros.done then
        return
    end
    local indexes, character = macroIndexes()
    -- The character's macros load after the account's: until some are seen,
    -- nothing of theirs is known (on 2026-12-30 the first version marked itself
    -- done on the account's alone).
    if character == 0 then
        return
    end
    cleaning = true
    local edited = stripLines(indexes)
    if edited > 0 then
        say(("weapon swaps taken out of %d macros: in combat a swap costs the GCD."):format(edited))
    end
    local _, class = UnitClass("player")
    local made = {}  -- [index] = spell
    if class == "DRUID" then
        for _, index in ipairs(indexes) do
            local name, icon, body = GetMacroInfo(index)
            local spell = index >= FIRST_CHARACTER_MACRO and body and madeSpell(name, icon, body)
            if spell then
                made[index] = spell
            end
        end
    end
    local specs = db.oldMacros.specs
    local group = C_SpecializationInfo.GetActiveSpecGroup() or 1
    local newlyDone = false
    if next(made) and not specs[group] then
        -- A spec's bars all empty are not loaded yet: tried again later.
        local placed, any = 0, false
        for slot = 1, ACTION_SLOTS do
            local kind, id = GetActionInfo(slot)
            any = any or kind ~= nil
            if kind == "macro" and made[id] then
                C_Spell.PickupSpell(made[id])
                if CursorHasSpell() then
                    PlaceAction(slot)
                    placed = placed + 1
                end
                ClearCursor()
            end
        end
        if any then
            specs[group] = true
            newlyDone = true
            say(("%d buttons of this spec have their spell back in place of a /bc makemacros macro."):format(placed))
        end
    end
    local all = true
    for spec = 1, GetNumSpecGroups() do
        all = all and specs[spec] == true
    end
    if not next(made) then
        db.oldMacros.done = true
    elseif all then
        -- From the last: deleting a macro moves those after it down.
        local deleted = {}
        for position = #indexes, 1, -1 do
            local index = indexes[position]
            if made[index] then
                table.insert(deleted, 1, (GetMacroInfo(index)))
                DeleteMacro(index)
            end
        end
        db.oldMacros.done = true
        say(("deleted the %d macros /bc makemacros made: %s."):format(#deleted, table.concat(deleted, ", ")))
    elseif newlyDone then
        say("the /bc makemacros macros stay until your other spec has its spells back: switch to it once.")
    end
    cleaning = nil
end

-- Form presses -------------------------------------------------------------------

-- The game refuses an addon's page change in combat, but a press of the
-- player's may make one (/changeactionbar is a secure command) and costs no
-- GCD, unlike a weapon swap. The user, 2027-01-01: "if i'm in combat, it should
-- still change the action bar". So the stance bar's keys press buttons of Bar
-- Control's, and the bar buttons holding a form's spell hold a macro of Bar
-- Control's instead: each changes the page, then casts the form.
local PRESS_PREFIX = "~"   -- a press macro's name: "~" and the form's spell
local CURSOR_WAIT = 1

local function pageFor(form)
    return db.forms[form] or db.rules.shapeshift
end

-- The page line of a press of form index: a form is a toggle, so in it the
-- press leaves for no form. The condition is read before the cast. nil when
-- neither way has a page.
local function pageLine(index)
    local enter, leave = pageFor(index), pageFor(0)
    if not enter and not leave then
        return nil
    elseif enter == leave then
        return "/changeactionbar " .. enter
    elseif not leave then
        return ("/changeactionbar [noform:%d] %d"):format(index, enter)
    elseif not enter then
        return ("/changeactionbar [form:%d] %d"):format(index, leave)
    end
    return ("/changeactionbar [form:%d] %d; %d"):format(index, leave, enter)
end
ns.PageLine = pageLine

local function pressText(index)
    local line = pageLine(index)
    return (line and (line .. "\n") or "") .. "/cast " .. formName(index)
end

local keyOwner, keysSignature
local keysBound = {}     -- [form] = the keys last bound to its button
local formButtons = {}

-- The stance bar's keys press Bar Control's buttons while any form has a page.
local function setKeys()
    local plan, parts = {}, {}
    for index = 1, GetNumShapeshiftForms() do
        if pageLine(index) then
            local keys = { GetBindingKey("SHAPESHIFTBUTTON" .. index) }
            -- A key Bar Control holds may read as unbound: keep the last.
            if #keys == 0 and keysBound[index] then
                keys = keysBound[index]
            end
            local text = pressText(index)
            plan[index] = { keys = keys, text = text }
            parts[#parts + 1] = index .. "|" .. table.concat(keys, ",") .. "|" .. text
        end
    end
    -- Bound again only on a change: rebinding while a form key was held sent
    -- its key-up to the new binding and cast the form twice ("That ability
    -- isn't ready yet", the user, 2026-12-29).
    local signature = table.concat(parts, "\n")
    if signature == keysSignature then
        return
    end
    keysSignature = signature
    keyOwner = keyOwner or CreateFrame("Frame")
    ClearOverrideBindings(keyOwner)
    keysBound = {}
    for index, form in pairs(plan) do
        local button = formButtons[index]
        if not button then
            button = CreateFrame("Button", "BarControlForm" .. index, UIParent, "SecureActionButtonTemplate")
            -- The button acts on one of down or up, as ActionButtonUseKeyDown
            -- says (SecureActionButton_OnClick): a press is not run twice.
            button:RegisterForClicks("AnyUp", "AnyDown")
            button:SetAttribute("type", "macro")
            formButtons[index] = button
        end
        button:SetAttribute("macrotext", form.text)
        keysBound[index] = form.keys
        for _, key in ipairs(form.keys) do
            SetOverrideBindingClick(keyOwner, false, key, "BarControlForm" .. index, "LeftButton")
        end
    end
end

local function pressName(spell)
    return (PRESS_PREFIX .. spell):sub(1, MACRO_NAME_CHARS)
end

-- Bar Control's press macros: [name] = index, the first of a name.
local function pressMacros()
    local found = {}
    local indexes = macroIndexes()
    for position = #indexes, 1, -1 do
        local index = indexes[position]
        local name = index >= FIRST_CHARACTER_MACRO and GetMacroInfo(index)
        if name and name:sub(1, #PRESS_PREFIX) == PRESS_PREFIX then
            found[name] = index
        end
    end
    return found
end

-- Each bar button of this spec holding a form's spell takes its press macro,
-- made if need be; a macro's text follows the pages. A spec's bars change only
-- while it is the one in use, so this runs again on a change of spec. A form
-- without a page keeps its macro, casting only.
local function setButtons()
    local forms = {}  -- [spell name] = form index
    for index = 1, GetNumShapeshiftForms() do
        forms[formName(index)] = index
    end
    local wanted = {}  -- [form index] = true: a button holds its spell
    for slot = 1, ACTION_SLOTS do
        local kind, id = GetActionInfo(slot)
        if kind == "spell" and forms[C_Spell.GetSpellName(id)] then
            wanted[forms[C_Spell.GetSpellName(id)]] = true
        end
    end
    local macros = pressMacros()
    local _, character = GetNumMacros()
    for spell, index in pairs(forms) do
        local name = pressName(spell)
        local body = "#showtooltip " .. spell .. "\n" .. pressText(index)
        if macros[name] then
            local _, _, now = GetMacroInfo(macros[name])
            if now ~= body then
                EditMacro(macros[name], nil, nil, body)
            end
        elseif wanted[index] and pageLine(index) then
            if character >= Constants.MacroConsts.MAX_CHARACTER_MACROS then
                say("no room for a macro of " .. spell .. ": a character holds "
                    .. Constants.MacroConsts.MAX_CHARACTER_MACROS .. ".")
            else
                CreateMacro(name, MADE_ICON, body, true)
                character = character + 1
            end
        end
    end
    -- Made macros move the others: their indexes are read again.
    macros = pressMacros()
    for slot = 1, ACTION_SLOTS do
        local kind, id = GetActionInfo(slot)
        local index = kind == "spell" and forms[C_Spell.GetSpellName(id)]
        local macro = index and macros[pressName(formName(index))]
        if macro then
            PickupMacro(macro)
            PlaceAction(slot)
            ClearCursor()
        end
    end
end

-- Both, out of combat, with nothing in the player's hand (it is theirs).
local function setPresses()
    if not db then
        return
    end
    if InCombatLockdown() then
        pressesHeld = true
        return
    end
    pressesHeld = nil
    setKeys()
    if GetCursorInfo() then
        C_Timer.After(CURSOR_WAIT, setPresses)
        return
    end
    setButtons()
end
ns.PagesChanged = setPresses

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
    -- What the in-combat swapping of 1.1's development kept: gone with it.
    db.weapons.damage, db.weapons.healing = nil, nil
    db.macros, db.trace, db.marks = nil, nil, nil
    -- The first cleanup's mark, set on the account's macros alone.
    db.macrosCleaned = nil
    db.oldMacros = db.oldMacros or { specs = {} }
    ns.db = db
    ns.ApplyDrawSound()
    ns.RegisterSettings()
end

function handlers.PLAYER_ENTERING_WORLD()
    last.form = GetShapeshiftForm()
    last.mounted = IsMounted()
    last.stealthed = IsStealthed()
    cleanOldMacros()
    -- The character's macros come after the account's: a moment later, so a
    -- press macro is not made again.
    C_Timer.After(3, setPresses)
end

-- A form learned.
function handlers.UPDATE_SHAPESHIFT_FORMS()
    setPresses()
end

-- Macros may not be loaded yet at login.
function handlers.UPDATE_MACROS()
    cleanOldMacros()
end

-- The other spec's bars come with it, a moment after.
function handlers.ACTIVE_TALENT_GROUP_CHANGED()
    C_Timer.After(2, cleanOldMacros)
    C_Timer.After(2, setPresses)
end

local function formChanged(form, how)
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

function handlers.UI_ERROR_MESSAGE(_, message)
    if message == ERR_INV_FULL and swapping() then
        ns.BagsFull()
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
    cleanOldMacros()
    if pressesHeld then
        setPresses()
    end
    if settingsHeld then
        settingsHeld = nil
        ns.OpenSettings()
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
        .. MAX_PAGE .. "|off>   /bc weapons <number> [off]   /bc drawsound <on|off>   /bc reset")
end

SLASH_BARCONTROL1 = "/bc"
SLASH_BARCONTROL2 = "/barcontrol"
SlashCmdList.BARCONTROL = function(input)
    local words = {}
    for word in input:lower():gmatch("%S+") do
        words[#words + 1] = word
    end

    if #words == 0 then
        -- The game keeps its settings window from addons in combat
        -- (OpenSettingsPanel, ADDON_ACTION_BLOCKED on 2026-12-30).
        if InCombatLockdown() then
            settingsHeld = true
            say("the settings page opens when combat ends.")
        else
            ns.OpenSettings()
        end
    elseif words[1] == "list" then
        listRules()
    elseif words[1] == "reset" then
        BarControlDB = defaults()
        db = BarControlDB
        ns.db = db
        setPresses()
        say("rules reset: shapeshift goes to page 1, everything else off.")
    elseif words[1] == "form" then
        local index = tonumber(words[2])
        local page = parsePage(words[3])
        if not index or index < 0 or index > GetNumShapeshiftForms() or page == false then
            say("usage: /bc form <0-" .. GetNumShapeshiftForms() .. "> <1-" .. MAX_PAGE .. "|off>")
            return
        end
        db.forms[index] = page
        setPresses()
        say("entering " .. formName(index) .. ": "
            .. (page and pageText(page) or "follows shapeshift"))
    elseif words[1] == "weapons" then
        local index = tonumber(words[2])
        if not index or index < 0 or index > GetNumShapeshiftForms()
            or (words[3] and words[3] ~= "off") then
            say("usage: /bc weapons <0-" .. GetNumShapeshiftForms() .. "> [off]")
            return
        end
        local what = "entering " .. formName(index)
        if words[3] == "off" then
            ns.ClearWeapons(index)
            say(what .. ": weapons left as they are")
            return
        end
        local saved = ns.SaveWeapons(index)
        say(what .. ": " .. (saved and ("puts on " .. weaponsText(saved)) or "no weapons on to save"))
    elseif words[1] == "drawsound" and (words[2] == "on" or words[2] == "off") then
        ns.SetDrawSound(words[2] == "on")
        if not MuteSoundFile then
            say("this client cannot mute a sound: the weapon draw sound plays.")
        else
            say("the weapon draw sound is " .. (words[2] == "on" and "on" or "muted") .. ".")
        end
    elseif TRIGGER_BY_KEY[words[1]] then
        local page = parsePage(words[2])
        if page == false then
            say("usage: /bc " .. words[1] .. " <1-" .. MAX_PAGE .. "|off>")
            return
        end
        db.rules[words[1]] = page
        setPresses()
        say(TRIGGER_BY_KEY[words[1]].text .. ": " .. pageText(page))
    else
        say("unknown rule '" .. words[1] .. "'. /bc lists them.")
    end
end
