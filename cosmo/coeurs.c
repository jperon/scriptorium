// Module Lua « coeurs » : affinité CPU et liste des CPU permis.
//
//   coeurs.permis() -> {cpu, ...} | nil, message
//   coeurs.fixer(pid, {cpu, ...}) -> true | nil, message
//
// pid 0 = processus courant. Les numéros de CPU partent de 0.
// Jamais d'arrêt du programme : les erreurs sont rendues à Lua.
#define _GNU_SOURCE
#include <errno.h>
#include <sched.h>
#include <string.h>

#include "third_party/lua/lauxlib.h"

static int Lpermis(lua_State *L) {
  cpu_set_t ensemble;
  CPU_ZERO(&ensemble);
  if (sched_getaffinity(0, sizeof(ensemble), &ensemble) != 0) {
    lua_pushnil(L);
    lua_pushfstring(L, "sched_getaffinity: %s", strerror(errno));
    return 2;
  }
  lua_newtable(L);
  int n = 0;
  for (int cpu = 0; cpu < CPU_SETSIZE; cpu++) {
    if (CPU_ISSET(cpu, &ensemble)) {
      lua_pushinteger(L, cpu);
      lua_rawseti(L, -2, ++n);
    }
  }
  return 1;
}

static int Lfixer(lua_State *L) {
  int pid = (int)luaL_checkinteger(L, 1);
  luaL_checktype(L, 2, LUA_TTABLE);
  cpu_set_t ensemble;
  CPU_ZERO(&ensemble);
  int n = (int)lua_rawlen(L, 2);
  for (int i = 1; i <= n; i++) {
    lua_rawgeti(L, 2, i);
    if (!lua_isinteger(L, -1)) {
      lua_pop(L, 1);
      lua_pushnil(L);
      lua_pushliteral(L, "fixer: numéro de CPU entier attendu");
      return 2;
    }
    int cpu = (int)lua_tointeger(L, -1);
    lua_pop(L, 1);
    if (cpu < 0 || cpu >= CPU_SETSIZE) {
      lua_pushnil(L);
      lua_pushfstring(L, "fixer: CPU hors limites: %d", cpu);
      return 2;
    }
    CPU_SET(cpu, &ensemble);
  }
  if (sched_setaffinity(pid, sizeof(ensemble), &ensemble) != 0) {
    lua_pushnil(L);
    lua_pushfstring(L, "sched_setaffinity: %s", strerror(errno));
    return 2;
  }
  lua_pushboolean(L, 1);
  return 1;
}

int luaopen_coeurs(lua_State *L) {
  static const luaL_Reg fonctions[] = {
      {"permis", Lpermis},
      {"fixer", Lfixer},
      {NULL, NULL},
  };
  luaL_newlib(L, fonctions);
  return 1;
}
