-- Prices with coin icons: a money cell sets its text without the translator (digits and
-- icons, nothing to translate), the translator passes a bare price straight through
-- (the icon's file name has letters, but no words), and words around a price still
-- translate.
-- From the repo root: lua5.1 tools/tests/test_money_text.lua
local COIN = function(name) return "|TInterface\\MoneyFrame\\UI-" .. name .. "Icon:0:0:2:0|t" end
local G, S, Cu = COIN("Gold"), COIN("Silver"), COIN("Copper")

-- --- the translator, German loaded --------------------------------------------------------
local fi = { settings = { language = "deDE" } }
function fi:On() end
C_AddOns = { LoadAddOn = function(name)
  assert(name == "GoonbergTerminal_deDE")
  GoonbergTerminalLocales = { deDE = {
    ["%s for each one you buy"] = "%s für jedes gekaufte",
    ["Sold on the Auction House for %s"] = "Im Auktionshaus verkauft für %s",
    ["Price now"] = "Preis jetzt",
    ["Gold"] = "Gold (de)",
  } }
  return true
end }
GetLocale = function() return "deDE" end
assert(loadfile("Locale.lua"))("GoonbergTerminal", fi)

local price = "12" .. G .. " 50" .. S
assert(fi.Tr(price) == price, "a price changed")
assert(fi.Tr("-3" .. S .. " 7" .. Cu) == "-3" .. S .. " 7" .. Cu)
-- words around a price: translated, the price kept as it was
-- (short templates, "%s each", still turn a price down: Locale's wordy() reads the icon's
-- file name as English words. As before.)
assert(fi.Tr(price .. " for each one you buy") == price .. " für jedes gekaufte", fi.Tr(price .. " for each one you buy"))
assert(fi.Tr("Sold on the Auction House for " .. price) == "Im Auktionshaus verkauft für " .. price)
assert(fi.Tr("Price now") == "Preis jetzt")
-- (a word next to an icon is still a word)
assert(fi.Tr("Gold") == "Gold (de)")
assert(fi.Tr("12345") == "12345")

-- --- a money cell ---------------------------------------------------------------------------
local noop = function() end
local translated = 0
local function fontString()
  local fs = {}
  function fs:SetText(t) self.text = t end
  return setmetatable(fs, { __index = function() return noop end })
end
local w = { Tr = function(s) translated = translated + 1; return s end, COIN = { g = G, s = S, c = Cu }, On = noop,
  colors = setmetatable({}, { __index = function() return { 1, 1, 1 } end }) }
function w.Number(n)
  local s = tostring(math.floor(n + 0.5))
  local k
  repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
  return s
end
CreateFont = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = function() return setmetatable({}, { __index = function() return noop end }) end
do
  local core = { On = function() end }
  SlashCmdList = SlashCmdList or {}
  assert(loadfile("Core.lua"))("GoonbergTerminal", core)
  w.RoundMoney = core.RoundMoney
end
assert(loadfile("UI/Widgets.lua"))("GoonbergTerminal", w)
local W = w.Widgets
W.Text = fontString -- (the font setup isn't what's tested)
local row = {}
local cell = W.MoneyCell(row, -10, W.MoneyColumn())
translated = 0
-- 12g 50s 50c rounds the omitted copper up to 12g 51s
cell:SetMoney(125050)
assert(cell.text == "12" .. G .. " 51" .. S, cell.text)
-- 1,234g 56s 78c is over 1,000g, so silver and copper round to 1,235g
cell:SetMoney(-12345678, true)
assert(cell.text == "-1,235" .. G, cell.text)
cell:SetMoney(250, true)
assert(cell.text == "+2" .. S .. " 50" .. Cu, cell.text)
cell:SetMoney(nil)
assert(cell.text == "-")
assert(translated == 0, "a money cell went through the translator")

print("ok")
