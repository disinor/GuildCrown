"""Builds GuildCrown/data/*.lua and data/en/*.lua (English names) from the WoW Forever client tables.

Usage (from the addon folder):
  python3 dev/datagen/build.py                 # latest wowf build on wago.tools
  python3 dev/datagen/build.py 1.60.1.71542    # a given build
  python3 dev/datagen/build.py --check         # build and validate, write nothing

Downloads are cached in dev/datagen/cache/<build>/ (not committed).
Exit code 1 when validation finds errors; nothing is written then.
"""
import datetime
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gcdata  # noqa: E402

ADDON = os.path.dirname(os.path.dirname(HERE))
DATA = os.path.join(ADDON, "data")
FILES = [
    ("Enchants", "enchants from Enchanting and items, \"name|slots|temporary|minSkill|spellIDs|itemIDs|"
                 "effect:points:arg;...\""),
    ("Consumables", "raid consumables, \"name|kind|requiredLevel|buffSpellIDs\""),
    ("Buffs", "buff spellID -> name"),
    ("Raids", "raid maps, { name, size, liveInForever, {{encounterID, name}} }"),
]


def main(argv):
    check = "--check" in argv
    args = [a for a in argv if not a.startswith("--")]
    build = args[0] if args else gcdata.latest_build()
    print("WoW Forever build", build)
    folder = gcdata.fetch(build, os.path.join(HERE, "cache"))
    folder_en = gcdata.fetch(build, os.path.join(HERE, "cache"), gcdata.NAME_TABLES, locale=gcdata.LOCALE_EN)
    live = gcdata.load_json(os.path.join(HERE, "live.json"), {})
    profiles = gcdata.load_json(os.path.join(HERE, "profiles.json"), {})
    data, errors, warnings = gcdata.build_all(folder, live, profiles)
    print("enchants %d, consumables %d, buffs %d, raids %d (%d live)" % (
        len(data["enchants"]), len(data["consumables"]), len(data["buffs"]), len(data["raids"]),
        sum(1 for r in data["raids"].values() if r["live"])))
    for w in warnings[:20]:
        print("warning:", w)
    if len(warnings) > 20:
        print("warning: ... and %d more" % (len(warnings) - 20))
    for e in errors:
        print("ERROR:", e)
    if errors:
        return 1
    if check:
        return 0
    meta = {"build": build, "date": datetime.date.today().isoformat(),
            "source": "wago.tools DB2 export, product wowf, locale " + gcdata.LOCALE}
    os.makedirs(DATA, exist_ok=True)
    rows = gcdata.compact(data)
    total = 0
    for name, comment in FILES:
        total += gcdata.emit(os.path.join(DATA, name + ".lua"), name, meta, rows[name], comment)
    total += gcdata.emit(os.path.join(DATA, "Places.lua"), "Places", meta, gcdata.build_places(folder, folder_en),
                         "dungeons, raids and battlegrounds, mapID -> \"Russian|English\"")
    total += gcdata.emit(os.path.join(DATA, "Recipes.lua"), "Recipes", meta, gcdata.build_recipes(folder),
                         "skill line -> recipe spell IDs, each the difference from the one before in base 36")
    total += gcdata.emit(os.path.join(DATA, "RecipeGroups.lua"), "RecipeGroups", meta,
                         gcdata.build_recipe_groups(folder, folder_en),
                         "groups of the profession window, category -> \"order|Russian|English|recipe spell IDs\"")
    os.makedirs(os.path.join(DATA, "en"), exist_ok=True)
    meta_en = dict(meta, source=meta["source"].replace(gcdata.LOCALE, gcdata.LOCALE_EN))
    rows_en = gcdata.compact(gcdata.in_english(data, folder_en))
    for name, comment in FILES:
        total += gcdata.emit(os.path.join(DATA, "en", name + ".lua"), name, meta_en, rows_en[name], comment, "en")
    curated = {"profiles": profiles.get("profiles", {}), "worldBuffs": live.get("worldBuffs", [])}
    total += gcdata.emit(os.path.join(DATA, "Profiles.lua"), "Profiles", meta,
                         {"profiles": curated["profiles"], "worldBuffs": curated["worldBuffs"]},
                         "recommendations (hand-written in dev/datagen/profiles.json and live.json)")
    print("wrote data/*.lua, %d KB" % (total // 1024))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
