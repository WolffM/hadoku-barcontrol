-- The page under Options > AddOns: a dropdown per rule and per form.
local root = ...
local game = dofile(root .. "/tests/game.lua")(root)
local state, fire, slash, check = game.state, game.fire, game.slash, game.check

check("the page is registered", game.settings.registered and game.settings.name == "Bar Control")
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
    game.selected(dropdowns[9]) == "Same as any form change")
game.choose(dropdowns[9], "Page 3")
check("choosing a page for a form sets it", BarControlDB.forms[1] == 3)
state.page, state.form = 2, 1
fire("UPDATE_SHAPESHIFT_FORM")
check("and the rule then applies", state.page == 3)

slash("reset")
check("the page follows a reset from chat",
    game.selected(dropdowns[9]) == "Same as any form change"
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
    if rawget(frame, "label") and frame.shown then rows = rows + 1 end
end
check("rows of forms no longer had are hidden", rows == 7 + 2)

game.finish()
