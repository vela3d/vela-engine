# Vela-only dependencies

Third-party libraries that Vela needs but upstream LÖVR does not ship (for example Recast/Detour
for navigation later). Add them here as git submodules or vendored sources, and wire them up from
a plugin in `vela/plugins/` or from `vela/cmake/VelaExtension.cmake`.

Never add Vela dependencies under the root `deps/` folder, which belongs to upstream LÖVR.
