-- Macros and form keys: the /equipslot lines each macro carries for the form it
-- is for, and the stance bar's keys pressing Bar Control's own buttons. The
-- macros are the user's druid's, as the game saved them (macros-cache.txt).
local root = ...
local game = dofile(root .. "/tests/game.lua")(root)
local state, fire, slash, check = game.state, game.fire, game.slash, game.check

local force = game.item(19323, "The Unstoppable Force")
local lobotomizer = game.item(19324, "The Lobotomizer")
local lei = game.item(19312, "Lei of the Lifegiver")
state.twoHanded[force] = true

state.forms = 4
state.formNames = { "Dire Bear Form", "Aquatic Form", "Cat Form", "Travel Form" }
state.formSpells = { 9634, 1066, 768, 783 }
-- The spells the macros cast, by the ids the game gives; Spells.lua (the game's
-- tables) says which take the druid out of a form.
state.spellIDs = {
    ["Entangling Roots"] = 339, Rejuvenation = 774, Claw = 1082, Pounce = 9005,
    ["Feral Charge"] = 16979, Prowl = 5215, Dash = 1850, Enrage = 5229, Growl = 6795,
    Barkskin = 22812, Moonfire = 8921,
}
state.bindings = {
    SHAPESHIFTBUTTON1 = { "F1" }, SHAPESHIFTBUTTON2 = { "F2" }, SHAPESHIFTBUTTON3 = { "F3" },
    SHAPESHIFTBUTTON4 = { "F4" }, SHAPESHIFTBUTTON5 = { "F5" },
}
local function macro(name, body) return { name = name, body = body } end
state.macros = {
    macro("Charge", "#showtooltip Feral Charge\n/cast [noform:3] Cat Form; Feral Chargel"),
    macro("Charge", "#showtooltip Feral Charge\n/cast [noform:1] Dire Bear Form; Feral Charge"),
    macro("Dash", "#showtooltip Dash\n/cancelform [noform:3]\n/cast [noform:3] Cat Form\n/cast Dash"),
    macro("Engtangle", "#showtooltip\n/cast [target=mouseover,harm,nodead][harm,nodead] Entangling Roots"),
    macro("Enrage", "#showtooltip Enrage\n/cast [noform:1] Dire Bear Form; Enrage"),
    macro("Growl", "#showtooltip Growl\n/cast [noform:1] Dire Bear Form; Growl"),
    macro("Pounce", "#showtooltip\n/cast [stealth] Pounce; Claw"),
    macro("Rejuv", "#showtooltip\n/cast  [target=mouseover,help,nodead][help,nodead][target=player] Rejuvenation"),
    macro("Stealth", "#showtooltip Prowl\n/cast [noform:3] Cat Form; [nocombat,nostealth]\n/cast Prowl"),
    -- A warrior's, shared on the account, with lines from that character.
    macro("Shield", "/equipslot [noform:2] 17 Draconian Deflector\n/cast Defensive Stance"),
    -- The druid's own (a character macro).
    macro("Bear", "/cast Dire Bear Form"),
}
state.characterMacros = 1
local before = {}
for _, m in ipairs(state.macros) do before[#before + 1] = m.body end

local function gear(main, off, ...)
    state.equipped[16], state.equipped[17] = main, off
    state.bags = { [0] = { ... }, {}, {}, {}, {} }
end

-- With no weapons saved nothing is touched, and the keys stay the game's.
fire("PLAYER_ENTERING_WORLD")
check("no weapons: no macro is edited", state.edits == 0)
check("no weapons: the keys are the game's", next(state.overrides) == nil)

-- Bear and cat with the two-hander, no form with the Lobotomizer and Lei.
gear(force, nil)
slash("weapons 1")
slash("weapons 3")
gear(lobotomizer, lei)
slash("weapons 0")

local cat = "/equipslot [noform:3] 16 The Unstoppable Force"
local bear = "/equipslot [noform:1] 16 The Unstoppable Force"
check("cat's Charge gets cat's weapon before the cast", state.macros[1].body ==
    "#showtooltip Feral Charge\n" .. cat .. "\n/cast [noform:3] Cat Form; Feral Chargel")
check("bear's Charge gets bear's", state.macros[2].body ==
    "#showtooltip Feral Charge\n" .. bear .. "\n/cast [noform:1] Dire Bear Form; Feral Charge")
check("Dash gets it before the line casting cat form", state.macros[3].body ==
    "#showtooltip Dash\n/cancelform [noform:3]\n" .. cat .. "\n/cast [noform:3] Cat Form\n/cast Dash")
check("Stealth too", state.macros[9].body:find(cat .. "\n/cast [noform:3] Cat Form;", 1, true) == 1
    + #"#showtooltip Prowl\n")
check("Enrage and Growl get bear's", state.macros[5].body:find(bear, 1, true)
    and state.macros[6].body:find(bear, 1, true))
check("a character macro is found too", state.macros[11].body == bear .. "\n/cast Dire Bear Form")
check("a macro that casts no form and no caster spell is left", state.macros[7].body == before[7])
local caster = "/equipslot [] 16 The Lobotomizer\n/equipslot [] 17 Lei of the Lifegiver\n"
check("Entangling Roots takes the druid out of forms: the macro is for no form",
    state.macros[4].body == "#showtooltip Entangling Roots\n" .. caster
        .. "/cast [target=mouseover,harm,nodead][harm,nodead] Entangling Roots")
-- Rejuvenation can be cast in Tree of Life only, a form this druid lacks.
check("so is Rejuvenation's", state.macros[8].body == "#showtooltip Rejuvenation\n" .. caster
    .. "/cast  [target=mouseover,help,nodead][help,nodead][target=player] Rejuvenation")
check("another character's macro keeps its lines", state.macros[10].body == before[10])
check("the change is said", game.printedMatching("weapons updated in") >= 1)

-- Rewriting is the same every time: a /reload changes nothing more.
local edits = state.edits
fire("PLAYER_ENTERING_WORLD")
fire("UPDATE_MACROS")
check("a reload edits nothing more", state.edits == edits)

-- A bare #showtooltip would show the first weapon now: it names the spell. Two
-- spells by condition keep them, as #showtooltip takes /cast's conditions.
state.spellIDs.Rebirth = 20484
state.macros[12] = macro("Revive", "#showtooltip\n/cast [combat,@mouseover,help,dead][combat] Rebirth; [target=mouseover,help,dead][] Revive")
state.macros[13] = macro("Longer", "#showtooltip\n/cast [combat,@mouseover,help,dead,nochanneling,nomounted][combat,nomounted] Rebirth;"
    .. " [target=mouseover,help,dead,nomounted][nomounted] Revive\n/say " .. ("x"):rep(10))
state.characterMacros = state.characterMacros + 2
fire("UPDATE_MACROS")
-- The user's Revive: all its conditions would pass 255 characters (259).
check("a macro of two spells keeps their conditions in its tooltip, the target's left out to fit",
    state.macros[12].body == "#showtooltip [combat] Rebirth; Revive\n" .. caster
    .. "/cast [combat,@mouseover,help,dead][combat] Rebirth; [target=mouseover,help,dead][] Revive")
check("without room for them, it names the first", state.macros[13].body:find("^#showtooltip Rebirth\n") ~= nil
    and #state.macros[13].body <= 255)
table.remove(state.macros, 13)
table.remove(state.macros, 12)
state.characterMacros = state.characterMacros - 2

-- Set by hand to no form, the same lines.
slash("macro rejuv 0")
check("a macro set to no form gets its weapons when leaving any form", state.macros[8].body ==
    "#showtooltip Rejuvenation\n/equipslot [] 16 The Lobotomizer\n/equipslot [] 17 Lei of the Lifegiver\n"
    .. "/cast  [target=mouseover,help,nodead][help,nodead][target=player] Rejuvenation")
check("and is kept by name", BarControlDB.macros.Rejuv == 0)

-- New weapons for cat: the lines are replaced, never added to.
local claws = game.item(13399, "Gargoyle Shredder Talons")
gear(claws, nil)
slash("weapons 3")
check("cat's macros take the new weapon in place of the old", state.macros[1].body ==
    "#showtooltip Feral Charge\n/equipslot [noform:3] 16 Gargoyle Shredder Talons\n"
    .. "/cast [noform:3] Cat Form; Feral Chargel")
check("bear's are untouched", state.macros[2].body:find(bear, 1, true) ~= nil)

-- Cat's weapons cleared: its lines go.
slash("weapons 3 off")
check("clearing a form's weapons takes its lines out", state.macros[1].body == before[1]
    and state.macros[3].body == before[3])

-- Kept out by hand: a macro that casts bear form loses its lines.
slash("macro growl off")
check("off keeps a macro's weapons out", state.macros[6].body == before[6]
    and BarControlDB.macros.Growl == false)
slash("macro growl auto")
check("auto finds its form again", state.macros[6].body:find(bear, 1, true) ~= nil
    and BarControlDB.macros.Growl == nil)
slash("macro pounce 0")
check("a macro set by hand to no form gets the lines", state.macros[7].body:find(caster, 1, true) ~= nil)
slash("macro pounce auto")
check("set back to auto, a macro that casts no form is left clean, its tooltip named",
    state.macros[7].body == "#showtooltip [stealth] Pounce; Claw\n/cast [stealth] Pounce; Claw")
slash("macro nosuch 1")
check("an unknown macro is refused", game.printedMatching("usage: /bc macro") == 1)

-- A macro without room for the lines is left, and said.
state.macros[12] = macro("Long", "/cast Dire Bear Form\n" .. ("-- "):rep(80))
state.characterMacros = 2
fire("UPDATE_MACROS")
check("a macro past 255 characters is left", state.macros[12].body:find("^/cast") ~= nil
    and game.printedMatching("no room for the weapons in Long") == 1)
table.remove(state.macros, 12)
state.characterMacros = 1

-- The list.
slash("macros")
check("macros lists each with its form", game.printedMatching("^  Charge: Dire Bear Form %(found%)") == 1
    and game.printedMatching("^  Rejuv: No form$") == 1
    and game.printedMatching("^  Engtangle: Damage spells %(found%)$") == 1
    and game.printedMatching("^  Pounce: Leave alone$") == 1)
check("and the keys taken", game.printedMatching("form keys: F1 Dire Bear Form, F2 Aquatic Form") == 1)

-- The keys: F1-F4 press Bar Control's buttons; F5 has no form.
check("each form key is taken", state.overrides.F1 == "BarControlForm1"
    and state.overrides.F3 == "BarControlForm3" and state.overrides.F5 == nil)
check("bear's key: caster weapons when leaving, bear's when entering, then the cast",
    game.keyMacro("F1") == "/equipslot [form:1] 16 The Lobotomizer\n"
        .. "/equipslot [form:1] 17 Lei of the Lifegiver\n"
        .. bear .. "\n/cast Dire Bear Form")
check("a form without weapons still leaves to the caster's",
    game.keyMacro("F3") == "/equipslot [form:3] 16 The Lobotomizer\n"
        .. "/equipslot [form:3] 17 Lei of the Lifegiver\n/cast Cat Form")
check("the key's button is a secure macro button", BarControlForm1.template == "SecureActionButtonTemplate"
    and BarControlForm1.attributes.type == "macro")

-- A press is traced, with what the game made of it for 3 seconds after.
local function traced(pattern)
    return table.concat(BarControlDB.trace, "\n"):find(pattern) ~= nil
end
state.time = 100
state.mounted, state.cooldowns = true, { ["Cat Form"] = 100.5 }
BarControlForm3.scripts.PreClick(BarControlForm3, "LeftButton", true)
check("a form key's press is traced", traced("key down: Cat Form, form 0, mounted true, cooldown 0%.50"))
state.secretCooldowns = true
BarControlForm3.scripts.PreClick(BarControlForm3, "LeftButton", false)
check("in combat its cooldown is secret: only whether it is on", traced("key up: Cat Form, form 0, mounted true, cooldown on"))
fire("UNIT_SPELLCAST_SENT", "player", "", "guid", game.SECRET)
check("and a secret spell is named so", traced("cast sent: a secret spell, form 0, cooldown unknown"))
state.secretCooldowns = nil
fire("UNIT_SPELLCAST_FAILED", "player", "guid", 768)
fire("UI_ERROR_MESSAGE", 50, "Spell is not ready yet.")
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 768)
fire("UNIT_SPELLCAST_SUCCEEDED", "target", "guid", 99)
check("so is what the game did of it", traced("cast failed: Cat Form") and traced("game error: Spell is not ready yet.")
    and traced("cast: Cat Form") and not traced("cast: Form99"))
-- A two-hander going on empties the off hand: the game gives no value then.
state.equipped[17] = nil
fire("PLAYER_EQUIPMENT_CHANGED", 17)
check("an emptied slot is traced, not an error", traced("equipped: slot 17 now nil"))
state.time = state.time + 4
fire("UNIT_SPELLCAST_SENT", "player", "", "guid", 5487)
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 5487)
check("any cast is traced, sent and done, with the form and cooldown",
    traced("cast sent: Form5487, form %d+, cooldown 0%.00") and traced("cast: Form5487"))
fire("UI_ERROR_MESSAGE", 50, "Not yet.")
check("and any error", traced("game error: Not yet."))
state.mounted, state.cooldowns = false, nil

-- The Macros page: a row per macro, its dropdown the same choice.
check("the Macros page is under Bar Control", game.settings.subname == "Macros")
local page = game.settings.subpanel
page.scripts.OnShow(page)
local rows = {}
for _, frame in ipairs(game.frames) do
    if rawget(frame, "macro") and frame.shown then rows[frame.macro] = frame end
end
local count = 0
for _ in pairs(rows) do count = count + 1 end
-- Eleven macros, two of them named Charge.
check("a row per macro name", count == 10)
check("a found form shows as found", game.selected(rows.Growl.dropdown) == "Found: Dire Bear Form")
check("a macro casting none offers to leave it", game.selected(rows.Pounce.dropdown) == "Found: Leave alone")
check("one set by hand shows its form", game.selected(rows.Rejuv.dropdown) == "No form")
check("a damage spell's macro shows damage spells as found",
    game.selected(rows.Engtangle.dropdown) == "Found: Damage spells")
game.choose(rows.Pounce.dropdown, "No form")
check("choosing a form there rewrites the macro", BarControlDB.macros.Pounce == 0
    and state.macros[7].body:find("/equipslot [] 16 The Lobotomizer", 1, true) ~= nil)
game.choose(rows.Pounce.dropdown, "Found: Leave alone")
check("and found again leaves it clean", not state.macros[7].body:find("/equipslot", 1, true))

-- Weapons of their own for damage and for healing spells: those go on at any
-- time, from no form too, where the other set may be on.
local staff = game.item(13161, "Trindlehaven Staff")
local mace = game.item(22394, "Staff of Metanoia")
state.twoHanded[staff], state.twoHanded[mace] = true, true
gear(staff, nil)
slash("weapons damage")
gear(mace, nil)
slash("weapons healing")
check("Entangling Roots gets the damage set, any time", state.macros[4].body == "#showtooltip Entangling Roots\n"
    .. "/equipslot [] 16 Trindlehaven Staff\n"
    .. "/cast [target=mouseover,harm,nodead][harm,nodead] Entangling Roots")
check("Rejuvenation, set by hand to no form, keeps no form's", state.macros[8].body:find(caster, 1, true) ~= nil)
slash("macro rejuv healing")
check("set to healing spells, it gets the healing set", state.macros[8].body == "#showtooltip Rejuvenation\n"
    .. "/equipslot [] 16 Staff of Metanoia\n"
    .. "/cast  [target=mouseover,help,nodead][help,nodead][target=player] Rejuvenation")
slash("macro rejuv auto")
check("and found by itself as healing too", state.macros[8].body:find("/equipslot [] 16 Staff of Metanoia", 1, true) ~= nil
    and BarControlDB.macros.Rejuv == nil)
slash("macros")
check("the list says what each set puts on", game.printedMatching("^  Healing spells put on: Staff of Metanoia$") == 1)
check("the page offers both sets", (function()
    local labels = {}
    for _, item in ipairs(game.menu(rows.Rejuv.dropdown)) do labels[item.label] = true end
    return labels["Damage spells"] and labels["Healing spells"]
end)())
slash("weapons damage off")
check("without the damage set, a damage spell's macro is no form's again",
    state.macros[4].body:find(caster, 1, true) ~= nil)
slash("weapons healing off")
slash("macro rejuv 0")

-- /bc makemacros: a macro for each human-form spell known that no macro casts,
-- put on the bars in place of the spell. Spell ids are the game's (Spells.lua).
state.spellNames = { [5176] = "Wrath", [8921] = "Moonfire", [339] = "Entangling Roots",
    [5185] = "Healing Touch", [18960] = "Teleport: Moonglade", [1082] = "Claw", [5177] = "Wrath" }
state.known = { [5176] = true, [5177] = true, [8921] = true, [339] = true, [5185] = true,
    [18960] = true, [1082] = true }
state.actions = { [1] = { "spell", 5177 }, [2] = { "spell", 1082 }, [5] = { "spell", 8921 },
    [30] = { "spell", 5177 } }
local macrosBefore = #state.macros
slash("makemacros")
local made = {}
for index = macrosBefore + 1, #state.macros do made[state.macros[index].name] = state.macros[index] end
check("a macro for each human-form spell known without one", made.Wrath and made.Moonfire
    and made["Healing Touch"] and made["Teleport: Moongl"] and #state.macros == macrosBefore + 4)
check("none for a spell a macro casts already, nor a cat ability",
    made["Entangling Roots"] == nil and made.Claw == nil)
check("each casts its spell, with the lines of what it is for", made.Wrath.body ==
    "#showtooltip Wrath\n" .. caster .. "/cast Wrath")
check("the spell's buttons, on every bar, take the macro", state.actions[1][1] == "macro"
    and state.actions[30][1] == "macro" and state.actions[5][1] == "macro"
    and GetMacroInfo(state.actions[1][2]) == "Wrath" and GetMacroInfo(state.actions[5][2]) == "Moonfire")
check("other buttons are left, and nothing is left in hand", state.actions[2][2] == 1082 and state.cursor == nil)
check("the trace says what it found and did",
    table.concat(BarControlDB.trace, "\n"):find("makemacros: slot 30 Wrath %-> macro") ~= nil)
check("it says what it made", game.printedMatching("made 4 macros: Healing Touch, Moonfire, Teleport: Moonglade, Wrath; 3 buttons") == 1)
slash("makemacros")
check("a second time there is nothing to make", game.printedMatching("every human%-form spell you know has a macro already") == 1)
state.known[5185], state.known[8921] = nil, nil
for index = #state.macros, macrosBefore + 1, -1 do table.remove(state.macros, index) end
state.characterMacros = state.characterMacros - 4
local fill = Constants.MacroConsts.MAX_CHARACTER_MACROS - state.characterMacros - 1
for n = 1, fill do state.macros[#state.macros + 1] = macro("Filler" .. n, "/say hi") end
state.characterMacros = state.characterMacros + fill
slash("makemacros")
check("without room, it says what it could not make",
    game.printedMatching("no room for macros of Wrath") == 1)
for _ = 1, fill + 1 do table.remove(state.macros) end
state.characterMacros = state.characterMacros - fill - 1
state.combat = true
slash("makemacros")
check("not in combat", game.printedMatching("cannot be made in combat") == 1)
state.combat = false

-- Changing form fires UPDATE_SHAPESHIFT_FORMS: the keys are bound again only
-- if something changed, never while a form key may be held.
local clears = state.clears
fire("UPDATE_SHAPESHIFT_FORMS")
fire("UPDATE_SHAPESHIFT_FORMS")
check("unchanged keys are not bound again", state.clears == clears and state.overrides.F3 == "BarControlForm3")
state.overrideHides = true
fire("UPDATE_SHAPESHIFT_FORMS")
check("nor when the client reads a held key as unbound", state.clears == clears
    and state.overrides.F3 == "BarControlForm3")
state.overrideHides = false
gear(claws, nil)
slash("weapons 1")
check("a change of weapons binds them again", state.clears == clears + 1
    and game.keyMacro("F1"):find("Gargoyle", 1, true) ~= nil)
check("and is traced", table.concat(BarControlDB.trace, "\n"):find("keys bound: F1 Dire Bear Form") ~= nil)
gear(force, nil)
slash("weapons 1")

-- In combat neither macros nor keys may change: held until it ends.
state.combat = true
gear(claws, nil)
slash("weapons 3")
check("in combat nothing is edited yet", state.macros[1].body == before[1])
state.combat = false
fire("PLAYER_REGEN_ENABLED")
check("after combat the macros take it", state.macros[1].body:find("Gargoyle", 1, true) ~= nil)
check("and the keys", game.keyMacro("F3"):find("/equipslot [noform:3] 16 Gargoyle", 1, true) ~= nil)

-- Reset: no weapons, the game's keys back, every line out.
slash("reset")
check("reset gives the keys back", next(state.overrides) == nil)
check("reset takes the lines out", state.macros[1].body == before[1]
    and state.macros[2].body == before[2] and state.macros[11].body == before[11])
check("but leaves another character's", state.macros[10].body == before[10])
check("and a macro set by hand is cleaned too", state.macros[8].body ==
    "#showtooltip Rejuvenation\n/cast  [target=mouseover,help,nodead][help,nodead][target=player] Rejuvenation"
    and state.macros[4].body == "#showtooltip Entangling Roots\n/cast [target=mouseover,harm,nodead][harm,nodead] Entangling Roots")

-- A druid with Moonkin Form: Moonfire can be cast in it, so its macro swaps to
-- no form's weapons everywhere but there. Barkskin leaves no form.
state.forms = 5
state.formNames[5], state.formSpells[5] = "Moonkin Form", 24858
state.macros = {
    macro("Moonfire", "/cast Moonfire"),
    macro("Barkskin", "/cast Barkskin"),
}
state.characterMacros = 0
gear(lobotomizer, lei)
slash("weapons 0")
check("a spell castable in moonkin form swaps everywhere but there",
    state.macros[1].body == "/equipslot [noform:5] 16 The Lobotomizer\n"
        .. "/equipslot [noform:5] 17 Lei of the Lifegiver\n/cast Moonfire")
check("a spell castable in every form is left", state.macros[2].body == "/cast Barkskin")
-- Lines an older version wrote ([form], [form:1/2/3/4]) are replaced, not kept.
state.macros[1].body = "/equipslot [form:1/2/3/4] 16 The Lobotomizer\n/equipslot [form] 17 Lei of the Lifegiver\n/cast Moonfire"
fire("UPDATE_MACROS")
check("an older version's lines are rewritten", state.macros[1].body == "/equipslot [noform:5] 16 The Lobotomizer\n"
    .. "/equipslot [noform:5] 17 Lei of the Lifegiver\n/cast Moonfire")
slash("weapons 0 off")
check("and its lines come out like the rest", state.macros[1].body == "/cast Moonfire")

game.finish()
