# Clients Linux natifs — Krackhead Productions.
# CachyOS / Arch : gcc, make, SDL2. Pas de cmake.
CC := gcc
PKG_CONFIG ?= pkg-config
SDL_CFLAGS := $(shell $(PKG_CONFIG) --cflags sdl2 2>/dev/null || sdl2-config --cflags 2>/dev/null)
SDL_LIBS := $(shell $(PKG_CONFIG) --libs sdl2 2>/dev/null || sdl2-config --libs 2>/dev/null)

CFLAGS ?= -std=c11 -O2 -Wall -Wextra -Wno-unused-function
ROOT := ..
BUILD := build

BF_CORE := \
	$(ROOT)/core/src/game.c $(ROOT)/core/src/font.c $(ROOT)/core/src/mesh.c \
	$(ROOT)/core/src/math3d.c $(ROOT)/core/src/music.c $(ROOT)/core/src/characters.c \
	$(ROOT)/core/src/strings.c $(ROOT)/core/src/synth.c $(ROOT)/core/src/title_art.c \
	$(ROOT)/core/src/portraits.c $(ROOT)/core/src/gilligan.c \
	$(ROOT)/core/src/bf_commentateur.c $(ROOT)/core/src/bf_succes.c $(ROOT)/core/src/bf_creatif.c \
	$(ROOT)/core/src/chantier.c $(ROOT)/core/src/bf_save_migrate.c $(ROOT)/core/src/bf_fs_utf8.c

PG_CORE := \
	pong3d/core/src/game.c pong3d/core/src/scene.c pong3d/core/src/paddles.c \
	pong3d/core/src/ball.c pong3d/core/src/intro.c pong3d/core/src/physics.c \
	pong3d/core/src/ai.c pong3d/core/src/menu.c pong3d/core/src/font.c \
	pong3d/core/src/math3d.c pong3d/core/src/mesh.c pong3d/core/src/audio.c \
	pong3d/core/src/settings.c pong3d/core/src/world.c pong3d/core/src/pad.c \
	pong3d/core/src/characters.c pong3d/core/src/net.c pong3d/core/src/ranking.c \
	pong3d/core/src/arenas.c pong3d/core/src/briefing.c pong3d/core/src/tournament.c \
	pong3d/core/src/noc.c pong3d/core/src/crowd.c pong3d/core/src/glass.c \
	pong3d/core/src/replay.c pong3d/core/src/stands.c pong3d/core/src/drinks.c \
	pong3d/core/src/faces.c pong3d/core/src/board.c pong3d/core/src/nibbles.c

COMMON := \
	src/gl_linux.c src/paths_linux.c src/font_linux.c src/hud.c \
	src/renderer_gl.c src/audio_linux.c src/voice_linux.c src/sfx_linux.c $(ROOT)/windows/src/wav_pcm.c \
	src/secret.c src/arcade.c src/fx_linux.c src/creatif_linux.c

INCLUDES := -I$(ROOT)/core/include -I$(ROOT)/windows/src -Ipong3d/core/include -Ipong3d/src -Ipong3d/physx/include -DPG_WITH_PHYSX -DNDEBUG -Isrc $(SDL_CFLAGS)
PHYSX_LIBS := -Wl,--start-group pong3d/physx/lib/libPhysXExtensions_static_64.a pong3d/physx/lib/libPhysX_static_64.a pong3d/physx/lib/libPhysXPvdSDK_static_64.a pong3d/physx/lib/libPhysXCommon_static_64.a pong3d/physx/lib/libPhysXFoundation_static_64.a -Wl,--end-group
LIBS := $(SDL_LIBS) $(PHYSX_LIBS) -lm -ldl -pthread -lstdc++

.PHONY: all pong test clean

all: $(BUILD)/bloc-fugere-3d $(BUILD)/pong-3d $(BUILD)/nibbles-3d $(BUILD)/tetris-gilligan

test: $(BUILD)/test-secret $(BUILD)/test-record $(BUILD)/test-toast $(BUILD)/test-plafonds
	$(BUILD)/test-secret
	$(BUILD)/test-record
	$(BUILD)/test-toast
	$(BUILD)/test-plafonds

$(BUILD)/test-secret: src/test_secret.c src/secret.c src/secret.h | $(BUILD)
	$(CC) $(CFLAGS) -I$(ROOT)/core/include -Isrc -o $@ src/test_secret.c src/secret.c

$(BUILD)/test-record: src/test_record.c src/creatif_linux.c src/creatif_linux.h src/hud.c src/hud.h \
		src/font_linux.c src/paths_linux.c $(BF_CORE) | $(BUILD)
	$(CC) $(CFLAGS) -I$(ROOT)/core/include -Isrc -o $@ src/test_record.c src/creatif_linux.c \
		src/hud.c src/font_linux.c src/paths_linux.c $(BF_CORE) -lm \
		-Wl,--wrap=bf_over_titre -Wl,--wrap=bf_over_sous_titre

$(BUILD)/test-toast: src/test_toast.c src/hud.c src/hud.h src/creatif_linux.c src/creatif_linux.h \
		src/font_linux.c src/paths_linux.c $(BF_CORE) | $(BUILD)
	$(CC) $(CFLAGS) -I$(ROOT)/core/include -Isrc -o $@ src/test_toast.c src/creatif_linux.c \
		src/hud.c src/font_linux.c src/paths_linux.c $(BF_CORE) -lm

$(BUILD)/test-plafonds: src/test_plafonds.c src/hud.c src/hud.h src/creatif_linux.c src/creatif_linux.h \
		src/font_linux.c src/paths_linux.c $(BF_CORE) | $(BUILD)
	$(CC) $(CFLAGS) -I$(ROOT)/core/include -Isrc -o $@ src/test_plafonds.c src/creatif_linux.c \
		src/hud.c src/font_linux.c src/paths_linux.c $(BF_CORE) -lm

pong:
	$(MAKE) -C pong3d

$(BUILD):
	mkdir -p $(BUILD)

HDRS := src/fx_linux.h src/renderer_gl.h src/arcade.h src/hud.h src/gl_linux.h src/voice_linux.h src/sfx_linux.h src/dr_mp3.h src/creatif_linux.h $(ROOT)/windows/src/wav_pcm.h

$(BUILD)/pg_physx.o: pong3d/src/pg_physx.cpp pong3d/src/pg_physx.h | $(BUILD)
	g++ -std=c++17 -O2 -DNDEBUG -Ipong3d/physx/include -Ipong3d/src -c pong3d/src/pg_physx.cpp -o $@

$(BUILD)/bloc-fugere-3d: src/main_bloc.c $(COMMON) $(HDRS) $(BF_CORE) $(PG_CORE) $(BUILD)/pg_physx.o | $(BUILD)
	$(CC) $(CFLAGS) $(INCLUDES) -o $@ src/main_bloc.c $(COMMON) $(BF_CORE) $(PG_CORE) $(BUILD)/pg_physx.o $(LIBS)

PONG_DEPS := pong3d/src/main.c pong3d/src/tables.c pong3d/src/tables.h \
	pong3d/src/font_ttf.c pong3d/src/font_ttf.h pong3d/src/pg_physx.cpp pong3d/src/pg_physx.h \
	pong3d/Makefile pong3d/physx/lib/libPhysX_static_64.a \
	pong3d/fonts/Audiowide-Regular.ttf pong3d/fonts/Exo2.ttf $(PG_CORE)

pong3d/build/pong-3d: $(PONG_DEPS)
	$(MAKE) -C pong3d

$(BUILD)/pong-3d: pong3d/build/pong-3d | $(BUILD)
	cp pong3d/build/pong-3d $@
	mkdir -p $(BUILD)/fonts
	cp -f pong3d/fonts/Audiowide-Regular.ttf pong3d/fonts/Exo2.ttf $(BUILD)/
	cp -f pong3d/fonts/Audiowide-Regular.ttf pong3d/fonts/Exo2.ttf $(BUILD)/fonts/

$(BUILD)/nibbles-3d: src/main_standalone.c $(COMMON) $(HDRS) $(BF_CORE) $(PG_CORE) $(BUILD)/pg_physx.o | $(BUILD)
	$(CC) $(CFLAGS) $(INCLUDES) -o $@ src/main_standalone.c $(COMMON) $(BF_CORE) $(PG_CORE) $(BUILD)/pg_physx.o $(LIBS)

$(BUILD)/tetris-gilligan: src/main_standalone.c $(COMMON) $(HDRS) $(BF_CORE) $(PG_CORE) $(BUILD)/pg_physx.o | $(BUILD)
	$(CC) $(CFLAGS) $(INCLUDES) -o $@ src/main_standalone.c $(COMMON) $(BF_CORE) $(PG_CORE) $(BUILD)/pg_physx.o $(LIBS)

clean:
	rm -rf $(BUILD)
	$(MAKE) -C pong3d clean
