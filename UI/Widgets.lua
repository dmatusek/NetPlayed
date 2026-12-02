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

function W.CreatePanel(name, parent, width, height)
  local f = TryCreate("Frame", name, parent or UIParent, "BackdropTemplate")
  f:SetSize(width, height)
  W.ApplyBackdrop(f)
  return f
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
