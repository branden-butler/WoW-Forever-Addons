# Changelog — ProfessionBars Forever

## 1.0.0-beta.3 — Profession tab selection fix (2026-12-03)

### Fixed
- Mining now selects the Mining/Smelting window directly.
- Fishing, Skinning and Herbalism select the correct native profession tabs rather than the last opened tab.
- Added profession-click regression coverage; fixes confirmed in game.

## 1.0.0-beta.2 — Display customization and recipe tools (2026-12-01)

### Display and settings
- Unified tabbed settings, class-colored accents, and modern Recipe Finder / Client Catalog.
- Optional Modern Tracker style, Blizzard fonts, colors, separate font sizes, capitalization, bar palettes, native profession textures, and custom panel backgrounds.
- Account-wide Saved Setups with optional shared login defaults; per-character visibility/order and optional combat hiding.
- Added Rogue Lockpicking/Poison and Mage Comprehension bars.
- Fixed title overhang and settings/minimap initialization.
- Recipe grouping, reagents, learning/use-level columns and automatic local vendor observations.

### Known limitations
- Learning requirements and acquisition/location data remain unavailable where not reliably reported.
- Class tradeskill progress is supported; complete Poisons/Comprehension recipe catalogs are not bundled.

### Added
- Recipe Finder is back: right-click a profession bar or the minimap icon, `/profbar recipes`, or the settings button.
- Browses the full client recipe catalog for each profession, merged with recipes scanned from your profession windows.
- Known / Missing status per character, tracked by spell ID. Recipes not yet scanned show **Not Scanned**; recipes the game does not report show **Unverified**.
- Upgrade line: next rank, skill needed, how to get it, and a trainer, with a **Trainer List** button. Unlearned professions list their starting trainers.
- Client Catalog reachable again via `/pbfcatalog`, `/profbar catalog`, a Recipe Finder button, and settings.

### Changed
- Learned flags are merged per recipe, so a partial profession load can no longer mark known recipes as missing.
- `/profbar capture` no longer saves unverified catalog candidates as scanned recipes.

## 1.0.0-beta.1 — First public beta (2026-11-12)

This is the first **public** beta release. Earlier beta-numbered ZIPs were internal troubleshooting builds and were not published releases.

### Included
- Progress bars for primary and secondary professions and character skills
- Compact grouped and individual layouts
- Adjustable category headings, bar dimensions, opacity, and visibility
- Settings and minimap controls
- Clicking Defense or a weapon skill opens the Character pane

### Deferred features
- Select the Skills tab manually after opening the Character pane; automatic tab navigation is a future enhancement.
- Recipe Browser and Client Catalog are hidden while being improved, including their right-click entry points.
- Official WoW Classic and Retail compatibility are not yet supported.

### Beta feedback
Please use the [bug report form](https://github.com/branden-butler/WoW-Forever-Addons/issues/new/choose) and include your client build, steps to reproduce, and Lua errors.
