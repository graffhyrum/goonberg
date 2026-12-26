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
local instantClass = {} -- itemID -> classID once GetItemInfoInstant has answered
local instantKnown = {} -- itemID -> true once GetItemInfoInstant has seen the item
local matWatch = {} -- itemIDs whose FI_ITEM_LOADED should refresh Materials
local lastVendor, lastBind, lastName = {}, {}, {}
local secret = issecretvalue or function() return false end

local MAT_DEBUG_MAX = 30
K.matDebug = K.matDebug or { ticks = {}, lastBags = nil, lastNames = nil, lastDisplay = nil }

local function catalogList()
  local data = FI.RecipeCatalog
  return data and data.list or {}
end

local function indexCatalog()
  if catalogReady then return catalogByMat end
  catalogByMat = {}
  for _, rec in ipairs(catalogList()) do
    local r = rec.r
    if r then
      for i = 1, #r, 2 do
        local id = r[i]
        if id then
          local bucket = catalogByMat[id]
          if not bucket then bucket = {}; catalogByMat[id] = bucket end
          bucket[#bucket + 1] = rec
        end
      end
    end
  end
  catalogReady = true
  return catalogByMat
end

function K:CatalogRecipes()
  return catalogList()
end

function K:CatalogUses(itemID)
  return itemID and indexCatalog()[itemID] ~= nil
end

-- How many of `itemID` a recipe uses (0 if it doesn't).
local function usedQty(rec, itemID)
  local n = 0
  local r = rec and rec.r
  if not r then return 0 end
  for i = 1, #r, 2 do
    if r[i] == itemID then n = n + (r[i + 1] or 0) end
  end
  return n
end
K.UsedQty = usedQty

local function itemData(itemID)
  if not itemID then return nil end
  if FI.Item then return FI:Item(itemID) end
  local realm = FI.Realm and FI:Realm()
  return realm and realm.items and realm.items[itemID] or nil
end

local function realmData()
  if FI.Realm then return FI:Realm() end
  return nil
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

-- rec.s is the spell ID. Required skill rank lives in rec.k (nil/0 = unknown).
function K:ReqSkill(rec)
  local k = rec and tonumber(rec.k)
  if k and k > 0 then return k end
  return nil
end

local function skillCall(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c, d, e, f, g = pcall(fn, ...)
  if not ok then return nil end
  return a, b, c, d, e, f, g
end

-- Current skill rank per catalog profession. Cached until InvalidateProfessionSkills.
function K:ProfessionSkills()
  if self._skillCache then return self._skillCache end
  local ranks = {}
  local n = skillCall(GetNumSkillLines)
  if type(n) == "number" then
    for i = 1, n do
      local name, header, _, rank, _, modifier = skillCall(GetSkillLineInfo, i)
      if name and not header then
        local canon = self:CatalogProf(name)
        local cur = tonumber(rank)
        if canon and cur then
          ranks[canon] = cur + (tonumber(modifier) or 0)
        end
      end
    end
  end
  if not next(ranks) then
    local p1, p2, _, _, cooking, firstAid = skillCall(GetProfessions)
    -- pairs, not ipairs: a missing second profession leaves a nil hole.
    for _, idx in pairs({ p1, p2, cooking, firstAid }) do
      if idx then
        local name, _, rank, _, _, _, _, modifier = skillCall(GetProfessionInfo, idx)
        local canon = self:CatalogProf(name)
        local cur = tonumber(rank)
        if canon and cur then
          ranks[canon] = cur + (tonumber(modifier) or 0)
        end
      end
    end
  end
  self._skillCache = ranks
  return ranks
end

function K:InvalidateProfessionSkills()
  self._skillCache = nil
end

-- trainable / soon / far / other. Missing ranks never error.
function K:TrainTier(reqSkill, mySkill, hasProf)
  reqSkill = tonumber(reqSkill)
  if not reqSkill or reqSkill <= 0 then reqSkill = nil end
  mySkill = tonumber(mySkill)
  if mySkill == nil then
    return hasProf and "unknown" or "other"
  end
  if not reqSkill then return "unknown" end
  if mySkill >= reqSkill then return "trainable" end
  if (reqSkill - mySkill) <= 35 then return "soon" end
  return "far"
end

function K:UntrainedSkillText(prof, reqSkill, mySkill, tier)
  prof = prof or "?"
  reqSkill = tonumber(reqSkill)
  mySkill = tonumber(mySkill)
  if not reqSkill or reqSkill <= 0 then
    return "Untrained · " .. prof
  end
  if tier == "trainable" then
    return ("%s %d · ready"):format(prof, reqSkill)
  end
  if (tier == "soon" or tier == "far") and mySkill then
    return ("%s %d (+%d)"):format(prof, reqSkill, math.max(0, reqSkill - mySkill))
  end
  return ("%s %d"):format(prof, reqSkill)
end

-- Acquisition source encoding (see tools/build_recipes.py): ~-joined segments
-- t<N> trainer, v<N>: side|npc|zone|flags|price, c: amount|currency,
-- q<N>: name|side|zone|level, d<N>: npc|zone|chance, o<N>: name|item,
-- p<N>: zone|seen, w: min|max. "?" (or nil) means not recorded.
local SOURCE_ORDER = { t = 1, v = 2, c = 3, q = 4, d = 5, o = 6, p = 7, w = 8 }
local SIDE_NAME = { a = "Alliance", h = "Horde" }

local function splitPlain(s, sep)
  local out = {}
  if type(s) ~= "string" or s == "" then return out end
  local start = 1
  while true do
    local i = s:find(sep, start, true)
    if not i then out[#out + 1] = s:sub(start); break end
    out[#out + 1] = s:sub(start, i - 1)
    start = i + #sep
  end
  return out
end

function K:ParseRecipeSource(u)
  if type(u) ~= "string" or u == "" or u == "?" then return {} end
  local segs = {}
  for _, part in ipairs(splitPlain(u, "~")) do
    local kind, digits, body = part:match("^([a-z])(%d*):(.*)$")
    if kind and SOURCE_ORDER[kind] then
      local seg = { kind = kind, count = tonumber(digits) or 0, entries = {} }
      for _, item in ipairs(splitPlain(body, ";")) do
        seg.entries[#seg.entries + 1] = splitPlain(item, "|")
      end
      segs[#segs + 1] = seg
    else
      local n = part:match("^t(%d*)$")
      if n then segs[#segs + 1] = { kind = "t", count = tonumber(n) or 0, entries = {} } end
    end
  end
  table.sort(segs, function(a, b)
    return (SOURCE_ORDER[a.kind] or 9) < (SOURCE_ORDER[b.kind] or 9)
  end)
  return segs
end

function K:PlayerFaction()
  if type(UnitFactionGroup) ~= "function" then return nil end
  local ok, faction = pcall(UnitFactionGroup, "player")
  if not ok or type(faction) ~= "string" then return nil end
  local low = faction:lower()
  if low:find("alliance", 1, true) then return "a" end
  if low:find("horde", 1, true) then return "h" end
  return nil
end

local function vendorFromFields(f)
  return {
    side = f[1] or "",
    npc = f[2] or "",
    zone = f[3] or "",
    limited = (f[4] or ""):find("L", 1, true) ~= nil,
    price = tonumber(f[5]),
  }
end

local function relevantBySide(entries, faction, sideOf)
  local same, shared, other = {}, {}, {}
  for _, e in ipairs(entries) do
    local side = sideOf(e)
    if side == "b" or side == "" then shared[#shared + 1] = e
    elseif faction and side == faction then same[#same + 1] = e
    else other[#other + 1] = e end
  end
  local out, excluded = {}, 0
  if faction then
    for _, e in ipairs(same) do out[#out + 1] = e end
    for _, e in ipairs(shared) do out[#out + 1] = e end
    if #out == 0 then
      -- Nothing for this faction: fall back to whatever entries exist.
      for _, e in ipairs(other) do out[#out + 1] = e end
    else
      excluded = #other
    end
  else
    -- Neutral or unknown faction: shared entries first, then all others.
    for _, e in ipairs(shared) do out[#out + 1] = e end
    for _, e in ipairs(same) do out[#out + 1] = e end
    for _, e in ipairs(other) do out[#out + 1] = e end
  end
  return out, excluded
end

local function relevantVendors(entries, faction)
  local rel, excluded = relevantBySide(entries, faction, function(f) return f[1] or "" end)
  local out = {}
  for _, f in ipairs(rel) do out[#out + 1] = vendorFromFields(f) end
  return out, excluded
end

local function relevantQuests(entries, faction)
  return relevantBySide(entries, faction, function(q) return q[2] or "" end)
end

local function copperText(n)
  n = tonumber(n)
  if not n or n <= 0 then return nil end
  local g = math.floor(n / 10000)
  local s = math.floor((n % 10000) / 100)
  local c = n % 100
  if g > 0 then return ("%dg%ds"):format(g, s) end
  if s > 0 then return ("%ds"):format(s) end
  return ("%dc"):format(c)
end

local function costText(entry)
  local amount, currency = entry[1] or "", entry[2] or ""
  if currency == "copper" then return copperText(amount) or (amount .. "c") end
  if currency == "" then return amount end
  return (amount ~= "" and (amount .. " ") or "") .. currency
end

local function vendorName(v, withSide)
  local name = v.npc ~= "" and v.npc or (v.zone ~= "" and v.zone or "Vendor")
  local zone = v.zone ~= "" and v.zone ~= name and (" (" .. v.zone .. ")") or ""
  local side = withSide and SIDE_NAME[v.side] and (" [" .. SIDE_NAME[v.side]:sub(1, 1) .. "]") or ""
  return name .. zone .. side
end

local function moreSuffix(extra)
  return extra and extra > 0 and (" +" .. extra) or ""
end

local function sourceSummary(seg, faction)
  local e = seg.entries
  if seg.kind == "t" then return "Trainer" end
  if seg.kind == "v" then
    local rel, excluded = relevantVendors(e, faction)
    if #rel == 0 then return "Vendor" end
    local extra = (#rel - 1) + math.max(0, (seg.count or #e) - #e) + excluded
    return "Vendor: " .. vendorName(rel[1]) .. moreSuffix(extra)
  end
  if seg.kind == "c" and #e > 0 then return "Cost: " .. costText(e[1]) end
  if seg.kind == "q" and #e > 0 then
    local rel, excluded = relevantQuests(e, faction)
    local q = rel[1]
    local side = SIDE_NAME[q[2]] and (" (" .. SIDE_NAME[q[2]] .. ")") or ""
    local extra = (#rel - 1) + math.max(0, (seg.count or #e) - #e) + excluded
    return "Quest: " .. (q[1] or "") .. side .. moreSuffix(extra)
  end
  if seg.kind == "d" and #e > 0 then
    local zone = e[1][2] and e[1][2] ~= "" and (" (" .. e[1][2] .. ")") or ""
    return "Drop: " .. (e[1][1] or "") .. zone .. moreSuffix((seg.count or #e) - 1)
  end
  if seg.kind == "o" and #e > 0 then
    return "Loot: " .. (e[1][1] or "") .. moreSuffix((seg.count or #e) - 1)
  end
  if seg.kind == "p" and #e > 0 then
    return "Found: " .. (e[1][1] or "") .. moreSuffix((seg.count or #e) - 1)
  end
  if seg.kind == "w" and #e > 0 then
    return ("World drop: levels %s-%s"):format(e[1][1] or "?", e[1][2] or "?")
  end
  return nil
end

-- `faction` is "a"/"h", nil to detect, or false/"?" for unknown.
function K:RecipeSourceSummary(u, faction)
  local segs = self:ParseRecipeSource(u)
  if #segs == 0 then return "Unknown source" end
  if faction == nil then faction = self:PlayerFaction() end
  if faction == false or faction == "?" then faction = nil end
  local primary
  for _, seg in ipairs(segs) do
    if seg.kind ~= "c" then primary = seg; break end
  end
  return sourceSummary(primary or segs[1], faction) or "Unknown source"
end

function K:RecipeSourceDetail(u, faction)
  local segs = self:ParseRecipeSource(u)
  if #segs == 0 then return { "Source not recorded" } end
  if faction == nil then faction = self:PlayerFaction() end
  if faction == false or faction == "?" then faction = nil end
  local lines = {}
  for _, seg in ipairs(segs) do
    local e = seg.entries
    if seg.kind == "t" then
      lines[#lines + 1] = seg.count > 1 and ("Trainer (%d trainers)"):format(seg.count) or "Trainer"
    elseif seg.kind == "v" then
      local rel, excluded = relevantVendors(e, faction)
      lines[#lines + 1] = "Vendors" .. (seg.count > 0 and (" (" .. seg.count .. ")") or "")
      for _, v in ipairs(rel) do
        local extra = (v.limited and " · limited stock" or "")
          .. (v.price and (" · " .. (copperText(v.price) or (v.price .. "c"))) or "")
        lines[#lines + 1] = "  " .. vendorName(v, true) .. extra
      end
      local hidden = math.max(0, (seg.count or #e) - #e) + excluded
      if hidden > 0 then lines[#lines + 1] = ("  +%d more vendors"):format(hidden) end
    elseif seg.kind == "c" and #e > 0 then
      lines[#lines + 1] = "Cost: " .. costText(e[1])
    elseif seg.kind == "q" then
      local rel, excluded = relevantQuests(e, faction)
      lines[#lines + 1] = "Quests"
      for _, q in ipairs(rel) do
        local side = SIDE_NAME[q[2]] and (" " .. SIDE_NAME[q[2]]) or ""
        local zone = q[3] and q[3] ~= "" and (" · " .. q[3]) or ""
        local lvl = q[4] and q[4] ~= "" and (" · level " .. q[4]) or ""
        lines[#lines + 1] = "  " .. (q[1] or "") .. side .. zone .. lvl
      end
      local hidden = math.max(0, (seg.count or #e) - #e) + excluded
      if hidden > 0 then lines[#lines + 1] = ("  +%d more quests"):format(hidden) end
    elseif seg.kind == "d" then
      lines[#lines + 1] = "Drops" .. (seg.count > 0 and (" (" .. seg.count .. ")") or "")
      for _, d in ipairs(e) do
        local zone = d[2] and d[2] ~= "" and (" (" .. d[2] .. ")") or ""
        local chance = d[3] and d[3] ~= "" and (" · " .. d[3] .. "%") or ""
        lines[#lines + 1] = "  " .. (d[1] or "") .. zone .. chance
      end
      if (seg.count or #e) > #e then lines[#lines + 1] = ("  +%d more drop sources"):format((seg.count or #e) - #e) end
    elseif seg.kind == "o" then
      lines[#lines + 1] = "Loot objects"
      for _, o in ipairs(e) do lines[#lines + 1] = "  " .. (o[1] or "") end
      if (seg.count or #e) > #e then lines[#lines + 1] = ("  +%d more objects"):format((seg.count or #e) - #e) end
    elseif seg.kind == "p" then
      local zones = {}
      for _, p in ipairs(e) do
        zones[#zones + 1] = (p[1] or "") .. (p[2] and p[2] ~= "" and (" (" .. p[2] .. ")") or "")
      end
      lines[#lines + 1] = "Found in: " .. table.concat(zones, ", ")
    elseif seg.kind == "w" and #e > 0 then
      lines[#lines + 1] = ("World drop: levels %s-%s"):format(e[1][1] or "?", e[1][2] or "?")
    end
  end
  return lines
end

local function recipeKey(prof, output)
  return (K:CatalogProf(prof) or "") .. ":" .. tostring(output)
end

local function recipeIdent(prof, rec)
  local r = rec and rec.r or {}
  return recipeKey(prof, rec and rec.o) .. ":" .. tostring(rec and rec.n or 1) .. ":" .. table.concat(r, ",")
end

local function realName(name)
  return type(name) == "string" and name ~= "" and not name:match("^Item %d+$")
end

-- Ask the client to cache an item even when SavedVariables already has a name.
-- FI:ItemName returns early on a saved name and would skip the load.
local function requestItemLoad(itemID)
  if not itemID then return end
  matWatch[itemID] = true
  if FI.RequestItemLoad then
    FI:RequestItemLoad(itemID)
  elseif FI.ItemName then
    FI:ItemName(itemID)
  end
end

function K:WatchMaterialItem(itemID)
  if itemID then matWatch[itemID] = true end
end

function K:MaterialsCareAbout(itemID)
  if not itemID then return true end
  if not next(matWatch) then return true end
  return matWatch[itemID] == true
end

local function getItemInfo(itemID)
  if not itemID or not FI.GetItemInfo then return nil end
  return FI.GetItemInfo(itemID)
end

local function liveName(itemID)
  local name = getItemInfo(itemID)
  if realName(name) then
    lastName[itemID] = name
    return name, true
  end
  if lastName[itemID] then return lastName[itemID], true end
  return name, false
end

-- NPC sell price of one item (GetItemInfo's 11th value), or nil.
function K:VendorSell(itemID)
  if not itemID or not FI.GetItemInfo then return lastVendor[itemID] end
  local p = tonumber((select(11, FI.GetItemInfo(itemID))))
  if p and p > 0 then
    lastVendor[itemID] = p
    return p
  end
  return lastVendor[itemID]
end

-- Net AH sell of one item after the market cut. Uses Goonberg's sell price, then TSM.
-- Returns net, raw unit price, source ("TSM" or nil).
function K:AHNet(itemID)
  if not itemID or not self.SellPrice then return nil end
  local unit = self:SellPrice(itemID)
  local from
  if not unit and FI.TSM and FI.TSM.Price then
    unit = FI.TSM:Price(itemID)
    if unit then from = "TSM" end
  end
  if not unit then return nil end
  local cut = self.Cut and self:Cut() or 0
  return unit * (1 - cut), unit, from
end

local function bagSlots(bag)
  if C_Container and C_Container.GetContainerNumSlots then
    return C_Container.GetContainerNumSlots(bag) or 0
  end
  return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

local function slotItem(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info then return nil end
    local itemID, count, bound = info.itemID, info.stackCount, info.isBound
    if secret(itemID) or not itemID then
      local link = info.hyperlink
      if type(link) == "string" and not secret(link) and FI.ItemIDFromLink then
        itemID = FI:ItemIDFromLink(link)
      else
        return nil
      end
    end
    if secret(count) then count = 1 end
    if secret(bound) then bound = false end
    return itemID, count or 1, bound
  end
  if GetContainerItemInfo then
    local _, count, _, _, _, _, link, _, _, itemID, isBound = GetContainerItemInfo(bag, slot)
    if secret(itemID) then itemID = nil end
    if not itemID and type(link) == "string" and not secret(link) and FI.ItemIDFromLink then
      itemID = FI:ItemIDFromLink(link)
    end
    if secret(count) then count = 1 end
    if secret(isBound) then isBound = false end
    return itemID, count or 1, isBound
  end
end

local function classOf(itemID)
  local cached = instantClass[itemID]
  if cached ~= nil then return cached ~= false and cached or nil end
  if not FI.GetItemInfoInstant then return nil end
  local instant = FI.GetItemInfoInstant(itemID)
  if instant then instantKnown[itemID] = true end
  local classID = select(6, FI.GetItemInfoInstant(itemID))
  if classID then instantClass[itemID] = classID end
  return classID
end

local function itemExists(itemID)
  if instantKnown[itemID] then return true end
  if not FI.GetItemInfoInstant then return true end
  local instant = FI.GetItemInfoInstant(itemID)
  if instant then
    instantKnown[itemID] = true
    return true
  end
  return false
end

-- Recipes this character or an alt on the realm has scanned.
-- Each: { rec, prof, recipeID, who, mine }
function K:KnownRecipeList()
  local out = {}
  local realm = realmData()
  local me = FI.Me and FI:Me()
  local recipes = realm and realm.recipes
  if type(recipes) ~= "table" then return out end
  for who, profs in pairs(recipes) do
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

local function sortKnown(list)
  table.sort(list, function(a, b)
    if a.mine ~= b.mine then return a.mine end
    local aw, bw = a.who or "", b.who or ""
    if aw ~= bw then return aw < bw end
    return tostring(a.recipeID or "") < tostring(b.recipeID or "")
  end)
  return list
end

-- One scan of known recipes, bucketed by reagent. Rebuilt once per Materials pass.
function K:IndexKnownRecipes()
  local byMat, byOut = {}, {}
  local list = sortKnown(self:KnownRecipeList())
  for _, k in ipairs(list) do
    local seen = {}
    local r = k.rec.r
    for i = 1, #r, 2 do
      local id = r[i]
      if id and not seen[id] then
        seen[id] = true
        local bucket = byMat[id]
        if not bucket then bucket = {}; byMat[id] = bucket end
        bucket[#bucket + 1] = k
      end
    end
    if k.rec.o then byOut[k.rec.o] = true end
  end
  self._knownByMat, self._knownOut = byMat, byOut
  return byMat, byOut
end

function K:IsBagMaterial(itemID)
  if not itemID then return false end
  if self:CatalogUses(itemID) then return true end
  local known = self._knownByMat
  if not known then known = self:IndexKnownRecipes() end
  if known[itemID] then return true end
  local classID = classOf(itemID)
  if classID == TRADE_GOODS or classID == REAGENT then return true end
  return false
end

-- Counts of crafting materials in the bags: { [itemID] = count }
function K:BagMaterials()
  local counts = {}
  self:IndexKnownRecipes()
  if not FI.LastBag then return counts end
  local last = FI.LastBag() or 0
  for bag = 0, last do
    for slot = 1, bagSlots(bag) do
      local itemID, count, bound = slotItem(bag, slot)
      if itemID and not bound and self:IsBagMaterial(itemID) then
        counts[itemID] = (counts[itemID] or 0) + (count or 1)
        matWatch[itemID] = true
      end
    end
  end
  return counts
end

local function soldPerDay(itemID, ctx)
  if ctx and ctx.sold[itemID] ~= nil then
    local v = ctx.sold[itemID]
    return v ~= false and v or nil
  end
  local it = itemData(itemID)
  local spd
  if it and FI.History and FI.History.Stats then
    local now = ctx and ctx.now or time()
    local stats = FI.History.Stats(it, now)
    spd = stats and stats.soldPerDay
  end
  if ctx then ctx.sold[itemID] = spd == nil and false or spd end
  return spd
end

local function cachedVendor(self, itemID, ctx)
  if ctx and ctx.vendor[itemID] ~= nil then
    local v = ctx.vendor[itemID]
    return v ~= false and v or nil
  end
  local p = self:VendorSell(itemID)
  if ctx then ctx.vendor[itemID] = p == nil and false or p end
  return p
end

local function cachedAH(self, itemID, ctx)
  if ctx and ctx.ah[itemID] ~= nil then
    local v = ctx.ah[itemID]
    if v == false then return nil end
    return v[1], v[2], v[3]
  end
  local net, unit, from = self:AHNet(itemID)
  if ctx then ctx.ah[itemID] = net and { net, unit, from } or false end
  return net, unit, from
end

local function cachedReagent(self, itemID, qty, ctx)
  local key = tostring(itemID) .. ":" .. tostring(qty or 1)
  if ctx and ctx.reagent[key] ~= nil then
    local v = ctx.reagent[key]
    if v == false then return nil end
    return v[1], v[2], v[3], v[4]
  end
  if not self.ReagentPrice then return nil end
  local p, src, t, how = self:ReagentPrice(itemID, qty)
  if ctx then ctx.reagent[key] = p and { p, src, t, how } or false end
  return p, src, t, how
end

-- Whether a craft output can be shown, and whether GetItemInfo has it cached.
-- Uncached but real items request a load so Materials can refresh on FI_ITEM_LOADED.
-- Returns show, loaded, displayName.
function K:ResolveOutput(itemID, ctx)
  if not itemID then return false end
  if ctx and ctx.resolve[itemID] then
    local r = ctx.resolve[itemID]
    return r[1], r[2], r[3]
  end
  local name, loaded = liveName(itemID)
  local show, display
  if loaded then
    show, display = true, name
  elseif not itemExists(itemID) then
    show, loaded, display = false, false, nil
  else
    requestItemLoad(itemID)
    local it = itemData(itemID)
    local stored = it and it.n
    if realName(stored) then
      show, loaded, display = true, false, stored
    else
      show, loaded, display = true, false, nil
    end
  end
  if ctx then ctx.resolve[itemID] = { show, loaded, display } end
  return show, loaded, display
end

-- A real client name, not the "Item 123" placeholder used while the item is unknown.
function K:HasItemName(itemID)
  local show, loaded = self:ResolveOutput(itemID)
  return show and loaded
end

-- bindType: 0 none, 1 pickup, 2 equip, 3 use, 4 quest (GetItemInfo's 14th value)
function K:BindType(itemID)
  if not itemID or not FI.GetItemInfo then return lastBind[itemID] or 0 end
  local b = tonumber((select(14, FI.GetItemInfo(itemID))))
  if b then
    lastBind[itemID] = b
    return b
  end
  return lastBind[itemID] or 0
end

function K:IsBoP(itemID, ctx)
  if ctx and ctx.bop[itemID] ~= nil then return ctx.bop[itemID] end
  local b = self:BindType(itemID)
  local bop = b == 1 or b == 4
  if ctx then ctx.bop[itemID] = bop end
  return bop
end

-- Same rule as Crafting.lua: last scan did not see the item listed.
local function unlisted(it, realm)
  return it and realm and realm.lastScan and it.seen and it.seen < realm.lastScan and (it.qty or 0) == 0
end

function K:MaterialPass(opts)
  opts = opts or {}
  local myProfs = {}
  if self.Professions then
    for _, p in ipairs(self:Professions() or {}) do
      local canon = self:CatalogProf(p)
      if canon then myProfs[canon] = true end
    end
  end
  local skills = self:ProfessionSkills()
  for prof in pairs(skills) do myProfs[prof] = true end
  local knownByMat, knownOut = self:IndexKnownRecipes()
  local showUntrained = opts.showUntrained
  if showUntrained == nil then showUntrained = true end
  return {
    now = time(),
    opts = opts,
    myProfs = myProfs,
    haveMine = next(myProfs) ~= nil,
    untrainedAll = opts.untrained == "all",
    showUntrained = showUntrained and true or false,
    skills = skills,
    faction = self:PlayerFaction(),
    knownByMat = knownByMat,
    knownOut = knownOut,
    sold = {}, vendor = {}, ah = {}, reagent = {}, resolve = {}, bop = {},
  }
end

-- Implied copper per unit of `matID` if you craft `rec` and sell the output.
-- Other reagents are costed at ReagentPrice; the bag material itself is not charged.
-- BoP outputs and unlisted / no-sales outputs are not valued as AH sales.
-- Returns value, detail table (complete, otherCost, net, soldPerDay, missing, used).
function K:CraftValue(rec, matID, ctx)
  local used = usedQty(rec, matID)
  local detail = {
    used = used, otherCost = 0, missing = 0, reagents = {},
    complete = false, output = rec and rec.o, made = rec and rec.n or 1,
  }
  if not rec or used <= 0 then return nil, detail end
  local other, missing = 0, 0
  local others = {}
  local r = rec.r or {}
  for i = 1, #r, 2 do
    local id, qty = r[i], r[i + 1]
    if id and id ~= matID then
      local p, src, t, how = cachedReagent(self, id, qty, ctx)
      others[#others + 1] = { id = id, qty = qty, price = p, src = src, t = t, how = how }
      if p then other = other + p * qty else missing = missing + 1 end
      matWatch[id] = true
    end
  end
  local made = rec.n or 1
  local realm = realmData()
  local it = itemData(rec.o)
  local spd = soldPerDay(rec.o, ctx)
  local _, loaded = self:ResolveOutput(rec.o, ctx)
  -- bindType is only known once GetItemInfo has cached the item
  local bop = loaded and self:IsBoP(rec.o, ctx)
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
    unit = cachedVendor(self, rec.o, ctx)
    if unit then net, from = unit, "vendor" end
  else
    net, unit, from = cachedAH(self, rec.o, ctx)
  end
  detail.used, detail.otherCost, detail.missing, detail.reagents = used, other, missing, others
  detail.net = net and net * made or nil
  detail.unit, detail.sellFrom, detail.soldPerDay = unit, from, spd
  detail.output, detail.made = rec.o, made
  detail.bop = bop or nil
  detail.unlisted = listedOut or nil
  detail.noSales = noSales or nil
  detail.illiquid = illiquid or nil
  detail.pending = pending or nil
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

local KIND_ORDER = { vendor = 1, ah = 2, known = 3, alt = 4, untrained = 5 }

local function candKey(c)
  return table.concat({
    tostring(KIND_ORDER[c.kind] or 9),
    tostring(c.rec and c.rec.o or 0),
    tostring(c.recipeID or ""),
    c.name or "",
    c.prof or "",
  }, ":")
end

-- `keys` holds one precomputed candKey per candidate, so sorting never rebuilds
-- strings in the comparator. Kept outside the candidate tables: they are returned
-- to callers as row.allCandidates / row.candidates.
local function candBefore(a, b, keys)
  local aa, ba = activeCand(a), activeCand(b)
  if aa ~= ba then return aa end
  local av, bv = a.complete and a.value, b.complete and b.value
  if av and bv and av ~= bv then return av > bv end
  if av and not bv then return true end
  if bv and not av then return false end
  local as, bs = a.soldPerDay or 0, b.soldPerDay or 0
  if as ~= bs then return as > bs end
  return keys[a] < keys[b]
end

local function consider(best, cand, keys)
  if not activeCand(cand) then return best end
  if not best then return cand end
  if candBefore(cand, best, keys) then return cand end
  return best
end

local function candName(display, itemID)
  if realName(display) then return display end
  if itemID and FI.ItemName then
    local n = FI:ItemName(itemID)
    if realName(n) then return n end
  end
  return display
end

-- One bag material: best action plus the ranked candidate list.
-- opts.untrained: "mine" (default) or "all"
-- opts.bags: optional { [itemID] = count } instead of scanning bags
-- opts.ctx: scratch cache from MaterialPass
function K:MaterialRow(itemID, count, opts)
  opts = opts or {}
  local ctx = opts.ctx or self:MaterialPass(opts)
  local cands = {}
  local vendor = cachedVendor(self, itemID, ctx)
  if vendor then
    cands[#cands + 1] = {
      kind = "vendor", tag = "Vendor", value = vendor, complete = true,
      soldPerDay = soldPerDay(itemID, ctx), name = "Vendor",
    }
  end
  local net, unit, from = cachedAH(self, itemID, ctx)
  if net then
    cands[#cands + 1] = {
      kind = "ah", tag = "AH", value = net, complete = true, unit = unit, sellFrom = from,
      soldPerDay = soldPerDay(itemID, ctx), name = "AH Direct",
    }
  end

  local covered, coveredOut = {}, {}
  local seenIdent = {} -- same recipe on this character and an alt: keep one, prefer Known
  local known = (ctx.knownByMat and ctx.knownByMat[itemID]) or {}
  for _, k in ipairs(known) do
    local used = usedQty(k.rec, itemID)
    if used > 0 then
      local ident = recipeIdent(k.prof, k.rec)
      if not seenIdent[ident] then
        seenIdent[ident] = true
        matWatch[k.rec.o] = true
        local show, loaded, display = self:ResolveOutput(k.rec.o, ctx)
        if show and (loaded or display) then
          local value, detail = self:CraftValue(k.rec, itemID, ctx)
          detail = detail or {}
          local kind = k.mine and "known" or "alt"
          covered[recipeKey(k.prof, k.rec.o)] = true
          coveredOut[k.rec.o] = true
          cands[#cands + 1] = {
            kind = kind, tag = tagOf(kind, k.prof), value = value, complete = detail.complete,
            soldPerDay = detail.soldPerDay, name = candName(display, k.rec.o), rec = k.rec, prof = k.prof,
            recipeID = k.recipeID, who = k.who, detail = detail,
            illiquid = detail.illiquid or detail.pending, unlisted = detail.unlisted, noSales = detail.noSales,
            bop = detail.bop, pending = detail.pending,
          }
        end
      end
    end
  end

  if ctx.showUntrained then
    local catalog = indexCatalog()[itemID] or {}
    local skills = ctx.skills or {}
    for _, rec in ipairs(catalog) do
      if not covered[recipeKey(rec.p, rec.o)] and not coveredOut[rec.o] then
        local allow = ctx.untrainedAll or not ctx.haveMine or ctx.myProfs[rec.p]
        matWatch[rec.o] = true
        local show, loaded, display = self:ResolveOutput(rec.o, ctx)
        if allow and show and (loaded or display) then
          local value, detail = self:CraftValue(rec, itemID, ctx)
          detail = detail or {}
          local reqSkill = self:ReqSkill(rec)
          local mySkill = skills[rec.p]
          local hasProf = mySkill ~= nil or ctx.myProfs[rec.p]
          local tier = self:TrainTier(reqSkill, mySkill, hasProf)
          cands[#cands + 1] = {
            kind = "untrained", tag = tagOf("untrained", rec.p), value = value,
            complete = detail.complete, soldPerDay = detail.soldPerDay,
            name = candName(display, rec.o), rec = rec, prof = rec.p, detail = detail,
            illiquid = detail.illiquid or detail.pending, unlisted = detail.unlisted, noSales = detail.noSales,
            bop = detail.bop, pending = detail.pending,
            reqSkill = reqSkill, mySkill = mySkill, trainTier = tier,
            skillLabel = self:UntrainedSkillText(rec.p, reqSkill, mySkill, tier),
            source = rec.u,
            sourceSummary = self:RecipeSourceSummary(rec.u, ctx.faction),
          }
        end
      end
    end
  end

  local keys = {}
  for _, c in ipairs(cands) do keys[c] = candKey(c) end
  table.sort(cands, function(a, b) return candBefore(a, b, keys) end)

  local best
  for _, c in ipairs(cands) do best = consider(best, c, keys) end
  -- no active listed option: an illiquid craft may still be the least-bad pick
  if not best then
    for _, c in ipairs(cands) do
      if c.complete and c.value and (not best or c.value > best.value
          or (c.value == best.value and keys[c] < keys[best])) then
        best = c
      end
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
  local name = lastName[itemID]
  if FI.ItemName then name = FI:ItemName(itemID) or name end
  if realName(name) then lastName[itemID] = name end
  name = name or lastName[itemID] or ("Item " .. tostring(itemID))
  local row = {
    id = itemID, name = name, count = count,
    best = best, tag = best and best.tag or "-",
    value = best and best.value or nil,
    total = best and best.value and (best.value * count) or nil,
    soldPerDay = best and best.soldPerDay or soldPerDay(itemID, ctx),
    candidates = shown, allCandidates = cands,
  }
  row.profitable = self:MaterialProfitable(row)
  return row
end

-- Crafting is profitable when a valid active craft beats dumping the mat (AH/Vendor).
-- No AH/Vendor price: any positive complete active craft counts.
function K:MaterialProfitable(row)
  if not row then return false end
  local direct, craft
  for _, c in ipairs(row.allCandidates or row.candidates or {}) do
    if c and (c.kind == "ah" or c.kind == "vendor") and c.complete and c.value then
      if not direct or c.value > direct then direct = c.value end
    elseif c and (c.kind == "known" or c.kind == "alt" or c.kind == "untrained") and activeCand(c) and c.value then
      if not craft or c.value > craft then craft = c.value end
    end
  end
  if not craft or craft <= 0 then return false end
  if not direct then return true end
  return craft > direct
end

function K:MaterialRows(opts)
  opts = opts or {}
  self:InvalidateProfessionSkills()
  local ctx = opts.ctx or self:MaterialPass(opts)
  opts.ctx = ctx
  local bags = opts.bags or self:BagMaterials()
  local rows = {}
  for id, count in pairs(bags or {}) do
    if count and count > 0 then rows[#rows + 1] = self:MaterialRow(id, count, opts) end
  end
  table.sort(rows, function(a, b)
    local an, bn = a.name or "", b.name or ""
    if an ~= bn then return an < bn end
    return (a.id or 0) < (b.id or 0)
  end)
  return rows
end

function K:SortMaterialRows(rows, key, dir, get)
  dir = dir or -1
  table.sort(rows, function(a, b)
    local va = get and get(a) or a[key]
    local vb = get and get(b) or b[key]
    if type(va) == "string" then va = va:lower() end
    if type(vb) == "string" then vb = vb:lower() end
    local aMiss, bMiss = va == nil, vb == nil
    if aMiss ~= bMiss then return not aMiss end
    if not aMiss and va ~= vb then
      if dir < 0 then return va > vb else return va < vb end
    end
    local an, bn = tostring(a.name or ""):lower(), tostring(b.name or ""):lower()
    if an ~= bn then return an < bn end
    return (a.id or 0) < (b.id or 0)
  end)
  return rows
end

function K:MaterialsDisplayKey(display, expanded, sort, search, untrained, extra)
  local parts = {
    tostring(sort or ""), tostring(search or ""), tostring(untrained or ""), tostring(expanded or ""),
    tostring(extra or ""),
  }
  for _, e in ipairs(display or {}) do
    if e.kind == "material" and e.row then
      local r = e.row
      parts[#parts + 1] = table.concat({
        "M", tostring(r.id), tostring(r.count), tostring(r.tag or ""),
        tostring(r.value), tostring(r.total), tostring(r.soldPerDay), tostring(r.name or ""),
      }, ":")
    elseif e.cand and e.row then
      local c = e.cand
      parts[#parts + 1] = table.concat({
        "A", tostring(e.row.id), tostring(c.kind), tostring(c.rec and c.rec.o or 0),
        tostring(c.value), tostring(c.name or ""), tostring(c.tag or ""),
        tostring(c.complete), tostring(c.unlisted), tostring(c.bop),
        tostring(c.skillLabel or ""), tostring(c.trainTier or ""),
        tostring(c.sourceSummary or ""),
      }, ":")
    end
  end
  return table.concat(parts, "|")
end

function K:MaterialsDisplayLines(display)
  local lines = {}
  for i, e in ipairs(display or {}) do
    if e.kind == "material" and e.row then
      local r = e.row
      lines[i] = ("M %s %s %s %s"):format(tostring(r.id), tostring(r.count), tostring(r.tag or "-"), tostring(r.value))
    elseif e.cand and e.row then
      local c = e.cand
      lines[i] = ("A %s %s %s %s"):format(tostring(e.row.id), tostring(c.kind), tostring(c.rec and c.rec.o or 0), tostring(c.name or c.tag))
    else
      lines[i] = "?"
    end
  end
  return lines
end

local function displayDiff(prev, now)
  local changed = {}
  local n = math.max(prev and #prev or 0, now and #now or 0)
  for i = 1, n do
    local a, b = prev and prev[i], now and now[i]
    if a ~= b then
      changed[#changed + 1] = ("%d:%s>%s"):format(i, tostring(a or "-"), tostring(b or "-"))
      if #changed >= 6 then break end
    end
  end
  return changed
end

local function bagIDs(bags)
  local ids = {}
  for id, count in pairs(bags or {}) do
    if count and count > 0 then ids[#ids + 1] = id end
  end
  table.sort(ids)
  return ids
end

local function diffIDs(prev, now)
  local was, is = {}, {}
  for _, id in ipairs(prev or {}) do was[id] = true end
  for _, id in ipairs(now or {}) do is[id] = true end
  local added, removed = {}, {}
  for _, id in ipairs(now or {}) do if not was[id] then added[#added + 1] = id end end
  for _, id in ipairs(prev or {}) do if not is[id] then removed[#removed + 1] = id end end
  return added, removed
end

function K:NoteMatTick(info)
  info = info or {}
  local dbg = self.matDebug
  local bags = info.bags or {}
  local ids = bagIDs(bags)
  local added, removed = diffIDs(dbg.lastBags, ids)
  local names = info.names or {}
  local resolved = {}
  if dbg.lastNames then
    for id, name in pairs(names) do
      local prev = dbg.lastNames[id]
      if realName(name) and not realName(prev) then resolved[#resolved + 1] = id end
    end
    table.sort(resolved)
  end
  local lines = info.display or {}
  local changed = displayDiff(dbg.lastDisplay, lines)
  dbg.lastBags = ids
  dbg.lastNames = names
  dbg.lastDisplay = lines
  local tick = {
    t = info.t or (GetTime and GetTime()) or (time and time()) or 0,
    reason = info.reason or "refresh",
    bags = info.bagCount or #ids,
    added = added,
    removed = removed,
    pending = FI.ItemLoadPendingCount and FI:ItemLoadPendingCount() or 0,
    failed = FI.ItemLoadFailedCount and FI:ItemLoadFailedCount() or 0,
    resolved = resolved,
    skipped = info.skipped and true or false,
    rows = info.rows or 0,
    ms = info.ms or 0,
    changed = changed,
  }
  local ticks = dbg.ticks
  ticks[#ticks + 1] = tick
  if #ticks > MAT_DEBUG_MAX then table.remove(ticks, 1) end
  return tick
end

local function joinIDs(ids, limit)
  if not ids or #ids == 0 then return "-" end
  limit = limit or 8
  local out = {}
  for i = 1, math.min(#ids, limit) do out[i] = tostring(ids[i]) end
  if #ids > limit then out[#out + 1] = ("+%d"):format(#ids - limit) end
  return table.concat(out, ",")
end

function K:PrintMatDebug()
  local dbg = self.matDebug or { ticks = {} }
  local pending = FI.ItemLoadPendingCount and FI:ItemLoadPendingCount() or 0
  local failed = FI.ItemLoadFailedIDs and FI:ItemLoadFailedIDs() or {}
  if FI.Print then
    FI:Print("Materials debug: %d refresh ticks kept, %d pending loads, %d failed loads.",
      #dbg.ticks, pending, #failed)
  end
  if #failed > 0 and FI.Print then
    FI:Print("  Failed item IDs: %s", joinIDs(failed, 16))
  end
  if #dbg.ticks == 0 then
    if FI.Print then FI:Print("  No Materials refreshes recorded yet. Open Crafting > Materials, then run this again.") end
    return
  end
  local first = math.max(1, #dbg.ticks - 7)
  for i = #dbg.ticks, first, -1 do
    local tick = dbg.ticks[i]
    if FI.Print then
      FI:Print("  %.1f  %s  %.2fms  bags %d  +%s  -%s  pending %d  failed %d  resolved %s%s",
        tick.t or 0, tick.reason or "?", tick.ms or 0, tick.bags or 0,
        joinIDs(tick.added, 4), joinIDs(tick.removed, 4),
        tick.pending or 0, tick.failed or 0, joinIDs(tick.resolved, 4),
        tick.skipped and "  skip" or "")
      if tick.changed and #tick.changed > 0 then
        FI:Print("    display: %s", table.concat(tick.changed, " | "))
      end
    end
  end
end
