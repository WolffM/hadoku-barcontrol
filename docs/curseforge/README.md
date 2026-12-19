# The CurseForge page

The project is not created yet: CurseForge makes one only on its website. Once
it exists, write its number here and as `## X-Curse-Project-ID` in
`BarControl/BarControl.toc`; a release tag uploads to it from then on.

Nothing syncs the page from here: the release workflow uploads files and their
changelog, and the rest is pasted into the project's settings by hand. Keep it
equal to this folder, and change this folder first.

| Setting               | Value                                                                    |
| --------------------- | ------------------------------------------------------------------------ |
| Name                  | Bar Control                                                              |
| Summary               | Keeps your action bar on the right page in WoW: Forever: switch pages when you shapeshift, enter combat, mount or stealth. |
| Logo                  | `logo.png` (512×512, drawn as `logo.svg`)                                |
| Main category         | Action Bars                                                              |
| Additional categories | Combat, Class                                                            |
| Description           | `description.md`, with the Markdown editor                               |
| License               | MIT License                                                              |
| Allow comments        | On                                                                       |
| Experimental          | Off                                                                      |
| Source                | https://github.com/WolffM/hadoku-barcontrol                              |
| Issues                | https://github.com/WolffM/hadoku-barcontrol/issues                       |

The description is written to outlast releases, so that it is pasted once: it
says what Bar Control is for and links to the guide and the changelog for the
rest. No counts, versions, commands or features of one release; a release's news
goes in `CHANGELOG.md`, which the packager uploads with the file. Change the
description only when something it says stops being true.

Screenshots go on the project's Images tab and need the game: the settings page,
and `/bc list` in chat.

To redraw the logo, edit `logo.svg` and render it:

```sh
python3 -m venv /tmp/cairosvg && /tmp/cairosvg/bin/pip install cairosvg
/tmp/cairosvg/bin/python -c "import cairosvg; cairosvg.svg2png(url='docs/curseforge/logo.svg', write_to='docs/curseforge/logo.png', output_width=512, output_height=512)"
```
