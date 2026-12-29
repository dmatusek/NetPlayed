local _, ns = ...

-- Demo mode for screenshots: "/np demo" switches it on and off. Not listed in
-- /np help on purpose.
--
-- The saved data stays untouched: NetPlayedDB, ns.char and ns.session are never
-- replaced, so tracking simply continues in the background. Only the UI reads
-- its data through the ns.View* functions below, which return random
-- characters while the demo is on. ns.settings is a copy during the demo, so
-- changed settings, positions and the language are dropped as well.

local demo -- { db = { chars, charOrder }, key, session } while the demo is on

function ns.ViewDB() return demo and demo.db or NetPlayedDB end
function ns.ViewKey() if demo then return demo.key end return ns.charKey end
function ns.ViewSession() return demo and demo.session or ns.session end

-- The character being played, as shown in the UI.
function ns.ViewChar()
  if demo then return demo.db.chars[demo.key] end
  return ns.char
end

function ns.ViewLevelRecord()
  local char = ns.ViewChar()
  return char and char.levels[char.level]
end

function ns.SetViewSession(session)
  if demo then demo.session = session else ns.session = session end
end

--------------------------------------------------------------------------------
-- Random characters
--------------------------------------------------------------------------------

local HOUR, DAY = 3600, 86400

local FIRST = { "Aldric", "Brenna", "Corvin", "Dalia", "Eldan", "Fenja", "Garrick",
  "Hilda", "Isolde", "Joran", "Kaela", "Lorin", "Mirela", "Nerys", "Osric", "Runa",
  "Selka", "Tharen", "Ysra", "Zorin" }
local LAST = { "Ashford", "Brightwater", "Coldbrook", "Duskwood", "Emberfall", "Fairwind",
  "Greymantle", "Hawthorne", "Ironvale", "Longstride", "Moonbrook", "Oakenshade",
  "Ravenhill", "Silverleaf", "Stormcrest", "Thornfield", "Windmere", "Winterborn" }
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE",
  "WARLOCK", "DRUID" }

-- One of each kind the overview can show. The first one is "being played".
local CAST = {
  { min = 34, max = 56, ruleset = "normal" },
  { min = 60, max = 60, ruleset = "normal" },
  { min = 18, max = 45, ruleset = "normal" },
  { min = 40, max = 59, ruleset = "pvp" },
  { min = 12, max = 30, ruleset = "pvp" },
  { min = 20, max = 50, ruleset = "rp" },
  { min = 1,  max = 6,  ruleset = "normal", bank = true },
  { min = 10, max = 24, ruleset = "normal", hidden = true },
}

local function Between(a, b) return a + (b - a) * math.random() end

local function Shuffled(list)
  local t = {}
  for i, v in ipairs(list) do t[i] = v end
  for i = #t, 2, -1 do
    local j = math.random(i)
    t[i], t[j] = t[j], t[i]
  end
  return t
end

-- One level record; share = finished part of the level (1 = done).
local function RandomLevel(lvl, pace, share)
  local atMax = lvl >= ns.MAX_LEVEL
  local hours = atMax and Between(30, 90) or (0.1 + 0.0022 * lvl * lvl) * Between(0.75, 1.3)
  local rec = { played = math.floor(hours * HOUR * pace * share), synced = true }
  local function Part(key, a, b) rec[key] = math.floor(rec.played * Between(a, b)) end

  Part("afk", 0.02, math.random(5) == 1 and 0.22 or 0.1)
  Part("combat", 0.3, 0.45)
  Part("dead", 0.005, 0.03)
  Part("resting", 0.06, 0.18)
  if lvl >= 5 then Part("crafting", 0.005, 0.04) end
  if lvl >= 10 then Part("flight", 0.03, 0.08) end
  if lvl >= 10 and math.random(4) == 1 then Part("pvp", 0.05, 0.2) end
  if lvl >= 15 and (atMax or math.random(5) <= 2) then Part("dungeon", 0.12, 0.35) end
  if atMax then Part("raid", 0.1, 0.25) end
  if lvl >= 40 then Part("mounted", 0.1, 0.2) end

  -- Copper: about 20 silver at level 10, 15 gold at level 50.
  local gold = atMax and Between(300, 900) * 10000 or 4.2 * lvl ^ 2.68 * Between(0.7, 1.3)
  rec.gold = math.floor(gold * share)
  rec.goldSpent = math.floor(rec.gold * Between(0.4, 0.85))
  rec.tracked = rec.played
  return rec
end

local function RandomCharacter(kind, name, class, playing)
  local now = time()
  local char = {
    name = name, realm = "", class = class, ruleset = kind.ruleset,
    bank = kind.bank, hidden = kind.hidden,
    level = math.random(kind.min, kind.max),
    lastSeen = playing and now or now - math.floor(Between(0.2, kind.hidden and 40 or 5) * DAY),
    wellRested = math.random(0, ns.WELL_RESTED_MAX),
    total = { played = 0 }, levels = {},
  }

  -- Backwards from the last login, so the dates fit the played times.
  local pace, t = Between(0.8, 1.2), char.lastSeen
  for lvl = char.level, 1, -1 do
    local current = lvl == char.level
    local rec = RandomLevel(lvl, pace, current and Between(0.35, 0.85) or 1)
    if not current then rec.finish = t end
    t = t - math.floor(rec.played * Between(3, 6))
    rec.start = t
    char.levels[lvl] = rec
    for _, row in ipairs(ns.ROWS) do
      local v = rec[row.key]
      if v then char.total[row.key] = (char.total[row.key] or 0) + v end
    end
  end
  char.trackingSince = t
  char.levelPlayed = char.levels[char.level].played
  char.money = kind.bank and math.floor(Between(400, 1500) * 10000)
    or char.total.gold - char.total.goldSpent
  if char.level < ns.MAX_LEVEL then
    char.rest = { t = char.lastSeen, pct = Between(10, playing and 120 or 70),
      resting = playing or math.random(4) > 1, level = char.level }
  end
  return char
end

-- A part of the current level, so the columns fit together.
local function RandomSession(rec)
  local session, share = {}, Between(0.3, 0.6)
  for _, row in ipairs(ns.ROWS) do
    if rec[row.key] then session[row.key] = math.floor(rec[row.key] * share) end
  end
  return session
end

local runs = 0 -- new keys every time, so no old selection is kept

local function RandomDemo()
  runs = runs + 1
  local prefix = "demo" .. runs .. ":"
  local first, last, classes = Shuffled(FIRST), Shuffled(LAST), Shuffled(CLASSES)
  local chars = {}
  for i, kind in ipairs(CAST) do
    chars[prefix .. i] = RandomCharacter(kind, first[i] .. " " .. last[i], classes[i], i == 1)
  end
  local main = chars[prefix .. 1]
  return { db = { chars = chars }, key = prefix .. 1,
    session = RandomSession(main.levels[main.level]) }
end

--------------------------------------------------------------------------------
-- Switching
--------------------------------------------------------------------------------

function ns.ToggleDemo()
  if demo then
    demo = nil
    ns.settings = NetPlayedDB.settings
  else
    demo = RandomDemo()
    ns.settings = ns.CopyDefaults(NetPlayedDB.settings, {})
    ns.settings.showHUD = true
  end
  ns.SetLanguage(ns.settings.language)
  ns.RelocalizeUI() -- rebuilds the window, its widgets are bound to ns.settings
  ns.ApplyDisplayPosition()
  ns.UpdateDisplayVisibility()
  ns.UpdateMinimapButton()
  if demo then
    ns.ShowMainWindow("overview")
    ns.Print("Demo mode on. Your data is safe, nothing is saved. /np demo to end it.")
  else
    ns.RefreshMainWindow()
    ns.Print("Demo mode off.")
  end
end
