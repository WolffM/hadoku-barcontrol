# Bar Control

What changed for players, newest first. The full guide is at
[github.com/WolffM/hadoku-barcontrol](https://github.com/WolffM/hadoku-barcontrol/blob/main/docs/guide/features.md).

## v1.1.0

- A form can put on weapons of its own: put them on, click **Use equipped** on
  that form's row in `/bc` (or type `/bc weapons <number>`), and entering the
  form puts them on from your bags. A warrior can keep a two-hander for Battle
  Stance and a sword and shield for Defensive Stance.
- A form's weapons go on a tenth of a second after the change of form, so a druid
  going from bear to cat is not knocked into caster form on the way.
- A form's weapons are checked after each swap and tried again until they are
  on, one hand at a time, and wait while you cast: mounting from cat form puts
  your caster weapons on once you are mounted.
- With your bags full, a two-hander is not put on over a one-hander and an off
  hand (the off hand would have nowhere to go): Bar Control says so once instead
  of trying again and again.
- Nothing is swapped while you are dead; the form's weapons go on once you are
  alive.
- Nothing is swapped in a fight: a weapon swap in combat starts the global
  cooldown, so the spell after it would fail. Shift in a fight and the form's
  weapons go on when it ends.
- The sound of drawing a weapon is muted, so swaps are quiet; it is muted when you
  draw your weapons yourself too. Untick **Mute the weapon draw sound** in the
  settings, or type `/bc drawsound on`, to have it back.
- `/bc` in combat opens the settings page when the fight ends.
- Changing form in a fight changes the page too. The game will not let an addon
  do it then, but your own press may: the stance bar's keys press Bar Control's
  buttons, and each bar button holding a form's spell gets a macro (`~Cat Form`)
  that changes the page and casts the form.
- Other page rules that fire in a fight wait for its end without asking the game
  first, so error catchers such as BugSack no longer report a blocked action.
- The rows under **One form in particular** show each form's page and weapons
  side by side.
- If you ran a test build that swapped in combat: the first login takes its
  `/equipslot` lines out of your macros. The macros `/bc makemacros` made give
  their buttons back to the spell in each spec as you use it, and are deleted
  once both specs are done. Your stance keys are the game's again.

## v1.0.0

- The first release. Rules that switch your main action bar to a page of your
  choice when something happens: any change of form or stance, entering or
  leaving combat, mounting or dismounting, entering or leaving stealth.
- One form can have a page of its own, which wins over the rule for any form.
- A settings page under Options > AddOns, opened with `/bc`: one dropdown per
  rule and per form. The same rules can be set from chat (`/bc list` shows how).
- Rules are kept per character. A new character starts with one: any change of
  form goes back to page 1.
