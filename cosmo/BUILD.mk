#-*-mode:makefile-gmake;indent-tabs-mode:t;tab-width:8;coding:utf-8-*-┐
#── vi: set noet ft=make ts=8 sw=8 fenc=utf-8 :vi ────────────────────┘
#
# SCRIPTORIUM : redbean + modules C de SILE.
#
# Vu dans l'arbre comme tool/scriptorium. libscriptorium.a est construite à part
# (scripts/bibliotheques.sh), libscoretk.a par la dérivation « scoretk-lib » ;
# toutes deux posées dans tool/scriptorium/lib.

SCRIPTORIUM_O =								\
	o/$(MODE)/tool/scriptorium/scriptorium.o				\
	o/$(MODE)/tool/scriptorium/scoretk.o				\
	o/$(MODE)/tool/scriptorium/coeurs.o				\
	o/$(MODE)/tool/scriptorium/emutls.o

$(SCRIPTORIUM_O): private CFLAGS += -Wno-error

# L'édition des liens reçoit les prérequis en ordre inverse (uniqr) : les
# bibliothèques sont donc déclarées avant le code qui s'en sert.
o/$(MODE)/tool/scriptorium/scriptorium.dbg:					\
		$(TOOL_NET_DEPS)					\
		tool/scriptorium/lib/libscriptorium.a				\
		o/$(MODE)/third_party/libunwind/libunwind.a		\
		tool/scriptorium/lib/libscoretk.a				\
		$(TOOL_NET_REDBEAN_LUA_MODULES)				\
		o/$(MODE)/tool/net/.init.lua.zip.o			\
		o/$(MODE)/tool/net/favicon.ico.zip.o			\
		o/$(MODE)/tool/net/redbean.png.zip.o			\
		o/$(MODE)/tool/net/help.txt.zip.o			\
		$(SCRIPTORIUM_O)						\
		o/$(MODE)/tool/net/net.pkg				\
		$(CRT)							\
		$(APE_NO_MODIFY_SELF)
	@$(APELINK)
