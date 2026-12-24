# Vela Engine

A 3D game engine built on [LÖVR](https://lovr.org), scripted in [Luau](https://luau.org) and
rendered with Vulkan.

> [!NOTE]
> Vela Engine is in early development (`0.x`). Expect breaking changes between releases.

## Download

- **Stable:** see [Releases](../../releases) for the latest `vela-vX.Y.Z` build.
- **Nightly:** the rolling [Nightly pre-release](../../releases/tag/nightly-latest) is rebuilt from
  the `nightly` branch whenever it changes.

Each download includes `vela.build.json`, describing the engine version, release channel and the
Studio/Hub compatibility contract (`protocolVersion` and `capabilities`).

## Quick start

```powershell
vela-engine.exe path\to\my-game     # folder with main.luau (or main.lua)
vela-engine.exe --help
```

## Repository layout

This repository is a fork of [bjornbytes/lovr](https://github.com/bjornbytes/lovr). Upstream LÖVR
files are kept untouched and **all Vela code lives in [`vela/`](../vela)**, so new LÖVR versions
can be merged without conflicts.

| Branch | What it is |
|---|---|
| `stable` | Default branch — released versions, tagged `vela-vX.Y.Z` |
| `nightly` | Active Vela development (target branch for PRs and manual nightly builds) |
| `lovr-upstream` | Untouched mirror of LÖVR's `dev` branch |

Building, releasing and the architecture are documented in the
[developer guide](../vela/README.md).

## License

Vela Engine is based on LÖVR, which is released under the [MIT License](../LICENSE).
