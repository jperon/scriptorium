// scriptorium.com : redbean, plus les modules C de SILE.
//
// redbean.c est repris tel quel : son appel à luaL_openlibs() est détourné
// pour inscrire nos modules dans package.preload (ouverts au premier
// « require »), ce qui évite de modifier tool/net.
#include "third_party/lua/lauxlib.h"
#include "third_party/lua/lualib.h"

int luaopen_fontmetrics(lua_State *);
int luaopen_justenoughharfbuzz(lua_State *);
int luaopen_justenoughlibtexpdf(lua_State *);
int luaopen_lfs(lua_State *);
int luaopen_lpeg(lua_State *);
int luaopen_luautf8(lua_State *);  // luaopen_utf8 renommée à la compilation
int luaopen_lxp(lua_State *);
int luaopen_svg(lua_State *);
int luaopen_zlib(lua_State *);

static const luaL_Reg kModules[] = {
    {"fontmetrics", luaopen_fontmetrics},
    {"justenoughharfbuzz", luaopen_justenoughharfbuzz},
    {"justenoughlibtexpdf", luaopen_justenoughlibtexpdf},
    {"lfs", luaopen_lfs},
    {"lpeg", luaopen_lpeg},
    {"lua-utf8", luaopen_luautf8},
    {"lxp", luaopen_lxp},
    {"svg", luaopen_svg},
    {"zlib", luaopen_zlib},
    {0},
};

static void ScriptoriumOpenLibs(lua_State *L) {
  luaL_openlibs(L);
  luaL_getsubtable(L, LUA_REGISTRYINDEX, LUA_PRELOAD_TABLE);
  luaL_setfuncs(L, kModules, 0);
  lua_pop(L, 1);
}

#define luaL_openlibs ScriptoriumOpenLibs
#define main RedbeanMain
#include "tool/net/redbean.c"

// « scriptorium.com sile ARGS... » : l'interpréteur de redbean (-i) sur le
// lanceur embarqué ; « -- » empêche getopt de redbean de lire les options de
// SILE.
#undef main
int main(int argc, char *argv[]) {
  if (argc > 1 && !strcmp(argv[1], "sile")) {
    static char interprete[] = "-i", fin[] = "--";
    static char lanceur[] = "/zip/.lua/scriptorium-sile.lua";
    char **a = calloc(argc + 4, sizeof(char *));
    int n = 0;
    a[n++] = argv[0];
    a[n++] = interprete;
    a[n++] = fin;
    a[n++] = lanceur;
    for (int i = 2; i < argc; ++i) a[n++] = argv[i];
    // redbean relit le script et ses arguments dans __argc et __argv.
    __argc = n;
    __argv = a;
    return RedbeanMain(n, a);
  }
  return RedbeanMain(argc, argv);
}
