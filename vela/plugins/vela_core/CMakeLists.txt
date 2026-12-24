cmake_minimum_required(VERSION 3.10...4.0)
project(vela_core C)

# Built through LÖVR's LOVR_PLUGINS mechanism: LÖVR links this target against its Lua/Luau
# library and copies the resulting library next to the engine executable, where
# require('vela_core') finds it. Build metadata defines are injected by vela/cmake/VelaExtension.cmake.
add_library(vela_core MODULE vela_core.c)
set_target_properties(vela_core PROPERTIES PREFIX "")

if(MSVC)
  target_compile_definitions(vela_core PRIVATE _CRT_SECURE_NO_WARNINGS)
endif()
