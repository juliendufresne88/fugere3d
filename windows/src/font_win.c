/* Police Liberation Sans pour le HUD Windows. Atlas rasterisé au démarrage. */
#include "font_win.h"
#include "paths_win.h"
#include "bf_fs_utf8.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define STB_TRUETYPE_IMPLEMENTATION
#define STBTT_STATIC
#include "stb_truetype.h"

#define BF_FONT_PX 32
#define BF_FONT_ATLAS 1024
#define BF_FONT_FIRST 32
#define BF_FONT_LAST 255
#define BF_FONT_GLYPHS (BF_FONT_LAST - BF_FONT_FIRST + 1)

typedef struct BfGlyph {
    int ok;
    int x0, y0, x1, y1;
    float xoff, yoff, advance;
} BfGlyph;

static uint8_t *g_ttf;
static int g_ttf_n;
static uint8_t *g_atlas;
static BfGlyph g_glyphs[BF_FONT_GLYPHS];
static float g_ascent;
static int g_ready;

static int load_file(const char *path, uint8_t **out, int *n) {
    FILE *f;
    long sz;
    uint8_t *buf;
    *out = NULL;
    *n = 0;
    f = bf_fopen_utf8(path, "rb");
    if (!f) return 0;
    if (fseek(f, 0, SEEK_END) != 0) {
        fclose(f);
        return 0;
    }
    sz = ftell(f);
    if (sz < 100 || sz > 8 * 1024 * 1024) {
        fclose(f);
        return 0;
    }
    rewind(f);
    buf = (uint8_t *)malloc((size_t)sz);
    if (!buf) {
        fclose(f);
        return 0;
    }
    if (fread(buf, 1, (size_t)sz, f) != (size_t)sz) {
        free(buf);
        fclose(f);
        return 0;
    }
    fclose(f);
    *out = buf;
    *n = (int)sz;
    return 1;
}

static int try_load_ttf(void) {
    char dir[BF_WIN_PATH], path[BF_WIN_PATH];
    static const char *rels[] = {
        "fonts\\LiberationSans-Regular.ttf",
        "LiberationSans-Regular.ttf",
        "fonts\\LiberationSans-Bold.ttf"
    };
    int i;
    bf_win_exe_dir(dir, (int)sizeof(dir));
    for (i = 0; i < 3; i++) {
        if (!bf_win_join(path, (int)sizeof(path), dir, rels[i])) continue;
        if (load_file(path, &g_ttf, &g_ttf_n)) return 1;
    }
    return 0;
}

int bf_win_font_init(void) {
    stbtt_fontinfo info;
    unsigned char *gray;
    int i, x, y, row_h, ascent, descent, line_gap;
    float scale;

    bf_win_font_shutdown();
    if (!try_load_ttf()) return 0;
    if (!stbtt_InitFont(&info, g_ttf, stbtt_GetFontOffsetForIndex(g_ttf, 0))) {
        bf_win_font_shutdown();
        return 0;
    }
    g_atlas = (uint8_t *)calloc((size_t)BF_FONT_ATLAS * (size_t)BF_FONT_ATLAS * 4u, 1);
    gray = (unsigned char *)malloc((size_t)BF_FONT_PX * 3u * (size_t)BF_FONT_PX * 3u);
    if (!g_atlas || !gray) {
        free(gray);
        bf_win_font_shutdown();
        return 0;
    }

    scale = stbtt_ScaleForPixelHeight(&info, (float)BF_FONT_PX);
    stbtt_GetFontVMetrics(&info, &ascent, &descent, &line_gap);
    g_ascent = (float)ascent * scale;
    (void)descent;
    (void)line_gap;

    x = 1;
    y = 1;
    row_h = 0;
    for (i = 0; i < BF_FONT_GLYPHS; i++) {
        int cp = BF_FONT_FIRST + i;
        int adv, lsb, x0, y0, x1, y1, gw, gh, row, col;
        BfGlyph *g = &g_glyphs[i];
        memset(g, 0, sizeof(*g));
        stbtt_GetCodepointHMetrics(&info, cp, &adv, &lsb);
        g->advance = (float)adv * scale;
        if (!stbtt_GetCodepointBox(&info, cp, &x0, &y0, &x1, &y1) && cp != 32) {
            continue;
        }
        gw = 0;
        gh = 0;
        stbtt_GetCodepointBitmapBox(&info, cp, scale, scale, &x0, &y0, &x1, &y1);
        gw = x1 - x0;
        gh = y1 - y0;
        if (gw < 0) gw = 0;
        if (gh < 0) gh = 0;
        if (gw > BF_FONT_PX * 3) gw = BF_FONT_PX * 3;
        if (gh > BF_FONT_PX * 3) gh = BF_FONT_PX * 3;
        if (x + gw + 2 >= BF_FONT_ATLAS) {
            x = 1;
            y += row_h + 2;
            row_h = 0;
        }
        if (y + gh + 2 >= BF_FONT_ATLAS) break;
        if (gw > 0 && gh > 0) {
            memset(gray, 0, (size_t)BF_FONT_PX * 3u * (size_t)BF_FONT_PX * 3u);
            stbtt_MakeCodepointBitmap(&info, gray, gw, gh, gw, scale, scale, cp);
            for (row = 0; row < gh; row++) {
                for (col = 0; col < gw; col++) {
                    uint8_t a = gray[row * gw + col];
                    uint8_t *px = &g_atlas[((y + row) * BF_FONT_ATLAS + (x + col)) * 4];
                    px[0] = 255;
                    px[1] = 255;
                    px[2] = 255;
                    px[3] = a;
                }
            }
        }
        g->ok = 1;
        g->x0 = x;
        g->y0 = y;
        g->x1 = x + gw;
        g->y1 = y + gh;
        g->xoff = (float)x0;
        g->yoff = (float)y0;
        x += gw + 2;
        if (gh + 2 > row_h) row_h = gh + 2;
        if (cp == 32) {
            g->ok = 1;
            g->x0 = g->x1 = x;
            g->y0 = g->y1 = y;
        }
    }
    free(gray);
    g_ready = 1;
    return 1;
}

void bf_win_font_shutdown(void) {
    free(g_ttf);
    free(g_atlas);
    g_ttf = NULL;
    g_atlas = NULL;
    g_ttf_n = 0;
    g_ready = 0;
    memset(g_glyphs, 0, sizeof(g_glyphs));
}

int bf_win_font_ready(void) { return g_ready; }
int bf_win_font_atlas_w(void) { return BF_FONT_ATLAS; }
int bf_win_font_atlas_h(void) { return BF_FONT_ATLAS; }
const uint8_t *bf_win_font_atlas_rgba(void) { return g_atlas; }

int bf_win_font_glyph(uint32_t cp, float scale,
                      float *xoff, float *yoff, float *w, float *h,
                      float *advance, float *u0, float *v0, float *u1, float *v1) {
    const BfGlyph *g;
    float s;
    int idx;
    if (!g_ready) return 0;
    if (cp < BF_FONT_FIRST || cp > BF_FONT_LAST) cp = '?';
    idx = (int)cp - BF_FONT_FIRST;
    g = &g_glyphs[idx];
    if (!g->ok) {
        cp = '?';
        g = &g_glyphs['?' - BF_FONT_FIRST];
        if (!g->ok) return 0;
    }
    s = (scale < 0.4f ? 0.4f : scale) * (13.0f / (float)BF_FONT_PX);
    if (xoff) *xoff = g->xoff * s;
    if (yoff) *yoff = g->yoff * s;
    if (w) *w = (float)(g->x1 - g->x0) * s;
    if (h) *h = (float)(g->y1 - g->y0) * s;
    if (advance) *advance = g->advance * s;
    if (u0) *u0 = (float)g->x0 / (float)BF_FONT_ATLAS;
    if (v0) *v0 = (float)g->y0 / (float)BF_FONT_ATLAS;
    if (u1) *u1 = (float)g->x1 / (float)BF_FONT_ATLAS;
    if (v1) *v1 = (float)g->y1 / (float)BF_FONT_ATLAS;
    return 1;
}

float bf_win_font_width(const char *utf8, float scale) {
    float w = 0.0f;
    const char *p = utf8 ? utf8 : "";
    /* Décodage UTF-8 minimal, aligné sur le HUD. */
    while (*p) {
        uint32_t cp;
        unsigned char c = (unsigned char)*p;
        float adv = 0.0f;
        if (c < 0x80) {
            cp = c;
            p++;
        } else if ((c & 0xE0) == 0xC0 && (p[1] & 0xC0) == 0x80) {
            cp = ((uint32_t)(c & 0x1F) << 6) | (uint32_t)(p[1] & 0x3F);
            p += 2;
        } else if ((c & 0xF0) == 0xE0 && (p[1] & 0xC0) == 0x80 && (p[2] & 0xC0) == 0x80) {
            cp = ((uint32_t)(c & 0x0F) << 12) | ((uint32_t)(p[1] & 0x3F) << 6) | (uint32_t)(p[2] & 0x3F);
            p += 3;
        } else {
            cp = '?';
            p++;
        }
        if (!bf_win_font_glyph(cp, scale, NULL, NULL, NULL, NULL, &adv, NULL, NULL, NULL, NULL))
            adv = 8.0f * scale;
        w += adv;
    }
    return w;
}

float bf_win_font_ascent(float scale) {
    float s = (scale < 0.4f ? 0.4f : scale) * (13.0f / (float)BF_FONT_PX);
    return g_ascent * s;
}
