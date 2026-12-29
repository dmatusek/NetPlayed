local _, ns = ...
local L, W = ns.L, ns.W

local WIN_W, WIN_H = 966, 524
local LIST_W = 236
local PAGE_PAD = 8      -- window edge to content
local INSET_PAD = 12    -- inset edge to its content
local INSET_TOP = -36   -- insets start below the portrait
local CELL_PAD = 4      -- table text to the edge of the row shading
local LINE_H = 16
local LVL_W, VAL_W, DATE_W = 56, 84, 80
local SCROLLBAR_W = 24

local win, tabs, pages = nil, {}, {}
local ov = {} -- widgets of the overview page
local selectedKey
local showHidden = false -- group of hidden characters expanded

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

-- List group of a character: its ruleset, or "hidden"/"bank" if flagged by the
-- player.
local function GroupOf(char)
  return char.hidden and "hidden" or char.bank and "bank" or char.ruleset or "unknown"
end

local function RulesetName(char)
  return L["RULESET_" .. (char.ruleset or "unknown"):upper()]
end

-- Grouped by ruleset, then bank and hidden characters. Within a group: manual order (drag & drop) first,
-- characters not in it yet follow, sorted by played time (the default without
-- a manual order).
local function SortedCharKeys()
  local chars = ns.ViewDB().chars
  local keys, seen = {}, {}
  for _, k in ipairs(ns.ViewDB().charOrder or {}) do
    if chars[k] and not seen[k] then
      keys[#keys + 1] = k
      seen[k] = true
    end
  end
  local rest = {}
  for k in pairs(chars) do
    if not seen[k] then rest[#rest + 1] = k end
  end
  table.sort(rest, function(a, b)
    return (chars[a].total.played or 0) > (chars[b].total.played or 0)
  end)
  for _, k in ipairs(rest) do keys[#keys + 1] = k end

  local grouped = {}
  local function AddGroup(id)
    for _, k in ipairs(keys) do
      if GroupOf(chars[k]) == id then grouped[#grouped + 1] = k end
    end
  end
  for _, r in ipairs(ns.RULESETS) do AddGroup(r) end
  AddGroup("unknown")
  AddGroup("bank")
  AddGroup("hidden")
  return grouped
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

-- "|cffrrggbb" of a class, white if unknown.
local function ClassColorCode(class)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if not c then return "|cffffffff" end
  return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255)
end

-- Row shading of the level table.
local function StripeReset()
  for _, t in ipairs(ov.stripes) do t:Hide() end
end
local function Stripe(i, y, isCurrent)
  local t = ov.stripes[i]
  if not t then
    t = ov.tableContent:CreateTexture(nil, "BACKGROUND")
    t:SetHeight(LINE_H)
    ov.stripes[i] = t
  end
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", 0, y + 3)
  t:SetPoint("TOPRIGHT", 0, y + 3)
  if isCurrent then t:SetColorTexture(1, 0.82, 0, 0.12)
  else t:SetColorTexture(1, 1, 1, 0.04) end
  t:SetShown(isCurrent or i % 2 == 0)
end

-- Draws one table line: level cell, value cells, date cell.
local function DrawLine(pool, y, lvlText, values, dateText, template)
  local parent = pool.parent
  local x = CELL_PAD
  local function Cell(text, width, justify)
    local fs = PoolGet(pool, template, justify)
    fs:SetWidth(width)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetText(text)
    x = x + width
  end
  Cell(lvlText, LVL_W, "LEFT")
  for _, v in ipairs(values) do Cell(v, VAL_W, "RIGHT") end
  Cell(dateText, DATE_W, "RIGHT")
end

--------------------------------------------------------------------------------
-- Overview page
--------------------------------------------------------------------------------

-- Played, Net, AFK always; then as many enabled rows as fit the width.
local function LevelColumns()
  local cols = {
    ns.ROW_BY_KEY.played, ns.ROW_BY_KEY.net, ns.ROW_BY_KEY.afk,
  }
  local width = ov.tableWidth or 600
  local maxCols = math.max(3, math.floor((width - LVL_W - DATE_W - CELL_PAD) / VAL_W))
  for _, row in ipairs(ns.ROWS) do
    if #cols >= maxCols then break end
    if ns.settings.rows[row.key]
       and row.key ~= "played" and row.key ~= "net" and row.key ~= "afk" then
      table.insert(cols, row)
    end
  end
  return cols
end

--------------------------------------------------------------------------------
-- Character list: drag & drop to reorder
--------------------------------------------------------------------------------

local ROW_H = 32
local GROUP_H = 20
local drag -- { key = dragged key }

-- Splits the sorted keys into groups with their position in the list:
-- { id, first = index of the first key, count, top = offset of the first
-- row, titled }. Returns the groups and the total height. A single group has no
-- title, except the hidden characters: their title expands the group.
local function CharGroups(keys)
  local groups = {}
  for i, k in ipairs(keys) do
    local id = GroupOf(ns.ViewDB().chars[k])
    local g = groups[#groups]
    if not g or g.id ~= id then
      g = { id = id, first = i, count = 0 }
      groups[#groups + 1] = g
    end
    g.count = g.count + 1
  end
  local last = groups[#groups]
  local regular = #groups - (last and last.id == "hidden" and 1 or 0)
  local y = 0
  for _, g in ipairs(groups) do
    g.titled = regular > 1 or g.id == "hidden"
    g.collapsed = g.id == "hidden" and not showHidden
    if g.titled then y = y + GROUP_H end
    g.top = y
    if not g.collapsed then y = y + g.count * ROW_H end
  end
  return groups, y
end

-- Insertion slot under the cursor, limited to the group of the dragged
-- character: slot n = below the n-th key. Also returns the slot's offset.
local function DropSlot(keys)
  local group
  for _, g in ipairs(CharGroups(keys)) do
    for i = g.first, g.first + g.count - 1 do
      if keys[i] == drag.key then group = g end
    end
  end
  local top = ov.listContent:GetTop()
  if not group or not top then return nil end
  local _, y = GetCursorPosition()
  y = y / ov.listContent:GetEffectiveScale()
  local n = math.floor((top - y - group.top) / ROW_H + 0.5)
  n = math.max(0, math.min(group.count, n))
  return group.first - 1 + n, group.top + n * ROW_H
end

local function UpdateDrag()
  local slot, offset = DropSlot(SortedCharKeys())
  if not slot then return end
  ov.dropLine:ClearAllPoints()
  ov.dropLine:SetPoint("TOPLEFT", ov.listContent, "TOPLEFT", 0, -offset + 1)
  ov.dropLine:SetPoint("RIGHT", ov.listContent, "RIGHT", 0, 0)
  ov.dropLine:Show()
end

local function StartDrag(button)
  drag = { key = button.key }
  button:SetAlpha(0.4)
  ov.dragFrame:SetScript("OnUpdate", UpdateDrag)
  UpdateDrag()
end

local function StopDrag(button)
  if not drag then return end
  ov.dragFrame:SetScript("OnUpdate", nil)
  ov.dropLine:Hide()
  button:SetAlpha(1)
  local keys = SortedCharKeys()
  local from
  for i, k in ipairs(keys) do if k == drag.key then from = i end end
  local slot = DropSlot(keys)
  if from and slot and slot ~= from - 1 and slot ~= from then
    table.remove(keys, from)
    if slot > from then slot = slot - 1 end
    table.insert(keys, slot + 1, drag.key)
    ns.ViewDB().charOrder = keys
  end
  drag = nil
  ns.RefreshMainWindow()
end

local function RefreshCharList()
  local keys = SortedCharKeys()
  if not selectedKey or not ns.ViewDB().chars[selectedKey] then
    selectedKey = ns.ViewKey() or keys[1]
  end

  local groups, listHeight = CharGroups(keys)
  local rowTop = {} -- no entry for collapsed rows (always the last ones)
  ov.hiddenToggle:Hide()
  for i, g in ipairs(groups) do
    if not g.collapsed then
      for n = 0, g.count - 1 do rowTop[g.first + n] = g.top + n * ROW_H end
    end
    local title = ov.groupTitles[i]
    if not title then
      title = Text(ov.listContent, "GameFontNormalSmall")
      ov.groupTitles[i] = title
    end
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", 4, -(g.top - GROUP_H) - 5)
    if g.id == "hidden" then
      title:SetText(string.format("|cff999999%s %s (%d)|r",
        g.collapsed and "+" or "-", L.GROUP_HIDDEN, g.count))
      ov.hiddenToggle:ClearAllPoints()
      ov.hiddenToggle:SetPoint("TOPLEFT", 0, -(g.top - GROUP_H))
      ov.hiddenToggle:SetPoint("TOPRIGHT", 0, -(g.top - GROUP_H))
      ov.hiddenToggle:Show()
    else
      title:SetText(g.id == "bank" and L.GROUP_BANK or L["RULESET_" .. g.id:upper()])
    end
    title:SetShown(g.titled)
  end
  for i = #groups + 1, #ov.groupTitles do ov.groupTitles[i]:Hide() end

  local sum = { played = 0, afk = 0 }
  for _, c in pairs(ns.ViewDB().chars) do
    sum.played = sum.played + (c.total.played or 0)
    sum.afk = sum.afk + (c.total.afk or 0)
  end

  local rows = 0
  for i, key in ipairs(keys) do
    if not rowTop[i] then break end
    rows = i
    local c = ns.ViewDB().chars[key]
    local b = ov.charButtons[i]
    if not b then
      b = CreateFrame("Button", nil, ov.listContent)
      b:SetHeight(ROW_H)
      b.hl = b:CreateTexture(nil, "BACKGROUND")
      b.hl:SetAllPoints()
      b.hl:SetColorTexture(1, 0.82, 0, 0.12)
      b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
      b.icon = b:CreateTexture(nil, "ARTWORK")
      b.icon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
      b.icon:SetSize(24, 24)
      b.icon:SetPoint("LEFT", 4, 0)
      b.rest = Text(b, "GameFontDisableSmall", "RIGHT")
      b.rest:SetPoint("TOPRIGHT", -4, -4)
      b.name = Text(b, "GameFontHighlight")
      b.name:SetPoint("TOPLEFT", 34, -2)
      b.name:SetPoint("TOPRIGHT", b.rest, "TOPLEFT", -4, 2)
      b.name:SetWordWrap(false)
      b.sub = Text(b, "GameFontDisableSmall")
      b.sub:SetPoint("BOTTOMLEFT", 34, 3)
      b:SetScript("OnClick", function(self)
        selectedKey = self.key
        ns.RefreshMainWindow()
      end)
      b:RegisterForDrag("LeftButton")
      b:SetScript("OnDragStart", StartDrag)
      b:SetScript("OnDragStop", StopDrag)
      ov.charButtons[i] = b
    end
    b.key = key
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 0, -rowTop[i])
    b:SetPoint("TOPRIGHT", 0, -rowTop[i])
    local coords = c.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[c.class]
    if coords then b.icon:SetTexCoord(unpack(coords)) end
    b.icon:SetShown(coords ~= nil)
    b.name:SetText(string.format("%s%s|r  |cff999999%d|r",
      ClassColorCode(c.class), c.name or key, c.level or 0))
    if c.bank then
      b.sub:SetText(RulesetName(c) .. "  |  " .. (c.money and ns.FormatMoney(c.money) or "-"))
      b.rest:SetText("")
    else
      b.sub:SetText(string.format("%s  |  %s %s",
        ns.FormatTime(c.total.played), L.SHORT_AFK, ns.FormatTime(c.total.afk)))
      b.rest:SetText(ns.FormatRested(c) or "")
    end
    b.hl:SetShown(key == selectedKey)
    b:Show()
  end
  for i = rows + 1, #ov.charButtons do ov.charButtons[i]:Hide() end
  ov.listContent:SetHeight(math.max(1, listHeight))

  ov.allLine:SetText(string.format("%s:   %s %s    %s %s    %s %s",
    L.ALL_CHARACTERS,
    L.SHORT_PLAYED, ns.FormatTime(sum.played),
    L.SHORT_AFK, ns.FormatTime(sum.afk),
    L.SHORT_NET, ns.FormatTime(math.max(0, sum.played - sum.afk))))

  local gold = {}
  local byRuleset, hasUnknown = ns.GoldByRuleset()
  for i, g in ipairs(byRuleset) do
    gold[i] = L["RULESET_" .. g[1]:upper()] .. " " .. ns.FormatMoney(g[2])
  end
  ov.goldLine:SetText(L.MONEY .. ":   " .. table.concat(gold, "    "))
  ov.goldReset:SetShown(hasUnknown)
end

local function RefreshDetail()
  local char = selectedKey and ns.ViewDB().chars[selectedKey]
  PoolReset(ov.headPool)
  PoolReset(ov.pool)
  StripeReset()
  if not char then
    ov.title:SetText("")
    ov.sub:SetText("")
    ov.totals:SetText("")
    ov.maxLine:SetText("")
    ov.restBox:Hide()
    ov.avg:SetText("")
    ov.hideBtn:Hide()
    ov.bankCheck:Hide()
    ov.sep:Hide()
    return
  end

  ov.title:SetText(string.format("%s%s|r  (%s %d)",
    ClassColorCode(char.class), ns.CharDisplayName(char), L.COL_LEVEL, char.level or 0))
  local since = string.format(L.TRACKING_SINCE, ns.FormatDate(char.trackingSince))
  if char.ruleset then since = L["RULESET_" .. char.ruleset:upper()] .. "  |  " .. since end
  ov.sub:SetText(since)
  ov.totals:SetText(string.format("%s %s    %s %s    %s %s    %s %s",
    L.SHORT_PLAYED, ns.FormatTime(char.total.played),
    L.SHORT_AFK, ns.FormatTime(char.total.afk),
    L.SHORT_NET, ns.FormatTime(ns.GetValue(char.total, "net")),
    L.MONEY, char.money and ns.FormatMoney(char.money) or "-"))

  -- Max level: time to reach it and time spent at it, one line each.
  -- "*" = not fully tracked (AFK/net incomplete), like partial level lines.
  local to, at = ns.MaxLevelBuckets(char)
  ov.restBox:ClearAllPoints()
  if to then
    local function Line(label, b, mark)
      return string.format("%s:   %s %s    %s %s%s    %s %s%s", label,
        L.SHORT_PLAYED, ns.FormatTime(b.played),
        L.SHORT_AFK, ns.FormatTime(b.afk), mark,
        L.SHORT_NET, ns.FormatTime(ns.GetValue(b, "net")), mark)
    end
    local reached = ns.MaxLevelReachedAt(char)
    local toLabel = L.COL_TOMAX
    if reached then toLabel = toLabel .. " |cff999999(" .. date("%d.%m.%y", reached) .. ")|r" end
    local mark = ns.MaxLevelComplete(char) and "" or "*"
    ov.maxLine:SetText(Line(toLabel, to, mark) .. "\n" .. Line(L.COL_ATMAX, at, at.partial and "*" or ""))
    ov.maxLine:Show()
    ov.restBox:SetPoint("TOPLEFT", ov.maxLine, "BOTTOMLEFT", 0, -10)
  else
    ov.maxLine:SetText("")
    ov.maxLine:Hide()
    ov.restBox:SetPoint("TOPLEFT", ov.totals, "BOTTOMLEFT", 0, -10)
  end

  local pct, toFull, live = ns.RestedInfo(char)
  if pct then
    local val = string.format(L.RESTED_VALUE, math.floor(pct + 0.5))
    if not live then val = "~" .. val end
    local full = toFull <= 0 and L.RESTED_FULL
      or string.format(L.RESTED_FULL_IN, ns.FormatHours(toFull))
    ov.rest:SetText(val)
    ov.restFull:SetText(full)
  else
    ov.rest:SetText("-")
    ov.restFull:SetText("")
  end
  ov.restBox:Show()
  ov.restPicker.Refresh()
  ov.hideBtn:SetText(char.hidden and L.SHOW_CHAR or L.HIDE_CHAR)
  ov.hideBtn:SetShown(selectedKey ~= ns.ViewKey())
  ov.bankCheck:Refresh()
  ov.bankCheck:Show()
  ov.sep:Show()

  local cols = LevelColumns()

  -- Newest level on top.
  local levels = {}
  for lvl in pairs(char.levels) do table.insert(levels, lvl) end
  table.sort(levels, function(a, b) return a > b end)

  -- Level lines + sums
  local sums = {}
  for c = 1, #cols do sums[c] = 0 end
  local finished, sumPlayed, sumNet = 0, 0, 0
  local y = -3
  for i, lvl in ipairs(levels) do
    local rec = char.levels[lvl]
    local isCurrent = (lvl == char.level) and not rec.finish
    local values = {}
    for c, col in ipairs(cols) do
      local v = ns.GetValue(rec, col.key)
      sums[c] = sums[c] + v
      values[c] = ns.FormatValue(col, v)
    end
    local fin
    if isCurrent then fin = L.CURRENT
    elseif rec.finish and rec.finish > 0 then fin = date("%d.%m.%y", rec.finish)
    else fin = "-" end
    -- "59-60" = time spent at 59 until reaching 60; the max level has no next one.
    local lvlText = lvl < ns.MAX_LEVEL and (lvl .. "-" .. (lvl + 1)) or tostring(lvl)
    Stripe(i, y, isCurrent)
    DrawLine(ov.pool, y, lvlText .. (rec.partial and "*" or ""), values, fin,
      isCurrent and "GameFontNormalSmall" or "GameFontHighlightSmall")
    y = y - LINE_H

    if rec.finish and rec.finish > 0 and not rec.partial then
      finished = finished + 1
      sumPlayed = sumPlayed + ns.GetValue(rec, "played")
      sumNet = sumNet + ns.GetValue(rec, "net")
    end
  end
  if #levels == 0 then
    local fs = PoolGet(ov.pool, "GameFontDisableSmall")
    fs:SetPoint("TOPLEFT", CELL_PAD, y)
    fs:SetText(L.NO_LEVELS)
    y = -LINE_H
  end
  ov.tableContent:SetHeight(-y + 4)

  -- Fixed header + sum line above the scrolling level list.
  local headers = {}
  for c, col in ipairs(cols) do headers[c] = col.short or col.label end
  DrawLine(ov.headPool, 0, L.LEVEL_SHORT, headers, L.REACHED, "GameFontNormalSmall")
  local sumTexts = {}
  for c, col in ipairs(cols) do sumTexts[c] = ns.FormatValue(col, sums[c]) end
  DrawLine(ov.headPool, -LINE_H - 2, L.SUM, sumTexts, "", "GameFontHighlightSmall")

  if finished > 0 then
    ov.avg:SetText(string.format(L.AVG_LEVEL,
      ns.FormatTime(sumPlayed / finished), ns.FormatTime(sumNet / finished)))
  else
    ov.avg:SetText("")
  end
end

local function BuildOverview(page)
  ov.allLine = Text(page, "GameFontHighlight")
  ov.allLine:SetPoint("TOPLEFT", 58, 0) -- right of the portrait
  ov.goldLine = Text(page, "GameFontHighlight")
  ov.goldLine:SetPoint("TOPLEFT", ov.allLine, "BOTTOMLEFT", 0, -5)
  -- Only visible while there is gold without a known ruleset.
  ov.goldReset = W.CreateButton(page, L.RESET_UNKNOWN, 100, 18)
  ov.goldReset:SetPoint("LEFT", ov.goldLine, "RIGHT", 12, 0)
  ov.goldReset:SetScript("OnClick", function()
    ns.ResetUnknownGold()
    ns.RefreshMainWindow()
  end)
  ov.goldReset:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.RESET_UNKNOWN_TITLE)
    GameTooltip:AddLine(L.RESET_UNKNOWN_TIP, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  ov.goldReset:HookScript("OnLeave", function() GameTooltip:Hide() end)
  ov.goldReset:HookScript("OnHide", function(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)

  -- character list (left)
  local listBox = W.CreateInset(page)
  listBox:SetWidth(LIST_W)
  listBox:SetPoint("TOPLEFT", 0, INSET_TOP)
  listBox:SetPoint("BOTTOMLEFT", 0, 0)
  local sf, content = W.CreateScrollArea(listBox)
  sf:SetPoint("TOPLEFT", 6, -6)
  sf:SetPoint("BOTTOMRIGHT", -26, 6)
  content:SetWidth(LIST_W - 32)
  ov.listContent = content
  ov.charButtons = {}
  ov.groupTitles = {}
  -- Clickable title of the hidden characters' group
  ov.hiddenToggle = CreateFrame("Button", nil, content)
  ov.hiddenToggle:SetHeight(GROUP_H)
  ov.hiddenToggle:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
  ov.hiddenToggle:SetScript("OnClick", function()
    showHidden = not showHidden
    ns.RefreshMainWindow()
  end)
  ov.dragFrame = CreateFrame("Frame", nil, content)
  ov.dropLine = content:CreateTexture(nil, "OVERLAY")
  ov.dropLine:SetColorTexture(1, 0.82, 0, 0.8)
  ov.dropLine:SetHeight(2)
  ov.dropLine:Hide()

  -- detail (right)
  local detailBox = W.CreateInset(page)
  detailBox:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 4, 0)
  detailBox:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  local detail = CreateFrame("Frame", nil, detailBox)
  detail:SetPoint("TOPLEFT", INSET_PAD, -10)
  detail:SetPoint("BOTTOMRIGHT", -INSET_PAD, 8)
  ov.tableWidth = WIN_W - 2 * PAGE_PAD - LIST_W - 4 - 2 * INSET_PAD - SCROLLBAR_W

  ov.title = Text(detail, "GameFontNormalLarge")
  ov.title:SetPoint("TOPLEFT", 0, -2)
  ov.sub = Text(detail, "GameFontDisableSmall")
  ov.sub:SetPoint("TOPLEFT", ov.title, "BOTTOMLEFT", 0, -4)
  ov.totals = Text(detail, "GameFontHighlight")
  ov.totals:SetPoint("TOPLEFT", ov.sub, "BOTTOMLEFT", 0, -8)
  ov.maxLine = Text(detail, "GameFontHighlight")
  ov.maxLine:SetPoint("TOPLEFT", ov.totals, "BOTTOMLEFT", 0, -6)
  ov.maxLine:SetSpacing(4)

  ov.hideBtn = W.CreateButton(detail, L.HIDE_CHAR, 130, 20)
  ov.hideBtn:SetPoint("TOPRIGHT", detail, "TOPRIGHT", 0, 0)
  ov.hideBtn:SetScript("OnClick", function()
    local char = selectedKey and ns.ViewDB().chars[selectedKey]
    if not char then return end
    char.hidden = not char.hidden or nil
    if char.hidden and not showHidden then selectedKey = ns.ViewKey() end
    ns.RefreshMainWindow()
  end)
  ov.hideBtn:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.HIDE_CHAR)
    GameTooltip:AddLine(L.HIDE_CHAR_TIP, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  ov.hideBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
  ov.hideBtn:HookScript("OnHide", function(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)

  ov.bankCheck = W.CreateCheckbox(detail, L.BANK_CHAR,
    function()
      local c = selectedKey and ns.ViewDB().chars[selectedKey]
      return c and c.bank
    end,
    function(on)
      local c = selectedKey and ns.ViewDB().chars[selectedKey]
      if c then c.bank = on or nil; ns.RefreshMainWindow() end
    end, L.BANK_CHAR_TIP)
  ov.bankCheck:SetSize(20, 20)
  ov.bankCheck:SetPoint("TOPRIGHT", detail, "TOPRIGHT",
    -math.ceil(ov.bankCheck.label:GetStringWidth()) - 4, -23)

  -- rested XP (estimate for logged out characters) + "Well Rested" rank
  -- (framed strip so it stands apart from the played-time numbers)
  ov.restBox = W.CreatePanel(nil, detail, ov.tableWidth, 34)
  W.ApplyBackdrop(ov.restBox, 0.4)
  ov.restBox:SetPoint("TOPLEFT", ov.totals, "BOTTOMLEFT", 0, -10)
  local restLabel = Text(ov.restBox, "GameFontNormal")
  restLabel:SetPoint("LEFT", 12, 0)
  restLabel:SetText(L.RESTED_LABEL)
  ov.rest = Text(ov.restBox, "GameFontHighlight")
  ov.rest:SetPoint("LEFT", restLabel, "RIGHT", 14, 0)
  ov.restFull = Text(ov.restBox, "GameFontDisableSmall")
  ov.restFull:SetPoint("LEFT", ov.rest, "RIGHT", 14, 0)
  local rankOpts = {}
  for r = 0, ns.WELL_RESTED_MAX do rankOpts[#rankOpts + 1] = { value = r, text = tostring(r) } end
  ov.restPicker = W.CreatePicker(ov.restBox, 56, rankOpts,
    function()
      local c = selectedKey and ns.ViewDB().chars[selectedKey]
      return c and c.wellRested or 0
    end,
    function(r)
      local c = selectedKey and ns.ViewDB().chars[selectedKey]
      if c then ns.SetWellRested(c, r); ns.RefreshMainWindow() end
    end)
  ov.restPicker:SetPoint("RIGHT", -8, 0)
  local rankLabel = Text(ov.restBox, "GameFontNormalSmall", "RIGHT")
  rankLabel:SetPoint("RIGHT", ov.restPicker, "LEFT", -6, 0)
  rankLabel:SetText(L.WELL_RESTED_LABEL)
  ov.restPicker:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.WELL_RESTED)
    GameTooltip:AddLine(L.WELL_RESTED_TIP, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  ov.restPicker:HookScript("OnLeave", function() GameTooltip:Hide() end)

  -- fixed header (column names + sum line)
  local head = CreateFrame("Frame", nil, detail)
  head:SetPoint("TOPLEFT", ov.restBox, "BOTTOMLEFT", 0, -12)
  head:SetSize(ov.tableWidth, LINE_H * 2 + 2)
  ov.headPool = NewPool(head)

  ov.sep = detail:CreateTexture(nil, "ARTWORK")
  ov.sep:SetColorTexture(1, 0.82, 0, 0.25)
  ov.sep:SetHeight(1)
  ov.sep:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -3)
  ov.sep:SetWidth(ov.tableWidth)

  local hint = Text(detail, "GameFontDisableSmall")
  hint:SetPoint("BOTTOMLEFT", 0, 0)
  hint:SetPoint("BOTTOMRIGHT", 0, 0)
  hint:SetText(L.PARTIAL_HINT)
  hint:SetWordWrap(true)

  ov.avg = Text(detail, "GameFontHighlightSmall")
  ov.avg:SetPoint("BOTTOMLEFT", hint, "TOPLEFT", 0, 6)

  local tsf, tcontent = W.CreateScrollArea(detail)
  tsf:SetPoint("TOPLEFT", ov.sep, "BOTTOMLEFT", 0, -6)
  tsf:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -SCROLLBAR_W, 50)
  ov.tableContent = tcontent
  ov.stripes = {}
  ov.pool = NewPool(tcontent)
end

-- Popup texts are filled in right before showing, so they use the active
-- language (it can change at runtime).
local POPUP_TEXTS = {
  NETPLAYED_DELETE_CHAR = { "DELETE_CONFIRM", "YES", "NO" },
}

function ns.ShowPopup(name, ...)
  local d, t = StaticPopupDialogs[name], POPUP_TEXTS[name]
  d.text, d.button1, d.button2 = L[t[1]], L[t[2]], L[t[3]]
  StaticPopup_Show(name, ...)
end

StaticPopupDialogs["NETPLAYED_DELETE_CHAR"] = {
  OnAccept = function(_, key) -- key = popup data
    if key and key ~= ns.ViewKey() then
      ns.ViewDB().chars[key] = nil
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
  if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
end

local function FormatPercent(v)
  return string.format("%d %%", math.floor(v * 100 + 0.5))
end

local function BuildSettings(parent)
  local s = ns.settings
  local box = W.CreateInset(parent)
  box:SetPoint("TOPLEFT", 0, INSET_TOP)
  box:SetPoint("BOTTOMRIGHT", 0, 0)
  local page = CreateFrame("Frame", nil, box)
  page:SetPoint("TOPLEFT", INSET_PAD, -10)
  page:SetPoint("BOTTOMRIGHT", -INSET_PAD, 8)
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
  Check(L.SET_AFK_LEAD, x, y, function() return s.afkLead end, function(v) s.afkLead = v end, L.SET_AFK_LEAD_TIP); y = y - 26
  Check(L.SET_GOLD_IGNORE, x, y, function() return s.goldIgnoreMailTrade end,
    function(v) s.goldIgnoreMailTrade = v end, L.SET_GOLD_IGNORE_TIP); y = y - 26
  Check(L.SET_MINIMAP, x, y, function() return s.minimap.show end,
    function(v) s.minimap.show = v end); y = y - 40

  local b1 = W.CreateButton(page, L.RESET_HUD, 170, 22)
  b1:SetPoint("TOPLEFT", x, y)
  b1:SetScript("OnClick", ns.ResetDisplayPosition)
  local b2 = W.CreateButton(page, L.RESET_SESSION, 170, 22)
  b2:SetPoint("LEFT", b1, "RIGHT", 8, 0)
  b2:SetScript("OnClick", ns.ResetSession)

  -- Columns
  x, y = 0, -300
  Header(L.SET_COLUMNS, x, y); y = y - 22
  for _, col in ipairs(ns.COLUMNS) do
    local key = col.key
    Check(col.label, x, y, function() return s.columns[key] end, function(v) s.columns[key] = v end)
    x = x + 130
  end

  -- Language picker
  x, y = 0, -360
  Header(L.SET_LANGUAGE, x, y); y = y - 22
  local function LanguageOptions()
    local opts = {}
    for _, code in ipairs(ns.LANGUAGES) do
      opts[#opts + 1] = { value = code,
        text = code == "auto" and L.LANG_AUTO or ns.LANGUAGE_NAMES[code] or code }
    end
    return opts
  end
  local langPicker = W.CreatePicker(page, 220, LanguageOptions,
    function() return s.language or "auto" end,
    function(code)
      if code == (s.language or "auto") then return end
      s.language = code
      ns.SetLanguage(code)
      ns.RelocalizeUI()
    end, true)
  langPicker:SetPoint("TOPLEFT", x, y)
  table.insert(checkboxes, langPicker)

  -- Rows (two columns on the right)
  local x0 = 480
  y = -4
  Header(L.SET_ROWS, x0, y); y = y - 22
  local half = math.ceil(#ns.ROWS / 2)
  for i, row in ipairs(ns.ROWS) do
    local key = row.key
    local cx = (i <= half) and x0 or (x0 + 210)
    local cy = y - ((i - 1) % half) * 26
    Check(row.label, cx, cy, function() return s.rows[key] end, function(v) s.rows[key] = v end)
  end

  -- Scale sliders (relative to the UI scale, so 100 % matches the rest of the UI)
  y = y - half * 26 - 20
  Header(L.SET_SCALE, x0, y); y = y - 22
  local hud = W.CreateSlider(page, L.SET_HUD_SCALE, {
    min = 0.5, max = 2, step = 0.05, format = FormatPercent,
    get = function() return s.hudScale or 1 end,
    set = function(v) s.hudScale = v; ns.UpdateDisplayLayout() end,
  })
  hud:SetPoint("TOPLEFT", x0, y)
  table.insert(checkboxes, hud)
  y = y - 46
  local wnd = W.CreateSlider(page, L.SET_WINDOW_SCALE, {
    min = 0.5, max = 1.5, step = 0.05, format = FormatPercent,
    get = function() return s.windowScale or 1 end,
    set = function(v) s.windowScale = v end,
    -- Applied on release: rescaling the window while dragging its own
    -- slider would move the slider under the cursor.
    onRelease = function(v) s.windowScale = v; win:SetScale(v) end,
  })
  wnd:SetPoint("TOPLEFT", x0, y)
  table.insert(checkboxes, wnd)
  y = y - 44
  local hint = Text(page, "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", x0, y)
  hint:SetText(L.SET_SCALE_HINT)

  -- Version in the bottom right corner
  local ver = Text(page, "GameFontDisableSmall", "RIGHT")
  ver:SetPoint("BOTTOMRIGHT", 0, 0)
  ver:SetText(L.ADDON_NAME .. " " .. (ns.VERSION or ""))
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------

local function SelectTab(name)
  for key, page in pairs(pages) do page:SetShown(key == name) end
  for key, tab in pairs(tabs) do tab.SetSelected(key == name) end
  win.activeTab = name
  if name == "settings" then
    for _, cb in ipairs(checkboxes) do cb:Refresh() end
  end
  ns.RefreshMainWindow()
end

local function CreateMainWindow()
  win = W.CreateWindow("NetPlayedMainWindow", WIN_W, WIN_H, L.ADDON_NAME, ns.ICON)
  win:SetPoint("CENTER")
  win:SetFrameStrata("DIALOG")
  win:SetToplevel(true)
  W.MakeMovable(win)
  win:SetClampRectInsets(0, 0, 0, -30) -- keep the tabs on screen, too
  win:Hide()
  if not tContains(UISpecialFrames, "NetPlayedMainWindow") then
    table.insert(UISpecialFrames, "NetPlayedMainWindow") -- close with ESC
  end

  win:SetScale(ns.settings.windowScale or 1)

  local tabDefs = { { "overview", L.TAB_OVERVIEW }, { "settings", L.TAB_SETTINGS } }
  local prev
  for _, def in ipairs(tabDefs) do
    local b = W.CreateTab(win, def[2])
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0)
    else b:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 12, 2) end
    b:SetScript("OnClick", function() SelectTab(def[1]) end)
    tabs[def[1]] = b
    prev = b

    local page = CreateFrame("Frame", nil, win)
    page:SetPoint("TOPLEFT", PAGE_PAD, -28)
    page:SetPoint("BOTTOMRIGHT", -PAGE_PAD, PAGE_PAD)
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

-- Applies a language change without /reload: the display re-lays out its
-- texts, the main window is rebuilt (position, tab and selection are kept).
-- The old window frame stays hidden; WoW frames cannot be destroyed, but a
-- language change is rare, so this is negligible.
function ns.RelocalizeUI()
  if ns.UpdateDisplayLayout then ns.UpdateDisplayLayout() end
  if ns.optionsPanelButton then ns.optionsPanelButton:SetText(L.OPEN_WINDOW) end
  if not win then return end

  local shown, tab = win:IsShown(), win.activeTab
  local point, _, relPoint, x, y = win:GetPoint()
  win:SetScript("OnUpdate", nil)
  win:Hide()
  win = nil
  wipe(tabs); wipe(pages); wipe(checkboxes); wipe(ov)

  CreateMainWindow()
  if point then
    win:ClearAllPoints()
    win:SetPoint(point, UIParent, relPoint, x, y)
  end
  if shown then
    win:Show()
    SelectTab(tab or "settings")
  end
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
  local logo = panel:CreateTexture(nil, "ARTWORK")
  logo:SetTexture(ns.ICON_TRANSPARENT)
  logo:SetSize(32, 32)
  logo:SetPoint("TOPLEFT", 12, -10)
  local t = Text(panel, "GameFontNormalLarge")
  t:SetPoint("LEFT", logo, "RIGHT", 6, 0)
  t:SetText(L.ADDON_NAME)
  local b = W.CreateButton(panel, L.OPEN_WINDOW, 180, 24)
  ns.optionsPanelButton = b
  b:SetPoint("TOPLEFT", logo, "BOTTOMLEFT", 4, -12)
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
