-- Crafting overview: opening the tab while the terminal is already shown and sized.
-- SortHeaders asks the header for its height, and in the game that flushes pending
-- layout, so the overview frame's OnSizeChanged can run before the chart and the
-- mover panels exist. Building the overview must not error then, and a later size
-- still lays the cards and the two halves out.
-- From the repo root: lua5.1 tools/tests/test_craft_overview_size.lua
local fi, env = dofile("tools/tests/addon.lua")
local TAB_W = 1051

-- A frame that keeps its parent, size, points and scripts. GetHeight flushes layout
-- the way the game does: a shown parent that already has a size gives that size to a
-- child stretched to it, and OnSizeChanged runs at once.
local flushing = false
local function flush(f)
  if flushing then return end
  flushing = true
  local chain = {}
  local at = f
  while at do
    chain[#chain + 1] = at
    at = at.parent
  end
  for i = #chain, 1, -1 do
    local child = chain[i]
    local parent = child.parent
    if parent and parent.shown and parent.w and child.fill then
      local w, h = parent.w, parent.h or 0
      if child.top then h = math.max(0, h + (child.topY or 0)) end
      if child.w ~= w or child.h ~= h then
        child.w, child.h = w, h
        local fn = child.scripts.OnSizeChanged
        if fn then fn(child, w, h) end
      end
    end
  end
  flushing = false
end

local function frame(kind, parent)
  local f = { kind = kind, parent = parent, shown = true, scripts = {}, w = nil, h = nil }
  function f:Show() self.shown = true end
  function f:Hide() self.shown = false end
  function f:SetShown(on) self.shown = on and true or false end
  function f:IsShown() return self.shown end
  function f:SetPoint(a, b, c, d)
    -- TOPLEFT, x, y  or  TOPLEFT, other, TOPLEFT, x, y
    if a == "TOPLEFT" then self.top, self.topY = true, type(b) == "number" and c or d end
    if a == "BOTTOMRIGHT" then self.bottom = true end
    if self.top and self.bottom then self.fill = true end
  end
  function f:SetSize(w, h) self.w, self.h = w, h end
  function f:SetWidth(w) self.w = w end
  function f:SetHeight(h) self.h = h end
  function f:GetWidth() flush(self); return self.w or 0 end
  function f:GetHeight() flush(self); return self.h or 0 end
  function f:SetScript(k, fn) self.scripts[k] = fn end
  function f:HookScript(k, fn)
    local was = self.scripts[k]
    self.scripts[k] = function(...) if was then was(...) end; fn(...) end
  end
  function f:CreateTexture() return frame("Texture", self) end
  function f:EnableMouse() end
  function f:SetJustifyH() end
  function f:SetWordWrap() end
  function f:SetText(t) self.text = t end
  function f:GetText() return self.text end
  function f:GetStringWidth() return 40 end
  function f:SetTextColor() end
  function f:SetTexCoord() end
  function f:SetTexture() end
  function f:SetAllPoints() self.fill = true end
  return f
end

env.CreateFrame = function(kind, _, parent) return frame(kind, parent) end
env.GameTooltip = setmetatable({}, { __index = function() return function() end end })
env.GameTooltip_Hide = function() end
env.date = os.date
fi.colors = setmetatable({}, { __index = function() return { 1, 1, 1, 1 } end })
fi.Widgets = {
  Box = function(parent) return frame("Box", parent) end,
  Heading = function(parent, title) local t = frame("Heading", parent); t.text = title; return t end,
  Text = function(parent) return frame("Text", parent) end,
  PanelTitle = function(parent, title) local t = frame("PanelTitle", parent); t.text = title; return t end,
  Tex = function(parent) return frame("Texture", parent) end,
  RowHover = function() end,
  -- the same GetHeight the real headers use (UI/Widgets.lua SortHeaders)
  SortHeaders = function(head, cols)
    local hs = { buttons = {} }
    for _, col in ipairs(cols) do
      local b = frame("Button", head)
      b:SetHeight(head:GetHeight() > 0 and head:GetHeight() or 30)
      hs.buttons[col.key] = b
    end
    return hs
  end,
}
function fi:ItemIcon() return 1 end
function fi:ItemQualityColor() return 1, 1, 1 end
fi.CraftTab = { profSort = { sort = "pool", dir = -1 }, upSort = { sort = "delta", dir = -1 },
  downSort = { sort = "delta", dir = 1 } }
fi.load("UI/CraftOverview")

-- the terminal is already shown: the Crafting tab is built on first visit, at this size
local tab = frame("Frame")
tab.w, tab.h, tab.shown = TAB_W, 700, true
local overview = fi.CraftTab:BuildOverview(tab)
assert(overview, "BuildOverview returned nothing")
assert(overview.chartBox and overview.up and overview.down, "overview panels missing after build")

local each = (TAB_W - 32 - 48) / 5
local half = (TAB_W - 32 - 12) / 2
local function laidOut(when)
  for i = 1, 5 do
    assert(overview.cards[i].w == each, ("%s: card %d width %s"):format(when, i, tostring(overview.cards[i].w)))
  end
  assert(overview.chartBox.w == half, when .. ": chart width " .. tostring(overview.chartBox.w))
  assert(overview.up.w == half, when .. ": up width " .. tostring(overview.up.w))
end
-- the first size, already flushed while the overview was built
laidOut("after build")

-- a later resize still lays the five cards and the two halves out
local sized = overview.scripts.OnSizeChanged
assert(sized, "overview has no OnSizeChanged")
sized(overview, TAB_W)
laidOut("after resize")

print("ok")
