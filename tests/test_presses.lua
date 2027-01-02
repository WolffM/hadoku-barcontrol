-- The game refuses an addon's page change in combat, but a press may make one:
-- the stance bar's keys press Bar Control's buttons, and the bar buttons
-- holding a form's spell take a macro of Bar Control's, each changing the page
-- and then casting the form.
local root = ...
local game = dofile(root .. "/tests/game.lua")(root)
local state, fire, check, slash = game.state, game.fire, game.check, game.slash

state.formNames = { "Dire Bear Form", "Aquatic Form", "Cat Form" }
state.bindings = { SHAPESHIFTBUTTON1 = { "F1" }, SHAPESHIFTBUTTON3 = { "F3", "SHIFT-3" } }
-- The player's own character macros: "Rejuv" sorts before the ones made, "zz"
-- after, so a macro made moves it.
state.macros = {
    { name = "Account", body = "/cast Thorns" },
    { name = "Rejuv", body = "#showtooltip\n/cast Rejuvenation" },
    { name = "zz", body = "/dance" },
}
state.characterMacros = 2
-- Bear on button 1 and on the cat bar; cat on button 2; Claw and the player's
-- "zz" elsewhere.
state.actions = {
    [1] = { "spell", 1001 }, [2] = { "spell", 1003 }, [5] = { "spell", "Claw" },
    [6] = { "macro", 122 }, [73] = { "spell", 1001 },
}
fire("PLAYER_ENTERING_WORLD")
game.settle()

check("each stance key presses its form's button",
    state.overrides.F1 == "BarControlForm1" and state.overrides.F3 == "BarControlForm3"
    and state.overrides["SHIFT-3"] == "BarControlForm3")
check("which changes the page, then casts the form",
    game.keyMacro("F1") == "/changeactionbar 1\n/cast Dire Bear Form"
    and game.keyMacro("F3") == "/changeactionbar 1\n/cast Cat Form")
check("a form without a key binds nothing", state.overrides.F2 == nil)

local bear, cat = game.macroIndex("~Dire Bear Form"), game.macroIndex("~Cat Form")
check("a macro for each form on a button",
    game.body("~Dire Bear Form") == "#showtooltip Dire Bear Form\n/changeactionbar 1\n/cast Dire Bear Form"
    and game.body("~Cat Form") == "#showtooltip Cat Form\n/changeactionbar 1\n/cast Cat Form")
check("none for a form on no button", game.body("~Aquatic Form") == nil)
check("the buttons hold them, read after both were made",
    state.actions[1][1] == "macro" and state.actions[1][2] == bear
    and state.actions[73][2] == bear and state.actions[2][2] == cat)
check("the player's macro on a button still points at it",
    state.actions[6][1] == "macro" and GetMacroInfo(state.actions[6][2]) == "zz")
check("other buttons are left", state.actions[5][2] == "Claw")
check("nothing is left in hand", state.cursor == nil)

-- Each form change fires UPDATE_SHAPESHIFT_FORMS: nothing is bound or made again.
local clears, made = state.clears, state.made
fire("UPDATE_SHAPESHIFT_FORMS")
fire("PLAYER_ENTERING_WORLD")
game.settle()
check("not bound again without a change", state.clears == clears)
check("nor made again", state.made == made)

-- Cat's own page, and one for no form: a press in cat leaves it, so no form's.
slash("form 3 2")
slash("form 0 4")
check("a form's page, and no form's when the press leaves it",
    game.keyMacro("F3") == "/changeactionbar [form:3] 4; 2\n/cast Cat Form"
    and game.keyMacro("F1") == "/changeactionbar [form:1] 4; 1\n/cast Dire Bear Form")
check("the macros follow",
    game.body("~Cat Form") == "#showtooltip Cat Form\n/changeactionbar [form:3] 4; 2\n/cast Cat Form")
slash("form 0 off")
slash("shapeshift off")
check("with no page for leaving, only entering changes it",
    game.keyMacro("F3") == "/changeactionbar [noform:3] 2\n/cast Cat Form")

-- No page anywhere: the keys are the game's again, the macros only cast.
slash("form 3 off")
check("no page: the keys are the game's", next(state.overrides) == nil)
check("and the macros only cast", game.body("~Cat Form") == "#showtooltip Cat Form\n/cast Cat Form"
    and state.actions[2][1] == "macro")

-- A change in combat waits for its end: binding and editing are refused then.
state.combat = true
slash("shapeshift 1")
check("in combat nothing is bound", next(state.overrides) == nil)
state.combat = false
fire("PLAYER_REGEN_ENABLED")
check("it is, once combat ends", game.keyMacro("F1") == "/changeactionbar 1\n/cast Dire Bear Form"
    and game.body("~Cat Form") == "#showtooltip Cat Form\n/changeactionbar 1\n/cast Cat Form")

-- A spell the player drags onto a bar takes the macro; while something is in
-- hand, nothing is placed.
state.actions[9] = { "spell", 1003 }
state.cursor = { link = "Kris" }
fire("UPDATE_SHAPESHIFT_FORMS")
check("something in hand: the button waits", state.actions[9][1] == "spell" and state.cursor.link == "Kris")
state.cursor = nil
game.settle()
check("then takes the macro", state.actions[9][1] == "macro" and state.actions[9][2] == game.macroIndex("~Cat Form"))

-- The other spec's bars: its buttons take the macros made already.
state.spec, state.actions = 2, { [3] = { "spell", 1003 }, [4] = { "spell", 1002 } }
made = state.made
fire("ACTIVE_TALENT_GROUP_CHANGED")
game.settle()
check("the other spec's buttons take the macro", state.actions[3][1] == "macro"
    and state.actions[3][2] == game.macroIndex("~Cat Form"))
check("a form first seen there gets its own", state.made == made + 1
    and state.actions[4][2] == game.macroIndex("~Aquatic Form"))

-- No room for another character macro: said, and the spell stays.
state.characterMacros, state.macros = 30, {}
for i = 1, 30 do state.macros[i] = { name = ("m%02d"):format(i), body = "/dance" } end
state.actions = { [1] = { "spell", 1001 } }
fire("UPDATE_SHAPESHIFT_FORMS")
check("a full list is said", game.printedMatching("no room for a macro of Dire Bear Form") == 1
    and state.actions[1][1] == "spell")

game.finish()
