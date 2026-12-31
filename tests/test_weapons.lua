-- The weapons a form puts on: saved from what is equipped, put on from the bags
-- (or the other hand) when the form is entered.
local root = ...
local game = dofile(root .. "/tests/game.lua")(root)
local state, fire, slash, check = game.state, game.fire, game.slash, game.check

local reaper = game.item(12784, "Arcanite Reaper")
local sword = game.item(19019, "Thunderfury")
local shield = game.item(12602, "Draconian Deflector")
state.twoHanded[reaper] = true

-- A change of form, and every pass of the swap after it: a slot a pass, each
-- checked by the next.
local function shift(form)
    state.form = form
    fire("UPDATE_SHAPESHIFT_FORM")
    game.settle()
end

-- A change of form and its first pass only, to see what waits.
local function step(form)
    state.form = form
    fire("UPDATE_SHAPESHIFT_FORM")
    game.runTimers()
end

-- What is on, and all the bags hold (in the first bag), nothing else.
local function gear(main, off, ...)
    state.equipped[16], state.equipped[17] = main, off
    state.bags = { [0] = { ... }, {}, {}, {}, {} }
end

local function bagsHold(link)
    for bag = 0, 4 do
        for slot = 1, 16 do
            if state.bags[bag][slot] == link then return true end
        end
    end
    return false
end

-- Battle stance (1) with the two-hander, defensive stance (2) with sword and
-- shield, saved from what is on at the time.
state.form = 1
state.equipped[16] = reaper
state.bags[0][1], state.bags[0][2] = sword, shield
slash("weapons 1")
check("saving takes the main hand", BarControlDB.weapons[1][16] == reaper
    and BarControlDB.weapons[1][17] == nil)
check("and says what it saved", game.printedMatching("puts on Arcanite Reaper") == 1)

state.equipped[16], state.equipped[17] = sword, shield
state.bags[0][1], state.bags[0][2] = reaper, nil
slash("weapons 2")
check("saving takes both hands", BarControlDB.weapons[2][16] == sword
    and BarControlDB.weapons[2][17] == shield)
check("and names both", game.printedMatching("puts on Thunderfury / Draconian Deflector") == 1)

-- Into battle stance: the reaper goes on and the shield, with nowhere to go,
-- goes to a bag (as the game does for a two-hander).
shift(1)
check("the two-hander goes on", state.equipped[16] == reaper and state.equipped[17] == nil)
check("sword and shield go to the bags", bagsHold(sword) and bagsHold(shield))
check("the page rule still fires", state.page == 1)

shift(2)
check("sword and shield go back on", state.equipped[16] == sword and state.equipped[17] == shield)
check("the two-hander goes to the bags", bagsHold(reaper))

-- Bear to cat passes through no form for a moment: no swap for that moment,
-- only for the form held once it settles. Here no form has the two-hander and
-- cat (3) nothing, so nothing moves.
gear(reaper, nil)
slash("weapons 0")
gear(sword, shield, reaper)
state.form = 0
fire("UPDATE_SHAPESHIFT_FORM")
state.form = 3
fire("UPDATE_SHAPESHIFT_FORM")
check("nothing swaps before the form settles", state.equipped[16] == sword)
game.runTimers()
check("the passing no form swaps nothing", state.equipped[16] == sword
    and state.equipped[17] == shield and #state.timers == 0)
slash("weapons 0 off")

-- An event that comes before the game has the new form: the form read a
-- moment later is the change, and the swap follows it.
shift(1)
gear(reaper, nil, sword, shield)
fire("UPDATE_SHAPESHIFT_FORM")
state.form = 2
game.settle()
check("a form seen only after its event still swaps",
    state.equipped[16] == sword and state.equipped[17] == shield)
local traced = table.concat(BarControlDB.trace, "\n")
check("the trace says how the change was seen", traced:find("1 %-> 2 %(read after its event%)") ~= nil)
check("and what each slot did", traced:find("slot 17: nil %-> 12602 from bag 0/") ~= nil)

-- A form with nothing saved leaves the weapons; so does the event with no change.
shift(3)
check("a form with no weapons leaves them", state.equipped[16] == sword)
state.equipped[16], state.bags[0][1] = reaper, sword
fire("UPDATE_SHAPESHIFT_FORM")
check("no change of form, no swap", state.equipped[16] == reaper)

-- Something locked (a swap the server has not answered): tried again shortly.
shift(1)
gear(reaper, nil, sword, shield)
state.locked[sword] = true
step(2)
check("a locked sword is not taken yet", state.equipped[16] == reaper)
check("a retry is set, the shield waiting with it", #state.timers == 1 and state.equipped[17] == nil)
state.locked[sword] = nil
game.settle()
check("the retry puts both on", state.equipped[16] == sword and state.equipped[17] == shield)

-- A retry for a form already left does nothing.
shift(1)
gear(reaper, nil, sword, shield)
state.locked[sword] = true
step(2)
step(3)
state.locked[sword] = nil
game.settle()
check("a retry for a form left behind stops", state.equipped[16] == reaper and #state.timers == 0)

-- An item the player is holding is never dropped for a swap.
state.cursor = { link = "held", bag = 1, slot = 1 }
step(2)
check("holding something: no swap", state.equipped[16] == reaper and state.cursor.link == "held")
state.cursor = nil
game.settle()
check("once let go, the retry swaps", state.equipped[16] == sword)

-- Retries end: 40 passes, ten seconds, then it gives up.
shift(1)
gear(reaper, nil, sword, shield)
state.locked[sword] = true
step(2)
for _ = 1, 39 do game.runTimers() end
check("39 retries in, it still tries", #state.timers == 1)
game.settle()
check("a lock that never clears is given up", #state.timers == 0 and state.equipped[16] == reaper
    and BarControlDB.trace[#BarControlDB.trace]:find("given up") ~= nil)
state.locked[sword] = nil

-- Mid-cast (mounting from cat form): nothing is tried until the cast ends.
shift(1)
gear(reaper, nil, sword, shield)
state.casting = true
step(2)
for _ = 1, 5 do game.runTimers() end
check("nothing is tried while casting", state.equipped[16] == reaper and state.cursor == nil
    and BarControlDB.trace[#BarControlDB.trace]:find("casting") ~= nil)
state.casting = false
game.settle()
check("the swap follows the cast", state.equipped[16] == sword and state.equipped[17] == shield)

-- Refused out of combat (the game, mid-mount, on 2026-12-29): tried again, and
-- not taken for a client that blocks swaps in combat.
shift(1)
gear(reaper, nil, sword, shield)
state.refuseEquip = true
step(2)
check("a refusal puts the weapon back", state.equipped[16] == reaper and state.cursor == nil
    and bagsHold(sword))
check("it is traced", table.concat(BarControlDB.trace, "\n"):find("blocked: PickupInventoryItem") ~= nil)
check("and not said as a combat block", game.printedMatching("blocks weapon swaps") == 0)
state.refuseEquip = false
game.settle()
check("the next pass takes", state.equipped[16] == sword and state.equipped[17] == shield)

-- Not in the bags at all: said once per change of form.
shift(1)
gear(reaper, nil, shield)
shift(2)
check("a missing weapon is named", game.printedMatching("not in your bags: Thunderfury") == 1)
check("what is there still goes on", state.equipped[17] == shield)

-- Swapping hands: the saved main hand is in the off hand now.
local dagger = game.item(14555, "Alcor's Sunrazor")
local blade = game.item(13361, "Skullforge Reaver")
shift(1)
gear(dagger, blade)
slash("weapons 3")
gear(blade, dagger)
shift(3)
check("hands are swapped back", state.equipped[16] == dagger and state.equipped[17] == blade)

-- Two copies of one item: the saved one (by its link, so its enchant) is chosen.
local plain = game.item(19019, "Thunderfury")
local enchanted = "|cffff8000|Hitem:19019:1900:::::::60:::::|h[Thunderfury]|h|r"
gear(enchanted, nil)
shift(0)
slash("weapons 0")
shift(1)
gear(reaper, nil, plain, enchanted)
shift(0)
check("the enchanted copy goes on", state.equipped[16] == enchanted and bagsHold(plain))

-- Dead (dying drops the form): nothing is tried, then the swap once alive.
shift(1)
gear(reaper, nil, sword, shield)
state.dead = true
shift(2)
check("nothing is tried while dead", state.equipped[16] == reaper and #state.timers == 0)
fire("PLAYER_ALIVE")
check("released as a ghost, still nothing", state.equipped[16] == reaper)
state.dead = false
fire("PLAYER_UNGHOST")
game.settle()
check("alive again, the form's weapons go on",
    state.equipped[16] == sword and state.equipped[17] == shield)
fire("PLAYER_ALIVE")
check("an alive event with nothing held swaps nothing", #state.timers == 0)

-- The game refuses an addon's swap in combat: never tried then, done after.
gear(reaper, nil, sword, shield)
shift(1)
state.protectedEquip, state.combat = true, true
local blocked = 0
local onBlocked = function() blocked = blocked + 1 end
state.onBlocked = onBlocked
shift(2)
shift(1)
shift(2)
check("in combat nothing is tried", state.equipped[16] == reaper and state.cursor == nil
    and bagsHold(sword) and blocked == 0)
check("nor said", game.printedMatching("blocks weapon swaps") == 0)
state.onBlocked = nil
state.combat = false
fire("PLAYER_REGEN_ENABLED")
game.settle()
check("the form's weapons go on when combat ends",
    state.equipped[16] == sword and state.equipped[17] == shield)
state.protectedEquip = false

-- The commands.
slash("weapons 2 off")
check("off clears a form's weapons", BarControlDB.weapons[2] == nil)
slash("weapons 9")
check("a form the character lacks is refused", game.printedMatching("usage: /bc weapons") == 1)
slash("weapons 1 now")
check("a word past the form other than off is refused",
    game.printedMatching("usage: /bc weapons") == 2)
state.equipped[16], state.equipped[17] = nil, nil
slash("weapons 2")
check("nothing on: nothing saved", BarControlDB.weapons[2] == nil
    and game.printedMatching("no weapons on to save") == 1)
slash("list")
check("list shows what a form puts on", game.printedMatching("^  form 1 .*, puts on Arcanite Reaper$") == 1)
check("the trace keeps the last 150 steps", #BarControlDB.trace == 150)

-- Mashing a key: a refused cast and its error, again and again, are counted.
local before = #BarControlDB.trace
for _ = 1, 5 do
    fire("UNIT_SPELLCAST_FAILED", "player", "guid", 1001)
    fire("UI_ERROR_MESSAGE", 50, "Not enough energy")
end
local steps = BarControlDB.trace
check("a repeated pair is counted, not written again", #steps == before
    and steps[#steps - 1]:find("cast failed: .* x5$") ~= nil and steps[#steps]:find("game error: Not enough energy x5$") ~= nil)
fire("UI_ERROR_MESSAGE", 50, "Something else")
check("a new step is written as before", steps[#steps]:find("^%S+ game error: Something else$") ~= nil)

-- /bc mark keeps the last 60 steps apart, with a note, five marks at most.
slash("mark Cat Didn't shift")
local mark = BarControlDB.marks[1]
check("a mark keeps the last 60 steps and the note as typed", #mark.steps == 60
    and mark.steps[60] == steps[#steps] and mark.note == "Cat Didn't shift")
check("and says so", game.printedMatching("marked: the last 60 steps are kept %(1 of 5") == 1)
for _ = 1, 3 do fire("UI_ERROR_MESSAGE", 50, "push " .. _) end
check("newer steps leave it as it was", BarControlDB.marks[1].steps[60] == mark.steps[60])
for _ = 1, 5 do slash("mark") end
check("five marks at most, the oldest dropped", #BarControlDB.marks == 5 and BarControlDB.marks[1].note == nil)
slash("reset")
check("reset clears the weapons", next(BarControlDB.weapons) == nil)

game.finish()
