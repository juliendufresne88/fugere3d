#ifndef BF_WIN_FONT_H
#define BF_WIN_FONT_H

#include <stdint.h>

/* Atlas Liberation Sans (police approuvée du port Windows). */
int bf_win_font_init(void);
void bf_win_font_shutdown(void);
int bf_win_font_ready(void);

int bf_win_font_atlas_w(void);
int bf_win_font_atlas_h(void);
const uint8_t *bf_win_font_atlas_rgba(void);

/* Échelle 1 = 13 px. Renvoie 0 si le glyphe manque. */
int bf_win_font_glyph(uint32_t cp, float scale,
                      float *xoff, float *yoff, float *w, float *h,
                      float *advance, float *u0, float *v0, float *u1, float *v1);
float bf_win_font_width(const char *utf8, float scale);
float bf_win_font_ascent(float scale);

#endif
