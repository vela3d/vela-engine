# Native hooks (Tier 2 / Tier 3)

Implementations for the rare cases where Vela needs access to LÖVR internals that plugins cannot
reach (for example the Vulkan device, GLFW window handles or Jolt internals).

Rules:

1. Put the actual implementation here (e.g. `vela/native/hooks/window_hooks.c`) and register the
   sources from `vela/cmake/VelaExtension.cmake` with `target_sources(lovr PRIVATE ...)`.
2. The upstream file only gets a minimal call, marked with a `// [VELA]` comment.
3. Add every hook to the table in `vela/docs/UPSTREAM_SEAMS.md`.
4. Prefer a plugin in `vela/plugins/` whenever possible. Hooks are the exception.

No Tier 3 hooks are currently required.
