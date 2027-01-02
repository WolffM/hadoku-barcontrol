-- A stand-in for the parts of the game's API that Bar Control calls, and a
-- loader that runs the addon's files in the order its TOC lists them.
--   local game = dofile(root .. "/tests/game.lua")(root)
-- game.state is what the "game" is doing; game.fire(event, ...) sends an event
-- to the addon; game.slash(text) types /bc text; game.check(name, ok) records
-- a result and game.finish() exits non-zero if any failed. game.item(id, name)
-- makes an item link; state.equipped[slot] and state.bags[bag][slot] hold them;
-- game.runTimers() runs what C_Timer.After was given, game.settle() until none
-- is left.
return function(root)
    local state = {
        page = 1, form = 0, forms = 3, mounted = false, stealthed = false,
        combat = false,
        protectedEquip = false, -- the client refuses PickupInventoryItem in combat
        refuseEquip = false,    -- the client refuses PickupInventoryItem now (mid-cast)
        casting = false,
        printed = {},
        equipped = {},      -- [slot] = link
        bags = { [0] = {}, {}, {}, {}, {} },  -- [bag][slot] = link, 16 slots each
        locked = {},        -- [link] = true: the item cannot be picked up yet
        twoHanded = {},     -- [link] = true: equipping it empties the off hand
        cursor = nil,       -- { link = ..., bag = ..., slot = ... } or { link = ..., inv = ... }
        timers = {},
        macros = {},        -- { name =, body =, icon = } each; account macros, then character ones
        characterMacros = 0, -- how many of the last are the character's
        edits = 0,          -- EditMacro calls
        class = "DRUID",
        spellbook = {},     -- [name] = true: a spell C_Spell.PickupSpell finds
        actions = {},       -- [slot] = { kind, id }: a spell's id is its id or name
        bindings = {},      -- [command] = { key, ... }
        overrides = {},     -- [key] = button name: Bar Control's override bindings
    }
    local eventFrame
    local frames = {}
    local game = { state = state, frames = frames, settings = {} }

    function game.fire(event, ...)
        if eventFrame.events[event] then
            eventFrame.script(eventFrame, event, ...)
        end
    end

    function print(...)
        local parts = {}
        for i = 1, select("#", ...) do
            parts[i] = tostring((select(i, ...)))
        end
        state.printed[#state.printed + 1] = table.concat(parts, " ")
    end

    function GetActionBarPage() return state.page end
    function ChangeActionBarPage(page)
        if state.combat then
            state.blocked = (state.blocked or 0) + 1
            game.fire("ADDON_ACTION_BLOCKED", "BarControl", "ChangeActionBarPage()")
            return
        end
        state.page = page
    end
    function InCombatLockdown() return state.combat end
    function GetShapeshiftForm() return state.form end
    function GetNumShapeshiftForms() return state.forms end
    -- state.formSpells[index] is a form's spell id; otherwise 1000 + index.
    function GetShapeshiftFormInfo(index)
        return 1, false, true, state.formSpells and state.formSpells[index] or 1000 + index
    end
    -- state.formNames[index] names a form; otherwise "Form1001" and so on.
    C_Spell = {
        GetSpellName = function(id)
            if type(id) == "string" then return id end
            local index = id - 1000
            for i, spell in ipairs(state.formSpells or {}) do
                if spell == id then index = i end
            end
            return state.formNames and state.formNames[index] or ("Form" .. id)
        end,
        PickupSpell = function(name)
            if state.spellbook[name] then state.cursor = { spell = name } end
        end,
    }
    function UnitClass() return "Class", state.class end
    -- state.spec is the spec group in use, of state.specs; state.actions its bars.
    C_SpecializationInfo = { GetActiveSpecGroup = function() return state.spec or 1 end }
    function GetNumSpecGroups() return state.specs or 1 end
    function IsMounted() return state.mounted end
    function IsStealthed() return state.stealthed end
    SlashCmdList = {}

    function game.item(id, name)
        return ("|cff1eff00|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(id, name)
    end
    local function idOf(link) return link and tonumber(link:match("item:(%d+)")) end

    INVSLOT_MAINHAND, INVSLOT_OFFHAND = 16, 17
    NUM_BAG_SLOTS = 4
    function GetInventoryItemLink(_, slot) return state.equipped[slot] end
    -- An empty slot gives no value, as the game does: not even nil.
    function GetInventoryItemID(_, slot)
        local id = idOf(state.equipped[slot])
        if id then return id end
    end
    function IsInventoryItemLocked(slot)
        return state.equipped[slot] ~= nil and state.locked[state.equipped[slot]] == true
    end
    function CursorHasItem() return state.cursor ~= nil and state.cursor.link ~= nil end
    function CursorHasSpell() return state.cursor ~= nil and state.cursor.spell ~= nil end
    function ClearCursor() state.cursor = nil end
    C_Container = {
        GetContainerNumSlots = function() return 16 end,
        GetContainerNumFreeSlots = function(bag)
            local free = 0
            for slot = 1, 16 do
                if not state.bags[bag][slot] then free = free + 1 end
            end
            return free, state.bagFamily and state.bagFamily[bag] or 0
        end,
        GetContainerItemInfo = function(bag, slot)
            local link = state.bags[bag][slot]
            return link and { hyperlink = link, itemID = idOf(link), isLocked = state.locked[link] == true }
        end,
        PickupContainerItem = function(bag, slot)
            local link = state.bags[bag][slot]
            if link and not state.locked[link] then
                state.cursor = { link = link, bag = bag, slot = slot }
            end
        end,
    }
    ERR_INV_FULL = "Inventory is full."
    C_Item = {
        GetItemInfoInstant = function(link)
            return idOf(link), "Weapon", "Sword", state.twoHanded[link] and "INVTYPE_2HWEAPON" or "INVTYPE_WEAPON"
        end,
    }
    C_PaperDollInfo = { CursorCanGoInSlot = function(slot) return slot == 16 or slot == 17 end }
    local function freeBagSlot()
        for bag = 0, 4 do
            for slot = 1, 16 do
                if not state.bags[bag][slot] then return bag, slot end
            end
        end
    end
    -- The game's swap: what was in the slot goes where the cursor's item came
    -- from; a two-hander put in the main hand sends the off hand to a bag.
    function PickupInventoryItem(slot)
        local held = state.cursor
        if not held then
            if state.equipped[slot] then state.cursor = { link = state.equipped[slot], inv = slot } end
            return
        end
        if state.refuseEquip or (state.protectedEquip and state.combat) then
            state.blocked = (state.blocked or 0) + 1
            game.fire("ADDON_ACTION_BLOCKED", "BarControl", "PickupInventoryItem()")
            return
        end
        -- A two-hander sends the off hand to a bag: with none free, the game
        -- refuses and says so.
        if slot == 16 and state.twoHanded[held.link] and state.equipped[17] and not freeBagSlot() then
            state.fullErrors = (state.fullErrors or 0) + 1
            game.fire("UI_ERROR_MESSAGE", 3, ERR_INV_FULL)
            return
        end
        local old = state.equipped[slot]
        state.equipped[slot] = held.link
        if held.inv then
            state.equipped[held.inv] = old
        else
            state.bags[held.bag][held.slot] = old
        end
        state.cursor = nil
        if slot == 16 and state.twoHanded[held.link] and state.equipped[17] then
            local bag, bagSlot = freeBagSlot()
            state.bags[bag][bagSlot], state.equipped[17] = state.equipped[17], nil
        end
    end
    function GetTime() return state.time or 0 end
    function UnitCastingInfo() if state.casting then return "Summon Mount" end end
    function UnitChannelInfo() end
    function UnitIsDeadOrGhost() return state.dead == true end
    -- Macros: account ones from 1, the character's from 121, as the client
    -- numbers them (Constants.MacroConsts).
    Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
    UIParent = {}  -- only ever a parent
    local function macroAt(index)
        local account = #state.macros - state.characterMacros
        if index <= account then return state.macros[index] end
        return state.macros[account + index - 120]
    end
    function GetNumMacros()
        return #state.macros - state.characterMacros, state.characterMacros
    end
    function GetMacroInfo(index)
        local macro = macroAt(index)
        if macro then return macro.name, macro.icon or 134400, macro.body end
    end
    function EditMacro(index, name, _, body)
        if state.combat then error("EditMacro in combat") end
        local macro = macroAt(index)
        macro.name, macro.body = name or macro.name, body or macro.body
        state.edits = state.edits + 1
        game.fire("UPDATE_MACROS")
        return index
    end
    -- Deleting a macro: the buttons that held it go empty, the macros after it
    -- move down one, as the game numbers them.
    function DeleteMacro(index)
        if state.combat then error("DeleteMacro in combat") end
        local account = #state.macros - state.characterMacros
        local position = index <= account and index or account + index - 120
        table.remove(state.macros, position)
        if index > account then state.characterMacros = state.characterMacros - 1 end
        for slot, action in pairs(state.actions) do
            if action[1] == "macro" and action[2] == index then
                state.actions[slot] = nil
            elseif action[1] == "macro" and action[2] > index and (action[2] > 120) == (index > 120) then
                action[2] = action[2] - 1
            end
        end
        game.fire("UPDATE_MACROS")
    end
    function GetActionInfo(slot)
        local action = state.actions[slot]
        if action then return action[1], action[2] end
    end
    -- Placing what is in hand: the button's old action is picked up in turn.
    function PlaceAction(slot)
        if state.combat then error("PlaceAction in combat") end
        local held = state.cursor
        state.cursor = state.actions[slot] and { action = state.actions[slot] } or nil
        state.actions[slot] = held and (held.spell and { "spell", held.spell }
            or held.macro and { "macro", held.macro }) or nil
        state.placed = (state.placed or 0) + 1
    end
    function PickupMacro(index) state.cursor = { macro = index } end
    function GetCursorInfo()
        local held = state.cursor
        if held then return held.link and "item" or held.spell and "spell" or held.macro and "macro" or "action" end
    end
    -- Character macros are kept in order of name, as the game lists them: one
    -- made moves those after it, and the buttons holding them follow.
    function CreateMacro(name, icon, body, perCharacter)
        if state.combat then error("CreateMacro in combat") end
        assert(perCharacter, "only character macros are made")
        assert(#name <= 16, "macro names hold 16 characters")
        local account = #state.macros - state.characterMacros
        local position = #state.macros + 1
        for i = account + 1, #state.macros do
            if state.macros[i].name > name then position = i break end
        end
        table.insert(state.macros, position, { name = name, body = body, icon = icon })
        state.characterMacros = state.characterMacros + 1
        local index = 120 + position - account
        for _, action in pairs(state.actions) do
            if action[1] == "macro" and action[2] >= index then action[2] = action[2] + 1 end
        end
        state.made = (state.made or 0) + 1
        game.fire("UPDATE_MACROS")
        return index
    end
    function game.body(name)
        for _, macro in ipairs(state.macros) do
            if macro.name == name then return macro.body end
        end
    end
    function game.macroIndex(name)
        local account = #state.macros - state.characterMacros
        for i = account + 1, #state.macros do
            if state.macros[i].name == name then return 120 + i - account end
        end
    end
    function GetBindingKey(command)
        return unpack(state.bindings[command] or {})
    end
    function SetOverrideBindingClick(_, _, key, button)
        if state.combat then error("SetOverrideBindingClick in combat") end
        state.overrides[key] = button
    end
    function ClearOverrideBindings()
        if state.combat then error("ClearOverrideBindings in combat") end
        state.clears = (state.clears or 0) + 1
        state.overrides = {}
    end
    -- What the key's button would run.
    function game.keyMacro(key)
        local button = state.overrides[key] and _G[state.overrides[key]]
        return button and button.attributes.type == "macro" and button.attributes.macrotext
    end

    -- state.muted[file] = true while muted.
    state.muted = {}
    function MuteSoundFile(file) state.muted[file] = true end
    function UnmuteSoundFile(file) state.muted[file] = nil end

    C_Timer = { After = function(_, fn) state.timers[#state.timers + 1] = fn end }
    function game.runTimers()
        local due = state.timers
        state.timers = {}
        for _, fn in ipairs(due) do fn() end
    end
    -- Every timer, and the ones they set, until none is left (or 100 rounds).
    function game.settle()
        for _ = 1, 100 do
            if #state.timers == 0 then return end
            game.runTimers()
        end
    end

    -- Any method a widget is asked for exists and does nothing, except the few
    -- the tests read back.
    local function widget(kind, template)
        local w = { kind = kind, template = template, scripts = {}, shown = true, attributes = {} }
        function w:SetAttribute(key, value) self.attributes[key] = value end
        function w:Show() self.shown = true end
        function w:Hide() self.shown = false end
        function w:SetScript(name, fn) self.scripts[name] = fn end
        function w:SetupMenu(build) self.menu = build end
        function w:SetText(text) self.text = text end
        function w:SetShown(shown) self.shown = shown end
        function w:CreateFontString() return widget("FontString") end
        if template == "UICheckButtonTemplate" then
            w.Text = widget("FontString")
            function w:SetChecked(checked) self.checked = checked and true or false end
            function w:GetChecked() return self.checked end
        end
        return setmetatable(w, { __index = function() return function() end end })
    end

    -- The addon's first frame is the one it listens for events on.
    function CreateFrame(kind, name, _, template)
        if not eventFrame then
            eventFrame = { events = {} }
            function eventFrame:RegisterEvent(event) self.events[event] = true end
            function eventFrame:SetScript(_, fn) self.script = fn end
            return eventFrame
        end
        local w = widget(kind, template)
        if name then _G[name] = w end
        frames[#frames + 1] = w
        return w
    end

    Settings = {
        RegisterCanvasLayoutCategory = function(panel, name)
            game.settings.panel, game.settings.name = panel, name
            return { GetID = function() return 42 end }
        end,
        RegisterAddOnCategory = function() game.settings.registered = true end,
        OpenToCategory = function(id) game.settings.opened = id end,
    }

    -- The choices a dropdown offers: { label, isSelected, select } each.
    function game.menu(dropdown)
        local items, rootDescription = {}, {}
        function rootDescription:CreateRadio(label, isSelected, select)
            items[#items + 1] = { label = label, isSelected = isSelected, select = select }
        end
        dropdown.menu(dropdown, rootDescription)
        return items
    end

    function game.selected(dropdown)
        local labels = {}
        for _, item in ipairs(game.menu(dropdown)) do
            if item.isSelected() then labels[#labels + 1] = item.label end
        end
        return table.concat(labels, ",")
    end

    function game.choose(dropdown, label)
        for _, item in ipairs(game.menu(dropdown)) do
            if item.label == label then item.select() return end
        end
        error("no choice '" .. label .. "'")
    end

    function game.dropdowns()
        local found = {}
        for _, frame in ipairs(frames) do
            if frame.kind == "DropdownButton" then found[#found + 1] = frame end
        end
        return found
    end

    function game.checkboxes()
        local found = {}
        for _, frame in ipairs(frames) do
            if frame.template == "UICheckButtonTemplate" then found[#found + 1] = frame end
        end
        return found
    end

    function game.slash(text) SlashCmdList.BARCONTROL(text) end

    function game.printedMatching(pattern)
        local count = 0
        for _, line in ipairs(state.printed) do
            if line:find(pattern) then count = count + 1 end
        end
        return count
    end

    local failed = 0
    function game.check(name, ok)
        io.write(ok and "ok   " or "FAIL ", name, "\n")
        if not ok then failed = failed + 1 end
    end
    function game.finish()
        if failed > 0 then
            io.write(failed, " failed\n")
            os.exit(1)
        end
    end

    -- Load the files the TOC lists, in its order, as the game does: each gets
    -- the addon's name and one table they all share.
    local namespace = {}
    for line in io.lines(root .. "/BarControl/BarControl.toc") do
        local file = line:match("^([%w_]+%.lua)%s*$")
        if file then
            assert(loadfile(root .. "/BarControl/" .. file))("BarControl", namespace)
        end
    end
    game.fire("ADDON_LOADED", "SomeOtherAddon")
    game.fire("ADDON_LOADED", "BarControl")
    game.fire("PLAYER_ENTERING_WORLD")
    return game
end
