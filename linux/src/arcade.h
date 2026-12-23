#ifndef BF_LINUX_ARCADE_H
#define BF_LINUX_ARCADE_H

#include "renderer_gl.h"

enum {
    BF_ARCADE_NONE = 0,
    BF_ARCADE_MENU = 1,
    BF_ARCADE_PONG = 2,
    BF_ARCADE_NIBBLES = 3,
    BF_ARCADE_GILLIGAN = 4
};

typedef struct BfArcade BfArcade;

BfArcade *bf_arcade_create(void);
void bf_arcade_destroy(BfArcade *a);
void bf_arcade_open_menu(BfArcade *a);
void bf_arcade_start(BfArcade *a, int game, unsigned seed);
int bf_arcade_mode(const BfArcade *a);
/* 1 = toujours dans l'arcade, 0 = retour à Bloc-Fugeur. */
int bf_arcade_tick(BfArcade *a, unsigned keys, int click_x, int click_y, int clicked,
                   int mouse_x, int mouse_y, float dt, int width, int height);
void bf_arcade_draw(BfArcade *a, BfLinuxRenderer *r);
void bf_arcade_audio(BfArcade *a, int silent);

/* Boucle autonome pour les lanceurs indépendants. */
int bf_arcade_run_standalone(int game, int argc, char **argv);

#endif
