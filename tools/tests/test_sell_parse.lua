-- Quick Sell (/goon sell) reads the whole price, and posts only what it was asked to.
-- 1. A price with spaces after an item link ("[Dreamfoil] 12g 50s") was read from its
--    last word only: it posted at 50s. Now every amount word before it counts.
-- 2. A link with words next to it that aren't the price is refused (nothing posted).
-- 3. Two random suffixes of one item in the bags: the first bag slot was posted,
--    whichever suffix the command meant. Now the link's suffix is posted, and a name or
--    ID that can't say which is refused.
-- 4. x0 is refused; a preset at the neutral AH gets the low-price check; chat shows
--    the full money form.
local fi, env = dofile("tools/tests/addon.lua")
local src = io.open("Core.lua"):read("a")
local pm = src:match("(function FI%.ParseMoney.-\nend)\r?\n")
local il = src:match("(function FI:ItemIDFromLink.-\nend)\r?\n")
local rh = src:match("(local function roundHalfAway.-\nend)\r?\n")
local rm = src:match("(function FI%.RoundMoney.-\nend)\r?\n")
local mo = src:match("(function FI%.Money.-\nend)\r?\n")
assert(pm and il and rh and rm and mo, "Core functions not found")
assert(load("local FI = ...; " .. rh .. "\n" .. rm .. "\n" .. pm .. "\n" .. il .. "\n" .. mo, "core", "t", setmetatable({}, { __index = _G })))(fi)

local printed = {}
function fi:Print(msg, ...)
  if select("#", ...) > 0 then msg = msg:format(...) end
  printed[#printed + 1] = msg
end
local function lastPrint() return printed[#printed] or "" end
fi.LastBag = function() return 0 end
function fi:ItemName(id) return "Item " .. id end
function fi:ItemLink() return nil end
function fi:Realm() return { items = {} } end
function fi:FindItem() return nil end
function fi:Market() return self.market_ end
fi.market_ = { sellPresets = {} }
local mkt = {}
function fi:Price(id) return mkt[id] end
function fi:Item() return nil end
fi.History = { FairValue = function() return nil end }
fi.settings = {}

-- the bags
local bags = {}
env.C_Container = {
  GetContainerNumSlots = function() return #bags end,
  GetContainerItemInfo = function(_, slot) return bags[slot] end,
}
-- a modern AH that records what was posted
local now = 100
local posts = {}
env.GetTime = function() return now end
env.time = function() return 1000000 end
env.AuctionHouseFrame = { IsShown = function() return true end }
env.ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
env.Enum = { ItemCommodityStatus = { Commodity = 1, Item = 2 } }
local commodity = true
env.C_AuctionHouse = {
  PostCommodity = function(loc, dur, n, price) posts[#posts + 1] = { slot = loc.slot, n = n, price = price, dur = dur } end,
  PostItem = function(loc, dur, n, _, total) posts[#posts + 1] = { slot = loc.slot, n = n, price = total / n, dur = dur } end,
  GetItemCommodityStatus = function() return commodity and 1 or 2 end,
}
fi.load("Suffix")
fi.load("Sell")
local S = fi.Sell
fi.ahOpen = true

local link = "|cffffffff|Hitem:13463::::::::60:::::|h[Dreamfoil]|h|r"

-- 1. the price
local function parse(s) return S.Parse(s) end
local item, price, qty, dur = parse(link .. " 12g 50s")
assert(item == link and price == 125000, tostring(price))
assert(select(2, parse(link .. " 1g 2s 3c")) == 10203)
item, price, qty, dur = parse(link .. " 1g 50s x10 long")
assert(item == link and price == 15000 and qty == 10 and dur == 3)
assert(select(2, parse(link .. " 12g50s")) == 125000)
assert(select(2, parse(link .. " 12g50s 3c")) == 125003)
-- a typed name with spaces, as before (and now with a spaced price too)
item, price = parse("Linen Cloth 25s")
assert(item == "Linen Cloth" and price == 2500)
item, price = parse("Linen Cloth 1g 50s x5")
assert(item == "Linen Cloth" and price == 15000)
-- a bare number is gold on its own, and doesn't join an amount after it
item, price = parse("Linen Cloth 25")
assert(item == "Linen Cloth" and price == 250000)
item, price = parse(link .. " 12 50s")
assert(item == link .. " 12" and price == 5000)

-- 2. a link with more text next to it is refused, and nothing is posted
bags = { { itemID = 13463, stackCount = 20, hyperlink = link } }
local id, sfx, extra = S.Resolve(link)
assert(id == 13463 and sfx == 0 and extra == nil)
id, sfx, extra = S.Resolve(link .. " 12")
assert(id == nil and extra == "12", tostring(extra))
assert(S.Resolve("13463") == 13463)
S:Command(link .. " 12 50s")
assert(#posts == 0 and lastPrint():find("Couldn't read \"12\"", 1, true), lastPrint())
-- the spaced price posts at all of it
now = now + 10
S:Command(link .. " 12g 50s")
assert(#posts == 1 and posts[1].price == 125000 and posts[1].n == 20, tostring(posts[1] and posts[1].price))
-- in the full money form
assert(lastPrint():find("12g 50s 00c each", 1, true), lastPrint())
-- /goon sell save goes through the same reading
S:Command("save " .. link .. " 12g 50s")
assert(fi.market_.sellPresets[13463].price == 125000)
S:Command("save " .. link .. " 12 50s")
assert(fi.market_.sellPresets[13463].price == 125000 and lastPrint():find("Couldn't read", 1, true))

-- 4. x0: refused, not a post of nothing
now = now + 10
posts = {}
S:Command(link .. " 10g x0")
assert(#posts == 0 and lastPrint():find("x0 posts nothing", 1, true), lastPrint())
S:Command("save " .. link .. " 10g x0")
assert(fi.market_.sellPresets[13463].price == 125000 and lastPrint():find("x0 posts nothing", 1, true))

-- 3. two suffixes of one item
commodity = false
local owl = "|cff1eff00|Hitem:9999::::::767:0:60:::::|h[Wraps of the Owl]|h|r"
local monkey = "|cff1eff00|Hitem:9999::::::610:0:60:::::|h[Wraps of the Monkey]|h|r"
bags = {
  { itemID = 9999, stackCount = 1, hyperlink = owl },
  { itemID = 9999, stackCount = 1, hyperlink = monkey },
}
now = now + 10
posts = {}
S:Command(monkey .. " 48g")
assert(#posts == 1 and posts[1].slot == 2 and posts[1].price == 480000, "posted the wrong suffix")
now = now + 10
posts = {}
S:Command("9999 48g")
assert(#posts == 0 and lastPrint():find("more than one kind", 1, true), lastPrint())
-- a preset (saved per item ID) can't say which either
fi.market_.sellPresets[9999] = { price = 480000, dur = 2 }
now = now + 10
S:PostPreset(9999)
assert(#posts == 0 and lastPrint():find("more than one kind", 1, true))
-- ...but its link can
now = now + 10
S:Command(owl)
assert(#posts == 1 and posts[1].slot == 1)
-- the Ladder's itemKey suffix (its sign may differ from the link's)
now = now + 10
posts = {}
S:PostNow(9999, 480000, nil, 2, true, -610)
assert(#posts == 1 and posts[1].slot == 2)
-- a suffix the bags don't hold: nothing
now = now + 10
posts = {}
S:PostNow(9999, 480000, nil, 2, true, 123)
assert(#posts == 0 and lastPrint():find("No ", 1, true))
-- one suffix only: posted as before, by ID
bags = { { itemID = 9999, stackCount = 1, hyperlink = owl } }
now = now + 10
S:Command("9999 48g")
assert(#posts == 1 and posts[1].slot == 1)

-- 4. a preset at the neutral AH: a price far under the market there needs a second press
commodity = true
bags = { { itemID = 13463, stackCount = 20, hyperlink = link } }
fi.market_.sellPresets[13463] = { price = 1000, dur = 2 }
mkt[13463] = 100000
fi.ahMarket = "neutral"
now = now + 10
posts = {}
S:PostPreset(13463)
assert(#posts == 0 and lastPrint():find("Press again", 1, true), lastPrint())
now = now + 1
S:PostPreset(13463)
assert(#posts == 1)
-- at your faction's AH a preset posts on the first press, as before
fi.ahMarket = "home"
now = now + 10
posts = {}
S:PostPreset(13463)
assert(#posts == 1)
print("ok")
