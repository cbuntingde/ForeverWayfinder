# Forever Wayfinder

Find vendors, trainers, service NPCs, dungeon and raid entrances, and boat and zeppelin docks on the world map and the minimap in World of Warcraft: Forever.

Forever Wayfinder reads its NPC location data from **QuestieDB** at runtime and displays everything through **HandyNotes**. No NPC data is bundled with the addon; those pins are built once per login from the QuestieDB you already have installed. Dungeon and raid entrances and transport docks are a small bundled table adapted from OpenMap's MIT-licensed Forever place data (see [docs/third-party-data.md](docs/third-party-data.md)).

![Forever Wayfinder settings panel](docs/screenshot-settings-1.12.0.png)

![Forever Wayfinder map location browser](docs/screenshot-map-1.12.0.png)

## Features

- Illustrated journal interface: parchment pages, leather-and-gold book chrome, serif headings and maroon-and-gold controls across the settings and search windows.
- Vendors drawn with an icon for what they actually sell: food and drink, trade and profession supplies, reagents, poisons, ammunition, weapons, armor, bags, tabards and mounts.
- Innkeepers, repair vendors, auctioneers, bankers, flight masters, stable masters, mailboxes, class, profession, portal, battle-pet and other trainers, weapon masters, spirit healers, battlemasters, barbers, transmogrifiers and tabard designers.
- Dungeon and raid entrances, including Forever's custom instances, and boat, zeppelin and airship docks, grouped under TRAVEL with the flight masters.
- All 22 categories are enabled by default, so a fresh install shows every service and travel location; uncheck any in settings to hide those pins.
- World map and minimap pins, each switchable.
- Optional continent-level pins that roll every zone up onto the continent map.
- Optional faction filter that hides services belonging to the opposite faction.
- Pin scale slider.
- HandyNotes plugin toggle, so the pins can also be switched from the HandyNotes options.
- Optional TomTom waypoints: right-click any pin.
- Draggable round minimap button.
- Search every indexed place by name or sub-name, with category and zone/map filters. Search uses case-insensitive substring matching (not fuzzy matching).
- A "Locations panel" checkbox in the Display settings to show or hide the browser independently of the map.
- World map location browser: the "Cartographer's Column", a branded sidebar built into the world map's own right-hand strip, listing every indexed location for the browsed map or all zones. Like Blizzard's quest log, it is a child of the map frame: the frame reserves its width, the map viewport ends before it, it sits beside the quest log when that is also open, and it runs the full inner height of the frame. It appears and hides only with the map. When the map is minimized and the quest log is showing, there is no room in the strip, so the column stays closed until the map is maximized or the quest log is closed.
- Map panning: drag with either mouse button once the map is zoomed in. Left drag is Blizzard's; right drag is added by the addon, and a right click that does not move still navigates up or zooms out as before.
- "What's here" group chips (SERVICES / TRAVEL / TRAINERS / PROFESSIONS / OTHER) with live location counts, and a facet tier of category chips, filter the list; clicking a section band or a chip again clears the filter.
- NEAR ME sorts rows by walking distance (HereBeDragons, bundled with HandyNotes) and adds the distance to each row; hovering a row shows a card with name, role, zone, coordinates, distance, and both click actions.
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
- [TomTom](https://www.curseforge.com/wow/addons/tomtom) (optional, for waypoints)

QuestieDB Forever 1.1.10 (contract 5) passed an offline scan with its published database and corrections. It supports Wayfinder's contract 4 requirement. Update QuestieDB through your addon manager and reload the game to pick up its latest data.

## Installation

1. Close the game.
2. Extract the `ForeverWayfinder` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
3. Start the game and make sure QuestieDB and HandyNotes are enabled.

Pins are indexed after you log in. The first run takes a moment; `/fw status` shows progress.

## Usage

- `/fw` or `/foreverwayfinder` opens or closes the settings panel.
- `/fw on` / `/fw off` enables or disables all pins.
- `/fw refresh` rebuilds the location index.
- `/fw reset` restores default settings.
- `/fw search` opens the location search window; filter by name, category, zone name, or map ID.
- `/fw browse` opens or closes the world map location browser (opening the map first if needed). While "Show panel with map" is on, the panel returns every time the map opens; the X hides it until the next open, and unticking that setting keeps it closed. The top-left map icon toggles it, and right-clicking that icon opens the location search window.
- `/fw find [text]` opens the map, shows the panel, and focuses the location filter (optionally with `text` filled in).
- `/fw stitch` toggles the experimental stitched map art for continents and the world map.
- `/fw clear` removes the last waypoint set by Forever Wayfinder (requires TomTom).
- `/fw status` prints index statistics, scan timings, invalid data counts, unavailable coordinates, and unmapped areas, and opens the same text in a copyable window for bug reports.
- `/fw icon` diagnoses the world map icon stack: library mode, managed buttons, anchor chain, screen rect, and overlap checks.
- `/fw map` diagnoses map pins for the current map and refreshes the open world map.
- Left-click the minimap button to open the panel, right-click it to toggle minimap pins, drag it to move it around the minimap.
- Hover a pin for the place names and coordinates. Right-click it to set a TomTom waypoint; left-click a dungeon or raid pin to open that instance's map.
- In search results, left-click to open/select the result's map when supported by the client; right-click to set a TomTom waypoint.
- In the browser panel, left-click a row to set a TomTom waypoint, right-click to open/select its map, click a group chip or category chip to filter, click the same one again to clear, use the marker beside a section band to fold it, and type in the filter box to narrow the list by name, category, or zone.

## Notes

- The zone-to-map mapping is decoded from QuestieDB's own support data, so new QuestieDB zone mappings are picked up without an addon update. Areas QuestieDB deliberately hides by mapping them to map 0 (Hall of Legends, Champions' Hall, Deeprun Tram) are counted as suppressed spawns rather than unmapped areas.
- If the panel says the addon is disabled, the reason is printed in chat: a missing dependency, an outdated QuestieDB contract, or unreadable zone data.

## License

MIT. See `LICENSE`.


## Diagnostics and development tests

- `/fw status` reports index totals, invalid records/spawns, unavailable positions, suppressed spawns, unmapped areas, scan timing and record errors.
- `/fw map` reports the render gates, HandyNotes registration, the current map's node and icon counts, a per-category shown-versus-skipped breakdown, and icon-path validity.
- Malformed QuestieDB records are skipped without aborting the full index build.
- Zone-map payloads are decoded in a restricted environment and validated before use.
- Pure Lua regression tests are in `tests/run.lua`; mocked WoW UI lifecycle tests (settings, search, the map browser in several atlas modes, and the stitched-art builder) are in `tests/ui-smoke.lua`. From the repository root, run `lua5.1 tests/run.lua` and `lua5.1 tests/ui-smoke.lua`.
- The standalone tests do not replace in-game testing against the declared client and supported QuestieDB/HandyNotes versions.

## Troubleshooting

- If the addon is disabled, read the reason printed in chat and check that QuestieDB and HandyNotes are enabled and current.
- If pins are missing in a zone, run `/fw status` and review the unavailable-position and unmapped-area samples. The addon does not invent coordinates for records that QuestieDB cannot place.
- If search does not open, try `/fw search` after `/reload`. Report whether the settings button, slash command, or both fail, along with any Lua error stack.
- To report a data or display issue, include the client build, QuestieDB and HandyNotes versions, character faction, affected map/zone, and the complete `/fw status` output.

## Release validation

See [the release-readiness audit](docs/RELEASE_READINESS_AUDIT.md) for the feature inventory, known limitations, automated checks, and required in-game release checklist. A passing Lua test suite does not replace testing against the target WoW Forever client and supported dependency versions.
