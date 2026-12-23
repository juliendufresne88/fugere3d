#ifndef BF_WIN_FONT_H
#define BF_WIN_FONT_H

#include <stdint.h>

/* Atlas Liberation Sans (police approuvée du port Windows). */
#define BF_WIN_FONT_ATLAS 512
#define BF_WIN_FONT_CELL 32

int bf_win_font_init(void);
void bf_win_font_shutdown(void);
int bf_win_font_ready(void);
const unsigned char *bf_win_font_pixels(void);

/* Blanc opaque dans le coin de l'atlas, pour les aplats HUD. */
void bf_win_font_white_uv(float *u, float *v);

/* Métriques d'un glyphe à la taille de rastérisation (BF_WIN_FONT_CELL). */
int bf_win_font_glyph(uint32_t cp, float *u0, float *v0, float *u1, float *v1,
                      float *advance, float *bearing_x, float *bearing_y,
                      float *gw, float *gh);

#endif
