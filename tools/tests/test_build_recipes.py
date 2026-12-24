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
        self.assertGreater(text.count('{ p = "'), 1000)
        self.assertIn(', s = 6517, k = 85 }', text)
        self.assertGreater(text.count(', k = '), 1000)


if __name__ == "__main__":
    unittest.main()
