CC = gcc
CFLAGS ?= -std=c11 -Wall -Wextra -Werror -O1 -g -Iinclude -fno-omit-frame-pointer -fsanitize=address,undefined
LDFLAGS ?= -fsanitize=address,undefined -lm -pthread

# Bibliothèque partagée pour les clients de bureau. Pas d'ASan : le chargeur
# (Windows blocfugeur.dll, sinon libblocfugeur.so) n'a pas le runtime sanitizer.
# Les symboles publics restent exportés (pas de -fvisibility=hidden).
SHARED_CFLAGS = -std=c11 -Wall -Wextra -Werror -O2 -fPIC -Iinclude
SHARED_LDFLAGS = -lm -pthread
SHARED_LIB = build/libblocfugeur.so
ifneq (,$(findstring mingw,$(CC)))
SHARED_LIB = build/blocfugeur.dll
endif
ifeq ($(OS),Windows_NT)
SHARED_LIB = build/blocfugeur.dll
endif

SRCS = src/game.c src/font.c src/mesh.c src/math3d.c src/music.c src/characters.c src/strings.c src/synth.c src/title_art.c src/portraits.c src/gilligan.c
HDRS = include/blocfugeur.h include/portraits_api.h include/gilligan.h

.PHONY: test test-gilligan test-shared shared clean

test: build/test_core build/test_gilligan test-shared
	./build/test_core
	./build/test_gilligan

test-gilligan: build/test_gilligan
	./build/test_gilligan

shared: $(SHARED_LIB)

$(SHARED_LIB): $(SRCS) $(HDRS)
	mkdir -p build
	$(CC) $(SHARED_CFLAGS) -shared -o $@ $(SRCS) $(SHARED_LDFLAGS)

test-shared: build/test_shared
	LD_LIBRARY_PATH=build ./build/test_shared

build/test_core: tests/test_core.c $(SRCS) $(HDRS)
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_core.c $(SRCS) $(LDFLAGS)

build/test_gilligan: tests/test_gilligan.c $(SRCS) $(HDRS)
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_gilligan.c $(SRCS) $(LDFLAGS)

build/test_shared: tests/test_shared.c $(SHARED_LIB) $(HDRS)
	mkdir -p build
	$(CC) -std=c11 -Wall -Wextra -Werror -O1 -g -Iinclude -o $@ tests/test_shared.c -Lbuild -l:$(notdir $(SHARED_LIB)) -Wl,-rpath,'$$ORIGIN' -lm -pthread

clean:
	rm -rf build
