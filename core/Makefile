CC = gcc
CFLAGS ?= -std=c11 -Wall -Wextra -Werror -O1 -g -Iinclude -fno-omit-frame-pointer -fsanitize=address,undefined
LDFLAGS ?= -fsanitize=address,undefined -lm -pthread

# Bibliothèque partagée pour les clients de bureau. Pas d'ASan : le chargeur
# (Windows blocfugeur.dll, macOS libblocfugeur.dylib, sinon libblocfugeur.so)
# n'a pas le runtime sanitizer. Les symboles publics restent exportés.
SHARED_CFLAGS = -std=c11 -Wall -Wextra -Werror -O2 -fPIC -Iinclude
SHARED_LDFLAGS = -lm -pthread
UNAME_S := $(shell uname -s)
SHARED_LIB = build/libblocfugeur.so
SHARED_LINK = -shared
SHARED_INSTALL =
ifneq (,$(findstring mingw,$(CC)))
SHARED_LIB = build/blocfugeur.dll
endif
ifeq ($(OS),Windows_NT)
SHARED_LIB = build/blocfugeur.dll
endif
ifeq ($(UNAME_S),Darwin)
SHARED_LIB = build/libblocfugeur.dylib
SHARED_LINK = -dynamiclib
SHARED_INSTALL = -install_name @rpath/libblocfugeur.dylib
endif

SRCS = src/game.c src/font.c src/mesh.c src/math3d.c src/music.c src/characters.c src/strings.c src/synth.c src/title_art.c src/portraits.c src/gilligan.c src/bf_commentateur.c src/bf_succes.c src/bf_creatif.c src/chantier.c src/bf_save_migrate.c src/bf_fs_utf8.c
HDRS = include/blocfugeur.h include/portraits_api.h include/gilligan.h include/bf_save_migrate.h include/bf_fs_utf8.h
HDRS_CREATIF = include/bf_commentateur.h include/bf_succes.h include/bf_creatif.h

.PHONY: test test-gilligan test-creatif test-chantier test-spawn-rotate test-intro-art test-save-migrate test-fs-utf8 test-shared shared clean

test: build/test_core build/test_gilligan build/test_creatif build/test_chantier build/test_spawn_rotate build/test_intro_art build/test_save_migrate build/test_fs_utf8 test-shared
	./build/test_core
	./build/test_gilligan
	./build/test_creatif
	./build/test_chantier
	./build/test_spawn_rotate
	./build/test_intro_art
	./build/test_save_migrate
	./build/test_fs_utf8

test-gilligan: build/test_gilligan
	./build/test_gilligan

test-creatif: build/test_creatif
	./build/test_creatif

test-chantier: build/test_chantier
	./build/test_chantier

shared: $(SHARED_LIB)

$(SHARED_LIB): $(SRCS) $(HDRS) $(HDRS_CREATIF) include/chantier.h
	mkdir -p build
	$(CC) $(SHARED_CFLAGS) $(SHARED_LINK) $(SHARED_INSTALL) -o $@ $(SRCS) $(SHARED_LDFLAGS)

test-shared: build/test_shared
ifeq ($(UNAME_S),Darwin)
	./build/test_shared
else
	LD_LIBRARY_PATH=build ./build/test_shared
endif

build/test_core: tests/test_core.c $(SRCS) $(HDRS) $(HDRS_CREATIF) include/chantier.h
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_core.c $(SRCS) $(LDFLAGS)

build/test_gilligan: tests/test_gilligan.c $(SRCS) $(HDRS) $(HDRS_CREATIF) include/chantier.h
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_gilligan.c $(SRCS) $(LDFLAGS)

build/test_creatif: tests/test_creatif.c $(SRCS) include/blocfugeur.h $(HDRS_CREATIF)
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_creatif.c $(SRCS) $(LDFLAGS)

build/test_chantier: tests/test_chantier.c $(SRCS) include/blocfugeur.h include/chantier.h
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_chantier.c $(SRCS) $(LDFLAGS)

test-spawn-rotate: build/test_spawn_rotate
	./build/test_spawn_rotate

build/test_spawn_rotate: tests/test_spawn_rotate.c $(SRCS) $(HDRS) $(HDRS_CREATIF) include/chantier.h
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_spawn_rotate.c $(SRCS) $(LDFLAGS)

test-intro-art: build/test_intro_art
	./build/test_intro_art

build/test_intro_art: tests/test_intro_art.c $(SRCS) $(HDRS) $(HDRS_CREATIF) include/chantier.h
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_intro_art.c $(SRCS) $(LDFLAGS)

test-save-migrate: build/test_save_migrate
	./build/test_save_migrate

build/test_save_migrate: tests/test_save_migrate.c $(SRCS) $(HDRS) $(HDRS_CREATIF) include/chantier.h
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_save_migrate.c $(SRCS) $(LDFLAGS)

test-fs-utf8: build/test_fs_utf8
	./build/test_fs_utf8

build/test_fs_utf8: tests/test_fs_utf8.c $(SRCS) $(HDRS) $(HDRS_CREATIF) include/chantier.h
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_fs_utf8.c $(SRCS) $(LDFLAGS)

build/test_shared: tests/test_shared.c $(SHARED_LIB) $(HDRS)
	mkdir -p build
ifeq ($(UNAME_S),Darwin)
	$(CC) -std=c11 -Wall -Wextra -Werror -O1 -g -Iinclude -o $@ tests/test_shared.c $(SHARED_LIB) -Wl,-rpath,@loader_path -lm -pthread
else
	$(CC) -std=c11 -Wall -Wextra -Werror -O1 -g -Iinclude -o $@ tests/test_shared.c -Lbuild -l:$(notdir $(SHARED_LIB)) -Wl,-rpath,'$$ORIGIN' -lm -pthread
endif

clean:
	rm -rf build
