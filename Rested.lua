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
-- next login the real value is compared with it. The base rates are fixed game
-- rules, so only the talent bonus is unknown: the measured bonus (and the cap,
-- once reached) replaces the assumption, but only if it is plausible. Anything
-- else (logged out outside after all, values not loaded yet) is ignored.

local RATE_INN = 5 / 8          -- % of a level per hour
local RATE_OUT = RATE_INN / 4
local BASE_CAP = 150
local TALENT_STEP = 0.04
local TALENT_MAX = 5
local MIN_MEASURE_HOURS = 2     -- shorter offline times are too imprecise
local MIN_MEASURE_GAIN = 2      -- in % of a level
local BONUS_MIN, BONUS_MAX = 0.9, 1 + TALENT_STEP * 5 + 0.1  -- plausible measured bonus
local CAP_MIN, CAP_MAX = BASE_CAP - 1, BASE_CAP * (1 + TALENT_STEP * 5) + 5
local DATA_VERSION = 2          -- bump to discard measured values from older versions
local SNAPSHOT_INTERVAL = 60    -- seconds; covers disconnects and crashes
local MEASURE_DELAY = 5         -- seconds after login, until the value is current

ns.WELL_RESTED_MAX = TALENT_MAX

-- The old snapshot must survive until the login measurement is done.
local measured = false
local loginTime
local lastResting  -- last rest state read while playing (IsResting may be unreliable at logout)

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

-- % of a level per hour.
function ns.RestedRate(char, resting)
  return (resting and RATE_INN or RATE_OUT) * (char.restBonus or Bonus(char))
end

-- Changing the talent rank invalidates the measured values.
function ns.SetWellRested(char, rank)
  rank = math.max(0, math.min(TALENT_MAX, tonumber(rank) or 0))
  if rank == (char.wellRested or 0) then return end
  char.wellRested = rank
  char.restBonus = nil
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
    live = char == ns.ViewChar() -- demo mode: the character "being played"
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

local function AtMaxLevel()
  local ok, r = pcall(function()
    return IsPlayerAtEffectiveMaxLevel and IsPlayerAtEffectiveMaxLevel()
  end)
  return ok and r and true or false
end

-- Stores the current state. During logout the XP APIs may already return
-- nothing or 0; a bad read must never replace a good snapshot, so in that
-- case only time and rest area are updated.
local function Snapshot(atLogout)
  local char = ns.char
  if not char or not measured then return end
  local resting
  if atLogout and lastResting ~= nil then
    resting = lastResting
  else
    resting = IsRestingNow()
    lastResting = resting
  end
  local old = char.rest
  local pct = ns.LiveRestedPercent()
  if not pct then
    if AtMaxLevel() then char.rest = nil end
    if old and atLogout then old.t = time(); old.resting = resting end
    return
  end
  if atLogout and old and pct == 0 and old.pct > 1 and time() - old.t < 120 then
    old.t = time(); old.resting = resting
    return
  end
  char.rest = {
    t = time(), pct = pct, resting = resting,
    level = UnitLevel("player"),
  }
end

-- /np rested: what is stored per character (for troubleshooting).
function ns.PrintRestedDebug()
  ns.Print(string.format("live %s, resting %s, measured %s",
    tostring(ns.LiveRestedPercent()), tostring(IsRestingNow()), tostring(measured)))
  for key, c in pairs(NetPlayedDB.chars) do
    local r = c.rest
    print(string.format("  %s L%s: %s | rank %d, bonus %s, cap %s", key, tostring(c.level),
      r and string.format("%.1f%% @ %s, %s", r.pct, date("%d.%m %H:%M", r.t),
        r.resting and "inn" or "outside") or "no snapshot",
      c.wellRested or 0,
      c.restBonus and string.format("%.2f", c.restBonus) or "-",
      c.restCap and string.format("%.1f", c.restCap) or "-"))
    local m = c.restLastMeasure
    if m then
      print(string.format("      last login: %.1fh offline, %+.1f%%, bonus %.2f, %s",
        m.hours, m.gain, m.bonus or 0, m.result))
    end
  end
end

local function PlausibleCap(v) return v >= CAP_MIN and v <= CAP_MAX end

-- Compares the logout snapshot with the real value after login.
local function Measure()
  local char = ns.char
  local s = char and char.rest
  local now = ns.LiveRestedPercent()
  if s and now and loginTime and s.level == UnitLevel("player") then
    local hours = (loginTime - s.t) / 3600
    local gain = now - s.pct
    local m = { hours = hours, gain = gain, result = "too short" }
    if now > ns.RestedCap(char) + 0.5 and PlausibleCap(now) then
      char.restCap = now -- the cap is higher than assumed
      m.result = "cap raised"
    end
    if hours >= MIN_MEASURE_HOURS and gain >= MIN_MEASURE_GAIN then
      local base = s.resting and RATE_INN or RATE_OUT
      local bonus = gain / hours / base
      m.bonus = bonus
      if now >= ns.RestedCap(char) - 1 then
        -- Reached the cap while offline: the gain says nothing about the rate.
        if gain < base * Bonus(char) * hours * 0.9 and PlausibleCap(now) then
          char.restCap = now
          m.result = "cap measured"
        else
          m.result = "at cap"
        end
      elseif bonus >= BONUS_MIN and bonus <= BONUS_MAX then
        char.restBonus = bonus
        m.result = "bonus measured"
      else
        m.result = "implausible, ignored"
      end
    end
    char.restLastMeasure = m
  end
  measured = true
  Snapshot()
end

-- Measured values from older versions may be wrong: drop them once.
local function Migrate()
  if (NetPlayedDB.restedVersion or 0) >= DATA_VERSION then return end
  for _, c in pairs(NetPlayedDB.chars) do
    c.restRate, c.restCap = nil, nil
  end
  NetPlayedDB.restedVersion = DATA_VERSION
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
    Migrate()
    C_Timer.After(MEASURE_DELAY, Measure)
    C_Timer.NewTicker(SNAPSHOT_INTERVAL, function() Snapshot() end)
  elseif event == "PLAYER_LEVEL_UP" then
    C_Timer.After(1, function() Snapshot() end) -- UnitXPMax updates a moment later
  elseif event == "PLAYER_LOGOUT" then
    Snapshot(true)
  elseif event == "PLAYER_UPDATE_RESTING" then
    lastResting = IsRestingNow()
    Snapshot()
  else
    Snapshot()
  end
end)
