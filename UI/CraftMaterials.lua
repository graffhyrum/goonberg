-- Goonberg Terminal: Crafting > Materials (what to do with mats in your bags)
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.CraftTab
local K = FI.CraftTab
local W = FI.Widgets
local C = FI.colors

local ROWS, ROW_H = 30, 36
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
local SRC_CHARS = 74 -- fallback width budget when GetStringWidth is unavailable

-- Keep the sub-row source line inside the name column; full detail lives in the tooltip.
local function clipActionText(fs, text, maxChars)
  if not text or text == "" then return "" end
  if type(fs.GetStringWidth) == "function" and type(fs.GetWidth) == "function" then
    local width = fs:GetWidth() or 0
    if width > 0 then
      fs:SetText(text)
      if fs:GetStringWidth() <= width then return text end
      for n = #text - 1, 1, -1 do
        local cut = text:sub(1, n) .. "…"
        fs:SetText(cut)
        if fs:GetStringWidth() <= width then return cut end
      end
      return "…"
    end
  end
  local limit = maxChars or SRC_CHARS
  if #text > limit then return text:sub(1, limit - 1) .. "…" end
  return text
end

K.matSort = K.matSort or { sort = "total", dir = -1 }
K.matSearch = K.matSearch or ""
K.untrained = K.untrained or "mine"
if K.showUntrained == nil then K.showUntrained = true end
K.matOnlyProfit = K.matOnlyProfit or false

local TRAIN_COLOR = {
  trainable = "up",
  soon = "gold",
  far = "muted",
  other = "muted",
  unknown = "muted",
}

local function trainColor(tier)
  local key = TRAIN_COLOR[tier or ""] or "soft"
  return C[key] or C.soft or C.text
end

local function perDay(n)
  if not n then return "-" end
  if n > 0 and n < 0.05 then return "<0.1" end
  if n < 10 then return (("%.1f"):format(n):gsub("%.0$", "")) end
  return FI.Number and FI.Number(n) or tostring(n)
end

local function setColor(fs, c)
  if fs and fs.SetTextColor and c then fs:SetTextColor(c[1], c[2], c[3]) end
end

local function tr(s)
  if FI.Tr then return FI.Tr(s) end
  return s
end

function K:BuildMaterialsDisplay()
  local d = {}
  for _, row in ipairs(self.matRows or {}) do
    if row then
      d[#d + 1] = { kind = "material", row = row }
      if row.id == self.matExpanded then
        for _, c in ipairs(row.candidates or {}) do
          if c then d[#d + 1] = { kind = "action", cand = c, row = row } end
        end
      end
    end
  end
  self.matDisplay = d
end

function K:ToggleMaterial(row)
  if not row then return end
  self.matExpanded = (self.matExpanded ~= row.id) and row.id or nil
  self.matSelected = row.id
  self:BuildMaterialsDisplay()
  if self.matList then self.matList:SetCount(#self.matDisplay) end
  if FI.Crafting and FI.Crafting.NoteMatTick then
    FI.Crafting:NoteMatTick({
      reason = "toggle",
      bags = {},
      bagCount = #(self.matRows or {}),
      rows = #(self.matDisplay or {}),
      display = FI.Crafting.MaterialsDisplayLines and FI.Crafting:MaterialsDisplayLines(self.matDisplay) or {},
    })
  end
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
  r.src = W.Text(r, 11, C.soft or C.muted)
  r.src:SetPoint("LEFT", r.icon, "RIGHT", 8, -9)
  r.src:SetPoint("RIGHT", r, "RIGHT", NAME_RIGHT, 0)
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
    if not e or not e.row then return end
    local cand = e.cand
    local id = e.kind == "material" and e.row.id or (cand and cand.rec and cand.rec.o) or e.row.id
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
    if id and GameTooltip.SetItemByID then GameTooltip:SetItemByID(id) end
    if e.kind == "material" then K:AddMaterialTip(e.row)
    elseif cand then K:AddActionTip(cand, e.row) end
    local hint = cand and cand.kind == "known" and cand.recipeID
      and "|cff9e998fClick to show what it takes to craft.|r"
      or (e.kind == "material" and "|cff9e998fClick to rank vendor, AH and crafts.|r"
        or "|cff9e998fClick to open its chart.|r")
    GameTooltip:AddLine(tr(hint))
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", GameTooltip_Hide)
  r:SetScript("OnClick", function(self)
    local e = self.e
    if not e or not e.row then return end
    local cand = e.cand
    local id = e.kind == "material" and e.row.id or (cand and cand.rec and cand.rec.o) or e.row.id
    if IsModifiedClick and IsModifiedClick("CHATLINK") then
      local link = id and FI.ItemLink and FI:ItemLink(id)
      if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
    elseif e.kind == "material" then
      K:ToggleMaterial(e.row)
    else
      -- A recipe trained on this character opens in the profession window, the
      -- same way a click in Recipes does; everything else still opens its chart.
      local opened = cand and cand.kind == "known" and cand.recipeID
        and FI.Crafting and FI.Crafting.OpenRecipe
        and FI.Crafting:OpenRecipe(cand.recipeID)
      if not opened and id and FI.UI and FI.UI.ShowItem then
        FI.UI:ShowItem(id)
      end
    end
  end)
  return r
end

function K:AddMaterialTip(row)
  if not row or not GameTooltip then return end
  local soft = C.soft or { 1, 1, 1 }
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine(tr("In bags"), tr(tostring(row.count or 0)), soft[1], soft[2], soft[3], 1, 1, 1)
  if row.best then
    GameTooltip:AddDoubleLine(tr("Best"), tr(row.best.tag .. (row.best.name and row.best.kind ~= "vendor" and row.best.kind ~= "ah" and (": " .. row.best.name) or "")),
      soft[1], soft[2], soft[3], 1, 1, 1)
    if row.value and FI.Coins then
      GameTooltip:AddDoubleLine(tr("Value per unit"), tr(FI.Coins(row.value)), soft[1], soft[2], soft[3], 1, 1, 1)
    end
  end
  GameTooltip:AddLine(tr("|cff9e998fValue/ea is what one of this material is worth under that action, after the AH cut on anything you sell.|r"), 1, 1, 1, true)
end

function K:AddActionTip(cand, row)
  if not cand or not row or not GameTooltip then return end
  local soft = C.soft or { 1, 1, 1 }
  local gold = C.gold or { 1, 1, 1 }
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine(tr("Action"), tr(cand.tag or ""), soft[1], soft[2], soft[3], 1, 1, 1)
  if cand.complete and cand.value and FI.Coins then
    GameTooltip:AddDoubleLine(tr("Value per " .. (row.name or "unit")), tr(FI.Coins(cand.value)),
      soft[1], soft[2], soft[3], 1, 1, 1)
  else
    GameTooltip:AddLine(tr("Needs prices for the crafted item or the other reagents."), gold[1], gold[2], gold[3], true)
  end
  local d = cand.detail
  if d then
    if d.net and FI.Coins then GameTooltip:AddDoubleLine(tr("Craft sells for (after cut)"), tr(FI.Coins(d.net)), soft[1], soft[2], soft[3], 1, 1, 1) end
    local other = d.otherCost or 0
    local missing = d.missing or 0
    local otherText = FI.Coins and FI.Coins(other) or tostring(other)
    GameTooltip:AddDoubleLine(tr("Other reagents"), tr(missing > 0 and (otherText .. " + ?") or otherText),
      soft[1], soft[2], soft[3], 1, 1, 1)
    GameTooltip:AddDoubleLine(tr("This material used"), tr(tostring(d.used or 0)), soft[1], soft[2], soft[3], 1, 1, 1)
    if d.reagents then
      for _, g in ipairs(d.reagents) do
        if g and g.id then
          local price = g.price and FI.Coins and FI.Coins(g.price * (g.qty or 1)) or "?"
          local gname = FI.ItemName and FI:ItemName(g.id) or ("Item " .. g.id)
          GameTooltip:AddDoubleLine(tr(("%s x%d"):format(gname, g.qty or 0)), tr(price),
            soft[1], soft[2], soft[3], 1, 1, 1)
        end
      end
    end
  end
  if cand.soldPerDay then
    GameTooltip:AddDoubleLine(tr("Volume / day"), tr(perDay(cand.soldPerDay)), soft[1], soft[2], soft[3], 1, 1, 1)
  end
  if cand.unlisted then
    GameTooltip:AddLine(tr("unlisted: none listed in your latest scan, so this craft cannot beat an active sale."), gold[1], gold[2], gold[3], true)
  elseif cand.noSales then
    GameTooltip:AddLine(tr("no sales: this output has no recorded sales and none listed."), gold[1], gold[2], gold[3], true)
  end
  if cand.bop then
    GameTooltip:AddLine(tr("BoP: this output binds on pickup, so it is valued at the vendor price, not the AH."), gold[1], gold[2], gold[3], true)
  end
  if cand.kind == "untrained" then
    local CRAFTING = FI.Crafting
    if CRAFTING and CRAFTING.RecipeSourceDetail then
      local detail = CRAFTING:RecipeSourceDetail(cand.source)
      if detail and #detail > 0 then
        GameTooltip:AddLine(tr("Recipe source"), gold[1], gold[2], gold[3], true)
        for _, line in ipairs(detail) do
          GameTooltip:AddLine(tr(line), soft[1], soft[2], soft[3])
        end
      end
    end
    local req = cand.reqSkill
    local mine = cand.mySkill
    if req then
      GameTooltip:AddDoubleLine(tr("Required skill"), tr(("%s %d"):format(cand.prof or "?", req)),
        soft[1], soft[2], soft[3], 1, 1, 1)
    else
      GameTooltip:AddLine(tr(("Untrained: learn %s to craft this."):format(cand.prof or "the profession")), gold[1], gold[2], gold[3], true)
    end
    if mine then
      GameTooltip:AddDoubleLine(tr("Your skill"), tr(tostring(mine)), soft[1], soft[2], soft[3], 1, 1, 1)
    elseif cand.trainTier == "other" then
      GameTooltip:AddLine(tr(("You do not have %s."):format(cand.prof or "this profession")), gold[1], gold[2], gold[3], true)
    end
    if cand.trainTier == "trainable" then
      local up = C.up or gold
      GameTooltip:AddLine(tr("Trainable now."), up[1], up[2], up[3], true)
    elseif cand.trainTier == "soon" then
      GameTooltip:AddLine(tr(("Trainable soon: %d more skill."):format(math.max(0, (req or 0) - (mine or 0)))), gold[1], gold[2], gold[3], true)
    elseif cand.trainTier == "far" then
      GameTooltip:AddLine(tr(("Not relevant yet: %d more skill."):format(math.max(0, (req or 0) - (mine or 0)))), gold[1], gold[2], gold[3], true)
    elseif cand.trainTier == "other" then
      GameTooltip:AddLine(tr("Another profession."), gold[1], gold[2], gold[3], true)
    elseif req then
      GameTooltip:AddLine(tr(("Untrained: learn %s to craft this."):format(cand.prof or "the profession")), gold[1], gold[2], gold[3], true)
    end
  elseif cand.kind == "alt" and cand.who then
    GameTooltip:AddLine(tr(("%s knows this recipe."):format(cand.who)), gold[1], gold[2], gold[3], true)
  end
end

local function qualityColor(itemID)
  if itemID and FI.ItemQualityColor then return FI:ItemQualityColor(itemID) end
  local c = C.text or { 1, 1, 1 }
  return c[1], c[2], c[3]
end

local function itemIcon(itemID)
  if itemID and FI.ItemIcon then return FI:ItemIcon(itemID) end
  return 134400
end

local function updateMaterial(r, row)
  if not r or not row then return end
  r.on = row.id == K.matSelected
  if r.bg then r.bg:SetAlpha(r.on and 1 or 0) end
  if r.sub then r.sub:SetAlpha(0) end
  if r.toggle then
    r.toggle:Show()
    r.toggle:SetTexture(row.id == K.matExpanded and MINUS or PLUS)
  end
  if r.icon then
    r.icon:ClearAllPoints()
    r.icon:SetPoint("LEFT", 30, 0)
    r.icon:SetSize(20, 20)
    r.icon:SetTexture(itemIcon(row.id))
  end
  if r.src then r.src:Hide() end
  if r.name then
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.name:SetPoint("RIGHT", r, "RIGHT", NAME_RIGHT, 0)
    r.name:SetText(tr(row.name or ""))
    r.name:SetTextColor(qualityColor(row.id))
  end
  local cells = r.cells or {}
  if cells.count then cells.count:SetText(tr(tostring(row.count or 0))); setColor(cells.count, C.text) end
  if cells.tag then cells.tag:SetText(tr(row.tag or "-")); setColor(cells.tag, C.text) end
  if cells.value then
    if row.value and cells.value.SetMoney then cells.value:SetMoney(row.value); setColor(cells.value, C.text)
    else cells.value:SetText("-"); setColor(cells.value, C.muted) end
  end
  if cells.total then
    if row.total and cells.total.SetMoney then cells.total:SetMoney(row.total); setColor(cells.total, C.text)
    else cells.total:SetText("-"); setColor(cells.total, C.muted) end
  end
  if cells.sold then cells.sold:SetText(tr(perDay(row.soldPerDay))); setColor(cells.sold, C.text) end
end

local function updateAction(r, cand, row)
  if not r or not cand or not row then return end
  r.on = false
  if r.bg then r.bg:SetAlpha(0) end
  if r.sub then r.sub:SetAlpha(1) end
  if r.toggle then r.toggle:Hide() end
  local iconID = cand.rec and cand.rec.o or row.id
  if r.icon then
    r.icon:ClearAllPoints()
    r.icon:SetPoint("LEFT", 50, 0)
    r.icon:SetSize(16, 16)
    r.icon:SetTexture(itemIcon(iconID))
  end
  local label = cand.name or cand.tag or ""
  if cand.kind == "vendor" then label = "Vendor"
  elseif cand.kind == "ah" then label = "AH Direct" end
  local flag = cand.unlisted and "unlisted" or cand.noSales and "no sales" or cand.bop and "BoP"
  local tag = cand.tag or ""
  if cand.kind == "untrained" and cand.skillLabel then tag = cand.skillLabel end
  if r.name then
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 8)
    r.name:SetPoint("RIGHT", r, "RIGHT", NAME_RIGHT, 0)
    r.name:SetText(clipActionText(r.name, tr(label .. (flag and ("  |cff9e998f· " .. flag .. "|r") or ""))))
    r.name:SetTextColor(qualityColor(iconID))
  end
  if r.src then
    if cand.kind == "untrained" then
      local CRAFTING = FI.Crafting
      local source = cand.sourceSummary
        or (CRAFTING and CRAFTING.RecipeSourceSummary and CRAFTING:RecipeSourceSummary(cand.source))
        or "Unknown source"
      local status
      if cand.trainTier == "trainable" then status = "ready now"
      elseif cand.trainTier == "soon" or cand.trainTier == "far" then
        status = ("+%d skill"):format(math.max(0, (cand.reqSkill or 0) - (cand.mySkill or 0)))
      elseif cand.trainTier == "other" then status = "another profession"
      end
      local text = source .. (status and (" · " .. status) or "")
      r.src:SetText(clipActionText(r.src, tr(text)))
      r.src:SetTextColor(TRAIN_COLOR[cand.trainTier or ""] == "muted" and (C.muted or C.soft) or (C.soft or C.text))
      r.src:Show()
    else
      r.src:Hide()
    end
  end
  local cells = r.cells or {}
  if cells.count then cells.count:SetText("") end
  if cells.tag then
    cells.tag:SetText(tr(tag))
    if cand.kind == "untrained" then setColor(cells.tag, trainColor(cand.trainTier))
    else setColor(cells.tag, C.soft) end
  end
  if cand.complete and cand.value then
    if cells.value and cells.value.SetMoney then cells.value:SetMoney(cand.value); setColor(cells.value, C.text) end
    if cells.total and cells.total.SetMoney then cells.total:SetMoney(cand.value * (row.count or 0)); setColor(cells.total, C.text) end
  else
    if cells.value then cells.value:SetText(tr("needs prices")); setColor(cells.value, C.muted) end
    if cells.total then cells.total:SetText("-"); setColor(cells.total, C.muted) end
  end
  if cells.sold then cells.sold:SetText(tr(perDay(cand.soldPerDay))); setColor(cells.sold, C.soft) end
end

local function updateMatRow(r, i)
  local e = K.matDisplay and K.matDisplay[i]
  r.e = e
  if not e or not e.row then
    if r.Hide then r:Hide() end
    return
  end
  if e.kind == "material" then updateMaterial(r, e.row)
  elseif e.cand then updateAction(r, e.cand, e.row) end
end

function K:BuildMaterials(tab)
  local f = CreateFrame("Frame", nil, tab)
  -- leave the Overview / Recipes / Materials bar uncovered
  f:SetPoint("TOPLEFT", 0, -46)
  f:SetPoint("BOTTOMRIGHT", 0, 0)
  self.matFrame = f

  self.matFilterBar = CreateFrame("Frame", nil, f)
  self.matFilterBar:SetPoint("TOPLEFT", 16, -6)
  self.matFilterBar:SetSize(560, 26)
  self.showUntrainedToggle = W.Toggle(self.matFilterBar, "Show untrained", function(on)
    K.showUntrained = on and true or false
    K:Refresh("untrained")
  end)
  self.showUntrainedToggle:SetPoint("LEFT")
  if self.showUntrainedToggle.SetOn then self.showUntrainedToggle:SetOn(self.showUntrained ~= false) end
  self.untrainedChoice = W.Choice(self.matFilterBar, { "My professions", "All professions" }, "seg", function(v)
    K.untrained = (v == "All professions") and "all" or "mine"
    K:Refresh("scope")
  end, 26)
  self.untrainedChoice:SetPoint("LEFT", self.showUntrainedToggle, "RIGHT", 12, 0)
  self.untrainedChoice:Select(self.untrained == "all" and "All professions" or "My professions")

  local hint = W.Text(f, 11, C.muted)
  hint:SetText(tr("Click a column header to sort"))
  hint:SetPoint("TOPRIGHT", -18, -13)
  self.matHint = hint

  local only = W.Button(f, "Profitable only", nil, 26, "pill")
  only:SetPoint("TOPRIGHT", -16, 30)
  only:SetScript("OnClick", function(self)
    K.matOnlyProfit = not K.matOnlyProfit
    self:SetSelected(K.matOnlyProfit)
    K:Refresh("profit")
  end)
  self.matProfitBtn = only

  local search = W.EditBox(f, 150, "Search")
  search:SetPoint("RIGHT", only, "LEFT", -12, 0)
  search:HookScript("OnTextChanged", function(self)
    local text = (self.GetText and self:GetText() or ""):lower()
    if text == (K.matSearch or "") then return end
    K.matSearch = text
    if FI.Debounce then FI:Debounce("craftmatsearch", 0.2, function() K:Refresh("search") end)
    else K:Refresh("search") end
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
  self.matHeaders = W.SortHeaders(head, cols, self.matSort, function() K:Refresh("sort") end)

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

function K:RefreshMaterials(reason)
  if not self.matFrame or not FI.Crafting then return end
  local t0 = debugprofilestop and debugprofilestop() or 0
  if self.showUntrained == nil then self.showUntrained = true end
  if self.showUntrainedToggle and self.showUntrainedToggle.SetOn then
    self.showUntrainedToggle:SetOn(self.showUntrained ~= false)
  end
  if self.untrainedChoice then
    local showScope = self.showUntrained ~= false
    if self.untrainedChoice.SetShown then self.untrainedChoice:SetShown(showScope)
    elseif self.untrainedChoice.SetAlpha then self.untrainedChoice:SetAlpha(showScope and 1 or 0.35) end
    if showScope and self.untrainedChoice.Select then
      -- Select only paints the current choice; it does not fire the pick callback.
      self.untrainedChoice:Select(self.untrained == "all" and "All professions" or "My professions")
    end
  end
  if self.matProfitBtn and self.matProfitBtn.SetSelected then
    self.matProfitBtn:SetSelected(self.matOnlyProfit and true or false)
  end
  local all = FI.Crafting:MaterialRows({
    untrained = self.untrained,
    showUntrained = self.showUntrained ~= false,
  }) or {}
  local rows = {}
  local names = {}
  local search = self.matSearch or ""
  local profitable = 0
  for _, r in ipairs(all) do
    if r and r.id then names[r.id] = r.name end
    if r and r.profitable then profitable = profitable + 1 end
    local ok = r and true or false
    if ok and self.matOnlyProfit and not r.profitable then ok = false end
    if ok and search ~= "" and not (r.name and r.name:lower():find(search, 1, true)) then ok = false end
    if ok then rows[#rows + 1] = r end
  end
  local st = self.matSort or { sort = "total", dir = -1 }
  local get = ({
    count = function(r) return r.count end,
    value = function(r) return r.value end,
    total = function(r) return r.total end,
    sold = function(r) return r.soldPerDay end,
    tag = function(r) return r.tag end,
    name = function(r) return r.name end,
  })[st.sort]
  if FI.Crafting.SortMaterialRows then FI.Crafting:SortMaterialRows(rows, st.sort, st.dir, get)
  elseif W.SortRows then W.SortRows(rows, st.sort, st.dir, get) end
  self.matRows = rows
  if MONEY.value and MONEY.value.Fit then MONEY.value:Fit(rows, "value") end
  if MONEY.total and MONEY.total.Fit then MONEY.total:Fit(rows, "total") end
  local fkey = tostring(st.sort) .. tostring(st.dir) .. search .. tostring(self.untrained)
    .. tostring(self.showUntrained ~= false) .. tostring(self.matOnlyProfit and true or false)
  if self.matList and fkey ~= self.lastMatFilter then self.matList.offset = 0; self.lastMatFilter = fkey end
  self:BuildMaterialsDisplay()
  local key = FI.Crafting.MaterialsDisplayKey and FI.Crafting:MaterialsDisplayKey(
    self.matDisplay, self.matExpanded, st.sort .. tostring(st.dir), search, self.untrained,
    tostring(self.showUntrained ~= false) .. tostring(self.matOnlyProfit and true or false))
  local skipped = key and key == self.lastMatDisplayKey
  if not skipped and self.matList then self.matList:SetCount(#(self.matDisplay or {})) end
  self.lastMatDisplayKey = key

  if self.matEmpty then
    if #all == 0 then
      self.matEmpty:SetText(tr("No crafting materials in your bags.\nTrade goods and reagents show up here, with the best of vendor, AH, and crafts."))
      self.matEmpty:Show()
    elseif #rows == 0 then
      self.matEmpty:SetText(tr(self.matOnlyProfit and "No profitable crafting materials right now with these filters." or "No materials match."))
      self.matEmpty:Show()
    else
      self.matEmpty:Hide()
    end
  end
  if self.matFooter then
    local scope = self.showUntrained == false and "hidden"
      or (self.untrained == "all" and "all professions" or "your professions")
    local cut = FI.CutText and FI:CutText() or ""
    self.matFooter:SetText(tr(("%d materials  ·  %d profitable to craft  ·  value/ea is per unit of the bag item  ·  AH and crafts after the %s AH cut  ·  untrained recipes: %s"):format(#all, profitable, cut, scope)))
  end
  if FI.Crafting.NoteMatTick then
    local bags = {}
    for _, r in ipairs(all) do if r and r.id then bags[r.id] = r.count end end
    FI.Crafting:NoteMatTick({
      reason = reason or self.matRefreshReason or "refresh",
      bags = bags,
      bagCount = #all,
      names = names,
      rows = #rows,
      skipped = skipped,
      ms = debugprofilestop and (debugprofilestop() - t0) or 0,
      display = FI.Crafting.MaterialsDisplayLines and FI.Crafting:MaterialsDisplayLines(self.matDisplay) or {},
    })
  end
  self.matRefreshReason = nil
end
