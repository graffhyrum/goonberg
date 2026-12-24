-- Compact money columns drop a lower coin (copper once any row reaches 1g, copper on
-- every gold amount, silver from 1,000g). The dropped remainder is rounded into the
-- nearest coin still shown, not truncated: 1s 16c -> 1s, 1s 50c -> 2s, 99s 99c -> 1g,
-- 999g 99s -> 1,000g. Negatives round on the absolute amount, then keep the sign.
-- From the repo root: lua5.1 tools/tests/test_money_rounding.lua
local COIN = function(name) return "|TInterface\\MoneyFrame\\UI-" .. name .. "Icon:0:0:2:0|t" end
local G, S, Cu = COIN("Gold"), COIN("Silver"), COIN("Copper")

local noop = function() end
local function fontString()
  local fs = {}
  function fs:SetText(t) self.text = t end
  return setmetatable(fs, { __index = function() return noop end })
end
local w = { Tr = function(s) return s end, COIN = { g = G, s = S, c = Cu }, On = noop,
  colors = setmetatable({}, { __index = function() return { 1, 1, 1 } end }) }
function w.Number(n)
  local s = tostring(math.floor(n + 0.5))
  local k
  repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
  return s
end
CreateFont = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = function() return setmetatable({}, { __index = function() return noop end }) end
assert(loadfile("UI/Widgets.lua"))("GoonbergTerminal", w)
local W = w.Widgets
W.Text = fontString

local function cellFor(col)
  return W.MoneyCell({}, -10, col)
end
local function shown(cell, copper, sign)
  cell:SetMoney(copper, sign)
  return cell.text
end

-- --- copper still shown: nothing in the column reaches 1g --------------------------------
local copperCol = W.MoneyColumn()
copperCol:Fit({ { price = 90 }, { price = 116 }, { price = 150 } }, "price")
assert(copperCol.copper, "a column under 1g hid copper")
local copperCell = cellFor(copperCol)
assert(shown(copperCell, 116) == "1" .. S .. " 16" .. Cu, copperCell.text)
assert(shown(copperCell, 150) == "1" .. S .. " 50" .. Cu, copperCell.text)
assert(shown(copperCell, 90) == "90" .. Cu, copperCell.text)
assert(shown(copperCell, 26, true) == "+26" .. Cu, copperCell.text)

-- --- Deals Sell for: another row is >= 1g, so copper is dropped and rounded ---------------
-- Medium Leather: Buy at 90c, stored worth 116c (1s 16c), Profit Each +26c.
local dealCol = W.MoneyColumn()
dealCol:Fit({ { worth = 90 }, { worth = 116 }, { worth = 10000 } }, "worth")
assert(not dealCol.copper, "a 1g row left copper on")
local dealCell = cellFor(dealCol)
assert(shown(dealCell, 90) == "90" .. Cu, dealCell.text) -- under 1s: copper stays
assert(shown(dealCell, 116) == "1" .. S, dealCell.text) -- 16c rounds down to 1s
assert(shown(dealCell, 26, true) == "+26" .. Cu, dealCell.text)

-- silver tier, copper omitted; under 1s copper still shows
assert(shown(dealCell, 49) == "49" .. Cu, dealCell.text)
assert(shown(dealCell, 50) == "50" .. Cu, dealCell.text)
assert(shown(dealCell, 99) == "99" .. Cu, dealCell.text)
assert(shown(dealCell, 149) == "1" .. S, dealCell.text)
assert(shown(dealCell, 150) == "2" .. S, dealCell.text)
assert(shown(dealCell, 9949) == "99" .. S, dealCell.text)
assert(shown(dealCell, 9950) == "1" .. G, dealCell.text) -- 99s 50c -> 1g
assert(shown(dealCell, 9999) == "1" .. G, dealCell.text) -- 99s 99c -> 1g

-- gold tier: copper always omitted, rounded into silver
local goldCell = cellFor(W.MoneyColumn()) -- copper still allowed under 1g
assert(shown(goldCell, 10000) == "1" .. G, goldCell.text)
assert(shown(goldCell, 10049) == "1" .. G, goldCell.text)
assert(shown(goldCell, 10050) == "1" .. G .. " 1" .. S, goldCell.text)
assert(shown(goldCell, 125050) == "12" .. G .. " 51" .. S, goldCell.text)
assert(shown(goldCell, 9994900) == "999" .. G .. " 49" .. S, goldCell.text)

-- 1,000g tier: silver omitted, rounded into gold
assert(shown(goldCell, 9994999) == "999" .. G .. " 50" .. S, goldCell.text) -- 49s 99c -> 50s
assert(shown(goldCell, 9995000) == "1,000" .. G, goldCell.text) -- 999g 50s -> 1,000g
assert(shown(goldCell, 9999900) == "1,000" .. G, goldCell.text) -- 999g 99s -> 1,000g
assert(shown(goldCell, 10000000) == "1,000" .. G, goldCell.text)
assert(shown(goldCell, 10004999) == "1,000" .. G, goldCell.text) -- 49s 99c rounds down
assert(shown(goldCell, 10005000) == "1,001" .. G, goldCell.text) -- 50s rounds up
assert(shown(goldCell, 12345678) == "1,235" .. G, goldCell.text)

-- negatives: round the absolute amount, keep the minus (and + on gains)
assert(shown(dealCell, -116) == "-1" .. S, dealCell.text)
assert(shown(dealCell, -150) == "-2" .. S, dealCell.text)
assert(shown(dealCell, -9999) == "-1" .. G, dealCell.text)
assert(shown(goldCell, -10050) == "-1" .. G .. " 1" .. S, goldCell.text)
assert(shown(goldCell, -9999900) == "-1,000" .. G, goldCell.text)
assert(shown(goldCell, -12345678, true) == "-1,235" .. G, goldCell.text)
assert(shown(dealCell, 150, true) == "+2" .. S, dealCell.text)

assert(shown(goldCell, nil) == "-", goldCell.text)

print("ok")
