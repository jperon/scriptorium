// Module Lua « scoretk » : la bibliothèque Rust de cosmo/scoretk.
//
//   scoretk.version
//   scoretk.convertir(octets, de, vers [, nom]) -> octets
//                                               | nil, message, code
//
// « nom » est le nom d'entrée cité dans les messages.
#include <stddef.h>
#include "third_party/lua/lauxlib.h"

const char *stk_version(void);
int stk_convertir(const char *, size_t, const char *, const char *,
                  const char *, char **, size_t *);
void stk_liberer(char *, size_t);

static int Convertir(lua_State *L) {
  size_t n, m;
  char *sortie;
  const char *octets = luaL_checklstring(L, 1, &n);
  const char *de = luaL_checkstring(L, 2);
  const char *vers = luaL_checkstring(L, 3);
  const char *nom = luaL_optstring(L, 4, "-");
  int code = stk_convertir(octets, n, nom, de, vers, &sortie, &m);
  if (code) lua_pushnil(L);
  lua_pushlstring(L, sortie, m);
  stk_liberer(sortie, m);
  if (!code) return 1;
  lua_pushinteger(L, code);
  return 3;
}

int luaopen_scoretk(lua_State *L) {
  lua_createtable(L, 0, 2);
  lua_pushcfunction(L, Convertir);
  lua_setfield(L, -2, "convertir");
  lua_pushstring(L, stk_version());
  lua_setfield(L, -2, "version");
  return 1;
}
