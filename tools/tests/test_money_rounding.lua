-- Compact money displays omit lower units. Those omitted units must round to the
-- nearest shown unit, with carries across silver, gold, and 1,000g, including
-- negatives. Full form still shows every unit.
-- From the repo root: lua5.1 tools/tests/test_money_rounding.lua
local fi, env = dofile("tools/tests/addon.lua")
env.SlashCmdList = {}
fi.load("Core")

local G = fi.COIN.g
local S = fi.COIN.s
local Cu = fi.COIN.c

local function eq(got, want, label)
  assert(got == want, (label or "") .. ": got " .. tostring(got) .. ", want " .. tostring(want))
end

-- copper amounts used throughout (1g = 10000c, 1s = 100c)
local c = {
  s1_49 = 149,          -- 1s 49c
  s1_50 = 150,          -- 1s 50c
  s99_50 = 9950,        -- 99s 50c
  g1_50c = 10050,       -- 1g 50c
  g1_49c = 10049,       -- 1g 49c
  g1_99s_50c = 19950,   -- 1g 99s 50c
  g1_99s_49c = 19949,   -- 1g 99s 49c
  g999_99s_50c = 9999950,
  g999_99s_49c = 9999949,
  g1000_49s = 10004900, -- 1,000g 49s
  g1000_50s = 10005000, -- 1,000g 50s
  g1000_49s_99c = 10004999,
}

-- --- FI.RoundMoney: compact chat/form (copper kept below 1g) -----------------
eq(fi.RoundMoney(c.s1_49, false), c.s1_49, "silver keeps copper")
eq(fi.RoundMoney(c.s1_50, false), c.s1_50, "silver keeps 50c")
eq(fi.RoundMoney(c.g1_49c, false), 10000, "1g 49c -> 1g")
eq(fi.RoundMoney(c.g1_50c, false), 10100, "1g 50c -> 1g 1s")
eq(fi.RoundMoney(c.g1_99s_49c, false), 19900, "1g 99s 49c -> 1g 99s")
eq(fi.RoundMoney(c.g1_99s_50c, false), 20000, "1g 99s 50c -> 2g")
eq(fi.RoundMoney(c.g999_99s_49c, false), 9999900, "999g 99s 49c -> 999g 99s")
eq(fi.RoundMoney(c.g999_99s_50c, false), 10000000, "999g 99s 50c -> 1,000g")
eq(fi.RoundMoney(c.g1000_49s, false), 10000000, "1,000g 49s -> 1,000g")
eq(fi.RoundMoney(c.g1000_50s, false), 10010000, "1,000g 50s -> 1,001g")
eq(fi.RoundMoney(c.g1000_49s_99c, false), 10000000, "1,000g 49s 99c -> 1,000g")
-- negatives: half away from zero
eq(fi.RoundMoney(-c.g1_50c, false), -10100, "-1g 50c")
eq(fi.RoundMoney(-c.g1_99s_50c, false), -20000, "-1g 99s 50c")
eq(fi.RoundMoney(-c.g999_99s_50c, false), -10000000, "-999g 99s 50c")
eq(fi.RoundMoney(-c.g1000_50s, false), -10010000, "-1,000g 50s")
eq(fi.RoundMoney(-c.g1000_49s, false), -10000000, "-1,000g 49s")
-- half-copper fractions round away from zero before the compact step
eq(fi.RoundMoney(1.5, false), 2, "1.5c")
eq(fi.RoundMoney(-1.5, false), -2, "-1.5c")
eq(fi.RoundMoney(0, false), 0, "zero")

-- --- FI.RoundMoney: money columns that hide copper from 1s ------------------
eq(fi.RoundMoney(c.s1_49, true), 100, "1s 49c -> 1s")
eq(fi.RoundMoney(c.s1_50, true), 200, "1s 50c -> 2s")
eq(fi.RoundMoney(c.s99_50, true), 10000, "99s 50c -> 1g")
eq(fi.RoundMoney(99, true), 99, "under 1s keeps copper")
eq(fi.RoundMoney(-c.s1_49, true), -100, "-1s 49c")
eq(fi.RoundMoney(-c.s1_50, true), -200, "-1s 50c")
eq(fi.RoundMoney(-c.s99_50, true), -10000, "-99s 50c")
eq(fi.RoundMoney(-99, true), -99, "-99c")

-- --- FI.Money compact -------------------------------------------------------
eq(fi.Money(nil), "-", "nil")
eq(fi.Money(0), "0c", "zero")
eq(fi.Money(90), "90c", "copper only")
eq(fi.Money(116), "1s 16c", "silver still shows copper")
eq(fi.Money(c.s1_49), "1s 49c", "1s 49c compact")
eq(fi.Money(c.s1_50), "1s 50c", "1s 50c compact")
eq(fi.Money(c.g1_49c), "1g", "1g 49c drops copper down")
eq(fi.Money(c.g1_50c), "1g 01s", "1g 50c rounds copper up")
eq(fi.Money(125050), "12g 51s", "12g 50s 50c")
eq(fi.Money(c.g1_99s_49c), "1g 99s", "1g 99s 49c")
eq(fi.Money(c.g1_99s_50c), "2g", "1g 99s 50c -> 2g")
eq(fi.Money(c.g999_99s_49c), "999g 99s", "999g 99s 49c")
eq(fi.Money(c.g999_99s_50c), "1,000g", "999g 99s 50c -> 1,000g")
eq(fi.Money(c.g1000_49s), "1,000g", "1,000g 49s")
eq(fi.Money(c.g1000_50s), "1,001g", "1,000g 50s -> 1,001g")
eq(fi.Money(-116), "-1s 16c", "negative silver")
eq(fi.Money(-c.g1_50c), "-1g 01s", "negative 1g 50c")
eq(fi.Money(-c.g1_99s_50c), "-2g", "negative 1g 99s 50c")
eq(fi.Money(-c.g999_99s_50c), "-1,000g", "negative 999g 99s 50c")
eq(fi.Money(-c.g1000_50s), "-1,001g", "negative 1,000g 50s")
eq(fi.Money(-c.g1000_49s), "-1,000g", "negative 1,000g 49s")

-- --- FI.Money full: every unit, no compact rounding -------------------------
eq(fi.Money(c.g1_50c, true), "1g 00s 50c", "full 1g 50c")
eq(fi.Money(c.g1_99s_50c, true), "1g 99s 50c", "full 1g 99s 50c")
eq(fi.Money(c.g1000_50s, true), "1000g 50s 00c", "full 1,000g 50s")
eq(fi.Money(-c.g1_99s_50c, true), "-1g 99s 50c", "full negative")
eq(fi.Money(1.5, true), "2c", "full rounds half copper away")
eq(fi.Money(-1.5, true), "-2c", "full negative half copper")

-- --- FI.Coins: same rounding, icons, no zero padding ------------------------
eq(fi.Coins(116), "1" .. S .. " 16" .. Cu, "coins silver")
eq(fi.Coins(c.g1_50c), "1" .. G .. " 1" .. S, "coins 1g 50c")
eq(fi.Coins(c.g1_99s_50c), "2" .. G, "coins 1g 99s 50c")
eq(fi.Coins(c.g999_99s_50c), "1,000" .. G, "coins 999g 99s 50c")
eq(fi.Coins(c.g1000_50s), "1,001" .. G, "coins 1,000g 50s")
eq(fi.Coins(-c.s1_50), "-1" .. S .. " 50" .. Cu, "coins keep copper below 1g")
eq(fi.Coins(-c.g1_99s_50c), "-2" .. G, "coins negative carry")
eq(fi.Coins(-c.g1000_50s), "-1,001" .. G, "coins negative 1,000g")
eq(fi.Coins(c.g1_50c, true), "1" .. G .. " 0" .. S .. " 50" .. Cu, "coins full")
eq(fi.Coins(nil), "-", "coins nil")

-- --- W.MoneyCell ------------------------------------------------------------
local noop = function() end
local function fontString()
  local fs = {}
  function fs:SetText(t) self.text = t end
  return setmetatable(fs, { __index = function() return noop end })
end
CreateFont = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = function() return setmetatable({}, { __index = function() return noop end }) end
fi.load("UI/Widgets")
local W = fi.Widgets
W.Text = fontString

local function cell(hideCopper)
  local col = W.MoneyColumn()
  col.copper = not hideCopper
  return W.MoneyCell({}, -10, col)
end

local show = cell(false)
local hide = cell(true)

-- column shows copper: silver keeps copper; gold drops copper with rounding
show:SetMoney(116)
eq(show.text, "1" .. S .. " 16" .. Cu, "cell copper on: 1s 16c")
show:SetMoney(c.s1_50)
eq(show.text, "1" .. S .. " 50" .. Cu, "cell copper on: 1s 50c")
show:SetMoney(c.g1_49c)
eq(show.text, "1" .. G, "cell copper on: 1g 49c")
show:SetMoney(c.g1_50c)
eq(show.text, "1" .. G .. " 1" .. S, "cell copper on: 1g 50c")
show:SetMoney(c.g1_99s_50c)
eq(show.text, "2" .. G, "cell copper on: 1g 99s 50c")
show:SetMoney(c.g999_99s_50c)
eq(show.text, "1,000" .. G, "cell copper on: 999g 99s 50c")
show:SetMoney(c.g1000_50s)
eq(show.text, "1,001" .. G, "cell copper on: 1,000g 50s")
show:SetMoney(c.g1000_49s)
eq(show.text, "1,000" .. G, "cell copper on: 1,000g 49s")
show:SetMoney(-c.g1_50c, true)
eq(show.text, "-1" .. G .. " 1" .. S, "cell copper on: negative 1g 50c")
show:SetMoney(-c.g1000_50s, true)
eq(show.text, "-1,001" .. G, "cell copper on: negative 1,000g 50s")
show:SetMoney(250, true)
eq(show.text, "+2" .. S .. " 50" .. Cu, "cell copper on: signed silver")

-- column hides copper from 1s (Deals-style: 116c worth showed as 1s)
hide:SetMoney(90)
eq(hide.text, "90" .. Cu, "cell copper off: under 1s still copper")
hide:SetMoney(116)
eq(hide.text, "1" .. S, "cell copper off: 1s 16c -> 1s")
hide:SetMoney(c.s1_49)
eq(hide.text, "1" .. S, "cell copper off: 1s 49c -> 1s")
hide:SetMoney(c.s1_50)
eq(hide.text, "2" .. S, "cell copper off: 1s 50c -> 2s")
hide:SetMoney(c.s99_50)
eq(hide.text, "1" .. G, "cell copper off: 99s 50c -> 1g")
hide:SetMoney(9949)
eq(hide.text, "99" .. S, "cell copper off: 99s 49c -> 99s")
hide:SetMoney(c.g1_50c)
eq(hide.text, "1" .. G .. " 1" .. S, "cell copper off: 1g 50c")
hide:SetMoney(c.g1_99s_50c)
eq(hide.text, "2" .. G, "cell copper off: 1g 99s 50c")
hide:SetMoney(c.g999_99s_50c)
eq(hide.text, "1,000" .. G, "cell copper off: 999g 99s 50c")
hide:SetMoney(c.g1000_50s)
eq(hide.text, "1,001" .. G, "cell copper off: 1,000g 50s")
hide:SetMoney(-c.s1_49, true)
eq(hide.text, "-1" .. S, "cell copper off: -1s 49c")
hide:SetMoney(-c.s1_50, true)
eq(hide.text, "-2" .. S, "cell copper off: -1s 50c")
hide:SetMoney(-c.s99_50, true)
eq(hide.text, "-1" .. G, "cell copper off: -99s 50c")
hide:SetMoney(-c.g1_99s_50c, true)
eq(hide.text, "-2" .. G, "cell copper off: -1g 99s 50c")
hide:SetMoney(-c.g999_99s_50c, true)
eq(hide.text, "-1,000" .. G, "cell copper off: -999g 99s 50c")
hide:SetMoney(-c.g1000_50s, true)
eq(hide.text, "-1,001" .. G, "cell copper off: -1,000g 50s")
hide:SetMoney(c.s1_50, true)
eq(hide.text, "+2" .. S, "cell copper off: signed 1s 50c")
hide:SetMoney(nil)
eq(hide.text, "-", "cell nil")
hide:SetMoney(0)
eq(hide.text, "0" .. Cu, "cell zero")

print("ok")
