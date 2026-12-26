import json
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import build_recipes  # noqa: E402

ROWS_HTML = r'''
<html><body>
<script>self.__next_f.push([1,"77:[\"$\",\"$L78\",null,{\"profession\":{\"slug\":\"blacksmithing\",\"name\":\"Blacksmithing\"},\"rows\":[{\"spell\":6517,\"id\":5540,\"count\":1,\"learn\":85,\"reagents\":[{\"id\":2841,\"count\":6},{\"id\":3466,\"count\":1},{\"id\":5498,\"count\":2},{\"id\":3478,\"count\":2}]}],\"build\":\"1.60.1.71619\"}]"])</script>
</body></html>
'''

ENCHANT_HTML = r'''
<html><body>
<ul>
<li id="r-20744"><a href="/item/20744/minor-wizard-oil"><span>Minor Wizard Oil</span></a></li>
</ul>
<script>self.__next_f.push([1,"{\"recipes\":{\"7421\":{\"name\":\"Runed Copper Rod\",\"makes\":{\"id\":6218,\"count\":1},\"reagents\":[{\"id\":6217,\"count\":1},{\"id\":247786,\"count\":1}]}},\"build\":\"1.60.1.71619\"}"])</script>
</body></html>
'''

ITEM_HTML = r'''
<html><body>
<h2>How to make it</h2>
<div class="it-craft"><h3>Enchanting</h3>
<p class="it-craft-label">Reagents</p>
<div class="it-craft-mats">
<a href="/item/10940/strange-dust" class="it-craft-slot"><span class="it-craft-icon"><b>2</b></span><span>Strange Dust</span></a>
<a href="/item/3371/empty-vial" class="it-craft-slot"><span class="it-craft-icon"><b>1</b></span><span>Empty Vial</span></a>
</div>
<p class="it-craft-label">Recipe</p>
</div>
</body></html>
'''


def rows_html(rows):
    payload = json.dumps({"rows": rows, "build": "1.60.1.71619"}, separators=(",", ":"))
    return '<html><body><script>self.__next_f.push([1,%s])</script></body></html>' % json.dumps(payload)


def enchant_html(recipes):
    payload = json.dumps({"recipes": recipes, "build": "1.60.1.71619"}, separators=(",", ":"))
    return '<html><body><script>self.__next_f.push([1,%s])</script></body></html>' % json.dumps(payload)


def item_html(source=None, craft_src="Learned from the trainer"):
    payload = json.dumps({"source": source, "build": "1.60.1.71619"}, separators=(",", ":"))
    html = '<html><body><h3>Enchanting</h3><div class="it-craft"><p class="it-craft-label">Reagents</p>'
    html += '<div class="it-craft-mats">'
    html += '<a href="/item/10940/strange-dust" class="it-craft-slot"><b>2</b></a>'
    html += '</div><p class="it-craft-label">Recipe</p><p class="it-craft-src">%s</p></div>' % craft_src
    html += '<script>self.__next_f.push([1,%s])</script></body></html>' % json.dumps(payload)
    return html


class SourceEncodingTests(unittest.TestCase):
    def test_trainer_and_unknown_sources(self):
        self.assertEqual(build_recipes.encode_source("trainer"), "t")
        self.assertEqual(build_recipes.encode_source(None), "t")
        self.assertEqual(build_recipes.encode_source(None, "Trainer"), "t")
        self.assertEqual(build_recipes.encode_source(None, "Recipe: Acquisition source not recorded"), "?")
        self.assertEqual(build_recipes.encode_source(None, "Not from a trainer: a quest or a teacher"), "?")
        self.assertEqual(build_recipes.encode_source("vendor"), "?")
        self.assertEqual(build_recipes.encode_source({"vendors": [], "q": 1}), "?")
        self.assertEqual(build_recipes.encode_source({"trainers": 12}), "t12")

    def test_vendors_keep_faction_side_limited_and_price(self):
        src = {
            "vendors": [
                {"npc": "Xandar Goodbeard", "zone": "Loch Modan", "side": "a", "limited": True, "price": 100},
                {"npc": "Hagrus", "zone": "Orgrimmar", "side": "h", "limited": True, "price": 100},
                {"npc": "Ranik", "zone": "The Barrens", "side": "", "limited": True, "price": 100},
                {"npc": "Defias Profiteer", "zone": "Westfall", "side": "b", "price": 250},
            ],
            "skill": 60,
        }
        u = build_recipes.encode_source(src)
        self.assertEqual(u, "v4:a|Xandar Goodbeard|Loch Modan|L|100;h|Hagrus|Orgrimmar|L|100;"
                            "|Ranik|The Barrens|L|100;b|Defias Profiteer|Westfall||250")

    def test_vendor_caps_keep_both_factions(self):
        vendors = ([{"npc": "A%d" % i, "zone": "Stormwind", "side": "a"} for i in range(6)]
                   + [{"npc": "H%d" % i, "zone": "Orgrimmar", "side": "h"} for i in range(6)]
                   + [{"npc": "N%d" % i, "zone": "Silithus", "side": ""} for i in range(4)])
        u = build_recipes.encode_source({"vendors": vendors})
        self.assertTrue(u.startswith("v16:"))
        entries = u.split(":", 1)[1].split(";")
        self.assertEqual(len(entries), build_recipes.MAX_VENDORS)
        self.assertGreaterEqual(sum(1 for e in entries if e.startswith("a|")), 3)
        self.assertGreaterEqual(sum(1 for e in entries if e.startswith("h|")), 3)

    def test_drops_quests_cost_objects_places_world(self):
        drops = [
            {"npc": "Low", "zone": "Westfall", "chance": 0.1},
            {"npc": "Top", "zone": "Silverpine Forest", "chance": 4.76},
            {"npc": "Mid", "zone": "", "chance": 1.18},
            {"npc": "Fourth", "zone": "Durotar", "chance": 0.5},
        ]
        self.assertEqual(build_recipes.encode_source({"drops": drops}),
                         "d4:Top|Silverpine Forest|4.76;Mid||1.18;Fourth|Durotar|0.5")
        self.assertEqual(
            build_recipes.encode_source({"quests": [{"name": "Wild Hearts", "level": 11, "side": "h"}]}),
            "q1:Wild Hearts|h||11")
        self.assertEqual(build_recipes.encode_source({"objects": [{"name": "Small Package", "item": 15699}]}),
                         "o1:Small Package|15699")
        self.assertEqual(build_recipes.encode_source({"places": [{"zone": "Molten Core", "n": 7}]}),
                         "p1:Molten Core|7")
        self.assertEqual(build_recipes.encode_source({"world": [5, 25], "drops": drops}),
                         "d4:Top|Silverpine Forest|4.76;Mid||1.18;Fourth|Durotar|0.5~w:5|25")
        self.assertEqual(
            build_recipes.encode_source({"cost": {"currency": "Merchant's Favor", "amount": 45},
                                         "vendors": [{"npc": "Nina Surefire", "zone": "Redridge Mountains", "side": "a"}]}),
            "v1:a|Nina Surefire|Redridge Mountains~c:45|Merchant's Favor")
        self.assertEqual(build_recipes.encode_source({"capitals": True, "cost": {"copper": 500}}),
                         "v1:|Capital cities|||500")

    def test_delimiters_are_sanitized(self):
        u = build_recipes.encode_source({"quests": [{"name": 'A|b;c~d "q"\\x', "side": "a"}]})
        self.assertEqual(u, "q1:A/b,c-d 'q'x|a")
        self.assertNotIn('"', u)
        self.assertNotIn("\\", u)

    def test_row_and_item_page_sources(self):
        row = rows_html([{
            "spell": 6517, "id": 5540, "count": 1, "learn": 85,
            "reagents": [{"id": 2841, "count": 6}, {"id": 5498, "count": 2}],
            "source": {"vendors": [{"npc": "Hagrus", "zone": "Orgrimmar", "side": "h", "limited": True, "price": 100}]},
        }])
        recs, _ = build_recipes.parse_profession_html(row, "blacksmithing", "Blacksmithing")
        self.assertEqual(recs[0]["u"], "v1:h|Hagrus|Orgrimmar|L|100")

        html = '<html><body><li id="r-5540"><span class="cr-src"><span class="en3-src">Trainer</span></span></li>'
        html += rows_html([{
            "spell": 6517, "id": 5540, "count": 1, "learn": 85,
            "reagents": [{"id": 2841, "count": 6}], "source": None,
        }])
        html = html.replace("</body>", "") + "</body></html>"
        recs, _ = build_recipes.parse_profession_html(html, "blacksmithing", "Blacksmithing")
        self.assertEqual(recs[0]["u"], "t")

        oil = build_recipes.parse_item_craft_html(
            item_html({"skill": 5, "vendors": [{"npc": "Vaean", "zone": "Darnassus", "side": "a", "price": 500}]}),
            20744, "Enchanting")
        self.assertEqual(oil["u"], "v1:a|Vaean|Darnassus||500")
        self.assertEqual(build_recipes.parse_item_craft_html(item_html(None, "Learned from the trainer"), 11287, "Enchanting")["u"], "t")
        self.assertEqual(build_recipes.parse_item_craft_html(item_html(None, "Formula: Acquisition source not recorded"), 20745, "Enchanting")["u"], "?")

        recs, _ = build_recipes.parse_profession_html(
            enchant_html({"7421": {"name": "Runed Copper Rod", "learn": 1, "source": "trainer",
                                   "makes": {"id": 6218, "count": 1}, "reagents": [{"id": 6217, "count": 1}]}}),
            "enchanting", "Enchanting")
        self.assertEqual(recs[0]["u"], "t")

    def test_lua_recipe_escapes_source(self):
        line = build_recipes.lua_recipe({"p": "Alchemy", "o": 1, "n": 1, "r": [2, 1],
                                         "u": "q1:a|b", "s": 10, "k": 5})
        self.assertIn(', u = "q1:a|b", s = 10, k = 5 },', line)


class RecipeParserTests(unittest.TestCase):
    def test_blacksmithing_rows_include_small_lustrous_pearl(self):
        recs, build = build_recipes.parse_profession_html(ROWS_HTML, "blacksmithing", "Blacksmithing")
        self.assertEqual(build, "1.60.1.71619")
        self.assertEqual(len(recs), 1)
        rec = recs[0]
        self.assertEqual(rec["o"], 5540)
        self.assertEqual(rec["r"], [2841, 6, 3466, 1, 5498, 2, 3478, 2])
        self.assertIn(5498, rec["r"])
        self.assertEqual(rec["s"], 6517)
        self.assertEqual(rec["k"], 85)

    def test_enchanting_keeps_item_making_formulas(self):
        recs, _ = build_recipes.parse_profession_html(ENCHANT_HTML, "enchanting", "Enchanting")
        self.assertEqual(len(recs), 1)
        self.assertEqual(recs[0]["o"], 6218)
        ids = build_recipes.enchanting_item_ids(ENCHANT_HTML)
        self.assertEqual(ids, [20744])
        oil = build_recipes.parse_item_craft_html(ITEM_HTML, 20744, "Enchanting")
        self.assertEqual(oil["r"], [10940, 2, 3371, 1])

    def test_shipped_catalog_lists_pearl_handled_dagger(self):
        path = os.path.join(HERE, "..", "..", "Crafting", "Catalog.lua")
        with open(path, encoding="utf-8") as f:
            text = f.read()
        with open(os.path.join(HERE, "test_craft_materials.lua"), encoding="utf-8") as f:
            self.assertIn("Small Lustrous Pearl", f.read())
        self.assertIn('{ p = "Blacksmithing", o = 5540, n = 1, r = { 2841, 6, 3466, 1, 5498, 2, 3478, 2 }', text)
        self.assertIn('{ p = "Enchanting", o = 16207, n = 1, r = { 16206, 1, 13926, 1, 16204, 10, 16203, 4, 14343, 4, 14344, 2 }', text)
        self.assertEqual(text.count('{ p = "'), 2018)
        self.assertEqual(text.count(', u = "'), 2018)
        self.assertEqual(text.count(', k = '), 2018)
        self.assertIn(', s = 6517, k = 85 }', text)
        # Enchanting wands learned at ranks
        for item_id, rank in ((11287, 10), (11288, 70), (11289, 155), (217287, 175)):
            self.assertIn('{ p = "Enchanting", o = %d, ' % item_id + 'n = 1, r = { ', text)
            self.assertRegex(text, r'\{ p = "Enchanting", o = %d, [^\n]*u = "t", k = %d \},' % (item_id, rank))
        # Every entry keeps p, o, n, r, u
        for line in text.splitlines():
            if line.startswith('    { p = "'):
                self.assertRegex(line, r'n = \d+(\.\d)?, r = \{ [\d, ]+ \}, u = "[^"]*"')

    def test_shipped_catalog_sources_are_compact_and_faction_aware(self):
        path = os.path.join(HERE, "..", "..", "Crafting", "Catalog.lua")
        with open(path, encoding="utf-8") as f:
            text = f.read()
        self.assertIn('u = "v4:a|Xandar Goodbeard|Loch Modan|L|100;h|Hagrus|Orgrimmar|L|100;'
                      '|Ranik|The Barrens|L|100;|Defias Profiteer|Westfall||100", s = 6617', text)
        self.assertIn('u = "q1:Wild Hearts|h||11"', text)
        self.assertIn('u = "t"', text)
        self.assertIn('u = "?"', text)


if __name__ == "__main__":
    unittest.main()
