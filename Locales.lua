local _, ns = ...

-- Missing keys fall back to the key itself, so a typo never breaks the UI.
local L = setmetatable({}, { __index = function(_, k) return k end })
ns.L = L

-- English (default) ----------------------------------------------------------
L.ADDON_NAME        = "NetPlayed"
L.LOADED            = "loaded. Type |cffffd100/np help|r for commands."

L.COL_LEVEL         = "Level"
L.COL_TOTAL         = "Total"
L.COL_SESSION       = "Session"

L.ROW_PLAYED        = "Played"
L.ROW_NET           = "Net (w/o AFK)"
L.ROW_ACTIVE        = "Active (w/o AFK & flight)"
L.ROW_AFK           = "AFK"
L.ROW_FLIGHT        = "Flight"
L.ROW_DUNGEON       = "Dungeon"
L.ROW_RAID          = "Raid"
L.ROW_PVP           = "PvP (BG/Arena)"
L.ROW_SCENARIO      = "Scenario/Delve"
L.ROW_COMBAT        = "Combat"
L.ROW_DEAD          = "Dead/Ghost"
L.ROW_RESTING       = "Resting (inn/city)"
L.ROW_MOUNTED       = "Mounted"
L.ROW_GOLD          = "Gold earned"
L.ROW_GOLD_SPENT    = "Gold spent"

-- Short column headers for the level table
L.SHORT_PLAYED      = "Played"
L.SHORT_NET         = "Net"
L.SHORT_ACTIVE      = "Active"
L.SHORT_AFK         = "AFK"
L.SHORT_FLIGHT      = "Flight"
L.SHORT_DUNGEON     = "Dungeon"
L.SHORT_RAID        = "Raid"
L.SHORT_PVP         = "PvP"
L.SHORT_SCENARIO    = "Scenario"
L.SHORT_COMBAT      = "Combat"
L.SHORT_DEAD        = "Dead"
L.SHORT_RESTING     = "Resting"
L.SHORT_MOUNTED     = "Mounted"
L.SHORT_GOLD        = "Gold +"
L.SHORT_GOLD_SPENT  = "Gold -"

L.SUM               = "Sum"
L.MONEY             = "Gold"
L.SET_GOLD_IGNORE   = "Ignore gold from mail and trade"
L.SET_GOLD_IGNORE_TIP = "Money taken from the mailbox (e.g. sent from alts or auction sales) or received in a trade is not counted as earned/spent."

L.TAB_OVERVIEW      = "Characters"
L.TAB_SETTINGS      = "Settings"
L.ALL_CHARACTERS    = "All characters"
L.CHARACTER         = "Character"
L.LEVEL_SHORT       = "Lvl"
L.REACHED           = "Finished"
L.PARTIAL_HINT      = "* = level only partially tracked (addon installed mid-level). Played time is exact, other values only cover the tracked part."
L.TRACKING_SINCE    = "Tracked since: %s"
L.NO_LEVELS         = "No level data yet."
L.DELETE_CHAR       = "Delete character"
L.DELETE_CONFIRM    = "Really delete all NetPlayed data for %s?"
L.CURRENT           = "current"
L.AVG_LEVEL         = "Avg. per level (finished): %s  |  net: %s"

L.SET_ROWS          = "Shown rows"
L.SET_COLUMNS       = "Shown columns"
L.SET_GENERAL       = "General"
L.SET_SHOW_HUD      = "Show tracker display"
L.SET_LOCK_HUD      = "Lock display"
L.SET_PERCENT       = "Show percentage of played time"
L.SET_SILENT        = "Hide automatic /played chat output"
L.SET_AFK_LEAD      = "Count auto-AFK delay (5 min before the AFK flag) as AFK"
L.SET_AFK_LEAD_TIP  = "The game sets you AFK only after 5 minutes without input. If enabled, these 5 minutes are added to AFK time retroactively. A manual /afk is detected and adds nothing."
L.SET_COMBAT_HIDE   = "Hide display in combat"
L.RESET_HUD         = "Reset display position"
L.RESET_SESSION     = "Reset session"
L.OPEN_WINDOW       = "Open NetPlayed"
L.SET_SCALE         = "Scale"
L.SET_HUD_SCALE     = "Display scale"
L.SET_WINDOW_SCALE  = "Window scale"
L.SET_SCALE_HINT    = "100 % = your current UI scale"
L.SET_MINIMAP       = "Show minimap button"
L.TIP_LEFT          = "Left-click: open window"
L.TIP_RIGHT         = "Right-click: settings"
L.TIP_DRAG          = "Drag: move button"

L.DAY               = "d"
L.HELP = {
  "|cffffd100/np|r – open/close the overview window",
  "|cffffd100/np hud|r – show/hide the display",
  "|cffffd100/np lock|r – lock/unlock the display",
  "|cffffd100/np config|r – open settings",
  "|cffffd100/np played|r – print summary to chat",
  "|cffffd100/np scale <0.5-2>|r – display scale",
  "|cffffd100/np reset session|r – reset session values",
  "|cffffd100/np reset hud|r – reset display position",
  "|cffffd100/np name|r – show detected character name (debug)",
  "|cffffd100/np realm|r – show realm/ruleset info (debug)",
  "|cffffd100/np find <text>|r – list game API functions containing <text> (debug)",
}
L.SUMMARY_HEAD      = "Summary for %s (level %d):"
L.SUMMARY_LINE      = "  %s: level %s | total %s"

-- German ---------------------------------------------------------------------
if GetLocale() == "deDE" then
  L.LOADED            = "geladen. |cffffd100/np help|r für Befehle."

  L.COL_LEVEL         = "Level"
  L.COL_TOTAL         = "Gesamt"
  L.COL_SESSION       = "Sitzung"

  L.ROW_PLAYED        = "Gespielt"
  L.ROW_NET           = "Netto (ohne AFK)"
  L.ROW_ACTIVE        = "Aktiv (ohne AFK & Flug)"
  L.ROW_AFK           = "AFK"
  L.ROW_FLIGHT        = "Flug"
  L.ROW_DUNGEON       = "Dungeon"
  L.ROW_RAID          = "Schlachtzug"
  L.ROW_PVP           = "PvP (BG/Arena)"
  L.ROW_SCENARIO      = "Szenario/Tiefe"
  L.ROW_COMBAT        = "Kampf"
  L.ROW_DEAD          = "Tot/Geist"
  L.ROW_RESTING       = "Erholung (Gasthaus/Stadt)"
  L.ROW_MOUNTED       = "Reittier"
  L.ROW_GOLD          = "Gold eingenommen"
  L.ROW_GOLD_SPENT    = "Gold ausgegeben"

  L.SHORT_PLAYED      = "Gespielt"
  L.SHORT_NET         = "Netto"
  L.SHORT_ACTIVE      = "Aktiv"
  L.SHORT_AFK         = "AFK"
  L.SHORT_FLIGHT      = "Flug"
  L.SHORT_DUNGEON     = "Dungeon"
  L.SHORT_RAID        = "Raid"
  L.SHORT_PVP         = "PvP"
  L.SHORT_SCENARIO    = "Szenario"
  L.SHORT_COMBAT      = "Kampf"
  L.SHORT_DEAD        = "Tot"
  L.SHORT_RESTING     = "Erholung"
  L.SHORT_MOUNTED     = "Reittier"
  L.SHORT_GOLD        = "Gold +"
  L.SHORT_GOLD_SPENT  = "Gold -"

  L.SUM               = "Summe"
  L.MONEY             = "Gold"
  L.SET_GOLD_IGNORE   = "Gold aus Post und Handel ignorieren"
  L.SET_GOLD_IGNORE_TIP = "Gold aus dem Briefkasten (z. B. von Twinks oder Auktionsverkäufen) oder aus einem Handel zählt nicht als eingenommen/ausgegeben."

  L.TAB_OVERVIEW      = "Charaktere"
  L.TAB_SETTINGS      = "Einstellungen"
  L.ALL_CHARACTERS    = "Alle Charaktere"
  L.CHARACTER         = "Charakter"
  L.LEVEL_SHORT       = "Lvl"
  L.REACHED           = "Abgeschlossen"
  L.PARTIAL_HINT      = "* = Level nur teilweise erfasst (Addon mitten im Level installiert). Gespielt ist exakt, andere Werte decken nur den erfassten Teil ab."
  L.TRACKING_SINCE    = "Erfasst seit: %s"
  L.NO_LEVELS         = "Noch keine Leveldaten."
  L.DELETE_CHAR       = "Charakter löschen"
  L.DELETE_CONFIRM    = "Alle AFK-Tracker-Daten für %s wirklich löschen?"
  L.CURRENT           = "aktuell"
  L.AVG_LEVEL         = "Ø pro Level (abgeschlossen): %s  |  netto: %s"

  L.SET_ROWS          = "Angezeigte Zeilen"
  L.SET_COLUMNS       = "Angezeigte Spalten"
  L.SET_GENERAL       = "Allgemein"
  L.SET_SHOW_HUD      = "Tracker-Anzeige einblenden"
  L.SET_LOCK_HUD      = "Anzeige fixieren"
  L.SET_PERCENT       = "Anteil an der Spielzeit in % anzeigen"
  L.SET_SILENT        = "Automatische /played-Chatausgabe unterdrücken"
  L.SET_AFK_LEAD      = "Auto-AFK-Vorlauf (5 Min. vor AFK-Flag) als AFK zählen"
  L.SET_AFK_LEAD_TIP  = "Das Spiel setzt dich erst nach 5 Minuten ohne Eingabe auf AFK. Wenn aktiv, werden diese 5 Minuten rückwirkend als AFK gezählt. Ein manuelles /afk wird erkannt und zählt nichts dazu."
  L.SET_COMBAT_HIDE   = "Anzeige im Kampf ausblenden"
  L.RESET_HUD         = "Position zurücksetzen"
  L.RESET_SESSION     = "Sitzung zurücksetzen"
  L.OPEN_WINDOW       = "NetPlayed öffnen"
  L.SET_SCALE         = "Skalierung"
  L.SET_HUD_SCALE     = "Skalierung Anzeige"
  L.SET_WINDOW_SCALE  = "Skalierung Fenster"
  L.SET_SCALE_HINT    = "100 % = deine aktuelle UI-Skalierung"
  L.SET_MINIMAP       = "Minimap-Button anzeigen"
  L.TIP_LEFT          = "Linksklick: Fenster öffnen"
  L.TIP_RIGHT         = "Rechtsklick: Einstellungen"
  L.TIP_DRAG          = "Ziehen: Button verschieben"

  L.DAY               = "T"
  L.HELP = {
    "|cffffd100/np|r – Übersichtsfenster öffnen/schließen",
    "|cffffd100/np hud|r – Anzeige ein-/ausblenden",
    "|cffffd100/np lock|r – Anzeige fixieren/lösen",
    "|cffffd100/np config|r – Einstellungen öffnen",
    "|cffffd100/np played|r – Zusammenfassung im Chat",
    "|cffffd100/np scale <0.5-2>|r – Skalierung der Anzeige",
    "|cffffd100/np reset session|r – Sitzungswerte zurücksetzen",
    "|cffffd100/np reset hud|r – Anzeigeposition zurücksetzen",
    "|cffffd100/np name|r – erkannten Charakternamen anzeigen (Debug)",
    "|cffffd100/np realm|r – Realm-/Ruleset-Infos anzeigen (Debug)",
    "|cffffd100/np find <Text>|r – Spiel-API-Funktionen mit <Text> auflisten (Debug)",
  }
  L.SUMMARY_HEAD      = "Zusammenfassung für %s (Level %d):"
  L.SUMMARY_LINE      = "  %s: Level %s | Gesamt %s"
end
