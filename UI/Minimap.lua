local _, ns = ...
local L = ns.L

-- Small round button on the minimap edge. Left click: window, right click:
-- settings, drag: move along the minimap edge.

local btn

local function UpdatePosition()
  local angle = math.rad(ns.settings.minimap.angle or 200)
  local r = (Minimap:GetWidth() / 2) + 5
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

local function OnDragUpdate()
  local mx, my = Minimap:GetCenter()
  local px, py = GetCursorPosition()
  local scale = Minimap:GetEffectiveScale()
  px, py = px / scale, py / scale
  ns.settings.minimap.angle = math.deg(math.atan2(py - my, px - mx))
  UpdatePosition()
end

function ns.UpdateMinimapButton()
  if not btn then return end
  UpdatePosition()
  btn:SetShown(ns.settings.minimap.show)
end

function ns.CreateMinimapButton()
  if btn or not Minimap then return end
  btn = CreateFrame("Button", "NetPlayedMinimapButton", Minimap)
  btn:SetSize(31, 31)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetSize(20, 20)
  bg:SetPoint("TOPLEFT", 7, -5)

  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(ns.ICON_TRANSPARENT)
  icon:SetSize(18, 18)
  icon:SetPoint("TOPLEFT", 7, -6)

  local border = btn:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")

  btn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then ns.ShowMainWindow("settings") else ns.ToggleMainWindow() end
  end)
  btn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", OnDragUpdate)
    GameTooltip:Hide()
  end)
  btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  btn:SetScript("OnEnter", function(self)
    NetPlayed_OnAddonCompartmentEnter(nil, self)
    GameTooltip:AddLine(L.TIP_DRAG, 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  ns.UpdateMinimapButton()
end
