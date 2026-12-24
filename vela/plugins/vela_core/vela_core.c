// vela_core: Vela Engine's core native plugin (Tier 1 extension, zero upstream edits).
//
// Loaded from Luau with require('vela_core'). Exposes the build manifest baked in at compile
// time (see vela/cmake/VelaExtension.cmake) and is the home for future native engine systems.

#include <lua.h>
#include <lualib.h>
#include <string.h>

#ifdef _WIN32
#define VELA_EXPORT __declspec(dllexport)
#else
#define VELA_EXPORT __attribute__((visibility("default")))
#endif

#ifndef VELA_ENGINE_VERSION
#define VELA_ENGINE_VERSION "0.0.0-dev"
#endif
#ifndef VELA_VERSION_BASE
#define VELA_VERSION_BASE "0.0.0"
#endif
#ifndef VELA_CHANNEL
#define VELA_CHANNEL "dev"
#endif
#ifndef VELA_API_VERSION
#define VELA_API_VERSION 0
#endif
#ifndef VELA_PROTOCOL_VERSION
#define VELA_PROTOCOL_VERSION 0
#endif
#ifndef VELA_CAPABILITIES
#define VELA_CAPABILITIES ""
#endif
#ifndef VELA_GIT_SHA
#define VELA_GIT_SHA "unknown"
#endif
#ifndef VELA_LOVR_COMMIT
#define VELA_LOVR_COMMIT "unknown"
#endif
#ifndef VELA_PLATFORM
#define VELA_PLATFORM "unknown"
#endif
#ifndef VELA_BUILD_DATE
#define VELA_BUILD_DATE ""
#endif

static int l_ping(lua_State* L) {
  lua_pushstring(L, "pong");
  return 1;
}

static int l_hasCapability(lua_State* L) {
  const char* name = luaL_checkstring(L, 1);
  size_t length = strlen(name);
  const char* p = VELA_CAPABILITIES;
  while (*p) {
    const char* end = strchr(p, ',');
    size_t n = end ? (size_t) (end - p) : strlen(p);
    if (n == length && !strncmp(p, name, n)) {
      lua_pushboolean(L, 1);
      return 1;
    }
    if (!end) break;
    p = end + 1;
  }
  lua_pushboolean(L, 0);
  return 1;
}

static void pushCapabilities(lua_State* L) {
  lua_newtable(L);
  int index = 1;
  const char* p = VELA_CAPABILITIES;
  while (*p) {
    const char* end = strchr(p, ',');
    size_t n = end ? (size_t) (end - p) : strlen(p);
    if (n > 0) {
      lua_pushlstring(L, p, n);
      lua_rawseti(L, -2, index++);
    }
    if (!end) break;
    p = end + 1;
  }
}

static void setString(lua_State* L, const char* key, const char* value) {
  lua_pushstring(L, value);
  lua_setfield(L, -2, key);
}

static void setInteger(lua_State* L, const char* key, int value) {
  lua_pushinteger(L, value);
  lua_setfield(L, -2, key);
}

VELA_EXPORT int luaopen_vela_core(lua_State* L) {
  lua_newtable(L);

  setString(L, "version", VELA_ENGINE_VERSION);
  setString(L, "versionBase", VELA_VERSION_BASE);
  setString(L, "channel", VELA_CHANNEL);
  setInteger(L, "apiVersion", VELA_API_VERSION);
  setInteger(L, "protocolVersion", VELA_PROTOCOL_VERSION);
  setString(L, "gitCommit", VELA_GIT_SHA);
  setString(L, "lovrCommit", VELA_LOVR_COMMIT);
  setString(L, "platform", VELA_PLATFORM);
  setString(L, "buildDate", VELA_BUILD_DATE);

  pushCapabilities(L);
  lua_setfield(L, -2, "capabilities");

  lua_pushcfunction(L, l_ping);
  lua_setfield(L, -2, "ping");

  lua_pushcfunction(L, l_hasCapability);
  lua_setfield(L, -2, "hasCapability");

  return 1;
}
