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

/* Trou « prochaine pièce » et puits, pour le viewport 3D. */
void bf_hud_holes(const BfView *view, float W, float H, BfRect *field, BfRect *next);

/* Primitives HUD partagées avec le pont créatif. */
void bf_hud_quad(float x, float y, float w, float h, float r, float g, float b, float a);
void bf_hud_text(float x, float y, float scale, const char *s,
                 float r, float g, float b, float maxw, int center);

#endif
