# Fixed world-map sidebar + raid/dungeon/flight/boat markers — feasibility (2026-11-29)

Question: can we ship our own world map that has Wayfinder as a built-in right
sidebar which never moves, and also show raid, dungeon, flight and boat
locations?

Short answer:

- **A sidebar that never moves: yes, and it does not need a map replacement.**
  Parent the existing column to `UIParent` at a fixed screen anchor instead of to
  `WorldMapFrame`. Low risk, no taint, keeps every Questie/HandyNotes/TomTom pin.
- **Raid + dungeon locations: yes, from the client itself**, with QuestieDB as the
  fallback if Forever has no Encounter Journal.
- **Flight locations: already there.** Blizzard draws flight-master pins natively
  and the addon already indexes them from QuestieDB.
- **Boat/zeppelin locations: the only piece with no client data.** A small bundled
  coordinate table (or a TravelGuide dependency) is the realistic source.

This supersedes the "Option A / Option B" question in
`world-map-frame-ideas.md`; that doc's Option A verdict still stands.

**Status (implemented 2026-11-29):** the column is docked into the world map
frame's right-hand strip in `Browser.lua`, using the same width reservation as
Blizzard's quest log (see `WORLD_MAP_BROWSER.md` section 5.1); the
dungeon/raid/boat data and categories are in `Travel.lua`; clicking a dungeon pin
opens its map; and an opt-in stitched-art overlay is in `Stitch.lua`. The column
takes its height from the frame rather than the screen, so it reaches the
frame's bottom edge in both layouts, and it stays closed when the map is
minimized with the quest log open. Right-button drag panning of the canvas is
in `MapDrag.lua`; left drag remains Blizzard's. The column has no collapse
mode: it is either docked at full width or hidden. Section 3
below records the first design pass (a `UIParent` overlay); the shipped version
instead reserves space inside the frame, so the map makes room for the column.
Section 1 describes the behavior *before* the change and its line numbers have
since moved; sections 4–6 record the data-source research behind the implemented
tables.

Verified build: `wowf` row of `.build.info` is `1.60.1.71139`; interface 16001.
Client UI evidence is the 70938 snapshot at
`D:\wow-forever-server\wow-ui-source-forever`, so runtime presence of the
`C_EncounterJournal` / `C_TaxiMap` calls below still needs an in-game check.

## 1. Why the column moved (pre-1.13.0 state)

The column is a child of `WorldMapFrame`:

- `Browser.lua:1017` — `CreateFrame(..., WorldMapFrame, ...)`, so it inherits the
  map's position and scale.
- `Browser.lua:191-201` — `PlaceDefault` re-docks it to the quest sidebar's left
  edge when that sidebar is shown, else to the map's top-right.
- `Browser.lua:1487-1495` — `SyncMapState` hides it entirely when the map is not
  maximized (the "MAP_AND_QUEST_LOG" layout).
- `docs/sidebar-maximized-only.md` — the maximize/minimize gate is deliberate.

So the panel tracks the map's geometry, the quest sidebar and the maximize state.
That is the "it moves" the user is describing.

## 2. Full map replacement (not recommended)

A custom `WorldMapFrame` is buildable — map art via `C_Map.GetMapArtLayers`,
coordinates via HereBeDragons — but three blockers remain, unchanged from
`world-map-frame-ideas.md`:

1. **Integration loss.** Questie, HandyNotes and TomTom all paint into
   `WorldMapFrame` (HandyNotes via `dataProviders`). A replacement frame receives
   none of that unless we reimplement each pin layer, and we lose the quest
   context that makes Wayfinder useful.
2. **Protected frame + taint.** The map is tied to the `TOGGLEWORLDMAP` binding
   and the panel system. Substituting our frame means remapping the key and hiding
   Blizzard's, which is taint-prone and we would own combat/ESC handling.
3. **Scope.** Pan/zoom, continent→zone→instance layering, POIs, vignettes, fog,
   the tracking button, tooltips, mousewheel — all rebuilt and re-tested per build.

Verdict: do not replace the map. The "built-in, never moves" feel comes from
where the rail is anchored, not from owning the map frame.

## 3. Fixed sidecar rail (recommended)

Keep Blizzard's `WorldMapFrame` and all its data providers. Change only the
column's overlay:

- Create the panel on `UIParent` (not `WorldMapFrame`), anchored to a fixed
  screen edge (default: the map's right edge, captured once, or a hard screen
  anchor such as `UIParent` `RIGHT`).
- Show/hide it on the map's `OnShow`/`OnHide` only; drop the maximize gate and
  the quest-sidebar re-dock, so its position is constant while the map is open.
- Give it a high frame level so it sits over the map art but below tooltips.
- Keep it draggable; the saved position is then the single source of truth and
  no relayout pulls it back.

This is a focused change in `Browser.lua` (`PlaceDefault`/`RestorePosition`/
`SyncMapState` and the `CreateFrame` parent), not a new subsystem. The map stays
Blizzard's; Questie/HandyNotes/TomTom keep painting; there is no new taint
surface beyond the existing overlay.

If the map should *make room* rather than be overlapped, that means resizing the
map canvas inside `WorldMapFrame` — invasive and taint-adjacent. Overlaying the
rail on the map's right edge is the pragmatic version and is what "built-in right
sidebar" usually means.

## 4. Raid and dungeon locations

Native path (`Blizzard_WorldMap`):

- `Blizzard_WorldMap.lua:213` adds `DungeonEntranceDataProviderMixin`.
- `DungeonEntranceDataProvider.lua:2` — the provider is gated by the CVar
  `showDungeonEntrancesOnMap`. Turning that CVar on already shows entrance pins.
- `DungeonEntranceDataProvider.lua:33` —
  `C_EncounterJournal.GetDungeonEntrancesForMap(mapID)` returns one row per
  entrance; `DungeonEntranceMapInfo` fields are
  `{ areaPoiID, position (vector2), name, description, atlasName, journalInstanceID }`
  (`EncounterJournalDocumentation.lua:337-347`).
- Raid vs dungeon: `select(12, EJ_GetInstanceInfo(journalInstanceID))` is the
  `isRaid` flag the native pin uses (`DungeonEntrancePinMixin:OnAcquired`).

Fallback data already installed (Questie):

- `Questie/Database/SupportValidation.lua:132,168-176` — the zone DB carries
  `dungeons[instanceID].entrance = { { area, x, y, ... }, ... }`, i.e. entrance
  coordinates per instance, independent of the Encounter Journal.

Recommendation: add RAID and DUNGEON as browser groups fed from
`C_EncounterJournal` when present, else from the QuestieDB dungeon table. No new
coordinate data to maintain. The only open question is whether Forever 71139
exposes `C_EncounterJournal`/`EJ_*`; if it does not, the Questie path is the
guaranteed one.

## 5. Flight locations

Already covered two ways:

- Native world-map pins: `FlightPointDataProvider.lua` draws flight masters from
  `C_TaxiMap.ShouldMapShowTaxiNodes(mapID)` +
  `C_TaxiMap.GetTaxiNodesForMap(mapID)`; the frames are native Blizzard pins.
- The addon indexes `FLIGHT_MASTER` NPCs from QuestieDB today
  (`Classification.lua:84`, `Core.lua:586`), so it can list them in the column as
  it already does.

Flight **routes** are drawn by the separate FlightMap frame only while at a
flight master: `Blizzard_FlightMap.lua:87` `GetTaxiMapID()` and
`FM_FlightPathDataProvider.lua` over `C_TaxiMap.GetAllTaxiNodes(mapID)`. Drawing
persistent route lines on the world map (connect `GetTaxiNodesForMap` positions)
is possible but needs line drawing plus declutter; park it unless asked.

## 6. Boat and zeppelin locations

No client source found:

- No `boat`/`zeppelin`/`transport` references in `Blizzard_WorldMap`,
  `Blizzard_FlightMap` or `Blizzard_MapCanvas`.
- Questie has no transports table (only phasing/sound references to boats).
- HandyNotes Travel Guide is not installed in this client (installed travel addons
  are Questie, QuestieDB, QuestieTrace, HandyNotes, TomTom, MinimapButtonButton).

So boats/zeppelins must come from data we carry. Two options:

- **Bundled static table (recommended).** Classic boat/zeppelin docks are a small,
  stable set (menethil/theramore/auberdine/booty bay/ratchet, orgrimmar and
  undercity zeppelins, etc.) with zone + x/y. A few dozen rows, no dependency,
  same pattern the addon already uses for hand-held data.
- **Depend on HandyNotes Travel Guide.** Less data to own, but a new hard/soft
  dependency and coupling to its table shape.

Verdict: a small bundled table is the lower-risk option; it is the only genuinely
new data set in this whole feature.

## Recommended phasing

1. **Fixed rail.** Reparent the column to `UIParent`, fixed anchor, show/hide on
   map open/close only. This is the "never moves" answer and is small.
2. **RAID / DUNGEON groups.** Feed from `C_EncounterJournal` (fallback: QuestieDB
   dungeon entrances) and add the two groups to the existing browser filter.
3. **Boat / zeppelin pins.** Bundled coordinate table plus a new category/group.
4. *(Optional)* Flight route lines on the world map. Parked.

Flight masters need no new work beyond surfacing them as a group, which the index
already has.

## Effort / risk

| Piece | Effort | Risk | Notes |
| --- | --- | --- | --- |
| Fixed UI-parented rail | Low | Low | `Browser.lua` placement + gating only |
| Raid/dungeon groups | Low–Med | Low | Native API or QuestieDB; no new data |
| Boat/zeppelin pins | Med | Low–Med | Static table to author and verify |
| Flight route lines | Med–High | Med | Drawing + declutter; optional |

## In-game checks outstanding

- Does 71139 expose `C_EncounterJournal.GetDungeonEntrancesForMap` and `EJ_*`, and
  does it return rows for a zone/continent map? (If not, use QuestieDB.)
- Does the docked column stay above the map art and below tooltips, and hide
  with the map on both M and ESC?
- Do the minimized and maximized widths come out right at common resolutions
  when the quest log is open and closed, and does the map viewport end before
  the column rather than under it?
- Do the boat/zeppelin dock rows land on the right zones through
  `C_Map.GetMapPosFromWorldPos`?