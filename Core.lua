local ADDON_NAME, ns = ...
local L = ns.L

local NP = CreateFrame("Frame")
ns.NP = NP

ns.ICON = "Interface\\AddOns\\NetPlayed\\media\\icon"
ns.ICON_TRANSPARENT = "Interface\\AddOns\\NetPlayed\\media\\icon-transparent"
do
  local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  ns.VERSION = getMeta and getMeta(ADDON_NAME, "Version") or ""
end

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
-- kind = "money" rows hold copper instead of seconds.
ns.ROWS = {
  { key = "played",    label = L.ROW_PLAYED,     short = L.SHORT_PLAYED   },
  { key = "net",       label = L.ROW_NET,        short = L.SHORT_NET      },
  { key = "active",    label = L.ROW_ACTIVE,     short = L.SHORT_ACTIVE   },
  { key = "afk",       label = L.ROW_AFK,        short = L.SHORT_AFK      },
  { key = "flight",    label = L.ROW_FLIGHT,     short = L.SHORT_FLIGHT   },
  { key = "dungeon",   label = L.ROW_DUNGEON,    short = L.SHORT_DUNGEON  },
  { key = "raid",      label = L.ROW_RAID,       short = L.SHORT_RAID     },
  { key = "pvp",       label = L.ROW_PVP,        short = L.SHORT_PVP      },
  { key = "scenario",  label = L.ROW_SCENARIO,   short = L.SHORT_SCENARIO },
  { key = "combat",    label = L.ROW_COMBAT,     short = L.SHORT_COMBAT   },
  { key = "dead",      label = L.ROW_DEAD,       short = L.SHORT_DEAD     },
  { key = "resting",   label = L.ROW_RESTING,    short = L.SHORT_RESTING  },
  { key = "mounted",   label = L.ROW_MOUNTED,    short = L.SHORT_MOUNTED  },
  { key = "gold",      label = L.ROW_GOLD,       short = L.SHORT_GOLD,       kind = "money" },
  { key = "goldSpent", label = L.ROW_GOLD_SPENT, short = L.SHORT_GOLD_SPENT, kind = "money" },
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
  goldIgnoreMailTrade = true,
  hudScale    = 1,    -- relative to the UI scale (1 = same as the rest of the UI)
  windowScale = 1,
  minimap     = { show = true, angle = 200 },
  rows = {
    played = true, net = true, active = false, afk = true, flight = true,
    dungeon = true, raid = false, pvp = false, scenario = false,
    combat = false, dead = false, resting = false, mounted = false,
    gold = true, goldSpent = false,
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
  DEFAULT_CHAT_FRAME:AddMessage("|T" .. ns.ICON_TRANSPARENT .. ":0|t |cff33ff99"
    .. L.ADDON_NAME .. "|r: " .. tostring(msg))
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

function ns.FormatMoney(copper)
  copper = math.floor(tonumber(copper) or 0)
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  if g > 0 then
    local gs = BreakUpLargeNumbers and BreakUpLargeNumbers(g) or tostring(g)
    return string.format("%sg %02ds", gs, s)
  elseif s > 0 then
    return string.format("%ds %02dc", s, c)
  end
  return string.format("%dc", c)
end

-- Formats a row value as time or money depending on the row kind.
function ns.FormatValue(row, v)
  if row.kind == "money" then return ns.FormatMoney(v) end
  return ns.FormatTime(v)
end

-- "Name" or "Name - Realm" (some clients return an empty realm name).
function ns.CharDisplayName(char)
  local realm = char.realm
  if realm and realm ~= "" and realm ~= "?" then
    return (char.name or "?") .. " - " .. realm
  end
  return char.name or "?"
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

local function GetRealm()
  local realm = GetRealmName and GetRealmName() or ""
  if (not realm or realm == "") and GetNormalizedRealmName then
    realm = GetNormalizedRealmName() or ""
  end
  return realm or ""
end

local function Trim(s)
  return type(s) == "string" and s:match("^%s*(.-)%s*$") or nil
end

-- All places that might hold the character name. WoW Forever characters have
-- first and last name ("Katy Praylie"), but the classic APIs may return only
-- the first name, so several sources are checked. Used by /np name, too.
function ns.NameSources()
  local first, second = UnitName("player")
  local sources = {
    { "UnitName", first },
    { "UnitName #2", second },
  }
  if UnitFullName then
    local a, b = UnitFullName("player")
    table.insert(sources, { "UnitFullName", a })
    table.insert(sources, { "UnitFullName #2", b })
  end
  if GetUnitName then
    table.insert(sources, { "GetUnitName", GetUnitName("player", true) })
  end
  local fs = _G.PlayerName
  if fs and fs.GetText then
    table.insert(sources, { "PlayerName", fs:GetText() })
  end
  return sources
end

-- Returns the full "First Last" name when any source provides it, otherwise
-- the plain name.
function ns.GetFullPlayerName()
  local first, second = UnitName("player")
  first = Trim(first) or "?"
  if first:find(" ") then return first end

  local realm = GetRealm()
  for _, src in ipairs(ns.NameSources()) do
    local v = Trim(src[2])
    -- Ignore "Name-Realm" style values and strip UI prefixes like "<Away>".
    if v then v = Trim(v:gsub("^<[^>]*>", "")) end
    if v and v:find(" ") and v:sub(1, #first + 1) == first .. " " then
      return v
    end
  end
  -- Some clients return the last name as second value of UnitName.
  second = Trim(second)
  if second and second ~= "" and second ~= realm and not second:find(" ") then
    return first .. " " .. second
  end
  return first
end

local function CharKey()
  local realm = GetRealm()
  local name = ns.GetFullPlayerName()
  return name .. "-" .. realm, name, realm
end

-- Moves a character entry to a new key (e.g. once the full name is known).
local function MoveChar(oldKey, newKey, newName)
  local db = NetPlayedDB
  local char = db.chars[oldKey]
  if not char or oldKey == newKey or db.chars[newKey] then return false end
  db.chars[newKey] = char
  db.chars[oldKey] = nil
  char.name = newName
  return true
end

-- Re-checks the name later: the player frame may not show the full name yet
-- at login time.
function ns.RefreshCharacterName()
  if not ns.char then return end
  local key, name = CharKey()
  if key ~= ns.charKey and MoveChar(ns.charKey, key, name) then
    ns.charKey = key
    if ns.RefreshMainWindow then ns.RefreshMainWindow() end
  end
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
  local db = NetPlayedDB
  -- Migrate data saved under the first name only.
  local firstName = UnitName("player")
  if not db.chars[key] and firstName and firstName ~= name then
    MoveChar(firstName .. "-" .. realm, key, name)
  end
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
  char.money = GetMoney and GetMoney() or char.money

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
local lastActivity = 0   -- GetTime() of the last detected player input

-- Addons cannot see raw keyboard/mouse input, so activity is derived from
-- things that only happen through input: sending chat (incl. typing /afk),
-- starting/stopping to move, casting, opening NPC/loot windows.
local function MarkActivity()
  lastActivity = GetTime()
end
ns.MarkActivity = MarkActivity

ns.ACTIVITY_LOOKUP = {}

local function HookChatActivity()
  if type(SendChatMessage) == "function" then
    hooksecurefunc("SendChatMessage", MarkActivity)
  end
  if C_ChatInfo and type(C_ChatInfo.SendChatMessage) == "function" then
    hooksecurefunc(C_ChatInfo, "SendChatMessage", MarkActivity)
  end
end

ns.ACTIVITY_EVENTS = {
  "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING", "UNIT_SPELLCAST_SENT",
  "GOSSIP_SHOW", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE",
  "MERCHANT_SHOW", "LOOT_OPENED",
}
for _, ev in ipairs(ns.ACTIVITY_EVENTS) do ns.ACTIVITY_LOOKUP[ev] = true end

-- The client flags you AFK automatically after 5 minutes without input. When
-- the flag appears, the idle time before it is added as AFK: the time since
-- the last detected activity, capped at 5 minutes. A manual /afk counts as
-- activity itself (chat hook), so it adds nothing.
local function OnAFKStart()
  if not NetPlayedDB.settings.afkLead then return end
  local now = GetTime()
  local since = math.max(lastAFKEnd, sessionStartGT, lastActivity)
  local extra = math.min(AFK_LEAD_SECONDS, now - since)
  -- Anything clearly below the auto-AFK delay was a manual /afk (or similar).
  if extra < AFK_LEAD_SECONDS - 30 then return end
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
-- Gold
--------------------------------------------------------------------------------

local lastMoney
local mailOrTradeOpen = false
local ignoreMoneyUntil = 0

local function OnMoneyChanged()
  local char = ns.char
  if not char or not GetMoney then return end
  local money = GetMoney()
  char.money = money
  if not lastMoney then lastMoney = money return end
  local delta = money - lastMoney
  lastMoney = money
  if delta == 0 then return end

  if ns.settings.goldIgnoreMailTrade
     and (mailOrTradeOpen or GetTime() < ignoreMoneyUntil) then
    return
  end

  local key = delta > 0 and "gold" or "goldSpent"
  local amount = math.abs(delta)
  AddTo(char.total, key, amount)
  AddTo(ns.CurrentLevelRecord(), key, amount)
  AddTo(ns.session, key, amount)
  if ns.UpdateDisplay then ns.UpdateDisplay() end
end

local function SetMailOrTrade(open)
  mailOrTradeOpen = open
  -- Money from a trade/mail can arrive a moment after the window closes.
  if not open then ignoreMoneyUntil = GetTime() + 2 end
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
  if silent and NetPlayedDB.settings.silentPlayed then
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

NP:RegisterEvent("ADDON_LOADED")
NP:RegisterEvent("PLAYER_LOGIN")
NP:RegisterEvent("PLAYER_LEVEL_UP")
NP:RegisterEvent("TIME_PLAYED_MSG")
NP:RegisterEvent("PLAYER_REGEN_DISABLED")
NP:RegisterEvent("PLAYER_REGEN_ENABLED")
NP:RegisterEvent("PLAYER_LOGOUT")
NP:RegisterEvent("PLAYER_MONEY")
NP:RegisterEvent("MAIL_SHOW")
NP:RegisterEvent("MAIL_CLOSED")
NP:RegisterEvent("TRADE_SHOW")
NP:RegisterEvent("TRADE_CLOSED")

NP:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON_NAME then return end
    NetPlayedDB = NetPlayedDB or {}
    NetPlayedDB.chars = NetPlayedDB.chars or {}
    NetPlayedDB.settings = CopyDefaults(DEFAULTS, NetPlayedDB.settings or {})
    NetPlayedDB.version = 1
    ns.settings = NetPlayedDB.settings

  elseif event == "PLAYER_LOGIN" then
    InitCharacter()
    ns.ResetSession()
    sessionStartGT = GetTime()
    lastActivity = GetTime()
    HookChatActivity()
    for _, ev in ipairs(ns.ACTIVITY_EVENTS) do pcall(NP.RegisterEvent, NP, ev) end
    lastTick = GetTime()
    lastMoney = GetMoney and GetMoney() or nil
    C_Timer.NewTicker(TICK, Tick)
    if ns.CreateDisplay then ns.CreateDisplay() end
    if ns.CreateMinimapButton then ns.CreateMinimapButton() end
    if ns.RegisterSettingsPanel then ns.RegisterSettingsPanel() end
    C_Timer.After(2, function() ns.RequestPlayed(true) end)
    C_Timer.After(3, ns.RefreshCharacterName)
    C_Timer.After(15, ns.RefreshCharacterName)
    ns.Print(L.LOADED)

  elseif event == "TIME_PLAYED_MSG" then
    OnTimePlayed(...)

  elseif event == "PLAYER_LEVEL_UP" then
    OnLevelUp(...)

  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    if ns.UpdateDisplayVisibility then ns.UpdateDisplayVisibility() end

  elseif ns.ACTIVITY_LOOKUP[event] then
    MarkActivity()

  elseif event == "PLAYER_MONEY" then
    OnMoneyChanged()

  elseif event == "MAIL_SHOW" or event == "TRADE_SHOW" then
    SetMailOrTrade(true)

  elseif event == "MAIL_CLOSED" or event == "TRADE_CLOSED" then
    SetMailOrTrade(false)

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
        ns.FormatValue(row, ns.GetValue(rec, row.key)),
        ns.FormatValue(row, ns.GetValue(char.total, row.key))))
    end
  end
end

--------------------------------------------------------------------------------
-- Diagnostics (to find APIs on new clients, e.g. the WoW Forever ruleset)
--------------------------------------------------------------------------------

-- Lists global functions/tables and C_* namespace functions whose name
-- contains the given text.
function ns.FindApi(text)
  text = (text or ""):lower()
  if text == "" then
    ns.Print("/np find <text>")
    return
  end
  local found = {}
  for k, v in pairs(_G) do
    if type(k) == "string" then
      local tv = type(v)
      if (tv == "function" or tv == "table") and k:lower():find(text, 1, true) then
        table.insert(found, k .. (tv == "function" and "()" or " {}"))
      end
      if tv == "table" and k:match("^C_") then
        for k2, v2 in pairs(v) do
          if type(k2) == "string" and type(v2) == "function" and k2:lower():find(text, 1, true) then
            table.insert(found, k .. "." .. k2 .. "()")
          end
        end
      end
    end
  end
  table.sort(found)
  ns.Print(string.format("%d match(es) for '%s'", #found, text))
  for i = 1, math.min(#found, 60) do print("  " .. found[i]) end
  if #found > 60 then print("  ...") end
end

-- Prints everything realm/PvP related that might reveal the ruleset.
function ns.PrintRealmInfo()
  local function Show(label, fn, ...)
    if type(fn) ~= "function" then
      print(string.format("  %s = (not available)", label))
      return
    end
    local res = { pcall(fn, ...) }
    if not res[1] then
      print(string.format("  %s = error", label))
      return
    end
    local parts = {}
    for i = 2, #res do parts[#parts + 1] = tostring(res[i]) end
    print(string.format("  %s = %s", label, #parts > 0 and table.concat(parts, ", ") or "nil"))
  end
  ns.Print("realm / ruleset info")
  Show("GetRealmName", GetRealmName)
  Show("GetNormalizedRealmName", GetNormalizedRealmName)
  Show("GetRealmID", GetRealmID)
  Show("GetZonePVPInfo", GetZonePVPInfo)
  Show("UnitIsPVP", UnitIsPVP, "player")
  Show("IsWarModeDesired", C_PvP and C_PvP.IsWarModeDesired)
  Show("IsWarModeActive", C_PvP and C_PvP.IsWarModeActive)
  Show("CanToggleWarMode", C_PvP and C_PvP.CanToggleWarMode, true)
  Show("GetCVar realmName", GetCVar, "realmName")
  Show("GetCVar portal", GetCVar, "portal")
end

--------------------------------------------------------------------------------
-- Slash commands
--------------------------------------------------------------------------------

SLASH_NETPLAYED1 = "/np"
SLASH_NETPLAYED2 = "/netplayed"
SlashCmdList.NETPLAYED = function(msg)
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
  elseif cmd == "name" then
    -- Debug: show every name source, helps to support new clients.
    ns.Print("-> " .. ns.GetFullPlayerName() .. "  (key: " .. tostring(ns.charKey) .. ")")
    for _, src in ipairs(ns.NameSources()) do
      print(string.format("  %s = %s", src[1], tostring(src[2])))
    end
  elseif cmd == "find" then
    ns.FindApi(rest)
  elseif cmd == "realm" then
    ns.PrintRealmInfo()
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

function NetPlayed_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then
    ns.ShowMainWindow("settings")
  else
    ns.ToggleMainWindow()
  end
end

function NetPlayed_OnAddonCompartmentEnter(_, menuButton)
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
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L.TIP_LEFT, 0.7, 0.7, 0.7)
  GameTooltip:AddLine(L.TIP_RIGHT, 0.7, 0.7, 0.7)
  GameTooltip:Show()
end

function NetPlayed_OnAddonCompartmentLeave()
  if GameTooltip then GameTooltip:Hide() end
end
