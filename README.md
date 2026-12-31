# Forever Wayfinder

Find vendors, trainers, service NPCs, dungeon and raid entrances, and boat and zeppelin docks on the world map and the minimap in World of Warcraft: Forever.

Forever Wayfinder reads its NPC location data from **QuestieDB** at runtime and displays everything through **HandyNotes**. No NPC data is bundled with the addon; those pins are built once per login from the QuestieDB you already have installed. Dungeon and raid entrances and transport docks are a small bundled table adapted from OpenMap's MIT-licensed Forever place data (see [docs/third-party-data.md](docs/third-party-data.md)).

![Forever Wayfinder settings panel](docs/screenshot-settings-1.12.0.png)

![Forever Wayfinder map location browser](docs/screenshot-map-1.12.0.png)

## Features

- Illustrated journal interface: parchment pages, leather-and-gold book chrome, serif headings and maroon-and-gold controls across the settings and search windows.
- Vendors drawn with a stock-category icon inferred from their service title: food and drink, trade and profession supplies, reagents, poisons, ammunition, weapons, armor, bags, tabards and mounts.
- Innkeepers, repair vendors, auctioneers, bankers, flight masters, stable masters, mailboxes, class, profession, portal, battle-pet and other trainers, weapon masters, spirit healers, battlemasters, barbers, transmogrifiers and tabard designers.
- Dungeon and raid entrances, including Forever's custom instances, and boat, zeppelin and airship docks, grouped under TRAVEL with the flight masters.
- All 22 categories are enabled by default and use custom bundled transparent `64×64` `.tga` icons (`Media/Icons/*.tga`) with deep bronze outlines for clear readability on both parchment maps and dark sidebars; uncheck any in settings to hide those pins.
- World map and minimap pins, each switchable.
- Optional continent-level pins that roll every zone up onto the continent map.
- Optional faction filter that hides services known to belong to the opposite faction. Unknown faction records remain visible and are counted in diagnostics.
- Pin scale slider.
- HandyNotes plugin toggle, so the pins can also be switched from the HandyNotes options.
- Optional terrain-aware walking routes (Shortest Path Forever) or TomTom waypoints: right-click any pin.
- Draggable round minimap button.
- Search every indexed place by name or sub-name, with category and zone/map filters. Search uses case-insensitive substring matching (not fuzzy matching).
- A "Locations panel" checkbox in the Display settings to save whether the browser opens alongside the world map.
- World map location browser: a docked sidebar built into the world map's own right-hand strip using native `WorldMapFrame` chrome polished to WoW Forever's antique-gold and dark-bronze palette, listing every indexed location for the browsed map or all zones. Like Blizzard's quest log, it is a child of the map frame: the frame reserves its width, the map viewport ends before it, it sits beside the quest log when that is also open, and it runs the full inner height of the frame. It appears and hides only with the map. When the map is minimized and the quest log is showing, there is no room in the strip, so the column stays closed until the map is maximized or the quest log is closed.
- Map panning: Blizzard's normal left drag remains unchanged. Opt in to **Right drag (experimental)** in Display settings to pan with the right mouse button outside combat. The enhancement uses private map-controller fields and is disabled by default.
- Choose a group below **This map** and **All zones**. Location counts appear on the group and category buttons, and selecting an active filter again clears it.
- NEAR ME ranks matching rows by straight-line yard distance before applying display limits, using the player position at render time (HereBeDragons, bundled with HandyNotes), not walking distance; hovering a row shows a card with name, role, zone, coordinates, distance, and both click actions.
- Location strip in the header: the player's zone, subzone and coordinates on the left, the map cursor's coordinates on the right.
- `/fw find [text]` opens the map, shows the panel, and focuses the location filter.
- The panel follows map changes, collapses sections, remembers its scope, and reopens from a round map icon in the top-left stack (registered through Questie's Krowi_WorldMapButtons library when installed, so it stacks below the map pin and Questie's button without overlapping either).
- Left-click a dungeon or raid pin to open that instance's map, outside combat.
- Optional experimental stitched map art (`/fw stitch`): overlays the zone art of a continent or the world map from the client's own map layers, under the existing pins.
- The settings window uses the same column design, with every category, display switch, waypoint and scale row in one grid; the scroll bar appears only on screens too short for the page.

## Requirements

- World of Warcraft: Forever (Interface 16001)
- [QuestieDB](https://www.curseforge.com/wow/addons/questiedb) (required)
- [HandyNotes](https://www.curseforge.com/wow/addons/handynotes) (required)
- [Shortest Path Forever](https://github.com/cjber/shortest-path-forever) (optional, API 2.6 or later of major version 2, for walking routes)
- [TomTom](https://www.curseforge.com/wow/addons/tomtom) (optional, for waypoints)

Wayfinder negotiates QuestieDB contract 4 using the current library accessor, with the older contract accessor as a compatibility fallback. QuestieDB Forever 1.1.15 (contract 6) was reviewed and its baked base data tested offline. The live correction and localization layers require client testing. Update QuestieDB through your addon manager and reload the game to pick up its latest data.

## Installation

1. Close the game.
2. Extract the `ForeverWayfinder` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
3. Start the game and make sure QuestieDB and HandyNotes are enabled.

Pins are indexed after you log in. The first run takes a moment; `/fw status` shows progress.

### Scan performance

Indexing reads local QuestieDB data, not server-side queries. It is paced at one callback every 50 ms, targeting 2 ms and at most 200 work units per callback. Individual dependency calls and records cannot be interrupted and may exceed the time target; diagnostics report the longest slice and over-budget counts. New scans start at least five seconds apart, duplicate requests coalesce, and indexing pauses during combat. Category toggles merely refresh the display; faction filtering rebuilds the index. These are Wayfinder's own conservative performance limits, not Blizzard-mandated numeric limits.

## Usage

- `/fw` or `/foreverwayfinder` opens or closes the settings panel.
- `/fw on` / `/fw off` enables or disables all pins.
- `/fw refresh` rebuilds the location index.
- `/fw reset` restores default settings.
- `/fw search` opens the location search window; filter by name, category, zone name, or map ID.
- `/fw browse` opens or closes the world map location browser (opening the map first if needed). The close button and top-left map icon save the open/closed preference across map opens and reloads. A temporarily incompatible map layout does not change that preference. Right-clicking the icon opens location search.
- `/fw find [text]` opens the map, shows the panel, and focuses the location filter (optionally with `text` filled in). If the native map opener is unavailable or refuses the request, open the map manually and retry. Map layout changes requested during combat apply when combat ends.
- `/fw stitch` toggles the experimental stitched map art for continents and the world map.
- `/fw clear` clears Wayfinder-owned walking navigation and/or TomTom waypoints.
- `/fw status` prints index statistics, scan timings, invalid data counts, unavailable coordinates, and unmapped areas, and opens the same text in a copyable window for bug reports.
- `/fw icon` diagnoses the world map icon stack: library mode, managed buttons, anchor chain, screen rect, and overlap checks.
- `/fw map` diagnoses map pins for the current map and refreshes the open world map.
- Left-click the minimap button to open the panel, right-click it to toggle minimap pins, drag it to move it around the minimap.
- Hover a pin for the place names and coordinates. Right-click it to navigate; left-click a dungeon or raid pin to open that instance's map.
- In search results, left-click to open/select the result's map when supported by the client; right-click to navigate.
- In the browser panel, left-click a row to navigate, right-click to open/select its map, click a group chip or category chip to filter, click the same one again to clear, use the marker beside a section band to fold it, and type in the filter box to narrow the list by name, category, or zone.

## Walking navigation

With Shortest Path Forever installed and Journeys enabled, selecting a location starts a walking-only journey from your current position. The provider draws and updates its route and guidance; Wayfinder supplies the destination. Turn off **Walking routes** in settings to prefer TomTom for the next selection. If the routing API is missing or unsupported, Wayfinder uses TomTom when available. If a valid routing API refuses a route, the refusal is reported rather than silently presenting a straight line as a walking route. Unsupported terrain or disconnected regions can make walking routes unavailable. No movement is automated. Clearing navigation only acts on Wayfinder-owned requests.

## Notes

- The zone-to-map mapping is decoded from QuestieDB's own support data, so new QuestieDB zone mappings are picked up without an addon update. Areas QuestieDB deliberately hides by mapping them to map 0 (Hall of Legends, Champions' Hall, Deeprun Tram) are counted as suppressed spawns rather than unmapped areas.
- If the panel says the addon is disabled, the reason is printed in chat: a missing dependency, an outdated QuestieDB contract, or unreadable zone data.

## License

MIT. See `LICENSE`.


## Diagnostics and development tests

- `/fw status` reports index totals, invalid records/spawns, unavailable positions, suppressed spawns, unmapped areas, scan timing and record errors.
- `/fw map` reports the render gates, HandyNotes registration, the current map's node and icon counts, a per-category shown-versus-skipped breakdown, and icon-path validity.
- Malformed QuestieDB records are skipped without aborting the full index build.
- Zone-map payloads are parsed as numeric table literals without executing dependency-provided Lua.
- Pure Lua regression tests are in `tests/run.lua`; mocked WoW UI lifecycle tests (settings, search, the map browser in several atlas modes, and the stitched-art builder) are in `tests/ui-smoke.lua`. From the repository root, run `lua5.1 tests/run.lua`, `lua5.1 tests/scan.lua`, `lua5.1 tests/lifecycle.lua`, and `lua5.1 tests/ui-smoke.lua` (also `noatlas` and `bare`). The optional `python tests/audit-installed-base.py` audits the installed QuestieDB Forever baked base rows using Python and a `lua` executable on PATH; it does not emulate corrections, localization, or native map conversion.
- The standalone tests do not replace in-game testing against the declared client and supported QuestieDB/HandyNotes versions.

## Troubleshooting

- If the addon is disabled, read the reason printed in chat and check that QuestieDB and HandyNotes are enabled and current.
- If pins are missing in a zone, run `/fw status` and review the unavailable-position and unmapped-area samples. The addon does not invent coordinates for records that QuestieDB cannot place.
- If search does not open, try `/fw search` after `/reload`. Report whether the settings button, slash command, or both fail, along with any Lua error stack.
- To report a data or display issue, include the client build, QuestieDB and HandyNotes versions, character faction, affected map/zone, and the complete `/fw status` output.

## Release validation

See [the December 22 full audit](docs/2026-12-22_FULL_ADDON_AUDIT.md) for current findings and remaining release gates, and [the release-readiness audit](docs/RELEASE_READINESS_AUDIT.md) for the feature inventory, known limitations, automated checks, and required in-game release checklist. A passing Lua test suite does not replace testing against the target WoW Forever client and supported dependency versions.
