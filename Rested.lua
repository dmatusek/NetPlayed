local _, ns = ...
local L = ns.L

-- Rested XP, live for the current character and estimated for the others.
--
-- Standard rules: +5 % of a level per 8 h in a rest area (inn/city), a quarter
-- of that outside, capped at 150 % of a level. The WoW Forever legacy talent
-- "Well Rested" (per character, 0-5 points, set by the player) adds 4 % per
-- point to the rate and to the cap.
--
-- At logout a snapshot is stored (time, rested %, rest area yes/no). At the
-- next login the real value is compared with it: the measured rate per hour
-- (and the cap, once reached) replaces the assumption for that character.

local RATE_INN = 5 / 8          -- % of a level per hour
local RATE_OUT = RATE_INN / 4
local BASE_CAP = 150
local TALENT_STEP = 0.04
local TALENT_MAX = 5
local MIN_MEASURE_HOURS = 1     -- shorter offline times are too imprecise
local MIN_MEASURE_GAIN = 1      -- in % of a level
local SNAPSHOT_INTERVAL = 60    -- seconds; covers disconnects and crashes
local MEASURE_DELAY = 5         -- seconds after login, until the value is current

ns.WELL_RESTED_MAX = TALENT_MAX

-- The old snapshot must survive until the login measurement is done.
local measured = false
local loginTime

-- Live rested XP in % of the current level, nil at max level or on error.
function ns.LiveRestedPercent()
  local ok, pct = pcall(function()
    if IsPlayerAtEffectiveMaxLevel and IsPlayerAtEffectiveMaxLevel() then return nil end
    local maxXP = UnitXPMax("player")
    if type(maxXP) ~= "number" or maxXP <= 0 then return nil end
    local rested = tonumber(GetXPExhaustion and GetXPExhaustion()) or 0
    return rested / maxXP * 100
  end)
  if ok then return pct end
end

local function IsRestingNow()
  local ok, r = pcall(IsResting)
  return ok and r and true or false
end

local function Bonus(char)
  return 1 + TALENT_STEP * (char.wellRested or 0)
end

function ns.RestedCap(char)
  return char.restCap or BASE_CAP * Bonus(char)
end

-- % of a level per hour; second value: true if measured.
function ns.RestedRate(char, resting)
  local m = char.restRate and char.restRate[resting and "inn" or "out"]
  if m then return m, true end
  return (resting and RATE_INN or RATE_OUT) * Bonus(char), false
end

-- Changing the talent rank invalidates the measured values.
function ns.SetWellRested(char, rank)
  rank = math.max(0, math.min(TALENT_MAX, tonumber(rank) or 0))
  if rank == (char.wellRested or 0) then return end
  char.wellRested = rank
  char.restRate = nil
  char.restCap = nil
end

-- Returns pct, hoursToFull (0 = full), live, or nil if unknown.
function ns.RestedInfo(char)
  if not char then return nil end
  local cap = ns.RestedCap(char)
  local pct, resting, live
  if char == ns.char then
    pct = ns.LiveRestedPercent()
    if not pct then return nil end
    resting, live = IsRestingNow(), true
  else
    local s = char.rest
    if not s then return nil end
    resting = s.resting
    local hours = math.max(0, (time() - s.t) / 3600)
    pct = s.pct + hours * ns.RestedRate(char, resting)
  end
  if not live then pct = math.min(pct, cap) end
  local toFull = 0
  if pct < cap then toFull = (cap - pct) / ns.RestedRate(char, resting) end
  return pct, toFull, live
end

-- "2d 4h", "9h", "<1h"
function ns.FormatHours(h)
  if h < 1 then return "<1" .. L.UNIT_HOUR end
  h = math.floor(h + 0.5)
  if h >= 24 then
    return string.format("%d%s %d%s", math.floor(h / 24), L.UNIT_DAY, h % 24, L.UNIT_HOUR)
  end
  return h .. L.UNIT_HOUR
end

-- Short text like "~112 %" ("~" = estimate), or nil.
function ns.FormatRested(char)
  local pct, _, live = ns.RestedInfo(char)
  if not pct then return nil end
  return (live and "" or "~") .. string.format(L.RESTED_PCT, math.floor(pct + 0.5))
end

local function Snapshot()
  local char = ns.char
  if not char or not measured then return end
  local pct = ns.LiveRestedPercent()
  if not pct then char.rest = nil; return end
  char.rest = {
    t = time(), pct = pct, resting = IsRestingNow(),
    level = UnitLevel("player"),
  }
end

-- Compares the logout snapshot with the real value after login.
local function Measure()
  local char = ns.char
  local s = char and char.rest
  local now = ns.LiveRestedPercent()
  if s and now and loginTime and s.level == UnitLevel("player") then
    local hours = (loginTime - s.t) / 3600
    local gain = now - s.pct
    if now > ns.RestedCap(char) + 0.5 then
      char.restCap = now -- the cap is higher than assumed
    end
    if hours >= MIN_MEASURE_HOURS and gain >= MIN_MEASURE_GAIN then
      local expected = ns.RestedRate(char, s.resting) * hours
      if now < ns.RestedCap(char) - 1 then
        char.restRate = char.restRate or {}
        char.restRate[s.resting and "inn" or "out"] = gain / hours
      elseif gain < expected * 0.9 then
        char.restCap = now -- stopped growing early: this is the cap
      end
    end
  end
  measured = true
  Snapshot()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("PLAYER_UPDATE_RESTING")
ev:RegisterEvent("UPDATE_EXHAUSTION")
ev:RegisterEvent("PLAYER_LEVEL_UP")
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    loginTime = time()
    C_Timer.After(MEASURE_DELAY, Measure)
    C_Timer.NewTicker(SNAPSHOT_INTERVAL, Snapshot)
  elseif event == "PLAYER_LEVEL_UP" then
    C_Timer.After(1, Snapshot) -- UnitXPMax updates a moment later
  else
    Snapshot()
  end
end)
