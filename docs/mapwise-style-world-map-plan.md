# MapWise-style world map, scaled down into ForeverWayfinder — build plan (2026-11-29)

Question: how do we add a "world map replacement" that shows **all** location
types (vendors/trainers as today, plus flight, dungeon, raid, boat, zeppelin),
smaller than MapWise, built on ForeverWayfinder?

Verified build: `wowf` row of `.build.info` is `1.60.1.71139`; interface 16001.
Client APIs below are read from the 70938 UI snapshot at
`D:\wow-forever-server\wow-ui-source-forever` and from the open-source OpenMap
addon (see Sources); runtime presence still needs an in-game check.

## Key finding: this genre does not replace `WorldMapFrame`

MapWise is closed source, so it cannot be read. The open, Forever-targeted proof
is **OpenMap** (MIT code, `## Interface: 16001`). Its own architecture doc says it
*hosts* inside Blizzard's map, not replaces it:

- `ARCHITECTURE.md` — "Hosting it in Blizzard's map": hooks the scroll
  container's `CreateZoomLevels`, replaces `CalculateScrollExtentsAtScale` (to pan
  the whole world), sets the canvas scale and offset, and hides Blizzard's own
  art while its stitched canvas is shown.
- `Map/WorldMap.lua:1539` `hooksecurefunc(sc, "CreateZoomLevels", ...)`,
  `:1560` `hooksecurefunc(sc, "CalculateScrollExtents", ...)`,
  `:1543` `hooksecurefunc(sc, "ResetZoom", ...)`.
- `Map/Stitch.lua` — every zone's art placed on one canvas by
  `C_Map.GetMapRectOnMap(zone, 947)` (line 296), art from
  `C_Map.GetMapArtLayers(mapID)` (line 325).

So a "replacement" is really **one stitched canvas + our pins inside Blizzard's
`MapCanvas`**. The frame, the quest log, Questie, HandyNotes and TomTom keep
working. That is what makes it safe enough to build.

The full version is large: OpenMap is ~10k Lua lines across its map modules,
**1.5 MB of generated `Data/`**, and **728 MB of `Media/`** textures. "Smaller"
must mean skipping the art pipeline, not re-deriving it.

## Two tiers

### Tier 0 — overlay on Blizzard's maps (recommended first)

Keep Blizzard's per-zone, per-continent and per-dungeon canvases exactly as they
are. Add:

1. **All location types as pins**, by feeding new entries into the index
   ForeverWayfinder already has, and
2. the **fixed right sidebar** from `fixed-sidebar-and-travel-locations.md`.

You get every location type on the map, a sidebar that never moves, and the
existing browser, search and waypoints, for a small change. You do **not** get a
seamless world you can wheel-zoom across.

### Tier 1 — OpenMap-mini stitched world (only if Tier 0 is not enough)

A single world canvas of **zone base art only** (skip OpenMap's sea, gap-fill,
city cuts, lettering, fog, baked tiles, minimap detail and caves):

- one root frame on `WorldMapFrame:GetCanvas()`;
- one texture per zone, `SetTexture(C_Map.GetMapArtLayers(zone))`, positioned by
  `C_Map.GetMapRectOnMap(zone, 947)`;
- hook `WorldMapFrame.ScrollContainer` `CreateZoomLevels` /
  `CalculateScrollExtents` / `ResetZoom`; hide Blizzard art while stitched;
- never write Blizzard's layout tables (taint) — hooks only, and defer out of
  combat (OpenMap does the same: `Map/WorldMap.lua` `Attach`/`CombatOver`).

This is the expensive, fragile part and should follow Tier 0, not lead it.

## Why the extension is small inside ForeverWayfinder

ForeverWayfinder already has the one structure all four surfaces read:

- `Data.lua:266-300` — the index: `ns.index[mapID][coordKey] = { x, y, cats, entries }`
  where `coordKey` is normalized `x,y` ×10000, and each entry is
  `{ kind, id, name, sub, categories, ... }`.
- `Pins.lua:133` — a HandyNotes plugin `GetNodes2` iterates the index and draws
  the pins on the **world map and minimap**; tooltips and right-click waypoints
  are wired there.
- `Browser.lua` and `Search.lua` read the same index for the list and search.
- `Core.lua:586` (category table) and `:627-634` (group table) define the
  categories and the SERVICES / TRAINERS / etc. groups.

So a new location type is: **new index entries + a category + a group**. Pins,
list, search, filters and waypoints then come for free. That is the whole reason
a smaller version is realistic.

## Where each location type comes from

| Type | Source (this client) | Coordinates | Fallback |
| --- | --- | --- | --- |
| Vendors / trainers / services | QuestieDB via existing scan | normalized per map | — (done) |
| Flight masters | `C_TaxiMap.GetTaxiNodesForMap(mapID)` | `MapTaxiNodeInfo.position` (vector2, map-normalized) | existing QuestieDB `flight` |
| Dungeons / raids | `C_EncounterJournal.GetDungeonEntrancesForMap(mapID)` | `DungeonEntranceMapInfo.position` (vector2, map-normalized) | Questie `zones.dungeons[].entrance { area, x, y }` |
| Boats / zeppelins | none — data we carry | static `{ mapID, x, y }` docks | OpenMap `Data/Forever/Places.lua` `transports`/`sailings` as reference |

Details:

- **Flight masters.** `TaxiMapDocumentation.lua` `MapTaxiNodeInfo` is
  `{ nodeID, position, name, atlasName, faction, textureKit, isUndiscovered }`.
  `position` is already normalized for the queried map, so it goes straight into
  the index. `isUndiscovered` gives learned/unknown; `faction` feeds the existing
  faction filter. The addon already indexes QuestieDB `FLIGHT_MASTER` NPCs, so
  this is an upgrade to authoritative positions plus route data, not a rewrite.
- **Dungeons / raids.** `GetDungeonEntrancesForMap` returns one row per entrance
  with `position`, `name`, `journalInstanceID` and `atlasName`
  (`EncounterJournalDocumentation.lua:337-347`); the native pin uses
  `select(12, EJ_GetInstanceInfo(journalInstanceID))` as `isRaid`
  (`DungeonEntranceDataProvider.lua`). QuestieDB already ships entrance coords
  (`Questie/Database/SupportValidation.lua:132,168-176`,
  `zones.dungeons[instanceID].entrance`), so if `C_EncounterJournal` is absent on
  Forever, the same pins still build from Questie.
- **Boats / zeppelins.** No client API exists (no transport data in
  `Blizzard_WorldMap`, `Blizzard_FlightMap` or `Blizzard_MapCanvas`; Questie has
  no transports table; Travel Guide is not installed). Classic docks are a small
  fixed set, so a hand-held table is fine. OpenMap's generated
  `Places.transports` / `Places.sailings` show the exact shape
  (`{ "boat"|"zeppelin", route, continent, x, y, toContinent, toX, toY }`); if we
  vendor any of it, attribute OpenMap (MIT) and note the data is from Blizzard's
  tables.

Coordinate handling, Tier 0: the client returns **map-normalized** `position` for
the map you queried, which is exactly what the index stores. No world yards, no
HereBeDragons, no conversion needed. Tier 1 alone needs world placement, via
`GetMapRectOnMap(zone, 947)`.

## Concrete build steps (Tier 0)

1. **New module `Travel.lua`** (load before `Pins.lua`), run from the existing
   scan. For each type, append to the index with the same inserter `IndexNpc`
   uses (`Data.lua:266-300`); factor that insert into `ns:AddNode(mapID, x, y, cats, entry)`
   if it is currently inline.
   - Flight: loop continents (`1414`, `1415`) → `C_TaxiMap.GetTaxiNodesForMap`,
     add `{ flight = true }`.
   - Dungeon/raid: loop the map list the browser already knows (or
     `C_Map.GetMapChildrenInfo`) → `C_EncounterJournal.GetDungeonEntrancesForMap`,
     add `{ dungeon = true }` or `{ raid = true }` from `EJ_GetInstanceInfo`.
   - Boat/zeppelin: iterate the static dock table, add `{ boat = true }`.
2. **`Core.lua`** — add `dungeon`, `raid`, `boat` to the category table (`:586`)
   with icons (e.g. `Interface\Minimap\ObjectIcons`, taxi/zeppelin art), and a new
   **TRAVEL** group (`:627-634`) with settings toggles.
3. **`Pins.lua`** — none required (the provider is generic); optionally special
   tooltip titles and a left-click on a dungeon pin to open its map.
4. **`Browser.lua` / `Search.lua`** — automatic through the index; add the group
   chip.
5. **Sidebar** — dock into the map frame's right-hand strip, reserving its
   width the way Blizzard reserves the quest log's (see
   `fixed-sidebar-and-travel-locations.md`).

Tier 1, if chosen, is a separate module: build the zone-art canvas, hook the
scroll container, hide Blizzard art on stitch; pins stay on the HandyNotes
provider until the canvas needs its own layer.

## Effort / risk

| Phase | Work | Effort | Risk |
| --- | --- | --- | --- |
| A. Flight + dungeon/raid + boat into the index | one module + categories | S–M | Low (verify `C_EncounterJournal`/`C_TaxiMap` on 71139) |
| B. Fixed UI-parented sidebar | placement change | S | Low |
| C. Dungeon pin left-click opens the dungeon map | `WorldMapFrame:SetMapID` | S–M | Low |
| D. Stitched world canvas (Tier 1) | new module + scroll hooks + art | L | Med–High (taint, combat, performance) |

## Phase A status (implemented 2026-11-29)

`Travel.lua` indexes **40 dungeon/raid entrance wings** (including Forever's
custom instances) and **23 boat, zeppelin and airship docks** as a `travel`
scan phase after the NPC and object phases. It adds DUNGEONS, RAIDS and
BOATS & ZEPPELINS categories and a TRAVEL group, and moves flight masters into
that group. Flight masters themselves stay on the existing QuestieDB NPC scan:
a second `C_TaxiMap` pass would plot each one twice.

Implementation choices:

- Entrances and docks come from a small static table adapted from OpenMap's
  generated Forever data (MIT; see [third-party-data.md](third-party-data.md))
  rather than `C_EncounterJournal`/`C_TaxiMap`. Phase A therefore does not
  depend on those APIs existing in 71139; a native provider can replace or
  enrich the table later.
- World-yard positions are converted at runtime with
  `C_Map.GetMapPosFromWorldPos` (Eastern Kingdoms 1415, Kalimdor 1414). If the
  API is unavailable, the zone-normalized Forever instances still index and
  `/fw status` reports how many travel places were skipped.
- Zephras Isle (continent 2991) has no UI map in the stitched set; its two
  airship-origin rows were removed from the table, so the index has no travel
  place that can never be placed.
- `tests/run.lua` covers the spawn table (counts, unique IDs, category gating,
  clamping, missing converter); `tests/ui-smoke.lua` covers the TRAVEL chip and
  facet tier.
- Blizzard's own dungeon-entrance and flight-point map pins can sit under the
  same places. The new categories are switches, so double pins can be turned
  off from settings without touching the NPC scan.

## Phase B status (implemented 2026-11-29)

The column is now part of the world map frame. `Browser.lua` creates the panel
on `WorldMapFrame`, anchors it in the frame's right-hand strip below the title
band, and shows/hides it only with the map. A reservation pass mirrors
Blizzard's `SetQuestLogPanelShown`: `TitleCanvasSpacerFrame` is moved left so the
map viewport ends before the column, minimized maps widen by the column's width
(plus the quest log's when shown), and maximized maps donate the width out of
their existing footprint. `SetDisplayState`, `UpdateSpacerFrameAnchoring` and
`UpdateMaximizedSize` hooks keep the reservation in sync; it is deferred in
combat. The column's height follows the frame's inner height and is re-laid out
on every display-state change, so it reaches the frame's bottom edge; right-drag
canvas panning lives in `MapDrag.lua`, while left drag stays Blizzard's. The
minimized map with the quest log hides the column instead of widening the frame
by a second strip. `IsWorldMapMaximized`, `GetQuestSidebar`, `MaximizeWorldMap`,
`SyncMapState`, dragging and the saved free-floating position are removed.
`tests/ui-smoke.lua` covers the parent, dock anchors, viewport reservation in
maximized and minimized layouts, the quest-log split, the blocked quest-log
layout, full height in both layouts, right-drag panning, release on hide and
the map-show lifecycle.

## Phase C status (implemented 2026-11-29)

Entrance entries carry `instanceMapID` (one of the wing's own UI maps).
`ns.FindEntrance(node)` reports whether a pin can open a dungeon map, the pin
tooltip says so, and left-click calls `ns:OpenDungeonMap`, which uses
`C_Map.OpenWorldMap` with a `WorldMapFrame:SetMapID` fallback. It refuses in
combat and when `C_Map.GetMapInfo(instanceMapID)` returns nothing.
`tests/run.lua` covers the lookup, the open path, the combat refusal and the
missing-map refusal.

## Phase D status (implemented 2026-11-29, experimental)

`Stitch.lua` is the conservative Tier 1 subset, opt-in via `/fw stitch` or the
"Stitched art" display switch (`db.stitchWorld`, default off):

- Only the world map (947) and continent maps are stitched.
- Zones come from `C_Map.GetMapChildrenInfo(host, Enum.UIMapType.Zone, true)`;
  placement from `C_Map.GetMapRectOnMap(zone, host)`; art from
  `C_Map.GetMapArtLayers` / `C_Map.GetMapArtLayerTextures` (layer 1, every tile).
- Textures are laid out on a mouse-disabled frame over `WorldMapFrame:GetCanvas()`
  at the canvas's frame level, largest zone rect first, capped at 80 zones and
  600 textures, pooled and reused.
- It adds textures only. Canvas size, zoom levels and scroll extents are not
  touched, so this is not the seamless, world-wide wheel-zoom of OpenMap; the
  scroll hooks in Tier 1 above remain future work.
- Rebuilds are refused in combat (`pending`) and retried on
  `PLAYER_REGEN_ENABLED`; `SetMapID`, `OnShow`, `PLAYER_LOGIN`, `ADDON_LOADED`
  and `WORLD_MAP_OPEN` trigger a refresh.
- `tests/ui-smoke.lua` covers texture counts, placement, disable and combat
  deferral against a stubbed canvas.

## In-game checks still outstanding

- Does Forever 71139 expose `C_Map.GetMapPosFromWorldPos`, and does it accept a
  plain `{ x, y }` table so every world row converts? Without it only the nine
  zone-normalized instances index; `/fw status` reports the skipped count.
- Do the static entrance and dock positions land on the right zone maps, and do
  the dungeon/raid/boat icons render (no missing-texture squares)?
- Does adding the travel entries to the index keep the HandyNotes provider
  responsive on map open?
- Does the docked column sit above the map and below tooltips, and does it hide
  with the map on both M and ESC? Does it stay full height after `/reload`?
- Does left-click on a dungeon pin reach `C_Map.OpenWorldMap` on 71139, and does
  the `SetMapID` fallback work when it does not? Do Blizzard's own dungeon and
  flight-point pins double up with ours?
- Optional later: do `C_EncounterJournal.GetDungeonEntrancesForMap` and
  `C_TaxiMap.GetTaxiNodesForMap` exist and return normalized positions? If so,
  they can replace the static tables or add undiscovered-route state.
- Stitch only: does the stitched art line up with Blizzard's canvas at each zoom
  level, do the 600 tiles cost too much on map open, and does `/console
  taintLog 1` show taint? Scroll/zoom hooks (Tier 1 proper) remain unbuilt.

## Sources

- OpenMap source and `ARCHITECTURE.md` — https://github.com/openmap-world/openmap
  (cloned 2026-11-29; `Map/WorldMap.lua`, `Map/Stitch.lua`, `Map/Flights.lua`,
  `Map/Routes.lua`, `Map/Dungeons.lua`, `Map/Townsfolk.lua`,
  `Data/Forever/Places.lua`, `Data/Forever/FlightData.lua`).
- MapWise (closed source) — https://www.curseforge.com/wow/addons/mapwise-world-map-terrain-maps-quest-guide-dungeon-loot
- Forever UI source: `Blizzard_APIDocumentationGenerated/MapDocumentation.lua`
  (`GetMapRectOnMap`, `GetMapArtLayers`), `EncounterJournalDocumentation.lua`
  (`DungeonEntranceMapInfo`), `TaxiMapDocumentation.lua` (`MapTaxiNodeInfo`),
  `Blizzard_SharedMapDataProviders/DungeonEntranceDataProvider.lua`,
  `FlightPointDataProvider.lua`.
- Questie entrance data: `Questie/Database/SupportValidation.lua:132,168-176`,
  `Questie/Localization/lookups/lookupZonesCorrections.lua`.