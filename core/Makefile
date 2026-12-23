CC = gcc
CFLAGS ?= -std=c11 -Wall -Wextra -Werror -O1 -g -Iinclude -fno-omit-frame-pointer -fsanitize=address,undefined
LDFLAGS ?= -fsanitize=address,undefined -lm -pthread

SRCS = src/game.c src/font.c src/mesh.c src/math3d.c src/music.c src/characters.c src/strings.c src/synth.c src/title_art.c src/portraits.c src/gilligan.c src/bf_commentateur.c src/bf_succes.c src/bf_creatif.c
HDRS_CREATIF = include/bf_commentateur.h include/bf_succes.h include/bf_creatif.h

.PHONY: test test-gilligan test-creatif clean

test: build/test_core build/test_gilligan build/test_creatif
	./build/test_core
	./build/test_gilligan
	./build/test_creatif

test-gilligan: build/test_gilligan
	./build/test_gilligan

test-creatif: build/test_creatif
	./build/test_creatif

build/test_core: tests/test_core.c $(SRCS) include/blocfugeur.h include/portraits_api.h include/gilligan.h $(HDRS_CREATIF)
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_core.c $(SRCS) $(LDFLAGS)

build/test_gilligan: tests/test_gilligan.c $(SRCS) include/blocfugeur.h include/gilligan.h $(HDRS_CREATIF)
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_gilligan.c $(SRCS) $(LDFLAGS)

build/test_creatif: tests/test_creatif.c $(SRCS) include/blocfugeur.h $(HDRS_CREATIF)
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_creatif.c $(SRCS) $(LDFLAGS)

clean:
	rm -rf build
