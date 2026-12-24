-- Materials tab stability: no item-load refresh loop, deterministic ties, skip
-- no-op redraws, ring-buffer telemetry, Known/Untrained dedupe, and one recipe
-- index per pass.
-- From the repo root: lua5.1 tools/tests/test_craft_materials_stable.lua
local now = 1700000000
local PEARL, LINEN = 5498, 2589
local CLOAK = 5542 -- Pearl-clasped Cloak
local STUCK = 900001 -- ContinueOnItemLoad fires, GetItemInfo stays empty
local STUCK2 = 900002

local realm = { items = {}, recipes = {}, lastScan = now - 600 }
local names = {
  [PEARL] = "Small Lustrous Pearl",
  [LINEN] = "Linen Cloth",
  [CLOAK] = "Pearl-clasped Cloak",
  [2997] = "Bolt of Woolen Cloth",
  [2321] = "Fine Thread",
}
local vendorSell = { [PEARL] = 50, [LINEN] = 13, [CLOAK] = 200, [2997] = 40, [2321] = 100 }
local infoReady = {}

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
  if id == STUCK then return nil end
  if infoReady[id] == false then return nil end
  local sell = vendorSell[id]
  return names[id], nil, 1, 1, 1, nil, nil, nil, nil, nil, sell, 7, 0, 0
end
fi.GetItemInfoInstant = function(id)
  if id == STUCK or id == STUCK2 then return id, nil, nil, nil, nil, 2, 0 end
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
    d = { copper, 20 }, h = {}, soldPerDay = sold, n = names[id],
  }
end

listed(PEARL, 200, 12)
listed(LINEN, 20, 40)
listed(CLOAK, 800, 2)
listed(2997, 50, 10)
listed(2321, 15, 20)

-- 1. Unresolved ContinueOnItemLoad is not requested again, and does not fire FI_ITEM_LOADED.
local coreFi, env = dofile("tools/tests/addon.lua")
env.SlashCmdList = {}
local creates, fires = 0, 0
env.GetItemInfo = function(id)
  if id == STUCK or id == STUCK2 then return nil end
  return names[id]
end
env.Item = {
  CreateFromItemID = function(_, id)
    creates = creates + 1
    return {
      ContinueOnItemLoad = function(_, cb) cb() end,
    }
  end,
}
coreFi.load("Core")
function coreFi:Realm() return { items = {} } end
coreFi.On = function(self, event, fn)
  self._h = self._h or {}
  self._h[event] = self._h[event] or {}
  table.insert(self._h[event], fn)
end
coreFi.Fire = function(self, event, ...)
  if event == "FI_ITEM_LOADED" then fires = fires + 1 end
  for _, fn in ipairs((self._h and self._h[event]) or {}) do fn(event, ...) end
end
coreFi:RequestItemLoad(STUCK)
assert(creates == 1, "first load request should ask the client once")
assert(fires == 0, "FI_ITEM_LOADED must not fire when GetItemInfo still has no real name")
coreFi:RequestItemLoad(STUCK)
coreFi:RequestItemLoad(STUCK)
assert(creates == 1, "unresolved item was requested again: " .. creates)
assert(coreFi:ItemLoadFailedCount() == 1, "failed load was not recorded")

-- ResolveOutput on the materials side must not keep asking after the failed load.
local loads = 0
fi.RequestItemLoad = function(_, id)
  local before = creates
  coreFi:RequestItemLoad(id)
  if creates > before then loads = loads + 1 end
end
fi.ItemLoadFailedCount = function() return coreFi:ItemLoadFailedCount() end
fi.ItemLoadFailedIDs = function() return coreFi:ItemLoadFailedIDs() end
fi.GetItemInfo = function(id)
  if id == STUCK or id == STUCK2 then return nil end
  return names[id], nil, 1, 1, 1, nil, nil, nil, nil, nil, vendorSell[id], 7, 0, 0
end
K:ResolveOutput(STUCK2)
K:ResolveOutput(STUCK2)
K:ResolveOutput(STUCK2)
assert(loads == 1, "ResolveOutput re-requested a failed item " .. loads .. " times")

-- 2. Deterministic candidate and row sorting when values tie.
realm.recipes["Main-Realm"] = {
  Tailoring = {
    [1] = { o = 4311, n = 1, r = { 2997, 3, 2321, 2, PEARL, 2 }, name = "Heavy Woolen Cloak" },
    [2] = { o = CLOAK, n = 1, r = { 2997, 3, 2321, 2, PEARL, 1 }, name = "Pearl-clasped Cloak" },
  },
}
names[4311] = "Heavy Woolen Cloak"
vendorSell[4311] = 150
listed(4311, 800, 2) -- same AH as cloak so craft values can tie after costs
local row1 = K:MaterialRow(PEARL, 4, { untrained = "all" })
local row2 = K:MaterialRow(PEARL, 4, { untrained = "all" })
local function candSig(row)
  local s = {}
  for i, c in ipairs(row.allCandidates) do
    s[i] = table.concat({ c.kind, tostring(c.rec and c.rec.o or 0), tostring(c.value), c.name or "" }, ":")
  end
  return table.concat(s, "|")
end
assert(candSig(row1) == candSig(row2), "candidate order changed between identical refreshes")

local rowsA = {
  { id = 2, name = "Same", total = 10, count = 1 },
  { id = 1, name = "Same", total = 10, count = 1 },
  { id = 3, name = "Other", total = 10, count = 1 },
}
local rowsB = {
  { id = 3, name = "Other", total = 10, count = 1 },
  { id = 1, name = "Same", total = 10, count = 1 },
  { id = 2, name = "Same", total = 10, count = 1 },
}
K:SortMaterialRows(rowsA, "total", -1, function(r) return r.total end)
K:SortMaterialRows(rowsB, "total", -1, function(r) return r.total end)
assert(rowsA[1].id == rowsB[1].id and rowsA[2].id == rowsB[2].id and rowsA[3].id == rowsB[3].id,
  "tied totals sorted differently: " .. rowsA[1].id .. "," .. rowsA[2].id .. "," .. rowsA[3].id
    .. " vs " .. rowsB[1].id .. "," .. rowsB[2].id .. "," .. rowsB[3].id)
assert(rowsA[1].id == 3 and rowsA[2].id == 1 and rowsA[3].id == 2, "tiebreaker should be name then itemID")

-- Known recipe covers the catalog output even when the scanned profession name differs.
realm.recipes["Main-Realm"] = {
  Couture = { -- not in PROF_ALIAS
    [6521] = { o = CLOAK, n = 1, r = { 2997, 3, 2321, 2, PEARL, 1 }, name = "Pearl-clasped Cloak" },
  },
}
local mixed = K:MaterialRow(PEARL, 4, { untrained = "all" })
local cloakKnown, cloakUntrained = 0, 0
for _, c in ipairs(mixed.allCandidates) do
  if c.rec and c.rec.o == CLOAK then
    if c.kind == "known" or c.kind == "alt" then cloakKnown = cloakKnown + 1 end
    if c.kind == "untrained" then cloakUntrained = cloakUntrained + 1 end
  end
end
assert(cloakKnown == 1, "known cloak missing")
assert(cloakUntrained == 0, "same cloak listed as Known and Untrained")

-- 3. Display fingerprint skip + telemetry ring buffer.
local display = {
  { kind = "material", row = { id = PEARL, count = 4, tag = "AH", value = 190, total = 760, soldPerDay = 12, name = "Small Lustrous Pearl" } },
}
local key1 = K:MaterialsDisplayKey(display, nil, "total-1", "", "mine")
local key2 = K:MaterialsDisplayKey(display, nil, "total-1", "", "mine")
assert(key1 == key2, "identical display produced different fingerprints")
display[1].row.value = 191
local key3 = K:MaterialsDisplayKey(display, nil, "total-1", "", "mine")
assert(key3 ~= key1, "value change did not change the fingerprint")

K.matDebug = { ticks = {}, lastBags = nil, lastNames = nil, lastDisplay = nil }
local t1 = K:NoteMatTick({
  reason = "tab", bags = { [PEARL] = 4, [LINEN] = 16 }, bagCount = 2,
  names = { [PEARL] = "Item 5498", [LINEN] = "Linen Cloth" },
  rows = 2, ms = 1.25, display = { "M 5498 4 AH 190", "M 2589 16 Vendor 13" },
})
assert(t1.reason == "tab" and t1.bags == 2 and t1.ms == 1.25)
local t2 = K:NoteMatTick({
  reason = "FI_ITEM_LOADED", bags = { [PEARL] = 4 }, bagCount = 1,
  names = { [PEARL] = "Small Lustrous Pearl" },
  rows = 1, skipped = true, ms = 0.4, display = { "M 5498 4 AH 190" },
})
assert(t2.removed[1] == LINEN, "removed bag id not recorded")
assert(t2.resolved[1] == PEARL, "resolved name not recorded")
assert(t2.skipped, "skip flag missing")
assert(#K.matDebug.ticks == 2, "ring buffer length " .. #K.matDebug.ticks)
for i = 1, 40 do
  K:NoteMatTick({ reason = "search", bags = { [PEARL] = 4 }, bagCount = 1, rows = 1, ms = 0.1, display = {} })
end
assert(#K.matDebug.ticks == 30, "ring buffer grew past 30: " .. #K.matDebug.ticks)

local printed = {}
fi.Print = function(_, msg, ...)
  if select("#", ...) > 0 then msg = msg:format(...) end
  printed[#printed + 1] = msg
end
K:PrintMatDebug()
assert(#printed >= 2, "matdebug printed nothing")
assert(printed[1]:find("pending", 1, true), printed[1])

-- RefreshMaterials skip path: second identical refresh must not SetCount again.
fi.CraftTab = {
  matFrame = {}, matSort = { sort = "total", dir = -1 }, matSearch = "", untrained = "mine",
  untrainedChoice = { Select = function() end },
  matList = { offset = 0, sets = 0, SetCount = function(self) self.sets = self.sets + 1 end },
  matEmpty = { SetText = function() end, Show = function() end, Hide = function() end },
  matFooter = { SetText = function() end },
}
fi.colors = { text = { 1, 1, 1 }, muted = { 1, 1, 1 }, soft = { 1, 1, 1 }, gold = { 1, 1, 1 }, bg = { 0, 0, 0 }, border = { 1, 1, 1 } }
fi.Widgets = {
  MoneyColumn = function() return { Fit = function() end } end,
  Choice = function() return { SetPoint = function() end, Select = function() end } end,
  Text = function() return { SetText = function() end, SetPoint = function() end, SetJustifyH = function() end, SetWidth = function() end, SetWordWrap = function() end, Show = function() end, Hide = function() end } end,
  EditBox = function() return { SetPoint = function() end, HookScript = function() end, SetScript = function() end } end,
  Box = function() return { SetPoint = function() end } end,
  TableHeader = function() return {} end,
  SortHeaders = function() return {} end,
  List = function() return { SetAllPoints = function() end, SetCount = function() end } end,
  RowSelect = function() return { SetAlpha = function() end } end,
  RowBg = function() return { SetAlpha = function() end } end,
  Tex = function() return { SetPoint = function() end, SetHeight = function() end } end,
  SIZE = { cell = 12 },
  MoneyCell = function() return { SetPoint = function() end, SetText = function() end, SetMoney = function() end, SetTextColor = function() end } end,
  SortRows = function(rows) return rows end,
}
function fi:CutText() return "5%" end
function fi:ItemIcon() return 1 end
function fi:ItemQualityColor() return 1, 1, 1 end
-- UI file expects FI.CraftTab
local bags = { [PEARL] = 4, [LINEN] = 16 }
K.BagMaterials = function() return bags end
assert(loadfile("UI/CraftMaterials.lua"))("GT", fi)
local UI = fi.CraftTab
UI.matFrame = {}
UI.matSort = { sort = "total", dir = -1 }
UI.matSearch = ""
UI.untrained = "all"
UI.untrainedChoice = { Select = function() end }
UI.matList = { offset = 0, sets = 0, SetCount = function(self, n) self.sets = self.sets + 1; self.n = n end }
UI.matEmpty = { SetText = function() end, Show = function() end, Hide = function() end }
UI.matFooter = { SetText = function() end }
UI:RefreshMaterials("tab")
local setsAfterFirst = UI.matList.sets
assert(setsAfterFirst == 1, "first refresh should draw the list")
UI:RefreshMaterials("FI_ITEM_LOADED")
assert(UI.matList.sets == 1, "identical refresh redrew the list")
assert(K.matDebug.ticks[#K.matDebug.ticks].skipped, "second refresh was not recorded as skip")
assert(K.matDebug.ticks[#K.matDebug.ticks].reason == "FI_ITEM_LOADED")

-- CraftValue must always return a detail table, even when the recipe does not use the mat.
local value, detail = K:CraftValue({ o = CLOAK, n = 1, r = { LINEN, 1 } }, PEARL)
assert(value == nil and detail and detail.complete == false, "CraftValue early return omitted detail")

-- Vendor sell stays put if GetItemInfo blinks nil after a successful read.
assert(K:VendorSell(PEARL) == 50)
fi.GetItemInfo = function() return nil end
assert(K:VendorSell(PEARL) == 50, "Vendor row would disappear when GetItemInfo blinks")

print("ok")
