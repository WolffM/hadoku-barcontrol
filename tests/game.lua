-- A stand-in for the parts of the game's API that Bar Control calls, and a
-- loader that runs the addon's files in the order its TOC lists them.
--   local game = dofile(root .. "/tests/game.lua")(root)
-- game.state is what the "game" is doing; game.fire(event, ...) sends an event
-- to the addon; game.slash(text) types /bc text; game.check(name, ok) records
-- a result and game.finish() exits non-zero if any failed.
return function(root)
    local state = {
        page = 1, form = 0, forms = 3, mounted = false, stealthed = false,
        combat = false,
        protected = false,  -- the client refuses ChangeActionBarPage in combat
        printed = {},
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
        if state.protected and state.combat then
            game.fire("ADDON_ACTION_BLOCKED", "BarControl", "ChangeActionBarPage()")
            return
        end
        state.page = page
    end
    function InCombatLockdown() return state.combat end
    function GetShapeshiftForm() return state.form end
    function GetNumShapeshiftForms() return state.forms end
    function GetShapeshiftFormInfo(index) return 1, false, true, 1000 + index end
    C_Spell = { GetSpellName = function(id) return "Form" .. id end }
    function IsMounted() return state.mounted end
    function IsStealthed() return state.stealthed end
    SlashCmdList = {}

    -- Any method a widget is asked for exists and does nothing, except the few
    -- the tests read back.
    local function widget(kind, template)
        local w = { kind = kind, template = template, scripts = {}, shown = true }
        function w:SetScript(name, fn) self.scripts[name] = fn end
        function w:SetupMenu(build) self.menu = build end
        function w:SetText(text) self.text = text end
        function w:SetShown(shown) self.shown = shown end
        function w:CreateFontString() return widget("FontString") end
        return setmetatable(w, { __index = function() return function() end end })
    end

    -- The addon's first frame is the one it listens for events on.
    function CreateFrame(kind, _, _, template)
        if not eventFrame then
            eventFrame = { events = {} }
            function eventFrame:RegisterEvent(event) self.events[event] = true end
            function eventFrame:SetScript(_, fn) self.script = fn end
            return eventFrame
        end
        local w = widget(kind, template)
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
