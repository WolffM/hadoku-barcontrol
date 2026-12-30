#!/usr/bin/env python3
"""Writes BarControl/Spells.lua from WoW: Forever's own spell tables on wago.tools.

    python3 -I tools/build_spells.py [--build 1.60.1.71542]

Bar Control needs to know which druid spells take the druid out of a form, so a
macro casting one (Entangling Roots, Rejuvenation) gets no form's weapons. The
game says so itself: a spell flagged "not while shapeshifted" (SpellMisc
Attributes_0 0x10000) cannot be cast in a form, apart from the forms its
SpellShapeshift ShapeshiftMask lists (Rejuvenation in Tree of Life). A form's bit
in that mask is 1 << (its form id - 1), the form id being the MiscValue of the
form spell's shapeshift aura (SpellEffect, aura 36).

Standard library only. Downloads are cached under ~/.cache/barcontrol/wago/.
"""
import argparse
import csv
import io
import json
import os
import pathlib
import sys
import urllib.request

WAGO = "https://wago.tools"
USER_AGENT = "BarControl-build-spells (github.com/WolffM/hadoku-barcontrol)"
DRUID = 1024           # ChrClasses bit, as SkillLineAbility's ClassMask has it
NOT_SHAPESHIFTED = 0x10000
SHAPESHIFT_AURA = "36"

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "BarControl" / "Spells.lua"


def download(url):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=120) as response:
        return response.read().decode("utf-8")


def table(cache, build, name):
    path = cache / build / f"{name}.csv"
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(download(f"{WAGO}/db2/{name}/csv?build={build}"), encoding="utf-8")
    return list(csv.DictReader(io.StringIO(path.read_text(encoding="utf-8"))))


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--build", help="a Forever build; the newest wago.tools has by default")
    args = parser.parse_args()
    cache = pathlib.Path(os.environ.get("XDG_CACHE_HOME", pathlib.Path.home() / ".cache")) / "barcontrol" / "wago"
    build = args.build or json.loads(download(f"{WAGO}/api/builds"))["wowf"][0]["version"]

    names = {int(r["ID"]): r["Name_lang"] for r in table(cache, build, "SpellName")}
    druid = {int(r["Spell"]) for r in table(cache, build, "SkillLineAbility")
             if int(r["ClassMask"] or 0) & DRUID}
    forms = {}
    for r in table(cache, build, "SpellEffect"):
        if r["EffectAura"] == SHAPESHIFT_AURA and int(r["SpellID"]) in druid:
            forms[int(r["SpellID"])] = 1 << (int(r["EffectMiscValue_0"]) - 1)
    flagged = {int(r["SpellID"]) for r in table(cache, build, "SpellMisc")
               if int(r["DifficultyID"]) == 0 and int(r["Attributes_0"]) & NOT_SHAPESHIFTED}
    masks = {int(r["SpellID"]): int(r["ShapeshiftMask_0"]) for r in table(cache, build, "SpellShapeshift")}

    caster = {s: masks.get(s, 0) for s in druid & flagged if s not in forms and s in names}
    if not forms or not caster:
        sys.exit(f"build {build}: found {len(forms)} druid forms and {len(caster)} caster spells; "
                 "the tables changed shape")

    lines = [
        f"-- Written by tools/build_spells.py from WoW: Forever build {build}'s tables on",
        "-- wago.tools. Do not edit; run the script again.",
        "local _, ns = ...",
        "",
        "-- A druid spell that cannot be cast in a form, which takes the druid out of it:",
        "-- [spell id] = the forms it can still be cast in (ShapeshiftMask bits).",
        "ns.CASTER_SPELLS = {",
    ]
    lines += [f"    [{s}] = {caster[s]}, -- {names[s]}" for s in sorted(caster)]
    lines += ["}", "", "-- A druid form's spell: [spell id] = its bit in ShapeshiftMask.", "ns.FORM_BITS = {"]
    lines += [f"    [{s}] = {forms[s]}, -- {names.get(s, '?')}" for s in sorted(forms)]
    lines += ["}", ""]
    OUT.write_text("\n".join(lines), encoding="utf-8")
    print(f"{OUT.relative_to(ROOT)}: {len(caster)} caster spells, {len(forms)} forms, build {build}")


if __name__ == "__main__":
    main()
