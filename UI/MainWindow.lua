local _, ns = ...
local L, W = ns.L, ns.W

local WIN_W, WIN_H = 860, 470
local LIST_W = 210
local LINE_H = 16
local LVL_W, TIME_W, DATE_W = 34, 72, 90
local MAX_EXTRA_COLS = 4

local win, tabs, pages = nil, {}, {}
local selectedKey

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

local function SortedCharKeys()
  local keys = {}
  for k in pairs(AFKTrackerDB.chars) do table.insert(keys, k) end
  table.sort(keys, function(a, b)
    local ca, cb = AFKTrackerDB.chars[a], AFKTrackerDB.chars[b]
    return (ca.total.played or 0) > (cb.total.played or 0)
  end)
  return keys
end

local function Text(parent, template, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

-- Simple pool of font strings for table-like content.
local function NewPool(parent)
  return { parent = parent, items = {}, used = 0 }
end
local function PoolReset(pool)
  for _, fs in ipairs(pool.items) do fs:Hide(); fs:ClearAllPoints() end
  pool.used = 0
end
local function PoolGet(pool, template, justify)
  pool.used = pool.used + 1
  local fs = pool.items[pool.used]
  if not fs then
    fs = Text(pool.parent)
    pool.items[pool.used] = fs
  end
  fs:SetFontObject(template or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWidth(0)
  fs:Show()
  return fs
end

--------------------------------------------------------------------------------
-- Overview page
--------------------------------------------------------------------------------

local ov = {}

local function LevelColumns()
  local cols = {
    { key = "played", label = L.ROW_PLAYED },
    { key = "net",    label = L.ROW_NET },
    { key = "afk",    label = L.ROW_AFK },
  }
  local extra = 0
  for _, row in ipairs(ns.ROWS) do
    if extra < MAX_EXTRA_COLS and ns.settings.rows[row.key]
       and row.key ~= "played" and row.key ~= "net" and row.key ~= "afk" then
      table.insert(cols, row)
      extra = extra + 1
    end
  end
  return cols
end

local function RefreshCharList()
  local keys = SortedCharKeys()
  if not selectedKey or not AFKTrackerDB.chars[selectedKey] then
    selectedKey = ns.charKey or keys[1]
  end

  local sum = { played = 0, afk = 0 }
  for i, key in ipairs(keys) do
    local c = AFKTrackerDB.chars[key]
    sum.played = sum.played + (c.total.played or 0)
    sum.afk = sum.afk + (c.total.afk or 0)

    local b = ov.charButtons[i]
    if not b then
      b = CreateFrame("Button", nil, ov.listContent)
      b:SetHeight(32)
      b:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
      b:SetPoint("RIGHT", ov.listContent, "RIGHT", 0, 0)
      b.hl = b:CreateTexture(nil, "BACKGROUND")
      b.hl:SetAllPoints()
      b.hl:SetColorTexture(1, 1, 1, 0.08)
      b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
      b.name = Text(b, "GameFontHighlight")
      b.name:SetPoint("TOPLEFT", 4, -2)
      b.sub = Text(b, "GameFontDisableSmall")
      b.sub:SetPoint("BOTTOMLEFT", 4, 3)
      b:SetScript("OnClick", function(self)
        selectedKey = self.key
        ns.RefreshMainWindow()
      end)
      ov.charButtons[i] = b
    end
    b.key = key
    b.name:SetText(string.format("%s  |cff999999%d|r", c.name or key, c.level or 0))
    b.sub:SetText(string.format("%s  |  %s %s",
      ns.FormatTime(c.total.played), L.ROW_AFK, ns.FormatTime(c.total.afk)))
    b.hl:SetShown(key == selectedKey)
    b:Show()
  end
  for i = #keys + 1, #ov.charButtons do ov.charButtons[i]:Hide() end
  ov.listContent:SetHeight(math.max(1, #keys * 32))

  ov.allLine:SetText(string.format("%s:  %s %s   %s %s   %s %s",
    L.ALL_CHARACTERS,
    L.ROW_PLAYED, ns.FormatTime(sum.played),
    L.ROW_AFK, ns.FormatTime(sum.afk),
    L.ROW_NET, ns.FormatTime(math.max(0, sum.played - sum.afk))))
end

local function RefreshDetail()
  local char = selectedKey and AFKTrackerDB.chars[selectedKey]
  PoolReset(ov.pool)
  if not char then
    ov.title:SetText("")
    ov.sub:SetText("")
    ov.totals:SetText("")
    ov.avg:SetText("")
    ov.deleteBtn:Hide()
    return
  end

  ov.title:SetText(string.format("%s - %s  (%s %d)", char.name or "?", char.realm or "?", L.COL_LEVEL, char.level or 0))
  ov.sub:SetText(string.format(L.TRACKING_SINCE, ns.FormatDate(char.trackingSince)))
  ov.totals:SetText(string.format("%s %s   %s %s   %s %s",
    L.ROW_PLAYED, ns.FormatTime(char.total.played),
    L.ROW_AFK, ns.FormatTime(char.total.afk),
    L.ROW_NET, ns.FormatTime(ns.GetValue(char.total, "net"))))
  ov.deleteBtn:SetShown(selectedKey ~= ns.charKey)

  -- Level table
  local cols = LevelColumns()
  local pool, content = ov.pool, ov.tableContent
  local x = 0
  local function Cell(text, width, y, template, justify)
    local fs = PoolGet(pool, template, justify)
    fs:SetWidth(width)
    fs:SetPoint("TOPLEFT", content, "TOPLEFT", x, y)
    fs:SetText(text)
    x = x + width
  end

  -- header
  x = 0
  Cell(L.LEVEL_SHORT, LVL_W, 0, "GameFontNormalSmall", "LEFT")
  for _, col in ipairs(cols) do Cell(col.label, TIME_W, 0, "GameFontNormalSmall", "RIGHT") end
  Cell(L.REACHED, DATE_W, 0, "GameFontNormalSmall", "RIGHT")

  local levels = {}
  for lvl in pairs(char.levels) do table.insert(levels, lvl) end
  table.sort(levels)

  local finished, sumPlayed, sumNet = 0, 0, 0
  local y = -LINE_H - 2
  for _, lvl in ipairs(levels) do
    local rec = char.levels[lvl]
    local isCurrent = (lvl == char.level) and not rec.finish
    local tmpl = isCurrent and "GameFontNormalSmall" or "GameFontHighlightSmall"
    x = 0
    Cell(tostring(lvl) .. (rec.partial and "*" or ""), LVL_W, y, tmpl, "LEFT")
    for _, col in ipairs(cols) do
      Cell(ns.FormatTime(ns.GetValue(rec, col.key)), TIME_W, y, tmpl, "RIGHT")
    end
    local fin
    if isCurrent then fin = L.CURRENT
    elseif rec.finish and rec.finish > 0 then fin = date("%d.%m.%y", rec.finish)
    else fin = "-" end
    Cell(fin, DATE_W, y, tmpl, "RIGHT")
    y = y - LINE_H

    if rec.finish and rec.finish > 0 and not rec.partial then
      finished = finished + 1
      sumPlayed = sumPlayed + ns.GetValue(rec, "played")
      sumNet = sumNet + ns.GetValue(rec, "net")
    end
  end
  if #levels == 0 then
    x = 0
    Cell(L.NO_LEVELS, 300, y, "GameFontDisableSmall", "LEFT")
    y = y - LINE_H
  end
  content:SetHeight(-y + 4)

  if finished > 0 then
    ov.avg:SetText(string.format(L.AVG_LEVEL,
      ns.FormatTime(sumPlayed / finished), ns.FormatTime(sumNet / finished)))
  else
    ov.avg:SetText("")
  end
end

local function BuildOverview(page)
  ov.allLine = Text(page, "GameFontHighlight")
  ov.allLine:SetPoint("TOPLEFT", 4, -2)

  -- character list (left)
  local listBox = W.CreatePanel(nil, page, LIST_W, 10)
  W.ApplyBackdrop(listBox, 0.4)
  listBox:SetPoint("TOPLEFT", 0, -24)
  listBox:SetPoint("BOTTOMLEFT", 0, 0)
  local sf, content = W.CreateScrollArea(listBox)
  sf:SetPoint("TOPLEFT", 6, -6)
  sf:SetPoint("BOTTOMRIGHT", -26, 6)
  content:SetWidth(LIST_W - 32)
  ov.listContent = content
  ov.charButtons = {}

  -- detail (right)
  local detail = CreateFrame("Frame", nil, page)
  detail:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 12, 0)
  detail:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)

  ov.title = Text(detail, "GameFontNormalLarge")
  ov.title:SetPoint("TOPLEFT", 0, -2)
  ov.sub = Text(detail, "GameFontDisableSmall")
  ov.sub:SetPoint("TOPLEFT", ov.title, "BOTTOMLEFT", 0, -4)
  ov.totals = Text(detail, "GameFontHighlight")
  ov.totals:SetPoint("TOPLEFT", ov.sub, "BOTTOMLEFT", 0, -8)

  ov.deleteBtn = W.CreateButton(detail, L.DELETE_CHAR, 130, 20)
  ov.deleteBtn:SetPoint("TOPRIGHT", detail, "TOPRIGHT", 0, 0)
  ov.deleteBtn:SetScript("OnClick", function()
    local char = AFKTrackerDB.chars[selectedKey]
    if char then StaticPopup_Show("AFKTRACKER_DELETE_CHAR", char.name or selectedKey) end
  end)

  local hint = Text(detail, "GameFontDisableSmall")
  hint:SetPoint("BOTTOMLEFT", 0, 0)
  hint:SetPoint("BOTTOMRIGHT", 0, 0)
  hint:SetText(L.PARTIAL_HINT)
  hint:SetWordWrap(true)

  ov.avg = Text(detail, "GameFontHighlightSmall")
  ov.avg:SetPoint("BOTTOMLEFT", hint, "TOPLEFT", 0, 6)

  local tsf, tcontent = W.CreateScrollArea(detail)
  tsf:SetPoint("TOPLEFT", ov.totals, "BOTTOMLEFT", 0, -12)
  tsf:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -24, 50)
  ov.tableContent = tcontent
  ov.pool = NewPool(tcontent)
end

StaticPopupDialogs["AFKTRACKER_DELETE_CHAR"] = {
  text = L.DELETE_CONFIRM,
  button1 = YES or "Yes",
  button2 = NO or "No",
  OnAccept = function()
    if selectedKey and selectedKey ~= ns.charKey then
      AFKTrackerDB.chars[selectedKey] = nil
      selectedKey = nil
      ns.RefreshMainWindow()
    end
  end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

--------------------------------------------------------------------------------
-- Settings page
--------------------------------------------------------------------------------

local checkboxes = {}

local function SettingChanged()
  ns.UpdateDisplayLayout()
  ns.UpdateDisplayVisibility()
end

local function BuildSettings(page)
  local s = ns.settings
  local function Header(text, x, y)
    local fs = Text(page, "GameFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
  end
  local function Check(label, x, y, get, set, tip)
    local cb = W.CreateCheckbox(page, label, get, function(v) set(v); SettingChanged() end, tip)
    cb:SetPoint("TOPLEFT", x, y)
    table.insert(checkboxes, cb)
    return cb
  end

  -- General
  local x, y = 0, -4
  Header(L.SET_GENERAL, x, y); y = y - 22
  Check(L.SET_SHOW_HUD, x, y, function() return s.showHUD end, function(v) s.showHUD = v end); y = y - 26
  Check(L.SET_LOCK_HUD, x, y, function() return s.lockHUD end, function(v) s.lockHUD = v end); y = y - 26
  Check(L.SET_COMBAT_HIDE, x, y, function() return s.hideInCombat end, function(v) s.hideInCombat = v end); y = y - 26
  Check(L.SET_PERCENT, x, y, function() return s.showPercent end, function(v) s.showPercent = v end); y = y - 26
  Check(L.SET_SILENT, x, y, function() return s.silentPlayed end, function(v) s.silentPlayed = v end); y = y - 26
  Check(L.SET_AFK_LEAD, x, y, function() return s.afkLead end, function(v) s.afkLead = v end, L.SET_AFK_LEAD_TIP); y = y - 40

  local b1 = W.CreateButton(page, L.RESET_HUD, 170, 22)
  b1:SetPoint("TOPLEFT", x, y)
  b1:SetScript("OnClick", ns.ResetDisplayPosition)
  local b2 = W.CreateButton(page, L.RESET_SESSION, 170, 22)
  b2:SetPoint("LEFT", b1, "RIGHT", 8, 0)
  b2:SetScript("OnClick", ns.ResetSession)

  -- Columns
  x, y = 0, -280
  Header(L.SET_COLUMNS, x, y); y = y - 22
  for _, col in ipairs(ns.COLUMNS) do
    local key = col.key
    Check(col.label, x, y, function() return s.columns[key] end, function(v) s.columns[key] = v end)
    x = x + 130
  end

  -- Rows (two columns on the right)
  local x0 = 450
  y = -4
  Header(L.SET_ROWS, x0, y); y = y - 22
  local half = math.ceil(#ns.ROWS / 2)
  for i, row in ipairs(ns.ROWS) do
    local key = row.key
    local cx = (i <= half) and x0 or (x0 + 190)
    local cy = y - ((i - 1) % half) * 26
    Check(row.label, cx, cy, function() return s.rows[key] end, function(v) s.rows[key] = v end)
  end
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------

local function SelectTab(name)
  for key, page in pairs(pages) do page:SetShown(key == name) end
  for key, tab in pairs(tabs) do
    if key == name then tab:LockHighlight() else tab:UnlockHighlight() end
  end
  win.activeTab = name
  if name == "settings" then
    for _, cb in ipairs(checkboxes) do cb:Refresh() end
  end
  ns.RefreshMainWindow()
end

local function CreateMainWindow()
  win = W.CreatePanel("AFKTrackerMainWindow", UIParent, WIN_W, WIN_H)
  win:SetPoint("CENTER")
  win:SetFrameStrata("DIALOG")
  win:SetToplevel(true)
  W.MakeMovable(win)
  win:Hide()
  table.insert(UISpecialFrames, "AFKTrackerMainWindow") -- close with ESC
  W.CreateCloseButton(win)

  local title = Text(win, "GameFontNormal")
  title:SetPoint("TOPLEFT", 12, -10)
  title:SetText(L.ADDON_NAME)

  local tabDefs = { { "overview", L.TAB_OVERVIEW }, { "settings", L.TAB_SETTINGS } }
  local prev
  for _, def in ipairs(tabDefs) do
    local b = W.CreateButton(win, def[2], 120, 20)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0)
    else b:SetPoint("TOPLEFT", 120, -6) end
    b:SetScript("OnClick", function() SelectTab(def[1]) end)
    tabs[def[1]] = b
    prev = b

    local page = CreateFrame("Frame", nil, win)
    page:SetPoint("TOPLEFT", 12, -36)
    page:SetPoint("BOTTOMRIGHT", -12, 12)
    pages[def[1]] = page
  end

  BuildOverview(pages.overview)
  BuildSettings(pages.settings)

  -- Live refresh while the overview is visible (once per second).
  local elapsed = 0
  win:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed >= 1 then
      elapsed = 0
      if win.activeTab == "overview" then ns.RefreshMainWindow() end
    end
  end)

  SelectTab("overview")
end

function ns.RefreshMainWindow()
  if not win or not win:IsShown() then return end
  if win.activeTab == "overview" then
    RefreshCharList()
    RefreshDetail()
  end
end

function ns.ShowMainWindow(tab)
  if not win then CreateMainWindow() end
  win:Show()
  SelectTab(tab or win.activeTab or "overview")
end

function ns.ToggleMainWindow()
  if win and win:IsShown() then win:Hide() else ns.ShowMainWindow() end
end

--------------------------------------------------------------------------------
-- Entry in the game's options (Esc > Options > AddOns)
--------------------------------------------------------------------------------

function ns.RegisterSettingsPanel()
  local panel = CreateFrame("Frame")
  panel.name = L.ADDON_NAME
  local t = Text(panel, "GameFontNormalLarge")
  t:SetPoint("TOPLEFT", 16, -16)
  t:SetText(L.ADDON_NAME)
  local b = W.CreateButton(panel, L.OPEN_WINDOW, 180, 24)
  b:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -12)
  b:SetScript("OnClick", function()
    if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
    ns.ShowMainWindow("settings")
  end)

  if Settings and Settings.RegisterCanvasLayoutCategory then
    pcall(function()
      local cat = Settings.RegisterCanvasLayoutCategory(panel, L.ADDON_NAME)
      Settings.RegisterAddOnCategory(cat)
    end)
  elseif InterfaceOptions_AddCategory then
    pcall(InterfaceOptions_AddCategory, panel)
  end
end
