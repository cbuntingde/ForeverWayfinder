# Phase 1 — Forever compatibility hardening

Date: 2026-12-31. Target: WoW Forever 1.60.1 / Interface 16001 / Camelot.
Status: implementation complete; native client acceptance pending. The addon version remains 1.13.2 (unreleased working changes).

## Findings addressed

| Audit ID | Implementation | Validation |
| --- | --- | --- |
| FW-01 | One MapCompatibility adapter uses the capability-detected native secure-call dispatcher, checks actual map visibility and map ID, and offers manual fallback. No forced Show or SetMapID after refusal. Avoid automatic opening/focusing in gamepad mode. | Mock success, refusal, wrong map, missing capability, combat, gamepad, and existing-map cases. Native behavior unverified. |
| FW-02 | Private right-drag code is optional and off by default. Addon drag state is held in a weak-key table rather than a Blizzard frame field. Guard combat, check controller methods/extents, reject inaccessible values, and contain hook errors. | Disabled, active, click slop, combat interruption, and post-combat non-resume tests. Private fields still require native acceptance. |
| FW-03 | Defer the entire docking/visibility/icon lifecycle and stitching changes in combat. Defer HandyNotes refresh including queued callbacks and minimap anchor changes. Apply requests after regeneration. | Combat open/close, unchanged native viewport, deferred stitched art, delayed pin refresh regressions. |
| FW-04 | Capability-detect secret/access predicates. Validate numbers/strings/fields at location, map metadata, distance, conversion, cursor, faction, and map-art boundaries. Never use an alternate vector representation after a restricted accessor result. | Synthetic opaque values, inaccessible field, predicate error, restricted coordinate, name, and distance cases. No native Secret Value certification. |
| FW-05 | Return false when the map or sidebar cannot open or the filter cannot take focus; no unconditional delayed-success return. | UI regression for open/refused map and real mock focus state. |
| FW-06 | Matching base and Camelot TOCs, Interface 16001 and AllowLoadGameType camelot. Manifest test compiles every listed runtime module. | Both manifests match, 15 modules compiled; in-memory release ZIP checked. Actual client flavor selection remains to be tested. |
| FW-07 | Run actual installed Lua 5.1 DLL via a Windows Python runner when CLI fails; CI validates with lua5.1 and luac5.1. | 20 Lua files compiled and 743 assertions passed. |
| FW-18 (additional) | Release workflow validates manifests and runs the Lua 5.1 suite from the checked-out release tag before uploading. | Workflow source checked; GitHub Actions and publication not executed. Older tags without the new manifest test must use their historical release process rather than this gate. |
| FW-20 (additional) | Guard registration/unregistration of optional WORLD_MAP_OPEN event; retain login/addon-load/regen attachment paths. | Native availability not asserted. |

## Validation

- Real Lua 5.1 C runtime: 20 runtime/test files compiled; 143 pure Lua assertions, 27 scanner assertions, and 191 assertions in each of full/noatlas/bare UI modes, all passing (743 total).
- Lua 5.4.5: same five suites and counts, all passing without injected shims.
- Both manifests match and all 15 runtime files compile.
- In-memory ZIP contains exactly 15 runtime Lua files, two TOCs and LICENSE; no tests or documentation.
- Git diff --check reported no whitespace errors. Windows line-ending notices are not failures.
- The Lua 5.1 CLI executables still fail with Windows DLL relocation errors. The DLL loaded successfully using the installed Python process; its actual Lua _VERSION was verified by the runner. No native environment restrictions were bypassed.
- Not run: GitHub Actions, actual WoW client login, taint logging, visual UI checks, installed-base data audit.

Run from the addon source directory:

    python tests/lua51-windows.py --dll "$env:USERPROFILE\.local\bin\lua5.1.dll"

On systems with working Lua 5.1 executables:

    luac5.1 -p ./*.lua tests/*.lua
    lua5.1 tests/manifest.lua
    lua5.1 tests/run.lua
    lua5.1 tests/scan.lua
    lua5.1 tests/ui-smoke.lua
    lua5.1 tests/ui-smoke.lua noatlas
    lua5.1 tests/ui-smoke.lua bare

## Deployment and native acceptance

The source directory is the development copy. The live AddOns directory is outside this session's write permissions; no installed files have been changed.

After closing the game, an authorized local PowerShell session can copy only the runtime files and manifests:

    $src = 'D:\wow-forever-addons\ForeverWayfinder'
    $dst = 'C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\ForeverWayfinder'
    Copy-Item -Path "$src\*.lua","$src\*.toc","$src\LICENSE" -Destination $dst -Force

Verify the following before release:

- Login and reload; check the addon is loaded on Interface 16001 without TOC errors.
- /fw search, /fw browse, /fw find auctioneer; test the map closed and already open.
- Left-click a search result and a dungeon or raid entrance; confirm correct displayed map.
- With gamepad UI, confirm automatic opening/focus is not forced.
- Open and close sidebar, change quest-log visibility and enabled pin categories during combat. Verify the layout remains unchanged during lockdown, and the latest preferences apply once combat ends.
- Check combat location/distance and restricted-map cases do not cause errors or show misleading values.
- Test native left drag and right clicks with the experimental enhancement off; opt in only if desired, then verify right-drag, click slop, combat interruption, disable and reload.
- Test minimap button and experimental stitched-map settings in and outside combat.
- Check /fw status and the client error/taint logs. Confirm no blocked actions or recurring errors.

Phase 2 has since been implemented: see [Phase 2 reliability](2026-12-31_PHASE_2_RELIABILITY.md). The Lua 5.1.5 CLI is now working directly; the earlier DLL limitation above describes the Phase 1 session only. Native compatibility remains conditional on successful live testing.
