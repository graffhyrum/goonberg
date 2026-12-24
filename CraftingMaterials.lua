-- Goonberg Terminal: what to do with crafting materials in your bags.
-- For each trade good or reagent you carry, compares vendoring, selling on the AH
-- (after the cut), crafting with a recipe you or an alt knows, and crafting with a
-- recipe from the bundled catalog that nobody on the realm has scanned yet.
-- Values are copper per unit of the bag material, so the four options compare.
---@type string, GoonbergTerminal
local _, FI = ...
local K = FI.Crafting

local TRADE_GOODS, REAGENT = 7, 5
local TOP_CRAFTS = 8

local catalogByMat -- itemID -> { catalog recipe, ... }
local catalogReady = false

local function catalogList()
  local data = FI.RecipeCatalog
  return data and data.list or {}
end

local function indexCatalog()
  if catalogReady then return catalogByMat end
  catalogByMat = {}
  for _, rec in ipairs(catalogList()) do
    for i = 1, #rec.r, 2 do
      local id = rec.r[i]
      local bucket = catalogByMat[id]
      if not bucket then bucket = {}; catalogByMat[id] = bucket end
      bucket[#bucket + 1] = rec
    end
  end
  catalogReady = true
  return catalogByMat
end

function K:CatalogRecipes()
  return catalogList()
end

function K:CatalogUses(itemID)
  return indexCatalog()[itemID] ~= nil
end

-- How many of `itemID` a recipe uses (0 if it doesn't).
local function usedQty(rec, itemID)
  local n = 0
  local r = rec.r
  if not r then return 0 end
  for i = 1, #r, 2 do
    if r[i] == itemID then n = n + (r[i + 1] or 0) end
  end
  return n
end
K.UsedQty = usedQty

local function soldPerDay(itemID)
  local it = FI:Item(itemID)
  if not it or not FI.History or not FI.History.Stats then return nil end
  return FI.History.Stats(it, time()).soldPerDay
end

-- NPC sell price of one item (GetItemInfo's 11th value), or nil.
function K:VendorSell(itemID)
  if not itemID or not FI.GetItemInfo then return nil end
  local p = tonumber((select(11, FI.GetItemInfo(itemID))))
  if p and p > 0 then return p end
end

-- Net AH sell of one item after the market cut. Uses Goonberg's sell price, then TSM.
-- Returns net, raw unit price, source ("TSM" or nil).
function K:AHNet(itemID)
  local unit = self:SellPrice(itemID)
  local from
  if not unit and FI.TSM and FI.TSM.Price then
    unit = FI.TSM:Price(itemID)
    if unit then from = "TSM" end
  end
  if not unit then return nil end
  return unit * (1 - self:Cut()), unit, from
end

local function bagSlots(bag)
  if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) end
  return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

local function slotItem(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if info then return info.itemID, info.stackCount or 1, info.isBound end
    return nil
  end
  if GetContainerItemInfo then
    local _, count, _, _, _, _, link, _, _, itemID, isBound = GetContainerItemInfo(bag, slot)
    if not itemID and link then itemID = FI:ItemIDFromLink(link) end
    return itemID, count or 1, isBound
  end
end

function K:IsBagMaterial(itemID)
  if not itemID then return false end
  if self:CatalogUses(itemID) then return true end
  local realm = FI:Realm()
  for _, profs in pairs(realm.recipes or {}) do
    for _, list in pairs(profs) do
      for _, rec in pairs(list) do
        if type(rec) == "table" and usedQty(rec, itemID) > 0 then return true end
      end
    end
  end
  if FI.GetItemInfoInstant then
    local classID = select(6, FI.GetItemInfoInstant(itemID))
    if classID == TRADE_GOODS or classID == REAGENT then return true end
  end
  return false
end

-- Counts of crafting materials in the bags: { [itemID] = count }
function K:BagMaterials()
  local counts = {}
  if not FI.LastBag then return counts end
  for bag = 0, FI.LastBag() do
    for slot = 1, bagSlots(bag) do
      local itemID, count, bound = slotItem(bag, slot)
      if itemID and not bound and self:IsBagMaterial(itemID) then
        counts[itemID] = (counts[itemID] or 0) + (count or 1)
      end
    end
  end
  return counts
end

-- Recipes this character or an alt on the realm has scanned.
-- Each: { rec, prof, recipeID, who, mine }
function K:KnownRecipeList()
  local out = {}
  local realm = FI:Realm()
  local me = FI:Me()
  for who, profs in pairs(realm.recipes or {}) do
    if type(profs) == "table" then
      for prof, list in pairs(profs) do
        if type(list) == "table" then
          for recipeID, rec in pairs(list) do
            if type(rec) == "table" and rec.o and rec.r then
              out[#out + 1] = { rec = rec, prof = prof, recipeID = recipeID, who = who, mine = who == me }
            end
          end
        end
      end
    end
  end
  return out
end

-- Catalog entries use English profession names. Scanned recipes use the client's
-- localized professionName, so comparisons go through this map.
local PROF_ALIAS = {
  Alchemy = "Alchemy", Alchimie = "Alchemy", Alchemie = "Alchemy", Alquimia = "Alchemy",
  ["炼金术"] = "Alchemy", ["炼金"] = "Alchemy", ["鍊金術"] = "Alchemy",
  Blacksmithing = "Blacksmithing", Schmiedekunst = "Blacksmithing", ["Herrería"] = "Blacksmithing",
  ["锻造"] = "Blacksmithing", ["鍛造"] = "Blacksmithing", Forge = "Blacksmithing",
  Enchanting = "Enchanting", Verzauberkunst = "Enchanting", Encantamiento = "Enchanting",
  ["附魔"] = "Enchanting", Enchantement = "Enchanting",
  Engineering = "Engineering", Ingenieurskunst = "Engineering", ["Ingeniería"] = "Engineering",
  ["工程学"] = "Engineering", ["工程學"] = "Engineering",
  Leatherworking = "Leatherworking", Lederverarbeitung = "Leatherworking", ["Peletería"] = "Leatherworking",
  ["制皮"] = "Leatherworking", ["製皮"] = "Leatherworking",
  Tailoring = "Tailoring", Schneiderei = "Tailoring", ["Sastrería"] = "Tailoring",
  ["裁缝"] = "Tailoring", ["裁縫"] = "Tailoring", Costura = "Tailoring",
  Mining = "Mining", Bergbau = "Mining", ["Minería"] = "Mining",
  ["采矿"] = "Mining", ["採礦"] = "Mining",
  Cooking = "Cooking", Kochkunst = "Cooking", Cocina = "Cooking",
  ["烹饪"] = "Cooking", ["烹飪"] = "Cooking",
  ["First Aid"] = "First Aid", ["Erste Hilfe"] = "First Aid", ["Primeros auxilios"] = "First Aid",
  ["急救"] = "First Aid",
}

function K:CatalogProf(name)
  if not name then return nil end
  return PROF_ALIAS[name] or name
end

local function recipeKey(prof, output)
  return (K:CatalogProf(prof) or "") .. ":" .. tostring(output)
end

local function recipeIdent(prof, rec)
  local r = rec.r or {}
  return recipeKey(prof, rec.o) .. ":" .. tostring(rec.n or 1) .. ":" .. table.concat(r, ",")
end

local function realName(name)
  return type(name) == "string" and name ~= "" and not name:match("^Item %d+$")
end

-- Ask the client to cache an item even when SavedVariables already has a name.
-- FI:ItemName returns early on a saved name and would skip the load.
local function requestItemLoad(itemID)
  if FI.RequestItemLoad then
    FI:RequestItemLoad(itemID)
  elseif FI.ItemName then
    FI:ItemName(itemID)
  end
end

-- Whether a craft output can be shown, and whether GetItemInfo has it cached.
-- Uncached but real items request a load so Materials can refresh on FI_ITEM_LOADED.
-- Returns show, loaded, displayName.
function K:ResolveOutput(itemID)
  if not itemID then return false end
  local name = FI.GetItemInfo and FI.GetItemInfo(itemID)
  if realName(name) then return true, true, name end
  if FI.GetItemInfoInstant and not FI.GetItemInfoInstant(itemID) then
    return false -- truly missing from this client, e.g. 273948
  end
  requestItemLoad(itemID)
  local it = FI:Item(itemID)
  local stored = it and it.n
  if realName(stored) then return true, false, stored end
  return true, false, nil
end

-- A real client name, not the "Item 123" placeholder used while the item is unknown.
function K:HasItemName(itemID)
  local show, loaded = self:ResolveOutput(itemID)
  return show and loaded
end

-- bindType: 0 none, 1 pickup, 2 equip, 3 use, 4 quest (GetItemInfo's 14th value)
function K:BindType(itemID)
  if not itemID or not FI.GetItemInfo then return 0 end
  return tonumber((select(14, FI.GetItemInfo(itemID)))) or 0
end

function K:IsBoP(itemID)
  local b = self:BindType(itemID)
  return b == 1 or b == 4
end

-- Same rule as Crafting.lua: last scan did not see the item listed.
local function unlisted(it, realm)
  return it and realm.lastScan and it.seen and it.seen < realm.lastScan and (it.qty or 0) == 0
end

-- Implied copper per unit of `matID` if you craft `rec` and sell the output.
-- Other reagents are costed at ReagentPrice; the bag material itself is not charged.
-- BoP outputs and unlisted / no-sales outputs are not valued as AH sales.
-- Returns value, detail table (complete, otherCost, net, soldPerDay, missing, used).
function K:CraftValue(rec, matID)
  local used = usedQty(rec, matID)
  if used <= 0 then return nil end
  local other, missing = 0, 0
  local others = {}
  for i = 1, #rec.r, 2 do
    local id, qty = rec.r[i], rec.r[i + 1]
    if id ~= matID then
      local p, src, t, how = self:ReagentPrice(id, qty)
      others[#others + 1] = { id = id, qty = qty, price = p, src = src, t = t, how = how }
      if p then other = other + p * qty else missing = missing + 1 end
    end
  end
  local made = rec.n or 1
  local realm = FI:Realm()
  local it = FI:Item(rec.o)
  local spd = soldPerDay(rec.o)
  local _, loaded = self:ResolveOutput(rec.o)
  -- bindType is only known once GetItemInfo has cached the item
  local bop = loaded and self:IsBoP(rec.o)
  local listedOut = unlisted(it, realm)
  local noSales = it and (it.qty or 0) == 0 and spd == 0
  local illiquid = (not bop) and (listedOut or noSales)
  local pending = not loaded
  local net, unit, from
  if pending then
    -- bind and sell price are unknown until the item loads: do not AH-value it
    net, unit, from = nil, nil, nil
  elseif bop or illiquid then
    -- never AH/TSM: BoP cannot be sold, and an unlisted stale price is not a sale
    unit = self:VendorSell(rec.o)
    if unit then net, from = unit, "vendor" end
  else
    net, unit, from = self:AHNet(rec.o)
  end
  local detail = {
    used = used, otherCost = other, missing = missing, reagents = others,
    net = net and net * made or nil, unit = unit, sellFrom = from,
    soldPerDay = spd, output = rec.o, made = made,
    bop = bop or nil, unlisted = listedOut or nil, noSales = noSales or nil,
    illiquid = illiquid or nil, pending = pending or nil,
  }
  detail.complete = missing == 0 and detail.net ~= nil
  if not detail.complete then return nil, detail end
  return (detail.net - other) / used, detail
end

local function tagOf(kind, prof)
  if kind == "untrained" then return "Untrained · " .. (prof or "?") end
  if kind == "known" then return "Known" end
  if kind == "alt" then return "Alt" end
  if kind == "ah" then return "AH" end
  return "Vendor"
end

local function activeCand(c)
  return c and c.complete and c.value and not c.illiquid
end

local function consider(best, cand)
  if not activeCand(cand) then return best end
  if not best then return cand end
  if cand.value > best.value then return cand end
  if cand.value == best.value then
    -- prefer the more liquid option when values tie
    local a, b = cand.soldPerDay or -1, best.soldPerDay or -1
    if a > b then return cand end
  end
  return best
end

-- One bag material: best action plus the ranked candidate list.
-- opts.untrained: "mine" (default) or "all"
-- opts.bags: optional { [itemID] = count } instead of scanning bags
function K:MaterialRow(itemID, count, opts)
  opts = opts or {}
  local untrainedAll = opts.untrained == "all"
  local myProfs = {}
  for _, p in ipairs(self:Professions()) do myProfs[self:CatalogProf(p)] = true end
  local haveMine = next(myProfs) ~= nil

  local cands = {}
  local vendor = self:VendorSell(itemID)
  if vendor then
    cands[#cands + 1] = {
      kind = "vendor", tag = "Vendor", value = vendor, complete = true,
      soldPerDay = soldPerDay(itemID), name = "Vendor",
    }
  end
  local net, unit, from = self:AHNet(itemID)
  if net then
    cands[#cands + 1] = {
      kind = "ah", tag = "AH", value = net, complete = true, unit = unit, sellFrom = from,
      soldPerDay = soldPerDay(itemID), name = "AH Direct",
    }
  end

  local covered = {} -- profession:output already represented by a known/alt recipe
  local seenIdent = {} -- same recipe on this character and an alt: keep one, prefer Known
  local known = self:KnownRecipeList()
  table.sort(known, function(a, b)
    if a.mine ~= b.mine then return a.mine end
    return (a.who or "") < (b.who or "")
  end)
  for _, k in ipairs(known) do
    local used = usedQty(k.rec, itemID)
    if used > 0 then
      local ident = recipeIdent(k.prof, k.rec)
      if not seenIdent[ident] then
        seenIdent[ident] = true
        local show, loaded, display = self:ResolveOutput(k.rec.o)
        if show and (loaded or display) then
          local value, detail = self:CraftValue(k.rec, itemID)
          local kind = k.mine and "known" or "alt"
          covered[recipeKey(k.prof, k.rec.o)] = true
          cands[#cands + 1] = {
            kind = kind, tag = tagOf(kind, k.prof), value = value, complete = detail.complete,
            soldPerDay = detail.soldPerDay, name = display or FI:ItemName(k.rec.o), rec = k.rec, prof = k.prof,
            recipeID = k.recipeID, who = k.who, detail = detail,
            illiquid = detail.illiquid or detail.pending, unlisted = detail.unlisted, noSales = detail.noSales,
            bop = detail.bop, pending = detail.pending,
          }
        end
      end
    end
  end

  local catalog = indexCatalog()[itemID] or {}
  for _, rec in ipairs(catalog) do
    if not covered[recipeKey(rec.p, rec.o)] then
      local allow = untrainedAll or not haveMine or myProfs[rec.p]
      local show, loaded, display = self:ResolveOutput(rec.o)
      if allow and show and (loaded or display) then
        local value, detail = self:CraftValue(rec, itemID)
        cands[#cands + 1] = {
          kind = "untrained", tag = tagOf("untrained", rec.p), value = value,
          complete = detail.complete, soldPerDay = detail.soldPerDay,
          name = display or FI:ItemName(rec.o), rec = rec, prof = rec.p, detail = detail,
          illiquid = detail.illiquid or detail.pending, unlisted = detail.unlisted, noSales = detail.noSales,
          bop = detail.bop, pending = detail.pending,
        }
      end
    end
  end

  table.sort(cands, function(a, b)
    local aa, ba = activeCand(a), activeCand(b)
    if aa ~= ba then return aa end
    local av, bv = a.complete and a.value, b.complete and b.value
    if av and bv and av ~= bv then return av > bv end
    if av and not bv then return true end
    if bv and not av then return false end
    return (a.soldPerDay or 0) > (b.soldPerDay or 0)
  end)

  local best
  for _, c in ipairs(cands) do best = consider(best, c) end
  -- no active listed option: an illiquid craft may still be the least-bad pick
  if not best then
    for _, c in ipairs(cands) do
      if c.complete and c.value and (not best or c.value > best.value) then best = c end
    end
  end

  -- keep Vendor, AH, then the top crafts
  local shown, crafts = {}, 0
  for _, c in ipairs(cands) do
    if c.kind == "vendor" or c.kind == "ah" then
      shown[#shown + 1] = c
    elseif crafts < TOP_CRAFTS then
      shown[#shown + 1] = c
      crafts = crafts + 1
    end
  end

  count = count or 0
  local row = {
    id = itemID, name = FI:ItemName(itemID), count = count,
    best = best, tag = best and best.tag or "-",
    value = best and best.value or nil,
    total = best and best.value and (best.value * count) or nil,
    soldPerDay = best and best.soldPerDay or soldPerDay(itemID),
    candidates = shown, allCandidates = cands,
  }
  return row
end

function K:MaterialRows(opts)
  opts = opts or {}
  local bags = opts.bags or self:BagMaterials()
  local rows = {}
  for id, count in pairs(bags) do
    if count and count > 0 then rows[#rows + 1] = self:MaterialRow(id, count, opts) end
  end
  table.sort(rows, function(a, b) return (a.name or "") < (b.name or "") end)
  return rows
end
