# Forever Wayfinder — full code and release audit

**Date:** 2026-12-22. Target: WoW Forever, interface 16001. Scope: all 14 runtime Lua modules, TOC, dependency integrations, tests, packaging workflow, and the in-progress persistent world-map sidebar/walking-route changes. This is a code and offline data audit, not a live-client certification.

## Findings and disposition

| Severity | Area | Finding | Disposition |
|---|---|---|---|
| High | Scanner (`Data`, `Core`) | Frame-cached `GetTime()` could not enforce an intra-frame duration budget; enumeration and travel work could run together. | Precise/profiling clock, 2 ms target, 200-work-unit ceiling, 50 ms cadence, separate enumeration callbacks, incrementally scheduled travel, diagnostics. |
| High | Scanner lifecycle | Repeated refreshes/settings changes could cause redundant work; scanning during combat could interfere with gameplay. | Five-second minimum restart interval, duplicate request coalescing, generation cancellation, pause/defer in combat; resume after combat. |
| High | Dependency/data (`Core`, `ZoneMap`) | Legacy accessor and executable source parsing were brittle against newer QuestieDB releases. | Negotiate contract 4 via current accessor with compatibility fallback; validate provider API; parse literal mappings without executing Lua. |
| High | Accuracy (`Data`, `Classification`) | Mailbox faction not considered; raw uncorrected fields could override corrected English titles; substring classification false matches. | Faction template fallback, corrected English first, word boundaries, additional Forever professions, unknown faction counter. |
| High | Search/browser (`Search`, `Browser`) | Result truncation before distance ranking; stale actions during index replacement; category leakage. | Rank before cap, cache distance per destination, guard row identity and index readiness, strict filter matching, explicit truncation/error status, multi-map scope. |
| Medium | Pins (`Pins`, `Location`) | Iterators and click actions could remain valid after filter or index changes; invalid normalized coordinates could be accepted. | Guard stale iterators, clicks and tooltip entries; reject non-normalized coordinates; verify map/provider return values. |
| Medium | Map/minimap (`MapDrag`, `Minimap`, `Browser`) | Repeated hook retries, scale-dependent cursor position, multi-zone row labeling and sidebar restore concerns. | Install hooks once per method, retry on addon load, correct cursor scaling, consistent zone labels, preserve sidebar preference from earlier work. |
| Medium | Navigation/travel (`Travel`, `Waypoints`) | False map-open results and cleanup failures could be reported as successful; TomTom compatibility shim could be mistaken for standalone provider. | Honor explicit failures, distinguish provider ownership, avoid deleting unrelated waypoints, retain optional route fallback. |
| Medium | Stitched art (`Stitch`) | Resize rebuild churn and oversized partial tiles; stale artifacts when disabled during combat. | Debounce resize, bound candidate/attempt work, crop partial tiles, invalidate on setting changes. Still not fully frame-budgeted. |
| Medium | Diagnostics/settings (`Core`, `UI`) | Excessive chat reporting and unnecessary category-driven indexing. | Copyable status report, bounded invalid-record samples, refresh coalescing, index mailboxes regardless of category, category display changes without scan. |
| Medium | Release engineering | Prior tests did not exercise scan scheduling or all native-art fallback modes in CI. | Added scanner tests, expanded regressions and CI matrix; runtime package excludes tests/docs. |

## Blizzard policy and scan design

Blizzard's UI Add-On Development Policy requires add-ons not to negatively impact realms or other players, including excessive chat or slow frame rates: https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534. It does not prescribe a universal numeric scan budget for local Lua reads. Wayfinder's limits are engineering choices, not an official compliance certification. No auction-house, merchant, chat, or other server query loop is used by the indexer. It enumerates and decodes local QuestieDB records and adds local travel coordinates. Navigation is advisory; no automated movement, targeting, or gameplay actions are added.

- `GetTimePreciseSec()` or `debugprofilestop()` measures within a frame; a coarse clock fallback still has the work-unit cap. `GetTime()` is used for coarse elapsed/cooldown timing only.
- A work unit is one NPC or object record or one travel coroutine step. One unit may include several spawn coordinates. ID enumeration is indivisible and isolated in its own callback. A single decode/record/enumeration can overrun the 2 ms target; the maximum slice and over-budget count expose this. The 200-work-unit ceiling is not a hard millisecond guarantee.
- Indexing does not poll the server. Refresh requests are coalesced; no new record reads during combat. Category filtering does not re-enumerate QuestieDB. Faction changes rebuild from the newest requested settings. UI/pin refresh is coalesced separately.
- Source references: https://warcraft.wiki.gg/wiki/API_GetTime and https://warcraft.wiki.gg/wiki/API_GetTimePreciseSec.

## Reproducible offline results

Local Lua 5.4.5: syntax check of all runtime/test Lua files; 125 pure Lua checks, 27 scanner checks, 176 UI checks in each of full/noatlas/bare modes, all passed (680 total). `math.atan2` was mapped to the two-argument `math.atan` in the desktop Lua 5.4 UI harness only. Local Lua 5.1 executable could not start because of a DLL relocation error; CI is configured to run the actual Lua 5.1 tests, but CI has not been run in this audit.

Installed QuestieDB Forever 1.1.15, contract 6: optional base audit decoded 15,590 NPC and 7,567 object IDs and 1,112 zone mapping entries (including overrides). It used the production scanner with mock local provider APIs, actual base records and faction templates, and no native map conversion. Counts below are not expected live corrected totals.

| Mode | Nodes | Maps | NPC records | Mailbox records | Invalid records | Invalid spawns | Unavailable positions | Unmapped areas | Unknown faction | Scan errors |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Alliance | 1436 | 51 | 1197 | 106 | 6 | 0 | 9 | 0 | 44 | 0 |
| Horde | 1253 | 51 | 1020 | 101 | 6 | 0 | 7 | 0 | 44 | 0 |
| Filter disabled | 2190 | 51 | 1902 | 127 | 6 | 0 | 10 | 0 | not evaluated | 0 |

Six base NPCs have no name: 15672, 2343001, 2343004, 2343008, 6110030, 6110100. These are omitted rather than fabricated. The live correction layer may repair them. All three scans skipped 54 static travel places requiring the client's conversion API; nine static map entries do not require that conversion. In one run the biggest observed simulated slice was 13 ms despite the 2 ms target, illustrating indivisible work. The simulated clock is not a live FPS measurement. `python tests/audit-installed-base.py` reproduces the optional test from an installed sibling QuestieDB; no extra Python dependencies, fixture is temporary.

## Remaining accuracy and performance limitations

- QuestieDB is not a live authoritative source of NPC availability, hostility under current reputation or phase, class access, vendor stock, or interactability. Unknown faction data is kept visible instead of silently discarding potentially valid locations. Mailbox and some trainer/stock classification use name/title heuristics; non-English raw fallback may not reflect a corrected localized title. No coordinates are invented for unmapped/unavailable data.
- Near Me is a straight-line yard distance snapshot taken during rendering, not path length or a constantly updating proximity list. Unknown distance is not equivalent to nearest. Multi-map projections still depend on client/HereBeDragons support.
- Static entrance/dock positions are attributed to OpenMap data, not independently surveyed in game. Shared entrances or missing instance map floors cannot guarantee unique destinations. Native world-position conversion and city coverage require testing.
- Search cache creation, broad browser sorting and opt-in stitched-map art still have synchronous work. The stitcher is bounded by texture/candidate caps, not the index time budget. Profile open-map, broad nearest sorting and stitched art on the target client before release; optimize or disable the experimental feature if it causes hitches.
- Optional route integration uses the Shortest Path Forever API, not a verified EasyPathForever or DetourSmartOAI API. Path quality, path visualization, recalculation, map transitions and ownership must be tested with the provider actually installed. TomTom fallback is a waypoint, not a terrain-aware route. No provider means no walking path.
- Native world-map layout, private controller hooks, combat taint, menu/tooltip atlas availability, scaling and pin projection cannot be verified with a mock frame system. Addon policies may change; no claim of Blizzard approval or zero bugs.

## Mandatory live release checks

1. Log in and reload on both factions; verify `/fw status` completes and copy the report. Record actual max slice, over-budget count, dependency version, missing samples, and FPS during indexing. Try repeated refreshes, toggling faction filter rapidly and entering combat during a scan; ensure no duplicate scan, Lua errors or visible hitch. Category toggles must not start a scan.
2. Validate capital cities (Stormwind and Orgrimmar), starter zones, continent/world maps and custom Forever zones against real NPCs and QuestieDB. Check each category and mailbox faction, multi-entry pins, suppressed/unavailable locations, and tooltip names.
3. Exercise settings, `/fw search`, `/fw find`, `/fw map`, `/fw status`, case-insensitive search, category/group filters, empty queries/results, capped lists, nearest ordering, keyboard Enter and stale rows during rebuild. Compare known distances manually.
4. Open/close world map, close/reopen sidebar from its icon, reload with sidebar closed, maximize/minimize, open/close quest log, switch maps, pan and zoom by both mouse buttons, and test several UI scales. Confirm temporary layout hiding does not overwrite preference; no protected action or taint errors.
5. Verify minimap pins, toggle and position, drag at different scales, tooltip and safe pin actions. Check dependency disable/missing scenarios with useful error messages.
6. Open all representative dungeon/raid entrance maps, test shared entrances and docks, travel conversion failures and combat restrictions. Verify the map does not open the wrong floor or claim success on failure.
7. Test no navigation provider, TomTom alone, Shortest Path Forever alone and both; select/switch/clear destinations, arrival, deviation, cross-zone and unavailable paths. Verify only Wayfinder-owned navigation is removed and a real route respects terrain where provider data exists.
8. Profile experimental stitched map art under rapid resize, map transition, combat and disable/enable. Verify no texture leaks, overlays obscuring map, seams or persistent artifacts; keep opt-in until qualified.
9. Run the Lua 5.1 CI workflow and inspect packaging; verify addon TOC and declared dependencies against installed client. Release only after the above checks and fixes. Version and publication are intentionally unchanged pending validation.
