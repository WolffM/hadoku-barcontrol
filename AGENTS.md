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
- **No page changes in combat: held, never tried.** Forever refuses
  `ChangeActionBarPage` in combat (`ADDON_ACTION_BLOCKED` on `SetActionBarPage`,
  2026-12-30 and 2027-01-01). The addon used to try once a session and learn from
  the refusal, which BugSack sounded as an error each session: a form pressed in a
  fight fires `UPDATE_SHAPESHIFT_FORM` inside the click. Now `InCombatLockdown()`
  holds the page until `PLAYER_REGEN_ENABLED`.
- **In combat the page changes only by the player's press** (the user, 2027-01-01:
  "if i'm in combat, it should still change the action bar"). `/changeactionbar` is
  a secure command (`SlashCommands.lua`, `C_ActionBar.SetActionBarPage`), so the
  stance bar's keys are overridden (`SetOverrideBindingClick`, bound again only on a
  change) to `SecureActionButtonTemplate` buttons of type `macro`, and each bar
  button of the spec in use holding a form's spell takes a character macro named
  `~` and the spell (`setButtons`). Each is `/changeactionbar` with `[form:n]` read
  before the cast, then `/cast` the form: no weapon swap, so no GCD. The macros
  are found by name and never deleted (a deleted macro empties the other spec's
  buttons); with no page they only cast. They are made 3 s after login, as the
  character's macros load after the account's, and not on `UPDATE_MACROS`, which
  their own edits fire. Unseen in the game: that `/changeactionbar` runs in combat
  from a macro here, that `CreateMacro` sorts by name (the indexes are read again),
  and that a form's bonus bar shows, as `ActionBarController.lua` says it does only
  on page 1.
- **Never touch the bar's secure state.** Paging the main bar through its state
  driver or attributes from addon code taints it, and a tainted bar stops
  working in combat for the rest of the session.
- **A new widget call needs a client that has it.** The settings page uses only
  what other addons already use in this client: `Settings.RegisterCanvasLayoutCategory`,
  `DropdownButton` with `WowStyle1DropdownTemplate`, `SetupMenu`, `CreateRadio`.
  The stand-in answers any method name, so a call the client lacks passes the
  tests and breaks in game. Try a new one in game.
- **A form's weapons are swapped as the game's Equipment Manager swaps.**
  `C_Container.PickupContainerItem` then `PickupInventoryItem` on slot 16 or 17, as
  `EquipmentManager.lua` does; main hand first, and the off hand waits when it does.
  Seen working in game, out of combat, on 2026-12-29 and 30. The swap waits 0.1 s (the
  user's choice; it was 0.5) after `UPDATE_SHAPESHIFT_FORM` and is for the form held
  then (`SETTLE_SECONDS`): going bear to cat, the game reports no form for a moment,
  and a swap then left the druid in caster form. The form is also read again 0.1 s
  after each event, as bear to caster once left the bear's weapon on. Never
  `ClearCursor` before a swap: an item the player holds is theirs, so the swap waits
  for it (`C_Timer` retries, 40 at 0.25 s). It waits too while casting
  (`UnitCastingInfo`). Each pass tries one slot and the next pass checks it took: the
  game refused a swap mid-mount (`ADDON_ACTION_BLOCKED` out of combat, retried) and
  said "You can't do that right now" to both hands in one instant. Nothing is tried
  while dead (`UnitIsDeadOrGhost`): each retry drew "You can't do that when you're
  dead"; `PLAYER_ALIVE` and `PLAYER_UNGHOST` start the swap again. Only main and off
  hand are saved, never ranged (a bow kept with a form would undo an upgrade).
  A two-hander over both hands needs a free slot of a general bag
  (`GetContainerNumFreeSlots`, family 0) for the off hand: without one it is not
  tried ("full"), and the game's `ERR_INV_FULL` within a second of a try stops the
  swap too (`fullTurn`). The user, 2027-01-01, saw it retried without end. Unseen
  in the game: the item's `INVTYPE_2HWEAPON` from `C_Item.GetItemInfoInstant`.
- **Nothing swaps in combat, by design.** An addon's own pickup is refused then, even
  for weapons (ItemRack 4.60's `ItemRackEquip.lua`; BugSack caught the
  `ADDON_ACTION_BLOCKED` on 2026-12-30), so the swap is held to `PLAYER_REGEN_ENABLED`
  and never tried. A secure key or macro may swap in combat, and development did
  (the stance keys overridden to macro buttons, `/equipslot` lines written into every
  macro, `/bc makemacros`), but **a weapon swap in combat starts the GCD here**: in
  the user's traces of 2026-12-30 a swap in combat was followed by "not ready yet" on
  the next cast, Cat Form or Rejuvenation, about 1.5 s after the swap and after the
  last spell's GCD had ended; a press with nothing to swap cast at once, and out of
  combat a swap cost nothing. The user then had it all taken out ("it's nonsense").
  `cleanOldMacros` takes the old lines (`OLD_LINE`) out of every macro, and deletes
  the character macros `/bc makemacros` made, a druid's of its exact shape (the user
  chose deleting), but only after each spec has had their buttons given the spell
  back: an addon can change only the active spec's bars
  (`C_SpecializationInfo.GetActiveSpecGroup`, `GetNumSpecGroups`, as Forever's
  `Blizzard_ClassTalentsFrame.lua` reads them; `ACTIVE_TALENT_GROUP_CHANGED`).
  State is `db.oldMacros`. The character's macros load after the account's: the first
  version ran on `UPDATE_MACROS` with only the account's loaded and marked itself done
  (`db.macrosCleaned`, now dropped), so it waits until some are seen. A spec whose
  180 buttons all read empty is not loaded yet. Seen only in the stub.
- **Forever has secret values.** In combat some numbers the game gives an addon are
  secret (a spell's cooldown), and comparing one errors ("attempt to compare a secret
  number value", BugSack, 2026-12-30). Check `issecretvalue` before arithmetic on
  what the game gives in combat; a cooldown's `isActive` never is. An empty slot's
  `GetInventoryItemID` gives no value, not nil: `tostring()` of it errors.
- **The weapon draw sound is muted outright, not around a swap** (`DRAW_SOUNDS`,
  `ns.ApplyDrawSound`, `db.drawSound` to have it back): the user, 2026-12-29. The
  files are the `Material` table's unsheathe kits through `SoundKitEntry` (build
  71619). Unseen in the game: that `MuteSoundFile` exists in this client (its API docs
  list no sound functions) and that the sound the user heard is among these.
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
