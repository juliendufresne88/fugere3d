# Pong 3D — client Linux natif (SDL2 + OpenGL 3.3).
# Pas de cmake : gcc + make suffisent (CachyOS / Arch).
CC := gcc
CXX := g++
PKG_CONFIG ?= pkg-config

SDL_CFLAGS := $(shell $(PKG_CONFIG) --cflags sdl2 2>/dev/null || sdl2-config --cflags 2>/dev/null)
SDL_LIBS := $(shell $(PKG_CONFIG) --libs sdl2 2>/dev/null || sdl2-config --libs 2>/dev/null)

CFLAGS ?= -std=c11 -O2 -Wall -Wextra
CPPFLAGS += -Icore/include -Icore/src -Isrc -Iphysx/include -I../../core/include -DPG_WITH_PHYSX -DNDEBUG $(SDL_CFLAGS)
PHYSX_LIBS := -Wl,--start-group physx/lib/libPhysXExtensions_static_64.a physx/lib/libPhysX_static_64.a physx/lib/libPhysXPvdSDK_static_64.a physx/lib/libPhysXCommon_static_64.a physx/lib/libPhysXFoundation_static_64.a -Wl,--end-group
LDFLAGS += $(SDL_LIBS) $(PHYSX_LIBS) -lm -ldl -pthread

CORE_SRCS := \
	core/src/game.c core/src/scene.c core/src/paddles.c core/src/ball.c \
	core/src/intro.c core/src/physics.c core/src/ai.c core/src/menu.c \
	core/src/font.c core/src/math3d.c core/src/mesh.c core/src/audio.c \
	core/src/settings.c core/src/world.c core/src/pad.c core/src/characters.c \
	core/src/net.c core/src/ranking.c core/src/arenas.c core/src/briefing.c \
	core/src/tournament.c core/src/noc.c core/src/crowd.c core/src/glass.c \
	core/src/replay.c core/src/stands.c core/src/drinks.c core/src/faces.c \
	core/src/board.c core/src/nibbles.c

BUILD := build
BIN := $(BUILD)/pong-3d

.PHONY: all clean

all: $(BIN)

$(BUILD):
	mkdir -p $(BUILD)

$(BIN): src/main.c src/tables.c src/tables.h src/font_ttf.c src/font_ttf.h src/pg_physx.cpp src/pg_physx.h src/glload.h src/glibc_wrap.c src/glibc_compat.h $(CORE_SRCS) ../../core/src/bf_save_migrate.c physx/lib/libPhysX_static_64.a | $(BUILD)
	$(CXX) -std=c++17 -O2 -Wall -Wextra $(CPPFLAGS) -c src/pg_physx.cpp -o $(BUILD)/pg_physx.o
	$(CC) $(CFLAGS) $(CPPFLAGS) -c src/main.c -o $(BUILD)/main.o
	$(CC) $(CFLAGS) $(CPPFLAGS) -c src/tables.c -o $(BUILD)/tables.o
	$(CC) $(CFLAGS) $(CPPFLAGS) -c src/font_ttf.c -o $(BUILD)/font_ttf.o
	$(CC) $(CFLAGS) $(CPPFLAGS) -c ../../core/src/bf_save_migrate.c -o $(BUILD)/bf_save_migrate.o
	$(CC) $(CFLAGS) $(CPPFLAGS) -o $@ $(BUILD)/main.o $(BUILD)/tables.o $(BUILD)/font_ttf.o $(BUILD)/pg_physx.o $(BUILD)/bf_save_migrate.o $(CORE_SRCS) $(LDFLAGS) -lstdc++
	mkdir -p $(BUILD)/fonts
	cp -f fonts/Audiowide-Regular.ttf fonts/Exo2.ttf fonts/OFL-Audiowide.txt fonts/OFL-Exo2.txt $(BUILD)/
	cp -f fonts/Audiowide-Regular.ttf fonts/Exo2.ttf $(BUILD)/fonts/

clean:
	rm -rf $(BUILD)
