// TLS émulé : Rust est compilé avec « tls-model=emulated », son TLS musl
// n'ayant pas la disposition de celui de cosmopolitan. Même contrat que
// libgcc : un bloc par fil et par variable, à sa première utilisation.
//
// Chaque variable reçoit un rang (dans « obj »), chaque fil un tableau qui
// grandit à la demande : pas de limite au nombre de variables. À la fin d'un
// fil, ses blocs sont libérés au second tour des destructeurs pthread, après
// ceux que Rust a pu inscrire au premier.
#include "libc/intrin/atomic.h"
#include "libc/mem/mem.h"
#include "libc/runtime/runtime.h"
#include "libc/stdio/stdio.h"
#include "libc/str/str.h"
#include "libc/thread/thread.h"

struct Controle {
  size_t taille, alignement;
  uintptr_t rang;  // « obj » de libgcc : 0 tant que la variable est neuve
  const void *initial;
};

struct Fil {
  size_t n;
  int tours;
  void **blocs;
};

static pthread_key_t cle;
static pthread_once_t une_fois = PTHREAD_ONCE_INIT;
static atomic_size_t variables;

static void Manque(void) {
  fputs("scriptorium.com : mémoire épuisée (TLS de scoretk)\n", stderr);
  abort();
}

static void Liberer(void *p) {
  struct Fil *f = p;
  if (!f->tours++) {
    pthread_setspecific(cle, f);
    return;
  }
  for (size_t i = 0; i < f->n; ++i) free(f->blocs[i]);
  free(f->blocs);
  free(f);
}

static void Creer(void) {
  if (pthread_key_create(&cle, Liberer)) Manque();
}

void *__emutls_get_address(struct Controle *c) {
  uintptr_t rang = __atomic_load_n(&c->rang, __ATOMIC_ACQUIRE);
  if (!rang) {
    uintptr_t neuf = atomic_fetch_add(&variables, 1) + 1, nul = 0;
    // Deux fils à la fois : le premier rang inscrit vaut pour les deux.
    rang = __atomic_compare_exchange_n(&c->rang, &nul, neuf, 0,
                                       __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE)
               ? neuf
               : nul;
  }
  pthread_once(&une_fois, Creer);
  struct Fil *f = pthread_getspecific(cle);
  if (!f) {
    if (!(f = calloc(1, sizeof(*f))) || pthread_setspecific(cle, f)) Manque();
  }
  if (rang > f->n) {
    size_t n = rang + 16;
    void **blocs = realloc(f->blocs, n * sizeof(*blocs));
    if (!blocs) Manque();
    bzero(blocs + f->n, (n - f->n) * sizeof(*blocs));
    f->blocs = blocs;
    f->n = n;
  }
  void *bloc = f->blocs[rang - 1];
  if (!bloc) {
    bloc = memalign(c->alignement < 16 ? 16 : c->alignement, c->taille);
    if (!bloc) Manque();
    if (c->initial) {
      memcpy(bloc, c->initial, c->taille);
    } else {
      bzero(bloc, c->taille);
    }
    f->blocs[rang - 1] = bloc;
  }
  return bloc;
}
