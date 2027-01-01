#ifndef BF_LINUX_HUD_H
#define BF_LINUX_HUD_H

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
/* Réservé aux tests : abaisse le plafond de quads des chutes. 0 = plafond normal. */
void bf_hud_quads_max_test(int cap);
/* 1 si le dernier HUD n'a perdu aucun sommet. Sinon message stderr, sans planter. */
int bf_hud_signaler_plafond(void);

/* Trou « prochaine pièce » et puits, pour le viewport 3D. */
void bf_hud_holes(const BfView *view, float W, float H, BfRect *field, BfRect *next);

#endif
