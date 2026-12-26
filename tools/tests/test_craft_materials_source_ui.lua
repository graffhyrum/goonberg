-- Crafting Materials sub-row source display and hover tooltip details.
-- From the repo root: lua5.1 tools/tests/test_craft_materials_source_ui.lua
local now = 1700000000
local PEARL = 5498
local VENDOR_RECIPE, TRAINER_RECIPE, QUEST_RECIPE, DUAL_QUEST_RECIPE, LONG_DROP_RECIPE =
  9001, 9002, 9003, 9005, 9004
local names = {
  [PEARL] = "Small Lustrous Pearl",
  [VENDOR_RECIPE] = "Pearl-handled Dagger",
  [TRAINER_RECIPE] = "Pearl Elixir",
  [QUEST_RECIPE] = "Pearl Robe",
  [DUAL_QUEST_RECIPE] = "Soothing Turtle Bisque",
  [LONG_DROP_RECIPE] = "Pearl Bracers",
}
local realm = { items = {}, recipes = {}, lastScan = now - 600 }
local playerFaction = "Horde"
UnitFactionGroup = function() return playerFaction end

local fi = {
  db = { vendor = {} }, settings = {},
  WorkUntil = function() return math.huge end,
  Print = function() end,
}
function fi:Realm() return realm end
function fi:Market() return realm end
function fi:Item() return realm.items and realm.items[1] end
function fi:Me() return "Main-Realm" end
function fi:CutRate() return 0.05 end
function fi:On() end
function fi:Fire() end
function fi:ItemName(id) return names[id] or ("Item " .. tostring(id)) end
function fi.LastBag() return 0 end
fi.GetItemInfo = function(id)
  return names[id] or ("Item " .. tostring(id)), nil, 1, 1, 1, nil, nil, nil, nil, nil, 50, 7, 0, 0
end
fi.GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, 7, 0 end
function fi:ItemIcon() return 1 end
function fi:ItemQualityColor() return 1, 1, 1 end
function fi:CutText() return "5%" end

time = function() return now end
debugprofilestop = function() return 0 end

local function noop() end
local function stubFontString()
  local fs = { text = "", shown = true, points = {}, width = 560 }
  function fs:SetText(t) self.text = t or "" end
  function fs:SetTextColor() end
  function fs:ClearAllPoints() self.points = {} end
  function fs:SetPoint(anchor, rel, relAnchor, x, y)
    self.points[#self.points + 1] = { anchor = anchor, x = x or 0, y = y or 0 }
  end
  function fs:Hide() self.shown = false end
  function fs:Show() self.shown = true end
  function fs:GetWidth() return self.width end
  function fs:GetStringWidth() return #self.text * 6 end
  function fs:SetJustifyH() end
  function fs:SetWidth() end
  function fs:SetWordWrap() end
  function fs:SetOn() end
  function fs:SetSelected() end
  function fs:HookScript() end
  function fs:SetScript() end
  function fs:ClearFocus() end
  return fs
end
function CreateFrame()
  local f = { scripts = {}, shown = true }
  function f:SetPoint() end
  function f:SetSize() end
  function f:ClearAllPoints() end
  function f:SetAlpha() end
  function f:SetTexture() end
  function f:SetTexCoord() end
  function f:SetHeight() end
  function f:Hide() self.shown = false end
  function f:Show() self.shown = true end
  function f:SetScript(ev, fn) self.scripts[ev] = fn end
  function f:HookScript() end
  function f:CreateTexture() return CreateFrame() end
  function f:CreateFontString() return stubFontString() end
  return f
end

fi.colors = {
  text = { 1, 1, 1 }, muted = { 0.6, 0.6, 0.6 }, soft = { 0.8, 0.8, 0.8 },
  gold = { 1, 0.8, 0.2 }, up = { 0.2, 1, 0.2 }, bg = { 0, 0, 0 }, border = { 1, 1, 1 },
}
local renderedRows = {}
local rowHeight
fi.Widgets = {
  SIZE = { cell = 12 },
  MoneyColumn = function() return { Fit = noop } end,
  MoneyCell = function() return stubFontString() end,
  Text = stubFontString,
  Tex = function() return CreateFrame() end,
  RowSelect = function() return { SetAlpha = noop } end,
  RowBg = function() return { SetAlpha = noop } end,
  Toggle = stubFontString,
  Choice = function() return { SetPoint = noop, Select = noop } end,
  Button = stubFontString,
  EditBox = stubFontString,
  Box = function() return CreateFrame() end,
  TableHeader = function() return {} end,
  SortHeaders = function() return {} end,
  List = function(parent, rowCount, height, makeRow, update)
    rowHeight = height
    local l = { offset = 0, SetAllPoints = noop, rows = {} }
    function l:SetCount(n)
      self.count = n
      renderedRows = {}
      for i = 1, math.min(n, 40) do
        if not self.rows[i] then self.rows[i] = makeRow(l, i) end
        update(self.rows[i], i)
        renderedRows[#renderedRows + 1] = self.rows[i]
      end
    end
    return l
  end,
  SortRows = function(rows) return rows end,
}

local tip = { lines = {} }
function tip:SetOwner() end
function tip:SetItemByID() end
function tip:AddLine(text) self.lines[#self.lines + 1] = text or "" end
function tip:AddDoubleLine(a, b) self.lines[#self.lines + 1] = tostring(a) .. " = " .. tostring(b) end
function tip:Show() end
GameTooltip = tip
GameTooltip_Hide = noop

assert(loadfile("History.lua"))("GT", fi)
assert(loadfile("Crafting.lua"))("GT", fi)
-- Small deterministic catalog covering trainer, faction vendors, quest, and long drop sources.
fi.RecipeCatalog = {
  source = "test", build = "test",
  list = {
    { p = "Blacksmithing", o = VENDOR_RECIPE, n = 1, r = { PEARL, 2 },
      u = "v4:a|Xandar Goodbeard|Loch Modan|L|100;h|Hagrus|Orgrimmar|L|100;|Ranik|The Barrens|L|100;b|Defias Profiteer|Westfall||100",
      s = 1, k = 125 },
    { p = "Alchemy", o = TRAINER_RECIPE, n = 1, r = { PEARL, 1 }, u = "t", s = 2, k = 60 },
    { p = "Tailoring", o = QUEST_RECIPE, n = 1, r = { PEARL, 1 }, u = "q1:Wild Hearts|h||11", s = 3, k = 200 },
    { p = "Cooking", o = DUAL_QUEST_RECIPE, n = 1, r = { PEARL, 1 },
      u = "q2:Soothing Turtle Bisque|a||31;Soothing Turtle Bisque|h||31", s = 5, k = 175 },
    { p = "Leatherworking", o = LONG_DROP_RECIPE, n = 1, r = { PEARL, 1 },
      u = "d8:Ursal the Mauler|Teldrassil|6.25;Mother Fang|Elwynn Forest|0.79;Frostmane Hideskinner|Dun Morogh|0.71",
      s = 4, k = 90 },
  },
}
assert(loadfile("CraftingMaterials.lua"))("GT", fi)
fi.CraftTab = {}
assert(loadfile("UI/CraftMaterials.lua"))("GT", fi)
local K = fi.Crafting
local UI = fi.CraftTab

local bags = { [PEARL] = 4, [2321] = 10 }
K.BagMaterials = function() return bags end
K.ProfessionSkills = function() return { Alchemy = 60, Blacksmithing = 100, Leatherworking = 300 } end
function K:Professions() return { "Alchemy", "Blacksmithing", "Leatherworking" } end

UI:BuildMaterials(fi.CraftTab)
UI.matSort = { sort = "name", dir = 1 }
UI.matSearch = ""
UI.untrained = "all"
UI:RefreshMaterials("tab")
local pearlRow
for _, r in ipairs(UI.matRows) do if r.id == PEARL then pearlRow = r end end
assert(pearlRow, "pearl material row missing")
UI:ToggleMaterial(pearlRow)

local function findRow(output)
  for _, r in ipairs(renderedRows) do
    if r.e and r.e.cand and r.e.cand.rec and r.e.cand.rec.o == output then return r end
  end
  return nil
end

local materialRow = findRow(nil)
for _, r in ipairs(renderedRows) do
  if r.e and r.e.kind == "material" then materialRow = r; break end
end
assert(materialRow and materialRow.src.shown == false, "material row should hide source sub-line")
local function point(fs, anchor)
  for _, p in ipairs(fs.points) do if p.anchor == anchor then return p end end
  return nil
end
local function lastPoint(fs, anchor)
  local out
  for _, p in ipairs(fs.points) do if p.anchor == anchor then out = p end end
  return out
end
assert(lastPoint(materialRow.name, "LEFT").y == 0, "material row name stays centered")

local vendorRow = findRow(VENDOR_RECIPE)
assert(vendorRow, "vendor recipe sub-row missing")
assert(vendorRow.src.shown == true, "untrained sub-row should show source")
assert(lastPoint(vendorRow.name, "LEFT").y == 8 and point(vendorRow.src, "LEFT").y == -9, "two-line layout y offsets")
assert(lastPoint(vendorRow.name, "RIGHT").x == -560 and point(vendorRow.src, "RIGHT").x == -560, "name/source stop before tag column")
assert(rowHeight == 36, "row height should fit two lines, got " .. tostring(rowHeight))
assert(vendorRow.src.text:find("Vendor: Hagrus (Orgrimmar)", 1, true), vendorRow.src.text)
assert(vendorRow.src.text:find("+25 skill", 1, true), vendorRow.src.text)
assert(vendorRow.cells.tag.text:find("Blacksmithing 125 (+25)", 1, true), vendorRow.cells.tag.text)
assert(not vendorRow.name.text:find("Blacksmithing 125", 1, true), "skill label should not duplicate in name line")

playerFaction = "Alliance"
UI:RefreshMaterials("faction")
vendorRow = findRow(VENDOR_RECIPE)
assert(vendorRow.src.text:find("Vendor: Xandar Goodbeard (Loch Modan)", 1, true), vendorRow.src.text)
playerFaction = "Horde"
UI:RefreshMaterials("faction")

local trainerRow = findRow(TRAINER_RECIPE)
assert(trainerRow and trainerRow.src.text:find("Trainer", 1, true), "trainer source missing")
assert(trainerRow.src.text:find("ready now", 1, true), trainerRow.src.text)

local questRow = findRow(QUEST_RECIPE)
assert(questRow and questRow.src.text:find("Quest: Wild Hearts (Horde)", 1, true), questRow.src.text)
assert(questRow.src.text:find("another profession", 1, true), questRow.src.text)

-- Dual-faction quests honor the player's faction in both the sub-row and tooltip.
local tipText
local dualQuestRow = findRow(DUAL_QUEST_RECIPE)
assert(dualQuestRow and dualQuestRow.src.text:find("Quest: Soothing Turtle Bisque (Horde) +1", 1, true),
  dualQuestRow and dualQuestRow.src.text)
tip.lines = {}
dualQuestRow.scripts.OnEnter(dualQuestRow)
tipText = table.concat(tip.lines, "\n")
assert(tipText:find("Soothing Turtle Bisque Horde", 1, true), tipText)
assert(tipText:find("+1 more quests", 1, true), tipText)
assert(not tipText:find("Soothing Turtle Bisque Alliance", 1, true), "opposite-faction quest in tooltip")

playerFaction = "Alliance"
UI:RefreshMaterials("faction")
dualQuestRow = findRow(DUAL_QUEST_RECIPE)
assert(dualQuestRow and dualQuestRow.src.text:find("Quest: Soothing Turtle Bisque (Alliance) +1", 1, true),
  dualQuestRow and dualQuestRow.src.text)
tip.lines = {}
dualQuestRow.scripts.OnEnter(dualQuestRow)
tipText = table.concat(tip.lines, "\n")
assert(tipText:find("Soothing Turtle Bisque Alliance", 1, true), tipText)
assert(tipText:find("+1 more quests", 1, true), tipText)
assert(not tipText:find("Soothing Turtle Bisque Horde", 1, true), "opposite-faction quest in tooltip")

-- Opposite-faction-only quests fall back with their faction tag and no excluded count.
local fallbackQuestRow = findRow(QUEST_RECIPE)
assert(fallbackQuestRow and fallbackQuestRow.src.text:find("Quest: Wild Hearts (Horde)", 1, true),
  fallbackQuestRow and fallbackQuestRow.src.text)
tip.lines = {}
fallbackQuestRow.scripts.OnEnter(fallbackQuestRow)
tipText = table.concat(tip.lines, "\n")
assert(tipText:find("Wild Hearts Horde · level 11", 1, true), tipText)
assert(not tipText:find("%+1 more quests", 1, true), "no excluded quests on fallback")
playerFaction = "Horde"
UI:RefreshMaterials("faction")

local dropRow = findRow(LONG_DROP_RECIPE)
assert(dropRow and dropRow.src.text:find("Drop: Ursal the Mauler (Teldrassil) +7", 1, true), dropRow.src.text)
assert(#dropRow.src.text <= 74, "long sub-row source must be clipped: " .. dropRow.src.text)

-- Hover tooltip carries full details even when the sub-row trims the summary.
tip.lines = {}
vendorRow.scripts.OnEnter(vendorRow)
tipText = table.concat(tip.lines, "\n")
assert(tipText:find("Recipe source", 1, true), tipText)
assert(tipText:find("Hagrus (Orgrimmar) [H] · limited stock · 1s", 1, true), tipText)
assert(tipText:find("Ranik (The Barrens)", 1, true), tipText)
assert(tipText:find("+1 more vendors", 1, true), tipText)
assert(tipText:find("Required skill = Blacksmithing 125", 1, true), tipText)
assert(tipText:find("Trainable soon: 25 more skill.", 1, true), tipText)
assert(not tipText:find("Xandar Goodbeard", 1, true), "opposite-faction vendor in tooltip")

tip.lines = {}
dropRow.scripts.OnEnter(dropRow)
tipText = table.concat(tip.lines, "\n")
assert(tipText:find("Drops (8)", 1, true), tipText)
assert(tipText:find("6.25%", 1, true), tipText)
assert(tipText:find("+5 more drop sources", 1, true), tipText)

print("ok")
