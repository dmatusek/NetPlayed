local _, ns = ...
local L, W = ns.L, ns.W

-- Compact, plain text display: one row per enabled time type, one column per
-- enabled scope (Level / Total / Session).

local PAD = 9
local LINE_H = 15
local VALUE_W = 64      -- minimum column width; columns grow with their content
local VALUE_W_PCT = 96
local COL_GAP = 14
local GEAR_SIZE = 12
local GEAR_SPACE = GEAR_SIZE + 4  -- extra width on the right for the gear
local GEAR_ALPHA = 0          -- only visible while the mouse is over the display
local GEAR_ALPHA_HOVER = 0.6

-- Calm hierarchy: values stand out, labels and zero values step back.
local COLOR_TITLE = { 0.6, 0.6, 0.6 }
local COLOR_HEADER = { 1, 0.82, 0 }
local COLOR_LABEL = { 0.75, 0.75, 0.75 }
local COLOR_VALUE = { 1, 1, 1 }
local COLOR_ZERO = { 0.5, 0.5, 0.5 }
local GEAR_TEXTURE = "Interface\\AddOns\\NetPlayed\\media\\gear"

local f
local headLine -- thin line below the column names
local pool = {}
local layout = { rows = {}, cols = {} }

local function FS(i, template, color)
  local fs = pool[i]
  if not fs then
    fs = f:CreateFontString(nil, "OVERLAY")
    pool[i] = fs
  end
  fs:SetFontObject(template)
  fs:SetTextColor(unpack(color))
  fs:ClearAllPoints()
  fs:Show()
  return fs
end

local function SavePosition()
  local point, _, relPoint, x, y = f:GetPoint()
  ns.settings.hudPos = { point, relPoint, x, y }
end

function ns.ApplyDisplayPosition()
  if not f then return end
  f:ClearAllPoints()
  local p = ns.settings.hudPos
  if p then
    f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -220, -220)
  end
end

function ns.ResetDisplayPosition()
  ns.settings.hudPos = nil
  ns.ApplyDisplayPosition()
end

-- Places the columns by their current widths. Cells are anchored at their right
-- edge and have no fixed width, so long values never wrap.
local function ArrangeColumns()
  local x = PAD + layout.labelW
  for c = 1, #layout.cols do
    x = x + layout.widths[c]
    layout.headers[c]:SetPoint("TOPRIGHT", f, "TOPLEFT", x, -PAD)
    for r, cells in ipairs(layout.cells) do
      cells[c]:SetPoint("TOPRIGHT", f, "TOPLEFT", x, layout.rowY[r])
    end
  end
  f:SetWidth(x + PAD + GEAR_SPACE)
end

-- Widens columns whose content no longer fits. They only shrink again with the
-- next layout, so the display doesn't jitter while the times tick.
local function FitColumns()
  local changed = false
  for c = 1, #layout.cols do
    local w = layout.headers[c]:GetStringWidth()
    for _, cells in ipairs(layout.cells) do w = math.max(w, cells[c]:GetStringWidth()) end
    w = math.ceil(w) + COL_GAP
    if w > layout.widths[c] then
      layout.widths[c] = w
      changed = true
    end
  end
  if changed then ArrangeColumns() end
end

function ns.UpdateDisplayLayout()
  if not f then return end
  local s = ns.settings
  for _, fs in ipairs(pool) do fs:Hide() end
  wipe(layout.rows); wipe(layout.cols)

  for _, row in ipairs(ns.ROWS) do
    if s.rows[row.key] then table.insert(layout.rows, row) end
  end
  -- "To 60" only exists at max level; there the level column is "At 60".
  local char = ns.ViewChar()
  local atMax = char and (char.level or 0) >= ns.MAX_LEVEL
  for _, col in ipairs(ns.COLUMNS) do
    if s.columns[col.key] and (col.key ~= "tomax" or atMax) then
      table.insert(layout.cols, col)
    end
  end

  local valueW = s.showPercent and VALUE_W_PCT or VALUE_W
  local i = 0
  local labelW = 0

  -- Header line: addon name on the left, then the column names
  i = i + 1
  local title = FS(i, "GameFontNormalSmall", COLOR_TITLE)
  title:SetJustifyH("LEFT")
  title:SetWidth(0)
  title:SetText(L.ADDON_NAME)
  labelW = title:GetStringWidth()
  local headers = {}
  for c, col in ipairs(layout.cols) do
    i = i + 1
    local fs = FS(i, "GameFontNormalSmall", COLOR_HEADER)
    fs:SetJustifyH("RIGHT")
    fs:SetWidth(0)
    fs:SetText((col.key == "level" and atMax) and L.COL_ATMAX or col.label)
    headers[c] = fs
  end

  -- Data lines
  layout.cells = {}
  for r, row in ipairs(layout.rows) do
    i = i + 1
    local lbl = FS(i, "GameFontHighlightSmall", COLOR_LABEL)
    lbl:SetJustifyH("LEFT")
    lbl:SetWidth(0)
    lbl:SetText(row.label)
    labelW = math.max(labelW, lbl:GetStringWidth())
    local cells = { label = lbl }
    for c = 1, #layout.cols do
      i = i + 1
      local fs = FS(i, "GameFontHighlightSmall", COLOR_VALUE)
      fs:SetJustifyH("RIGHT")
      fs:SetWidth(0)
      cells[c] = fs
    end
    layout.cells[r] = cells
  end

  layout.labelW = math.ceil(labelW) + 6
  layout.headers, layout.widths, layout.rowY = headers, {}, {}
  for c = 1, #layout.cols do layout.widths[c] = valueW end
  local y = -PAD
  title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
  y = y - LINE_H
  headLine:ClearAllPoints()
  headLine:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
  headLine:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD - GEAR_SPACE, y)
  y = y - 5

  for r, cells in ipairs(layout.cells) do
    cells.label:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
    layout.rowY[r] = y
    y = y - LINE_H
  end

  f:SetHeight(-y + PAD - 2)
  ArrangeColumns()
  f:SetScale(s.hudScale or 1)
  ns.UpdateDisplay()
end

local function BucketFor(colKey)
  local char = ns.ViewChar()
  if colKey == "level" then return ns.ViewLevelRecord()
  elseif colKey == "tomax" then return (ns.MaxLevelBuckets(char))
  elseif colKey == "total" then return char and char.total
  else return ns.ViewSession() end
end

function ns.UpdateDisplay()
  if not f or not f:IsShown() or not layout.cells then return end
  local showPct = ns.settings.showPercent
  for c, col in ipairs(layout.cols) do
    local bucket = BucketFor(col.key)
    local played = ns.GetValue(bucket, "played")
    for r, row in ipairs(layout.rows) do
      local v = ns.GetValue(bucket, row.key)
      local text = ns.FormatValue(row, v)
      if not bucket then
        text = "-" -- e.g. "To 60" until the first /played sync
      elseif showPct and row.key ~= "played" and row.kind ~= "money" then
        local pct = played > 0 and (v / played * 100) or 0
        text = string.format("%s |cff999999%2.0f%%|r", text, pct)
      end
      local cell = layout.cells[r][c]
      cell:SetText(text)
      cell:SetTextColor(unpack((bucket and v > 0) and COLOR_VALUE or COLOR_ZERO))
    end
  end
  FitColumns()
end

function ns.UpdateDisplayVisibility()
  if not f then return end
  local s = ns.settings
  local hide = not s.showHUD or (s.hideInCombat and InCombatLockdown and InCombatLockdown())
  f:SetShown(not hide)
  if not hide then ns.UpdateDisplay() end
end

function ns.CreateDisplay()
  if f then return end
  f = W.CreatePanel("NetPlayedDisplay", UIParent, 200, 60)
  W.ApplyBackdrop(f, 0.65)
  if f.SetBackdropBorderColor then f:SetBackdropBorderColor(0.4, 0.4, 0.45, 0.6) end
  -- Faint light from above instead of a flat background
  local sheen = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  sheen:SetPoint("TOPLEFT", 3, -3)
  sheen:SetPoint("BOTTOMRIGHT", -3, 3)
  W.SetGradient(sheen, "VERTICAL", { 1, 1, 1, 0 }, { 1, 1, 1, 0.06 })
  f:SetFrameStrata("LOW")
  headLine = f:CreateTexture(nil, "ARTWORK")
  W.SetGradient(headLine, "HORIZONTAL", { 1, 0.82, 0, 0.4 }, { 1, 0.82, 0, 0 })
  headLine:SetHeight(1)
  W.MakeMovable(f, SavePosition)
  f.canMove = function() return not ns.settings.lockHUD end
  -- Small gear in the top right corner: opens the settings.
  local gear = CreateFrame("Button", nil, f)
  gear:SetSize(GEAR_SIZE, GEAR_SIZE)
  gear:SetPoint("TOPRIGHT", f, "TOPRIGHT", -5, -5)
  local tex = gear:CreateTexture(nil, "ARTWORK")
  tex:SetAllPoints()
  tex:SetTexture(GEAR_TEXTURE)
  tex:SetVertexColor(0.7, 0.75, 0.8)
  gear:SetAlpha(GEAR_ALPHA)
  gear:SetScript("OnClick", function() ns.ShowMainWindow("settings") end)
  gear:SetScript("OnEnter", function(self)
    self:SetAlpha(1)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L.TAB_SETTINGS, 1, 1, 1)
    GameTooltip:Show()
  end)
  gear:SetScript("OnLeave", function(self)
    self:SetAlpha(GEAR_ALPHA)
    GameTooltip:Hide()
  end)

  f:SetScript("OnEnter", function() gear:SetAlpha(GEAR_ALPHA_HOVER) end)
  f:SetScript("OnLeave", function() gear:SetAlpha(GEAR_ALPHA) end)
  f:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then ns.ToggleMainWindow() end
  end)
  ns.ApplyDisplayPosition()
  ns.UpdateDisplayLayout()
  ns.UpdateDisplayVisibility()
end
