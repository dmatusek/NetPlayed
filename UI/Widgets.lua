local _, ns = ...

-- Small widget helpers. Every Blizzard template is created through pcall with a
-- plain fallback, so a renamed/removed template on a custom client does not
-- break the whole addon.

local W = {}
ns.W = W

local function TryCreate(frameType, name, parent, template)
  if template then
    local ok, f = pcall(CreateFrame, frameType, name, parent, template)
    if ok and f then return f, true end
  end
  return CreateFrame(frameType, name, parent), false
end
W.TryCreate = TryCreate

local BACKDROP = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 14,
  insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

function W.ApplyBackdrop(f, alpha)
  if not f.SetBackdrop then
    if BackdropTemplateMixin then Mixin(f, BackdropTemplateMixin) end
  end
  if f.SetBackdrop then
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0.05, 0.05, 0.08, alpha or 0.9)
    f:SetBackdropBorderColor(0.4, 0.4, 0.45, 1)
  else
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.08, alpha or 0.9)
  end
end

-- Fades a texture from one color to another ({ r, g, b, a }); plain first
-- color if the client has no gradients.
function W.SetGradient(tex, orientation, from, to)
  tex:SetColorTexture(1, 1, 1, 1)
  local ok = pcall(function()
    tex:SetGradient(orientation, CreateColor(unpack(from)), CreateColor(unpack(to)))
  end)
  if not ok then tex:SetColorTexture(unpack(from)) end
end

function W.CreatePanel(name, parent, width, height)
  local f = TryCreate("Frame", name, parent or UIParent, "BackdropTemplate")
  f:SetSize(width, height)
  W.ApplyBackdrop(f)
  return f
end

-- Main window in the style of the game's own panels: metal frame, title bar
-- and round portrait. Falls back to a plain panel with a small logo.
function W.CreateWindow(name, width, height, title, icon)
  local f, templated = TryCreate("Frame", name, UIParent, "PortraitFrameTemplate")
  if templated and f.SetTitle and f.SetPortraitToAsset and f.CloseButton then
    f:SetSize(width, height)
    f:SetTitle(title)
    f:SetPortraitToAsset(icon)
    f.CloseButton:SetScript("OnClick", function() f:Hide() end)
    return f
  end
  f:Hide()
  f = W.CreatePanel(name, UIParent, width, height)
  W.CreateCloseButton(f)
  local logo = f:CreateTexture(nil, "ARTWORK")
  logo:SetTexture(icon)
  logo:SetSize(36, 36)
  logo:SetPoint("TOPLEFT", 12, -12)
  local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("TOP", 0, -8)
  fs:SetText(title)
  return f
end

-- Recessed content area, slightly darkened so text stays easy to read.
function W.CreateInset(parent)
  local f, templated = TryCreate("Frame", nil, parent, "InsetFrameTemplate")
  if templated then
    local shade = f:CreateTexture(nil, "BACKGROUND", nil, -4)
    shade:SetPoint("TOPLEFT", 3, -3)
    shade:SetPoint("BOTTOMRIGHT", -3, 3)
    shade:SetColorTexture(0, 0, 0, 0.45)
  else
    W.ApplyBackdrop(f, 0.4)
  end
  return f
end

-- Tab hanging below the window. tab.SetSelected(bool) switches its look.
function W.CreateTab(parent, text)
  local b, templated = TryCreate("Button", nil, parent, "PanelTabButtonTemplate")
  if templated and PanelTemplates_SelectTab and PanelTemplates_DeselectTab then
    b:SetText(text)
    b.SetSelected = function(on)
      if on then PanelTemplates_SelectTab(b) else PanelTemplates_DeselectTab(b) end
    end
    return b
  end
  b:Hide()
  b = W.CreateButton(parent, text, 120, 22)
  b.SetSelected = function(on)
    if on then b:LockHighlight() else b:UnlockHighlight() end
  end
  return b
end

function W.CreateButton(parent, text, width, height)
  local b, templated = TryCreate("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width or 120, height or 22)
  if templated then
    b:SetText(text)
  else
    W.ApplyBackdrop(b, 0.8)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("CENTER")
    b:SetFontString(fs)
    b:SetText(text)
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  end
  return b
end

function W.CreateCloseButton(parent)
  local b, templated = TryCreate("Button", nil, parent, "UIPanelCloseButton")
  if not templated then
    b:SetSize(24, 24)
    b:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
    b:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
    b:SetScript("OnClick", function() parent:Hide() end)
  end
  b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -2)
  return b
end

-- Checkbox bound to a getter/setter. Returns the CheckButton.
function W.CreateCheckbox(parent, label, get, set, tooltip)
  local cb, templated = TryCreate("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  if not templated then
    cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    cb:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    cb:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
    cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
  end
  -- Hide any template label and use our own, so the API differences between
  -- client versions (.text vs .Text) don't matter.
  if cb.Text then cb.Text:SetText("") end
  if cb.text then cb.text:SetText("") end
  local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
  fs:SetText(label)
  cb.label = fs

  cb.Refresh = function(self) self:SetChecked(get() and true or false) end
  cb:SetScript("OnClick", function(self)
    set(self:GetChecked() and true or false)
  end)
  if tooltip then
    cb:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(label, 1, 1, 1)
      GameTooltip:AddLine(tooltip, nil, nil, nil, true)
      GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  cb:Refresh()
  return cb
end

-- Vertical scroll area. Returns scrollFrame, content.
function W.CreateScrollArea(parent)
  local sf, templated = TryCreate("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  local content = CreateFrame("Frame", nil, sf)
  content:SetSize(1, 1)
  sf:SetScrollChild(content)
  if not templated then
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
      local max = self:GetVerticalScrollRange()
      local v = math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40))
      self:SetVerticalScroll(v)
    end)
  end
  sf:SetScript("OnSizeChanged", function(self, w) content:SetWidth(w) end)
  return sf, content, templated
end

function W.MakeMovable(f, onStop)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetClampedToScreen(true)
  f:SetScript("OnDragStart", function(self)
    if self.canMove == nil or self:canMove() then self:StartMoving() end
  end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if onStop then onStop(self) end
  end)
end

-- Horizontal slider built from plain textures (no template dependency).
-- opts: min, max, step, get, set, format(v), onRelease(v)
function W.CreateSlider(parent, label, opts)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(300, 40)

  local title = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  title:SetPoint("TOPLEFT", 0, 0)
  title:SetText(label)

  local s = TryCreate("Slider", nil, holder, "BackdropTemplate")
  s:SetOrientation("HORIZONTAL")
  s:SetSize(200, 17)
  s:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  s:SetMinMaxValues(opts.min, opts.max)
  s:SetValueStep(opts.step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  if not s.SetBackdrop and BackdropTemplateMixin then Mixin(s, BackdropTemplateMixin) end
  if s.SetBackdrop then
    s:SetBackdrop({
      bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
      edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
      tile = true, tileSize = 8, edgeSize = 8,
      insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
  end

  local valueText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  valueText:SetPoint("LEFT", s, "RIGHT", 8, 0)

  local function Snap(v)
    return math.floor(v / opts.step + 0.5) * opts.step
  end
  local function ShowValue(v)
    valueText:SetText(opts.format and opts.format(v) or tostring(v))
  end
  local function Release()
    if opts.onRelease then opts.onRelease(Snap(s:GetValue())) end
  end

  s:SetScript("OnValueChanged", function(self, v)
    v = Snap(v)
    ShowValue(v)
    if not self.updating then opts.set(v) end
  end)
  s:SetScript("OnMouseUp", Release)
  s:EnableMouseWheel(true)
  s:SetScript("OnMouseWheel", function(self, delta)
    local lo, hi = self:GetMinMaxValues()
    self:SetValue(math.min(hi, math.max(lo, Snap(self:GetValue()) + delta * opts.step)))
    Release()
  end)

  holder.slider = s
  holder.Refresh = function()
    s.updating = true
    s:SetValue(opts.get())
    s.updating = false
    ShowValue(Snap(opts.get()))
  end
  holder.Refresh()
  return holder
end

-- Simple picker (dropdown): a button showing the current value; clicking it
-- opens a list of options. Built without Blizzard dropdown templates, which
-- differ between client versions.
-- options: { { value = ..., text = ... }, ... } or a function returning that.
-- openUp: open the list above the button (for pickers near a window bottom).
function W.CreatePicker(parent, width, options, get, set, openUp)
  local ITEM_H = 20
  local btn = W.CreateButton(parent, "", width, 22)

  local arrow = btn:CreateTexture(nil, "OVERLAY")
  arrow:SetTexture(openUp and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up")
  arrow:SetSize(12, 12)
  arrow:SetPoint("RIGHT", btn, "RIGHT", -8, -1)

  local list = W.CreatePanel(nil, btn, width, 10)
  list:SetFrameStrata("FULLSCREEN_DIALOG")
  if openUp then
    list:SetPoint("BOTTOMLEFT", btn, "TOPLEFT", 0, 2)
  else
    list:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -2)
  end
  list:EnableMouse(true)
  list:Hide()
  local items = {}

  local function Options()
    return type(options) == "function" and options() or options
  end
  local function TextFor(value)
    for _, o in ipairs(Options()) do
      if o.value == value then return o.text end
    end
    return tostring(value)
  end

  btn.Refresh = function()
    btn:SetText(TextFor(get()))
  end

  local function Build()
    local opts = Options()
    for i, o in ipairs(opts) do
      local it = items[i]
      if not it then
        it = CreateFrame("Button", nil, list)
        it:SetHeight(ITEM_H)
        it:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ITEM_H)
        it:SetPoint("RIGHT", list, "RIGHT", -4, 0)
        it:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        it.check = it:CreateTexture(nil, "OVERLAY")
        it.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        it.check:SetSize(14, 14)
        it.check:SetPoint("LEFT", 2, 0)
        it.text = it:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        it.text:SetPoint("LEFT", 20, 0)
        it:SetScript("OnClick", function(self)
          list:Hide()
          set(self.value)
          btn.Refresh()
        end)
        items[i] = it
      end
      it.value = o.value
      it.text:SetText(o.text)
      it.check:SetShown(o.value == get())
      it:Show()
    end
    for i = #opts + 1, #items do items[i]:Hide() end
    list:SetHeight(#opts * ITEM_H + 8)
  end

  btn:SetScript("OnClick", function()
    if list:IsShown() then list:Hide() else Build(); list:Show() end
  end)
  -- Close the list when the button goes away (tab switch, window closed).
  btn:SetScript("OnHide", function() list:Hide() end)

  btn.Refresh()
  return btn
end
