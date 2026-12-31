# Bar Control (hadoku-barcontrol)

A World of Warcraft: Forever addon that puts the main action bar on a chosen
page when something happens (a change of form, combat, mounting, stealth). What
it does for a player is in [docs/guide/features.md](docs/guide/features.md); how
the parts fit is in [docs/guide/contributing.md](docs/guide/contributing.md).
This file is what an agent needs that those do not say.

## Layout

| Path                       | What it is                                                           |
| -------------------------- | -------------------------------------------------------------------- |
| `BarControl/`              | The addon, exactly as it sits in the game's `Interface/AddOns`       |
| `BarControl/BarControl.lua`| The rules, the events that fire them, and the `/bc` chat commands    |
| `BarControl/Settings.lua`  | The page under Options > AddOns                                      |
| `tools/install.sh`         | Copies the addon into the game                                       |
| `tests/`                   | Lua 5.1 tests behind a stand-in for the game's API (`tests/game.lua`)|
| `docs/curseforge/`         | The CurseForge page, pasted in by hand                               |

## Rules that are easy to break

- **The game runs Lua 5.1.** No `goto`, no integer division, no `table.unpack`.
  The tests build Lua 5.1.5 for that reason; a newer Lua accepts code the game
  rejects.
- **A rule fires on a change, never on an event alone.** `UPDATE_SHAPESHIFT_FORM`,
  `UPDATE_STEALTH` and `PLAYER_MOUNT_DISPLAY_CHANGED` also fire when nothing
  changed (cooldowns, usability). Each handler compares against the state it
  last saw, and `PLAYER_ENTERING_WORLD` sets that state without firing a rule.
  Without the compare the bar snaps back to a page every few seconds.
- **Nothing is known about combat until the client says so.** Whether WoW:
  Forever lets an addon call `ChangeActionBarPage` in combat has not been
  settled in game. The addon tries, and if the client answers
  `ADDON_ACTION_BLOCKED` it holds the page until `PLAYER_REGEN_ENABLED` and says
  so once. Keep both paths; `tests/test_rules.lua` covers each.
- **Never touch the bar's secure state.** Paging the main bar through its state
  driver or attributes from addon code taints it, and a tainted bar stops
  working in combat for the rest of the session.
- **A new widget call needs a client that has it.** The settings page uses only
  what other addons already use in this client: `Settings.RegisterCanvasLayoutCategory`,
  `DropdownButton` with `WowStyle1DropdownTemplate`, `SetupMenu`, `CreateRadio`.
  The stand-in answers any method name, so a call the client lacks passes the
  tests and breaks in game. Try a new one in game.
- **A form's weapons are swapped as the game's Equipment Manager swaps, unseen in
  game.** `C_Container.PickupContainerItem` then `PickupInventoryItem` on slot 16 or
  17, as `EquipmentManager.lua` does; main hand first, and the off hand waits when
  it does. The swap waits 0.1 s (the user's choice; it was 0.5) after `UPDATE_SHAPESHIFT_FORM` and is for the form
  held then (`SETTLE_SECONDS`): on 2026-12-29 the user's druid, going bear to cat,
  ended in caster form, likely from a swap fired on the moment of no form between
  the two. Not confirmed: the weapons saved were not yet on disk. The same day bear
  to caster form left the bear's weapon on, cause unknown. Now the form is read again
  0.1 s after each `UPDATE_SHAPESHIFT_FORM` (in case the event comes before the
  game has the new form), and `BarControlDB.trace` keeps the last 40 steps: each
  change of form and how it was seen, what each slot did, and the equipment
  changes and game errors within 3 s of a swap. Read it in the saved file when a
  swap does not happen, and drop the trace once swaps are seen working. Never `ClearCursor` before a swap: an item the player holds is theirs,
  so the swap waits for it (`C_Timer` retries, 40 at 0.25 s). It waits too while
  casting (`UnitCastingInfo`). Each pass tries one slot and the next pass checks it
  took: the trace of 2026-12-29 showed the game refuse a swap mid-mount (left in
  hand, `ADDON_ACTION_BLOCKED` out of combat) and say "You can't do that right now"
  to both hands in one instant, where the addon had counted each try as done. A
  block out of combat is only retried; only in combat does it hold swaps till
  combat ends. Nothing is tried while dead (`UnitIsDeadOrGhost`): each retry drew
  "You can't do that when you're dead" on 2026-12-29; `PLAYER_ALIVE` and
  `PLAYER_UNGHOST` start the swap again. In combat an addon's own pickup is
  refused even for weapons: ItemRack 4.60 on Forever says so
  (`ItemRackEquip.lua`, "Ordinary Lua transactions cannot perform protected
  pickups during combat, even for weapons") and swaps weapons in combat only from
  a secure key the player presses. The player can swap in combat; event-driven
  code cannot. Only main and off
  hand are saved, never ranged (a bow kept with a form would undo an upgrade; the
  agent's choice, 2026-12-29). Whether this client lets an addon swap weapons in
  combat is unknown: it tries, and on `ADDON_ACTION_BLOCKED` holds the swap until
  `PLAYER_REGEN_ENABLED`, as for pages. That a swap fired from
  `UPDATE_SHAPESHIFT_FORM` goes through at all is not yet seen.
- **In combat, weapons swap only from a key or macro, so Bar Control writes them,
  unseen in game.** The user asked on 2026-12-29 for no macros of their own to
  write: the stance bar's keys (`SHAPESHIFTBUTTON<n>`) are overridden
  (`SetOverrideBindingClick`) to `SecureActionButtonTemplate` buttons of type
  `macro` (`/equipslot [form:n]` no form's weapons, `/equipslot [noform:n]` the
  form's, `/cast` the form), and every macro for a form gets `/equipslot` lines,
  rewritten at login, `/reload` (`PLAYER_ENTERING_WORLD`, `UPDATE_MACROS`) and on a
  change. Only lines matching `MANAGED` are touched, and a macro for no form here
  is left whole (account macros are shared). Unseen: that `/equipslot` with a form
  condition swaps in combat on Forever, that the condition reads the form before
  the cast in the same press, and that an override binding click fires the button
  once (`RegisterForClicks("AnyUp", "AnyDown")`, as `SecureActionButton_OnClick`
  picks down or up by `ActionButtonUseKeyDown`). `tests/test_macros.lua` uses the
  user's druid's own macros (`WTF/Account/<account>/macros-cache.txt`).
- **Which druid spells leave a form is the game's tables, `Spells.lua`, never a
  list by hand.** `tools/build_spells.py` writes it: druid spells (`SkillLineAbility`
  `ClassMask` 1024) flagged not while shapeshifted (`SpellMisc` `Attributes_0`
  0x10000), with `SpellShapeshift.ShapeshiftMask_0`, a form's bit being
  1 << (form id - 1) from its spell's aura 36 (`SpellEffect`). On build 71619 it
  holds Entangling Roots, the heals and Moonfire, and not Barkskin, Nature's Grasp
  or any cat or bear ability (Tiger's Fury's cat comes from `SpellAuraRestrictions`,
  mask 0 but unflagged). Rebuild it when Forever's build changes. A macro's spell is
  looked up by `C_Spell.GetSpellInfo(name).spellID`, the rank known: unseen in game.
  A spell striking with the weapon (effects 17, 31, 58, 121) is left out: Forever's
  Lacerate is flagged, mask 0, a bear strike. `SPELL_KINDS` (the user, 2026-12-29:
  damage and healing spells want different weapons) is damage for school or
  periodic damage or an enemy target (Hurricane's damage is an area trigger's,
  effect 179), healing for a heal or periodic heal, following triggered spells
  three deep (Starfall). Their sets' lines are `/equipslot [] …`: `[]` is the
  marker that they are Bar Control's, an empty condition being always true.
  `/bc makemacros` changes the player's bars (`PlaceAction`), so it runs only when
  typed; seen working on 2026-12-29 (15 macros made). No form's lines are `[]`, any
  time, or `[noform:…]` for the forms the spell can be cast in: the user, the same
  day, "it should work even if not coming from a form".
- **The weapon draw sound is muted outright, not around a swap** (`DRAW_SOUNDS`,
  `ns.ApplyDrawSound`, `db.drawSound` to have it back). The swaps run in macros and
  form keys, where no code of Bar Control's runs. The files are the `Material` table's
  unsheathe kits through `SoundKitEntry` (build 71619). Unseen in the game: that
  `MuteSoundFile` exists in this client (its API docs list no sound functions) and
  that the sound the user heard is among these.
- **The trace notes each form key's press** (`ns.KeyPressed`, a `PreClick` hook on the
  key's own button): mounted, form, the form spell's cooldown, then the casts, failures
  and errors of the next 3 seconds. The user, 2026-12-30: mount to cat sometimes takes
  more than a GCD since the keys came, the sequence not yet pinned down. The secure
  button acts on one of key down or up only (`SecureActionButton_OnClick`'s
  `clickAction`), so a press is not run twice. An empty slot's `GetInventoryItemID`
  gives no value, not nil: BugSack caught `tostring()` of it the same day.
  Every cast, failure and error of the player's is traced too (80 steps), with the
  spell's cooldown. **Forever has secret values**: in combat a cooldown's numbers
  are secret, and comparing one errors ("attempt to compare a secret number value",
  BugSack, 2026-12-30). Check `issecretvalue` before any arithmetic on what the game
  gives in combat; `isActive` is never secret. A step repeating one of the last two is
  counted (` x5`), and the trace keeps 150. `/bc mark [note]` copies the last 60 into
  `db.marks` (five kept), so the user need not reload at once: read the marks first.
- **The form keys are bound again only on a change** (`SetKeys`, a signature of
  forms, keys and macro text). `UPDATE_SHAPESHIFT_FORMS` fires on changing form; binding
  then, while F3 was held, sent its key-up to the new binding and cast Cat Form twice:
  the user saw "That ability isn't ready yet" and lag entering cat form (2026-12-29;
  the mechanism is inferred, not traced). A key Bar Control holds may read as unbound
  through `GetBindingKey`; the last keys bound are kept then.
- **The settings canvas is about 680 by 569** (`Blizzard_SettingsPanel.xml`: 920 by
  724, its list 199 wide). A druid's page fills about 550 of it; a new section of
  rows will not fit without a scroll frame, which is why a form's weapons share
  its row.
- **Rules are per character** (`SavedVariablesPerCharacter: BarControlDB`): a
  warrior's stances and a druid's forms want different pages.
- **A new file or a changed TOC needs the game restarted**, not `/reload`.

## Tests

```sh
tests/run_tests.sh
```

`tests/game.lua` stands in for the game: it loads the files the TOC lists, in
its order, and lets a test set what the game is doing, send events and type
`/bc`. A test says in a comment what it expects and why.

## The guide

`docs/guide/` is how this repo explains itself and `docs/guide/wiki.yml` is its
page on the hadoku wiki. A feature added, renamed or removed changes the guide
in the same commit.

## Releasing

A tag `v*` runs `.github/workflows/release.yml`: the BigWigs packager builds the
zip from `BarControl/` (`.pkgmeta`) and attaches it to a GitHub release, also as
`BarControl.zip` for the README's Download button, and uploads it to CurseForge
once the TOC names a project. `gh workflow run release.yml` builds a trial zip
as an artifact and publishes nothing. Before a tag, add its section to
`CHANGELOG.md`, in words for players: the packager uploads that file as the
changelog (`manual-changelog`), never the commit log. The CurseForge page is
`docs/curseforge/`, pasted in by hand: its description outlasts releases (no
counts, versions or commands), so a release never needs it pasted again.
