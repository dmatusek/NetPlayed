<p align="center">
  <img src="media/icon-400-transparent.png" alt="NetPlayed icon" width="128">
</p>

# NetPlayed – AFK & Played Time per Level

World of Warcraft addon for **WoW Forever** (Midnight API, interface `16001`).
Tracks `/played` per level and per character and subtracts AFK time, so you see
your **net leveling time**. It also tracks flight, dungeon and other time
categories plus gold earned and spent.

**Download:** [NetPlayed on CurseForge](https://www.curseforge.com/wow/addons/netplayed)
· [GitHub releases](https://github.com/dmatusek/NetPlayed/releases)

## Screenshots

<p>
  <img src="media/screenshots/window.png" alt="Compact display with level, total and session times" width="410">
</p>
<p>
  <img src="media/screenshots/characters.png" alt="Characters tab with per-level table" width="720">
</p>
<p>
  <img src="media/screenshots/settings.png" alt="Settings tab" width="720">
</p>

## Installation

Install it with the CurseForge app, or download the zip from
[CurseForge](https://www.curseforge.com/wow/addons/netplayed) or the
[GitHub releases](https://github.com/dmatusek/NetPlayed/releases) and unpack it
into `World of Warcraft/<client>/Interface/AddOns/`.

For development, copy or clone this folder to `World of Warcraft/<client>/Interface/AddOns/NetPlayed`.
The folder must be named `NetPlayed`.

If the client marks the addon as out of date, set `## Interface:` in
`NetPlayed.toc` to the value of `/dump select(4, GetBuildInfo())`.

## What is tracked

All categories are **always** tracked; the settings only control what is shown.
Categories can overlap (AFK inside a dungeon counts for both).

| Row | Meaning | Source |
|---|---|---|
| Played | like `/played` (total / current level) | `TIME_PLAYED_MSG`, counted up in between |
| Net (w/o AFK) | Played − AFK | derived |
| Active (w/o AFK & flight) | Played − AFK − flight | derived |
| AFK | AFK flag set | `UnitIsAFK` |
| Flight | flight master flight | `UnitOnTaxi` |
| Dungeon | 5-player instance | `IsInInstance` = `party` |
| Raid | raid instance | `raid` |
| PvP | battleground / arena | `pvp` / `arena` |
| Scenario/Delve | scenarios (and delves, if present) | `scenario` |
| Combat | in combat | `UnitAffectingCombat` |
| Dead/Ghost | dead or running as a ghost | `UnitIsDeadOrGhost` |
| Resting | inn / capital city | `IsResting` |
| Mounted | mounted (not on a flight) | `IsMounted` |
| Professions (crafting) | while a recipe is being crafted (cast bar running) | `UnitCastingInfo` (tradeskill cast) |
| Gold earned | sum of all money gains | `PLAYER_MONEY` |
| Gold spent | sum of all money losses | `PLAYER_MONEY` |

Every row exists in three scopes: **Level** (current level), **Total**
(character) and **Session** (since login).

Gold from the mailbox and from trades is ignored by default (configurable), so
money sent between alts does not distort the numbers. The current gold of each
character is stored as well and summed up per ruleset
(`C_GameRules.IsGameRuleActive`); a character counts as "Unknown" until it has
logged in once with this version.

### Rested XP

Hovering the XP bar adds a line with your rested XP as a percentage of the
current level, e.g. "Rested: 85% of a level" (the game caps it at 150 %).
Source: `GetXPExhaustion` / `UnitXPMax`. Hidden at max level.

For logged-out characters the overview shows an **estimate** ("~112 %") and
when they will be full. At logout (and every minute, in case of a disconnect)
NetPlayed stores the rested XP, the time and whether the character is in a
rest area. The estimate assumes the standard rules (+5 % of a level per 8 h in
an inn/city, a quarter of that outside, cap 150 %) plus the legacy talent
"Well Rested" (+4 % rate and cap per point, set per character in the
overview). At the next login the real value is compared with the snapshot;
from then on the measured rate (and the cap, once reached) is used. Changing
the talent rank discards the measured values. Logic: `Rested.lua`.

### Accuracy

- **Played** is synced silently with the server at login and after every level
  up, so it is exact.
- **AFK and all other categories** are only tracked from installation on. A level
  that started before the addon was installed is marked with `*` in the overview
  and is excluded from the per-level average.
- **Auto-AFK delay**: the game only flags you AFK after 5 minutes of inactivity.
  The option "Count auto-AFK delay as AFK" adds those 5 minutes retroactively.
  A manual `/afk` is detected (chat hook plus recent activity such as moving,
  casting or talking to NPCs) and adds nothing. The option is off by default.

## Usage

- **Display**: a small text block, drag with left click, right click opens the
  window. The small gear in its top right corner (visible on mouseover)
  opens the settings.
- **Window** (`/np`):
  - **Characters**: all characters with total and AFK time on the left, the sum
    over all characters and the gold per ruleset (Normal, PvP, RP, ...) on
    top; characters are grouped by ruleset, drag
    one to change the order within its group (default: by played time).
    Characters marked as bank character get their own group at the end.
    Characters you no longer play can be hidden: their data is kept and their
    times still count, but their gold does not. On the right a per-level table,
    newest level first, with played, net, AFK, further enabled categories and the
    date the level was finished. Column headers and a sum line stay fixed while
    scrolling. Below it the average per finished level. For level 60
    characters, two extra lines show the time it took to reach 60 and the time
    spent at 60 (played, AFK, net).
  - **Settings**: which rows and columns are shown, percentages, lock or hide the
    display in combat, minimap button, and sliders for display and window scale.
    100 % equals your current UI scale, so both follow when you change it.
- **Minimap button** with the addon icon: left click opens the window, right
  click the settings, drag moves it around the minimap.
- Also available via the addon compartment (if the client supports it) and
  Esc → Options → AddOns.

### Commands

```
/np                 open/close the window
/np hud             show/hide the display
/np lock            lock/unlock the display
/np config          open settings
/np played          print a summary to chat
/np scale 1.2       display scale (0.5–2, 1 = UI scale)
/np reset session   reset session values
/np reset hud       reset display position
/np delete <name>   permanently delete a character's data (asks first)
/np name            show the detected character name and all name sources
/np rested          show the stored rested XP snapshot per character (debug)
```

### Character names (first and last name)

WoW Forever characters have a first and a last name. The classic APIs partly
return only the first name (the last name comes as second return value of
`UnitName`). The addon therefore checks several sources (`UnitName`,
`UnitFullName`, `GetUnitName`, the player frame) and uses the first value of the
form "First Last". If the full name is only detected later, data stored under
the first name is migrated automatically. `/np name` shows what each source
returns.

## Languages

English, German, French and Russian. By default the addon uses the
language of the game client (English if the client language is not supported).
Settings → Language lets you pick another one; it applies immediately.

Terms follow the official WoW Forever client texts (GlobalStrings, see
[Ketho/BlizzardInterfaceResources](https://github.com/Ketho/BlizzardInterfaceResources/tree/forever/Resources/GlobalStrings)),
e.g. German "Stufe", French "JcJ", "ABS", "Donjon", "Gouffre", Russian
"Подземелье", "Вылазка". Strings live in `Locales.lua`;
missing keys fall back to English.

## Data

Stored account-wide in `WTF/Account/<ACCOUNT>/SavedVariables/NetPlayed.lua`
(`NetPlayedDB`): settings and all characters with their total and per-level
values.

## Files

```
NetPlayed.toc      addon metadata
Locales.lua        texts (English, German, French, Russian)
Core.lua           data model, time tracking, /played sync, slash commands
Rested.lua         rested XP snapshot, forecast and rate measurement
UI/Widgets.lua     small UI helpers (with fallbacks if templates are missing)
UI/Display.lua     the compact display
UI/Minimap.lua     minimap button
UI/XPTooltip.lua   rested XP line in the XP bar tooltip
UI/MainWindow.lua  overview window and settings
media/             icons (SVG sources, CurseForge PNGs, in-game TGAs), screenshots
tools/             build and icon scripts
CURSEFORGE.md      project description for CurseForge
CHANGELOG.md       version history
```

## Icon

`media/icon.svg` is the source, `media/icon-transparent.svg` the variant without
background. For CurseForge use `media/icon-400-transparent.png` (recommended) or
`media/icon-400.png` (dark background). `media/icon.tga` is the in-game icon for
the addon list (64×64, set in the TOC); `media/icon-transparent.tga` is used in
the window title, settings, minimap button and chat messages.
Regenerate with:

```
npm i @resvg/resvg-js@2.6.2
node tools/render-icon.js media/icon.svg media
```

### Social preview

`media/social-preview.png` (1280×640) is the GitHub social preview
(Settings → General → Social preview). Regenerate with:

```
npm i @resvg/resvg-js@2.6.2 @expo-google-fonts/inter@0.2.3
node tools/render-social.js media node_modules/@expo-google-fonts/inter
```

## Build & release (Linux)

Requires only `bash`, `python3` and `git`.

```
tools/build.sh package            build dist/NetPlayed-<version>.zip
tools/build.sh install [DIR]      build and unpack into your AddOns folder
                                  (DIR or environment variable WOW_ADDONS)
tools/build.sh release X.Y.Z      move CHANGELOG "Unreleased" to X.Y.Z, set TOC version,
                                  commit, push tag vX.Y.Z, build zip
                                  (GitHub Actions then creates the release)
tools/build.sh clean              remove dist/
```

The zip contains only the `NetPlayed/` folder with the TOC, every file listed in
the TOC and `media/*.tga`. The build fails if a file listed in the TOC is
missing and warns about Lua files that are not listed in the TOC.

When a `v*` tag is pushed, GitHub Actions (`.github/workflows/release.yml`)
builds the zip and attaches it to a GitHub release. The tag must match the TOC
version, otherwise the workflow fails. Upload the zip to CurseForge manually and
select "WoW Forever" as game version.

### Changelog

Every change goes into `CHANGELOG.md` under `## [Unreleased]`. `release` turns
that section into the new version and fails if it is empty. Each build writes
the section of the current version to `dist/RELEASE_NOTES.md`; the workflow
uses it as GitHub release text, and you can paste it into the CurseForge
changelog field.

Typical flow:

```
export WOW_ADDONS="$HOME/Games/wow-forever/Interface/AddOns"   # adjust path
tools/build.sh install            # test, then /reload in game
tools/build.sh release 0.2.0      # publish
```
