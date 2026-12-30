# Bar Control

Bar Control is an addon for World of Warcraft: Forever. It decides which page
your main action bar is on, so you do not have to.

The main action bar has six pages, and the game leaves it on whichever one you
last chose. That goes wrong when the bar is meant to change by itself. A druid's
bar shows cat form's buttons only while it is on page 1: shift into cat form on
page 2 and the bar stays on page 2, with none of the form's abilities on it.

Bar Control fixes that with rules. A rule says: when this happens, go to that
page. Out of the box there is one, and it covers the case above: on any change
of form or stance, go to page 1. You can add more, for entering and leaving
combat, mounting and dismounting, and entering and leaving stealth, and you can
give one form a page of its own, and weapons of its own that go on when you
enter it.

Type `/bc` in game to open its settings page, where each rule is a dropdown.

- [Features](features.md): the rules, a page for one form, weapons for a form, the settings page, the chat commands.
- [Contributing](contributing.md): running it, how the parts fit, the tests.
- [History](history.md): one day in a folder, then a repository.
- [Trivia](trivia.md)

## Trivia

The first rule the addon had is still its only default: any change of form goes
back to page 1 ([features](features.md#rules)).
