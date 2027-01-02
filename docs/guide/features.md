# Features

Bar Control changes the page of your main action bar when something happens,
and can put on the weapons you chose for a form when you enter it, out of
combat. Everything here is set per character, so a druid and a warrior keep
their own rules.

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

## In combat

The game refuses an addon's change of page during combat, but allows one made by
a key you press. So a change of form pages the bar in a fight through your own
press:

- **Stance bar keys.** While any form has a page, the stance bar's keys press
  Bar Control's own buttons, which change the page and then cast the form.
  Pressing the form you are in leaves it, so that press goes to the page for no
  form.
- **Form spells on your bars.** Each bar button holding a form's spell gets a
  macro named `~` and the form (`~Cat Form`) that does the same, with the form's
  icon and tooltip. It is made the first time Bar Control sees the spell on a
  button, in each spec as you use it, and follows your pages when you change
  them. With no page for a form, its macro only casts the form.

Clicking the stance bar with the mouse still casts the form without paging.
Other rules that fire in the middle of a fight (mounting, stealth) are held and
applied when the fight ends. The `combat` rule is not affected: it fires as the
fight starts, before the game locks anything.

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
- If your bags are full, a two-hander is not put on over a one-hander and an
  off hand, as the off hand would have nowhere to go. It says so in chat once.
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

## In combat

Bar Control never swaps in a fight. The game refuses an addon's swap then, and in
this game a weapon swap in combat starts the global cooldown, so the spell you
cast next would be refused. Shift in a fight and your form's weapons go on as
soon as it ends.

Earlier test versions swapped in combat through the stance bar keys and lines
added to your macros. They are gone: the first login after the update takes
those lines out of every macro. In each spec, the buttons holding a macro
`/bc makemacros` made get the spell back the first time you are in that spec;
once every spec has had its turn, those macros are deleted. Until then the
other spec keeps the macros, which still cast their spell. It says in chat what
it changed.

### The draw sound

Every swap plays the sound of drawing the weapon put on. Bar Control mutes that
sound from the start, so swaps are quiet; you then hear no draw when you take
your weapons out yourself either. Untick **Mute the weapon draw sound** on the
settings page, or type `/bc drawsound on`, to have it back.

## Settings page

The settings page is under **Options > AddOns > Bar Control**. Typing `/bc`
opens it directly.

It has two parts. **When this happens** has a row for each rule above.
**One form in particular** has a row for each form: its page dropdown, the
weapons it puts on, and the **Use equipped** and **Clear** buttons. A choice
takes effect at once: there is nothing to save or apply.

At the top right, **Mute the weapon draw sound** (see above).

It does not show which page the bar is on now; `/bc list` does.

## Chat commands

Everything on the settings page can be done from chat.

| Command                       | What it does                                              |
| ----------------------------- | --------------------------------------------------------- |
| `/bc`                         | Opens the settings page (in a fight, once it ends)        |
| `/bc list`                    | Lists every rule and form (with its weapons), and the page the bar is on now |
| `/bc <rule> <1-6>`            | Sets a rule, such as `/bc mount 6`                        |
| `/bc <rule> off`              | Turns a rule off, such as `/bc shapeshift off`            |
| `/bc form <number> <1-6>`     | Gives a form its own page, such as `/bc form 2 4`         |
| `/bc form <number> off`       | Sends that form back to the `shapeshift` rule             |
| `/bc weapons <number>`        | Saves the weapons you have on for that form               |
| `/bc weapons <number> off`    | That form leaves your weapons alone again                 |
| `/bc drawsound <on\|off>`     | Plays the weapon draw sound again, or mutes it            |
| `/bc reset`                   | Back to the one starting rule                             |

`/barcontrol` works wherever `/bc` does. A form's number is the one `/bc list`
shows beside it; 0 is no form.

A command that does not make sense (a page past 6, a form the character does
not have, a rule that does not exist) changes nothing and says what it expected.

## Trivia

Leaving combat can have two pages waiting: the `nocombat` rule's, and one held
back because the game refused it mid-fight. The `nocombat` rule wins.
