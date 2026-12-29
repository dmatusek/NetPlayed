# Changelog

All notable changes to NetPlayed. Format based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions follow
[Semantic Versioning](https://semver.org/).

New entries go under **Unreleased**; `tools/build.sh release X.Y.Z` turns that
section into the new version.

## [Unreleased]

## [0.8.1] - 2026-12-29

### Changed
- Internal changes only, nothing new for players.

## [0.8.0] - 2026-12-29

### Added
- **Hide characters**: the "Hide character" button moves a character you no
  longer play to a collapsed "Hidden" group at the end of the list. All its
  data is kept and its times still count in the totals; its gold does not. You
  can show it again at any time, and logging in with it does so, too.

### Changed
- The display looks a little calmer: labels and zero values are dimmed so the
  actual times stand out, with softer borders and a bit more space. The gear
  for the settings only appears while the mouse is over the display.
- The display shows the addon name in its top left corner, and the column name
  even if only one column is enabled.
- The "Delete character" button is gone, so AFK time and level history can't be
  lost with a click. To delete a character's data for good, use
  `/np delete <name>`.

### Fixed
- Long times such as "13d 00h 25m" no longer wrap onto the next line in the
  display: columns now grow with their content.

## [0.7.0] - 2026-12-28

### Added
- **Bank characters**: tick "Bank character" in a character's details to move
  it to its own "Bank" group at the end of the list, which shows ruleset and
  gold instead of times. Everything is still tracked, and unticking it moves
  the character back.

### Changed
- **New look**: the window now looks like the game's own panels, with a metal
  frame, a solid background and tabs at the bottom.
- The character list is grouped by ruleset (Normal, PvP, RP, ...). Drag & drop
  changes the order within a group.
- The character list shows class icons, and names are in class color.
- The level table has subtle row shading, and the current level is highlighted.
- The display has a thin line below the column names.

## [0.6.0] - 2026-12-26

### Changed
- **Gold per ruleset**: the overview no longer adds up the gold of all your
  characters. It shows it separately for Normal, PvP and RP (and RP-PvP or
  Hardcore, if you play there). Each character's ruleset is shown in its
  details. Log in once with each character so NetPlayed learns its ruleset;
  until then its gold is listed under "Unknown". A "Reset" button next to it
  removes that gold, e.g. for characters you no longer play; played times are
  kept.

## [0.5.0] - 2026-12-09

### Added
- **Time to level 60**: once a character is level 60, NetPlayed shows how long
  it took to get there (played, AFK and net) and, separately, the time spent at
  level 60. It is in the character overview for every level 60 character, in
  the display (new column "To 60", the level column becomes "At 60"), in the
  addon menu tooltip and in `/np played`. Works for characters that reached 60
  before this update, too; played time is exact, AFK and net only cover what
  NetPlayed tracked (marked with "*" otherwise).
- A chat message with your time to 60 when you reach it.

### Changed
- The level table in the overview labels each line as a step ("59-60"
  instead of "59"), so it is clear that the line is the time from 59 to 60.

## [0.4.0] - 2026-12-04

### Added
- **Rested XP in the XP bar tooltip**: hover the XP bar to see how rested you
  are, as a percentage of a level.
- **Rested forecast for your alts**: the overview shows how rested each
  logged-out character is by now (marked with "~" as an estimate) and when it
  will be full, so you see at a glance which character is worth logging in.
  NetPlayed remembers whether a character logged out in an inn or city and
  checks its estimate against the real value at every login.
- **"Well Rested" legacy talent**: set the talent points (0-5) per character in
  the overview; the forecast includes the faster gain and the higher cap.
- **Character order**: drag characters in the overview list to sort them the
  way you like. Without a custom order they stay sorted by played time.
- `/np rested` shows the stored rested data per character (for
  troubleshooting).

## [0.3.1] - 2026-12-02

### Added
- New time category "Professions (crafting)": counts only while something is
  actually being crafted (cast bar running), including "Create all".

## [0.3.0] - 2026-12-02

### Added
- Languages: English, German, French and Russian. The addon follows the
  game language; another one can be picked under Settings → Language and
  applies immediately.
- Small gear in the top right corner of the display that opens the settings.
- Changelog; release notes for GitHub and CurseForge are taken from it.

### Changed
- German texts use the game's terms ("Stufe" instead of "Level").
- Gold amounts are shown with coin icons.

## [0.2.1] - 2026-12-02

### Fixed
- "Count auto-AFK delay as AFK" no longer adds 5 minutes of AFK time when you
  type `/afk` yourself. The delay is only counted if no activity (chat, moving,
  casting, NPC or loot windows) was detected during it.

## [0.2.0] - 2026-12-02

First release.

### Added
- Played, AFK and net time (without AFK) for the current level, the character
  and the current session, synced silently with `/played`.
- Per-level history with played, net and AFK time, finish date and average per
  level; current level on top, fixed header and sum line.
- Further time categories: flight, dungeon, raid, PvP, scenario, combat, dead,
  resting, mounted.
- Gold earned and spent per level, total and session; mail and trades ignored
  by default. Current gold per character and account total.
- Overview of all characters with totals across the account.
- Compact display with selectable rows (time types) and columns (level, total,
  session), optional percentages.
- Scale sliders for display and window, relative to the UI scale.
- Minimap button, addon compartment entry, entry in Esc → Options → AddOns.
- Support for WoW Forever first and last names; `/np name` shows the detected
  name.
- Slash commands `/np` and `/netplayed`.
- English and German localization.

[Unreleased]: https://github.com/dmatusek/NetPlayed/compare/v0.8.1...HEAD
[0.8.1]: https://github.com/dmatusek/NetPlayed/compare/v0.8.0...v0.8.1
[0.8.0]: https://github.com/dmatusek/NetPlayed/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/dmatusek/NetPlayed/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/dmatusek/NetPlayed/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/dmatusek/NetPlayed/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/dmatusek/NetPlayed/compare/v0.3.1...v0.4.0
[0.3.1]: https://github.com/dmatusek/NetPlayed/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/dmatusek/NetPlayed/compare/v0.2.1...v0.3.0
[0.2.1]: https://github.com/dmatusek/NetPlayed/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/dmatusek/NetPlayed/releases/tag/v0.2.0
