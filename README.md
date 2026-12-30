# Bar Control

[![Download zip](https://img.shields.io/github/v/release/WolffM/hadoku-barcontrol?label=Download%20zip&style=for-the-badge)](https://github.com/WolffM/hadoku-barcontrol/releases/latest/download/BarControl.zip)

**Guide:** [overview](docs/guide/index.md) · [features](docs/guide/features.md) · [contributing](docs/guide/contributing.md) · [history](docs/guide/history.md) · [trivia](docs/guide/trivia.md)

A World of Warcraft: Forever addon that decides which page your main action bar
is on. You give it rules: when I change form, go to page 1; when I mount, go to
page 6; when I enter cat form, go to page 2. It follows them, so a bar left on
the wrong page no longer hides the buttons a form or a fight needs. Type `/bc`
in game for its settings page.

## Install

**Download zip** above is the newest release
([all releases](https://github.com/WolffM/hadoku-barcontrol/releases)). Unzip it
into `_forever_/Interface/AddOns`, so that the folder
`Interface/AddOns/BarControl` holds `BarControl.toc`, and restart the game.

**From the source**, to work on it:

```sh
git clone https://github.com/WolffM/hadoku-barcontrol
cd hadoku-barcontrol
BARCONTROL_WOW_DIR="/path/to/World of Warcraft/_forever_" tools/install.sh
```

This copies `BarControl/` into the game's `Interface/AddOns`. The game path is
remembered, so later runs are just `tools/install.sh`.

| Command              | What it does                    |
| -------------------- | ------------------------------- |
| `tools/install.sh`   | Copy the addon into the game    |
| `tests/run_tests.sh` | Run every test                  |
| `python3 -I tools/build_spells.py` | Rewrite `BarControl/Spells.lua` from the game's spell tables |

What each rule does is in [features.md](docs/guide/features.md); how the parts
fit together is in [contributing.md](docs/guide/contributing.md).

## Licence

MIT, see [LICENSE](LICENSE).
