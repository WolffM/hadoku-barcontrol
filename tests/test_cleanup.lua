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
}

local function setUp()
    state.macros = {}
    for _, m in ipairs(account) do state.macros[#state.macros + 1] = { name = m.name, body = m.body, icon = m.icon } end
    for _, m in ipairs(character) do state.macros[#state.macros + 1] = { name = m.name, body = m.body, icon = m.icon } end
    state.characterMacros = #character
    BarControlDB.macrosCleaned = nil
    state.printed = {}
end
local function body(name)
    for _, m in ipairs(state.macros) do
        if m.name == name then return m.body end
    end
end
local function has(name) return body(name) ~= nil end

-- At login the macros may not be loaded: nothing done, and done once they are.
state.macros, state.characterMacros = {}, 0
fire("PLAYER_ENTERING_WORLD")
check("with no macros loaded, nothing is marked done", BarControlDB.macrosCleaned == nil)

-- In combat nothing may change: left for later.
setUp()
state.combat = true
fire("UPDATE_MACROS")
check("in combat, nothing", has("Abolish Poison") and BarControlDB.macrosCleaned == nil)
state.combat = false

-- Abolish Poison sits on two buttons, Starfire on one; Faerie Fire's spell is
-- not known any more; slot 9 holds the player's own Moonfire macro.
state.spellbook = { ["Abolish Poison"] = true, Starfire = true, ["Teleport: Moonglade"] = true }
state.actions = {
    [1] = { "macro", 121 }, [61] = { "macro", 121 },   -- Abolish Poison
    [2] = { "macro", 122 },                            -- Faerie Fire
    [3] = { "macro", 125 },                            -- Starfire
    [9] = { "macro", 127 },                            -- Moonfire, the player's
    [10] = { "spell", "Claw" },
}
fire("UPDATE_MACROS")
check("the macros /bc makemacros made are deleted, a bare tooltip's too",
    not has("Abolish Poison") and not has("Faerie Fire") and not has("Gift of the Wild")
    and not has("Teleport: Moongl") and not has("Starfire") and not has("Thorns"))
check("the player's own are kept", body("Moonfire") == "#showtooltip Moonfire\n/cast Moonfire\n/say pew"
    and body("Hibernate") == "#showtooltip Hibernate\n/cast Hibernate" and body("Sleep") == "#showtooltip Hibernate\n/cast Hibernate")
check("an account macro of that shape is kept", body("Wrath") == "#showtooltip Wrath\n/cast Wrath")
check("each deleted macro's buttons get its spell back",
    state.actions[1][1] == "spell" and state.actions[1][2] == "Abolish Poison"
    and state.actions[61][2] == "Abolish Poison" and state.actions[3][2] == "Starfire")
check("a spell not known leaves its button empty", state.actions[2] == nil)
check("other buttons are left, the player's macro still found",
    state.actions[10][2] == "Claw" and state.actions[9][1] == "macro" and GetMacroInfo(state.actions[9][2]) == "Moonfire")
check("nothing is left in hand", state.cursor == nil)
check("the swap lines come out of every other macro",
    body("Charge") == "#showtooltip Feral Charge\n/cast [noform:1] Dire Bear Form; Feral Charge"
    and body("Dash") == "#showtooltip Dash\n/cancelform [noform:3]\n/cast [noform:3] Cat Form\n/cast Dash"
    and body("Engtangle") == "#showtooltip Entangling Roots\n/cast [target=mouseover,harm,nodead][harm,nodead] Entangling Roots"
    and body("Revive") == "#showtooltip [combat] Rebirth; Revive\n"
        .. "/cast [combat,@mouseover,help,dead][combat] Rebirth; [target=mouseover,help,dead][] Revive"
    and body("Old") == "/cast Moonfire")
check("a macro without them is untouched", body("Pounce") == "#showtooltip\n/cast [stealth] Pounce; Claw"
    and body("RXPTargeting") == "/targetexact Brock Stoneseeker\n/tm !7\n/targetlasttarget [dead]")
check("it is said", game.printedMatching("weapon swaps taken out of 8 macros") == 1
    and game.printedMatching("deleted the 6 macros /bc makemacros made %(Abolish Poison, Faerie Fire, "
        .. "Gift of the Wild, Teleport: Moongl, Starfire, Thorns%); 3 buttons have the spell back") == 1)

-- Once: a macro of that shape made later is the player's.
check("it is marked done", BarControlDB.macrosCleaned == true)
state.macros[#state.macros + 1] = { name = "Starfire", body = "#showtooltip Starfire\n/cast Starfire", icon = 134400 }
state.characterMacros = state.characterMacros + 1
fire("PLAYER_ENTERING_WORLD")
check("and not done again", has("Starfire"))

-- Only a druid's: /bc makemacros made druid spells only.
setUp()
state.class = "WARRIOR"
fire("UPDATE_MACROS")
check("another class's macros of that shape are kept, their lines taken out",
    body("Abolish Poison") == "#showtooltip Abolish Poison\n/cast Abolish Poison")
state.class = "DRUID"

-- What the swapping kept is dropped from the saved file.
check("the old saved fields are gone", BarControlDB.macros == nil and BarControlDB.trace == nil
    and BarControlDB.marks == nil)

game.finish()
