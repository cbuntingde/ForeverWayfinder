# Changelog

## 1.14.0

- Add 22 custom bundled transparent `64×64` 32-bit RGBA `.tga` icons (`Media/Icons/*.tga`) for every category across world map pins, minimap pins, the sidebar, and settings, removing opaque square icon backgrounds and dark row icon boxes.
- Polish the stock `WorldMapFrame` sidebar to match WoW Forever's antique-gold and dark-bronze palette: warm-gold tinted `CS_HelpTextures` selection and hover states, gold zone title, bronze hairline dividers on the header/coordinate strip/footer, warm-tinted `StoryHeader-BG` section headers, and a warm-gold scrollbar thumb.
- Include `Media/` in release and validation zip packages.

- Phase 2: recover dependency startup on login, relevant addon-load events, or manual refresh; reject duplicate HandyNotes registrations and isolate optional UI failures.
- Version saved settings, migrate legacy flags safely, and preserve newer-version saved data during downgrades.
- Release map docking guards after native layout errors, invalidate partial geometry, and report retryable failures through `/fw status`.

- Phase 1: centralize Forever world-map opening and verify displayed map/focus results; report a manual fallback without forcing protected frame methods.
- Reject inaccessible client values before numeric or string operations; defer world-map docking and experimental stitched art during combat.
- Make private right-drag enhancement opt-in, capability-checked, and unavailable during lockdown; preserve native map controls.
- Ship matching Interface 16001 base and Camelot TOCs, enforce both in package validation, and run Lua 5.1 regression tests before publication.

- Fix the scan time budget to use an intra-frame clock. Pace local indexing at 50 ms intervals, 2 ms target, 200 work units maximum, 5-second restart cooldown, and pause in combat. Coalesce refreshes and report enumeration, over-budget slices, and invalid record IDs.
- Negotiate newer QuestieDB contracts; parse numeric zone mappings without executing source; use faction templates for mailbox filtering and report unknown factions. Index mailboxes independently of display settings.
- Rank nearest results before truncation, honor category filters consistently, and invalidate stale search rows, pin iterators, and browser selections during rebuilds.
- Harden map and waypoint actions, minimap drag scale, right-drag hook lifecycle and stitched-map resize/crop handling; report navigation cleanup failures.
- Extend regression coverage to scan scheduling, failure handling, faction data, result ordering, and all three UI fallback modes.

- Persist the location sidebar open/closed preference across map closes and reloads. Temporary layout restrictions do not change it.
- Refine docked map chrome, native close control, map icon state and navigation footer.
- Add an optional Shortest Path Forever walking-route provider (API 2.6+) with TomTom fallback and a Walking routes setting. Clear only Wayfinder-owned navigation.

## 1.13.2

- Fixed the blank location list when selecting All. Switching back from a category restores results in both This map and All zones.
- Updated the sidebar to use the Forever world map's toolbar and button artwork, search box, list scrollbar, and matching edge trim. Group and category filters stay visible above the results.
- Fixed keyboard waypoint creation so Enter passes the selected location's name to TomTom. Searching or refreshing clears stale selections.

## 1.13.1

- Dock the world map viewport at the sidebar edge, recalculate the map after docking, and restore Blizzard's viewport when the column closes. Keep the minimized map within the available UI width and remove the spare gap when category filters are hidden.
- Verified NPC and mailbox indexing against QuestieDB Forever 1.1.10, including its published corrections.
- Pass world continent IDs when converting entrance and dock coordinates. Resolve dungeon clicks through QuestieDB's instance-to-area mapping and verify that the destination belongs to the instance.
- Build manual CurseForge uploads from the selected release tag and include the OpenMap attribution in addon packages.

## 1.13.0

The traveling cartographer: travel locations, a map-integrated location
sidebar, clickable dungeon pins and an optional stitched-art overlay.

- Add travel locations to the index: 40 dungeon and raid entrance wings (including Forever's custom instances) and 23 boat, zeppelin and airship docks, with DUNGEONS, RAIDS and BOATS & ZEPPELINS categories under a new TRAVEL group. Flight masters move into TRAVEL; they still come from the QuestieDB NPC scan rather than a second taxi-node pass. Entrance and dock coordinates are a small static table adapted from OpenMap's MIT-licensed Forever data (see `docs/third-party-data.md`); world-yard positions are converted at runtime with `C_Map.GetMapPosFromWorldPos`, and `/fw status` reports any places skipped when that API is unavailable.
- Convert world positions with a plain `{ x, y }` table instead of requiring `CreateVector2D`, which the client itself does not need. Out-of-range conversion results are rejected rather than clamped onto a map edge; values within a float epsilon of 0 or 1 are accepted and clamped.
- Drop the two Zephras Isle transport origins, which have no UI map in the stitched set, instead of indexing rows that could only ever be skipped.
- Build the Cartographer's Column into the world map frame itself, the same way Blizzard attaches the quest log: the column is a `WorldMapFrame` child in its right-hand strip, anchored under the top border and beside the quest log when that is shown. The frame reserves the column's width, widening by it only while the map is minimized so the map keeps its 702 px viewport; a maximized map gives the strip up out of its existing width. `TitleCanvasSpacerFrame` is re-anchored so the map viewport ends before the column instead of running underneath it, and a stitched-art overlay is invalidated when the viewport changes. Remove the `IsMaximized` gate, the quest-sidebar lookup, the 0.5 s polling ticker, dragging and the saved free-floating position.
- Size the column from the map frame instead of the screen, and re-run the band layout on every `SetDisplayState` and maximized-size change plus once after the map opens. The column now ends on the frame's bottom edge in both minimized and maximized layouts instead of stopping at a fixed 880-unit cap.
- Add right-button drag panning to the world map canvas (`MapDrag.lua`). Blizzard's controller pans on left drag once the map is zoomed past fit and uses right release for navigate-up/zoom-out, but ignores right drag; the addon now drives the same scroll target from a right drag and suppresses the click action once the pointer leaves the click slop.
- Keep the column closed when the map is minimized and the quest log is open. That layout already fills the frame's right strip, so the addon hides the column, releases its reservation and leaves Blizzard's 702 + 333 width untouched. The column returns when the map is maximized or the quest log closes, if the user has it enabled; an explicit open in the blocked layout is refused with a chat note.
- Left-click a dungeon or raid pin to open that instance's map through `C_Map.OpenWorldMap`, falling back to `WorldMapFrame:SetMapID`. The action is refused during combat and when the client has no map for the instance; the pin tooltip advertises the click and `/fw search` covers crowded coordinates.
- Add an experimental stitched-art overlay (`/fw stitch`, `db.stitchWorld`): for continents and the world map, tile the client's own zone art layers over Blizzard's canvas so the map reads as one surface. It is opt-in, capped at 80 zones and 600 textures, deferred in combat, and does not change canvas size, zoom levels or scroll extents, so the seamless wheel-zoom world of a full map replacement remains out of scope.
- Clear a saved browser category that belongs to a different group, so upgrading cannot leave the column filtered to an empty list.
- Remove the column's collapse-to-rail mode: the header glyph, the saved `browserCollapsed` setting and the narrow rail layout are gone, so the column always shows the full browser. Saved settings drop the stale flag; the per-section fold markers are unchanged.
- Extend the offline suites: travel spawns, world conversion wrappers, entrance lookup and dungeon-map opening in `tests/run.lua`; sidebar docking, upgrade migration, map-show/hide lifecycle and the stitched-art builder in `tests/ui-smoke.lua`.
- Fix issues found in the 1.13.0 code review: read the release number from the TOC instead of a hand-maintained literal; rebuild the index when Mailboxes is re-enabled after a scan that skipped object data; guard the search window's `WorldMapFrame` fallback with the combat check and `pcall` already used by the dungeon opener; make Esc close the copyable report; reuse the `/fw map` diagnostic frame and texture; protect the map icon's canvas lookup; and report "open the map" from `/fw browse` only when the map actually opened.
- Add all fourteen modules to the CI syntax step and point the release and validation docs at the current `tests/run.lua` and `tests/ui-smoke.lua` suites instead of retired test filenames.

## 1.12.0

The Cartographer's Column: the world map location browser becomes an integrated
sidebar, and the settings window joins it on the same design. This release rolls
up the 1.4.0–1.11.1 work, which had not been published before.

- Redesign the map panel as the Cartographer's Column: a 28 px branded spine, an opaque banded leather page, a full-bleed header naming the browsed map, and a location strip with the player's zone/subzone/coordinates and the cursor position.
- Dock the column below the map's cursor strip and title bar instead of covering them, beside Blizzard's quest sidebar when it is shown; restored positions are pulled down until their top clears the header.
- Add "What's here" group chips (SERVICES / TRAINERS / PROFESSIONS / OTHER) with live location counts that filter the list; profession trainers are their own group.
- Add a facet tier of category chips for the selected group; category chips and section bands filter the list, a second click clears, and a marker folds a section.
- Add NEAR ME ordering by walking distance with per-row distances, and a hover card with name, role, zone, coordinates, distance, and both click actions.
- Give coordinates a fixed right-hand column so rows stay on one line; roles and names are ellipsized instead of wrapping.
- Add `/fw find [text]` (and expansion of the panel) to focus the location filter from anywhere.
- Rebuild the settings window on the same column design and reflow it into a three-column grid, so every category, DISPLAY switch, waypoint and scale row fits on one screen; the scroll bar now appears only on screens too short for the page.
- Search only returns enabled categories and also matches category names; the settings window shows the active waypoint and clears it.
- Stop the panel from capturing the keyboard: M and ESC reach the world map bindings again, and arrow/Enter navigation moves onto the filter box. Remove `Bindings.xml`, which this client rejects with "Unrecognized XML: Binding".
- Fix chip counts to count distinct locations, refuse filters for switched-off categories, end minimap drags on mouse-up anywhere, and convert cursor coordinates into the minimap's space.
- Stop the browser from re-enabling itself on open; rename the minimap-button flag to `showMinimapButton` with migration of the saved choice.
- Read the QuestieDB object table only when mailboxes are enabled, trim long setting labels, remove dead code, and split the `/fw` handler into one function per command.

## 1.3.0

World map location browser.

- Add a world map browser panel listing every indexed location, grouped under SERVICES / TRAINERS / OTHER POINTS OF INTEREST with per-category counts, collapsible headers, and a name filter.
- Redesign the panel as a leather-and-gold drawer docked flush to the map frame's right edge, with segmented "This map" / "All zones" tabs, cream filter input, body-font list rows, category counts, and a styled scrollbar; spacing is fixed so the close button, filter, list, and footer no longer overlap.
- Keep a round map icon in the top-left stack whenever the panel is closed; left-click toggles the panel and right-click opens the NPC search.
- Match the icon to Blizzard's map-pin template exactly (25 px medallion, 20 px glyph, 54 px tracking border, HIGH strata) and register it through Questie's Krowi_WorldMapButtons library when present, so the library owns the slot and can never overlap the map pin or Questie's button regardless of load order. A self-anchored fallback stacks under the pin when the library is absent.
- Add `/fw icon` diagnostics: library mode, every managed button, the icon's anchor chain and screen rect, and any overlapping frame.
- Unify the window chrome: the same maroon-and-gold close button in the browser, settings, search, and report windows; the map drawer gains a segmented scope bar, a map-name breadcrumb in the header, and a filter placeholder.
- Fix the panel's close button hiding only itself instead of the panel.
- "This map" lists the displayed map; "All zones" groups each category by zone and sets waypoints on each location's own map.
- Left-click a row for a TomTom waypoint; right-click opens/selects that map (combat-guarded). A "Clear waypoint" button clears the last waypoint.
- The panel follows zone/continent/city map changes and remembers its position, scope, and open state.
- Add `/fw browse` to open or close the browser and a "Locations panel" checkbox to the Display settings.
- Cache one pre-sorted row per indexed entry and share it between search and the browser; rebuilds no longer re-normalize every node on each keystroke or map change.
- Only cache successful map-name lookups, clamp the browser's per-category limit like search, and stop the panel reopening from a stale position after corrupted saved data.
- Rebuild the index when the faction filter is toggled or reset, so pins match the setting immediately.
- Keep the TomTom waypoint handle when a clear fails, verify the serif font fallback, and record interrupted scans separately in `/fw status` diagnostics.
- Validate `browserEnabled`, `browserMode` and saved window positions on load.

## 1.2.5

Dependency re-verification, trainer accuracy, and cleaner diagnostics.

- Re-verify against QuestieDB Forever 1.1.3 (contract 4) on client 1.60.1 build 70399; the refreshed Forever NPC and object data is picked up automatically.
- Classify hunter pet-family trainers (Bear, Boar, Cat, Wolf, Raptor, Turtle, Tallstrider and similar titles) as Pet Trainers instead of Other Trainers; riding instructors remain professions and word boundaries prevent false matches such as "Combat Trainer".
- Count QuestieDB's display-suppressed areas (Hall of Legends, Champions' Hall, Deeprun Tram) as suppressed spawns in `/fw status` instead of reporting them as unmapped areas.
- Add regression coverage for pet-family trainer classification, word-boundary matching, and zone suppression.

## 1.2.4

Settings checkbox border reliability fix.

- Fix settings checkboxes rendering without a visible border where backdrop templates are unavailable: the box now uses a solid cream fill with explicit 1px ink edges instead of a backdrop, with pixel snapping disabled so all four sides stay visible at fractional UI scales.

## 1.2.3

Search-window layering fix, deterministic CI, and packaging verification.

- Fix the search window's missing initial anchor so it opens centered and visibly.
- Ensure the search window is layered above the settings panel and remains above it when reopened.
- Add mocked WoW-frame regression coverage for search-window creation, visibility, focus, close, and reopen.
- Make CI install Lua 5.1 from the runner's package manager and run syntax, core regression, and search UI lifecycle checks.
- Document release readiness, feature boundaries, data limitations, and required in-game validation.

## 1.2.2

NPC/object identity fix, font fallback, and minimap drag reliability.

- Fix NPCs and objects sharing a numeric ID colliding at the same coordinates: entries are now de-duplicated on kind plus ID, so a mailbox is no longer dropped when an NPC reuses its ID and vice versa.
- Add a font fallback for the journal theme: when the MORPHEUS font is unavailable the text falls back to the standard UI font instead of failing to render.
- Fix minimap-button dragging: the button now registers both mouse-down and mouse-up clicks so drags are distinguished from clicks reliably.
- Remove unused color, media, and index-statistics bookkeeping left over from earlier revisions.
- Add regression coverage for NPC/object ID collisions and a packaging check that every file listed in the TOC exists.

## 1.2.1

World-map pin rendering fix, enable-all default categories, and journal theme correction.

- Fix world-map pins vanishing whenever any category was disabled: the node iterator stopped at the first pin whose categories were all hidden, dropping every later pin on that map. All enabled services now render regardless of which categories are hidden. Verified against Stormwind (179 nodes) and Elwynn data.
- Enable all 19 service categories by default so a fresh install shows every pin; uncheck any category to prune. Existing saved preferences are preserved on update.
- Fix the journal window border and corners drawing as missing-art squares: the theme now paints solid leather-and-gold borders and corners instead of relying on dialog textures the Forever client does not ship.
- Add `/fw map`, a copyable diagnostic that reports the render gates, HandyNotes registration, the current map's node and icon counts, a per-category breakdown of shown versus skipped pins, and icon-path validity, and refreshes the open world map.
- Add regression coverage for the world-map node iterator: skipped nodes must not terminate traversal, multiple maps are walked in order, and an all-disabled map is stepped over.

## 1.2.0

Illustrated-journal interface and a trainer-classification correctness fix.

- Redesign the settings and search windows as an illustrated journal: leather cover with gold filigree border and corners, parchment pages, serif headings, maroon-and-gold buttons, and cream inputs. Both windows share one theme so they read as a single book.
- Settings are laid out on a parchment page with grouped Services / Trainers / Other / Display sections, a pin-scale slider, and a footer status band with progress and actions.
- Search results render on parchment with serif NPC names and muted detail lines; filters use cream inputs with gold captions.
- Fix trainers that ship without the TRAINER npcFlag (notably warlock Demon Trainers): an explicit "trainer" title now classifies them, so they appear as trainer pins instead of vendor-only. Verified against QuestieDB Forever data: four additional genuine trainers, no false positives.
- Add regression coverage for the title-based trainer fallback and a guard against promoting non-trainer vendors.

## 1.1.0

NPC discovery and search improvements.

- Retain every NPC entry at shared map coordinates; no five-entry truncation.
- Add case-insensitive search by NPC name or sub-name.
- Add category and zone/map-name or map-ID filters.
- Add a dedicated scrollable search window, slash command, and settings shortcut.
- Left-click a result to select its map when the client exposes that API; right-click to set a TomTom waypoint when available.
- Add regression coverage for shared-location retention, filtering, and result limits.
- Centralize TomTom integration behind a waypoint provider with coordinate validation, and add `/fw clear` to remove the last Forever Wayfinder waypoint.
- Search result map selection now follows the client's proven open-world-map pattern (Questie-compatible), with a combat guard and a clear failure message.
- Precompute normalized search text at index time and cache map names so broad queries stay cheap; sort keys are computed once per result.
- The search window reports the disabled reason when a dependency is missing instead of claiming the index is still loading.
- Settings reset preserves the schema version; the copyable status report uses the guarded backdrop template.
- Expand the regression suite: faction filtering, scan lifecycle (restart, cancellation, idempotent rebuild, enumeration-failure recovery), saved-variable validation/reset, waypoint provider, and zone-override precedence.
- Verify dependency contracts against the installed QuestieDB Forever 1.0.14, HandyNotes v1.6.32, and TomTom v4.4.1-release.

## 1.0.0

Initial release.

- World map and minimap pins for vendors, trainers and service NPCs, built from QuestieDB data through HandyNotes.
- Vendor pins show an icon for what the vendor sells instead of the generic bag icon, and sales stock takes priority over the incidental repair flag on weaponsmiths and armor merchants.
- Category toggles for 19 NPC roles, grouped into Services, Trainers and Other points of interest.
- Display toggles for world map pins, minimap pins, continent pins and the faction filter, plus a master on/off switch.
- Pin scale slider and a draggable minimap button.
- Optional TomTom waypoints from a right-click on any pin.
- Slash commands: `/fw`, `/fw on|off`, `/fw refresh`, `/fw reset`, `/fw status`.


## 1.0.1

Reliability and development-foundation release.

- Extracted NPC trainer/category classification and data validation into a pure Lua module.
- Added defensive validation for NPC/object IDs, flags, map IDs and spawn coordinates.
- Isolated malformed records so one bad record does not abort the scan.
- Added scan generation checks, cancellation state, protected per-record indexing and enumeration error handling.
- Hardened QuestieDB zone-map decoding with a restricted chunk environment and validated mapping entries.
- Expanded `/fw status` diagnostics and added a standalone Lua regression harness.
- Preserved existing categories, settings, slash commands and map integrations.
