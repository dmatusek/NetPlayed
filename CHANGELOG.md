# Changelog

All notable changes to NetPlayed. Format based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions follow
[Semantic Versioning](https://semver.org/).

New entries go under **Unreleased**; `tools/build.sh release X.Y.Z` turns that
section into the new version.

## [Unreleased]

### Added
- The XP bar tooltip shows how rested you are, as a percentage of a level
  (up to 150 %).
- Rested XP forecast for your other characters: the overview shows how rested
  each character is by now (estimated, marked with "~") and when it will be
  full. NetPlayed remembers whether a character logged out in an inn or city
  and learns each character's real rate at the next login.
- Per-character setting for the legacy talent "Well Rested" (0-5 points),
  used for the forecast until the real rate has been measured.
- Characters in the overview list can be reordered by drag & drop. Without
  a custom order they stay sorted by played time.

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

[Unreleased]: https://github.com/dmatusek/NetPlayed/compare/v0.3.1...HEAD
[0.3.1]: https://github.com/dmatusek/NetPlayed/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/dmatusek/NetPlayed/compare/v0.2.1...v0.3.0
[0.2.1]: https://github.com/dmatusek/NetPlayed/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/dmatusek/NetPlayed/releases/tag/v0.2.0
