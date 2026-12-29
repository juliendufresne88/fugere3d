/* Polices lisses du menu Pong 3D : Audiowide pour le titre, Exo 2 pour le corps. */
#ifndef PG_LINUX_FONT_TTF_H
#define PG_LINUX_FONT_TTF_H

#include <stdint.h>

enum { PG_TTF_TITLE = 0, PG_TTF_BODY = 1 };

typedef struct PgTtfGlyph {
    int ok;
    float xoff, yoff, w, h, adv;
    float u0, v0, u1, v1;
} PgTtfGlyph;

int pg_ttf_init(void);
int pg_ttf_ready(void);
const unsigned char *pg_ttf_pixels(void);
int pg_ttf_dirty(void);
void pg_ttf_clean(void);
int pg_ttf_atlas_size(void);
float pg_ttf_ascent(int face);
float pg_ttf_bake_px(void);
const PgTtfGlyph *pg_ttf_glyph(int face, uint32_t cp);

#endif
