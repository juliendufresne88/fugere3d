#ifndef BF_WIN_HUD_H
#define BF_WIN_HUD_H

#include "blocfugeur.h"

typedef struct BfHudVert {
    float x, y;
    float u, v;
    float r, g, b, a;
} BfHudVert;

/* Remplit `out` (cap sommets, triangles). Renvoie le nombre écrit. */
int bf_hud_build(const BfGame *g, const BfView *view, float W, float H,
                 BfHudVert *out, int cap);
int bf_hud_sommets_perdus(void);
void bf_hud_sommets_perdus_reset(void);
void bf_hud_quads_max_test(int cap);
int bf_hud_signaler_plafond(void);

/* Trou « prochaine pièce » et puits, pour le viewport 3D. */
void bf_hud_holes(const BfView *view, float W, float H, BfRect *field, BfRect *next);

#endif
