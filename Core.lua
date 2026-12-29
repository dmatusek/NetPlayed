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
  "combat", "dead", "resting", "mounted", "crafting",
}

-- Rows shown in the display / overview. "played", "net" and "active" are
-- derived values, the rest map 1:1 to a category.
-- kind = "money" rows hold copper instead of seconds.
-- Labels are resolved on access, so they always follow the active language.
local labelMeta = {
  __index = function(t, k)
    if k == "label" then return L[t.labelKey]
    elseif k == "short" then return L[t.shortKey] end
  end,
}
local function Row(key, name, kind)
  return setmetatable({ key = key, labelKey = "ROW_" .. name, shortKey = "SHORT_" .. name,
    kind = kind }, labelMeta)
end

ns.ROWS = {
  Row("played",    "PLAYED"),
  Row("net",       "NET"),
  Row("active",    "ACTIVE"),
  Row("afk",       "AFK"),
  Row("flight",    "FLIGHT"),
  Row("dungeon",   "DUNGEON"),
  Row("raid",      "RAID"),
  Row("pvp",       "PVP"),
  Row("scenario",  "SCENARIO"),
  Row("combat",    "COMBAT"),
  Row("dead",      "DEAD"),
  Row("resting",   "RESTING"),
  Row("mounted",   "MOUNTED"),
  Row("crafting",  "CRAFTING"),
  Row("gold",      "GOLD",       "money"),
  Row("goldSpent", "GOLD_SPENT", "money"),
}
ns.ROW_BY_KEY = {}
for _, r in ipairs(ns.ROWS) do ns.ROW_BY_KEY[r.key] = r end

ns.COLUMNS = {
  setmetatable({ key = "level",   labelKey = "COL_LEVEL" },   labelMeta),
  setmetatable({ key = "tomax",   labelKey = "COL_TOMAX" },   labelMeta),
  setmetatable({ key = "total",   labelKey = "COL_TOTAL" },   labelMeta),
  setmetatable({ key = "session", labelKey = "COL_SESSION" }, labelMeta),
}

local DEFAULTS = {
  showHUD     = true,
  lockHUD     = false,
  hideInCombat = false,
  showPercent = false,
  silentPlayed = true,
  afkLead     = false,
  goldIgnoreMailTrade = true,
  language    = "auto", -- "auto" = game language, or enUS/deDE/frFR/ruRU
  hudScale    = 1,    -- relative to the UI scale (1 = same as the rest of the UI)
  windowScale = 1,
  minimap     = { show = true, angle = 200 },
  rows = {
    played = true, net = true, active = false, afk = true, flight = true,
    dungeon = true, raid = false, pvp = false, scenario = false,
    combat = false, dead = false, resting = false, mounted = false,
    crafting = true,
    gold = true, goldSpent = false,
  },
  columns = { level = true, tomax = true, total = true, session = false },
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
ns.CopyDefaults = CopyDefaults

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
    return string.format("%d%s %02d%s %02d%s", d, L.UNIT_DAY, h, L.UNIT_HOUR, m, L.UNIT_MIN)
  elseif h > 0 then
    return string.format("%d%s %02d%s", h, L.UNIT_HOUR, m, L.UNIT_MIN)
  else
    return string.format("%d%s %02d%s", m, L.UNIT_MIN, s, L.UNIT_SEC)
  end
end

local COIN_GOLD   = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local COIN_SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local COIN_COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"

function ns.FormatMoney(copper)
  copper = math.floor(tonumber(copper) or 0)
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  -- Coin icons instead of letters: language independent, like the game itself.
  if g > 0 then
    local gs = BreakUpLargeNumbers and BreakUpLargeNumbers(g) or tostring(g)
    return string.format("%s%s %02d%s", gs, COIN_GOLD, s, COIN_SILVER)
  elseif s > 0 then
    return string.format("%d%s %02d%s", s, COIN_SILVER, c, COIN_COPPER)
  end
  return string.format("%d%s", c, COIN_COPPER)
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
-- Max level: time to reach it and time spent at it
--------------------------------------------------------------------------------

ns.MAX_LEVEL = 60

-- Splits a max-level character's values: "to" = everything before reaching
-- the max level (total minus the max-level record), "at" = the max-level
-- record itself. Derived from the stored data, so it works for characters
-- that reached the max level before this feature existed, and stays fixed
-- while playing on (total and level record grow by the same amount).
-- nil until the level time was synced with /played, the split is exact then.
function ns.MaxLevelBuckets(char)
  if not char or (char.level or 0) < ns.MAX_LEVEL then return nil end
  local at = char.levels and char.levels[ns.MAX_LEVEL]
  if not at or not at.synced or not char.total then return nil end
  local to = {}
  for k, v in pairs(char.total) do
    if type(v) == "number" then to[k] = math.max(0, v - (at[k] or 0)) end
  end
  return to, at
end

-- True when every level below the max level was fully tracked, i.e. AFK and
-- the other categories in "to max" are complete (played time is always exact).
function ns.MaxLevelComplete(char)
  for lvl = 1, ns.MAX_LEVEL - 1 do
    local rec = char.levels[lvl]
    if not rec or rec.partial then return false end
  end
  return true
end

-- Date the max level was reached, if known.
function ns.MaxLevelReachedAt(char)
  local prev = char.levels[ns.MAX_LEVEL - 1]
  if prev and prev.finish and prev.finish > 0 then return prev.finish end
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

-- Rulesets in display order. Gold can't be moved between them.
ns.RULESETS = { "normal", "pvp", "rp", "rppvp", "hardcore" }

-- Ruleset of the current character, nil if the client doesn't tell. WoW
-- Forever hides the realm name, so the active game rules are the only source.
-- "Normal" has no rule of its own: it is the absence of the others.
function ns.DetectRuleset()
  local rules = Enum and Enum.GameRule
  if not (rules and rules.PvPRuleset and rules.RPRuleset
          and C_GameRules and C_GameRules.IsGameRuleActive) then return nil end
  local ok, pvp, rp, hardcore = pcall(function()
    local active = C_GameRules.IsGameRuleActive
    return active(rules.PvPRuleset), active(rules.RPRuleset),
      rules.HardcoreRuleset and active(rules.HardcoreRuleset)
  end)
  if not ok then return nil end
  if hardcore then return "hardcore" end
  if pvp and rp then return "rppvp" end
  return pvp and "pvp" or rp and "rp" or "normal"
end

-- Sums the current gold of all characters per ruleset. Characters that have
-- not logged in since rulesets are recorded end up under "unknown".
-- Hidden characters don't count: they may no longer exist in the game.
-- Returns a list of { ruleset, copper }, only rulesets with characters.
function ns.GoldByRuleset()
  local sums = {}
  for _, c in pairs(ns.ViewDB().chars) do
    local r = c.ruleset or "unknown"
    -- Without a ruleset only recorded gold counts, so a reset clears "unknown".
    if not c.hidden and (c.ruleset or c.money) then sums[r] = (sums[r] or 0) + (c.money or 0) end
  end
  local list = {}
  for _, r in ipairs(ns.RULESETS) do
    if sums[r] then list[#list + 1] = { r, sums[r] } end
  end
  if sums.unknown then list[#list + 1] = { "unknown", sums.unknown } end
  return list, sums.unknown ~= nil
end

-- Forgets the stored gold of characters without a known ruleset. It is
-- recorded again, with the ruleset, on their next login.
function ns.ResetUnknownGold()
  for _, c in pairs(ns.ViewDB().chars) do
    if not c.ruleset and not c.hidden then c.money = nil end
  end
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
  for i, k in ipairs(db.charOrder or {}) do
    if k == oldKey then db.charOrder[i] = newKey end
  end
  char.name = newName
  return true
end

-- Re-checks name and ruleset later: the player frame may not show the full
-- name yet at login time.
function ns.RefreshCharacterName()
  if not ns.char then return end
  ns.char.ruleset = ns.DetectRuleset() or ns.char.ruleset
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
  char.ruleset = ns.DetectRuleset() or char.ruleset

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

  char.hidden = nil -- played again

  ns.char = char
  ns.charKey = key
end

-- Permanently removes a character's data after a confirmation
-- (/np delete First Last; the name is not case sensitive).
function ns.DeleteCharacter(name)
  for key, c in pairs(ns.ViewDB().chars) do
    if name ~= "" and (c.name or key):lower() == name then
      if key == ns.ViewKey() then return ns.Print(L.DELETE_CURRENT) end
      return ns.ShowPopup("NETPLAYED_DELETE_CHAR", c.name or key, nil, key)
    end
  end
  ns.Print(L.DELETE_UNKNOWN)
end

function ns.CurrentLevelRecord()
  local char = ns.char
  return char and char.levels[char.level]
end

--------------------------------------------------------------------------------
-- Session
--------------------------------------------------------------------------------

function ns.ResetSession()
  local session = NewBucket()
  session.start = time()
  ns.SetViewSession(session)
  if ns.UpdateDisplay then ns.UpdateDisplay() end
end

--------------------------------------------------------------------------------
-- State sampling
--------------------------------------------------------------------------------

local state = {}

-- True only while a profession recipe is actually being crafted (the cast bar
-- is running), also during "Create all". An open profession window alone does
-- not count. UnitCastingInfo returns isTradeSkill as 6th value.
local function IsCraftingCast()
  if not UnitCastingInfo then return false end
  local ok, isTradeSkill = pcall(function()
    return select(6, UnitCastingInfo("player")) == true
  end)
  return ok and isTradeSkill or false
end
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
  state.crafting = IsCraftingCast()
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
  "MERCHANT_SHOW", "LOOT_OPENED", "TRADE_SKILL_SHOW",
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

  if NetPlayedDB.settings.goldIgnoreMailTrade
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
    if not rec.synced and ns.UpdateDisplayLayout and char.level >= ns.MAX_LEVEL then
      C_Timer.After(0, ns.UpdateDisplayLayout)
    end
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
  if newLevel >= ns.MAX_LEVEL then
    C_Timer.After(6, function()
      local to = ns.MaxLevelBuckets(char)
      if to then
        ns.Print(string.format(L.MAX_REACHED, ns.MAX_LEVEL,
          ns.FormatTime(to.played), ns.FormatTime(ns.GetValue(to, "net"))))
      end
    end)
  end
  if ns.UpdateDisplayLayout then ns.UpdateDisplayLayout() end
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
    ns.SetLanguage(ns.settings.language)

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
  local char = ns.ViewChar()
  if not char then return end
  local rec = ns.ViewLevelRecord()
  ns.Print(string.format(L.SUMMARY_HEAD, char.name, char.level))
  for _, row in ipairs(ns.ROWS) do
    if ns.settings.rows[row.key] then
      print(string.format(L.SUMMARY_LINE, row.label,
        ns.FormatValue(row, ns.GetValue(rec, row.key)),
        ns.FormatValue(row, ns.GetValue(char.total, row.key))))
    end
  end
  local to, at = ns.MaxLevelBuckets(char)
  if to then
    print(string.format(L.SUMMARY_MAX, L.COL_TOMAX,
      ns.FormatTime(to.played), ns.FormatTime(ns.GetValue(to, "net"))))
    print(string.format(L.SUMMARY_MAX, L.COL_ATMAX,
      ns.FormatTime(at.played), ns.FormatTime(ns.GetValue(at, "net"))))
  end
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
    print("  Ruleset = " .. tostring(ns.DetectRuleset()))
  elseif cmd == "delete" then
    ns.DeleteCharacter(rest)
  elseif cmd == "rested" then
    if ns.PrintRestedDebug then ns.PrintRestedDebug() end
  elseif cmd == "reset" and rest == "session" then
    ns.ResetSession()
  elseif cmd == "reset" and rest == "hud" then
    ns.ResetDisplayPosition()
  elseif cmd == "demo" then
    ns.ToggleDemo() -- for screenshots, deliberately not in the help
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
  local char, rec = ns.ViewChar(), ns.ViewLevelRecord()
  if char and rec then
    GameTooltip:AddDoubleLine(L.ROW_PLAYED, ns.FormatTime(char.total.played), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.ROW_AFK, ns.FormatTime(char.total.afk), 1, 1, 1, 1, 1, 1)
    local to, at = ns.MaxLevelBuckets(char)
    if to then
      GameTooltip:AddDoubleLine(L.ROW_NET .. " (" .. L.COL_TOMAX .. ")",
        ns.FormatTime(ns.GetValue(to, "net")), 1, 1, 1, 1, 1, 1)
      GameTooltip:AddDoubleLine(L.ROW_NET .. " (" .. L.COL_ATMAX .. ")",
        ns.FormatTime(ns.GetValue(at, "net")), 1, 1, 1, 1, 1, 1)
    else
      GameTooltip:AddDoubleLine(L.ROW_NET .. " (" .. L.COL_LEVEL .. ")",
        ns.FormatTime(ns.GetValue(rec, "net")), 1, 1, 1, 1, 1, 1)
    end
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L.TIP_LEFT, 0.7, 0.7, 0.7)
  GameTooltip:AddLine(L.TIP_RIGHT, 0.7, 0.7, 0.7)
  GameTooltip:Show()
end

function NetPlayed_OnAddonCompartmentLeave()
  if GameTooltip then GameTooltip:Hide() end
end
