-- G1: MaterialRow precomputes each candidate's sort key once, without changing
-- ordering or leaking the key onto returned candidate tables. The reference
-- comparator below is the original candBefore/candKey pair, kept verbatim so the
-- test proves isomorphism against the pre-optimization ordering.
local now = 1700000000
local PEARL = 5498
local DAGGER = 5540 -- Pearl-handled Dagger: 2 pearls
local GAUNTLETS = 3485 -- Green Iron Gauntlets: 2 pearls
local BRONZE, FLUX, GRIND = 2841, 3466, 3478
local IRON, GREEN_DYE = 3575, 2605

local realm = { items = {}, recipes = {}, lastScan = now - 600 }
local vendorSell = { [PEARL] = 50, [DAGGER] = 2000, [GAUNTLETS] = 2500 }
local names = {
  [PEARL] = "Small Lustrous Pearl", [DAGGER] = "Pearl-handled Dagger",
  [GAUNTLETS] = "Green Iron Gauntlets", [BRONZE] = "Bronze Bar",
  [FLUX] = "Strong Flux", [GRIND] = "Coarse Grinding Stone",
  [IRON] = "Iron Bar", [GREEN_DYE] = "Green Dye",
  [250488] = "Ornate Iron Boots", [250493] = "Runed Copper Plate",
  [6709] = "Moonglow Vest",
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
  return names[id] or ("Item " .. id), nil, 1, 1, 1, nil, nil, nil, nil, nil, sell, 7, 0, 0
end
fi.GetItemInfoInstant = function(id)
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

-- Reference implementation of the original candKey / candBefore / consider.
local KIND_ORDER = { vendor = 1, ah = 2, known = 3, alt = 4, untrained = 5 }
local function refKey(c)
  return table.concat({
    tostring(KIND_ORDER[c.kind] or 9),
    tostring(c.rec and c.rec.o or 0),
    tostring(c.recipeID or ""),
    c.name or "",
    c.prof or "",
  }, ":")
end
local function activeCand(c)
  return c and c.complete and c.value and not c.illiquid
end
local function refBefore(a, b)
  local aa, ba = activeCand(a), activeCand(b)
  if aa ~= ba then return aa end
  local av, bv = a.complete and a.value, b.complete and b.value
  if av and bv and av ~= bv then return av > bv end
  if av and not bv then return true end
  if bv and not av then return false end
  local as, bs = a.soldPerDay or 0, b.soldPerDay or 0
  if as ~= bs then return as > bs end
  return refKey(a) < refKey(b)
end
local function refBest(cands)
  local best
  for _, c in ipairs(cands) do
    if not activeCand(c) then
      -- skip, as consider() does
    elseif not best then
      best = c
    elseif refBefore(c, best) then
      best = c
    end
  end
  if not best then
    for _, c in ipairs(cands) do
      if c.complete and c.value and (not best or c.value > best.value
          or (c.value == best.value and refKey(c) < refKey(best))) then
        best = c
      end
    end
  end
  return best
end

local function price(id, copper, sold)
  realm.items[id] = {
    mkt = copper, min = copper, qty = 20, seen = now - 600, dt = now - 600,
    d = { copper, 20 }, h = {}, soldPerDay = sold,
  }
end
local realStats = fi.History.Stats
fi.History.Stats = function(it, t)
  local s = realStats(it, t)
  if it and it.soldPerDay then s.soldPerDay = it.soldPerDay end
  return s
end

price(PEARL, 200, 12)
price(DAGGER, 4000, 3)
price(GAUNTLETS, 8000, 1.5)
price(BRONZE, 20, 40)
price(FLUX, 10, 40)
price(GRIND, 15, 40)
price(IRON, 30, 40)
price(GREEN_DYE, 20, 40)
-- Crafts tied on value and soldPerDay exercise the candKey tie-break.
price(250488, 4000, 3)
price(250493, 4000, 3)
price(6709, 8000, 1.5)
fi.db.vendor[FLUX] = 10
fi.db.vendor[GREEN_DYE] = 20

realm.recipes["Main-Realm"] = {
  Blacksmithing = {
    [6517] = { o = DAGGER, n = 1, r = { BRONZE, 6, FLUX, 1, PEARL, 2, GRIND, 2 }, name = "Pearl-handled Dagger" },
  },
}

local allowedFields = {
  vendor = { kind = true, tag = true, value = true, complete = true, soldPerDay = true, name = true },
  ah = { kind = true, tag = true, value = true, complete = true, unit = true, sellFrom = true, soldPerDay = true, name = true },
  known = { kind = true, tag = true, value = true, complete = true, soldPerDay = true, name = true,
    rec = true, prof = true, recipeID = true, who = true, detail = true, illiquid = true,
    unlisted = true, noSales = true, bop = true, pending = true },
  alt = { kind = true, tag = true, value = true, complete = true, soldPerDay = true, name = true,
    rec = true, prof = true, recipeID = true, who = true, detail = true, illiquid = true,
    unlisted = true, noSales = true, bop = true, pending = true },
  untrained = { kind = true, tag = true, value = true, complete = true, soldPerDay = true, name = true,
    rec = true, prof = true, detail = true, illiquid = true, unlisted = true, noSales = true,
    bop = true, pending = true, reqSkill = true, mySkill = true, trainTier = true,
    skillLabel = true, source = true, sourceSummary = true },
}

local TOP_CRAFTS = 8 -- matches CraftingMaterials.lua
local function checkRow(row, label)
  local ref = {}
  for i, c in ipairs(row.allCandidates) do
    ref[i] = c
    local ok = allowedFields[c.kind]
    assert(ok, label .. ": unexpected candidate kind " .. tostring(c.kind))
    for k in pairs(c) do
      assert(ok[k], label .. ": leaked field '" .. tostring(k) .. "' on candidate " .. tostring(c.kind))
    end
  end
  table.sort(ref, refBefore)
  assert(#ref > 3, label .. ": fixture should produce several candidates")
  for i = 1, #ref do
    assert(row.allCandidates[i] == ref[i], label .. ": candidate " .. i .. " out of reference order")
  end
  assert(row.best == refBest(ref), label .. ": best differs from reference pick")
  local expectedShown, crafts = {}, 0
  for _, c in ipairs(ref) do
    if c.kind == "vendor" or c.kind == "ah" then
      expectedShown[#expectedShown + 1] = c
    elseif crafts < TOP_CRAFTS then
      expectedShown[#expectedShown + 1] = c
      crafts = crafts + 1
    end
  end
  assert(#row.candidates == #expectedShown, label .. ": shown count differs")
  for i = 1, #expectedShown do
    assert(row.candidates[i] == expectedShown[i], label .. ": shown candidate " .. i .. " differs")
  end
  assert(row.tag == (row.best and row.best.tag or "-"), label .. ": tag differs")
  assert(row.value == (row.best and row.best.value or nil), label .. ": value differs")
  assert(row.total == (row.best and row.best.value and row.best.value * row.count or nil), label .. ": total differs")
end

-- Known + untrained, ties on value and soldPerDay, plus illiquid/pending branches.
local row = K:MaterialRow(PEARL, 4, { untrained = "all" })
checkRow(row, "all untrained")
assert(row.best.kind == "untrained" and (row.best.rec.o == GAUNTLETS or row.best.rec.o == 6709),
  "highest tied craft should win")
assert(math.abs(row.total - row.best.value * 4) < 1e-9)

-- No catalog crafts: vendor + AH + known only.
row = K:MaterialRow(PEARL, 4, { untrained = false })
checkRow(row, "no untrained")

-- Alt instead of Known (different kind order in candKey).
realm.recipes["Main-Realm"] = { Blacksmithing = {} }
realm.recipes["Alt-Realm"] = {
  Blacksmithing = {
    [6517] = { o = DAGGER, n = 1, r = { BRONZE, 6, FLUX, 1, PEARL, 2, GRIND, 2 }, name = "Pearl-handled Dagger" },
  },
}
row = K:MaterialRow(PEARL, 4, { untrained = "all" })
checkRow(row, "alt recipes")

-- No active candidates: the illiquid fallback tie-break must also use precomputed keys.
realm.recipes["Alt-Realm"] = nil
realm.items[PEARL].mkt = nil
realm.items[PEARL].min = nil
realm.items[PEARL].qty = 0
fi.TSM.Price = function() return nil end
row = K:MaterialRow(PEARL, 4, { untrained = "all" })
checkRow(row, "illiquid fallback")

print("ok")
