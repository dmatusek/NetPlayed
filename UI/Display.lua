local _, ns = ...
local L, W = ns.L, ns.W

-- Compact, plain text display: one row per enabled time type, one column per
-- enabled scope (Level / Total / Session).

local PAD = 8
local LINE_H = 14
local VALUE_W = 64
local VALUE_W_PCT = 96
local GEAR_SIZE = 12
local GEAR_SPACE = GEAR_SIZE + 4  -- extra width on the right for the gear
local GEAR_ALPHA = 0.35
local GEAR_TEXTURE = "Interface\\AddOns\\NetPlayed\\media\\gear"

local f
local headLine -- thin line below the column names
local pool = {}
local layout = { rows = {}, cols = {} }

local function FS(i, template)
  local fs = pool[i]
  if not fs then
    fs = f:CreateFontString(nil, "OVERLAY")
    pool[i] = fs
  end
  fs:SetFontObject(template)
  fs:ClearAllPoints()
  fs:Show()
  return fs
end

local function SavePosition()
  local point, _, relPoint, x, y = f:GetPoint()
  ns.settings.hudPos = { point, relPoint, x, y }
end

local function ApplyPosition()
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
  if f then ApplyPosition() end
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
  local atMax = ns.char and (ns.char.level or 0) >= ns.MAX_LEVEL
  for _, col in ipairs(ns.COLUMNS) do
    if s.columns[col.key] and (col.key ~= "tomax" or atMax) then
      table.insert(layout.cols, col)
    end
  end

  local valueW = s.showPercent and VALUE_W_PCT or VALUE_W
  local i = 0
  local labelW = 0

  -- Header line
  local headers = {}
  for c, col in ipairs(layout.cols) do
    i = i + 1
    local fs = FS(i, "GameFontNormalSmall")
    fs:SetJustifyH("RIGHT")
    fs:SetWidth(valueW)
    fs:SetText((col.key == "level" and atMax) and L.COL_ATMAX or col.label)
    headers[c] = fs
  end

  -- Data lines
  layout.cells = {}
  for r, row in ipairs(layout.rows) do
    i = i + 1
    local lbl = FS(i, "GameFontHighlightSmall")
    lbl:SetJustifyH("LEFT")
    lbl:SetWidth(0)
    lbl:SetText(row.label)
    labelW = math.max(labelW, lbl:GetStringWidth())
    local cells = { label = lbl }
    for c = 1, #layout.cols do
      i = i + 1
      local fs = FS(i, "GameFontHighlightSmall")
      fs:SetJustifyH("RIGHT")
      fs:SetWidth(valueW)
      cells[c] = fs
    end
    layout.cells[r] = cells
  end

  labelW = math.ceil(labelW) + 6
  local hasHeader = #layout.cols > 1
  local y = -PAD
  for c, fs in ipairs(headers) do
    if hasHeader then
      fs:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + labelW + (c - 1) * valueW, y)
    else
      fs:Hide()
    end
  end
  headLine:SetShown(hasHeader)
  if hasHeader then
    y = y - LINE_H
    headLine:ClearAllPoints()
    headLine:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
    headLine:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD - GEAR_SPACE, y)
    y = y - 4
  end

  for _, cells in ipairs(layout.cells) do
    cells.label:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
    for c = 1, #layout.cols do
      cells[c]:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + labelW + (c - 1) * valueW, y)
    end
    y = y - LINE_H
  end

  f:SetSize(PAD * 2 + labelW + #layout.cols * valueW + GEAR_SPACE, -y + PAD - 2)
  f:SetScale(s.hudScale or 1)
  ns.UpdateDisplay()
end

local function BucketFor(colKey)
  if colKey == "level" then return ns.CurrentLevelRecord()
  elseif colKey == "tomax" then return (ns.MaxLevelBuckets(ns.char))
  elseif colKey == "total" then return ns.char and ns.char.total
  else return ns.session end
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
      layout.cells[r][c]:SetText(text)
    end
  end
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
  W.ApplyBackdrop(f, 0.6)
  f:SetFrameStrata("LOW")
  headLine = f:CreateTexture(nil, "ARTWORK")
  headLine:SetColorTexture(1, 0.82, 0, 0.25)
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

  f:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then ns.ToggleMainWindow() end
  end)
  ApplyPosition()
  ns.UpdateDisplayLayout()
  ns.UpdateDisplayVisibility()
end
