-- Recipe acquisition source parsing and faction-aware formatting.
-- From the repo root: lua5.1 tools/tests/test_craft_materials_source.lua
local now = 1700000000
local realm = { items = {}, recipes = {}, lastScan = now - 600 }
local fi = {
  db = { vendor = {} }, settings = {},
  WorkUntil = function() return math.huge end,
  Print = function() end,
}
function fi:Realm() return realm end
function fi:Market() return realm end
function fi:Item() return nil end
function fi:Me() return "Main-Realm" end
function fi:CutRate() return 0.05 end
function fi:On() end
function fi:Fire() end
function fi:ItemName(id) return "Item " .. tostring(id) end
function fi.LastBag() return 0 end
fi.GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, 7, 0 end
time = function() return now end
debugprofilestop = function() return 0 end
CreateFrame = function() return { Hide = function() end, Show = function() end, SetScript = function() end } end

assert(loadfile("Crafting.lua"))("GT", fi)
assert(loadfile("Crafting/Catalog.lua"))("GT", fi)
assert(loadfile("CraftingMaterials.lua"))("GT", fi)
local K = fi.Crafting

local playerFaction = "h"
local factionGroup = function() return playerFaction == "h" and "Horde" or "Alliance" end
UnitFactionGroup = factionGroup

local function eq(got, want, msg)
  assert(got == want, (msg or "mismatch") .. ": expected " .. tostring(want) .. ", got " .. tostring(got))
end

-- Trainer, unknown, and trainers count
eq(K:RecipeSourceSummary("t"), "Trainer")
eq(K:RecipeSourceSummary("t14"), "Trainer")
eq(K:RecipeSourceDetail("t14")[1], "Trainer (14 trainers)")
eq(K:RecipeSourceSummary(nil), "Unknown source")
eq(K:RecipeSourceSummary("?"), "Unknown source")
eq(K:RecipeSourceDetail("?")[1], "Source not recorded")
eq(#K:ParseRecipeSource("?"), 0)

-- Faction-aware vendors: Hagrus (Horde) + Xandar (Alliance) + neutral Ranik
local vendors = "v4:a|Xandar Goodbeard|Loch Modan|L|100;h|Hagrus|Orgrimmar|L|100;"
  .. "|Ranik|The Barrens|L|100;b|Defias Profiteer|Westfall||250"
playerFaction = "h"
eq(K:RecipeSourceSummary(vendors), "Vendor: Hagrus (Orgrimmar) +3", "horde summary")
playerFaction = "a"
eq(K:RecipeSourceSummary(vendors), "Vendor: Xandar Goodbeard (Loch Modan) +3", "alliance summary")
-- Neutral / unknown faction prefers shared vendors, then all others
UnitFactionGroup = function() return "Neutral" end
eq(K:RecipeSourceSummary(vendors), "Vendor: Ranik (The Barrens) +3", "neutral summary")
eq(K:RecipeSourceSummary(vendors, "?"), "Vendor: Ranik (The Barrens) +3", "unknown faction arg")
UnitFactionGroup = function() return nil end
eq(K:RecipeSourceSummary(vendors), "Vendor: Ranik (The Barrens) +3", "no faction global")
UnitFactionGroup = factionGroup

-- Detail includes relevant vendors, limited stock, prices, and excluded count
playerFaction = "h"
local detail = K:RecipeSourceDetail(vendors)
local joined = table.concat(detail, "\n")
assert(joined:find("Vendors (4)", 1, true), joined)
assert(joined:find("Hagrus (Orgrimmar) [H] · limited stock · 1s", 1, true), joined)
assert(joined:find("Ranik (The Barrens) · limited stock", 1, true), joined)
assert(joined:find("Defias Profiteer (Westfall) · 2s", 1, true), "shared vendor price in detail")
assert(joined:find("+1 more vendors", 1, true), "excluded Alliance vendor should be counted")
assert(not joined:find("Xandar Goodbeard", 1, true), "opposite-faction vendor should not be listed")

-- Fallback when no vendor matches this faction
local hordeOnly = "v1:h|Hagrus|Orgrimmar|L|100"
playerFaction = "a"
eq(K:RecipeSourceSummary(hordeOnly), "Vendor: Hagrus (Orgrimmar)", "fallback for no matching faction")
assert(not K:RecipeSourceDetail(hordeOnly)[1]:find("%+1", 1), "no excluded vendors on fallback")

-- Drops, quests, objects, places, world drops, and cost
eq(K:RecipeSourceSummary("d8:Ursal the Mauler|Teldrassil|6.25;Mother Fang|Elwynn Forest|0.79;Frostmane Hideskinner|Dun Morogh|0.71~w:5|25"),
  "Drop: Ursal the Mauler (Teldrassil) +7")
local dropDetail = table.concat(K:RecipeSourceDetail("d8:Ursal the Mauler|Teldrassil|6.25~w:5|25"), "\n")
assert(dropDetail:find("6.25%", 1, true), dropDetail)
assert(dropDetail:find("+7 more drop sources", 1, true), dropDetail)
assert(dropDetail:find("World drop: levels 5-25", 1, true), dropDetail)

eq(K:RecipeSourceSummary("q1:Wild Hearts|h||11"), "Quest: Wild Hearts (Horde)")
assert(table.concat(K:RecipeSourceDetail("q1:Wild Hearts|h||11"), "\n"):find("level 11", 1, true))

-- Dual-faction quests follow the player's faction regardless of entry order.
local bisque = "q2:Soothing Turtle Bisque|a||31;Soothing Turtle Bisque|h||31"
local vest = "q2:Wild Leather Vest|h||45;Wild Leather Vest|a||45"
playerFaction = "h"
eq(K:RecipeSourceSummary(bisque), "Quest: Soothing Turtle Bisque (Horde) +1", "horde picks Horde quest listed second")
eq(K:RecipeSourceSummary(vest), "Quest: Wild Leather Vest (Horde) +1", "horde picks Horde quest listed first")
local hordeQuestDetail = table.concat(K:RecipeSourceDetail(bisque), "\n")
assert(hordeQuestDetail:find("Soothing Turtle Bisque Horde · level 31", 1, true), hordeQuestDetail)
assert(hordeQuestDetail:find("+1 more quests", 1, true), "excluded Alliance quest should be counted")
assert(not hordeQuestDetail:find("Soothing Turtle Bisque Alliance", 1, true), "opposite-faction quest in detail")
playerFaction = "a"
eq(K:RecipeSourceSummary(bisque), "Quest: Soothing Turtle Bisque (Alliance) +1", "alliance picks Alliance quest listed first")
eq(K:RecipeSourceSummary(vest), "Quest: Wild Leather Vest (Alliance) +1", "alliance picks Alliance quest listed second")
local allianceQuestDetail = table.concat(K:RecipeSourceDetail(vest), "\n")
assert(allianceQuestDetail:find("Wild Leather Vest Alliance · level 45", 1, true), allianceQuestDetail)
assert(allianceQuestDetail:find("+1 more quests", 1, true), "excluded Horde quest should be counted")
assert(not allianceQuestDetail:find("Wild Leather Vest Horde", 1, true), "opposite-faction quest in detail")

-- Neutral quest is preferred alongside the player's faction; opposite faction is excluded.
local quarry = "q2:The Quarry's Smith|||10;This Is Spinal Axe|h||10"
eq(K:RecipeSourceSummary(quarry), "Quest: The Quarry's Smith +1", "alliance prefers neutral quest")
local quarryDetail = table.concat(K:RecipeSourceDetail(quarry), "\n")
assert(quarryDetail:find("The Quarry's Smith · level 10", 1, true), quarryDetail)
assert(quarryDetail:find("+1 more quests", 1, true), quarryDetail)
assert(not quarryDetail:find("This Is Spinal Axe", 1, true), "opposite-faction quest in detail")
playerFaction = "h"
eq(K:RecipeSourceSummary(quarry), "Quest: This Is Spinal Axe (Horde) +1", "horde prefers same-faction quest")
assert(table.concat(K:RecipeSourceDetail(quarry), "\n"):find("The Quarry's Smith · level 10", 1, true))

-- Only opposite-faction quests: fall back cleanly with their faction tag.
local hordeOnlyQuest = "q1:Wild Hearts|h||11"
playerFaction = "h"
eq(K:RecipeSourceSummary(hordeOnlyQuest), "Quest: Wild Hearts (Horde)")
playerFaction = "a"
eq(K:RecipeSourceSummary(hordeOnlyQuest), "Quest: Wild Hearts (Horde)", "opposite-faction fallback summary")
local fallbackDetail = table.concat(K:RecipeSourceDetail(hordeOnlyQuest), "\n")
assert(fallbackDetail:find("Wild Hearts Horde · level 11", 1, true), fallbackDetail)
assert(not fallbackDetail:find("%+1", 1), "opposite-faction fallback should not count excluded quests")
playerFaction = "h"
eq(K:RecipeSourceSummary("o1:Small Brown-wrapped Package|15699"), "Loot: Small Brown-wrapped Package")
eq(K:RecipeSourceSummary("p1:Molten Core|7"), "Found: Molten Core")
eq(K:RecipeSourceSummary("w:5|25"), "World drop: levels 5-25")
eq(K:RecipeSourceSummary("v1:|Capital cities|||500"), "Vendor: Capital cities")
eq(K:RecipeSourceSummary("c:45|Merchant's Favor"), "Cost: 45 Merchant's Favor")
eq(K:RecipeSourceSummary("v1:a|Nina Surefire|Redridge Mountains~c:45|Merchant's Favor"),
  "Vendor: Nina Surefire (Redridge Mountains)")
assert(table.concat(K:RecipeSourceDetail("v1:a|Nina Surefire|Redridge Mountains~c:45|Merchant's Favor"), "\n"):find("Cost: 45 Merchant's Favor", 1, true))

-- Every shipped catalog recipe carries a parseable source
local catalog = K:CatalogRecipes()
eq(#catalog, 2018, "catalog recipe count")
local wands = { [11287] = 10, [11288] = 70, [11289] = 155, [217287] = 175 }
local seenWands = 0
for _, rec in ipairs(catalog) do
  assert(type(rec.u) == "string" and rec.u ~= "", "missing source on " .. tostring(rec.o))
  if rec.u ~= "?" then
    assert(#K:ParseRecipeSource(rec.u) > 0, "unparseable source " .. rec.u)
  end
  assert(type(K:RecipeSourceSummary(rec.u)) == "string")
  if wands[rec.o] then
    eq(rec.u, "t", "wand trainer source")
    eq(K:ReqSkill(rec), wands[rec.o], "wand learn rank")
    seenWands = seenWands + 1
  end
end
eq(seenWands, 4, "enchanting wands")

-- Real catalog vendor recipe appears with the player's faction
for _, rec in ipairs(catalog) do
  if rec.o == 5631 then -- Rage Potion: Xandar (A), Hagrus (H), Ranik (neutral), Defias (neutral)
    playerFaction = "h"
    eq(K:RecipeSourceSummary(rec.u), "Vendor: Hagrus (Orgrimmar) +3")
    playerFaction = "a"
    eq(K:RecipeSourceSummary(rec.u), "Vendor: Xandar Goodbeard (Loch Modan) +3")
    break
  end
end

-- Shipped dual-faction quest recipes show only the player's faction's quest.
local otherSide = { a = "Alliance", h = "Horde" }
local dualChecked = 0
for _, rec in ipairs(catalog) do
  local q = type(rec.u) == "string" and rec.u:match("^q%d+:([^~]+)")
  if q and q:find(";", 1, true) then
    local names, sides = {}, {}
    for entry in q:gmatch("[^;]+") do
      local side = entry:match("|([ah])|")
      if side then sides[side] = true; names[side] = entry:match("^([^|]+)") end
    end
    if sides.a and sides.h then
      for _, faction in ipairs({ "h", "a" }) do
        local enemy = faction == "h" and "a" or "h"
        playerFaction = faction
        local summary = K:RecipeSourceSummary(rec.u)
        assert(summary:find("^Quest: " .. names[faction] .. " %(" .. otherSide[faction] .. "%)", 1),
          rec.o .. " " .. summary)
        local lines = table.concat(K:RecipeSourceDetail(rec.u), "\n")
        assert(lines:find(names[faction] .. " " .. otherSide[faction], 1, true), rec.o .. " detail missing own faction")
        assert(not lines:find(names[enemy] .. " " .. otherSide[enemy], 1, true),
          rec.o .. " detail lists opposing faction")
      end
      dualChecked = dualChecked + 1
    end
  end
end
eq(dualChecked, 7, "dual-faction quest recipes in catalog")
playerFaction = "h"

print("ok")
