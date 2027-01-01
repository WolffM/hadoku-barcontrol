-- The rules: which page each event leaves the bar on.
local root = ...
local game = dofile(root .. "/tests/game.lua")(root)
local state, fire, slash, check = game.state, game.fire, game.slash, game.check

-- Out of the box: any form change goes to page 1, nothing else is set.
state.page = 2
fire("UPDATE_SHAPESHIFT_FORM")
check("the event with no change of form leaves the page", state.page == 2)
state.form = 1
fire("UPDATE_SHAPESHIFT_FORM")
check("shifting goes to page 1", state.page == 1)
state.page, state.form = 3, 0
fire("UPDATE_SHAPESHIFT_FORM")
check("shifting out goes to page 1", state.page == 1)

-- A form's own page wins over the shapeshift rule.
slash("form 2 4")
state.form = 2
fire("UPDATE_SHAPESHIFT_FORM")
check("form 2 has its own page", state.page == 4)
slash("form 2 off")
state.form = 0
fire("UPDATE_SHAPESHIFT_FORM")
state.page, state.form = 5, 2
fire("UPDATE_SHAPESHIFT_FORM")
check("form 2 cleared follows shapeshift again", state.page == 1)

slash("shapeshift off")
state.page, state.form = 2, 1
fire("UPDATE_SHAPESHIFT_FORM")
check("shapeshift off leaves the page", state.page == 2)
slash("shapeshift 1")

slash("combat 3")
-- The game locks things only after this event, as the fight starts.
fire("PLAYER_REGEN_DISABLED")
state.combat = true
check("entering combat", state.page == 3)
slash("nocombat 1")
state.combat = false
fire("PLAYER_REGEN_ENABLED")
check("leaving combat", state.page == 1)
slash("combat off")
slash("nocombat off")

slash("mount 6")
state.mounted = true
fire("PLAYER_MOUNT_DISPLAY_CHANGED")
check("mounting", state.page == 6)
state.mounted = false
fire("PLAYER_MOUNT_DISPLAY_CHANGED")
check("dismounting with no rule leaves the page", state.page == 6)

slash("stealth 2")
state.stealthed = true
fire("UPDATE_STEALTH")
check("entering stealth", state.page == 2)
slash("unstealth 5")
fire("UPDATE_STEALTH")
check("the stealth event with no change leaves the page", state.page == 2)
state.stealthed = false
fire("UPDATE_STEALTH")
check("leaving stealth", state.page == 5)

-- The client refuses a page change in combat: held, never tried, applied after.
state.blocked, state.combat, state.page, state.form = 0, true, 2, 3
fire("UPDATE_SHAPESHIFT_FORM")
check("in combat the page stays", state.page == 2)
state.form = 0
fire("UPDATE_SHAPESHIFT_FORM")
check("again: still no change", state.page == 2)
check("and the client is never asked", state.blocked == 0)
state.combat = false
fire("PLAYER_REGEN_ENABLED")
check("the held page is applied when combat ends", state.page == 1)

-- What the commands refuse.
slash("combat 9")
check("a page past the last is refused", BarControlDB.rules.combat == nil)
slash("combat 1.5")
check("half a page is refused", BarControlDB.rules.combat == nil)
slash("form 7 1")
check("a form the character lacks is refused", BarControlDB.forms[7] == nil)
slash("bogus 1")
check("an unknown rule is named", game.printedMatching("unknown rule 'bogus'") == 1)

slash("list")
check("list names every rule and form",
    game.printedMatching("^  %l+ %- ") == 7 and game.printedMatching("^  form %d") == 4)

slash("reset")
check("reset is the defaults",
    BarControlDB.rules.shapeshift == 1 and BarControlDB.rules.mount == nil
        and next(BarControlDB.forms) == nil)

game.finish()
