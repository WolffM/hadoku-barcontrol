# Bar Control

What changed for players, newest first. The full guide is at
[github.com/WolffM/hadoku-barcontrol](https://github.com/WolffM/hadoku-barcontrol/blob/main/docs/guide/features.md).

## v1.1.0

- A form can put on weapons of its own: put them on, click **Use equipped** on
  that form's row in `/bc` (or type `/bc weapons <number>`), and entering the
  form puts them on from your bags. A warrior can keep a two-hander for Battle
  Stance and a sword and shield for Defensive Stance.
- A form's weapons go on a tenth of a second after the change of form, so a druid
  going from bear to cat is no longer knocked into caster form on the way.
- A form's weapons are checked after each swap and tried again until they are
  on, one hand at a time, and wait while you cast: mounting from cat form now
  puts your caster weapons on once you are mounted.
- Dying no longer sets off a rapid run of weapon swaps: nothing is tried while
  you are dead, and the form's weapons go on once you are alive.
- Weapons swap in combat too. The game lets only what you press swap in a fight,
  so your form keys (the stance bar's) now shift and swap, and every macro that
  shifts gets the lines for its form's weapons, rewritten at each login and
  `/reload`. A new **Macros** page lists every macro and the form it is for:
  a macro casting a spell that takes you out of a form, such as Entangling Roots
  or a heal, is found as **No form** by itself, from the game's own spell data.
- Damage and healing spells can have weapons of their own, set at the top of the
  Macros page: a macro casting Wrath puts on the damage weapons, one casting a
  heal the healing ones, found from the game's spell data.
- `/bc makemacros` makes macros for the human-form spells you have none for yet,
  and puts them on your bars in place of the spell.
- Entering a form no longer lags or says "That ability isn't ready yet": the form
  keys were bound anew on every change of form.
- Macros of human-form spells swap from caster form too, if a form's weapon is
  still on, and never in a form the spell can be cast in.
- `/bc` in combat opens the settings page when the fight ends, instead of an error.
- No more Lua error on a form key in combat, nor when a two-hander empties the off hand, nor a blocked-action
  error from trying a swap of its own in combat.
- The sound of drawing a weapon is muted, so swaps are quiet; it is muted when you
  draw your weapons yourself too. Untick **Mute the weapon draw sound** in the
  settings, or type `/bc drawsound on`, to have it back.
- A macro's `#showtooltip` names its spell, so its button shows the spell, not the
  weapon it puts on; so do the macros `/bc makemacros` makes.
- The rows under **One form in particular** now show each form's page and
  weapons side by side.

## v1.0.0

- The first release. Rules that switch your main action bar to a page of your
  choice when something happens: any change of form or stance, entering or
  leaving combat, mounting or dismounting, entering or leaving stealth.
- One form can have a page of its own, which wins over the rule for any form.
- A settings page under Options > AddOns, opened with `/bc`: one dropdown per
  rule and per form. The same rules can be set from chat (`/bc list` shows how).
- Rules are kept per character. A new character starts with one: any change of
  form goes back to page 1.
