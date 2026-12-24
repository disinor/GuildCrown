"""GuildCrown game-data generator: reads WoW Forever client tables (DB2 exported
to CSV by wago.tools, product "wowf") and builds the addon's Lua data files.

Only facts from the client go into Enchants / Consumables / Buffs / Raids.
Recommendations (profiles) are hand-written in profiles.json and are checked
against those facts. IDs of different kinds are never mixed: itemID, spellID,
enchantID, encounterID and mapID each live in their own field.

Python 3.8+, standard library only.
"""
import csv
import json
import os
import re
import subprocess
import time
import urllib.error
import urllib.request

WAGO = "https://wago.tools"
UA = {"User-Agent": "GuildCrown-datagen/1.0"}
LOCALE = "ruRU"
LOCALE_EN = "enUS"
# Tables with names, downloaded in English too (to cache/<build>/enUS).
NAME_TABLES = ["SpellItemEnchantment", "SpellName", "ItemSparse", "Map", "DungeonEncounter", "TradeSkillCategory"]
TABLES = [
    "SpellItemEnchantment", "SpellEffect", "SpellEquippedItems", "SkillLineAbility", "SpellName",
    "ItemEffect", "ItemXItemEffect", "Item", "ItemSparse", "Map", "DungeonEncounter",
    "TradeSkillCategory",
]
SKILL_ENCHANTING = 333
CRAFT_SKILLS = [129, 164, 165, 171, 185, 186, 197, 202, 333]

# SpellEffect.Effect values used here.
EFFECT_ENCHANT_ITEM = 53
EFFECT_ENCHANT_ITEM_TEMPORARY = 54
EFFECT_APPLY_AURA = 6
EFFECT_TRIGGER_SPELL = 64
AURA_PERIODIC_TRIGGER = 23

# Item class 0 (consumable) sub-classes kept as raid consumables.
CONSUMABLE_KINDS = {1: "potion", 2: "elixir", 3: "flask", 4: "scroll", 5: "food"}

# InventoryType -> slot key.
INV_SLOT = {
    1: "head", 2: "neck", 3: "shoulder", 5: "chest", 6: "waist", 7: "legs", 8: "feet", 9: "wrist",
    10: "hands", 11: "finger", 12: "trinket", 13: "weapon", 14: "shield", 15: "ranged", 16: "back",
    17: "2h", 20: "chest", 21: "weapon", 22: "offhand", 23: "offhand", 25: "ranged", 26: "ranged",
}
SLOTS = sorted(set(INV_SLOT.values()))
WEAPON_2H_SUBCLASSES = {1, 5, 6, 8, 10}
WEAPON_RANGED_SUBCLASSES = {2, 3, 18}
ARMOR_SHIELD_SUBCLASS = 6
JUNK_RE = re.compile(r"\b(test|deprecated|unused|placeholder|qa|nyi|dnd|monster)\b|^\[|^zz|^Monster -",
                     re.I)


# ---------------------------------------------------------------------------
# Download
# ---------------------------------------------------------------------------

def _get(url):
    req = urllib.request.Request(url, headers=UA)
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            return r.read()
    except urllib.error.URLError as err:
        # python.org builds on macOS may lack root certificates; curl verifies with the system store.
        if "CERTIFICATE_VERIFY_FAILED" not in str(err):
            raise
        return subprocess.run(["curl", "-sfL", "-A", UA["User-Agent"], url], check=True,
                              stdout=subprocess.PIPE).stdout


def latest_build():
    html = _get(WAGO + "/builds").decode("utf-8", "replace").replace("&quot;", '"')
    m = re.search(r'"product":"wowf","version":"([\d.]+)"', html)
    if not m:
        raise SystemExit("No wowf build found on wago.tools/builds")
    return m.group(1)


def fetch(build, cache_dir, tables=TABLES, log=print, locale=LOCALE):
    """Downloads the tables of `build` into cache_dir/build (skips ones already there)."""
    folder = os.path.join(cache_dir, build)
    if locale != LOCALE:
        folder = os.path.join(folder, locale)
    os.makedirs(folder, exist_ok=True)
    for t in tables:
        path = os.path.join(folder, t + ".csv")
        if os.path.exists(path) and os.path.getsize(path) > 0:
            continue
        body = _get("%s/db2/%s/csv?build=%s&locale=%s" % (WAGO, t, build, locale))
        if not body.startswith(b"ID,") and b"\n" not in body[:2000]:
            raise SystemExit("Unexpected answer for %s" % t)
        with open(path, "wb") as f:
            f.write(body)
        log("  %s: %d bytes" % (t, len(body)))
        time.sleep(1)
    return folder


# ---------------------------------------------------------------------------
# Reading
# ---------------------------------------------------------------------------

def read(folder, table):
    with open(os.path.join(folder, table + ".csv"), encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def _int(v, default=0):
    try:
        return int(float(v))
    except (TypeError, ValueError):
        return default


class Tables:
    """The client tables, indexed the way the builders need them."""

    def __init__(self, folder):
        self.enchants = {_int(r["ID"]): r for r in read(folder, "SpellItemEnchantment")}
        self.spell_names = {_int(r["ID"]): r["Name_lang"] for r in read(folder, "SpellName")}
        self.effects = {}
        for r in read(folder, "SpellEffect"):
            self.effects.setdefault(_int(r["SpellID"]), []).append(r)
        self.equipped = {}
        for r in read(folder, "SpellEquippedItems"):
            self.equipped[_int(r["SpellID"])] = r
        self.skill_spells = {}
        for r in read(folder, "SkillLineAbility"):
            if _int(r["SkillLine"]) == SKILL_ENCHANTING:
                self.skill_spells[_int(r["Spell"])] = _int(r["MinSkillLineRank"])
        item_effect = {_int(r["ID"]): _int(r["SpellID"]) for r in read(folder, "ItemEffect")}
        self.item_spells = {}
        for r in read(folder, "ItemXItemEffect"):
            spell = item_effect.get(_int(r["ItemEffectID"]))
            if spell:
                self.item_spells.setdefault(_int(r["ItemID"]), []).append(spell)
        self.items = {_int(r["ID"]): r for r in read(folder, "Item")}
        # Blizzard ships ItemSparse rows only for items that exist in Forever.
        self.sparse = {_int(r["ID"]): r for r in read(folder, "ItemSparse")}
        self.maps = {_int(r["ID"]): r for r in read(folder, "Map")}
        self.encounters = read(folder, "DungeonEncounter")

    def visible_item(self, item_id):
        sp = self.sparse.get(item_id)
        return bool(sp) and bool(sp.get("Display_lang")) and not JUNK_RE.search(sp["Display_lang"])


# ---------------------------------------------------------------------------
# Builders
# ---------------------------------------------------------------------------

def spell_slots(t, spell_id):
    """Slot keys a spell may target, from SpellEquippedItems; [] if unknown."""
    r = t.equipped.get(spell_id)
    if not r:
        return []
    cls, inv, sub = _int(r["EquippedItemClass"]), _int(r["EquippedItemInvTypes"]), _int(r["EquippedItemSubclass"])
    slots = set()
    for inv_type, key in INV_SLOT.items():
        if inv & (1 << inv_type):
            slots.add(key)
    if not slots and cls == 2:
        bits = {i for i in range(32) if sub & (1 << i)}
        if not bits:
            slots.update(("weapon", "2h"))
        elif bits <= WEAPON_RANGED_SUBCLASSES:
            slots.add("ranged")
        elif bits <= WEAPON_2H_SUBCLASSES:
            slots.add("2h")
        else:
            slots.add("weapon")
            if bits & WEAPON_2H_SUBCLASSES:
                slots.add("2h")
    if not slots and cls == 4 and sub & (1 << ARMOR_SHIELD_SUBCLASS):
        slots.add("shield")
    return sorted(slots)


def enchant_name(t, enchant_id):
    return enchant_text(t.enchants[enchant_id])


def enchant_text(r):
    name = r.get("Name_lang") or ""
    for i in range(3):
        name = name.replace("$k%d" % (i + 1), str(_int(r.get("EffectPointsMin_%d" % i))))
    return name.strip()


def enchant_effects(r):
    out = []
    for i in range(3):
        kind = _int(r.get("Effect_%d" % i))
        if kind:
            out.append([kind, _int(r.get("EffectPointsMin_%d" % i)), _int(r.get("EffectArg_%d" % i))])
    return out


def enchant_spells(t):
    """spellID -> [(enchantID, temporary)] for every spell that puts an enchant on an item."""
    res = {}
    for spell, effects in t.effects.items():
        for e in effects:
            kind = _int(e["Effect"])
            if kind in (EFFECT_ENCHANT_ITEM, EFFECT_ENCHANT_ITEM_TEMPORARY):
                enchant = _int(e["EffectMiscValue_0"])
                if enchant:
                    res.setdefault(spell, []).append((enchant, kind == EFFECT_ENCHANT_ITEM_TEMPORARY))
    return res


def build_enchants(t):
    """enchantID -> {name, slots, effects, temp, spells, items, skill}. Only enchants a player
    can get in Forever: from the Enchanting profession or from a visible item."""
    by_spell = enchant_spells(t)
    out = {}

    def add(enchant, temp, spell, item=None):
        if enchant not in t.enchants:
            return
        e = out.get(enchant)
        if not e:
            r = t.enchants[enchant]
            e = out[enchant] = {"name": enchant_name(t, enchant), "slots": set(), "effects": enchant_effects(r),
                                "temp": temp, "spells": set(), "items": set(), "skill": None}
        e["slots"].update(spell_slots(t, spell))
        e["spells"].add(spell)
        if item:
            e["items"].add(item)
        rank = t.skill_spells.get(spell)
        if rank is not None and (e["skill"] is None or rank < e["skill"]):
            e["skill"] = rank

    for spell in t.skill_spells:
        for enchant, temp in by_spell.get(spell, []):
            add(enchant, temp, spell)
    for item, spells in t.item_spells.items():
        if not t.visible_item(item):
            continue
        for spell in spells:
            for enchant, temp in by_spell.get(spell, []):
                add(enchant, temp, spell, item)
    for e in out.values():
        e["slots"] = sorted(e["slots"])
        e["spells"] = sorted(e["spells"])
        e["items"] = sorted(e["items"])
    return out


def buff_spells(t, spell_id, depth=2):
    """The spell itself and the spells it triggers (food "Well Fed" and the like)."""
    found = [spell_id]
    if depth == 0:
        return found
    for e in t.effects.get(spell_id, []):
        trig = _int(e.get("EffectTriggerSpell"))
        kind, aura = _int(e["Effect"]), _int(e.get("EffectAura"))
        if trig and (kind == EFFECT_TRIGGER_SPELL or (kind == EFFECT_APPLY_AURA and aura == AURA_PERIODIC_TRIGGER)):
            for s in buff_spells(t, trig, depth - 1):
                if s not in found:
                    found.append(s)
    return found


def build_consumables(t):
    """itemID -> {name, kind, level, buffs}. Visible consumables of the raid kinds."""
    out = {}
    for item_id, it in t.items.items():
        if _int(it["ClassID"]) != 0:
            continue
        kind = CONSUMABLE_KINDS.get(_int(it["SubclassID"]))
        if not kind or not t.visible_item(item_id):
            continue
        buffs = []
        for spell in t.item_spells.get(item_id, []):
            for s in buff_spells(t, spell):
                if s not in buffs:
                    buffs.append(s)
        sp = t.sparse[item_id]
        out[item_id] = {"name": sp["Display_lang"], "kind": kind, "level": _int(sp.get("RequiredLevel")),
                        "buffs": buffs}
    return out


def build_buffs(t, consumables, extra_spells):
    """spellID -> name for every buff the addon may look for."""
    ids = set(extra_spells)
    for c in consumables.values():
        ids.update(c["buffs"])
    return {s: t.spell_names.get(s, "") for s in sorted(ids)}


def build_raids(t, live_raids):
    """mapID -> {name, size, live, bosses = [[encounterID, name]]} for raid maps with bosses.
    live_raids: [{"map": id, "also": [mapIDs whose bosses belong to this raid]}] from live.json."""
    bosses = {}
    for r in t.encounters:
        bosses.setdefault(_int(r["MapID"]), []).append((_int(r["OrderIndex"]), _int(r["ID"]), r["Name_lang"]))
    live = {m["map"]: m for m in live_raids}
    out = {}
    for map_id, m in t.maps.items():
        if _int(m.get("InstanceType")) != 2 or map_id not in bosses:
            continue
        found = sorted(bosses[map_id])
        for extra in live.get(map_id, {}).get("also", []):
            found += sorted(bosses.get(extra, []))
        out[map_id] = {"name": m["MapName_lang"], "size": _int(m.get("MaxPlayers")) or live.get(map_id, {}).get("size", 0),
                       "live": map_id in live, "bosses": [[eid, name] for _, eid, name in found]}
    return out


# ---------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------

def validate(t, data, live, profiles):
    """Returns (errors, warnings). Errors stop the build."""
    errors, warnings = [], []
    for eid, e in data["enchants"].items():
        if not e["name"]:
            errors.append("enchant %d: empty name" % eid)
        if not e["slots"]:
            warnings.append("enchant %d (%s): slot unknown" % (eid, e["name"]))
        for s in e["slots"]:
            if s not in SLOTS:
                errors.append("enchant %d: bad slot %s" % (eid, s))
    for iid, c in data["consumables"].items():
        if not c["name"]:
            errors.append("item %d: empty name" % iid)
        for s in c["buffs"]:
            if s not in t.spell_names:
                errors.append("item %d: buff spell %d missing" % (iid, s))
    for m in live.get("raids", []):
        for mid in [m["map"]] + m.get("also", []):
            if mid not in t.maps:
                errors.append("live raid map %d does not exist" % mid)
        if m["map"] not in data["raids"]:
            errors.append("live raid map %d is not a raid with bosses" % m["map"])
    for s in live.get("worldBuffs", []):
        if s["spell"] not in t.spell_names:
            errors.append("world buff spell %d does not exist" % s["spell"])
    for pkey, p in profiles.get("profiles", {}).items():
        for slot, rule in p.get("enchants", {}).items():
            if slot not in SLOTS:
                errors.append("profile %s: bad slot %s" % (pkey, slot))
            for level in ("best", "ok"):
                for eid in rule.get(level, []):
                    e = data["enchants"].get(eid)
                    if not e:
                        errors.append("profile %s/%s: enchant %d is not obtainable in this build" % (pkey, slot, eid))
                    elif e["slots"] and slot not in e["slots"]:
                        errors.append("profile %s/%s: enchant %d is for %s" % (pkey, slot, eid, ",".join(e["slots"])))
        for kind, ids in p.get("consumables", {}).items():
            for iid in ids:
                if iid not in data["consumables"]:
                    errors.append("profile %s/%s: item %d is not a known consumable" % (pkey, kind, iid))
    return errors, warnings


# ---------------------------------------------------------------------------
# Lua output
# ---------------------------------------------------------------------------

def lua_str(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def lua(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if v is None:
        return "nil"
    if isinstance(v, (int, float)):
        return str(v)
    if isinstance(v, str):
        return lua_str(v)
    if isinstance(v, (list, tuple)):
        return "{" + ",".join(lua(x) for x in v) + "}"
    if isinstance(v, dict):
        parts = []
        for k, x in v.items():
            key = ("[%d]" % k) if isinstance(k, int) else (k if re.match(r"^[A-Za-z_]\w*$", k) else "[%s]" % lua_str(k))
            parts.append("%s=%s" % (key, lua(x)))
        return "{" + ",".join(parts) + "}"
    raise TypeError(type(v))


def emit(path, name, meta, rows, comment, locale=None):
    """Writes data/<name>.lua: ns.Data.<name> = { [id] = {...}, ... } and its meta."""
    lines = [
        "-- GuildCrown data: %s. GENERATED by dev/datagen/build.py, do not edit by hand." % comment,
        "-- Client build %s, generated %s, source: %s." % (meta["build"], meta["date"], meta["source"]),
        "local _, ns = ...",
    ] + (["if ns.LOCALE ~= %s then return end" % lua_str(locale)] if locale else []) + [
        "ns.Data = ns.Data or {}",
        "ns.Data.META = %s" % lua(meta),
        "ns.Data.%s = {" % name,
    ]
    for k in sorted(rows):
        lines.append("[%s]=%s," % (k if isinstance(k, int) else lua_str(k), lua(rows[k])))
    lines.append("}")
    text = "\n".join(lines) + "\n"
    # Keep the old file (and its date) when only the date would change, so a scheduled
    # rebuild with the same data changes nothing.
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            old = f.read()
        if old.replace(_date_of(old), meta["date"]) == text:
            return len(old.encode("utf-8"))
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    return len(text.encode("utf-8"))


def _date_of(text):
    m = re.search(r"generated (\d{4}-\d{2}-\d{2})", text)
    return m.group(1) if m else "\0"


def _ids(v):
    return ",".join(str(x) for x in v)


def _clean(name):
    return str(name).replace("|", "/").replace("\n", " ")


def compact(data):
    """Rows stored in Lua as packed strings ("a|b|c"): far less memory than a table per row.
    core/Data.lua unpacks a row on first use. Field order is documented in FILES (build.py)."""
    enchants = {}
    for eid, e in data["enchants"].items():
        effects = ";".join("%d:%d:%d" % tuple(x) for x in e["effects"])
        enchants[eid] = "|".join([_clean(e["name"]), " ".join(e["slots"]), "1" if e["temp"] else "",
                                  str(e["skill"]) if e["skill"] is not None else "", _ids(e["spells"]),
                                  _ids(e["items"]), effects])
    consumables = {iid: "|".join([_clean(c["name"]), c["kind"], str(c["level"]), _ids(c["buffs"])])
                   for iid, c in data["consumables"].items()}
    buffs = {sid: _clean(name) for sid, name in data["buffs"].items()}
    raids = {mid: [r["name"], r["size"], r["live"], r["bosses"]] for mid, r in data["raids"].items()}
    return {"Enchants": enchants, "Consumables": consumables, "Buffs": buffs, "Raids": raids}


def build_all(folder, live, profiles):
    t = Tables(folder)
    data = {}
    data["enchants"] = build_enchants(t)
    data["consumables"] = build_consumables(t)
    data["buffs"] = build_buffs(t, data["consumables"], [w["spell"] for w in live.get("worldBuffs", [])])
    data["raids"] = build_raids(t, live.get("raids", []))
    errors, warnings = validate(t, data, live, profiles)
    return data, errors, warnings


def in_english(data, folder_en):
    """The same rows with names from the English tables. Which rows exist is decided by
    build_all alone, so both languages always have the same IDs. No English name: keep the old one."""
    enchants = {_int(r["ID"]): r for r in read(folder_en, "SpellItemEnchantment")}
    spells = {_int(r["ID"]): r["Name_lang"] for r in read(folder_en, "SpellName")}
    items = {_int(r["ID"]): r["Display_lang"] for r in read(folder_en, "ItemSparse")}
    maps = {_int(r["ID"]): r["MapName_lang"] for r in read(folder_en, "Map")}
    bosses = {_int(r["ID"]): r["Name_lang"] for r in read(folder_en, "DungeonEncounter")}
    return {
        "enchants": {i: dict(e, name=(enchant_text(enchants[i]) if i in enchants else "") or e["name"])
                     for i, e in data["enchants"].items()},
        "consumables": {i: dict(c, name=items.get(i) or c["name"]) for i, c in data["consumables"].items()},
        "buffs": {i: spells.get(i) or name for i, name in data["buffs"].items()},
        "raids": {i: dict(r, name=maps.get(i) or r["name"], bosses=[[b, bosses.get(b) or n] for b, n in r["bosses"]])
                  for i, r in data["raids"].items()},
    }


def build_places(folder, folder_en):
    """mapID -> "Russian|English" for dungeons, raids and battlegrounds."""
    en = {_int(r["ID"]): r["MapName_lang"] for r in read(folder_en, "Map")}
    out = {}
    for r in read(folder, "Map"):
        name, map_id = r["MapName_lang"], _int(r["ID"])
        if _int(r.get("InstanceType")) in (1, 2, 3) and name and en.get(map_id) and "<" not in name:
            out[map_id] = _clean(name) + "|" + _clean(en[map_id])
    return out


def build_recipes(folder):
    """skill line -> its recipe spell ids as core/Professions.lua packs them: sorted, each as
    the difference from the one before in base 36. A recipe has a category in the profession window."""
    found = {s: set() for s in CRAFT_SKILLS}
    for r in read(folder, "SkillLineAbility"):
        skill = _int(r["SkillLine"])
        if skill in found and _int(r.get("TradeSkillCategoryID")):
            found[skill].add(_int(r["Spell"]))
    return {skill: _pack(ids) for skill, ids in found.items()}


SEASON = "SEASON OF DISCOVERY"


def build_recipe_groups(folder, folder_en):
    """category of the profession window -> "order|Russian|English|recipes" (packed as in build_recipes).
    The season's category mixes everything: its enchants go to the group of their slot, that is
    of the other enchants for the same kind of item."""
    ru = {_int(r["ID"]): r for r in read(folder, "TradeSkillCategory")}
    en = {_int(r["ID"]): r["Name_lang"] for r in read(folder_en, "TradeSkillCategory")}
    enchants = {_int(r["SpellID"]) for r in read(folder, "SpellEffect") if _int(r["Effect"]) == EFFECT_ENCHANT_ITEM}
    wears = {_int(r["SpellID"]): (r["EquippedItemClass"], r["EquippedItemInvTypes"], r["EquippedItemSubclass"])
             for r in read(folder, "SpellEquippedItems")}
    where, slots = {}, {}
    for r in read(folder, "SkillLineAbility"):
        cat, spell = _int(r.get("TradeSkillCategoryID")), _int(r["Spell"])
        if _int(r["SkillLine"]) not in CRAFT_SKILLS or cat not in ru:
            continue
        where[spell] = cat
        if spell in enchants and spell in wears and en.get(cat) != SEASON:
            count = slots.setdefault(wears[spell], {})
            count[cat] = count.get(cat, 0) + 1
    groups = {}
    for spell, cat in where.items():
        if en.get(cat) == SEASON and spell in enchants and wears.get(spell) in slots:
            count = slots[wears[spell]]
            cat = max(sorted(count), key=count.get)
        groups.setdefault(cat, set()).add(spell)
    return {cat: "|".join([str(_int(ru[cat]["OrderIndex"])), _clean(ru[cat]["Name_lang"]),
                           _clean(en.get(cat) or ru[cat]["Name_lang"]), _pack(ids)])
            for cat, ids in groups.items()}


def _pack(ids):
    last, parts = 0, []
    for i in sorted(ids):
        parts.append(_base36(i - last))
        last = i
    return " ".join(parts)


def _base36(n):
    s = ""
    while True:
        n, d = divmod(n, 36)
        s = "0123456789abcdefghijklmnopqrstuvwxyz"[d] + s
        if not n:
            return s


def load_json(path, default):
    if not os.path.exists(path):
        return default
    with open(path, encoding="utf-8") as f:
        return json.load(f)
