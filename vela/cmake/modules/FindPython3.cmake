# Vela override for find_package(Python3), activated through CMAKE_MODULE_PATH in CMakePresets.json.
#
# Upstream only needs Python for one thing in our configuration: glslang's StandAlone tool runs
# gen_extension_headers.py to turn glslang/ExtensionHeaders/*.glsl into a C++ header. To keep
# Python an optional build dependency without editing upstream files:
#
#   1. Try CMake's real FindPython3 first. If a Python 3 interpreter exists, use it as normal.
#   2. Otherwise, only when called from glslang/StandAlone, generate the header at configure time
#      (a CMake port of gen_extension_headers.py) and provide Python3::Interpreter as a tiny native
#      tool that copies that pre-generated header to the requested output.
#
# Any other caller without Python gets the normal "Python3 not found" behaviour.

set(_vela_py_module_path "${CMAKE_MODULE_PATH}")
list(REMOVE_ITEM CMAKE_MODULE_PATH "${CMAKE_CURRENT_LIST_DIR}")
set(_vela_py_required "${Python3_FIND_REQUIRED}")
set(Python3_FIND_REQUIRED FALSE)
include("${CMAKE_ROOT}/Modules/FindPython3.cmake")
set(Python3_FIND_REQUIRED "${_vela_py_required}")
set(CMAKE_MODULE_PATH "${_vela_py_module_path}")

if(Python3_Interpreter_FOUND OR TARGET Python3::Interpreter)
  return()
endif()

get_filename_component(_vela_py_caller "${CMAKE_CURRENT_SOURCE_DIR}" NAME)
get_filename_component(_vela_py_parent "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
if(NOT _vela_py_caller STREQUAL "StandAlone" OR NOT EXISTS "${_vela_py_parent}/gen_extension_headers.py")
  if(_vela_py_required)
    message(FATAL_ERROR "Could NOT find Python3 (required by ${CMAKE_CURRENT_SOURCE_DIR}). Install Python 3.")
  endif()
  return()
endif()

message(STATUS "[Vela] Python 3 not found: generating glslang's intrinsic header without Python")

# --- CMake port of deps/glslang/gen_extension_headers.py -----------------------------------
file(GLOB _vela_glsl_files "${_vela_py_parent}/glslang/ExtensionHeaders/*.glsl")
list(SORT _vela_glsl_files)
set(_vela_header "/***************************************************************************\n *\n * Copyright (c) 2015-2021 The Khronos Group Inc.\n * Copyright (c) 2015-2021 Valve Corporation\n * Copyright (c) 2015-2021 LunarG, Inc.\n * Copyright (c) 2015-2021 Google Inc.\n * Copyright (c) 2021 Advanced Micro Devices, Inc.All rights reserved.\n *\n ****************************************************************************/\n#pragma once\n\n#ifndef _INTRINSIC_EXTENSION_HEADER_H_\n#define _INTRINSIC_EXTENSION_HEADER_H_\n\n")
set(_vela_symbols "")
foreach(_vela_glsl IN LISTS _vela_glsl_files)
  file(READ "${_vela_glsl}" _vela_glsl_contents)
  string(REPLACE "\r\n" "\n" _vela_glsl_contents "${_vela_glsl_contents}")
  get_filename_component(_vela_name "${_vela_glsl}" NAME)
  string(REGEX REPLACE "\\..*$" "" _vela_symbol "${_vela_name}")
  list(APPEND _vela_symbols "${_vela_symbol}")
  string(APPEND _vela_header "std::string ${_vela_symbol}_GLSL = R\"(\n${_vela_glsl_contents}\n)\";\n\n")
endforeach()
string(APPEND _vela_header "\nstd::string getIntrinsic(const char* const* shaders, int n) {\n\tstd::string shaderString = \"\";\n\tfor (int i = 0; i < n; i++) {\n")
foreach(_vela_symbol IN LISTS _vela_symbols)
  string(APPEND _vela_header "\t\tif (strstr(shaders[i], \"${_vela_symbol}\") != nullptr) {\n\t\t    shaderString.append(${_vela_symbol}_GLSL);\n\t\t}\n")
endforeach()
string(APPEND _vela_header "\t}\n\treturn shaderString;\n}\n\n#endif\n")

set(_vela_pregenerated "${CMAKE_BINARY_DIR}/vela/glsl_intrinsic_header.h")
file(CONFIGURE OUTPUT "${_vela_pregenerated}" CONTENT "${_vela_header}" @ONLY)

# --- Native stand-in for the Python interpreter ---------------------------------------------
if(NOT TARGET vela_python_fallback)
  add_executable(vela_python_fallback "${CMAKE_CURRENT_LIST_DIR}/python_fallback.c")
  target_compile_definitions(vela_python_fallback PRIVATE VELA_PREGENERATED="${_vela_pregenerated}")
  if(MSVC)
    target_compile_definitions(vela_python_fallback PRIVATE _CRT_SECURE_NO_WARNINGS)
  endif()
endif()
add_executable(Python3::Interpreter ALIAS vela_python_fallback)

set(Python3_FOUND TRUE)
set(Python3_Interpreter_FOUND TRUE)
