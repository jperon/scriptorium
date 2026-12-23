/* config.h de libtexpdf, écrit d'après libtexpdf/configure.ac (SILE 0.15.13)
   pour x86_64 avec la libc de cosmopolitan. */
#define PACKAGE_NAME "libtexpdf"
#define PACKAGE_VERSION "20140927"

/* AC_CHECK_HEADERS et AC_CHECK_FUNCS */
#define HAVE_UNISTD_H 1
#define HAVE_STDINT_H 1
#define HAVE_INTTYPES_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_SYS_WAIT_H 1
#define HAVE_STDBOOL_H 1
#define HAVE_STDLIB_H 1
#define HAVE_OPEN 1
#define HAVE_CLOSE 1
#define HAVE_GETENV 1
#define HAVE_BASENAME 1

#define HAVE_TM_GMTOFF 1

#define SIZEOF_CHAR 1
#define SIZEOF_SHORT 2
#define SIZEOF_INT 4
#define SIZEOF_LONG 8

#define HAVE_ZLIB 1
#define HAVE_ZLIB_COMPRESS2 1
#define HAVE_LIBPNG 1

/* cosmopolitan fournit getpass (libc/stdio/readpassphrase.c) sans le
   déclarer dans <unistd.h> ; pdfencrypt.c s'en sert. */
char *getpass(const char *);
