# Sidebar only on the maximized map — superseded (2026-11-29)

> **Superseded in 1.13.0.** The maximize gate, the quest-sidebar lookup and the
> 0.5 s polling ticker described below were removed when the column became a
> reserved strip inside the world map frame, shown whenever the map is open. This
> page is kept as the record of the earlier decision; see
> [fixed-sidebar-and-travel-locations.md](fixed-sidebar-and-travel-locations.md)
> and [WORLD_MAP_BROWSER.md](WORLD_MAP_BROWSER.md) for the current behavior.

Originally implemented 2026-11-23.

Question: can the Cartographer's Column hide while the world map is minimized
with the quest log open, and appear only when the map is maximized?

Short answer: yes. The client exposes the state as
`WorldMapFrame:IsMaximized()`, and the minimized state is exactly the
map-plus-quest-log layout the column currently docks beside. Detection is
settled; the work is a visibility rule plus change tracking.

Status: implemented in `Browser.lua` (unreleased). Decisions taken: the
toggle icon hides with the column, and `/fw browse` / `/fw find` maximize the
map first. Offline coverage lives in `tests/ui-smoke.lua`.

## Evidence

- Verified build: `wowf` row of `.build.info` is `1.60.1.71037`; the column
  work targets interface 16001.
- Questie, installed in this client, calls `WorldMapFrame:IsMaximized()` and
  names the two states directly: maximized is `WORLD_MAP`, not maximized is
  `MAP_AND_QUEST_LOG` (`Questie/Modules/QuestieCoordinates.lua:145-154`). So
  "minimized showing the quest log" is `IsMaximized() == false` on this
  client, not a guess from the Retail API.
- The column already detects the quest sidebar (`GetQuestSidebar`,
  `Browser.lua:118-128`) and docks beside it, so there are two independent
  signals for the same state; `IsMaximized()` is the authoritative one.

## Proposed behavior

- Map opened maximized (quest log hidden): the column behaves as it does now,
  gated by the existing auto-show setting (`browserEnabled`).
- Map opened minimized (quest log shown): the column does not appear, and the
  round toggle icon hides with it. This is the only state the user asked to
  be free of the column.
- Toggling maximize on: the column shows if `browserEnabled` is true, the
  same way it returns when the map reopens.
- Toggling maximize off: the column hides quietly — no `SavePosition`, no
  tooltip, no setting change. The existing `Browser:Hide()` (the X button)
  stays a user action and is not reused for this.
- Act only on state transitions. Tracking the last sampled state stops the
  poll from re-showing the column after the user closed it with X; a later
  max/minimize flip reopens it the way reopening the map does.
- `/fw browse` and `/fw find` are explicit commands, so they maximize the map
  first (`WorldMapFrame:Maximize()` when present) and never land on a hidden
  column.

## Implementation sketch

- `ns.IsWorldMapMaximized()` in `Browser.lua`: `pcall(WorldMapFrame.IsMaximized,
  WorldMapFrame)`; on failure fall back to `GetQuestSidebar() == nil`; default
  true when neither signal exists, so a client change fails toward the current
  behavior rather than a permanently hidden column.
- `Browser:SyncMapState()`: if the map is hidden, do nothing; if maximized,
  `AutoShow()`; if minimized, hide the panel and icon without saving position.
- Change tracking: the panel cannot poll for the flip because it is hidden in
  the exact state that needs watching. A `C_Timer.NewTicker(0.5)` created in
  `CreateBrowserUI` that samples `IsMaximized()` only while
  `WorldMapFrame:IsShown()` is cheap enough (Questie already runs a coordinate
  ticker on this client). A `hooksecurefunc(WorldMapFrame, "SetMaximized", ...)`
  can be added behind `pcall` once the frame's Lua shape is confirmed, but the
  ticker is the guaranteed path.
- The existing `WorldMapFrame` OnShow hook (`Browser.lua:1390-1394`) calls
  `SyncMapState()` instead of `AutoShow()`.
- Placement simplifies for the auto path: with the column only visible when
  maximized, `PlaceDefault` always docks to the frame's right edge; the
  quest-sidebar branch remains for manual override only.

## Open questions for the first in-game pass

- Whether `IsMaximized()` flips before or after the map relayouts, i.e.
  whether the 0.5 s ticker ever shows or hides the column a beat late; the
  Map OnShow read may briefly see the previous state and the ticker corrects
  it within half a second.
- Whether the client remembers the maximized state between map opens; if it
  does, users who always browse with the quest log up will simply never see
  the column until they maximize once.

## Checks (in game)

- M with the quest log open: no column, no toggle icon, no map relayout.
- Maximize: column appears at the saved or default docked position.
- Minimize: column disappears without writing `browserPosition`.
- Close the column with X, then minimize and maximize: the column returns,
  the same way it returns when the map reopens with auto-show on.
- `/fw browse` while minimized: the map maximizes and the column shows.
- Offline: `lua5.1 tests/ui-smoke.lua` covers the state transitions, the
  icon, the quiet hide, and the `/fw` maximize path.
