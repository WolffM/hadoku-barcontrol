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
| `BarControl/BarControl.lua` | The rules, the game events that fire them, the change of page itself, and the `/bc` commands |
| `BarControl/Settings.lua`   | The page under Options > AddOns: a dropdown per rule and per form                            |
| `tests/game.lua`            | A stand-in for the game's API, and a loader that runs the addon's files as the game does    |
| `tests/test_rules.lua`      | Which page each event leaves the bar on, and what the chat commands refuse                  |
| `tests/test_settings.lua`   | What each dropdown shows and sets                                                           |
| `tools/install.sh`          | Copies the addon into the game                                                              |
| `docs/curseforge/`          | The CurseForge page's text and logo, pasted in by hand                                      |

The rules live in `BarControlDB`, saved per character: `rules` maps a rule's
name to a page, and `forms` maps a form's number to a page. A missing entry
means "do nothing" for a rule and "follow `shapeshift`" for a form.

Every rule goes through one function, `setPage`. It does nothing if the bar is
already there. Otherwise it calls the game's `ChangeActionBarPage`.

Three of the game's events fire when nothing has changed, so each handler keeps
what it last saw (the form, mounted or not, stealthed or not) and acts only on a
difference. `PLAYER_ENTERING_WORLD` records the starting state without firing a
rule, so logging in does not move the bar.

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
pinned checksum. Then it checks the syntax of every Lua file and runs the two
test files. CI (`.github/workflows/ci.yml`) runs the same script on every push
to `main` and every pull request.

The tests cannot see the game. How the settings page looks, and what the client
does with a change of page in combat, are tried in game before a release.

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
