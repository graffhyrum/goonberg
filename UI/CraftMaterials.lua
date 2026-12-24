-- Goonberg Terminal: Crafting > Materials (what to do with mats in your bags)
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.CraftTab
local K = FI.CraftTab
local W = FI.Widgets
local C = FI.colors

local ROWS, ROW_H = 30, 30
local TOP = 90
local COLS = {
  { key = "count", label = "Bags", r = -500 },
  { key = "tag", label = "Best", r = -340 },
  { key = "value", label = "Value/ea", r = -196 },
  { key = "total", label = "Total", r = -100 },
  { key = "sold", label = "Volume", r = -14 },
}
local NAME_RIGHT = -560
local TAG_W = 150 -- "Untrained · Leatherworking" stays left of Value/ea
local MONEY = { value = W.MoneyColumn(), total = W.MoneyColumn() }

local PLUS = "Interface\\Buttons\\UI-PlusButton-Up"
local MINUS = "Interface\\Buttons\\UI-MinusButton-Up"

K.matSort = K.matSort or { sort = "total", dir = -1 }
K.matSearch = K.matSearch or ""
K.untrained = K.untrained or "mine"

local function perDay(n)
  if not n then return "-" end
  if n > 0 and n < 0.05 then return "<0.1" end
  if n < 10 then return (("%.1f"):format(n):gsub("%.0$", "")) end
  return FI.Number(n)
end

local function setColor(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end

function K:BuildMaterialsDisplay()
  local d = {}
  for _, row in ipairs(self.matRows or {}) do
    d[#d + 1] = { kind = "material", row = row }
    if row.id == self.matExpanded then
      for _, c in ipairs(row.candidates) do
        d[#d + 1] = { kind = "action", cand = c, row = row }
      end
    end
  end
  self.matDisplay = d
end

function K:ToggleMaterial(row)
  self.matExpanded = (self.matExpanded ~= row.id) and row.id or nil
  self.matSelected = row.id
  self:BuildMaterialsDisplay()
  self.matList:SetCount(#self.matDisplay)
end

local function makeMatRow(parent)
  local r = CreateFrame("Button", nil, parent)
  r.bg = W.RowSelect(r)
  r.sub = W.RowBg(r, C.bg)
  local line = W.Tex(r, C.border, 0.6, "BORDER")
  line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
  r.toggle = r:CreateTexture(nil, "ARTWORK")
  r.toggle:SetSize(14, 14)
  r.toggle:SetPoint("LEFT", 10, 0)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(20, 20)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.name = W.Text(r, 12, C.text)
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
  r.name:SetPoint("RIGHT", r, "RIGHT", NAME_RIGHT, 0)
  r.cells = {}
  for _, col in ipairs(COLS) do
    if MONEY[col.key] then
      r.cells[col.key] = W.MoneyCell(r, col.r, MONEY[col.key])
    else
      local fs = W.Text(r, W.SIZE.cell, C.text, true)
      fs:SetPoint("RIGHT", r, "RIGHT", col.r, 0)
      fs:SetJustifyH("RIGHT")
      if col.key == "tag" then fs:SetWidth(TAG_W) end
      r.cells[col.key] = fs
    end
  end
  r:SetScript("OnEnter", function(self)
    local e = self.e
    if not e then return end
    local id = e.kind == "material" and e.row.id or (e.cand.rec and e.cand.rec.o) or e.row.id
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
    if id then GameTooltip:SetItemByID(id) end
    if e.kind == "material" then K:AddMaterialTip(e.row)
    else K:AddActionTip(e.cand, e.row) end
    GameTooltip:AddLine(FI.Tr(e.kind == "material" and "|cff9e998fClick to rank vendor, AH and crafts.|r"
      or "|cff9e998fClick to open its chart.|r"))
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", GameTooltip_Hide)
  r:SetScript("OnClick", function(self)
    local e = self.e
    if not e then return end
    local id = e.kind == "material" and e.row.id or (e.cand.rec and e.cand.rec.o) or e.row.id
    if IsModifiedClick("CHATLINK") then
      local link = FI:ItemLink(id)
      if link then ChatEdit_InsertLink(link) end
    elseif e.kind == "material" then
      K:ToggleMaterial(e.row)
    else
      FI.UI:ShowItem(id)
    end
  end)
  return r
end

function K:AddMaterialTip(row)
  local soft = C.soft
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine(FI.Tr("In bags"), FI.Tr(tostring(row.count)), soft[1], soft[2], soft[3], 1, 1, 1)
  if row.best then
    GameTooltip:AddDoubleLine(FI.Tr("Best"), FI.Tr(row.best.tag .. (row.best.name and row.best.kind ~= "vendor" and row.best.kind ~= "ah" and (": " .. row.best.name) or "")),
      soft[1], soft[2], soft[3], 1, 1, 1)
    if row.value then
      GameTooltip:AddDoubleLine(FI.Tr("Value per unit"), FI.Tr(FI.Coins(row.value)), soft[1], soft[2], soft[3], 1, 1, 1)
    end
  end
  GameTooltip:AddLine(FI.Tr("|cff9e998fValue/ea is what one of this material is worth under that action, after the AH cut on anything you sell.|r"), 1, 1, 1, true)
end

function K:AddActionTip(cand, row)
  local soft = C.soft
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine(FI.Tr("Action"), FI.Tr(cand.tag), soft[1], soft[2], soft[3], 1, 1, 1)
  if cand.complete and cand.value then
    GameTooltip:AddDoubleLine(FI.Tr("Value per " .. (row.name or "unit")), FI.Tr(FI.Coins(cand.value)),
      soft[1], soft[2], soft[3], 1, 1, 1)
  else
    GameTooltip:AddLine(FI.Tr("Needs prices for the crafted item or the other reagents."), C.gold[1], C.gold[2], C.gold[3], true)
  end
  local d = cand.detail
  if d then
    if d.net then GameTooltip:AddDoubleLine(FI.Tr("Craft sells for (after cut)"), FI.Tr(FI.Coins(d.net)), soft[1], soft[2], soft[3], 1, 1, 1) end
    GameTooltip:AddDoubleLine(FI.Tr("Other reagents"), FI.Tr(d.missing > 0 and (FI.Coins(d.otherCost) .. " + ?") or FI.Coins(d.otherCost)),
      soft[1], soft[2], soft[3], 1, 1, 1)
    GameTooltip:AddDoubleLine(FI.Tr("This material used"), FI.Tr(tostring(d.used)), soft[1], soft[2], soft[3], 1, 1, 1)
    if d.reagents then
      for _, g in ipairs(d.reagents) do
        local price = g.price and FI.Coins(g.price * g.qty) or "?"
        GameTooltip:AddDoubleLine(FI.Tr(("%s x%d"):format(FI:ItemName(g.id), g.qty)), FI.Tr(price),
          soft[1], soft[2], soft[3], 1, 1, 1)
      end
    end
  end
  if cand.soldPerDay then
    GameTooltip:AddDoubleLine(FI.Tr("Volume / day"), FI.Tr(perDay(cand.soldPerDay)), soft[1], soft[2], soft[3], 1, 1, 1)
  end
  if cand.unlisted then
    GameTooltip:AddLine(FI.Tr("unlisted: none listed in your latest scan, so this craft cannot beat an active sale."), C.gold[1], C.gold[2], C.gold[3], true)
  elseif cand.noSales then
    GameTooltip:AddLine(FI.Tr("no sales: this output has no recorded sales and none listed."), C.gold[1], C.gold[2], C.gold[3], true)
  end
  if cand.bop then
    GameTooltip:AddLine(FI.Tr("BoP: this output binds on pickup, so it is valued at the vendor price, not the AH."), C.gold[1], C.gold[2], C.gold[3], true)
  end
  if cand.kind == "untrained" then
    GameTooltip:AddLine(FI.Tr(("Untrained: learn %s to craft this."):format(cand.prof or "the profession")), C.gold[1], C.gold[2], C.gold[3], true)
  elseif cand.kind == "alt" and cand.who then
    GameTooltip:AddLine(FI.Tr(("%s knows this recipe."):format(cand.who)), C.gold[1], C.gold[2], C.gold[3], true)
  end
end

local function updateMaterial(r, row)
  r.on = row.id == K.matSelected
  r.bg:SetAlpha(r.on and 1 or 0)
  r.sub:SetAlpha(0)
  r.toggle:Show()
  r.toggle:SetTexture(row.id == K.matExpanded and MINUS or PLUS)
  r.icon:ClearAllPoints()
  r.icon:SetPoint("LEFT", 30, 0)
  r.icon:SetSize(20, 20)
  r.icon:SetTexture(FI:ItemIcon(row.id))
  r.name:SetText(FI.Tr(row.name))
  r.name:SetTextColor(FI:ItemQualityColor(row.id))
  r.cells.count:SetText(FI.Tr(tostring(row.count)))
  setColor(r.cells.count, C.text)
  r.cells.tag:SetText(FI.Tr(row.tag or "-"))
  setColor(r.cells.tag, C.text)
  if row.value then r.cells.value:SetMoney(row.value); setColor(r.cells.value, C.text) else r.cells.value:SetText("-"); setColor(r.cells.value, C.muted) end
  if row.total then r.cells.total:SetMoney(row.total); setColor(r.cells.total, C.text) else r.cells.total:SetText("-"); setColor(r.cells.total, C.muted) end
  r.cells.sold:SetText(FI.Tr(perDay(row.soldPerDay)))
  setColor(r.cells.sold, C.text)
end

local function updateAction(r, cand, row)
  r.on = false
  r.bg:SetAlpha(0)
  r.sub:SetAlpha(1)
  r.toggle:Hide()
  r.icon:ClearAllPoints()
  r.icon:SetPoint("LEFT", 50, 0)
  r.icon:SetSize(16, 16)
  local iconID = cand.rec and cand.rec.o or row.id
  r.icon:SetTexture(FI:ItemIcon(iconID))
  local label = cand.name or cand.tag
  if cand.kind == "vendor" then label = "Vendor"
  elseif cand.kind == "ah" then label = "AH Direct" end
  local flag = cand.unlisted and "unlisted" or cand.noSales and "no sales" or cand.bop and "BoP"
  r.name:SetText(FI.Tr(label .. "  |cff9e998f" .. cand.tag .. (flag and (" · " .. flag) or "") .. "|r"))
  r.name:SetTextColor(FI:ItemQualityColor(iconID))
  r.cells.count:SetText("")
  r.cells.tag:SetText(FI.Tr(cand.tag))
  setColor(r.cells.tag, C.soft)
  if cand.complete and cand.value then
    r.cells.value:SetMoney(cand.value); setColor(r.cells.value, C.text)
    r.cells.total:SetMoney(cand.value * row.count); setColor(r.cells.total, C.text)
  else
    r.cells.value:SetText(FI.Tr("needs prices")); setColor(r.cells.value, C.muted)
    r.cells.total:SetText("-"); setColor(r.cells.total, C.muted)
  end
  r.cells.sold:SetText(FI.Tr(perDay(cand.soldPerDay)))
  setColor(r.cells.sold, C.soft)
end

local function updateMatRow(r, i)
  local e = K.matDisplay[i]
  r.e = e
  if not e then return end
  if e.kind == "material" then updateMaterial(r, e.row)
  else updateAction(r, e.cand, e.row) end
end

function K:BuildMaterials(tab)
  local f = CreateFrame("Frame", nil, tab)
  -- leave the Overview / Recipes / Materials bar uncovered
  f:SetPoint("TOPLEFT", 0, -46)
  f:SetPoint("BOTTOMRIGHT", 0, 0)
  self.matFrame = f

  self.matFilterBar = CreateFrame("Frame", nil, f)
  self.matFilterBar:SetPoint("TOPLEFT", 16, -6)
  self.matFilterBar:SetSize(420, 26)
  self.untrainedChoice = W.Choice(self.matFilterBar, { "My professions", "All professions" }, "seg", function(v)
    K.untrained = (v == "All professions") and "all" or "mine"
    K:Refresh()
  end, 26)
  self.untrainedChoice:SetPoint("LEFT")
  self.untrainedChoice:Select(self.untrained == "all" and "All professions" or "My professions")

  local hint = W.Text(f, 11, C.muted)
  hint:SetText(FI.Tr("Click a column header to sort"))
  hint:SetPoint("TOPRIGHT", -18, -13)
  self.matHint = hint

  local search = W.EditBox(f, 150, "Search")
  search:SetPoint("TOPRIGHT", -16, 30)
  search:HookScript("OnTextChanged", function(self)
    K.matSearch = self:GetText():lower()
    FI:Debounce("craftmatsearch", 0.2, function() K:Refresh() end)
  end)
  search:SetScript("OnEnterPressed", search.ClearFocus)
  self.matSearchBox = search

  local tbl = W.Box(f, C.panel, C.border)
  tbl:SetPoint("TOPLEFT", 16, -(TOP - 46))
  tbl:SetPoint("BOTTOMRIGHT", -16, 16)
  self.matTable = tbl

  local head = W.TableHeader(tbl, 30)
  local cols = { { key = "name", label = "Material", x = 12, dir = 1 } }
  for _, col in ipairs(COLS) do
    cols[#cols + 1] = { key = col.key, label = col.label, r = col.r, dir = (col.key == "tag" or col.key == "name") and 1 or -1 }
  end
  self.matHeaders = W.SortHeaders(head, cols, self.matSort, function() K:Refresh() end)

  local holder = CreateFrame("Frame", nil, tbl)
  holder:SetPoint("TOPLEFT", head, "BOTTOMLEFT")
  holder:SetPoint("BOTTOMRIGHT", tbl, "BOTTOMRIGHT", -1, 26)
  self.matList = W.List(holder, ROWS, ROW_H, makeMatRow, updateMatRow)
  self.matList:SetAllPoints(holder)

  self.matEmpty = W.Text(tbl, 13, C.muted)
  self.matEmpty:SetPoint("CENTER", holder, "CENTER")
  self.matEmpty:SetJustifyH("CENTER")
  self.matEmpty:SetWidth(560)
  self.matEmpty:SetWordWrap(true)

  self.matFooter = W.Text(tbl, 10, C.muted)
  self.matFooter:SetPoint("BOTTOMLEFT", 12, 8)
  self.matFooter:SetPoint("RIGHT", -12, 0)

  f:Hide()
  return f
end

function K:RefreshMaterials()
  if not self.matFrame then return end
  self.untrainedChoice:Select(self.untrained == "all" and "All professions" or "My professions")
  local all = FI.Crafting:MaterialRows({ untrained = self.untrained })
  local rows = {}
  for _, r in ipairs(all) do
    if self.matSearch == "" or (r.name and r.name:lower():find(self.matSearch, 1, true)) then
      rows[#rows + 1] = r
    end
  end
  local st = self.matSort
  local get = ({
    count = function(r) return r.count end,
    value = function(r) return r.value end,
    total = function(r) return r.total end,
    sold = function(r) return r.soldPerDay end,
    tag = function(r) return r.tag end,
    name = function(r) return r.name end,
  })[st.sort]
  W.SortRows(rows, st.sort, st.dir, get)
  self.matRows = rows
  MONEY.value:Fit(rows, "value")
  MONEY.total:Fit(rows, "total")
  local fkey = st.sort .. st.dir .. self.matSearch .. self.untrained
  if fkey ~= self.lastMatFilter then self.matList.offset = 0; self.lastMatFilter = fkey end
  self:BuildMaterialsDisplay()
  self.matList:SetCount(#self.matDisplay)

  if #all == 0 then
    self.matEmpty:SetText(FI.Tr("No crafting materials in your bags.\nTrade goods and reagents show up here, with the best of vendor, AH, and crafts."))
    self.matEmpty:Show()
  elseif #rows == 0 then
    self.matEmpty:SetText(FI.Tr("No materials match."))
    self.matEmpty:Show()
  else
    self.matEmpty:Hide()
  end
  local scope = self.untrained == "all" and "all professions" or "your professions"
  self.matFooter:SetText(FI.Tr(("%d materials  ·  value/ea is per unit of the bag item  ·  AH and crafts after the %s AH cut  ·  untrained recipes: %s"):format(#all, FI:CutText(), scope)))
end
