-- Crafting Materials: Small Lustrous Pearl compared as Vendor vs AH Direct vs Known
-- Craft vs Untrained Craft, plus bag scanning, alt recipes, and the untrained
-- profession filter. Values are copper per pearl.
local now = 1700000000
local PEARL = 5498
local DAGGER = 5540 -- Pearl-handled Dagger: 2 pearls (known blacksmithing)
local GAUNTLETS = 3485 -- Green Iron Gauntlets: 2 pearls (untrained unless scanned)
local BRONZE, FLUX, GRIND = 2841, 3466, 3478
local IRON, GREEN_DYE = 3575, 2605
local G = 10000

local realm = { items = {}, recipes = {}, lastScan = now - 600 }
local vendorSell = {
  [PEARL] = 50,
  [DAGGER] = 2000,
  [GAUNTLETS] = 2500,
}
local names = {
  [PEARL] = "Small Lustrous Pearl",
  [DAGGER] = "Pearl-handled Dagger",
  [GAUNTLETS] = "Green Iron Gauntlets",
  [BRONZE] = "Bronze Bar",
  [FLUX] = "Strong Flux",
  [GRIND] = "Coarse Grinding Stone",
  [IRON] = "Iron Bar",
  [GREEN_DYE] = "Green Dye",
}

local fi = {
  db = { vendor = {} },
  settings = {},
  TSM = { Price = function() return nil end },
  WorkUntil = function() return math.huge end,
  Print = function() end,
}
function fi:Realm() return realm end
function fi:Market() return realm end
function fi:Item(id) return realm.items[id] end
function fi:Me() return "Main-Realm" end
function fi:CutRate() return 0.05 end
function fi:On() end
function fi:Fire() end
function fi:ItemName(id) return names[id] or ("Item " .. id) end
function fi.LastBag() return 0 end
fi.GetItemInfo = function(id)
  local sell = vendorSell[id]
  -- trailing classID 7 must not become tonumber's base (sell 50, class 7 -> 35)
  return names[id] or ("Item " .. id), nil, 1, 1, 1, nil, nil, nil, nil, nil, sell, 7, 0, 0
end
fi.GetItemInfoInstant = function(id)
  if id == PEARL then return id, nil, nil, nil, nil, 7, 0 end -- trade goods
  return id, nil, nil, nil, nil, 7, 0
end

time = function() return now end
debugprofilestop = function() return 0 end
CreateFrame = function() return { Hide = function() end, Show = function() end, SetScript = function() end } end

local bags = {
  [0] = {
    { itemID = PEARL, stackCount = 3 },
    { itemID = PEARL, stackCount = 1 },
    { itemID = 6948, stackCount = 1, isBound = true }, -- hearthstone: not a material
  },
}
C_Container = {
  GetContainerNumSlots = function(b) return bags[b] and #bags[b] or 0 end,
  GetContainerItemInfo = function(b, s) return bags[b] and bags[b][s] or nil end,
}

assert(loadfile("History.lua"))("GT", fi)
assert(loadfile("Crafting.lua"))("GT", fi)
assert(loadfile("Crafting/Catalog.lua"))("GT", fi)
assert(loadfile("CraftingMaterials.lua"))("GT", fi)
local K = fi.Crafting

local function price(id, copper, sold)
  realm.items[id] = {
    mkt = copper, min = copper, qty = 20, seen = now - 600, dt = now - 600,
    d = { copper, 20 }, h = {}, soldPerDay = sold,
  }
end

-- History.Stats reads sold from history; stub a steady soldPerDay through qty watched.
-- Simpler: wrap Stats so tests can set it.soldPerDay.
local realStats = fi.History.Stats
fi.History.Stats = function(it, t)
  local s = realStats(it, t)
  if it and it.soldPerDay then s.soldPerDay = it.soldPerDay end
  return s
end

-- Catalog knows the pearl
assert(fi.RecipeCatalog and #fi.RecipeCatalog.list > 100, "catalog missing")
assert(K:CatalogUses(PEARL), "catalog should list recipes that use Small Lustrous Pearl")

-- Bag scan: 4 unbound pearls, hearthstone skipped
local bagged = K:BagMaterials()
assert(bagged[PEARL] == 4, "bags hold 4 pearls, got " .. tostring(bagged[PEARL]))
assert(bagged[6948] == nil, "hearthstone is not a crafting material")

-- Prices: pearl vendors at 50, AH 2s -> 1s90 after 5% cut.
-- Known dagger: other reagents 40+10+10 = 60, sells 20s -> 19s net, uses 2 pearls
--   => (190000 - 60) / 2 wait copper: sell 200000? Let's use copper throughout.
-- Pearl AH 200 copper, net 190.
-- Dagger AH 4000 copper, net 3800. Other reagents: bronze 6*20=120, flux 10, grind 2*15=30 => 160
--   craft value = (3800 - 160) / 2 = 1820 per pearl  (beats AH 190)
-- Untrained gauntlets: iron 4*30=120, grind 30, dye 20 => 170; sells 8000 net 7600
--   uses 2 pearls => (7600-170)/2 = 3715 per pearl (beats known craft)
price(PEARL, 200, 12)
price(DAGGER, 4000, 3)
price(GAUNTLETS, 8000, 1.5)
price(BRONZE, 20, 40)
price(FLUX, 10, 40)
price(GRIND, 15, 40)
price(IRON, 30, 40)
price(GREEN_DYE, 20, 40)
fi.db.vendor[FLUX] = 10
fi.db.vendor[GREEN_DYE] = 20

-- This character knows Pearl-handled Dagger; nobody knows Green Iron Gauntlets.
realm.recipes["Main-Realm"] = {
  Blacksmithing = {
    [6517] = { o = DAGGER, n = 1, r = { BRONZE, 6, FLUX, 1, PEARL, 2, GRIND, 2 }, name = "Pearl-handled Dagger" },
  },
}

local row = K:MaterialRow(PEARL, 4, { untrained = "all" })
assert(row.name == "Small Lustrous Pearl")
assert(row.count == 4)

local byKind = {}
for _, c in ipairs(row.allCandidates) do
  if c.kind == "vendor" then byKind.vendor = c end
  if c.kind == "ah" then byKind.ah = c end
  if c.kind == "known" and c.rec.o == DAGGER then byKind.known = c end
  if c.kind == "untrained" and c.rec.o == GAUNTLETS then byKind.untrained = c end
end
assert(K:VendorSell(PEARL) == 50, "vendor sell used classID as tonumber base: " .. tostring(K:VendorSell(PEARL)))
assert(byKind.vendor and byKind.vendor.value == 50, "vendor " .. tostring(byKind.vendor and byKind.vendor.value))
assert(byKind.ah and math.abs(byKind.ah.value - 190) < 0.01, "AH net " .. tostring(byKind.ah and byKind.ah.value))
assert(byKind.known and byKind.known.complete, "known craft incomplete")
assert(math.abs(byKind.known.value - 1820) < 0.01, "known craft " .. tostring(byKind.known.value))
assert(byKind.untrained and byKind.untrained.complete, "untrained craft incomplete")
assert(math.abs(byKind.untrained.value - 3715) < 0.01, "untrained craft " .. tostring(byKind.untrained.value))
assert(byKind.untrained.tag == "Untrained · Blacksmithing", byKind.untrained.tag)
assert(row.best.kind == "untrained" and row.best.rec.o == GAUNTLETS, "best should be untrained gauntlets")
assert(math.abs(row.total - 3715 * 4) < 0.1, "total " .. tostring(row.total))
assert(row.soldPerDay == 1.5, "volume follows the crafted item, got " .. tostring(row.soldPerDay))

-- Known craft wins when untrained recipes are hidden and gauntlets aren't in "mine"
-- (character has Blacksmithing scanned, so mine still includes untrained BS recipes)
row = K:MaterialRow(PEARL, 4, { untrained = "mine" })
assert(row.best.kind == "untrained", "my professions includes untrained blacksmithing")

-- Drop the known recipe: still untrained. Then pretend the dagger is known and
-- gauntlets' profession is filtered out by scanning only Tailoring.
realm.recipes["Main-Realm"] = {
  Tailoring = {
    [1] = { o = 2589, n = 1, r = { 2592, 2 }, name = "Linen Cloth" }, -- unrelated
  },
}
row = K:MaterialRow(PEARL, 4, { untrained = "mine" })
local sawBS = false
for _, c in ipairs(row.allCandidates) do
  if c.kind == "untrained" and c.prof == "Blacksmithing" then sawBS = true end
end
assert(not sawBS, "My professions hid untrained Blacksmithing while only Tailoring is scanned")
assert(row.best.kind == "ah", "with no pearl crafts allowed, AH beats vendor")

row = K:MaterialRow(PEARL, 4, { untrained = "all" })
assert(row.best.kind == "untrained", "all professions brings untrained pearl crafts back")

-- Alt: another character knows the dagger; this one does not.
realm.recipes["Main-Realm"] = { Blacksmithing = {} }
realm.recipes["Alt-Realm"] = {
  Blacksmithing = {
    [6517] = { o = DAGGER, n = 1, r = { BRONZE, 6, FLUX, 1, PEARL, 2, GRIND, 2 }, name = "Pearl-handled Dagger" },
  },
}
row = K:MaterialRow(PEARL, 4, { untrained = "mine" })
local alt
for _, c in ipairs(row.allCandidates) do
  if c.kind == "alt" and c.rec.o == DAGGER then alt = c end
end
assert(alt and alt.complete, "alt dagger missing")
assert(alt.tag == "Alt")
assert(alt.who == "Alt-Realm")

-- Localized profession names still match the English catalog keys
realm.recipes["Main-Realm"] = { Schmiedekunst = {} }
row = K:MaterialRow(PEARL, 4, { untrained = "mine" })
local sawLocalized = false
for _, c in ipairs(row.allCandidates) do
  if c.kind == "untrained" and c.prof == "Blacksmithing" then sawLocalized = true end
end
assert(sawLocalized, "German Blacksmithing name hid untrained catalog recipes")
assert(K:CatalogProf("Schmiedekunst") == "Blacksmithing")

-- The same recipe on this character and an alt appears once, as Known
realm.recipes["Main-Realm"] = {
  Blacksmithing = {
    [6517] = { o = DAGGER, n = 1, r = { BRONZE, 6, FLUX, 1, PEARL, 2, GRIND, 2 }, name = "Pearl-handled Dagger" },
  },
}
realm.recipes["Alt-Realm"] = {
  Blacksmithing = {
    [6517] = { o = DAGGER, n = 1, r = { BRONZE, 6, FLUX, 1, PEARL, 2, GRIND, 2 }, name = "Pearl-handled Dagger" },
  },
}
row = K:MaterialRow(PEARL, 4, { untrained = "all" })
local daggerN, daggerKind = 0, nil
for _, c in ipairs(row.allCandidates) do
  if c.rec and c.rec.o == DAGGER then daggerN = daggerN + 1; daggerKind = c.kind end
end
assert(daggerN == 1 and daggerKind == "known", "shared dagger recipe listed " .. daggerN .. " times as " .. tostring(daggerKind))

-- TSM fills an AH price Goonberg does not have
realm.items[PEARL] = nil
fi.TSM.Price = function(_, id) if id == PEARL then return 300 end end
row = K:MaterialRow(PEARL, 4, { untrained = "all" })
local ah
for _, c in ipairs(row.allCandidates) do if c.kind == "ah" then ah = c end end
assert(ah and math.abs(ah.value - 285) < 0.01, "TSM AH net " .. tostring(ah and ah.value))
assert(ah.sellFrom == "TSM")

print("ok")
