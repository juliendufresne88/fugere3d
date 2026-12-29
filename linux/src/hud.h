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

/* Trou « prochaine pièce » et puits, pour le viewport 3D. */
void bf_hud_holes(const BfView *view, float W, float H, BfRect *field, BfRect *next);

/* Toast léger (easter eggs) : texte stable jusqu'au prochain appel. */
void bf_linux_hud_toast(const char *text, float life_sec);
void bf_linux_hud_toast_tick(float dt_sec);

#endif
