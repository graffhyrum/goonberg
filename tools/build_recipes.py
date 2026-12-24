#!/usr/bin/env python3
"""Builds Crafting/Catalog.lua: Classic/Forever recipes that make an item.

Source: ForeverChanges profession pages (https://foreverchanges.pro/professions),
which read the WoW Forever client. Each crafting trade's Next.js payload lists
recipes with output item, output count and reagents. Enchanting uses a different
shape (formula spells); only formulas that make an item (rods, wands, oils) are
kept, because an enchant itself cannot be sold on the Auction House.

The addon uses this catalog for untrained recipes on the Crafting Materials
subtab. Known recipes still come from the profession window.

usage:
  python3 tools/build_recipes.py                  # fetch live pages
  python3 tools/build_recipes.py path/to/html-dir # pages saved as <slug>.html
"""
from __future__ import annotations

import json
import os
import re
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Crafting", "Catalog.lua")
BASE = "https://foreverchanges.pro/professions/"
UA = "GoonbergTerminal-recipe-catalog/1.0 (build_recipes.py)"

# slug -> profession name as the game (and Crafting.lua) uses it
PROFESSIONS = [
    ("alchemy", "Alchemy"),
    ("blacksmithing", "Blacksmithing"),
    ("enchanting", "Enchanting"),
    ("engineering", "Engineering"),
    ("leatherworking", "Leatherworking"),
    ("tailoring", "Tailoring"),
    ("mining", "Mining"),
    ("cooking", "Cooking"),
    ("first-aid", "First Aid"),
]


def next_payloads(html):
    out = []
    for raw in re.findall(r"self\.__next_f\.push\((\[.*?\])\)\s*</script>", html, re.S):
        try:
            arr = json.loads(raw)
        except json.JSONDecodeError:
            continue
        if len(arr) > 1 and isinstance(arr[1], str):
            out.append(arr[1])
    return out


def extract_json_value(s, key):
    """Return the JSON value that follows "key": in s, or None."""
    needle = '"%s":' % key
    i = s.find(needle)
    if i < 0:
        return None
    j = i + len(needle)
    while j < len(s) and s[j] in " \t\n":
        j += 1
    if j >= len(s) or s[j] not in "{[":
        return None
    opener, closer = s[j], "}" if s[j] == "{" else "]"
    depth, in_str, esc = 0, False, False
    for k in range(j, len(s)):
        ch = s[k]
        if in_str:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
            continue
        if ch == '"':
            in_str = True
        elif ch == opener:
            depth += 1
        elif ch == closer:
            depth -= 1
            if depth == 0:
                return json.loads(s[j : k + 1])
    return None


def flatten_reagents(reagents):
    flat = []
    if not reagents:
        return flat
    for g in reagents:
        if not isinstance(g, dict):
            continue
        item_id, count = g.get("id"), g.get("count") or 1
        if isinstance(item_id, int) and item_id > 0 and isinstance(count, (int, float)) and count > 0:
            flat.extend((int(item_id), int(count)))
    return flat


def recipes_from_rows(rows, prof):
    out = []
    for row in rows or []:
        item_id = row.get("id")
        reagents = flatten_reagents(row.get("reagents"))
        if not isinstance(item_id, int) or item_id <= 0 or not reagents:
            continue
        made = row.get("count") or 1
        if not isinstance(made, (int, float)) or made <= 0:
            made = 1
        learn = row.get("learn")
        out.append({
            "p": prof,
            "o": int(item_id),
            "n": int(made) if float(made) == int(made) else float(made),
            "r": reagents,
            "s": row.get("spell"),
            "k": int(learn) if isinstance(learn, int) and learn > 0 else None,
        })
    return out


def recipes_from_enchanting(recipes, prof):
    out = []
    if not isinstance(recipes, dict):
        return out
    for spell, row in recipes.items():
        if not isinstance(row, dict):
            continue
        makes = row.get("makes") or {}
        item_id = makes.get("id") if isinstance(makes, dict) else None
        reagents = flatten_reagents(row.get("reagents"))
        if not isinstance(item_id, int) or item_id <= 0 or not reagents:
            continue
        made = makes.get("count") or 1
        try:
            spell_id = int(spell)
        except (TypeError, ValueError):
            spell_id = None
        learn = row.get("learn")
        out.append({
            "p": prof,
            "o": int(item_id),
            "n": int(made) if float(made) == int(made) else float(made),
            "r": reagents,
            "s": spell_id,
            "k": int(learn) if isinstance(learn, int) and learn > 0 else None,
        })
    return out


def enchanting_item_ids(html):
    """Crafted-item IDs listed on the Enchanting profession page."""
    ids = []
    seen = set()
    for item_id in re.findall(r'<li id="r-(\d+)"><a href="/item/\1/', html):
        n = int(item_id)
        if n not in seen:
            seen.add(n)
            ids.append(n)
    return ids


def parse_item_craft_html(html, item_id, prof):
    """Read reagents from an item page's 'How to make it' block for this profession."""
    # Only the first craft block for this trade; skip pages that aren't made by it.
    if prof not in html:
        return None
    block = re.search(r'<div class="it-craft">(.*?)</div>\s*<p class="it-craft-was"|'
                      r'<div class="it-craft">(.*?)<p class="it-craft-label">Recipe',
                      html, re.S)
    chunk = None
    if block:
        chunk = block.group(1) or block.group(2)
    if not chunk:
        m = re.search(r'<p class="it-craft-label">Reagents</p>\s*<div class="it-craft-mats">(.*?)</div>', html, re.S)
        chunk = m.group(1) if m else None
    if not chunk:
        return None
    mats = re.search(r'<div class="it-craft-mats">(.*?)</div>', chunk, re.S)
    mats_html = mats.group(1) if mats else chunk
    reagents = []
    for slot in re.finditer(
            r'href="/item/(\d+)/[^"]+"[^>]*class="it-craft-slot"[^>]*>(.*?)</a>',
            mats_html, re.S):
        count = re.search(r"<b>(\d+)</b>", slot.group(2))
        reagents.extend((int(slot.group(1)), int(count.group(1)) if count else 1))
    if not reagents:
        return None
    skill = re.search(r'it-skill-learn[^"]*">(\d+)', html)
    learn = int(skill.group(1)) if skill else None
    return {"p": prof, "o": int(item_id), "n": 1, "r": reagents, "s": None, "k": learn}


def html_learn_by_item(html):
    """Skill rank shown on a profession page row, keyed by output item ID."""
    out = {}
    for m in re.finditer(
            r'<li id="r-(\d+)"[\s\S]*?<span class="en3-skill[^"]*"[^>]*>(\d+)</span>',
            html):
        item_id, learn = int(m.group(1)), int(m.group(2))
        if item_id > 0 and learn > 0 and item_id not in out:
            out[item_id] = learn
    return out


def parse_profession_html(html, slug, prof):
    rows, recipes, build = None, None, None
    for payload in next_payloads(html):
        if build is None:
            m = re.search(r'"build":"([^"]+)"', payload)
            if m:
                build = m.group(1)
        if rows is None:
            rows = extract_json_value(payload, "rows")
        if recipes is None:
            recipes = extract_json_value(payload, "recipes")
    if slug == "enchanting":
        found = recipes_from_enchanting(recipes, prof)
    else:
        found = recipes_from_rows(rows if isinstance(rows, list) else [], prof)
    html_learn = html_learn_by_item(html)
    for rec in found:
        if not rec.get("k") and rec.get("o") in html_learn:
            rec["k"] = html_learn[rec["o"]]
    return found, build


def fetch(slug):
    req = urllib.request.Request(BASE + slug, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read().decode("utf-8", "replace")


def lua_recipe(rec):
    reagents = ", ".join(str(x) for x in rec["r"])
    n = rec["n"]
    n_txt = str(int(n)) if float(n) == int(n) else ("%.1f" % n)
    spell = rec.get("s")
    spell_txt = (", s = %d" % spell) if isinstance(spell, int) else ""
    skill = rec.get("k")
    skill_txt = (", k = %d" % skill) if isinstance(skill, int) and skill > 0 else ""
    return '    { p = "%s", o = %d, n = %s, r = { %s }%s%s },' % (
        rec["p"], rec["o"], n_txt, reagents, spell_txt, skill_txt)


def write_lua(recipes, source, build):
    recipes = sorted(recipes, key=lambda r: (r["p"], r["o"], r.get("s") or 0))
    lines = [
        "-- Generated by tools/build_recipes.py from ForeverChanges profession pages. Do not edit.",
        "-- Classic/Forever recipes that make an item (see CraftingMaterials.lua).",
        "-- Each recipe: p profession, o output item, n how many it makes, r reagents (itemID, qty, ...),",
        "-- s spell ID, k required skill rank to learn the recipe.",
        "local _, FI = ...",
        "FI.RecipeCatalog = {",
        '  source = "%s",' % source.replace('"', '\\"'),
        '  build = "%s",' % (build or ""),
        "  list = {",
    ]
    for rec in recipes:
        lines.append(lua_recipe(rec))
    lines += ["  },", "}", ""]
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    return len(recipes)


def load_html(slug, html_dir):
    if html_dir:
        path = os.path.join(html_dir, slug + ".html")
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    return fetch(slug)


def load_item_html(item_id, html_dir):
    if html_dir:
        path = os.path.join(html_dir, "items", "%d.html" % item_id)
        if os.path.isfile(path):
            with open(path, encoding="utf-8", errors="replace") as f:
                return f.read()
    req = urllib.request.Request(
        "https://foreverchanges.pro/item/%d" % item_id, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read().decode("utf-8", "replace")


def enchanting_from_item_pages(html, prof, html_dir):
    found, seen = [], set()
    for item_id in enchanting_item_ids(html):
        rec = parse_item_craft_html(load_item_html(item_id, html_dir), item_id, prof)
        if rec and rec["o"] not in seen:
            seen.add(rec["o"])
            found.append(rec)
    return found


def main(argv):
    html_dir = argv[1] if len(argv) > 1 else None
    all_recs, build = [], None
    for slug, prof in PROFESSIONS:
        html = load_html(slug, html_dir)
        recs, page_build = parse_profession_html(html, slug, prof)
        if slug == "enchanting":
            extra = enchanting_from_item_pages(html, prof, html_dir)
            by_out = {r["o"]: r for r in recs}
            for rec in extra:
                by_out.setdefault(rec["o"], rec)
            recs = list(by_out.values())
        if not recs:
            raise SystemExit("no item-making recipes parsed for %s" % slug)
        all_recs.extend(recs)
        build = build or page_build
        print("%s: %d recipes" % (prof, len(recs)))
    source = "ForeverChanges profession pages"
    if build:
        source += " (client %s)" % build
    n = write_lua(all_recs, source, build)
    print("wrote %s (%d recipes)" % (os.path.normpath(OUT), n))


if __name__ == "__main__":
    main(sys.argv)
