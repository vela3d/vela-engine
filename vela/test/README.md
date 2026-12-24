# Vela tests

Automated test suites and fixtures for Vela Engine live in this directory.

The built-in headless self-test (`vela/runtime/vela/selftest.luau`) validates the runtime, native
plugins, and build manifest without opening a window or initializing the GPU:

```powershell
.\build\windows-release\vela-engine.exe --selftest | Out-String; $LASTEXITCODE
```
