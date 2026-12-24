# Vela Engine CMake extension
#
# Included from the single Vela seam at the very end of LÖVR's root CMakeLists.txt:
#
#   include("${CMAKE_CURRENT_SOURCE_DIR}/vela/cmake/VelaExtension.cmake" OPTIONAL)
#
# Everything Vela needs from the build lives here, so upstream LÖVR files stay untouched.
# Because this runs after LÖVR has declared all of its targets (lovr, luau, plugins, ...),
# it can adjust them through target properties without editing upstream CMake code.

option(VELA_ENGINE "Enable Vela Engine extensions (OFF = plain upstream LÖVR build)" ON)
if(NOT VELA_ENGINE)
  message(STATUS "[Vela] Extensions disabled (VELA_ENGINE=OFF), building plain LÖVR")
  return()
endif()

option(VELA_ENGINE_BRANDING "Name the engine executable vela-engine instead of lovr" ON)
set(VELA_CHANNEL "nightly" CACHE STRING "Vela release channel: nightly or stable")
set_property(CACHE VELA_CHANNEL PROPERTY STRINGS nightly stable)
set(VELA_BUILD_DATE "" CACHE STRING "Override the UTC build date (YYYYMMDD) used in nightly versions")
set(VELA_BUILD_NUMBER "1" CACHE STRING "Per-day nightly sequence number (1, 2, 3, ...)")

get_filename_component(VELA_ROOT "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)

# ---------------------------------------------------------------------------------------------
# Compatibility contract (read by future Vela Studio / Vela Hub via vela.build.json and --info)
#
#   VELA_API_VERSION       Luau-facing engine API generation. Bump only on breaking script API changes.
#   VELA_PROTOCOL_VERSION  Studio/Hub <-> Engine wire protocol. Bump ONLY on breaking protocol changes.
#   Capabilities           Additive feature flags. New features add a capability instead of bumping
#                          the protocol version. Never remove or rename a capability without a
#                          protocol bump.
# ---------------------------------------------------------------------------------------------
set(VELA_API_VERSION 0)
set(VELA_PROTOCOL_VERSION 0)

set(VELA_CAPABILITIES info_manifest native_plugins)
if(LOVR_USE_LUAU)
  list(APPEND VELA_CAPABILITIES luau)
endif()
if(LOVR_USE_VULKAN)
  list(APPEND VELA_CAPABILITIES vulkan)
endif()

# ---------------------------------------------------------------------------------------------
# Versioning
#   stable  -> X.Y.Z                              (from vela/VERSION)
#   nightly -> X.Y.Z-nightly.YYYYMMDD.N           (SemVer pre-release, sorts below X.Y.Z)
# ---------------------------------------------------------------------------------------------
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${VELA_ROOT}/VERSION")
file(STRINGS "${VELA_ROOT}/VERSION" VELA_VERSION_BASE LIMIT_COUNT 1)
string(STRIP "${VELA_VERSION_BASE}" VELA_VERSION_BASE)
if(NOT VELA_VERSION_BASE MATCHES "^([0-9]+)\\.([0-9]+)\\.([0-9]+)$")
  message(FATAL_ERROR "[Vela] vela/VERSION must contain a plain X.Y.Z version, got '${VELA_VERSION_BASE}'")
endif()

find_package(Git QUIET)
function(_vela_git out)
  set(${out} "" PARENT_SCOPE)
  if(Git_FOUND)
    execute_process(
      COMMAND "${GIT_EXECUTABLE}" ${ARGN}
      WORKING_DIRECTORY "${PROJECT_SOURCE_DIR}"
      OUTPUT_VARIABLE result
      RESULT_VARIABLE code
      OUTPUT_STRIP_TRAILING_WHITESPACE
      ERROR_QUIET
    )
    if(code EQUAL 0)
      set(${out} "${result}" PARENT_SCOPE)
    endif()
  endif()
endfunction()

_vela_git(VELA_GIT_SHA rev-parse --short=7 HEAD)

# The upstream LÖVR commit this build is based on (merge-base with the pure mirror branch)
set(VELA_LOVR_COMMIT "")
foreach(ref lovr-upstream origin/lovr-upstream upstream/dev)
  if(NOT VELA_LOVR_COMMIT)
    _vela_git(_base merge-base HEAD ${ref})
    if(_base)
      string(SUBSTRING "${_base}" 0 8 VELA_LOVR_COMMIT)
    endif()
  endif()
endforeach()
if(NOT VELA_LOVR_COMMIT)
  set(VELA_LOVR_COMMIT "unknown")
endif()

if(VELA_BUILD_DATE)
  set(_vela_date "${VELA_BUILD_DATE}")
else()
  string(TIMESTAMP _vela_date "%Y%m%d" UTC)
endif()

string(TOLOWER "${VELA_CHANNEL}" VELA_CHANNEL)
if(VELA_CHANNEL STREQUAL "stable")
  set(VELA_VERSION "${VELA_VERSION_BASE}")
elseif(VELA_CHANNEL STREQUAL "nightly")
  if(NOT VELA_BUILD_NUMBER MATCHES "^[1-9][0-9]*$")
    message(FATAL_ERROR "[Vela] VELA_BUILD_NUMBER must be a positive integer, got '${VELA_BUILD_NUMBER}'")
  endif()
  set(VELA_VERSION "${VELA_VERSION_BASE}-nightly.${_vela_date}.${VELA_BUILD_NUMBER}")
else()
  message(FATAL_ERROR "[Vela] VELA_CHANNEL must be 'nightly' or 'stable', got '${VELA_CHANNEL}'")
endif()
if(NOT VELA_GIT_SHA)
  set(VELA_GIT_SHA "unknown")
endif()

# Upstream LÖVR version (parsed so the manifest can report it without running the engine)
file(STRINGS "${PROJECT_SOURCE_DIR}/src/util.h" _lovr_ver REGEX "#define LOVR_VERSION_(MAJOR|MINOR|PATCH) ")
string(REGEX REPLACE ".*MAJOR ([0-9]+).*MINOR ([0-9]+).*PATCH ([0-9]+).*" "\\1.\\2.\\3" VELA_LOVR_VERSION "${_lovr_ver}")

# Platform identifier, e.g. windows-x64
if(WIN32)
  set(_vela_os windows)
elseif(ANDROID)
  set(_vela_os android)
elseif(APPLE)
  set(_vela_os macos)
elseif(EMSCRIPTEN)
  set(_vela_os web)
else()
  set(_vela_os linux)
endif()
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(ARM64|arm64|aarch64)$")
  set(_vela_arch arm64)
elseif(CMAKE_SIZEOF_VOID_P EQUAL 8)
  set(_vela_arch x64)
else()
  set(_vela_arch x86)
endif()
set(VELA_PLATFORM "${_vela_os}-${_vela_arch}")

string(REPLACE ";" "," VELA_CAPABILITIES_CSV "${VELA_CAPABILITIES}")
list(TRANSFORM VELA_CAPABILITIES PREPEND "\"" OUTPUT_VARIABLE _caps_json)
list(TRANSFORM _caps_json APPEND "\"")
string(REPLACE ";" ", " VELA_CAPABILITIES_JSON "${_caps_json}")

message(STATUS "[Vela] Version ${VELA_VERSION} (channel=${VELA_CHANNEL}, git=${VELA_GIT_SHA}, lovr=${VELA_LOVR_VERSION}@${VELA_LOVR_COMMIT}, platform=${VELA_PLATFORM})")

# ---------------------------------------------------------------------------------------------
# Target adjustments (no upstream edits required)
# ---------------------------------------------------------------------------------------------

# Upstream builds luau as a SHARED library but does not export its symbols on MSVC, so nothing
# could link against luau.dll. Export everything so lovr and native plugins can link to it.
if(LOVR_USE_LUAU AND MSVC AND TARGET luau)
  set_target_properties(luau PROPERTIES WINDOWS_EXPORT_ALL_SYMBOLS ON)
endif()

if(TARGET lovr)
  target_compile_definitions(lovr PRIVATE
    VELA_ENGINE=1
    VELA_ENGINE_VERSION="${VELA_VERSION}"
  )

  # Rename the executable (desktop executables only; Android/web/macOS bundles keep upstream names)
  set(_vela_can_rename OFF)
  if(VELA_ENGINE_BRANDING AND LOVR_BUILD_EXE AND NOT LOVR_BUILD_SHARED AND NOT ANDROID AND NOT EMSCRIPTEN)
    if(NOT APPLE OR NOT LOVR_BUILD_BUNDLE)
      set(_vela_can_rename ON)
    endif()
  endif()
  if(_vela_can_rename)
    set_target_properties(lovr PROPERTIES OUTPUT_NAME "vela-engine")
  endif()

  # Windows: swap upstream's etc/lovr.rc (LÖVR icon) for Vela's icon + version resource
  if(WIN32 AND VELA_ENGINE_BRANDING)
    set(VELA_ICON_FILE "${VELA_ROOT}/assets/icon/vela.ico")
    string(REPLACE "." "," VELA_RC_VERSION "${VELA_VERSION_BASE},0")
    configure_file("${VELA_ROOT}/assets/icon/vela.rc.in" "${PROJECT_BINARY_DIR}/vela/vela.rc" @ONLY)
    get_target_property(_vela_sources lovr SOURCES)
    list(TRANSFORM _vela_sources REPLACE "^etc/lovr\\.rc$" "${PROJECT_BINARY_DIR}/vela/vela.rc")
    set_property(TARGET lovr PROPERTY SOURCES ${_vela_sources})
    set_property(SOURCE "${PROJECT_BINARY_DIR}/vela/vela.rc" APPEND PROPERTY OBJECT_DEPENDS "${VELA_ICON_FILE}")
  endif()

  # LÖVR fuses LOVR_PROJECT into the executable in a POST_BUILD step, which only runs when the
  # executable relinks. Make the link depend on the runtime files so editing Luau refreshes it.
  if(LOVR_PROJECT AND IS_DIRECTORY "${LOVR_PROJECT}")
    file(GLOB_RECURSE _vela_runtime_files CONFIGURE_DEPENDS "${LOVR_PROJECT}/*")
    set_property(TARGET lovr APPEND PROPERTY LINK_DEPENDS ${_vela_runtime_files})
  endif()

  # Build manifest next to the executable (consumed by Vela Hub / Vela Studio and --selftest)
  if(NOT ANDROID AND NOT EMSCRIPTEN)
    configure_file("${VELA_ROOT}/cmake/vela.build.json.in" "${PROJECT_BINARY_DIR}/vela/vela.build.json" @ONLY)
    file(GENERATE
      OUTPUT "$<TARGET_FILE_DIR:lovr>/vela.build.json"
      INPUT "${PROJECT_BINARY_DIR}/vela/vela.build.json"
    )
  endif()
endif()

# Bake build metadata into the vela_core native plugin so Luau can query it at runtime
if(TARGET vela_core)
  target_compile_definitions(vela_core PRIVATE
    VELA_ENGINE_VERSION="${VELA_VERSION}"
    VELA_VERSION_BASE="${VELA_VERSION_BASE}"
    VELA_CHANNEL="${VELA_CHANNEL}"
    VELA_API_VERSION=${VELA_API_VERSION}
    VELA_PROTOCOL_VERSION=${VELA_PROTOCOL_VERSION}
    VELA_CAPABILITIES="${VELA_CAPABILITIES_CSV}"
    VELA_GIT_SHA="${VELA_GIT_SHA}"
    VELA_LOVR_COMMIT="${VELA_LOVR_COMMIT}"
    VELA_PLATFORM="${VELA_PLATFORM}"
    VELA_BUILD_DATE="${_vela_date}"
  )
endif()
