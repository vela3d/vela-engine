# Vela Architecture

## The three products

| Repo | What it is | Runs as |
|---|---|---|
| `vela-engine` | The runtime: LÖVR + Vela's Luau runtime, native plugins and tooling | `vela-engine.exe` |
| `vela-studio` | The editor (to be recreated) | A Luau app **hosted by** `vela-engine.exe` |
| `vela-hub` | Installs/launches engine versions and projects (to be recreated) | Separate launcher app |

Each repo releases on its own schedule. They stay compatible through the **build manifest**
contract below, not by sharing one version number.

## Studio process model

```mermaid
flowchart LR
    HUB["vela-hub<br/>installs and launches engine versions"] -->|launches| STUDIO["vela-engine.exe path/to/vela-studio<br/>Studio UI + editor viewport"]
    STUDIO -->|"Play: spawns a child process + IPC"| PLAY["vela-engine.exe path/to/game<br/>isolated play-mode runtime"]
```

- **Studio mode:** Vela Studio is a separate repo, but it runs *inside* the engine
  (`vela-engine.exe <studio>`), sharing the native Vulkan renderer, Luau VM and plugins. No browser
  or Electron layer.
- **Play mode:** pressing **Play** starts a **separate child `vela-engine.exe` process** running
  the game project. Studio and the game talk over IPC (start/stop, logs/errors, live inspection).
  If a game script crashes, freezes or breaks the GPU state, Studio stays alive and simply
  restarts the child.

## Build manifest contract

Every build writes `vela.build.json` next to `vela-engine.exe`, and `vela-engine.exe --info`
prints the same data as JSON on stdout:

```json
{
  "engineVersion": "0.1.0-nightly.20261224.1",
  "versionBase": "0.1.0",
  "channel": "nightly",
  "apiVersion": 0,
  "protocolVersion": 0,
  "capabilities": ["info_manifest", "native_plugins", "luau", "vulkan"],
  "gitCommit": "1a2b3c4",
  "lovrVersion": "0.19.1",
  "lovrCommit": "c9faf5fb",
  "platform": "windows-x64",
  "buildDate": "20261224"
}
```

| Field | Changes when | Who reads it |
|---|---|---|
| `engineVersion` | Every build | Hub (version list, update checks) |
| `apiVersion` | A **breaking** change to the Luau-facing engine API | Projects, Studio |
| `protocolVersion` | A **breaking** change to the Studio/Hub ↔ Engine wire protocol | Studio, Hub |
| `capabilities` | A feature is **added** (append a new string) | Studio, Hub |

### Capabilities instead of protocol bumps

New features almost never need a protocol bump:

- **Data-driven properties:** the engine describes components/properties as data (name, type,
  default, range). A new property or component shows up in Studio's inspector automatically.
- **Capabilities:** a feature that needs dedicated Studio UI (e.g. a navmesh baker) adds a
  capability string such as `"navmesh"`. Older Studio builds ignore unknown capabilities; newer
  Studio builds enable the panel only when the engine reports it (or show "requires Engine X.Y+").
- **`protocolVersion` only bumps** when existing messages change incompatibly (framing,
  semantics of an existing message, embedding model). Removing or renaming a capability also
  counts as breaking.

Capabilities and contract versions are defined in one place: `vela/cmake/VelaExtension.cmake`.
