# Vela Engine – developer guide

Vela Engine is built on top of [LÖVR](https://github.com/bjornbytes/lovr). This repository is a
fork of LÖVR where **all Vela code lives in `vela/`**, so new LÖVR releases can be merged in
without conflicts.

- Start here (structure, features, archived prototypes): [`docs/OVERVIEW.md`](docs/OVERVIEW.md)
- Architecture and the Studio/Hub contract: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)
- Upstream seam registry: [`docs/UPSTREAM_SEAMS.md`](docs/UPSTREAM_SEAMS.md)
- Release history: [`CHANGELOG.md`](CHANGELOG.md)

## Layout

```text
vela-engine/
├── (upstream LÖVR: src/, deps/, etc/, plugins/, CMakeLists.txt, README.md, ...)  <- don't edit
├── CMakeLists.txt        <- upstream, plus ONE include line at the very end
├── CMakePresets.json     <- Vela build presets
├── .github/README.md     <- Vela GitHub homepage
├── .github/workflows/vela-release.yml
└── vela/
    ├── VERSION           <- base version (X.Y.Z)
    ├── CHANGELOG.md      <- stable release history
    ├── releases/         <- stable release notes (vX.Y.Z.md)
    ├── cmake/            <- VelaExtension.cmake (all Vela build logic), vela.build.json template
    ├── plugins/vela_core <- native C plugin, require('vela_core')
    ├── native/hooks/     <- Tier 3 hook implementations (empty, exception only)
    ├── runtime/          <- Luau runtime fused into vela-engine.exe (CLI, boot, self-test)
    ├── deps/ assets/ test/
    ├── tools/            <- build, sync, audit, release and package scripts
    └── docs/
```

## Build (Windows)

Requirements: Visual Studio 2022 or newer with the **Desktop development with C++** workload
(it includes CMake and Ninja).

```powershell
.\vela\tools\build.ps1                          # windows-release (nightly)
.\vela\tools\build.ps1 -Preset windows-debug
.\vela\tools\build.ps1 -Preset windows-stable
```

The script loads the Visual Studio environment automatically. Output goes to `build\<preset>\`:
`vela-engine.exe`, `luau.dll`, `vela_core.dll`, `enet.dll`, `http.dll`, `vela.build.json`, ...

Build options (in `CMakePresets.json`): Luau **on**, Vulkan **on**, GLSLang **on**, GLFW **on**,
headset/VR **off**, Steam Audio **off**, plugins `lua-enet`, `lovr-http` and `vela_core` **on**.

## Run

```powershell
.\build\windows-release\vela-engine.exe                  # built-in Vela screen
.\build\windows-release\vela-engine.exe path\to\project  # run a project (main.luau or main.lua)
.\build\windows-release\vela-engine.exe --version        # opens a console with the version
.\build\windows-release\vela-engine.exe --info | Out-String       # manifest JSON (stdout)
.\build\windows-release\vela-engine.exe --selftest | Out-String   # headless checks, exit code 0 = pass
```

Release builds are Windows GUI apps, so pipe or redirect stdout (as above) to capture `--info` and
`--selftest` output, or add `--console`. Debug builds print to the terminal directly.

## Branches

| Branch | Purpose | Rules |
|---|---|---|
| `lovr-upstream` | Exact mirror of `bjornbytes/lovr` `dev` | Never commit here. Only fast-forwarded by `sync-lovr.ps1`. |
| `nightly` | Day-to-day Vela development | Active development branch. Periodically merges `lovr-upstream`. |
| `stable` | Released versions | Only fast-forwarded to release commits by `release.ps1`. Tagged `vela-vX.Y.Z`. |

Release notes are maintained directly in Markdown under `vela/releases/` (`nightly.md` for nightly
builds and `vX.Y.Z.md` for stable releases) — no special commit message prefixes are required.

## Updating LÖVR

```powershell
.\vela\tools\sync-lovr.ps1 -CheckOnly    # what's new upstream?
.\vela\tools\sync-lovr.ps1               # fast-forward lovr-upstream, merge into nightly, sync submodules
.\vela\tools\build.ps1; .\build\windows-release\vela-engine.exe --selftest | Out-String
```

`check-upstream-diff.ps1` (run automatically after a sync) lists every upstream file modified
outside Vela-owned paths. Currently this is only the single include line in `CMakeLists.txt`.

## Releasing

All releases are triggered manually from GitHub (**Actions → Vela Release → Run workflow**):

- **Nightly (`channel = nightly`):** builds `X.Y.Z-nightly.YYYYMMDD.N` (auto-incrementing per day),
  runs `--selftest`, and updates the rolling `nightly-latest` pre-release using `vela/releases/nightly.md`.
- **Stable (`channel = stable`):** builds plain `X.Y.Z` (defaulting to `vela/VERSION`, with an
  optional override input), runs `--selftest`, publishes the GitHub Release using `vela/releases/stable.md`
  (falling back to `nightly.md` if empty), archives the notes to `vela/releases/vX.Y.Z.md` & `vela/CHANGELOG.md`,
  fast-forwards `stable`, tags `vela-vX.Y.Z`, bumps `nightly` to `X.Y.(Z+1)`, and resets `stable.md` / `nightly.md`.

*(The `vela-` tag prefix avoids colliding with upstream LÖVR's own `vX.Y.Z` tags in this repository.)*
