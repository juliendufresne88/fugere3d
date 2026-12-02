CC = gcc
CFLAGS ?= -std=c11 -Wall -Wextra -Werror -O1 -g -Iinclude -fno-omit-frame-pointer -fsanitize=address,undefined
LDFLAGS ?= -fsanitize=address,undefined -lm -pthread

SRCS = src/game.c src/font.c src/mesh.c src/math3d.c src/music.c src/characters.c src/strings.c src/synth.c src/title_art.c src/portraits.c src/gilligan.c

.PHONY: test test-gilligan clean

test: build/test_core build/test_gilligan
	./build/test_core
	./build/test_gilligan

test-gilligan: build/test_gilligan
	./build/test_gilligan

build/test_core: tests/test_core.c $(SRCS) include/blocfugeur.h include/portraits_api.h include/gilligan.h
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_core.c $(SRCS) $(LDFLAGS)

build/test_gilligan: tests/test_gilligan.c $(SRCS) include/blocfugeur.h include/gilligan.h
	mkdir -p build
	$(CC) $(CFLAGS) -o $@ tests/test_gilligan.c $(SRCS) $(LDFLAGS)

clean:
	rm -rf build
