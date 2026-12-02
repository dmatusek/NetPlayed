local ADDON_NAME, ns = ...
local L = ns.L

local AFKT = CreateFrame("Frame")
ns.AFKT = AFKT

--------------------------------------------------------------------------------
-- Row / category definitions
--------------------------------------------------------------------------------

-- Categories are measured: every second we check which states are active and
-- add the elapsed time to each active category. Categories may overlap
-- (e.g. AFK inside a dungeon counts for both).
ns.CATEGORIES = {
  "afk", "flight", "dungeon", "raid", "pvp", "scenario",
  "combat", "dead", "resting", "mounted",
}

-- Rows shown in the display / overview. "played", "net" and "active" are
-- derived values, the rest map 1:1 to a category.
ns.ROWS = {
  { key = "played",   label = L.ROW_PLAYED   },
  { key = "net",      label = L.ROW_NET      },
  { key = "active",   label = L.ROW_ACTIVE   },
  { key = "afk",      label = L.ROW_AFK      },
  { key = "flight",   label = L.ROW_FLIGHT   },
  { key = "dungeon",  label = L.ROW_DUNGEON  },
  { key = "raid",     label = L.ROW_RAID     },
  { key = "pvp",      label = L.ROW_PVP      },
  { key = "scenario", label = L.ROW_SCENARIO },
  { key = "combat",   label = L.ROW_COMBAT   },
  { key = "dead",     label = L.ROW_DEAD     },
  { key = "resting",  label = L.ROW_RESTING  },
  { key = "mounted",  label = L.ROW_MOUNTED  },
}
ns.ROW_BY_KEY = {}
for _, r in ipairs(ns.ROWS) do ns.ROW_BY_KEY[r.key] = r end

ns.COLUMNS = {
  { key = "level",   label = L.COL_LEVEL },
  { key = "total",   label = L.COL_TOTAL },
  { key = "session", label = L.COL_SESSION },
}

local DEFAULTS = {
  showHUD     = true,
  lockHUD     = false,
  hideInCombat = false,
  showPercent = false,
  silentPlayed = true,
  afkLead     = false,
  hudScale    = 1,
  rows = {
    played = true, net = true, active = false, afk = true, flight = true,
    dungeon = true, raid = false, pvp = false, scenario = false,
    combat = false, dead = false, resting = false, mounted = false,
  },
  columns = { level = true, total = true, session = false },
}

local AFK_LEAD_SECONDS = 300   -- client auto-AFK delay
local TICK = 1                 -- seconds between samples
local MAX_TICK_DELTA = 900     -- ignore absurd gaps (e.g. machine sleep)

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

local function CopyDefaults(src, dst)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      CopyDefaults(v, dst[k])
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
  return dst
end

-- Calls a state API defensively. Newer clients may return "secret" values in
-- restricted contexts; testing those can throw, so treat any error as false.
local function Safe(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, res = pcall(function(...) return fn(...) and true or false end, ...)
  return ok and res or false
end

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99" .. L.ADDON_NAME .. "|r: " .. tostring(msg))
end

function ns.FormatTime(sec)
  sec = math.floor(tonumber(sec) or 0)
  if sec < 0 then sec = 0 end
  local d = math.floor(sec / 86400)
  local h = math.floor((sec % 86400) / 3600)
  local m = math.floor((sec % 3600) / 60)
  local s = sec % 60
  if d > 0 then
    return string.format("%d%s %02dh %02dm", d, L.DAY, h, m)
  elseif h > 0 then
    return string.format("%dh %02dm", h, m)
  else
    return string.format("%dm %02ds", m, s)
  end
end

function ns.FormatDate(ts)
  if not ts or ts == 0 then return "-" end
  return date("%d.%m.%Y %H:%M", ts)
end

local function NewBucket()
  return { played = 0 }
end

-- Value of a row inside a bucket (level record, character total or session).
function ns.GetValue(bucket, key)
  if not bucket then return 0 end
  local played = bucket.played or 0
  if key == "played" then
    return played
  elseif key == "net" then
    return math.max(0, played - (bucket.afk or 0))
  elseif key == "active" then
    return math.max(0, played - (bucket.afk or 0) - (bucket.flight or 0))
  end
  return bucket[key] or 0
end

--------------------------------------------------------------------------------
-- Character data
--------------------------------------------------------------------------------

local function CharKey()
  local name = UnitName("player")
  local realm = GetRealmName and GetRealmName() or "?"
  return (name or "?") .. "-" .. (realm or "?"), name, realm
end

local function GetLevelRecord(char, level)
  local rec = char.levels[level]
  if not rec then
    rec = NewBucket()
    rec.tracked = 0
    rec.start = time()
    char.levels[level] = rec
  end
  return rec
end

local function InitCharacter()
  local key, name, realm = CharKey()
  local db = AFKTrackerDB
  local char = db.chars[key]
  if not char then
    char = {
      name = name, realm = realm,
      trackingSince = time(),
      total = NewBucket(),
      levels = {},
    }
    db.chars[key] = char
  end
  char.total = char.total or NewBucket()
  char.levels = char.levels or {}
  char.levelPlayed = char.levelPlayed or 0

  local _, classFile = UnitClass("player")
  char.class = classFile
  char.race = select(2, UnitRace("player"))
  char.faction = UnitFactionGroup("player")

  local level = UnitLevel("player")
  if char.level and level > char.level then
    -- Leveled without the addon running: close the old record, start fresh.
    local old = char.levels[char.level]
    if old and not old.finish then old.finish = 0; old.partial = true end
    char.levelPlayed = 0
  end
  char.level = level
  GetLevelRecord(char, level)
  char.lastSeen = time()

  ns.char = char
  ns.charKey = key
end

function ns.CurrentLevelRecord()
  local char = ns.char
  return char and char.levels[char.level]
end

--------------------------------------------------------------------------------
-- Session
--------------------------------------------------------------------------------

function ns.ResetSession()
  ns.session = NewBucket()
  ns.session.start = time()
  if ns.UpdateDisplay then ns.UpdateDisplay() end
end

--------------------------------------------------------------------------------
-- State sampling
--------------------------------------------------------------------------------

local state = {}
function ns.SampleState()
  local inInstance, instType = false, "none"
  if IsInInstance then
    local ok, a, b = pcall(IsInInstance)
    if ok then inInstance, instType = a, b end
  end

  state.afk      = Safe(UnitIsAFK, "player")
  state.flight   = Safe(UnitOnTaxi, "player")
  state.dungeon  = inInstance and instType == "party" or false
  state.raid     = inInstance and instType == "raid" or false
  state.pvp      = inInstance and (instType == "pvp" or instType == "arena") or false
  state.scenario = inInstance and instType == "scenario" or false
  state.combat   = Safe(UnitAffectingCombat, "player")
  state.dead     = Safe(UnitIsDeadOrGhost, "player")
  state.resting  = Safe(IsResting)
  state.mounted  = Safe(IsMounted) and not state.flight
  return state
end

local function AddTo(bucket, key, dt)
  bucket[key] = (bucket[key] or 0) + dt
end

local lastTick
local wasAFK = false
local lastAFKEnd = 0     -- GetTime() of the last AFK end
local sessionStartGT = 0 -- GetTime() at login

local function OnAFKStart()
  if not AFKTrackerDB.settings.afkLead then return end
  local now = GetTime()
  local extra = math.min(AFK_LEAD_SECONDS, now - math.max(lastAFKEnd, sessionStartGT))
  if extra <= 0 then return end
  local char = ns.char
  AddTo(char.total, "afk", extra)
  AddTo(ns.CurrentLevelRecord(), "afk", extra)
  AddTo(ns.session, "afk", extra)
end

local function Tick()
  local char = ns.char
  if not char then return end
  local now = GetTime()
  local dt = now - (lastTick or now)
  lastTick = now
  if dt <= 0 then return end
  if dt > MAX_TICK_DELTA then dt = TICK end

  local st = ns.SampleState()
  local rec = ns.CurrentLevelRecord()
  local total, session = char.total, ns.session

  total.played = total.played + dt
  char.levelPlayed = char.levelPlayed + dt
  rec.played = rec.played + dt
  rec.tracked = (rec.tracked or 0) + dt
  session.played = session.played + dt

  for _, key in ipairs(ns.CATEGORIES) do
    if st[key] then
      AddTo(total, key, dt)
      AddTo(rec, key, dt)
      AddTo(session, key, dt)
    end
  end

  if st.afk and not wasAFK then
    OnAFKStart()
  elseif wasAFK and not st.afk then
    lastAFKEnd = now
  end
  wasAFK = st.afk

  char.lastSeen = time()
  if ns.UpdateDisplay then ns.UpdateDisplay() end
end

--------------------------------------------------------------------------------
-- /played synchronisation
--------------------------------------------------------------------------------

local suppressPlayedUntil = 0

local function WrapPlayedPrinter(tbl, fname)
  local orig = tbl and tbl[fname]
  if type(orig) ~= "function" then return false end
  tbl[fname] = function(...)
    if GetTime() < suppressPlayedUntil then
      suppressPlayedUntil = 0
      return
    end
    return orig(...)
  end
  return true
end

local playedHooked = false
local function HookPlayedOutput()
  if playedHooked then return end
  playedHooked = true
  -- Different client generations print /played through different functions.
  WrapPlayedPrinter(_G, "ChatFrame_DisplayTimePlayed")
  if type(_G.ChatFrameUtil) == "table" then
    WrapPlayedPrinter(_G.ChatFrameUtil, "DisplayTimePlayed")
  end
end

function ns.RequestPlayed(silent)
  if not RequestTimePlayed then return end
  if silent and AFKTrackerDB.settings.silentPlayed then
    HookPlayedOutput()
    suppressPlayedUntil = GetTime() + 5
  end
  RequestTimePlayed()
end

local function OnTimePlayed(totalTime, levelTime)
  local char = ns.char
  if not char or not totalTime then return end
  char.total.played = totalTime
  char.levelPlayed = levelTime or char.levelPlayed
  char.playedSync = time()

  local rec = ns.CurrentLevelRecord()
  if rec and levelTime then
    if not rec.synced then
      rec.synced = true
      -- More than 2 minutes of level time we did not see ourselves means the
      -- addon was installed (or disabled) mid-level.
      if levelTime - (rec.tracked or 0) > 120 then rec.partial = true end
    end
    rec.played = levelTime
  end
  if ns.UpdateDisplay then ns.UpdateDisplay() end
end

--------------------------------------------------------------------------------
-- Level up
--------------------------------------------------------------------------------

local function OnLevelUp(newLevel)
  local char = ns.char
  if not char or not newLevel then return end
  local old = ns.CurrentLevelRecord()
  if old then old.finish = time() end
  for lvl = (char.level or newLevel - 1) + 1, newLevel do
    local rec = GetLevelRecord(char, lvl)
    if lvl < newLevel then rec.finish = time() end
  end
  char.level = newLevel
  char.levelPlayed = 0
  -- Resync shortly after so the level time matches the server again.
  C_Timer.After(3, function() ns.RequestPlayed(true) end)
  if ns.RefreshMainWindow then ns.RefreshMainWindow() end
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

AFKT:RegisterEvent("ADDON_LOADED")
AFKT:RegisterEvent("PLAYER_LOGIN")
AFKT:RegisterEvent("PLAYER_LEVEL_UP")
AFKT:RegisterEvent("TIME_PLAYED_MSG")
AFKT:RegisterEvent("PLAYER_REGEN_DISABLED")
AFKT:RegisterEvent("PLAYER_REGEN_ENABLED")
AFKT:RegisterEvent("PLAYER_LOGOUT")

AFKT:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON_NAME then return end
    AFKTrackerDB = AFKTrackerDB or {}
    AFKTrackerDB.chars = AFKTrackerDB.chars or {}
    AFKTrackerDB.settings = CopyDefaults(DEFAULTS, AFKTrackerDB.settings or {})
    AFKTrackerDB.version = 1
    ns.settings = AFKTrackerDB.settings

  elseif event == "PLAYER_LOGIN" then
    InitCharacter()
    ns.ResetSession()
    sessionStartGT = GetTime()
    lastTick = GetTime()
    C_Timer.NewTicker(TICK, Tick)
    if ns.CreateDisplay then ns.CreateDisplay() end
    if ns.RegisterSettingsPanel then ns.RegisterSettingsPanel() end
    C_Timer.After(2, function() ns.RequestPlayed(true) end)
    ns.Print(L.LOADED)

  elseif event == "TIME_PLAYED_MSG" then
    OnTimePlayed(...)

  elseif event == "PLAYER_LEVEL_UP" then
    OnLevelUp(...)

  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    if ns.UpdateDisplayVisibility then ns.UpdateDisplayVisibility() end

  elseif event == "PLAYER_LOGOUT" then
    if ns.char then ns.char.lastSeen = time() end
  end
end)

--------------------------------------------------------------------------------
-- Chat summary
--------------------------------------------------------------------------------

function ns.PrintSummary()
  local char = ns.char
  if not char then return end
  local rec = ns.CurrentLevelRecord()
  ns.Print(string.format(L.SUMMARY_HEAD, char.name, char.level))
  for _, row in ipairs(ns.ROWS) do
    if ns.settings.rows[row.key] then
      print(string.format(L.SUMMARY_LINE, row.label,
        ns.FormatTime(ns.GetValue(rec, row.key)),
        ns.FormatTime(ns.GetValue(char.total, row.key))))
    end
  end
end

--------------------------------------------------------------------------------
-- Slash commands
--------------------------------------------------------------------------------

SLASH_AFKTRACKER1 = "/afkt"
SLASH_AFKTRACKER2 = "/afktracker"
SlashCmdList.AFKTRACKER = function(msg)
  msg = strtrim((msg or ""):lower())
  local cmd, rest = msg:match("^(%S*)%s*(.-)$")
  local s = ns.settings

  if cmd == "" or cmd == "show" then
    ns.ToggleMainWindow()
  elseif cmd == "help" then
    for _, line in ipairs(L.HELP) do print(line) end
  elseif cmd == "hud" then
    s.showHUD = not s.showHUD
    ns.UpdateDisplayVisibility()
  elseif cmd == "lock" then
    s.lockHUD = not s.lockHUD
    ns.UpdateDisplayVisibility()
  elseif cmd == "config" or cmd == "options" then
    ns.ShowMainWindow("settings")
  elseif cmd == "played" then
    ns.PrintSummary()
  elseif cmd == "scale" then
    local v = tonumber(rest)
    if v and v >= 0.5 and v <= 2 then
      s.hudScale = v
      ns.UpdateDisplayLayout()
    end
  elseif cmd == "reset" and rest == "session" then
    ns.ResetSession()
  elseif cmd == "reset" and rest == "hud" then
    ns.ResetDisplayPosition()
  else
    for _, line in ipairs(L.HELP) do print(line) end
  end
end

--------------------------------------------------------------------------------
-- Addon compartment (minimap addon menu)
--------------------------------------------------------------------------------

function AFKTracker_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then
    ns.ShowMainWindow("settings")
  else
    ns.ToggleMainWindow()
  end
end

function AFKTracker_OnAddonCompartmentEnter(_, menuButton)
  if not GameTooltip then return end
  GameTooltip:SetOwner(menuButton or UIParent, "ANCHOR_LEFT")
  GameTooltip:AddLine(L.ADDON_NAME)
  local char, rec = ns.char, ns.CurrentLevelRecord()
  if char and rec then
    GameTooltip:AddDoubleLine(L.ROW_PLAYED, ns.FormatTime(char.total.played), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.ROW_AFK, ns.FormatTime(char.total.afk), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.ROW_NET .. " (" .. L.COL_LEVEL .. ")",
      ns.FormatTime(ns.GetValue(rec, "net")), 1, 1, 1, 1, 1, 1)
  end
  GameTooltip:Show()
end

function AFKTracker_OnAddonCompartmentLeave()
  if GameTooltip then GameTooltip:Hide() end
end
