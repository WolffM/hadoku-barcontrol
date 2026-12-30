#!/usr/bin/env python3
"""Writes BarControl/Spells.lua from WoW: Forever's own spell tables on wago.tools.

    python3 -I tools/build_spells.py [--build 1.60.1.71542]

Bar Control needs to know which druid spells take the druid out of a form, so a
macro casting one (Entangling Roots, Rejuvenation) gets no form's weapons. The
game says so itself: a spell flagged "not while shapeshifted" (SpellMisc
Attributes_0 0x10000) cannot be cast in a form, apart from the forms its
SpellShapeshift ShapeshiftMask lists (Rejuvenation in Tree of Life). A form's bit
in that mask is 1 << (its form id - 1), the form id being the MiscValue of the
form spell's shapeshift aura (SpellEffect, aura 36). A spell striking with the
weapon (Lacerate) is a form's ability, whatever its flag says, and is left out.

Each is also a damage spell (it deals damage, or targets an enemy: Hurricane's
damage is a ground effect's), a healing spell (it heals), or neither (a buff, a
cure), by its effects and the spells they trigger, so a macro can put on the
weapons for damage or for healing.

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
WEAPON_EFFECTS = {17, 31, 58, 121}          # weapon damage, of a percent, normalized
DAMAGE_EFFECTS, HEAL_EFFECTS = {2}, {10}    # school damage; heal
DAMAGE_AURAS, HEAL_AURAS = {3}, {8}         # periodic damage; periodic heal
ENEMY_TARGETS = {6, 15, 16, 28, 53, 54}     # an enemy, enemies about a point or in a cone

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
    effects = {}
    for r in table(cache, build, "SpellEffect"):
        effects.setdefault(int(r["SpellID"]), []).append(r)

    def kinds(spell, depth=0):
        found = set()
        for r in effects.get(spell, []):
            effect, aura = int(r["Effect"]), int(r["EffectAura"])
            targets = {int(r["ImplicitTarget_0"]), int(r["ImplicitTarget_1"])}
            if effect in DAMAGE_EFFECTS or aura in DAMAGE_AURAS or targets & ENEMY_TARGETS:
                found.add("damage")
            if effect in HEAL_EFFECTS or aura in HEAL_AURAS:
                found.add("healing")
            if effect in WEAPON_EFFECTS:
                found.add("weapon")
            trigger = int(r["EffectTriggerSpell"] or 0)
            if trigger and depth < 3:
                found |= kinds(trigger, depth + 1) - {"weapon"}
        return found

    caster = {s: masks.get(s, 0) for s in druid & flagged
              if s not in forms and s in names and "weapon" not in kinds(s)}
    # Healing wins: a heal that also strikes (none yet) is cast for its healing.
    kind = {}
    for s in caster:
        found = kinds(s)
        if "healing" in found:
            kind[s] = "healing"
        elif "damage" in found:
            kind[s] = "damage"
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
    lines += ["}", "", "-- What each of those does: [spell id] = \"damage\" or \"healing\"; a buff or a",
              "-- cure is neither.", "ns.SPELL_KINDS = {"]
    lines += [f'    [{s}] = "{kind[s]}", -- {names[s]}' for s in sorted(kind)]
    lines += ["}", "", "-- A druid form's spell: [spell id] = its bit in ShapeshiftMask.", "ns.FORM_BITS = {"]
    lines += [f"    [{s}] = {forms[s]}, -- {names.get(s, '?')}" for s in sorted(forms)]
    lines += ["}", ""]
    OUT.write_text("\n".join(lines), encoding="utf-8")
    counts = {k: sum(1 for v in kind.values() if v == k) for k in ("damage", "healing")}
    print(f"{OUT.relative_to(ROOT)}: {len(caster)} caster spells ({counts['damage']} damage, "
          f"{counts['healing']} healing), {len(forms)} forms, build {build}")


if __name__ == "__main__":
    main()
