-- Crafting > Materials: clicking a trained (Known) recipe sub-row opens that recipe
-- in the game's profession window, the same way Crafting > Recipes does, without
-- jumping to the item's chart/AH. Untrained, Alt, AH and Vendor rows keep their
-- chart click, and modified clicks still insert a chat link.
-- From the repo root: lua5.1 tools/tests/test_craft_materials_click.lua
local PEARL, DAGGER, GAUNTLETS = 5498, 5540, 3485
local RECIPE = 6517

local opened, shown, linked, tips = {}, {}, {}, {}
local chatlink = false

C_TradeSkillUI = {
  OpenRecipe = function(id) opened[#opened + 1] = id end,
}
IsModifiedClick = function() return chatlink end
ChatEdit_InsertLink = function(link) linked[#linked + 1] = link end
GameTooltip_Hide = function() end
GameTooltip = {
  SetOwner = function() end,
  SetItemByID = function() end,
  AddLine = function(self, text) tips[#tips + 1] = text end,
  AddDoubleLine = function() end,
  Show = function() end,
}
time = function() return 1700000000 end
debugprofilestop = function() return 0 end

local function frame()
  local f = { scripts = {} }
  setmetatable(f, { __index = function() return function() end end })
  function f:SetScript(evt, fn) self.scripts[evt] = fn end
  function f:CreateTexture() return frame() end
  return f
end
CreateFrame = frame

local makers = {}
local fi = {
  db = { vendor = {} },
  settings = {},
  colors = {
    text = { 1, 1, 1 }, muted = { 0.5, 0.5, 0.5 }, soft = { 0.8, 0.8, 0.8 },
    gold = { 1, 0.8, 0 }, bg = { 0, 0, 0 }, border = { 0.3, 0.3, 0.3 },
    up = { 0, 1, 0 }, down = { 1, 0, 0 }, panel = { 0.1, 0.1, 0.1 },
  },
  TSM = { Price = function() return nil end },
  WorkUntil = function() return math.huge end,
  Print = function() end,
  On = function() end,
  Fire = function() end,
  Tr = function(s) return s end,
  Coins = function() return "0c" end,
  Number = function(n) return tostring(n) end,
  Percent = function() return "0%" end,
  ChangeColor = function() return { 1, 1, 1 } end,
  CutText = function() return "5%" end,
  ItemLink = function(_, id) return "|Hitem:" .. id .. "|h|r" end,
  ItemIcon = function() return 1 end,
  ItemQualityColor = function() return 1, 1, 1 end,
  ItemName = function(id) return "Item " .. id end,
  LastBag = function() return 0 end,
  UI = {
    ShowItem = function(_, id) shown[#shown + 1] = id end,
  },
  CraftTab = {},
}
function fi:Realm() return { items = {}, recipes = {}, lastScan = 0 } end
function fi:Market() return self:Realm() end
function fi:Item() return nil end
function fi:Me() return "Main-Realm" end
function fi:CutRate() return 0.05 end
function fi:Debounce() end

fi.Widgets = {
  MoneyColumn = function() return { Fit = function() end } end,
  MoneyCell = function() return frame() end,
  Choice = function() return frame() end,
  Dropdown = function() return frame() end,
  Toggle = function() return frame() end,
  Button = function() return frame() end,
  Text = function() return frame() end,
  EditBox = function() return frame() end,
  Box = function() return frame() end,
  TableHeader = function() return frame() end,
  SortHeaders = function() return { buttons = {} } end,
  RowSelect = function() return frame() end,
  RowBg = function() return frame() end,
  RowHover = function() end,
  Tex = function() return frame() end,
  Heading = function() return frame() end,
  PanelTitle = function() return frame() end,
  SIZE = { cell = 12 },
  List = function(_, _, _, makeRow)
    makers[#makers + 1] = makeRow
    return frame()
  end,
  SortRows = function(rows) return rows end,
}

assert(loadfile("Crafting.lua"))("GT", fi)
assert(loadfile("UI/Craft.lua"))("GT", fi)
assert(loadfile("UI/CraftOverview.lua"))("GT", fi)
assert(loadfile("UI/CraftMaterials.lua"))("GT", fi)
local K = fi.Crafting
local UI = fi.CraftTab

UI:Build(frame())
assert(#makers >= 2, "expected a Recipes row maker and a Materials row maker")
local recipeRow = makers[1](frame())
local matRow = makers[2](frame())

local function click(row, e)
  row.e = e
  row.scripts.OnClick(row)
end

-- Recipes: clicking a trained recipe selects it in the profession window.
click(recipeRow, { kind = "recipe", row = { recipeID = RECIPE, prof = "Blacksmithing",
  rec = { o = DAGGER, n = 1, r = {} }, name = "Pearl-handled Dagger", reagents = {},
  cost = 0, missing = 0, noSell = true, complete = false, ahValue = 0 } })
assert(#opened == 1 and opened[1] == RECIPE, "Recipes click should open the trained recipe")
assert(#shown == 0, "Recipes click should not open the chart")

-- Materials: a trained (Known) sub-row uses the exact same open path, no chart/AH jump.
local pearlRow = { id = PEARL, name = "Small Lustrous Pearl", count = 4 }
click(matRow, { kind = "action", row = pearlRow, cand = {
  kind = "known", recipeID = tostring(RECIPE), rec = { o = DAGGER }, name = "Pearl-handled Dagger",
} })
assert(#opened == 2 and opened[2] == RECIPE, "Known recipe sub-row should open the trained recipe")
assert(#shown == 0, "Known recipe sub-row should not jump to the chart/AH")

-- The tooltip for a trained sub-row promises the craft, not a chart.
tips = {}
matRow.scripts.OnEnter(matRow)
assert(tips[#tips] and tips[#tips]:find("what it takes to craft", 1, true), "Known row tooltip should describe crafting")

-- Untrained (catalog-only, no recipeID on this character): chart as before.
click(matRow, { kind = "action", row = pearlRow, cand = { kind = "untrained", rec = { o = GAUNTLETS }, name = "Green Iron Gauntlets" } })
assert(#opened == 2, "untrained row should not open a profession recipe")
assert(#shown == 1 and shown[1] == GAUNTLETS, "untrained row should open its output chart")

-- Alt (known by another character, not trained here): chart as before.
click(matRow, { kind = "action", row = pearlRow, cand = {
  kind = "alt", recipeID = RECIPE, who = "Alt-Realm", rec = { o = DAGGER }, name = "Pearl-handled Dagger",
} })
assert(#opened == 2, "alt row should not open a profession recipe")
assert(#shown == 2 and shown[2] == DAGGER, "alt row should open its output chart")

-- AH Direct and Vendor sub-rows have no recipe: chart the material itself.
click(matRow, { kind = "action", row = pearlRow, cand = { kind = "ah", name = "AH Direct" } })
click(matRow, { kind = "action", row = pearlRow, cand = { kind = "vendor", name = "Vendor" } })
assert(#opened == 2, "AH/Vendor rows should not open a profession recipe")
assert(#shown == 4 and shown[3] == PEARL and shown[4] == PEARL, "AH/Vendor rows should open the material chart")

-- Modified click still inserts the item link on a trained sub-row, no navigation.
chatlink = true
click(matRow, { kind = "action", row = pearlRow, cand = {
  kind = "known", recipeID = RECIPE, rec = { o = DAGGER }, name = "Pearl-handled Dagger",
} })
chatlink = false
assert(#linked == 1 and linked[1]:find("item:" .. DAGGER, 1, true), "CHATLINK should insert the output link")
assert(#opened == 2 and #shown == 4, "CHATLINK should not navigate")

-- Clicking the parent material row still toggles its candidate list.
click(matRow, { kind = "material", row = pearlRow })
assert(UI.matExpanded == PEARL, "parent material row should expand")
assert(#opened == 2 and #shown == 4, "parent material row should not navigate")

-- If the client lacks OpenRecipe, fall back to the chart instead of doing nothing.
C_TradeSkillUI.OpenRecipe = nil
click(matRow, { kind = "action", row = pearlRow, cand = {
  kind = "known", recipeID = RECIPE, rec = { o = DAGGER }, name = "Pearl-handled Dagger",
} })
assert(#opened == 2 and #shown == 5 and shown[5] == DAGGER, "missing OpenRecipe should fall back to the chart")

print("ok")
