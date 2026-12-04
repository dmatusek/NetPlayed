local _, ns = ...
local L = ns.L

-- Adds one line to the XP bar tooltip: rested XP as a percentage of the
-- current level (150 % by default, more with the "Well Rested" talent).
--
-- The XP bar frames differ between client generations and are unverified on
-- WoW Forever, so every candidate is looked up by name or by its
-- ExhaustionTick child and hooked only if it exists.

local hooked = {}
local added = false     -- line already in the current tooltip
local ownTooltip = false -- we opened GameTooltip ourselves (bar had none)

local function AddRestedLine(tooltip)
  if added or not ns.char then return end
  local pct, toFull = ns.RestedInfo(ns.char)
  if not pct then return end
  local text = string.format(L.RESTED_VALUE, math.floor(pct + 0.5))
  if toFull <= 0 then text = text .. " (" .. L.RESTED_MAX .. ")" end
  tooltip:AddDoubleLine(L.RESTED_LABEL, text, nil, nil, nil, 1, 1, 1)
  added = true
  tooltip:Show() -- resize to fit the new line
end

local function OnEnter(frame)
  local tt = GameTooltip
  if tt:IsShown() and tt:GetOwner() and (tt:GetOwner() == frame
      or tt:GetOwner():GetParent() == frame or frame:GetParent() == tt:GetOwner()) then
    AddRestedLine(tt)
  elseif not tt:IsShown() then
    -- This bar shows no tooltip of its own: open a minimal one.
    tt:SetOwner(frame, "ANCHOR_TOP")
    ownTooltip = true
    AddRestedLine(tt)
  end
end

local function OnLeave()
  if ownTooltip then
    ownTooltip = false
    GameTooltip:Hide()
  end
end

local function Hook(frame)
  if not frame or hooked[frame] or not frame.HookScript then return end
  hooked[frame] = true
  pcall(frame.HookScript, frame, "OnEnter", OnEnter)
  pcall(frame.HookScript, frame, "OnLeave", OnLeave)
  -- The tick rebuilds the tooltip while hovered; re-add the line afterwards.
  if type(frame.ExhaustionToolTipText) == "function" then
    pcall(hooksecurefunc, frame, "ExhaustionToolTipText", function() AddRestedLine(GameTooltip) end)
  end
end

local function Scan(frame, depth)
  if not frame or depth > 4 or not frame.GetChildren then return end
  if frame.ExhaustionTick then
    Hook(frame)
    Hook(frame.ExhaustionTick)
  end
  for _, child in ipairs({ frame:GetChildren() }) do Scan(child, depth + 1) end
end

local function HookXPBars()
  Hook(_G.MainMenuExpBar)  -- classic-style bar
  Hook(_G.ExhaustionTick)
  for _, name in ipairs({ "MainStatusTrackingBarContainer",
      "SecondaryStatusTrackingBarContainer", "StatusTrackingBarManager" }) do
    pcall(Scan, _G[name], 0)
  end
end

GameTooltip:HookScript("OnTooltipCleared", function() added = false end)
GameTooltip:HookScript("OnHide", function() added = false; ownTooltip = false end)
-- Classic: global function that builds the XP bar tooltip.
if type(ExhaustionToolTipText) == "function" then
  hooksecurefunc("ExhaustionToolTipText", function() AddRestedLine(GameTooltip) end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function()
  HookXPBars()
  C_Timer.After(3, HookXPBars) -- bars may be created late
end)
