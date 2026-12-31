# Phase 2: dependency lifecycle, layout recovery and settings integrity

Date: 2026-12-31. ForeverWayfinder, Interface 16001 / Camelot. Development source only; this is not a published release.

## Implementation evidence

| Area | Source | Change |
| --- | --- | --- |
| Dependency startup | `Core.lua:1012-1054`, `1505-1580`; `Data.lua:587-591` | Validate provider and zone data before publishing the candidate; distinguish DB initialization from completed registration. Retry blocked startup on login, relevant dependency events, and manual refresh. Stop listening for addon-load events once initialized. |
| Registration | `Pins.lua:234-267` | Explicit boolean result, provider identity, duplicate registration detection, no mutation of HandyNotes-owned registration tables. Installed HandyNotes v1.6.32 `HandyNotes.lua:153-162` rejects duplicate names and writes several tables during registration; partial registration requires reload. |
| Optional presentation | `Core.lua:1060-1098`, `1505-1549`; `Data.lua:580-584`; `Browser.lua:1443-1491` | Isolate per-surface errors from indexing, record diagnostics, stop retrying partially constructed named browser frames and hooks until reload. |
| Layout | `Browser.lua:268-399`, `1519-1547`, `1655-1678` | Protected layout passes unconditionally release reentrancy guards, invalidate cached reservation on error, retain requested visibility, retry on subsequent applicable layout event or manual action. No infinite retry loop. |
| SavedVariables | `Core.lua:905-1004` | Schema 2; ordered migration from unversioned settings, explicit positive minimap flag takes precedence, obsolete dock state removed, defaults and malformed values normalized. A higher schema uses detached, normalized session settings without rewriting the persistent table. Reset preserves schema and valid position/angle. |
| Diagnostics | `Core.lua:1133-1138`, `1200-1206`; `UI.lua:415-416`; `Minimap.lua:73-78` | Expose blocked reason, retry guidance, newer-schema session-only warning, and presentation/layout errors. |
| Regression coverage | `tests/lifecycle.lua`; `tests/ui-smoke.lua`; `.github/workflows/lua-validation.yml`; `.github/workflows/curseforge-release.yml` | Exercise startup recovery, registration conflict, schema normalization and downgrade safety, native-call failures and subsequent retry, and permanent construction failure; include lifecycle tests in CI. |

## Verified offline

Actual installed CLI: Lua 5.1.5. `luac5.1 -p` passed for all 15 runtime Lua files and 6 test Lua files. Both TOCs match, and the manifest test compiled all 15 listed runtime files. Tests below are deterministic mocks / pure Lua, not native client execution.

| Suite | Checks | Failures |
| --- | ---: | ---: |
| `tests/run.lua` | 143 | 0 |
| `tests/scan.lua` | 27 | 0 |
| `tests/lifecycle.lua` | 27 | 0 |
| `tests/ui-smoke.lua` full | 199 | 0 |
| `tests/ui-smoke.lua noatlas` | 199 | 0 |
| `tests/ui-smoke.lua bare` | 199 | 0 |
| Total (excluding manifest checks) | 794 | 0 |

`git diff --check` succeeded; existing line-ending normalization warnings were reported. GitHub Actions was not run remotely.

## Remaining native acceptance / limits

- Hard TOC dependencies still prevent WoW from loading this addon if they are absent or disabled. The recovery code applies only after Wayfinder itself loads and executes. Test with QuestieDB and HandyNotes installed, enabled and compatible, then exercise `/fw refresh` for transient provider failures.
- `RegisterPluginDB` is not transactional in the installed HandyNotes implementation. A partially registered or already occupied plugin entry requires correcting the dependency/conflict and reloading; Wayfinder must not forcibly remove another registration.
- A native layout failure can leave a partially changed viewport until the next successful layout pass. Verify map open/close, resize, minimize/maximize, quest-log toggle, sidebar toggle, combat and regen; use `/fw status` to inspect errors. A native layout retry is not proof of taint safety. A browser construction failure requires reload.
- Back up SavedVariables before testing upgrades and downgrades. Verify old minimap toggle, valid offsets, categories and filter preferences survive reload; verify `/fw reset` and persistence. Schema newer than 2 is intentionally session-only.
- Real `/reload`, native error/taint logging, combat, installed package synchronization, CI, and release publishing have not been performed in this session. Version remains 1.13.2. Source folder: `D:\wow-forever-addons\ForeverWayfinder`. Live addon folder is outside permitted write roots.

Next phase: performance and event lifecycle review, provider/localization accuracy and native acceptance of the combined Phase 1/2 work. Validate before version bump or publication.
