# Vela Overview

A technical overview of how the Vela repositories are structured and what the engine currently provides.

> **Status:** Early `0.x` foundation. `vela-engine` has been restarted on the latest upstream LÖVR;
> `vela-studio` and `vela-hub` are being recreated on top of it.

---

## 1. The three repositories

| Repo | Role | Current state |
|---|---|---|
| **`vela-engine`** | The runtime: LÖVR + Vela's Luau runtime, native plugins, build and release tooling | Active. Clean foundation on top of LÖVR `dev`. |
| **`vela-studio`** | The editor. Will run *inside* `vela-engine.exe` | Reset to an empty `main`. The old prototype is archived. |
| **`vela-hub`** | Launcher: installs engine versions, opens projects | Reset to an empty `main`. The old prototype is archived. |

### How they fit together (target design)

```mermaid
flowchart LR
    HUB["vela-hub<br/>install and launch engine versions"] -->|launches| STUDIO["vela-engine.exe path/to/vela-studio<br/>Studio UI + editor viewport"]
    STUDIO -->|"Play: child process + IPC"| PLAY["vela-engine.exe path/to/game<br/>isolated play mode"]
    HUB -.->|"reads vela.build.json / --info"| ENGINE[("installed engine builds")]
```

- **Studio runs hosted in the engine** (`vela-engine.exe <studio>`), sharing the Vulkan renderer,
  Luau VM and plugins.
- **Pressing Play starts a separate child `vela-engine.exe`** for the game. If the game crashes,
  Studio keeps running.
- The repos **release independently**. Compatibility is negotiated through the engine's build
  manifest (`protocolVersion` + `capabilities`), not through matching version numbers.
  See [ARCHITECTURE.md](ARCHITECTURE.md).

### Archived prototypes (local only)

Every repo has a local branch called **`archive/pre-reset-2026-12-24`** containing the old, previously
uncommitted prototype. Use it for reference or inspiration. **Never push these branches.**

| Repo | Archive commit | Contents |
|---|---|---|
| `vela-engine` | `0eda6852` | Old engine prototype (Luau runtime, renderer experiments, demos, templates). Includes `archive-deps-glfw.patch` and `ARCHIVE_NOTES.txt`. |
| `vela-studio` | `d968392` | Old studio prototype (addon-based UI, assets). |
| `vela-hub` | `9497ff5` | Old hub prototype (C/CMake app, installer, resources). Build output was excluded. |

```powershell
git log --oneline archive/pre-reset-2026-12-24 -n 1     # inspect
git show archive/pre-reset-2026-12-24:path/to/file      # read one old file
git checkout archive/pre-reset-2026-12-24 -- path/to/x  # bring one file back (then commit it on nightly)
```

---

## 2. `vela-engine` structure

### Branches

```mermaid
flowchart LR
    UP["bjornbytes/lovr dev"] -->|"fast-forward only"| MIR["lovr-upstream"]
    MIR -->|"sync-lovr.ps1 merge"| NIG["nightly"]
    NIG -->|"release.ps1 fast-forward + tag vela-vX.Y.Z"| STA["stable"]
```

| Branch | Purpose |
|---|---|
| `lovr-upstream` | Exact, untouched mirror of LÖVR's `dev` branch. Never commit here. |
| `nightly` | All Vela development. Rolling nightly builds come from here. |
| `stable` | Released versions only. Tagged `vela-vX.Y.Z`. Only ever fast-forwarded. |
| `archive/pre-reset-2026-12-24` | Old prototype, local only. |

### Folders

```text
vela-engine/
├── src/ deps/ etc/ plugins/ test/ ...  upstream LÖVR (untouched)
├── CMakeLists.txt                      upstream + 3 appended lines (the only seam)
├── CMakePresets.json                   Vela build presets
├── .github/README.md                   Vela GitHub homepage
├── .github/workflows/vela-release.yml  nightly + stable release automation
└── vela/                               everything Vela
    ├── VERSION, CHANGELOG.md, releases/        versioning and release notes
    ├── cmake/                                  VelaExtension.cmake, manifest template, Python-free glslang fallback
    ├── plugins/vela_core/                      native C plugin -> require('vela_core')
    ├── native/hooks/                           Tier 3 core hooks (empty; exception only)
    ├── runtime/                                Luau runtime fused into vela-engine.exe
    │   └── vela/  arg, init, logo, manifest, selftest, json, state, assets/vela-logo.svg
    ├── assets/icon/                            vela.ico + PNGs generated from the logo SVG, Windows .rc template
    ├── deps/ test/                             Vela-only dependencies and tests
    ├── tools/                                  build, sync, audit, release, package, generate-icon
    └── docs/                                   OVERVIEW (this file), ARCHITECTURE, UPSTREAM_SEAMS
```

### The upgrade-safety rule

Vela code goes in the lowest tier possible: **(1)** Luau in `vela/runtime/` or native code in
`vela/plugins/` → **(2)** a one-line build/init seam → **(3)** a tiny `// [VELA]` hook in an upstream
file, with the implementation in `vela/native/hooks/`. The current upstream footprint is **1 file,
3 lines**. Run `check-upstream-diff.ps1` to audit it. See [UPSTREAM_SEAMS.md](UPSTREAM_SEAMS.md).

---

## 3. Current features

### Engine runtime
- **LÖVR 0.19.1** (`dev` @ `c9faf5fb`). Luau scripting, Vulkan renderer, GLSLang shader compiler,
  GLFW windowing, Jolt physics, audio, threads and the rest of the LÖVR modules.
- **Headset/VR and Steam Audio are off** (each is a one-line preset toggle).
- **Built-in plugins:** `vela_core` (Vela), `enet` (UDP networking) and `http` (HTTP client).
- **Projects:** `vela-engine <folder|file|zip>`. Supports `main.luau` + `conf.luau` (Vela fixes
  upstream's handling of this combination), and plain `main.lua` projects still work.
- **Default screen:** a clean dark window with the monochrome Vela logo centered, and nothing
  else. It also has the Vela window/taskbar icon.

### Command line
| Flag | What it does |
|---|---|
| `--version` | Prints the Vela and LÖVR versions |
| `--info` | Prints the build manifest as JSON (for Hub/Studio) |
| `--selftest` | Headless engine checks (10 checks, exit 0 = pass, no GPU needed) |
| `--console`, `--debug`, `--watch`, `--help` | Same idea as LÖVR's CLI |

### Build manifest and compatibility contract
- `vela.build.json` is written next to the exe: engine version, channel, `apiVersion`,
  `protocolVersion`, `capabilities`, git and LÖVR commits, platform and build date.
- `capabilities` grows additively, so new features don't need protocol bumps.

### Branding
- **Logo:** `vela/runtime/vela/assets/vela-logo.svg`. Single colour, four shapes (three sails and a hull).
  It is the one source for the in-engine logo and the icon files.
- **Icons:** `vela/tools/generate-icon.ps1` turns the SVG into `vela/assets/icon/vela.ico`
  (16–256 px) and PNGs. On Windows, the exe gets the Vela icon and version info ("Vela Engine").

### Tooling
| Script | Purpose |
|---|---|
| `build.ps1` | Loads the Visual Studio environment and builds a preset (`windows-debug/release/stable`) |
| `sync-lovr.ps1` | Pulls new LÖVR commits: fast-forwards `lovr-upstream` and merges it into `nightly` |
| `check-upstream-diff.ps1` | Lists every upstream file Vela has modified (fails with `-Strict` if over the limit) |
| `release.ps1` | `-Draft` / `-Finalize` for stable releases, `-NightlyNotes` for nightlies |
| `package.ps1` | Zip + SHA256 + manifest for distribution |
| `generate-icon.ps1` | Rebuilds the icon files from the logo SVG |

### Releases
All releases are triggered manually from GitHub (**Actions → Vela Release → Run workflow**) using `vela/releases/nightly.md`:
- **Nightly (`channel = nightly`):** `X.Y.Z-nightly.YYYYMMDD.N` (per-day counter starting at `1`). Updates the rolling `nightly-latest` pre-release.
- **Stable (`channel = stable`):** Plain `X.Y.Z` (defaults to `vela/VERSION`, optional override), tagged `vela-vX.Y.Z`. Uses `vela/releases/nightly.md`, updates `vela/CHANGELOG.md`, fast-forwards `stable`, publishes the GitHub Release, and bumps `nightly` to the next patch.

---

## 4. Roadmap
- Core engine subsystems on `nightly` (scene/ECS, rendering pipeline, editor IPC protocol).
- New `vela-studio` (hosted in `vela-engine.exe` with isolated Play child process) and `vela-hub` implementations.
