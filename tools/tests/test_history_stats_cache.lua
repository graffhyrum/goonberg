-- G2: H.Stats caches per item without changing results. Covers cache-hit parity,
-- fresh returned tables (Overview's addItem writes into stats rows), `now` changes,
-- and invalidation on Record, Merge, RecordGone, RecordShared, changed() and item fields.
local fi = dofile("tools/tests/addon.lua")
fi.load("History")
local H = fi.History
local DAY, HR, STRIDE = H.DAY, 3600, H.STRIDE
local T = 20000 * DAY + 18 * HR

local function clone(it)
  local c = {}
  for k, v in pairs(it) do if k ~= "h" then c[k] = v end end
  if it.h then
    local h = {}
    for i = 1, #it.h do h[i] = it.h[i] end
    c.h = h
  end
  return c
end

local function same(a, b, label)
  assert(a ~= nil and b ~= nil, label .. ": nil stats")
  local ka, kb = {}, {}
  for k in pairs(a) do ka[k] = true end
  for k in pairs(b) do kb[k] = true end
  for k in pairs(ka) do assert(kb[k], label .. ": missing key " .. tostring(k)) end
  for k in pairs(kb) do assert(ka[k], label .. ": extra key " .. tostring(k)) end
  for k, v in pairs(a) do
    assert(b[k] == v, label .. ": " .. tostring(k) .. " " .. tostring(v) .. " ~= " .. tostring(b[k]))
  end
end

-- A cloned item has its own history table and item table, so it never hits the
-- cache: it is the uncached reference computation.
local function check(it, now, label)
  local s = H.Stats(it, now)
  same(s, H.Stats(clone(it), now), label)
  return s
end

local function realmWithItem()
  local realm = { items = {} }
  local it = { h = {
    T - 10 * DAY, 9000, 40, 0,
    T - 8 * DAY, 10000, 35, 4,
    T - 3 * DAY, 11000, 22, 8,
    T - 2 * DAY, 12000, 20, 5,
    T - DAY, 13000, 18, 4,
    T - 6 * HR, 14000, 15, 3,
    T - 2 * HR, 15000, 12, 2,
    T - HR, 16000, 10, 3,
    T - 1200, 17000, 9, 1,
  }, mkt = 17000, min = 16800, qty = 9, cnt = 4, seen = T - 1200 }
  realm.items[42] = it
  return realm, it
end

local realm, it = realmWithItem()
local base = check(it, T, "first call")
assert(base.c7 and base.sold7 > 0 and base.soldPerDay, "fixture should measure changes and sales")

-- Cache hit: identical values, distinct table (callers cannot corrupt the cache).
local hit = H.Stats(it, T)
assert(hit ~= base, "cache hit must return a fresh table")
same(hit, base, "cache hit parity")
hit.price, hit.c7, hit.id, hit.onAH, hit.thin = -1, nil, 42, true, true
hit.c15, hit.c1, hit.c6, hit.c12, hit.c24 = nil, nil, nil, nil, nil
same(check(it, T, "after caller mutation"), base, "caller mutation must not poison the cache")

-- Now is part of the signature: ages and sales windows move with it.
local later = check(it, T + 600, "now + 600")
assert(later.age == base.age + 600, "age follows now")
assert(later.sold7 ~= base.sold7 or later.age ~= base.age, "later stats differ")
same(check(it, T, "now back to T"), base, "earlier now still cached/consistent")

-- H.Record appends a scan in place and calls changed(h).
local nextT = T + 900
assert(H.Record(realm, 42, nextT, 18000, 17900, 8, 3) == it)
local afterRecord = check(it, nextT, "after Record")
assert(afterRecord.price == 18000, "Record updated mkt")
assert(afterRecord.sold7 > 0)

-- H.Merge replaces it.h with a merged history.
local hLenBeforeMerge = #it.h
local added = H.Merge(realm, 42, {{ nextT - DAY - 60, 11500, 21 }}, { fine = true })
assert(added == 1, "Merge accepted one point")
assert(#it.h == hLenBeforeMerge + STRIDE, "Merge grew the history")
local afterMerge = check(it, nextT, "after Merge")
assert(afterMerge.age == afterRecord.age)

-- H.RecordGone goes through Record (and replaceDaily) to mark a sell-out.
assert(H.RecordGone(realm, 42, nextT + 600))
local afterGone = check(it, nextT + 600, "after RecordGone")
assert(afterGone.qty == 0, "RecordGone clears qty")

-- changed(h): mutate an older history point (not in the signature) and trigger
-- History's in-place change path via RecordShared; the stale cache must be dropped.
realm, it = realmWithItem()
local beforeEdit = check(it, T, "before in-place history edit")
local oldC24 = beforeEdit.c24
it.h[2] = 1000 -- a price 8 days ago, inside the 2*LONGEST change window
assert(H.RecordShared(realm, 42, T + 300, 17500, 17400, 11, 5))
local afterChanged = check(it, T, "after changed(h)")
assert(afterChanged.c24 ~= oldC24, "changed(h) must invalidate the cached stats")
same(H.Stats(it, T), afterChanged, "cache hit after changed(h)")

-- RecordShared itself invalidates too.
assert(H.RecordShared(realm, 42, T + 1200, 17600, 17500, 10, 4))
check(it, T, "after second RecordShared")

-- Direct item-field mutations that Stats reads also change the cache signature.
it.packT = T + 300
local afterPack = check(it, T, "after packT")
assert(afterPack.age == -300, "packT becomes the reference time")
it.imported, it.mkt, it.min, it.qty, it.cnt, it.seen = T - 2 * HR, 17600, 17500, 7, 2, T + 600
check(it, T, "after item fields")
it.imported = nil
check(it, T, "after imported cleared")

-- Overview's addItem writes id/cat/onAH/thin and clears windows on the row it gets
-- from H.Stats; that must not poison the cached stats for later callers.
local ovRealm, ovIt = realmWithItem()
ovRealm.lastScan = T - 60
fi.Pack = { Walk = function(_, _, _, own) return own end }
fi.Category = function() return "Trade Goods" end
local ov = H.Overview(ovRealm, T)
assert(#ov.rows == 1 and ov.rows[1].id == 42, "Overview built a row")
same(check(ovIt, T, "after Overview addItem"), H.Stats(clone(ovIt), T),
  "Overview row mutation must not poison the cache")

print("ok")
