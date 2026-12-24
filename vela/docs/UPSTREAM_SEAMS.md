# Upstream Seams

Every place where Vela touches a file that comes from upstream LÖVR is listed here.
Each seam has to survive future `lovr-upstream` merges, so keep this list **tiny**.

Run `.\vela\tools\check-upstream-diff.ps1` to see the live list. If it shows a file that is not
in the table below, either move that change into `vela/` or add it here with a reason.

## Current seams

| File | Change | Why | Tier |
|---|---|---|---|
| `CMakeLists.txt` | 3 lines appended at the very end: a comment + `include(".../vela/cmake/VelaExtension.cmake" OPTIONAL)` | Single entry point for all Vela build logic. Appending at EOF means upstream edits almost never conflict with it. | 2 |

## Vela-owned files outside `vela/` (not seams)

These paths do not exist upstream, so they can never conflict. They are excluded from the audit.

| Path | Purpose |
|---|---|
| `CMakePresets.json` | Vela build presets (Luau, Vulkan, plugins, release channel) |
| `.github/README.md` | Vela's GitHub homepage (GitHub shows it before the root `README.md`) |
| `.github/workflows/vela-*.yml` | Vela CI / release workflows (upstream `build.yml` is untouched) |

## Fixes applied without editing upstream

| Problem in upstream | How Vela fixes it | Where |
|---|---|---|
| `luau` is built as a shared library but exports no symbols on MSVC, so nothing can link against it | `WINDOWS_EXPORT_ALL_SYMBOLS ON` on the `luau` target | `vela/cmake/VelaExtension.cmake` |
| `boot.lua` only pairs `conf.luau` with `main.lua`, so Luau projects using `main.luau` + `conf.luau` lose their conf | The Vela CLI loads the project's conf when boot skipped it | `vela/runtime/vela/arg.luau` |

## The 3-tier rule

1. **Tier 1 – zero-touch (default):** Luau in `vela/runtime/`, native code as plugins in `vela/plugins/`
   (loaded with `require`), Vela-only dependencies in `vela/deps/`.
2. **Tier 2 – fixed one-line seams:** build or init hooks such as the `CMakeLists.txt` include.
3. **Tier 3 – deep core hooks (exception only):** when a feature truly needs private LÖVR internals
   (Vulkan device, GLFW window handles, ...). The implementation lives in `vela/native/hooks/`, and
   the upstream file only gets a tiny call marked `// [VELA]`. Every Tier 3 seam must be added to
   the table above.

**Never** edit git submodules under `deps/` or `plugins/` directly. If a dependency needs changes,
fork it and point Vela at the fork from `vela/deps/` or a plugin, or carry a patch in `vela/`.
