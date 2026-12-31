# Features

Bar Control changes the page of your main action bar when something happens,
and can put on the weapons you chose for a form when you enter it, in combat too
through your form keys and macros. Everything
here is set per character, so a druid and a warrior keep their own rules.

## Rules

A rule pairs something that happens with a page, 1 to 6. When it happens, the
main action bar switches to that page. A rule set to nothing does nothing.

| Rule         | Fires when                       |
| ------------ | -------------------------------- |
| `shapeshift` | you change form or stance at all |
| `combat`     | you enter combat                 |
| `nocombat`   | you leave combat                 |
| `mount`      | you mount                        |
| `dismount`   | you dismount                     |
| `stealth`    | you enter stealth                |
| `unstealth`  | you leave stealth                |

A new character starts with one rule: `shapeshift` goes to page 1. The others
are off.

To set one, type `/bc`, find its row under **When this happens** and choose a
page from its dropdown. Choose **Do nothing** to turn it off.

A rule fires only when the thing changes. Shifting from bear form to cat form
fires `shapeshift`; standing in cat form does not, however long you stand there.
If the bar is already on the rule's page, nothing happens.

What it does not do: it changes the page of the main action bar only, never the
other bars, and it never moves, hides or resizes a bar. It does not change what
is on a page. It has no rule for a target, a talent or a zone. The one thing it
does besides the page is a form's weapons, below.

### In combat

Some game clients refuse an addon's change of page during combat. If this one
does, Bar Control says so once in chat, and from then on a rule that fires in
the middle of a fight is held and applied when the fight ends. The `combat` rule
is not affected: it fires as the fight starts, before the game locks anything.

## A page for one form

One form can have a page of its own. Entering that form goes to its page,
whatever the `shapeshift` rule says. Every other form still follows
`shapeshift`.

Type `/bc` and look under **One form in particular**. There is a row for each
form your character has, by name, and one for **No form**, which is what you
enter when you shift out. Choose a page from the **Page** dropdown, or
**Same as any form** to go back to following `shapeshift`.

For example: `shapeshift` on page 1 and cat form on page 2 sends cat form to
page 2 and every other form, and shifting out, to page 1.

The list is read from your character each time the page is opened, so a form
you learn appears the next time. It does not cover a form the game does not
list on the stance bar.

## Weapons for a form

A form can also put on weapons. A warrior can keep a two-hander for Battle
Stance and a sword and shield for Defensive Stance, and get them by changing
stance.

To set it, put on the weapons you want for the form, then click **Use equipped**
on that form's row under **One form in particular** (or type
`/bc weapons <number>`). The row shows what it saved. **Clear** (or
`/bc weapons <number> off`) leaves that form's weapons alone again. A form with
nothing saved never touches your weapons.

A tenth of a second after you enter the form, Bar Control takes each saved weapon from your bags, or
from your other hand if it is there, and puts it on, main hand first. A
two-hander puts the off-hand item in your bags, as it does when you equip one
yourself, so keep a bag slot free. If you have two of the same weapon, the one
you saved (with its enchant) goes on.

- It saves the main hand and the off hand only, never the ranged slot, so a bow
  you upgrade is not swapped back for the old one.
- It never empties a hand: a form saved with nothing in the off hand leaves
  whatever is there, unless the main hand is a two-hander.
- If a saved weapon is not in your bags, it says so in chat and puts on the rest.
- It puts on one hand at a time, main hand first, and checks each went on
  before the next. The game sometimes refuses a swap, mid-cast or in the instant
  after another, so a weapon that did not go on is tried again a quarter of a
  second later, for up to ten seconds.
- While you are casting (mounting from cat form, say), or holding an item on
  the cursor, it waits, and swaps once you are done.
- Shifting again before it is done is fine: the newest form wins.
- Dying drops your form, but nothing is swapped while you are dead or a ghost:
  the form's weapons go on once you are alive again.
- It waits that tenth of a second because a druid going from bear to cat leaves bear
  first, and the game reports no form for a moment. Swapping then would put the
  no-form weapons on in the middle of the shift. Waiting, it swaps only for the
  form you are in once the shift is over.

### In combat

In a fight the game lets you swap weapons but not an addon by itself: only a
key or macro you press may. So the swap Bar Control makes on a change of form
waits for the fight to end, and the form keys and your macros do it in combat
instead (below). Bar Control never tries a swap of its own in a fight, as the
game would refuse it: it puts on the form's weapons when the fight ends.

### The draw sound

Every swap plays the sound of drawing the weapon put on. Bar Control mutes that
sound from the start, so swaps are quiet; you then hear no draw when you take
your weapons out in a fight either. Untick **Mute the weapon draw sound** on the
settings page, or type `/bc drawsound on`, to have it back.

## Form keys and macros

Once any form has weapons, Bar Control makes them go on in combat too.

**The form keys.** The keys bound to the stance bar (Key Bindings > Action Bars,
Stance Bar Button 1 and on) press buttons of Bar Control's own while it is
loaded. Each shifts into its form as the stance button does, putting on that
form's weapons first. Pressed in the form, it leaves it for no form, and puts on
no form's weapons. A form with nothing saved just shifts. Clicking the stance bar
with the mouse is still the game's own button, so its swap waits for a fight to
end.

**Your macros.** Each macro gets an `/equipslot` line for each weapon of the form
it is for, just before the line that casts it:

```
#showtooltip Feral Charge
/equipslot [noform:3] 16 The Unstoppable Force
/cast [noform:3] Cat Form; Feral Charge
```

A macro that casts a form is for that form, found by itself. A macro that casts
a druid spell that cannot be cast in a form, such as Entangling Roots or
Rejuvenation, takes you out of the form, so it is for **No form**, found by
itself too. The game's own spell tables say which spells those are. It gets
`/equipslot [] …` lines, which swap any time: in caster form with a form's
weapon still on, they put no form's back. A spell you can still cast in one of
your forms (Faerie Fire in cat and bear) gets `[noform:1/3]`, so it never swaps
there, and a spell castable in every form (Barkskin) leaves the macro alone.
A bare `#showtooltip` would then show the weapon, so it names the spell cast:
`#showtooltip Rejuvenation`, or for a macro of two spells their conditions
(`#showtooltip [combat] Rebirth; Revive`), without the target's if all would not
fit in 255 characters.
Any other macro you can set to a form yourself.

**Weapons for damage and for healing.** At the top of the Macros page, **Damage
spells** and **Healing spells** each take weapons of their own, with **Use
equipped** and **Clear** (or `/bc weapons damage`, `/bc weapons healing`). A
macro casting a damage spell (Wrath, Moonfire, Entangling Roots, Hurricane) is
found as **Damage spells**, and one casting a heal (Rejuvenation, Healing Touch)
as **Healing spells**. The game's own spell data says which: a spell that deals
damage or is cast on an enemy, or one that heals. Their lines are
`/equipslot [] 16 …`, which swap at any time, so going from Wrath to a heal in
caster form changes weapons too. A buff or a cure (Mark of the Wild, Remove
Curse) is neither, and keeps no form's weapons. Without a set saved, those
macros get no form's weapons, as before.

**Making the macros.** `/bc makemacros` makes a character macro for each
human-form spell you know that no macro casts yet, and puts it on your bars
wherever the spell was, so you press it as before. It says what it made. It
never does this by itself, and not in combat. The **Macros** page under Bar Control lists every macro with a
dropdown: **Found** (the form it casts, or leave it alone), **No form**, a form,
or **Keep weapons out**.

The lines are rewritten at every login and `/reload`, and when a form's weapons
or a macro's choice change, so they always name the weapons saved now. Bar
Control only ever adds, changes or removes lines of that exact shape; the rest of
the macro is yours. A macro of a form this character does not have is left as it
is, so a shared macro of another character keeps that character's lines. A macro
with no room left (macros hold 255 characters) is left and named in chat.
Macros are kept by name: two macros of one name share a choice.

Neither macros nor keys can change in a fight: a change made then is done when
it ends. The keys are bound again only when your forms, keys or weapons change,
never on a mere change of form.

## Settings page

The settings page is under **Options > AddOns > Bar Control**. Typing `/bc`
opens it directly.

It has two parts. **When this happens** has a row for each rule above.
**One form in particular** has a row for each form: its page dropdown, the
weapons it puts on, and the **Use equipped** and **Clear** buttons. A choice
takes effect at once: there is nothing to save or apply.

Under it, the **Macros** page has a dropdown per macro (see above), and says which
keys Bar Control has taken.

It does not show which page the bar is on now; `/bc list` does.

## Chat commands

Everything on the settings page can be done from chat.

| Command                       | What it does                                              |
| ----------------------------- | --------------------------------------------------------- |
| `/bc`                         | Opens the settings page                                   |
| `/bc list`                    | Lists every rule and form (with its weapons), and the page the bar is on now |
| `/bc <rule> <1-6>`            | Sets a rule, such as `/bc mount 6`                        |
| `/bc <rule> off`              | Turns a rule off, such as `/bc shapeshift off`            |
| `/bc form <number> <1-6>`     | Gives a form its own page, such as `/bc form 2 4`         |
| `/bc form <number> off`       | Sends that form back to the `shapeshift` rule             |
| `/bc weapons <number>`        | Saves the weapons you have on for that form               |
| `/bc weapons <number> off`    | That form leaves your weapons alone again                 |
| `/bc macros`                  | Lists every macro, the form it is for, and the keys taken |
| `/bc macro <name> <number>`   | A macro is for that form (0 is no form)                   |
| `/bc macro <name> off`        | Keeps weapons out of that macro                           |
| `/bc macro <name> auto`       | Back to the form it casts                                 |
| `/bc macro <name> damage`     | A macro gets the damage spells' weapons (or `healing`)    |
| `/bc weapons damage`          | Saves the weapons you have on for damage spells (or `healing`; `off` clears) |
| `/bc makemacros`              | Makes macros for the human-form spells without one, and puts them on your bars |
| `/bc drawsound <on\|off>`     | Plays the weapon draw sound again, or mutes it            |
| `/bc mark [note]`             | Right after something went wrong: keeps the last steps Bar Control noted, for a bug report |
| `/bc reset`                   | Back to the one starting rule                             |

`/barcontrol` works wherever `/bc` does. A form's number is the one `/bc list`
shows beside it; 0 is no form.

A command that does not make sense (a page past 6, a form the character does
not have, a rule that does not exist) changes nothing and says what it expected.

## Trivia

Leaving combat can have two pages waiting: the `nocombat` rule's, and one held
back because the game refused it mid-fight. The `nocombat` rule wins.
