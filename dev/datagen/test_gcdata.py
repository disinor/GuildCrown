"""Tests for gcdata on a tiny hand-made set of client tables. Run: python3 dev/datagen/test_gcdata.py"""
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gcdata  # noqa: E402

TABLES = {
    "SpellItemEnchantment": [
        "ID,Name_lang,EffectPointsMin_0,EffectPointsMin_1,EffectPointsMin_2,Effect_0,Effect_1,Effect_2,EffectArg_0,EffectArg_1,EffectArg_2",
        "100,Сила +$k1,7,0,0,5,0,0,4,0,0",          # from Enchanting
        "200,Масло,0,0,0,1,0,0,0,0,0",              # from a visible item (temporary)
        "300,Скрытая,0,0,0,1,0,0,0,0,0",            # only from a hidden item
        "400,Никак,0,0,0,1,0,0,0,0,0",              # nobody can get it
    ],
    "SpellEffect": [
        "ID,SpellID,Effect,EffectAura,EffectMiscValue_0,EffectTriggerSpell",
        "1,1000,53,0,100,0",
        "2,2000,54,0,200,0",
        "3,3000,53,0,300,0",
        "4,5000,6,23,0,5001",                       # food: periodic trigger -> Well Fed
        "5,5001,6,29,0,0",
    ],
    "SpellEquippedItems": [
        "ID,SpellID,EquippedItemClass,EquippedItemInvTypes,EquippedItemSubclass",
        "1,1000,4,%d,0" % (1 << 9 | 1 << 2),         # wrist + neck
        "2,2000,2,0,0",                             # any weapon
        "3,3000,2,0,%d" % (1 << 2 | 1 << 3),         # bow + gun -> ranged
    ],
    "SkillLineAbility": ["ID,SkillLine,Spell,MinSkillLineRank", "1,333,1000,150", "2,164,9999,1"],
    "SpellName": ["ID,Name_lang", "1000,Чары", "2000,Масло", "3000,Скрытое", "5000,Пища", "5001,Сытость",
                  "22888,Клич"],
    "ItemEffect": ["ID,SpellID", "10,2000", "11,3000", "12,5000"],
    "ItemXItemEffect": ["ID,ItemEffectID,ItemID", "1,10,7000", "2,11,7001", "3,12,8000"],
    "Item": ["ID,ClassID,SubclassID", "7000,0,8", "7001,0,8", "8000,0,5", "8001,0,1"],
    "ItemSparse": ["ID,Display_lang,RequiredLevel", "7000,Масло маны,45", "8000,Суп,40", "8001,Test Potion,1"],
    "Map": ["ID,MapName_lang,InstanceType,MaxPlayers", "10,Рейд,2,0", "11,Финал,1,0", "12,Подземелье,1,5"],
    "DungeonEncounter": ["Name_lang,ID,MapID,OrderIndex", "Второй,501,10,1000", "Первый,500,10,0",
                         "Последний,502,11,0", "Босс,503,12,0"],
}


def make_folder():
    d = tempfile.mkdtemp()
    for name, lines in TABLES.items():
        with open(os.path.join(d, name + ".csv"), "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
    return d


class GeneratorTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.folder = make_folder()
        cls.live = {"raids": [{"map": 10, "also": [11], "size": 20}], "worldBuffs": [{"spell": 22888}]}
        cls.data, cls.errors, cls.warnings = gcdata.build_all(cls.folder, cls.live, {})

    def test_enchants_only_obtainable(self):
        e = self.data["enchants"]
        self.assertEqual(sorted(e), [100, 200])          # 300: hidden item, 400: no source
        self.assertEqual(e[100]["name"], "Сила +7")
        self.assertEqual(e[100]["slots"], ["neck", "wrist"])
        self.assertEqual(e[100]["skill"], 150)
        self.assertEqual(e[100]["effects"], [[5, 7, 4]])
        self.assertTrue(e[200]["temp"])
        self.assertEqual(e[200]["items"], [7000])
        self.assertEqual(e[200]["slots"], ["2h", "weapon"])

    def test_slots(self):
        t = gcdata.Tables(self.folder)
        self.assertEqual(gcdata.spell_slots(t, 3000), ["ranged"])
        self.assertEqual(gcdata.spell_slots(t, 4242), [])

    def test_consumables_and_buffs(self):
        c = self.data["consumables"]
        self.assertEqual(sorted(c), [8000])               # 8001 is junk ("Test"), 7000 not a raid kind
        self.assertEqual(c[8000]["kind"], "food")
        self.assertEqual(c[8000]["buffs"], [5000, 5001])
        self.assertEqual(self.data["buffs"][5001], "Сытость")
        self.assertIn(22888, self.data["buffs"])

    def test_raids(self):
        r = self.data["raids"]
        self.assertEqual(list(r), [10])                   # map 12 is not a raid
        self.assertTrue(r[10]["live"])
        self.assertEqual(r[10]["size"], 20)
        self.assertEqual([b[0] for b in r[10]["bosses"]], [500, 501, 502])

    def test_recipes(self):
        d = tempfile.mkdtemp()
        with open(os.path.join(d, "SkillLineAbility.csv"), "w", encoding="utf-8") as f:
            f.write("ID,SkillLine,Spell,TradeSkillCategoryID\n1,171,2330,5\n2,171,2259,0\n3,171,2329,5\n4,6,116,5\n")
        r = gcdata.build_recipes(d)
        self.assertEqual(r[171], "1sp 1")                 # 2259 is the profession itself
        self.assertNotIn(6, r)

    def test_recipe_groups(self):
        d, en = tempfile.mkdtemp(), tempfile.mkdtemp()
        files = {
            (d, "SkillLineAbility"): "ID,SkillLine,Spell,TradeSkillCategoryID\n1,333,100,5\n2,333,101,9\n3,333,102,9\n4,6,1,5",
            (d, "SpellEffect"): "ID,SpellID,Effect\n1,100,53\n2,101,53\n3,102,24",
            (d, "SpellEquippedItems"): "ID,SpellID,EquippedItemClass,EquippedItemInvTypes,EquippedItemSubclass\n1,100,4,512,0\n2,101,4,512,0",
            (d, "TradeSkillCategory"): "ID,Name_lang,OrderIndex\n5,Наручи,70\n9,Сезон,9999",
            (en, "TradeSkillCategory"): "ID,Name_lang,OrderIndex\n5,Bracers,70\n9,SEASON OF DISCOVERY,9999"}
        for (folder, name), text in files.items():
            with open(os.path.join(folder, name + ".csv"), "w", encoding="utf-8") as f:
                f.write(text + "\n")
        # The season's bracer enchant is with the bracers, its other recipe stays.
        self.assertEqual(gcdata.build_recipe_groups(d, en),
                         {5: "70|Наручи|Bracers|2s 1", 9: "9999|Сезон|SEASON OF DISCOVERY|2u"})

    def test_no_errors(self):
        self.assertEqual(self.errors, [])

    def test_validation(self):
        t = gcdata.Tables(self.folder)
        profiles = {"profiles": {"warrior_tank": {
            "enchants": {"wrist": {"best": [100], "ok": [400]}, "head": {"best": [100]}, "nose": {"best": []}},
            "consumables": {"flask": [8000, 9999]}}}}
        live = {"raids": [{"map": 12}, {"map": 77}], "worldBuffs": [{"spell": 1}]}
        errors, _ = gcdata.validate(t, self.data, live, profiles)
        text = "\n".join(errors)
        self.assertIn("enchant 400 is not obtainable", text)
        self.assertIn("warrior_tank/head: enchant 100 is for neck,wrist", text)
        self.assertIn("bad slot nose", text)
        self.assertIn("item 9999 is not a known consumable", text)
        self.assertIn("live raid map 77 does not exist", text)
        self.assertIn("live raid map 12 is not a raid with bosses", text)
        self.assertIn("world buff spell 1 does not exist", text)
        self.assertNotIn("8000", text)

    def test_lua_output(self):
        self.assertEqual(gcdata.lua({"a": [1, "x\"y"], 5: True}), '{a={1,"x\\"y"},[5]=true}')
        path = os.path.join(tempfile.mkdtemp(), "E.lua")
        meta = {"build": "1.0", "date": "2026-12-21", "source": "test"}
        gcdata.emit(path, "Enchants", meta, gcdata.compact(self.data)["Enchants"], "test")
        with open(path, encoding="utf-8") as f:
            text = f.read()
        self.assertIn('ns.Data.Enchants = {', text)
        self.assertIn('[100]="Сила +7|neck wrist||150|1000||5:7:4",', text)
        # Same data a day later: the file is left alone.
        gcdata.emit(path, "Enchants", dict(meta, date="2026-12-22"), gcdata.compact(self.data)["Enchants"], "test")
        with open(path, encoding="utf-8") as f:
            self.assertEqual(f.read(), text)
        # Changed data: rewritten with the new date.
        rows = dict(gcdata.compact(self.data)["Enchants"])
        rows[999] = "x|head|||||"
        gcdata.emit(path, "Enchants", dict(meta, date="2026-12-23"), rows, "test")
        with open(path, encoding="utf-8") as f:
            self.assertIn("2026-12-23", f.read())


if __name__ == "__main__":
    unittest.main()
