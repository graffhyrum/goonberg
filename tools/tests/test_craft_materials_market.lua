-- Materials ranking: unlisted / no-sales crafts, BoP outputs, and unnamed catalog
-- items must not beat an active listed sale.
local now = 1700000000
local LINEN, BOLT, THREAD = 2589, 2996, 2320
local CORD, VEST = 277013, 6240 -- Cloudy Stormsewn Cord; Blue Linen Vest
local ARCANITE, PHILO = 16207, 9149
local UNNAMED = 273948
local G = 10000

local realm = { items = {}, recipes = {}, lastScan = now - 600 }
local names = {
  [LINEN] = "Linen Cloth", [BOLT] = "Bolt of Linen Cloth", [THREAD] = "Coarse Thread",
  [CORD] = "Cloudy Stormsewn Cord", [VEST] = "Blue Linen Vest",
  [ARCANITE] = "Runed Arcanite Rod", [PHILO] = "Philosopher's Stone",
  [2570] = "Linen Cloak", [2321] = "Fine Thread", [6260] = "Blue Dye",
  [16206] = "Arcanite Rod", [13926] = "Golden Pearl", [16204] = "Illusion Dust",
  [16203] = "Greater Eternal Essence", [14343] = "Large Brilliant Shard",
  [14344] = "Small Brilliant Shard", [3575] = "Iron Bar", [9262] = "Black Vitriol",
  [8831] = "Purple Lotus", [4625] = "Firebloom",
}
local vendorSell = {
  [BOLT] = 40, [THREAD] = 10, [CORD] = 47, [VEST] = 200,
  [ARCANITE] = 500, [PHILO] = 800, [UNNAMED] = 100,
}
local bindType = { [CORD] = 2, [VEST] = 2, [ARCANITE] = 1, [PHILO] = 4 }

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
  if id == UNNAMED then return nil end
  local sell = vendorSell[id]
  return names[id], nil, 1, 1, 1, nil, nil, nil, nil, nil, sell, 7, 0, bindType[id] or 0
end
fi.GetItemInfoInstant = function(id)
  if id == UNNAMED then return nil end
  return id, nil, nil, nil, nil, 7, 0
end

time = function() return now end
debugprofilestop = function() return 0 end
CreateFrame = function() return { Hide = function() end, Show = function() end, SetScript = function() end } end

assert(loadfile("History.lua"))("GT", fi)
assert(loadfile("Crafting.lua"))("GT", fi)
assert(loadfile("Crafting/Catalog.lua"))("GT", fi)
assert(loadfile("CraftingMaterials.lua"))("GT", fi)
local K = fi.Crafting

local realStats = fi.History.Stats
fi.History.Stats = function(it, t)
  local s = realStats(it, t)
  if it and it.soldPerDay ~= nil then s.soldPerDay = it.soldPerDay end
  return s
end

local function listed(id, copper, sold)
  realm.items[id] = {
    mkt = copper, min = copper, qty = 20, seen = now - 600, dt = now - 600,
    d = { copper, 20 }, h = {}, soldPerDay = sold,
  }
end
local function staleUnlisted(id, copper)
  realm.items[id] = {
    mkt = copper, min = copper, qty = 0, seen = now - 2 * 86400, dt = now - 2 * 86400,
    h = {}, soldPerDay = 0,
  }
end

-- reagents for the linen crafts
listed(BOLT, 50, 30) -- AH 50c, net 47.5c ~ the live 47c AH Direct
listed(THREAD, 12, 40)
listed(VEST, 1200, 4)
listed(6260, 20, 20)
listed(2321, 15, 20)
fi.db.vendor[THREAD] = 10
fi.db.vendor[2321] = 100
fi.db.vendor[6260] = 50

-- Stormsewn Cord: stale 2-day price, 0 listed, 0 sold/day. Live stress: 63s23c/bolt.
staleUnlisted(CORD, 63 * 100 + 23) -- 6323 copper; *3 bolts would look huge if trusted

realm.recipes["Main-Realm"] = {
  Tailoring = {
    [7630] = { o = VEST, n = 1, r = { BOLT, 3, THREAD, 1, 6260, 1 }, name = "Blue Linen Vest" },
  },
}

local row = K:MaterialRow(BOLT, 20, { untrained = "all" })
assert(row.best, "bolt has a best action")
assert(not (row.best.rec and row.best.rec.o == CORD),
  "unlisted Stormsewn Cord won best for Bolt of Linen Cloth: " .. tostring(row.best.tag))
assert(row.best.kind == "ah" or (row.best.rec and row.best.rec.o == VEST) or row.best.kind == "vendor",
  "best should be an active listed option, got " .. tostring(row.best.kind) .. " " .. tostring(row.best.name))

local cord
for _, c in ipairs(row.allCandidates) do
  if c.rec and c.rec.o == CORD then cord = c end
end
assert(cord, "Stormsewn Cord should still appear in the breakdown")
assert(cord.unlisted or cord.illiquid, "Stormsewn Cord should be flagged unlisted")
assert(cord.complete and cord.detail and cord.detail.sellFrom == "vendor",
  "unlisted craft should fall back to vendor, got " .. tostring(cord.detail and cord.detail.sellFrom))

-- Coarse Thread: same unlisted Stormsewn outputs must not beat AH Direct
listed(THREAD, 80, 25)
row = K:MaterialRow(THREAD, 40, { untrained = "all" })
assert(not (row.best.rec and (row.best.rec.o == CORD or row.best.rec.o == 277010 or row.best.rec.o == 277014)),
  "unlisted Stormsewn output won best for Coarse Thread")
assert(row.best.kind == "ah" or row.best.kind == "known" or row.best.kind == "vendor",
  "Coarse Thread best should be active, got " .. tostring(row.best and row.best.tag))

-- BoP: TSM AH price must not make Runed Arcanite Rod or Philosopher's Stone an AH sale
listed(16206, 1000, 2)
listed(13926, 500, 2)
listed(16204, 50, 10)
listed(16203, 80, 10)
listed(14343, 40, 10)
listed(14344, 20, 10)
listed(3575, 30, 20)
listed(9262, 40, 5)
listed(8831, 60, 5)
listed(4625, 40, 5)
fi.TSM.Price = function(_, id)
  if id == ARCANITE then return 50 * G end
  if id == PHILO then return 80 * G end
end
-- no Goonberg AH price for the BoP outputs
realm.items[ARCANITE] = nil
realm.items[PHILO] = nil

row = K:MaterialRow(16206, 2, { untrained = "all" })
local rod
for _, c in ipairs(row.allCandidates) do
  if c.rec and c.rec.o == ARCANITE then rod = c end
end
assert(rod, "Runed Arcanite Rod missing from breakdown")
assert(rod.bop, "Runed Arcanite Rod should be marked BoP")
assert(rod.detail and rod.detail.sellFrom == "vendor", "BoP rod valued as AH/TSM")
assert(rod.value and rod.value < 10 * G, "BoP rod kept a TSM AH value: " .. tostring(rod.value))
assert(not (row.best.rec and row.best.rec.o == ARCANITE and row.best.detail and row.best.detail.sellFrom ~= "vendor"),
  "BoP rod recommended as an AH sale")

row = K:MaterialRow(9262, 4, { untrained = "all" })
local stone
for _, c in ipairs(row.allCandidates) do
  if c.rec and c.rec.o == PHILO then stone = c end
end
assert(stone and stone.bop, "Philosopher's Stone should be BoP")
assert(stone.detail.sellFrom == "vendor", "BoP stone valued as AH/TSM")

-- Unnamed catalog output 273948 must not win best for Elemental Flux / Arcanite Bar
local FLUX, BAR = 18567, 12360
names[FLUX] = "Elemental Flux"
names[BAR] = "Arcanite Bar"
names[274030] = "Mat A"
names[251291] = "Mat B"
vendorSell[FLUX] = 100
vendorSell[BAR] = 200
listed(FLUX, 500, 3)
listed(BAR, 800, 3)
listed(274030, 10, 5)
listed(251291, 10, 5)
staleUnlisted(UNNAMED, 750 * G)
row = K:MaterialRow(FLUX, 5, { untrained = "all" })
for _, c in ipairs(row.allCandidates) do
  assert(not (c.rec and c.rec.o == UNNAMED), "unnamed catalog output 273948 listed")
  assert(not (c.name and c.name:match("^Item %d+$")), "unnamed craft shown as " .. tostring(c.name))
end
assert(not (row.best.rec and row.best.rec.o == UNNAMED), "unnamed output won best")
assert(row.best.kind == "ah" or row.best.kind == "vendor",
  "Elemental Flux best should be AH or vendor, got " .. tostring(row.best.tag))

-- Cold cache: GetItemInfo nil, GetItemInfoInstant knows the item. Request a load;
-- after the cache fills, valid crafts appear. Truly missing items stay skipped.
-- Reload so earlier successful GetItemInfo reads cannot sticky-cache these outputs.
assert(loadfile("CraftingMaterials.lua"))("GT", fi)
K = fi.Crafting
local cacheReady = false
local loads = {}
local prevInfo, prevName = fi.GetItemInfo, fi.ItemName
fi.GetItemInfo = function(id)
  if id == UNNAMED then return nil end
  if not cacheReady and (id == CORD or id == VEST or id == 2570) then return nil end
  return prevInfo(id)
end
fi.RequestItemLoad = function(_, id)
  loads[id] = (loads[id] or 0) + 1
end
fi.ItemName = function(_, id)
  if cacheReady then return prevName(_, id) end
  local it = realm.items[id]
  if it and it.n and it.n ~= "" and not tostring(it.n):match("^Item %d+$") then return it.n end
  return "Item " .. id, true
end
realm.recipes["Main-Realm"] = {
  Tailoring = {
    [7630] = { o = VEST, n = 1, r = { BOLT, 3, THREAD, 1, 6260, 1 }, name = "Blue Linen Vest" },
  },
}
listed(BOLT, 50, 30)
listed(VEST, 1200, 4)
-- SavedVariables name for the vest, still not in the client cache
realm.items[VEST].n = "Blue Linen Vest"
row = K:MaterialRow(BOLT, 20, { untrained = "all" })
assert(loads[VEST] and loads[VEST] > 0, "cold cache did not request a load for Blue Linen Vest")
assert(loads[CORD] and loads[CORD] > 0, "cold cache did not request a load for Cloudy Stormsewn Cord")
local vestPending
for _, c in ipairs(row.allCandidates) do
  if c.rec and c.rec.o == VEST then vestPending = c end
  assert(not (c.rec and c.rec.o == UNNAMED), "missing item 273948 appeared during cold cache")
  assert(not (c.name and c.name:match("^Item %d+$")), "cold cache rendered " .. tostring(c.name))
end
assert(vestPending and vestPending.name == "Blue Linen Vest", "stored SavedVariables name should still display")
assert(vestPending.pending, "unloaded vest should be pending")
assert(not (row.best.rec and row.best.pending), "pending craft won best before GetItemInfo loaded")
assert(row.best.kind == "ah" or row.best.kind == "vendor",
  "cold cache best should stay Vendor/AH until crafts load, got " .. tostring(row.best.tag))

cacheReady = true
fi.GetItemInfo = prevInfo
fi.ItemName = prevName
fi.RequestItemLoad = nil
-- FI_ITEM_LOADED refresh: names are cached now
row = K:MaterialRow(BOLT, 20, { untrained = "all" })
local sawVest, sawCord = false, false
for _, c in ipairs(row.allCandidates) do
  if c.rec and c.rec.o == VEST then sawVest = true; assert(not c.pending, "vest still pending after load") end
  if c.rec and c.rec.o == CORD then sawCord = true end
  assert(not (c.rec and c.rec.o == UNNAMED), "missing item appeared after load")
  assert(c.name ~= "Item 273948", "rendered Item 273948")
end
assert(sawVest, "Blue Linen Vest missing after GetItemInfo resolved")
assert(sawCord, "Cloudy Stormsewn Cord missing after GetItemInfo resolved")
local warmBest, warmVest = row.best.kind, sawVest

-- (a) GetItemInfo nil, SavedVariables already has the name: still request the load
assert(loadfile("CraftingMaterials.lua"))("GT", fi)
K = fi.Crafting
loads = {}
cacheReady = false
fi.GetItemInfo = function(id)
  if id == UNNAMED then return nil end
  if not cacheReady and (id == CORD or id == VEST or id == 2570) then return nil end
  return prevInfo(id)
end
fi.RequestItemLoad = function(_, id) loads[id] = (loads[id] or 0) + 1 end
realm.items[VEST].n = "Blue Linen Vest"
row = K:MaterialRow(BOLT, 20, { untrained = "all" })
assert(loads[VEST] and loads[VEST] > 0, "saved-name vest did not request a client load")
assert(realm.items[VEST].n == "Blue Linen Vest", "saved vest name changed before load")
cacheReady = true
fi.GetItemInfo = prevInfo
row = K:MaterialRow(BOLT, 20, { untrained = "all" })
local vestAfter = false
for _, c in ipairs(row.allCandidates) do
  if c.rec and c.rec.o == VEST then vestAfter = true; assert(not c.pending) end
end
assert(vestAfter and row.best.kind == warmBest, "saved-name cold cache did not match warm cache")

-- (b) GetItemInfo returns "Item <id>" while SavedVariables has the real name
assert(loadfile("CraftingMaterials.lua"))("GT", fi)
K = fi.Crafting
loads = {}
cacheReady = false
fi.GetItemInfo = function(id)
  if id == UNNAMED then return nil end
  if not cacheReady and (id == CORD or id == VEST or id == 2570) then
    return "Item " .. id
  end
  return prevInfo(id)
end
fi.RequestItemLoad = function(_, id) loads[id] = (loads[id] or 0) + 1 end
realm.items[VEST].n = "Blue Linen Vest"
-- Core ItemName must not treat the placeholder as loaded or overwrite the saved name
local coreFi, env = dofile("tools/tests/addon.lua")
local coreRealm = { items = { [VEST] = { n = "Blue Linen Vest" } } }
env.SlashCmdList = {}
env.GetItemInfo = function(id) return "Item " .. id end
local loadsCore = 0
env.Item = {
  CreateFromItemID = function(_, id)
    return {
      ContinueOnItemLoad = function() loadsCore = loadsCore + 1 end,
    }
  end,
}
coreFi.load("Core")
function coreFi:Realm() return coreRealm end
local shown = coreFi:ItemName(VEST)
assert(shown == "Blue Linen Vest", "placeholder overwrote display name: " .. tostring(shown))
assert(coreRealm.items[VEST].n == "Blue Linen Vest", "placeholder overwrote SavedVariables name")
assert(loadsCore == 1, "placeholder name did not request a client load")
coreFi:ItemName(VEST)
assert(loadsCore == 1, "item load requested twice")

row = K:MaterialRow(BOLT, 20, { untrained = "all" })
assert(loads[VEST] and loads[VEST] > 0, "placeholder vest did not request a client load")
assert(realm.items[VEST].n == "Blue Linen Vest", "materials scan overwrote saved vest name")
cacheReady = true
fi.GetItemInfo = prevInfo
row = K:MaterialRow(BOLT, 20, { untrained = "all" })
vestAfter = false
for _, c in ipairs(row.allCandidates) do
  if c.rec and c.rec.o == VEST then vestAfter = true; assert(c.name == "Blue Linen Vest") end
end
assert(vestAfter and row.best.kind == warmBest, "placeholder cold cache did not match warm cache")

print("ok")
