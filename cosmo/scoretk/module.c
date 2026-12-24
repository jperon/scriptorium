// Module Lua « scoretk » : la bibliothèque Rust de cosmo/scoretk.
//
//   scoretk.version
//   scoretk.convertir(octets, de, vers [, nom]) -> octets
//                                               | nil, message, code
//   scoretk.graver(octets, nom, geometrie, inclure)
//       -> dessins, omissions | nil, nil, message, code
//
// « nom » est le nom d'entrée cité dans les messages.
// « geometrie » : { portee = pt, largeur = pt, retrait = pt,
//                   hauteur = pt ou nil, drapeau = booléen,
//                   gauche = pt, droite = pt, haut = pt, bas = pt } (fullpage).
// « inclure(chemin, depuis) » rend le texte d'un \include ou nil.
// « dessins » : { hauteur_titre = 1/1024 d'espace,
//                 [i] = "T" (titre), "S" (système) ou "P" (page) .. SVG }.
#include <stddef.h>
#include <stdlib.h>
#include "third_party/lua/lauxlib.h"

const char *stk_version(void);
int stk_convertir(const char *, size_t, const char *, const char *,
                  const char *, char **, size_t *);
void stk_liberer(char *, size_t);

typedef const char *(*stk_resoudre)(void *, const char *, const char *, size_t *);
typedef void (*stk_liberer_include)(void *, const char *, size_t);

int stk_graver(const unsigned char *, size_t, const char *, double, double,
               double, double, int, double, double, double, double,
               stk_resoudre, stk_liberer_include, void *, char **, size_t *);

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

// La fonction Lua « inclure » est en haut de la pile pendant la gravure : on
// l'appelle par lua_pcall (une erreur Lua ne traverse jamais Rust), la chaîne
// rendue reste sur la pile jusqu'à LibererInclude.
static const char *ResoudreInclude(void *contexte, const char *chemin,
                                   const char *depuis, size_t *taille) {
  lua_State *L = contexte;
  lua_pushvalue(L, -1);
  lua_pushstring(L, chemin);
  if (depuis) {
    lua_pushstring(L, depuis);
  } else {
    lua_pushnil(L);
  }
  if (lua_pcall(L, 2, 1, 0) != LUA_OK) {
    lua_pop(L, 1);
    return NULL;
  }
  if (lua_type(L, -1) != LUA_TSTRING) {
    lua_pop(L, 1);
    return NULL;
  }
  const char *texte = lua_tolstring(L, -1, taille);
  return texte;
}

static void LibererInclude(void *contexte, const char *texte, size_t taille) {
  (void)texte;
  (void)taille;
  lua_pop((lua_State *)contexte, 1);
}

static int Graver(lua_State *L) {
  size_t n, m = 0;
  double portee, largeur, retrait, hauteur = 0;
  double gauche = 0, droite = 0, haut = 0, bas = 0;
  char *sortie = NULL;
  const char *octets = luaL_checklstring(L, 1, &n);
  const char *nom = luaL_checkstring(L, 2);
  luaL_checktype(L, 3, LUA_TTABLE);
  lua_getfield(L, 3, "portee");
  portee = luaL_checknumber(L, -1);
  lua_pop(L, 1);
  lua_getfield(L, 3, "largeur");
  largeur = luaL_checknumber(L, -1);
  lua_pop(L, 1);
  lua_getfield(L, 3, "retrait");
  retrait = luaL_optnumber(L, -1, 0);
  lua_pop(L, 1);
  lua_getfield(L, 3, "hauteur");
  if (!lua_isnil(L, -1)) hauteur = luaL_checknumber(L, -1);
  lua_pop(L, 1);
  lua_getfield(L, 3, "drapeau");
  int drapeau = lua_toboolean(L, -1);
  lua_pop(L, 1);
  lua_getfield(L, 3, "gauche");
  gauche = luaL_optnumber(L, -1, 0);
  lua_pop(L, 1);
  lua_getfield(L, 3, "droite");
  droite = luaL_optnumber(L, -1, 0);
  lua_pop(L, 1);
  lua_getfield(L, 3, "haut");
  haut = luaL_optnumber(L, -1, 0);
  lua_pop(L, 1);
  lua_getfield(L, 3, "bas");
  bas = luaL_optnumber(L, -1, 0);
  lua_pop(L, 1);
  luaL_checktype(L, 4, LUA_TFUNCTION);
  lua_pushvalue(L, 4);
  int code = stk_graver((const unsigned char *)octets, n, nom, portee, largeur,
                        retrait, hauteur, drapeau, gauche, droite, haut, bas,
                        ResoudreInclude, LibererInclude, L, &sortie, &m);
  lua_pop(L, 1);
  if (code) {
    lua_pushnil(L);
    lua_pushnil(L);
    lua_pushlstring(L, sortie, m);
    stk_liberer(sortie, m);
    lua_pushinteger(L, code);
    return 4;
  }
  // Champs séparés par zéro : hauteur du titre, omissions, puis les dessins.
  lua_newtable(L);
  int table = lua_gettop(L);
  size_t debut = 0;
  int numero = 0, omissions = 0;
  for (size_t i = 0; i < m; i++) {
    if (sortie[i] != '\0') continue;
    size_t longueur = i - debut;
    if (numero == 0) {
      lua_pushinteger(L, strtol(sortie + debut, NULL, 10));
      lua_setfield(L, table, "hauteur_titre");
    } else if (numero == 1) {
      if (longueur) {
        lua_pushlstring(L, sortie + debut, longueur);
        omissions = 1;
      }
    } else {
      lua_pushlstring(L, sortie + debut, longueur);
      lua_rawseti(L, table, numero - 1);
    }
    numero++;
    debut = i + 1;
  }
  stk_liberer(sortie, m);
  // La pile rend ses deux derniers éléments : la table puis les omissions.
  return omissions ? 2 : 1;
}

int luaopen_scoretk(lua_State *L) {
  lua_createtable(L, 0, 3);
  lua_pushcfunction(L, Convertir);
  lua_setfield(L, -2, "convertir");
  lua_pushcfunction(L, Graver);
  lua_setfield(L, -2, "graver");
  lua_pushstring(L, stk_version());
  lua_setfield(L, -2, "version");
  return 1;
}
