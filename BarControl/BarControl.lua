-- Bar Control: rules that put the main action bar on a chosen page when
-- something happens, and the weapons a form puts on: swapped on a change of
-- form, and in combat by the form keys and macros (which the game lets swap,
-- as a key was pressed). Rules are saved per character; /bc opens the settings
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
    -- weapons[index] = { [slot] = item link } to put on when entering it;
    -- weapons.damage and weapons.healing, for casting those spells.
    -- macros[name] = the form a macro is for, or false to keep its weapons out;
    -- missing, the form it casts.
    return { rules = { shapeshift = 1 }, forms = {}, weapons = {}, macros = {} }
end

local db                 -- also ns.db, for the settings page
local last = {}          -- form / mounted / stealthed as last seen
local attempting         -- page of the call in flight, for the blocked check
local pending            -- page to apply once combat ends
local combatBlocked      -- this client refuses page changes in combat
local warnedBlocked
local equipping          -- a weapon swap is in flight, for the blocked check
local weaponsHeld        -- swap the weapons once combat ends
local swapTurn = 0       -- bumped by each change of form; a retry of an older one stops
local missingSaid        -- the turn whose missing weapons were said
local heldDead           -- swap the weapons once alive again
local settingsHeld       -- /bc in combat: open the settings page once it ends

local function say(message)
    print(PREFIX .. message)
end

-- The sound of drawing a weapon, by its material (the game's Material table's
-- UnsheatheSoundID, as SoundKitEntry files): metal, wood, liquid and plate,
-- cloth. A swap draws the weapon put on; the swaps run inside macros and form
-- keys, where nothing of Bar Control's runs, so the sound is muted outright
-- unless asked for (db.drawSound): the user, 2026-12-29, "the sword being drawn
-- sound" is annoying.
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

-- The last steps of changing form and swapping weapons, kept in the saved file
-- (BarControlDB.trace) to see why a swap did not happen in game. Drop it once
-- swaps are seen working.
-- A step that repeats one of the last two is counted on it, not written again:
-- mashing a key in cat wrote a refused cast and its error each press, and 80
-- steps held 13 seconds (2026-12-30).
local TRACE_STEPS = 150
local function trace(text)
    if not db then
        return
    end
    db.trace = db.trace or {}
    local steps = db.trace
    for back = 0, 1 do
        local step = steps[#steps - back]
        -- A step is "<time> <text>", " x<count>" after it once repeated.
        local count = step and tonumber(step:match(" x(%d+)$")) or 1
        local body = step and step:gsub("^%S+ ", ""):gsub(" x%d+$", "")
        if body == text then
            steps[#steps - back] = step:gsub(" x%d+$", "") .. " x" .. (count + 1)
            return
        end
    end
    steps[#steps + 1] = ("%.2f %s"):format(GetTime(), text)
    while #steps > TRACE_STEPS do
        table.remove(steps, 1)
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
    ns.WeaponsChanged()
    return db.weapons[index]
end

function ns.ClearWeapons(index)
    db.weapons[index] = nil
    ns.WeaponsChanged()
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
    -- The game refuses an addon's swap in combat, every time (ItemRack's
    -- ItemRackEquip.lua says so too): trying drew ADDON_ACTION_BLOCKED, which
    -- BugSack sounds as an error (2026-12-30). The form keys and macros swap then.
    if InCombatLockdown() then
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

-- Macros and keys ---------------------------------------------------------------

-- In combat only what the player presses may swap: the game refuses an addon's
-- own pickup there, even of weapons (ItemRack 4.60 on Forever: "Ordinary Lua
-- transactions cannot perform protected pickups during combat"). So each macro
-- that shifts carries /equipslot lines for its form's weapons, rewritten at each
-- login and /reload, and the stance bar's keys press buttons of Bar Control's
-- own that swap and shift.

local MACRO_CHARS = 255
-- Only lines of this shape are Bar Control's, rewritten or removed: "[]" (any
-- time), "[noform:3]" (entering form 3, or a spell kept in it), "[form:3]" (a
-- form key leaving form 3), and "[form]", "[form:1/3]" as older versions wrote.
local MANAGED = "^/equipslot %[[nof:%d/rm]*%] 1[67] "
-- The two sets for casting spells, beside the forms' numbers.
local SPELL_SETS = { damage = "Damage spells", healing = "Healing spells" }
local SPELL_SET_ORDER = { "damage", "healing" }
ns.SPELL_SETS, ns.SPELL_SET_ORDER = SPELL_SETS, SPELL_SET_ORDER
local macrosHeld, keysHeld

-- "[noform:3]" enters form 3; no form's are "[]", any time.
local function condition(form)
    return form == 0 and "[]" or ("[noform:%d]"):format(form)
end

local function equipLines(cond, set)
    local lines = {}
    for _, slot in ipairs(WEAPON_SLOTS) do
        if set and set[slot] then
            lines[#lines + 1] = ("/equipslot %s %d %s"):format(cond, slot, itemName(set[slot]))
        end
    end
    return lines
end

-- The spells a /cast or /use line names, each clause without its conditions
-- or "!".
local function castNames(line)
    local args = line:match("^/cast%s+(.*)") or line:match("^/use%s+(.*)")
    local names = {}
    if args then
        for clause in (args .. ";"):gmatch("([^;]*);") do
            clause = clause:gsub("%b[]", ""):gsub("^%s*!?", ""):gsub("%s+$", "")
            if clause ~= "" then
                names[#names + 1] = clause
            end
        end
    end
    return names
end

local function formsByName()
    local byName = {}
    for index = 1, GetNumShapeshiftForms() do
        byName[formName(index):lower()] = index
    end
    return byName
end

local function splitLines(body)
    local lines = {}
    for line in (body .. "\n"):gmatch("([^\n]*)\n") do
        lines[#lines + 1] = line
    end
    if lines[#lines] == "" then
        lines[#lines] = nil
    end
    return lines
end

-- The forms (ShapeshiftMask bits) a druid spell can still be cast in, if it
-- takes the druid out of the rest, as the game's tables say (Spells.lua).
local function casterMask(name)
    local info = C_Spell.GetSpellInfo(name)
    local id = info and info.spellID
    return id and ns.CASTER_SPELLS[id], id and ns.SPELL_KINDS[id]
end

-- The form a macro casts and the line casting it; else 0 for a spell that
-- takes the druid out of forms (Entangling Roots), its line, the forms it can
-- still be cast in and whether it is a "damage" or "healing" spell; else nil.
local function castForm(lines, byName)
    for at, line in ipairs(lines) do
        for _, name in ipairs(castNames(line)) do
            if byName[name:lower()] then
                return byName[name:lower()], at
            end
        end
    end
    for at, line in ipairs(lines) do
        for _, name in ipairs(castNames(line)) do
            local mask, kind = casterMask(name)
            if mask then
                return 0, at, mask, kind
            end
        end
    end
end

local function hasBit(mask, bit)
    return math.floor(mask / bit) % 2 == 1
end

-- When no form's weapons go on: always ("[]"), as putting on what is on does
-- nothing, and a caster may have a form's weapons still on (the user, 2026-12-29:
-- "it should work even if not coming from a form"); but not in a form the spell
-- can be cast in ("[noform:1/3]": Faerie Fire in cat and bear), which it keeps.
local function leaveCondition(mask)
    local kept = {}
    for index = 1, GetNumShapeshiftForms() do
        local _, _, _, spellID = GetShapeshiftFormInfo(index)
        local bit = ns.FORM_BITS[spellID]
        if mask and bit and hasBit(mask, bit) then
            kept[#kept + 1] = index
        end
    end
    return #kept > 0 and ("[noform:" .. table.concat(kept, "/") .. "]") or "[]"
end

-- The form a macro is for, and whether that was found ("found") or set.
function ns.MacroForm(name, body)
    local set = db.macros[name]
    if set ~= nil then
        return set, "set"
    end
    local form, _, _, kind = castForm(splitLines(body), formsByName())
    if form == 0 and kind then
        return kind, "found"
    end
    return form, "found"
end

-- The options of a condition that are about the target, left out of a short
-- tooltip: it shows the spell, whoever it would land on.
local TARGET_OPTIONS = { help = true, harm = true, dead = true, nodead = true, exists = true,
    noexists = true }

-- A cast line's arguments without the target's conditions:
-- "[combat,@mouseover,help,dead][combat] Rebirth; [target=mouseover,help,dead][] Revive"
-- is "[combat] Rebirth; Revive".
local function shortArgs(args)
    local clauses = {}
    for clause in (args .. ";"):gmatch("([^;]*);") do
        local groups, always, seen = {}, false, {}
        for group in clause:gmatch("%b[]") do
            local kept = {}
            for option in group:sub(2, -2):gmatch("[^,]+") do
                option = option:gsub("^%s+", ""):gsub("%s+$", "")
                if not (option:find("^@") or option:find("^target=") or TARGET_OPTIONS[option]) then
                    kept[#kept + 1] = option
                end
            end
            if #kept == 0 then
                always = true
            else
                local text = "[" .. table.concat(kept, ",") .. "]"
                if not seen[text] then
                    seen[text] = true
                    groups[#groups + 1] = text
                end
            end
        end
        local spell = clause:gsub("%b[]", ""):gsub("^%s*", ""):gsub("%s+$", "")
        if spell ~= "" then
            clauses[#clauses + 1] = (always or #groups == 0) and spell or (table.concat(groups) .. " " .. spell)
        end
    end
    return table.concat(clauses, "; ")
end

-- "#showtooltip Wrath" for a line casting one spell; with its conditions for
-- one casting more, as #showtooltip takes them ("[combat] Rebirth; Revive"),
-- the target's left out if all would not fit the macro (rest: its size but
-- this line), else the first spell.
local function tooltipFor(cast, rest)
    local names = castNames(cast)
    local args = cast:match("^/cast%s+(.*)") or cast:match("^/use%s+(.*)")
    if not names[1] or not args then
        return "#showtooltip"
    end
    local one = true
    for _, name in ipairs(names) do
        one = one and name == names[1]
    end
    if not one then
        for _, text in ipairs({ args, shortArgs(args) }) do
            if rest + #("#showtooltip " .. text) <= MACRO_CHARS then
                return "#showtooltip " .. text
            end
        end
    end
    return "#showtooltip " .. names[1]
end

-- The body with Bar Control's lines for form (nil: none) in place of the old.
-- They go before the line that casts the form, else before the first /cast.
function ns.MacroBody(body, form)
    local lines, kept = splitLines(body), {}
    for _, line in ipairs(lines) do
        if not line:find(MANAGED) then
            kept[#kept + 1] = line
        end
    end
    local found, at, mask = castForm(kept, formsByName())
    local set = form and db.weapons[form]
    local cond
    if SPELL_SETS[form] and set then
        -- A damage or healing spell's weapons go on whatever the form, also
        -- from no form, where the other set may be on.
        cond = "[]"
    elseif form == 0 or SPELL_SETS[form] then
        -- Without that set, no form's weapons, as the spell leaves a form.
        set = db.weapons[0]
        cond = leaveCondition(found == 0 and mask or nil)
    elseif form then
        cond = condition(form)
    end
    if found ~= form and not (found == 0 and SPELL_SETS[form]) then
        at = nil
    end
    local add = cond and equipLines(cond, set) or {}
    if #add > 0 then
        if not at then
            for index, line in ipairs(kept) do
                if line:find("^/cast") or line:find("^/use") then
                    at = index
                    break
                end
            end
        end
        at = at or #kept + 1
        for offset, line in ipairs(add) do
            table.insert(kept, at + offset - 1, line)
        end
        -- A bare #showtooltip shows what the macro uses first, now a weapon:
        -- it names what the cast line casts instead.
        local cast = kept[at + #add]
        if kept[1] and kept[1]:find("^#showtooltip%s*$") and cast then
            kept[1] = tooltipFor(cast, #table.concat(kept, "\n") - #kept[1])
        end
    end
    return table.concat(kept, "\n")
end

local function eachMacro(fn)
    local account, character = GetNumMacros()
    local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
    for index = 1, account do
        fn(index)
    end
    for index = base + 1, base + character do
        fn(index)
    end
end

-- Every macro: its name, the form it is for and how that was known.
function ns.Macros()
    local list = {}
    eachMacro(function(index)
        local name, _, body = GetMacroInfo(index)
        if name then
            local form, how = ns.MacroForm(name, body or "")
            list[#list + 1] = { name = name, body = body or "", form = form, how = how }
        end
    end)
    return list
end

-- A macro for no form here is left as it is: an account macro of another
-- character's forms keeps that character's lines. false takes them out.
function ns.FixMacros()
    if not db then
        return
    end
    if InCombatLockdown() then
        macrosHeld = true
        return
    end
    macrosHeld = nil
    local changed, tooLong = {}, {}
    eachMacro(function(index)
        local name, _, body = GetMacroInfo(index)
        if not name or not body then
            return
        end
        local form = ns.MacroForm(name, body)
        if form == nil then
            return
        end
        local new = ns.MacroBody(body, form or nil)
        if new == body then
            return
        end
        if #new > MACRO_CHARS then
            tooLong[#tooLong + 1] = name
            return
        end
        EditMacro(index, nil, nil, new)
        changed[#changed + 1] = name
    end)
    if #changed > 0 then
        say("weapons updated in " .. #changed .. " macro" .. (#changed == 1 and "" or "s")
            .. ": " .. table.concat(changed, ", ") .. ".")
    end
    if #tooLong > 0 then
        say("no room for the weapons in " .. table.concat(tooLong, ", ")
            .. " (macros hold " .. MACRO_CHARS .. " characters).")
    end
end

-- Choose the form a macro is for (nil: the form it casts, false: none). Its
-- lines come out first, so a macro no longer for any form is left clean.
-- Macros are kept by name: two of one name share the choice.
function ns.SetMacroForm(name, form)
    -- First: editing fires UPDATE_MACROS, which rewrites by the choice saved.
    db.macros[name] = form
    if not InCombatLockdown() then
        eachMacro(function(index)
            local macroName, _, body = GetMacroInfo(index)
            if macroName == name and body then
                local clean = ns.MacroBody(body, nil)
                if clean ~= body then
                    EditMacro(index, nil, nil, clean)
                end
            end
        end)
    end
    ns.FixMacros()
end

local MACRO_NAME_CHARS = 16
local ACTION_SLOTS = 180

-- The character macro of a name, or nil.
local function characterMacro(name)
    local found
    eachMacro(function(index)
        if index > Constants.MacroConsts.MAX_ACCOUNT_MACROS and GetMacroInfo(index) == name then
            found = index
        end
    end)
    return found
end

-- A macro for each human-form spell known that no macro casts yet, as a
-- character macro, put on the bars in place of the spell. Only when asked
-- (/bc makemacros): it changes the player's bars. FixMacros gives each its
-- lines, as for any other.
function ns.MakeMacros()
    if InCombatLockdown() then
        say("macros cannot be made in combat; try again after it.")
        return
    end
    local cast = {}
    eachMacro(function(index)
        local _, _, body = GetMacroInfo(index)
        for _, line in ipairs(splitLines(body or "")) do
            for _, name in ipairs(castNames(line)) do
                cast[name:lower()] = true
            end
        end
    end)
    local spells, seen = {}, {}
    for id in pairs(ns.CASTER_SPELLS) do
        local name = C_SpellBook.IsSpellKnown(id) and C_Spell.GetSpellName(id)
        if name and not cast[name:lower()] and not seen[name] then
            seen[name] = true
            spells[#spells + 1] = name
        end
    end
    table.sort(spells)
    local _, character = GetNumMacros()
    local room = Constants.MacroConsts.MAX_CHARACTER_MACROS - character
    local known = 0
    for id in pairs(ns.CASTER_SPELLS) do
        if C_SpellBook.IsSpellKnown(id) then known = known + 1 end
    end
    trace(("makemacros: %d human-form spell ids known, without a macro: %s; room %d"):format(
        known, #spells > 0 and table.concat(spells, ", ") or "none", room))
    local made, left = {}, {}
    for _, spell in ipairs(spells) do
        local name = spell:sub(1, MACRO_NAME_CHARS)
        if #made < room and not characterMacro(name) then
            local index = CreateMacro(name, 134400, "#showtooltip " .. spell .. "\n/cast " .. spell, true)
            trace(("makemacros: made %s at %s"):format(name, tostring(index)))
            made[#made + 1] = { name = name, spell = spell }
        else
            left[#left + 1] = spell
        end
    end
    -- The spell's buttons take the macro; the spell picked up is let go.
    local placed = 0
    for _, macro in ipairs(made) do
        local index = characterMacro(macro.name)
        for slot = 1, ACTION_SLOTS do
            local kind, id = GetActionInfo(slot)
            if index and kind == "spell" and C_Spell.GetSpellName(id) == macro.spell then
                PickupMacro(index)
                PlaceAction(slot)
                ClearCursor()
                placed = placed + 1
                local now, nowID = GetActionInfo(slot)
                trace(("makemacros: slot %d %s -> %s %s"):format(slot, macro.spell, tostring(now), tostring(nowID)))
            end
        end
    end
    if #made == 0 and #left == 0 then
        say("every human-form spell you know has a macro already.")
        return
    end
    local names = {}
    for _, macro in ipairs(made) do
        names[#names + 1] = macro.spell
    end
    if #made > 0 then
        say("made " .. #made .. " macro" .. (#made == 1 and "" or "s") .. ": " .. table.concat(names, ", ")
            .. "; " .. placed .. " button" .. (placed == 1 and "" or "s") .. " on your bars now use them.")
    end
    if #left > 0 then
        say("no room for macros of " .. table.concat(left, ", ") .. " (a character holds "
            .. Constants.MacroConsts.MAX_CHARACTER_MACROS .. ", or one of that name exists).")
    end
end

local keyOwner, keysApplied, keysSignature
local keysBound = {}     -- [form] = the keys last bound to its button
local formButtons = {}

local function anyWeapons()
    return next(db.weapons) ~= nil
end

-- A form key's button: leaving the form (it is a toggle, as the stance button
-- is) puts on no form's weapons, entering puts on the form's, then it casts.
function ns.KeyMacro(index)
    local lines = equipLines(("[form:%d]"):format(index), db.weapons[0])
    for _, line in ipairs(equipLines(condition(index), db.weapons[index])) do
        lines[#lines + 1] = line
    end
    lines[#lines + 1] = "/cast " .. formName(index)
    return table.concat(lines, "\n")
end

-- The stance bar's keys press Bar Control's buttons while any form has weapons.
-- Read again at login, /reload, a form learned and a change of weapons.
function ns.SetKeys()
    if not db then
        return
    end
    if InCombatLockdown() then
        keysHeld = true
        return
    end
    keysHeld = nil
    -- What the keys should do: each form's macro and keys.
    local plan, parts = {}, {}
    if anyWeapons() then
        for index = 1, GetNumShapeshiftForms() do
            local keys = { GetBindingKey("SHAPESHIFTBUTTON" .. index) }
            -- A key Bar Control holds may read as unbound: keep the last.
            if #keys == 0 and keysBound[index] then
                keys = keysBound[index]
            end
            local text = ns.KeyMacro(index)
            plan[index] = { keys = keys, text = text }
            parts[#parts + 1] = index .. "|" .. table.concat(keys, ",") .. "|" .. text
        end
    end
    -- Bound again only on a change: rebinding while a form key is held sent
    -- its key-up to the new binding, casting the form a second time ("That
    -- ability isn't ready yet", the user, 2026-12-29), and every addon
    -- watching bindings refreshes.
    local signature = table.concat(parts, "\n")
    if signature == keysSignature then
        return
    end
    keysSignature = signature
    keyOwner = keyOwner or CreateFrame("Frame")
    ClearOverrideBindings(keyOwner)
    keysApplied, keysBound = {}, {}
    for index, form in pairs(plan) do
        local button = formButtons[index]
        if not button then
            button = CreateFrame("Button", "BarControlForm" .. index, UIParent,
                "SecureActionButtonTemplate")
            button:RegisterForClicks("AnyUp", "AnyDown")
            button:SetAttribute("type", "macro")
            button:HookScript("PreClick", function(_, _, down)
                ns.KeyPressed(index, down)
            end)
            formButtons[index] = button
        end
        button:SetAttribute("macrotext", form.text)
        keysBound[index] = form.keys
        for _, key in ipairs(form.keys) do
            SetOverrideBindingClick(keyOwner, false, key, "BarControlForm" .. index, "LeftButton")
            keysApplied[#keysApplied + 1] = key .. " " .. formName(index)
        end
    end
    table.sort(keysApplied)
    trace("keys bound: " .. (#keysApplied > 0 and table.concat(keysApplied, ", ") or "none"))
end

-- "Cat Form (found)", "No form", "Leave alone", "Weapons kept out".
function ns.MacroFormText(form, how)
    if form == nil then
        return "Leave alone"
    elseif form == false then
        return "Weapons kept out"
    end
    local name = SPELL_SETS[form] or (form == 0 and "No form") or formName(form)
    return how == "found" and (name .. " (found)") or name
end

function ns.KeysApplied()
    return keysApplied or {}
end

-- After a change of weapons or of what a macro is for.
function ns.WeaponsChanged()
    ns.FixMacros()
    ns.SetKeys()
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
    db.macros = db.macros or {}
    ns.db = db
    ns.ApplyDrawSound()
    ns.RegisterSettings()
end

function handlers.PLAYER_ENTERING_WORLD()
    last.form = GetShapeshiftForm()
    last.mounted = IsMounted()
    last.stealthed = IsStealthed()
    ns.WeaponsChanged()
end

-- Macros may not be loaded yet at login: once they are, fixed again. Editing
-- one fires this too; a second pass finds nothing to change.
function handlers.UPDATE_MACROS()
    ns.FixMacros()
end

function handlers.UPDATE_SHAPESHIFT_FORMS()
    ns.SetKeys()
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
    if slot == WEAPON_SLOTS[1] or slot == WEAPON_SLOTS[2] then
        -- An empty slot gives no value at all, not nil: tostring() of none errors.
        trace(("equipped: slot %d now %s"):format(slot, tostring((GetInventoryItemID("player", slot)))))
    end
end

-- /bc mark: the last steps kept apart, so newer ones cannot push them out
-- before the saved file is written (a /reload or logout, at any time after).
local MARK_STEPS, MARKS = 60, 5

function ns.Mark(note)
    local steps = db.trace or {}
    local kept = {}
    for index = math.max(1, #steps - MARK_STEPS + 1), #steps do
        kept[#kept + 1] = steps[index]
    end
    db.marks = db.marks or {}
    table.insert(db.marks, { note = note ~= "" and note or nil, at = ("%.2f"):format(GetTime()), steps = kept })
    while #db.marks > MARKS do
        table.remove(db.marks, 1)
    end
    say(("marked: the last %d steps are kept (%d of %d marks). Reload or log out when you like."):format(
        #kept, #db.marks, MARKS))
end

-- What the game made of a form key's press: every cast and refusal in the next
-- 3 seconds. The user, 2026-12-30: mount to cat took more than one GCD since
-- the keys came. Drop with the rest of the trace.
local function spellText(spellID)
    if issecretvalue ~= nil and issecretvalue(spellID) then
        return "a secret spell"
    end
    return tostring(spellID and C_Spell.GetSpellName(spellID) or spellID)
end

-- In combat the game hides some numbers from addons ("secret values"):
-- comparing one is an error (BugSack, 2026-12-30, at a form key's press).
local function secret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- The cooldown a spell has left (the GCD among it): seconds, or only "on" or
-- "off" when the game keeps the numbers secret (isActive never is).
local function cooldownText(spell)
    local cooldown = spell ~= nil and not secret(spell) and C_Spell.GetSpellCooldown(spell)
    if not cooldown then
        return "unknown"
    end
    if secret(cooldown.duration) or secret(cooldown.startTime) then
        return cooldown.isActive and "on" or "off"
    end
    if cooldown.duration == 0 then
        return "0.00"
    end
    return ("%.2f"):format(math.max(0, cooldown.startTime + cooldown.duration - GetTime()))
end

-- Every cast of the player's is noted, with its spell's cooldown: the user,
-- 2026-12-30, saw a cast refused after a spell (Faerie Fire then Cat Form,
-- Nature's Grasp then Rejuvenation) with no form key in it.
local function traceCast(what, unit, spellID)
    if unit == "player" then
        trace(("%s: %s, form %d, cooldown %s"):format(what, spellText(spellID), GetShapeshiftForm(),
            cooldownText(spellID)))
    end
end

function handlers.UNIT_SPELLCAST_SENT(unit, _, _, spellID)
    traceCast("cast sent", unit, spellID)
end

function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
    traceCast("cast", unit, spellID)
end

function handlers.UNIT_SPELLCAST_FAILED(unit, _, spellID)
    traceCast("cast failed", unit, spellID)
end

function handlers.UNIT_SPELLCAST_INTERRUPTED(unit, _, spellID)
    traceCast("cast interrupted", unit, spellID)
end

function ns.KeyPressed(index, down)
    trace(("key %s: %s, form %d, mounted %s, cooldown %s"):format(down and "down" or "up",
        formName(index), GetShapeshiftForm(), tostring(IsMounted()), cooldownText(formName(index))))
end

function handlers.UI_ERROR_MESSAGE(_, message)
    trace("game error: " .. tostring(message))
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
    if macrosHeld then
        ns.FixMacros()
    end
    if keysHeld then
        ns.SetKeys()
    end
    if settingsHeld then
        settingsHeld = nil
        ns.OpenSettings()
    end
end

-- If the client protects page changes or weapon swaps in combat, hold them
-- until combat ends instead of failing on every shift.
function handlers.ADDON_ACTION_BLOCKED(name, func)
    if name ~= ADDON then
        return
    end
    if equipping then
        -- Out of combat a refusal is for the moment only: tried again next pass.
        trace(("blocked: %s"):format(tostring(func)))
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
        .. MAX_PAGE .. "|off>   /bc weapons <number> [off]   /bc macros   /bc makemacros"
        .. "   /bc drawsound <on|off>   /bc mark [note]   /bc reset")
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
        for name in pairs(db.macros) do
            ns.SetMacroForm(name, nil)
        end
        BarControlDB = defaults()
        db = BarControlDB
        ns.db = db
        ns.WeaponsChanged()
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
        local index = SPELL_SETS[words[2]] and words[2] or tonumber(words[2])
        if not index or (not SPELL_SETS[index] and (index < 0 or index > GetNumShapeshiftForms()))
            or (words[3] and words[3] ~= "off") then
            say("usage: /bc weapons <0-" .. GetNumShapeshiftForms() .. "|damage|healing> [off]")
            return
        end
        local what = SPELL_SETS[index] and ("casting " .. index .. " spells")
            or ("entering " .. formName(index))
        if words[3] == "off" then
            ns.ClearWeapons(index)
            say(what .. ": weapons left as they are")
            return
        end
        local saved = ns.SaveWeapons(index)
        say(what .. ": " .. (saved and ("puts on " .. weaponsText(saved)) or "no weapons on to save"))
    elseif words[1] == "makemacros" then
        ns.MakeMacros()
    elseif words[1] == "mark" then
        ns.Mark(input:match("^%s*%S+%s*(.-)%s*$"))
    elseif words[1] == "drawsound" and (words[2] == "on" or words[2] == "off") then
        ns.SetDrawSound(words[2] == "on")
        if not MuteSoundFile then
            say("this client cannot mute a sound: the weapon draw sound plays.")
        else
            say("the weapon draw sound is " .. (words[2] == "on" and "on" or "muted") .. ".")
        end
    elseif words[1] == "macros" then
        say("macros, and the form each is for (/bc macro <name> <form number|damage|healing|auto|off>)")
        for _, key in ipairs(SPELL_SET_ORDER) do
            print("  " .. SPELL_SETS[key] .. " put on: " .. (weaponsText(db.weapons[key]) or "no form's weapons"))
        end
        for _, macro in ipairs(ns.Macros()) do
            print("  " .. macro.name .. ": " .. ns.MacroFormText(macro.form, macro.how))
        end
        local keys = ns.KeysApplied()
        print("  form keys: " .. (#keys > 0 and table.concat(keys, ", ") or "not taken (no form has weapons)"))
    elseif words[1] == "macro" then
        -- The name keeps its case: macro names are matched exactly.
        local name, choice = input:match("^%s*%S+%s+(.-)%s+(%S+)%s*$")
        local found
        for _, macro in ipairs(ns.Macros()) do
            if name and macro.name:lower() == name:lower() then
                found = macro.name
            end
        end
        choice = choice and choice:lower()
        local form = choice and (SPELL_SETS[choice] and choice or tonumber(choice))
        if not found or not (choice == "auto" or choice == "off" or SPELL_SETS[form]
            or (form and form >= 0 and form <= GetNumShapeshiftForms())) then
            say("usage: /bc macro <name> <0-" .. GetNumShapeshiftForms()
                .. "|damage|healing|auto|off>; /bc macros lists them")
            return
        end
        if choice == "auto" then
            ns.SetMacroForm(found, nil)
        elseif choice == "off" then
            ns.SetMacroForm(found, false)
        else
            ns.SetMacroForm(found, form)
        end
        for _, macro in ipairs(ns.Macros()) do
            if macro.name == found then
                say(found .. ": " .. ns.MacroFormText(macro.form, macro.how))
            end
        end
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
