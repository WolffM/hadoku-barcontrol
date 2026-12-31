# Contributing

## Running it locally

You need World of Warcraft: Forever and a shell with `bash`, `rsync`, `curl`,
`make` and a C compiler (the tests build Lua).

```sh
git clone https://github.com/WolffM/hadoku-barcontrol
cd hadoku-barcontrol
BARCONTROL_WOW_DIR="/path/to/World of Warcraft/_forever_" tools/install.sh
```

That copies `BarControl/` into the game's `Interface/AddOns` and remembers the
path, so the next run is just `tools/install.sh`. After a change to a `.lua`
file, type `/reload` in game. After adding a file or changing the TOC, restart
the game: it reads the list of files only when it starts.

## Architecture

The addon is two Lua files that share one table, loaded in the order the TOC
lists them.

| Path                        | What it is                                                                                  |
| --------------------------- | ------------------------------------------------------------------------------------------- |
| `BarControl/BarControl.toc` | What the game reads first: the addon's name, its files in order, what it saves               |
| `BarControl/BarControl.lua` | The rules, the game events that fire them, the change of page itself, a form's weapon swap, the one-time cleanup of old macros, and the `/bc` commands |
| `BarControl/Settings.lua`   | The page under Options > AddOns: a dropdown per rule, and per form a dropdown and its weapons |
| `tests/game.lua`            | A stand-in for the game's API, and a loader that runs the addon's files as the game does    |
| `tests/test_rules.lua`      | Which page each event leaves the bar on, and what the chat commands refuse                  |
| `tests/test_settings.lua`   | What each dropdown and weapons button shows and sets                                        |
| `tests/test_cleanup.lua`    | The one-time cleanup of the old swap lines and made macros, on the user's own macros         |
| `tests/test_weapons.lua`    | What a form's weapons swap takes from where, when it waits, and what it refuses              |
| `tools/install.sh`          | Copies the addon into the game                                                              |
| `docs/curseforge/`          | The CurseForge page's text and logo, pasted in by hand                                      |

The rules live in `BarControlDB`, saved per character: `rules` maps a rule's
name to a page, `forms` maps a form's number to a page, and `weapons` maps a
form's number to the item links to put in the main hand (16) and off hand (17).
A missing entry means "do nothing" for a rule, "follow `shapeshift`" for a form's
page, and "leave the weapons" for its weapons.

Every rule goes through one function, `setPage`. It does nothing if the bar is
already there. Otherwise it calls the game's `ChangeActionBarPage`.

Three of the game's events fire when nothing has changed, so each handler keeps
what it last saw (the form, mounted or not, stealthed or not) and acts only on a
difference. `PLAYER_ENTERING_WORLD` records the starting state without firing a
rule, so logging in does not move the bar.

A change of form also calls `swapWeapons`, a tenth of a second later
(`SETTLE_SECONDS`), for the form held by then. It does what the game's own
Equipment Manager does (`EquipmentManager.lua`): `C_Container.PickupContainerItem`
on the bag slot, then `PickupInventoryItem` on the weapon slot, which swaps the
two. A locked item or one on the cursor waits for a `C_Timer` retry; each change
of form starts a new turn, and a retry from an older turn stops. The form is
also read again a tenth of a second after each event, in case the event came
first.

In combat the game refuses that pickup from addon code, even for weapons, so a
swap waits for `PLAYER_REGEN_ENABLED`. Development once swapped in combat through
the stance bar's keys and `/equipslot` lines in macros, but a swap in combat
starts the GCD here, and the cast after it was refused. `cleanOldMacros` takes
those lines out of every macro once per character, and deletes the character
macros `/bc makemacros` made (a druid's, the question mark icon, `#showtooltip`
and `/cast` of one spell), putting the spell back on their buttons
(`C_Spell.PickupSpell`, `PlaceAction`).

Whether the client lets an addon change the page during combat is not known in
advance. If the game answers a call with `ADDON_ACTION_BLOCKED`, the addon notes
that this client refuses, keeps the page it wanted, and applies it on
`PLAYER_REGEN_ENABLED`, when combat ends. Later calls in combat are held
without being tried.

More, for an agent or anyone changing the code: [AGENTS.md](../../AGENTS.md).

## Tests and gates

```sh
tests/run_tests.sh
```

The first run builds Lua 5.1.5 under `~/.cache/barcontrol`, checked against a
pinned checksum. Then it checks the syntax of every Lua file and runs the
test files. CI (`.github/workflows/ci.yml`) runs the same script on every push
to `main` and every pull request.

The tests cannot see the game. How the settings page looks, what the client
does with a change of page in combat, and whether a weapon swap goes through,
are tried in game before a release.

## Releasing

1. Add a section for the version to `CHANGELOG.md`, in words for players.
2. Tag it: `git tag v1.2.3 && git push origin v1.2.3`.

The tag runs `.github/workflows/release.yml`. The BigWigs packager builds the
zip from `BarControl/` (see `.pkgmeta`), writes the tag into the TOC's version,
attaches the zip to a GitHub release and uploads it to CurseForge. The same zip
is attached again as `BarControl.zip`, which the README's Download button links.

To try the build without publishing anything:

```sh
gh workflow run release.yml
```

The CurseForge page itself (name, summary, description, logo) is in
`docs/curseforge/` and is pasted into the project's settings by hand. Nothing
syncs it.

## Trivia

The stand-in for the game answers any method a widget is asked for with a
function that does nothing. That keeps the tests short, and it means a call the
real client lacks passes them (`719e2a3`).
