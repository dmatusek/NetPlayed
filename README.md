# NetPlayed – AFK & Played Time per Level

WoW-Addon für **WoW Forever** (Midnight-Schnittstelle, Interface `16001`).
Erfasst pro Charakter und pro Level die Spielzeit (`/played`), die AFK-Zeit
und die **Netto-Levelzeit ohne AFK** sowie weitere Zeiten wie Flug und Dungeon
und das eingenommene Gold.

> Tracks /played per level and character and subtracts AFK time. Net leveling
> time, AFK time, flight, dungeon and gold tracking. WoW Forever.

## Installation

Den Ordner `NetPlayed` (dieses Repo) nach `World of Warcraft/<Client>/Interface/AddOns/NetPlayed` kopieren oder klonen.
Der Ordnername muss `NetPlayed` heißen.

Falls der Client das Addon als „veraltet“ markiert, die Zeile `## Interface:` in
`NetPlayed.toc` an den Wert von `/dump select(4, GetBuildInfo())` anpassen.

## Was wird erfasst?

Alle Kategorien werden **immer** erfasst. Über die Einstellungen legst du nur
fest, was angezeigt wird. Kategorien können sich überschneiden: AFK in einem
Dungeon zählt also für beide.

| Zeile | Bedeutung | Quelle |
|---|---|---|
| Gespielt | wie `/played` (gesamt / aktuelles Level) | `TIME_PLAYED_MSG`, dazwischen hochgezählt |
| Netto (ohne AFK) | Gespielt − AFK | berechnet |
| Aktiv (ohne AFK & Flug) | Gespielt − AFK − Flug | berechnet |
| AFK | AFK-Flag gesetzt | `UnitIsAFK` |
| Flug | Flugmeister-Flug | `UnitOnTaxi` |
| Dungeon | 5er-Instanz | `IsInInstance` = `party` |
| Schlachtzug | Raid-Instanz | `raid` |
| PvP | Schlachtfeld / Arena | `pvp` / `arena` |
| Szenario/Tiefe | Szenarien (und Tiefen, falls vorhanden) | `scenario` |
| Kampf | im Kampf | `UnitAffectingCombat` |
| Tot/Geist | tot oder als Geist unterwegs | `UnitIsDeadOrGhost` |
| Erholung | Gasthaus / Hauptstadt | `IsResting` |
| Reittier | aufgesessen (ohne Flug) | `IsMounted` |
| Gold eingenommen | Summe aller Goldzuwächse | `PLAYER_MONEY` |
| Gold ausgegeben | Summe aller Goldabgänge | `PLAYER_MONEY` |

Gold aus Briefkasten und Handel wird standardmäßig ignoriert (einstellbar),
damit Gold von Twinks die Werte nicht verfälscht. Das aktuelle Gold jedes
Charakters wird ebenfalls gespeichert.

Jede Kategorie gibt es in drei Bereichen: **Level** (aktuelles Level),
**Gesamt** (Charakter) und **Sitzung** (seit dem Login).

### Hinweise zur Genauigkeit

- **Gespielt** wird beim Login und nach jedem Levelaufstieg still mit dem Server
  abgeglichen und ist damit exakt.
- **AFK und die anderen Kategorien** werden erst ab der Installation erfasst.
  Ein Level, das schon vor der Installation begonnen hat, ist in der Übersicht
  mit `*` markiert und fließt nicht in den Level-Durchschnitt ein.
- **Auto-AFK-Vorlauf**: Das Spiel setzt dich erst nach 5 Minuten Inaktivität
  auf AFK. Mit der Option „Auto-AFK-Vorlauf als AFK zählen“ werden diese
  5 Minuten nachträglich als AFK gezählt. Die Option ist standardmäßig aus.

## Bedienung

- **Anzeige**: ein kleiner Textblock, per Linksklick verschiebbar. Rechtsklick
  öffnet das Übersichtsfenster.
- **Übersichtsfenster** (`/np`):
  - **Charaktere**: links alle Charaktere mit Gesamtzeit und AFK, oben die Summe
    über alle Charaktere (inkl. Gold). Rechts eine Tabelle pro Level, das
    aktuelle Level oben, mit Gespielt, Netto, AFK, weiteren eingeblendeten
    Kategorien und dem Abschlussdatum. Spaltenköpfe und eine Summenzeile
    bleiben beim Scrollen stehen. Darunter der Durchschnitt pro
    abgeschlossenem Level.
  - **Einstellungen**: welche Zeilen und Spalten angezeigt werden, Prozentwerte,
    Anzeige fixieren oder im Kampf ausblenden, Minimap-Button usw. Dazu je ein
    Regler für die Skalierung von Anzeige und Fenster. 100 % entspricht der
    aktuellen UI-Skalierung des Spiels, die Regler passen sich also an, wenn
    du die UI-Skalierung änderst.
- **Minimap-Button** mit dem Addon-Icon: Linksklick öffnet das Fenster,
  Rechtsklick die Einstellungen, Ziehen verschiebt den Button am Minimap-Rand.
- Auch erreichbar über das Addon-Menü an der Minimap (falls vom Client
  unterstützt) und über Esc → Optionen → AddOns.

### Befehle

```
/np                 Übersichtsfenster öffnen/schließen
/np hud             Anzeige ein-/ausblenden
/np lock            Anzeige fixieren/lösen
/np config          Einstellungen öffnen
/np played          Zusammenfassung in den Chat
/np scale 1.2       Skalierung der Anzeige (0.5–2, 1 = UI-Skalierung)
/np reset session   Sitzungswerte zurücksetzen
/np reset hud       Anzeigeposition zurücksetzen
/np name            erkannten Charakternamen und alle Namensquellen anzeigen
```

### Charakternamen (Vor- und Nachname)

In WoW Forever haben Charaktere Vor- und Nachnamen. Die klassische API liefert
teils nur den Vornamen. Deshalb prüft das Addon mehrere Quellen
(`UnitName`, `UnitFullName`, `GetUnitName`, Namensfeld im Spielerfenster) und
nimmt den ersten Wert der Form „Vorname Nachname“. Wird der volle Name erst
später erkannt, werden die bisher unter dem Vornamen gespeicherten Daten
automatisch übernommen. `/np name` zeigt, welche Quelle was liefert.

## Daten

Gespeichert wird accountweit in `WTF/Account/<ACCOUNT>/SavedVariables/NetPlayed.lua`
(`NetPlayedDB`). Darin liegen die Einstellungen und alle Charaktere mit ihren
Gesamtwerten und Levelwerten.

## Dateien

```
NetPlayed.toc      Addon-Metadaten
Locales.lua        Texte (Deutsch / Englisch)
Core.lua           Datenmodell, Zeiterfassung, /played-Abgleich, Slash-Befehle
UI/Widgets.lua     Kleine UI-Helfer (mit Fallbacks, falls Templates fehlen)
UI/Display.lua     Die kompakte Anzeige
UI/Minimap.lua     Minimap-Button
UI/MainWindow.lua  Übersichtsfenster und Einstellungen
```

## Icon

`media/icon.svg` ist die Vorlage, `media/icon-transparent.svg` die Variante
ohne Hintergrund. Für CurseForge gibt es `media/icon-400-transparent.png`
(empfohlen) und `media/icon-400.png` (mit dunklem Hintergrund).
`media/icon.tga` ist das Ingame-Icon für die Addon-Liste (64×64, in der TOC
eingebunden), `media/icon-transparent.tga` wird im Fenstertitel, in den
Einstellungen, im Minimap-Button und in Chatmeldungen verwendet.
Neu erzeugen mit:

```
npm i @resvg/resvg-js@2.6.2
node tools/render-icon.js media/icon.svg media
```

## Build & Release (Linux)

Benötigt nur `bash`, `python3` und `git`.

```
tools/build.sh package            Zip bauen: dist/NetPlayed-<version>.zip
tools/build.sh install [DIR]      bauen und in den AddOns-Ordner entpacken
                                  (DIR oder Umgebungsvariable WOW_ADDONS)
tools/build.sh release X.Y.Z      Version in TOC setzen, committen, Tag vX.Y.Z pushen
tools/build.sh clean              dist/ löschen
```

Die Zip enthält nur den Ordner `NetPlayed/` mit TOC, allen in der TOC
gelisteten Dateien und `media/*.tga`. Das Skript bricht ab, wenn eine in der
TOC gelistete Datei fehlt, und warnt bei Lua-Dateien, die nicht in der TOC stehen.

Geplant: Beim Push eines Tags `v*` baut GitHub Actions
(`.github/workflows/release.yml`, noch nicht eingecheckt) die Zip und hängt sie
an ein GitHub-Release. Der Upload zu CurseForge erfolgt
(noch) manuell mit dieser Zip, als Spielversion „WoW Forever“ wählen.

Typischer Ablauf:

```
export WOW_ADDONS="$HOME/Games/wow-forever/Interface/AddOns"   # Pfad anpassen
tools/build.sh install            # testen, im Spiel /reload
tools/build.sh release 0.2.0      # veröffentlichen
```
