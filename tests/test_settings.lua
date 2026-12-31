-- The page under Options > AddOns: a dropdown per rule and per form, and the
-- weapons each form puts on.
local root = ...
local game = dofile(root .. "/tests/game.lua")(root)
local state, fire, slash, check = game.state, game.fire, game.slash, game.check

check("the page is registered", game.settings.registered and game.settings.name == "Bar Control")
state.combat = true
slash("")
check("/bc in combat does not try it", game.settings.opened == nil
    and game.printedMatching("opens when combat ends") == 1)
state.combat = false
fire("PLAYER_REGEN_ENABLED")
check("and opens it when combat ends", game.settings.opened == 42)
game.settings.opened = nil
fire("PLAYER_REGEN_ENABLED")
check("once", game.settings.opened == nil)
slash("")
check("/bc alone opens it", game.settings.opened == 42)

local panel = game.settings.panel
panel.scripts.OnShow(panel)
local dropdowns = game.dropdowns()
-- Seven rules, then "no form" and the character's three forms.
check("a dropdown per rule and per form", #dropdowns == 11)
check("each offers nothing and six pages", #game.menu(dropdowns[1]) == 7)
check("shapeshift starts on page 1", game.selected(dropdowns[1]) == "Page 1")
check("combat starts on nothing", game.selected(dropdowns[2]) == "Do nothing")

game.choose(dropdowns[2], "Page 5")
check("choosing a page sets the rule",
    BarControlDB.rules.combat == 5 and game.selected(dropdowns[2]) == "Page 5")
game.choose(dropdowns[2], "Do nothing")
check("choosing nothing clears it", BarControlDB.rules.combat == nil)

-- dropdowns[8] is "no form", [9] the first form.
check("a form starts on the shapeshift rule",
    game.selected(dropdowns[9]) == "Same as any form")
game.choose(dropdowns[9], "Page 3")
check("choosing a page for a form sets it", BarControlDB.forms[1] == 3)
state.page, state.form = 2, 1
fire("UPDATE_SHAPESHIFT_FORM")
check("and the rule then applies", state.page == 3)

-- The weapon draw sound is muted from the start; the box, or /bc drawsound,
-- brings it back.
check("the draw sound is muted at login", state.muted[567473] and state.muted[569839])
local mute = game.checkboxes()[1]
check("and the box says so", mute and mute.checked == true and mute.Text.text == "Mute the weapon draw sound")
mute.checked = false
mute.scripts.OnClick(mute)
check("unticked, it plays again, and is kept", not state.muted[567473] and BarControlDB.drawSound == true)
slash("drawsound off")
check("/bc drawsound off mutes it", state.muted[567473] and BarControlDB.drawSound == nil)
panel.scripts.OnShow(panel)
check("and the box shows it", mute.checked == true)
slash("drawsound on")
check("/bc drawsound on plays it", not state.muted[567430] and BarControlDB.drawSound == true)
slash("drawsound off")

-- Each form's row shows its weapons, with buttons to save and clear them.
local function formRows()
    local rows = {}
    for _, frame in ipairs(game.frames) do
        if rawget(frame, "weapons") and not rawget(frame, "spellSet") then rows[#rows + 1] = frame end
    end
    return rows
end
local rows = formRows()
check("each form's row says it leaves the weapons", #rows == 4
    and rows[2].weapons.text == "Leave as they are")
check("form rows are named by the form", rows[1].label.text == "No form"
    and rows[2].label.text == "Form1001")
state.equipped[16] = game.item(12784, "Arcanite Reaper")
rows[2].save.scripts.OnClick(rows[2].save)
check("Use equipped saves and shows it", BarControlDB.weapons[1][16] == state.equipped[16]
    and rows[2].weapons.text == "Arcanite Reaper")
rows[2].clear.scripts.OnClick(rows[2].clear)
check("Clear forgets it", BarControlDB.weapons[1] == nil
    and rows[2].weapons.text == "Leave as they are")
slash("weapons 2")
panel.scripts.OnShow(panel)
check("weapons saved from chat show when the page opens",
    rows[3].weapons.text == "Arcanite Reaper")

-- The Macros page's rows for damage and healing spells' weapons.
local sets = {}
for _, frame in ipairs(game.frames) do
    if rawget(frame, "spellSet") then sets[frame.spellSet] = frame end
end
game.settings.subpanel.scripts.OnShow(game.settings.subpanel)
check("the Macros page has a row for damage and for healing spells",
    sets.damage and sets.healing and sets.healing.weapons.text == "No form's weapons")
state.equipped[16] = game.item(22394, "Staff of Metanoia")
sets.healing.save.scripts.OnClick(sets.healing.save)
check("Use equipped saves healing spells' weapons", BarControlDB.weapons.healing[16] == state.equipped[16]
    and sets.healing.weapons.text == "Staff of Metanoia")
sets.healing.clear.scripts.OnClick(sets.healing.clear)
check("Clear forgets them", BarControlDB.weapons.healing == nil)

slash("reset")
check("the page follows a reset from chat",
    game.selected(dropdowns[9]) == "Same as any form"
        and game.selected(dropdowns[1]) == "Page 1")

-- A character that gains a form gets a row the next time the page is shown;
-- one that loses forms has the extra rows hidden.
state.forms = 4
panel.scripts.OnShow(panel)
check("a new form gets a dropdown", #game.dropdowns() == 12)
state.forms = 1
panel.scripts.OnShow(panel)
local rows = 0
for _, frame in ipairs(game.frames) do
    -- rawget: a stand-in widget answers any other name with a function.
    if rawget(frame, "label") and frame.shown and not rawget(frame, "spellSet") then rows = rows + 1 end
end
check("rows of forms no longer had are hidden", rows == 7 + 2)

game.finish()
