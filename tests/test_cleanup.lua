-- The in-combat swapping of 1.1's development is gone: a swap in combat starts
-- the GCD in this client. Once per character, its lines come out of every
-- macro, and the macros /bc makemacros made are deleted, their spells back on
-- the bars. The macros are the user's own, as the game's cache had them on
-- 2026-12-30.
local root = ...
local game = dofile(root .. "/tests/game.lua")(root)
local state, fire, check = game.state, game.fire, game.check

local function macro(name, body, icon)
    return { name = name, body = body, icon = icon }
end
local kris = "/equipslot [] 16 Farraki Kris\n/equipslot [] 17 Lei of the Lifegiver\n"
local function made(spell, lines)
    return macro(spell:sub(1, 16), "#showtooltip " .. spell .. "\n" .. (lines or kris) .. "/cast " .. spell, 134400)
end

local account = {
    macro("Charge", "#showtooltip Feral Charge\n/equipslot [noform:1] 16 The Unstoppable Force\n"
        .. "/cast [noform:1] Dire Bear Form; Feral Charge", 132183),
    macro("Dash", "#showtooltip Dash\n/cancelform [noform:3]\n/equipslot [noform:3] 16 The Unstoppable Force\n"
        .. "/cast [noform:3] Cat Form\n/cast Dash", 132120),
    macro("Engtangle", "#showtooltip Entangling Roots\n" .. kris
        .. "/cast [target=mouseover,harm,nodead][harm,nodead] Entangling Roots", 136100),
    macro("Growl", "#showtooltip Growl\n/equipslot [noform:1] 16 The Unstoppable Force\n"
        .. "/cast [noform:1] Dire Bear Form; Growl", 134400),
    macro("Pounce", "#showtooltip\n/cast [stealth] Pounce; Claw", 132142),
    macro("Revive", "#showtooltip [combat] Rebirth; Revive\n" .. kris
        .. "/cast [combat,@mouseover,help,dead][combat] Rebirth; [target=mouseover,help,dead][] Revive", 136080),
    macro("RXPTargeting", "/targetexact Brock Stoneseeker\n/tm !7\n/targetlasttarget [dead]", 0),
    -- Of /bc makemacros' shape, but an account macro: it made only the character's.
    macro("Wrath", "#showtooltip Wrath\n/cast Wrath", 134400),
    -- An older version's lines.
    macro("Old", "/equipslot [form:1/2/3/4] 16 The Lobotomizer\n/equipslot [form] 17 Lei of the Lifegiver\n/cast Moonfire", 1),
}
local character = {
    made("Abolish Poison"),
    made("Faerie Fire", "/equipslot [noform:1/3] 16 Farraki Kris\n/equipslot [noform:1/3] 17 Lei of the Lifegiver\n"),
    made("Gift of the Wild"),
    made("Teleport: Moonglade"),
    made("Starfire"),
    -- A bare #showtooltip, as the first version wrote them.
    macro("Thorns", "#showtooltip\n" .. kris .. "/cast Thorns", 134400),
    -- The player's own: a line added, another icon, a spell under another name.
    macro("Moonfire", "#showtooltip Moonfire\n" .. kris .. "/cast Moonfire\n/say pew", 134400),
    macro("Hibernate", "#showtooltip Hibernate\n" .. kris .. "/cast Hibernate", 136090),
    macro("Sleep", "#showtooltip Hibernate\n/cast Hibernate", 134400),
    -- As the game may give a body: a line ending at its end.
    macro("Trailing", "#showtooltip Trailing\n/cast Trailing\n", 134400),
}

local function setUp(specs)
    state.macros = {}
    for _, m in ipairs(account) do state.macros[#state.macros + 1] = { name = m.name, body = m.body, icon = m.icon } end
    for _, m in ipairs(character) do state.macros[#state.macros + 1] = { name = m.name, body = m.body, icon = m.icon } end
    state.characterMacros = #character
    BarControlDB.oldMacros = { specs = {} }
    state.spec, state.specs = 1, specs or 1
    state.printed = {}
end
local function body(name)
    for _, m in ipairs(state.macros) do
        if m.name == name then return m.body end
    end
end
local function has(name) return body(name) ~= nil end
local function own()
    return body("Moonfire") == "#showtooltip Moonfire\n/cast Moonfire\n/say pew"
        and body("Hibernate") == "#showtooltip Hibernate\n/cast Hibernate"
        and body("Sleep") == "#showtooltip Hibernate\n/cast Hibernate"
end

-- The first version's mark, set on the account's macros alone, is not read.
BarControlDB.macrosCleaned = true
fire("ADDON_LOADED", "BarControl")
check("the first version's mark is dropped", BarControlDB.macrosCleaned == nil and BarControlDB.oldMacros ~= nil)

-- At login the macros may not be loaded, and the character's come after the
-- account's: nothing until the character's are seen.
state.macros, state.characterMacros = {}, 0
fire("PLAYER_ENTERING_WORLD")
setUp()
local characterOnes = state.characterMacros
state.characterMacros = 0
for _ = 1, characterOnes do table.remove(state.macros) end
fire("UPDATE_MACROS")
check("with only the account's macros loaded, nothing is done", body("Charge"):find("equipslot", 1, true) ~= nil
    and not BarControlDB.oldMacros.done)

-- In combat nothing may change: left for after it.
setUp(2)
state.combat = true
fire("UPDATE_MACROS")
check("in combat, nothing", body("Abolish Poison"):find("equipslot", 1, true) ~= nil)
state.combat = false

-- Two specs. In the first, Abolish Poison sits on two buttons, Starfire on one;
-- Faerie Fire's spell is not known; slot 9 holds the player's own Moonfire.
state.spellbook = { ["Abolish Poison"] = true, Starfire = true, Thorns = true, ["Teleport: Moonglade"] = true }
local first = {
    [1] = { "macro", 121 }, [61] = { "macro", 121 },   -- Abolish Poison
    [2] = { "macro", 122 },                            -- Faerie Fire
    [3] = { "macro", 125 },                            -- Starfire
    [9] = { "macro", 127 },                            -- Moonfire, the player's
    [10] = { "spell", "Claw" },
}
local second = { [5] = { "macro", 126 }, [6] = { "macro", 124 } }  -- Thorns, Teleport
state.actions = first
fire("PLAYER_REGEN_ENABLED")
check("the swap lines come out of every macro at once",
    body("Charge") == "#showtooltip Feral Charge\n/cast [noform:1] Dire Bear Form; Feral Charge"
    and body("Dash") == "#showtooltip Dash\n/cancelform [noform:3]\n/cast [noform:3] Cat Form\n/cast Dash"
    and body("Engtangle") == "#showtooltip Entangling Roots\n/cast [target=mouseover,harm,nodead][harm,nodead] Entangling Roots"
    and body("Revive") == "#showtooltip [combat] Rebirth; Revive\n"
        .. "/cast [combat,@mouseover,help,dead][combat] Rebirth; [target=mouseover,help,dead][] Revive"
    and body("Old") == "/cast Moonfire"
    and body("Abolish Poison") == "#showtooltip Abolish Poison\n/cast Abolish Poison" and own())
check("a macro without them is untouched", body("Pounce") == "#showtooltip\n/cast [stealth] Pounce; Claw"
    and body("RXPTargeting") == "/targetexact Brock Stoneseeker\n/tm !7\n/targetlasttarget [dead]")
check("this spec's buttons get each made macro's spell back",
    first[1][1] == "spell" and first[1][2] == "Abolish Poison" and first[61][2] == "Abolish Poison"
    and first[3][2] == "Starfire")
check("a spell not known keeps its macro there for now", first[2][1] == "macro" and first[2][2] == 122)
check("other buttons are left", first[10][2] == "Claw" and first[9][1] == "macro" and first[9][2] == 127)
check("nothing is left in hand", state.cursor == nil)
check("the made macros stay while the other spec still has them", has("Thorns") and has("Starfire")
    and not BarControlDB.oldMacros.done)
check("it says so, once", game.printedMatching("3 buttons of this spec have their spell back") == 1
    and game.printedMatching("switch to it once") == 1 and game.printedMatching("taken out of 14 macros") == 1)
fire("UPDATE_MACROS")
check("and not again on the next look", game.printedMatching("switch to it once") == 1
    and game.printedMatching("buttons of this spec") == 1)

-- The other spec: its bars come a moment after the switch.
state.spec, state.actions = 2, {}
fire("ACTIVE_TALENT_GROUP_CHANGED")
game.settle()
check("bars not loaded yet: nothing is taken for done", has("Thorns") and not BarControlDB.oldMacros.specs[2])
state.actions = second
fire("ACTIVE_TALENT_GROUP_CHANGED")
game.settle()
check("the other spec's buttons get their spells", second[5][1] == "spell" and second[5][2] == "Thorns"
    and second[6][2] == "Teleport: Moonglade")
check("then the made macros are deleted, a bare tooltip's too",
    not has("Abolish Poison") and not has("Faerie Fire") and not has("Gift of the Wild")
    and not has("Teleport: Moongl") and not has("Starfire") and not has("Thorns"))
check("the player's own are kept", own())
check("an account macro of that shape is kept", body("Wrath") == "#showtooltip Wrath\n/cast Wrath")
check("it is said", game.printedMatching("deleted the 7 macros /bc makemacros made: Abolish Poison, Faerie Fire, "
    .. "Gift of the Wild, Teleport: Moongl, Starfire, Thorns, Trailing%.") == 1)
check("and marked done", BarControlDB.oldMacros.done == true)

-- Once: a macro of that shape made later is the player's.
state.macros[#state.macros + 1] = { name = "Starfire", body = "#showtooltip Starfire\n/cast Starfire", icon = 134400 }
state.characterMacros = state.characterMacros + 1
fire("PLAYER_ENTERING_WORLD")
check("and not done again", has("Starfire"))

-- One spec: deleted at once.
setUp(1)
state.actions = { [1] = { "macro", 121 } }
fire("UPDATE_MACROS")
check("with one spec, deleted at once", not has("Abolish Poison") and BarControlDB.oldMacros.done)

-- Only a druid's: /bc makemacros made druid spells only.
setUp()
state.class = "WARRIOR"
fire("UPDATE_MACROS")
check("another class's macros of that shape are kept, their lines taken out",
    body("Abolish Poison") == "#showtooltip Abolish Poison\n/cast Abolish Poison" and BarControlDB.oldMacros.done)
state.class = "DRUID"

-- What the swapping kept is dropped from the saved file.
check("the old saved fields are gone", BarControlDB.macros == nil and BarControlDB.trace == nil
    and BarControlDB.marks == nil)

game.finish()
