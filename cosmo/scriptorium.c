// scriptorium.com : redbean, plus les modules C de SILE.
//
// redbean.c est repris tel quel : son appel à luaL_openlibs() est détourné
// pour inscrire nos modules dans package.preload (ouverts au premier
// « require »), ce qui évite de modifier tool/net.
#include "libc/cosmo.h"
#include "third_party/lua/lauxlib.h"
#include "third_party/lua/lualib.h"

int luaopen_fontmetrics(lua_State *);
int luaopen_justenoughharfbuzz(lua_State *);
int luaopen_justenoughlibtexpdf(lua_State *);
int luaopen_lfs(lua_State *);
int luaopen_lpeg(lua_State *);
int luaopen_luautf8(lua_State *);  // luaopen_utf8 renommée à la compilation
int luaopen_lxp(lua_State *);
int luaopen_scoretk(lua_State *);
int luaopen_svg(lua_State *);
int luaopen_zlib(lua_State *);
int luaopen_coeurs(lua_State *);

static const luaL_Reg kModules[] = {
    {"fontmetrics", luaopen_fontmetrics},
    {"justenoughharfbuzz", luaopen_justenoughharfbuzz},
    {"justenoughlibtexpdf", luaopen_justenoughlibtexpdf},
    {"lfs", luaopen_lfs},
    {"lpeg", luaopen_lpeg},
    {"lua-utf8", luaopen_luautf8},
    {"lxp", luaopen_lxp},
    {"scoretk", luaopen_scoretk},
    {"svg", luaopen_svg},
    {"zlib", luaopen_zlib},
    {"coeurs", luaopen_coeurs},
    {0},
};

// « scriptorium.com web » et lancement sans argument : seuls cas où /.init.lua
// ouvre l'interface.
static int scriptoriumweb;

static void ScriptoriumOpenLibs(lua_State *L) {
  luaL_openlibs(L);
  luaL_getsubtable(L, LUA_REGISTRYINDEX, LUA_PRELOAD_TABLE);
  luaL_setfuncs(L, kModules, 0);
  lua_pop(L, 1);
  // Chemin de l'exécutable, pour qu'il puisse se relancer.
  lua_pushstring(L, GetProgramExecutableName());
  lua_setglobal(L, "SCRIPTORIUM_EXE");
  if (scriptoriumweb) {
    lua_pushboolean(L, 1);
    lua_setglobal(L, "SCRIPTORIUM_WEB");
  }
}

#define luaL_openlibs ScriptoriumOpenLibs
#define main RedbeanMain
#include "tool/net/redbean.c"

// « scriptorium.com sile ARGS... », « grave ARGS... » et « document ARGS... » :
// l'interpréteur de redbean (-i) sur le lanceur embarqué ; « -- » empêche
// getopt de redbean de lire les options de la commande.
//
// Les ouvriers asynchrones de sile-gabc relancent l'exécutable sans le mot
// « sile » (« scriptorium.com -o … async-worker.sil ») : ils se reconnaissent à
// leur environnement.
#undef main
static int Lancer(int argc, char *argv[], char *lanceur, int debut) {
  static char interprete[] = "-i", fin[] = "--";
  char **a = calloc(argc + 5, sizeof(char *));
  int n = 0;
  a[n++] = argv[0];
  a[n++] = interprete;
  a[n++] = fin;
  a[n++] = lanceur;
  for (int i = debut; i < argc; ++i) a[n++] = argv[i];
  // redbean relit le script et ses arguments dans __argc et __argv.
  __argc = n;
  __argv = a;
  return RedbeanMain(n, a);
}

// « scriptorium.com web ARGS... » et « scriptorium.com » sans argument : le serveur
// redbean, sans TLS (-X, et -% : pas de clef RSA) ; ARGS est lu par
// /.init.lua, qui fixe adresse et port. Sans argument (argc == 1), la boucle
// ci-dessous ne copie rien : argv est lu à partir de 2.
static int Web(int argc, char *argv[]) {
  static char brut[] = "-X", sansclef[] = "-%", calme[] = "-s", fin[] = "--";
  char **a = calloc(argc + 5, sizeof(char *));
  int n = 0;
  a[n++] = argv[0];
  a[n++] = brut;
  a[n++] = sansclef;
  a[n++] = calme;
  a[n++] = fin;
  for (int i = 2; i < argc; ++i) a[n++] = argv[i];
  scriptoriumweb = 1;
  __argc = n;
  __argv = a;
  return RedbeanMain(n, a);
}

int main(int argc, char *argv[]) {
  static char sile[] = "/zip/.lua/scriptorium-sile.lua";
  static char grave[] = "/zip/.lua/scriptorium-grave.lua";
  static char document[] = "/zip/.lua/scriptorium-document.lua";
  if (argc > 1 && !strcmp(argv[1], "sile")) return Lancer(argc, argv, sile, 2);
  if (argc > 1 && !strcmp(argv[1], "grave")) return Lancer(argc, argv, grave, 2);
  if (argc > 1 && !strcmp(argv[1], "document"))
    return Lancer(argc, argv, document, 2);
  static char webgravure[] = "/zip/.lua/scriptorium-web-gravure.lua";
  if (argc == 1 || (argc > 1 && !strcmp(argv[1], "web"))) return Web(argc, argv);
  if (argc > 1 && !strcmp(argv[1], "web-gravure"))
    return Lancer(argc, argv, webgravure, 2);
  if (argc > 1 && getenv("GABC_WORKER_ID") && getenv("GABC_TASK_DIR") &&
      endswith(argv[argc - 1], "async-worker.sil"))
    return Lancer(argc, argv, sile, 1);
  return RedbeanMain(argc, argv);
}
