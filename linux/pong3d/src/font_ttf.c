/* Atlas Audiowide + Exo 2 pour le client Linux de Pong 3D. */
#include "font_ttf.h"

#include <SDL.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define STB_TRUETYPE_IMPLEMENTATION
#include "../../src/stb_truetype.h"

#define ATLAS 2048
#define BAKE 64.0f

typedef struct Face {
    unsigned char *ttf;
    stbtt_fontinfo info;
    float scale;
    float ascent;
    int ready;
} Face;

static Face g_face[2];
static unsigned char *g_atlas;
static PgTtfGlyph g_glyph[2][512];
static uint32_t g_cp[2][512];
static int g_n[2];
static int g_ready;
static int g_dirty;
static int g_pen_x, g_pen_y, g_row_h;

static int load_file(const char *path, unsigned char **out) {
    FILE *f = fopen(path, "rb");
    long sz;
    unsigned char *buf;
    if (!f) return 0;
    if (fseek(f, 0, SEEK_END) != 0) { fclose(f); return 0; }
    sz = ftell(f);
    if (sz < 100 || sz > 8 * 1024 * 1024) { fclose(f); return 0; }
    rewind(f);
    buf = (unsigned char *)malloc((size_t)sz);
    if (!buf || fread(buf, 1, (size_t)sz, f) != (size_t)sz) {
        free(buf);
        fclose(f);
        return 0;
    }
    fclose(f);
    *out = buf;
    return 1;
}

static int try_font(const char *dir, const char *name, unsigned char **out) {
    char path[1200];
    if (!dir || !dir[0]) return 0;
    snprintf(path, sizeof path, "%s/%s", dir, name);
    if (load_file(path, out)) return 1;
    snprintf(path, sizeof path, "%s/fonts/%s", dir, name);
    return load_file(path, out);
}

static int find_font(const char *name, unsigned char **out) {
    char *base = SDL_GetBasePath();
    int ok = 0;
    if (base) {
        ok = try_font(base, name, out);
        SDL_free(base);
    }
    if (!ok) ok = try_font(".", name, out);
    if (!ok) ok = try_font("fonts", name, out);
    if (!ok) ok = try_font("pong3d/fonts", name, out);
    if (!ok) ok = try_font("linux/pong3d/fonts", name, out);
    return ok;
}

static int bake_face(int face, const char *name) {
    Face *f = &g_face[face];
    int ascent, descent, line;
    if (!find_font(name, &f->ttf)) return 0;
    if (!stbtt_InitFont(&f->info, f->ttf, stbtt_GetFontOffsetForIndex(f->ttf, 0))) return 0;
    f->scale = stbtt_ScaleForPixelHeight(&f->info, BAKE);
    stbtt_GetFontVMetrics(&f->info, &ascent, &descent, &line);
    f->ascent = ascent * f->scale;
    f->ready = 1;
    return 1;
}

static const PgTtfGlyph *glyph_of(int face, uint32_t cp) {
    int i, w, h, x0, y0, x1, y1, adv, lsb;
    unsigned char *bmp;
    PgTtfGlyph *g;
    Face *f;
    if (face < 0 || face > 1 || !g_face[face].ready) return 0;
    for (i = 0; i < g_n[face]; i++) if (g_cp[face][i] == cp) return &g_glyph[face][i];
    if (g_n[face] >= 512) return &g_glyph[face][0];
    f = &g_face[face];
    stbtt_GetCodepointBitmapBox(&f->info, (int)cp, f->scale, f->scale, &x0, &y0, &x1, &y1);
    stbtt_GetCodepointHMetrics(&f->info, (int)cp, &adv, &lsb);
    w = x1 - x0;
    h = y1 - y0;
    i = g_n[face]++;
    g_cp[face][i] = cp;
    g = &g_glyph[face][i];
    memset(g, 0, sizeof *g);
    g->adv = adv * f->scale;
    g->xoff = (float)x0;
    g->yoff = (float)y0;
    g->w = (float)w;
    g->h = (float)h;
    if (w <= 0 || h <= 0) { g->ok = 1; return g; }
    if (g_pen_x + w + 2 >= ATLAS) { g_pen_x = 1; g_pen_y += g_row_h + 2; g_row_h = 0; }
    if (g_pen_y + h + 2 >= ATLAS) return g;
    bmp = (unsigned char *)calloc((size_t)w * (size_t)h, 1);
    if (!bmp) return g;
    stbtt_MakeCodepointBitmap(&f->info, bmp, w, h, w, f->scale, f->scale, (int)cp);
    for (int row = 0; row < h; row++)
        memcpy(g_atlas + (g_pen_y + row) * ATLAS + g_pen_x, bmp + row * w, (size_t)w);
    free(bmp);
    g->u0 = (float)g_pen_x / ATLAS;
    g->v0 = (float)g_pen_y / ATLAS;
    g->u1 = (float)(g_pen_x + w) / ATLAS;
    g->v1 = (float)(g_pen_y + h) / ATLAS;
    g->ok = 1;
    g_dirty = 1;
    g_pen_x += w + 2;
    if (h > g_row_h) g_row_h = h;
    return g;
}

int pg_ttf_init(void) {
    if (g_ready) return 1;
    g_atlas = (unsigned char *)calloc(ATLAS * ATLAS, 1);
    if (!g_atlas) return 0;
    g_pen_x = 1;
    g_pen_y = 1;
    if (!bake_face(PG_TTF_TITLE, "Audiowide-Regular.ttf")) return 0;
    if (!bake_face(PG_TTF_BODY, "Exo2.ttf")) return 0;
    g_ready = 1;
    g_dirty = 1;
    return 1;
}

int pg_ttf_ready(void) { return g_ready; }
const unsigned char *pg_ttf_pixels(void) { return g_atlas; }
int pg_ttf_dirty(void) { return g_dirty; }
void pg_ttf_clean(void) { g_dirty = 0; }
int pg_ttf_atlas_size(void) { return ATLAS; }
float pg_ttf_ascent(int face) { return (face == PG_TTF_TITLE) ? g_face[0].ascent : g_face[1].ascent; }
float pg_ttf_bake_px(void) { return BAKE; }

const PgTtfGlyph *pg_ttf_glyph(int face, uint32_t cp) {
    return glyph_of(face, cp);
}
