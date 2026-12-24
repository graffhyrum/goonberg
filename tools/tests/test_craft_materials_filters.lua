-- Materials filters: Show untrained, skill-rank trainability, and Profitable only.
-- From the repo root: lua5.1 tools/tests/test_craft_materials_filters.lua
local now = 1700000000
local PEARL = 5498
local DAGGER = 5540 -- Pearl-handled Dagger: known blacksmithing, skill 85
local GAUNTLETS = 3485 -- Green Iron Gauntlets: untrained blacksmithing, skill 125
local BRONZE, FLUX, GRIND = 2841, 3466, 3478
local IRON, GREEN_DYE = 3575, 2605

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

local realStats = fi.History.Stats
fi.History.Stats = function(it, t)
  local s = realStats(it, t)
  if it and it.soldPerDay then s.soldPerDay = it.soldPerDay end
  return s
end

local function price(id, copper, sold)
  realm.items[id] = {
    mkt = copper, min = copper, qty = 20, seen = now - 600, dt = now - 600,
    d = { copper, 20 }, h = {}, soldPerDay = sold,
  }
end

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

realm.recipes["Main-Realm"] = {
  Blacksmithing = {
    [6517] = { o = DAGGER, n = 1, r = { BRONZE, 6, FLUX, 1, PEARL, 2, GRIND, 2 }, name = "Pearl-handled Dagger" },
  },
}

-- Catalog stores spell ID in s and required skill in k. rec.s is never a skill rank.
local gauntlets
for _, rec in ipairs(K:CatalogRecipes()) do
  if rec.o == GAUNTLETS then gauntlets = rec end
end
assert(gauntlets, "Green Iron Gauntlets missing from catalog")
assert(gauntlets.s == 3336, "catalog s should stay the spell ID, got " .. tostring(gauntlets.s))
assert(K:ReqSkill(gauntlets) == 125, "gauntlets skill " .. tostring(K:ReqSkill(gauntlets)))
assert(K:ReqSkill({ s = 3336 }) == nil, "spell ID must not be treated as skill")
assert(K:ReqSkill({ k = 0 }) == nil, "skill 0 should be ignored")
assert(K:ReqSkill(nil) == nil)

-- 1. Show untrained OFF excludes untrained candidates from candidates and best.
local shown = K:MaterialRow(PEARL, 4, { untrained = "all", showUntrained = true })
local hidden = K:MaterialRow(PEARL, 4, { untrained = "all", showUntrained = false })
local function hasKind(row, kind, output)
  for _, c in ipairs(row.allCandidates) do
    if c.kind == kind and (not output or (c.rec and c.rec.o == output)) then return c end
  end
end
assert(hasKind(shown, "untrained", GAUNTLETS), "show untrained should list gauntlets")
assert(shown.best.kind == "untrained" and shown.best.rec.o == GAUNTLETS, "best should be untrained gauntlets")
assert(not hasKind(hidden, "untrained"), "show untrained OFF still listed an untrained candidate")
assert(hidden.best.kind ~= "untrained", "best used an untrained recipe while Show untrained was OFF")
assert(hidden.best.kind == "known" and hidden.best.rec.o == DAGGER, "best should fall back to the known dagger")
for _, c in ipairs(hidden.candidates) do
  assert(c.kind ~= "untrained", "shown candidates still include untrained")
end
assert(hasKind(hidden, "vendor") and hasKind(hidden, "ah") and hasKind(hidden, "known", DAGGER),
  "Vendor, AH, and Known should still compete when untrained recipes are hidden")

-- Default (nil) keeps untrained recipes, matching the previous Materials tab.
local defaulted = K:MaterialRow(PEARL, 4, { untrained = "all" })
assert(hasKind(defaulted, "untrained", GAUNTLETS), "default showUntrained should keep untrained recipes")

-- 2. Skill rank classification and display formatting, including nil ranks.
assert(K:TrainTier(125, 125, true) == "trainable")
assert(K:TrainTier(125, 200, true) == "trainable")
assert(K:TrainTier(150, 125, true) == "soon") -- 25 short
assert(K:TrainTier(160, 125, true) == "soon") -- 35 short
assert(K:TrainTier(161, 125, true) == "far") -- 36 short
assert(K:TrainTier(175, nil, false) == "other")
assert(K:TrainTier(nil, 125, true) == "unknown")
assert(K:TrainTier(125, nil, true) == "unknown")
assert(K:UntrainedSkillText("Tailoring", 125, 125, "trainable") == "Tailoring 125 · ready")
assert(K:UntrainedSkillText("Tailoring", 150, 125, "soon") == "Tailoring 150 (+25)")
assert(K:UntrainedSkillText("Tailoring", 250, 125, "far") == "Tailoring 250 (+125)")
assert(K:UntrainedSkillText("Leatherworking", 175, nil, "other") == "Leatherworking 175")
assert(K:UntrainedSkillText("Tailoring", nil, nil, nil) == "Untrained · Tailoring")
assert(K:UntrainedSkillText(nil, nil, nil, nil) == "Untrained · ?")

-- Classic skill API: localized Blacksmithing 100 -> gauntlets 125 is soon (+25).
GetNumSkillLines = function() return 3 end
GetSkillLineInfo = function(i)
  if i == 1 then return "Professions", true end
  if i == 2 then return "Schmiedekunst", false, false, 100, 0, 0, 150 end
  if i == 3 then return "Cooking", false, false, 1, 0, 0, 75 end
end
K:InvalidateProfessionSkills()
local skills = K:ProfessionSkills()
assert(skills.Blacksmithing == 100, "localized skill line " .. tostring(skills.Blacksmithing))
assert(skills.Cooking == 1)
local ranked = K:MaterialRow(PEARL, 4, { untrained = "all", showUntrained = true })
local ug = hasKind(ranked, "untrained", GAUNTLETS)
assert(ug, "ranked gauntlets missing")
assert(ug.reqSkill == 125, "reqSkill " .. tostring(ug.reqSkill))
assert(ug.mySkill == 100, "mySkill " .. tostring(ug.mySkill))
assert(ug.trainTier == "soon", "tier " .. tostring(ug.trainTier))
assert(ug.skillLabel == "Blacksmithing 125 (+25)", ug.skillLabel)
assert(ug.tag == "Untrained · Blacksmithing", "Best tag should stay compact")

GetSkillLineInfo = function(i)
  if i == 1 then return "Blacksmithing", false, false, 125, 0, 0, 150 end
  return "Cooking", false, false, 1, 0, 0, 75
end
GetNumSkillLines = function() return 2 end
K:InvalidateProfessionSkills()
ranked = K:MaterialRow(PEARL, 4, { untrained = "all", showUntrained = true })
ug = hasKind(ranked, "untrained", GAUNTLETS)
assert(ug.trainTier == "trainable" and ug.skillLabel == "Blacksmithing 125 · ready", ug.skillLabel)

GetSkillLineInfo = function(i)
  if i == 1 then return "Blacksmithing", false, false, 50, 0, 0, 75 end
  return nil
end
GetNumSkillLines = function() return 1 end
K:InvalidateProfessionSkills()
ranked = K:MaterialRow(PEARL, 4, { untrained = "all", showUntrained = true })
ug = hasKind(ranked, "untrained", GAUNTLETS)
assert(ug.trainTier == "far" and ug.skillLabel == "Blacksmithing 125 (+75)", ug.skillLabel)

-- Retail fallback when skill lines are missing.
GetNumSkillLines = nil
GetSkillLineInfo = nil
GetProfessions = function() return 1, nil, nil, nil, 5, nil end
GetProfessionInfo = function(idx)
  if idx == 1 then return "Tailoring", nil, 80 end
  if idx == 5 then return "Cooking", nil, 10 end
end
K:InvalidateProfessionSkills()
skills = K:ProfessionSkills()
assert(skills.Tailoring == 80, "retail Tailoring " .. tostring(skills.Tailoring))
assert(skills.Cooking == 10)
assert(skills.Blacksmithing == nil)

-- All professions: a Tailoring pearl recipe with no Tailoring skill is "other".
GetProfessions = nil
GetProfessionInfo = nil
GetNumSkillLines = function() return 1 end
GetSkillLineInfo = function() return "Blacksmithing", false, false, 125, 0, 0, 150 end
K:InvalidateProfessionSkills()
local CLOAK = 5542 -- Pearl-clasped Cloak, Tailoring 70
names[CLOAK] = "Pearl-clasped Cloak"
vendorSell[CLOAK] = 200
price(CLOAK, 800, 2)
price(2997, 50, 10)
price(2321, 15, 20)
names[2997] = "Bolt of Woolen Cloth"
names[2321] = "Fine Thread"
local cloakRow = K:MaterialRow(PEARL, 4, { untrained = "all", showUntrained = true })
local other = hasKind(cloakRow, "untrained", CLOAK)
assert(other, "expected untrained Pearl-clasped Cloak")
assert(other.prof == "Tailoring", other.prof)
assert(other.mySkill == nil, "other profession should have no skill rank")
assert(other.trainTier == "other", "tier " .. tostring(other.trainTier))
assert(other.reqSkill == 70, "cloak skill " .. tostring(other.reqSkill))
assert(other.skillLabel == "Tailoring 70", other.skillLabel)

-- 3. Profitable: craft > AH/Vendor kept; AH/Vendor >= craft filtered; respects Show untrained.
assert(shown.profitable, "untrained gauntlets beat AH/Vendor, so the pearl is profitable")
assert(hidden.profitable, "known dagger still beats AH/Vendor with untrained hidden")

-- Make the known dagger cheap so it no longer beats AH, and hide untrained gauntlets.
price(DAGGER, 200, 3) -- net 190; other reagents 160; craft value (190-160)/2 = 15 < AH 190
local cheapKnown = K:MaterialRow(PEARL, 4, { untrained = "all", showUntrained = false })
assert(cheapKnown.best.kind == "ah" or cheapKnown.best.kind == "vendor",
  "cheap known craft should lose to AH/Vendor, got " .. tostring(cheapKnown.best.kind))
assert(not cheapKnown.profitable, "AH/Vendor >= craft should not count as profitable")
local cheapShown = K:MaterialRow(PEARL, 4, { untrained = "all", showUntrained = true })
assert(cheapShown.profitable, "untrained gauntlets still beat AH when Show untrained is ON")
assert(K:MaterialProfitable(cheapShown))
assert(not K:MaterialProfitable(cheapKnown))

-- No AH/Vendor price: a positive complete craft is profitable.
realm.items[PEARL] = nil
vendorSell[PEARL] = nil
fi.GetItemInfo = function(id)
  local sell = vendorSell[id]
  return names[id] or ("Item " .. id), nil, 1, 1, 1, nil, nil, nil, nil, nil, sell, 7, 0, 0
end
-- VendorSell caches lastVendor; force a miss by using a fresh lookup path.
K._lastVendorWipe = true
-- lastVendor is private; drop the pearl AH and stub VendorSell for this item only.
local realVendor = K.VendorSell
function K:VendorSell(itemID)
  if itemID == PEARL then return nil end
  return realVendor(self, itemID)
end
price(DAGGER, 4000, 3)
local noDirect = K:MaterialRow(PEARL, 4, { untrained = "all", showUntrained = false })
assert(not hasKind(noDirect, "ah") and not hasKind(noDirect, "vendor"), "pearl should have no AH/Vendor price")
assert(hasKind(noDirect, "known", DAGGER) and hasKind(noDirect, "known", DAGGER).complete, "known dagger should still price")
assert(noDirect.profitable, "positive complete craft with no AH/Vendor price should count as profitable")

print("ok")
