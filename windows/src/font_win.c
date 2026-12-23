/* Rastérisation GDI de Liberation Sans pour le HUD Windows. */
#include "font_win.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdio.h>
#include <string.h>

#define GLYPH_CAP 192

typedef struct Glyph {
    uint32_t cp;
    float u0, v0, u1, v1;
    float advance, bearing_x, bearing_y, gw, gh;
    int used;
} Glyph;

static unsigned char g_atlas[BF_WIN_FONT_ATLAS * BF_WIN_FONT_ATLAS * 4];
static Glyph g_glyphs[GLYPH_CAP];
static int g_glyph_n;
static int g_ready;
static int g_next_slot;
static HFONT g_font;
static HDC g_dc;
static wchar_t g_font_path[MAX_PATH];

static const uint32_t kExtra[] = {
    0xC0, 0xC2, 0xC7, 0xC8, 0xC9, 0xCA, 0xCB, 0xCE, 0xCF, 0xD4, 0xD9, 0xDB, 0xDC,
    0xE0, 0xE2, 0xE7, 0xE8, 0xE9, 0xEA, 0xEB, 0xEE, 0xEF, 0xF4, 0xF9, 0xFB, 0xFC,
    0x152, 0x153, 0xAB, 0xBB, 0x2013, 0x2014, 0x2019, 0x201C, 0x201D
};

static void atlas_white(void) {
    int x, y;
    memset(g_atlas, 0, sizeof(g_atlas));
    for (y = 0; y < 4; y++) {
        for (x = 0; x < 4; x++) {
            unsigned char *p = &g_atlas[(y * BF_WIN_FONT_ATLAS + x) * 4];
            p[0] = p[1] = p[2] = p[3] = 255;
        }
    }
}

static int find_font_file(wchar_t *out, int cap) {
    wchar_t exe[MAX_PATH];
    wchar_t *slash;
    DWORD n = GetModuleFileNameW(NULL, exe, MAX_PATH);
    if (n == 0 || n >= MAX_PATH) return 0;
    slash = wcsrchr(exe, L'\\');
    if (slash) slash[1] = 0;
    else exe[0] = 0;
    _snwprintf(out, (size_t)cap, L"%sLiberationSans-Regular.ttf", exe);
    out[cap - 1] = 0;
    if (GetFileAttributesW(out) != INVALID_FILE_ATTRIBUTES) return 1;
    _snwprintf(out, (size_t)cap, L"%sfonts\\LiberationSans-Regular.ttf", exe);
    out[cap - 1] = 0;
    if (GetFileAttributesW(out) != INVALID_FILE_ATTRIBUTES) return 1;
    return 0;
}

static Glyph *slot_for(uint32_t cp) {
    int i;
    for (i = 0; i < g_glyph_n; i++)
        if (g_glyphs[i].cp == cp) return &g_glyphs[i];
    return NULL;
}

static int raster_glyph(uint32_t cp) {
    GLYPHMETRICS gm;
    MAT2 mat;
    DWORD bytes;
    unsigned char *bits = NULL;
    Glyph *g;
    int col, row, x, y, stride;
    wchar_t ch;
    if (g_glyph_n >= GLYPH_CAP) return 0;
    if (g_next_slot >= (BF_WIN_FONT_ATLAS / BF_WIN_FONT_CELL) * (BF_WIN_FONT_ATLAS / BF_WIN_FONT_CELL))
        return 0;
    memset(&mat, 0, sizeof(mat));
    mat.eM11.value = 1;
    mat.eM22.value = 1;
    ch = (wchar_t)cp;
    bytes = GetGlyphOutlineW(g_dc, ch, GGO_GRAY8_BITMAP, &gm, 0, NULL, &mat);
    if (bytes == GDI_ERROR) return 0;
    if (bytes > 0) {
        bits = (unsigned char *)HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, bytes);
        if (!bits) return 0;
        if (GetGlyphOutlineW(g_dc, ch, GGO_GRAY8_BITMAP, &gm, bytes, bits, &mat) == GDI_ERROR) {
            HeapFree(GetProcessHeap(), 0, bits);
            return 0;
        }
    }
    col = g_next_slot % (BF_WIN_FONT_ATLAS / BF_WIN_FONT_CELL);
    row = g_next_slot / (BF_WIN_FONT_ATLAS / BF_WIN_FONT_CELL);
    g_next_slot++;
    stride = (int)((gm.gmBlackBoxX + 3u) & ~3u);
    if (bits) {
        for (y = 0; y < (int)gm.gmBlackBoxY && y < BF_WIN_FONT_CELL; y++) {
            for (x = 0; x < (int)gm.gmBlackBoxX && x < BF_WIN_FONT_CELL; x++) {
                unsigned v = bits[y * stride + x];
                unsigned a = v >= 64u ? 255u : (v * 255u) / 64u;
                int ax = col * BF_WIN_FONT_CELL + x;
                int ay = row * BF_WIN_FONT_CELL + y;
                unsigned char *p = &g_atlas[(ay * BF_WIN_FONT_ATLAS + ax) * 4];
                p[0] = p[1] = p[2] = 255;
                p[3] = (unsigned char)a;
            }
        }
        HeapFree(GetProcessHeap(), 0, bits);
    }
    g = &g_glyphs[g_glyph_n++];
    memset(g, 0, sizeof(*g));
    g->cp = cp;
    g->used = 1;
    g->u0 = (float)(col * BF_WIN_FONT_CELL) / (float)BF_WIN_FONT_ATLAS;
    g->v0 = (float)(row * BF_WIN_FONT_CELL) / (float)BF_WIN_FONT_ATLAS;
    g->u1 = (float)(col * BF_WIN_FONT_CELL + (int)gm.gmBlackBoxX) / (float)BF_WIN_FONT_ATLAS;
    g->v1 = (float)(row * BF_WIN_FONT_CELL + (int)gm.gmBlackBoxY) / (float)BF_WIN_FONT_ATLAS;
    g->advance = (float)gm.gmCellIncX;
    g->bearing_x = (float)gm.gmptGlyphOrigin.x;
    g->bearing_y = (float)gm.gmptGlyphOrigin.y;
    g->gw = (float)gm.gmBlackBoxX;
    g->gh = (float)gm.gmBlackBoxY;
    return 1;
}

int bf_win_font_init(void) {
    uint32_t cp;
    int i;
    if (g_ready) return 1;
    atlas_white();
    g_glyph_n = 0;
    g_next_slot = 1; /* case 0 réservée au blanc */
    if (!find_font_file(g_font_path, MAX_PATH)) return 0;
    if (!AddFontResourceExW(g_font_path, FR_PRIVATE, 0)) return 0;
    g_dc = CreateCompatibleDC(NULL);
    if (!g_dc) return 0;
    g_font = CreateFontW(-BF_WIN_FONT_CELL, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
                         DEFAULT_CHARSET, OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS,
                         ANTIALIASED_QUALITY, DEFAULT_PITCH | FF_SWISS, L"Liberation Sans");
    if (!g_font) return 0;
    SelectObject(g_dc, g_font);
    SetBkMode(g_dc, TRANSPARENT);
    SetTextColor(g_dc, RGB(255, 255, 255));
    for (cp = 32; cp < 127; cp++) raster_glyph(cp);
    for (i = 0; i < (int)(sizeof(kExtra) / sizeof(kExtra[0])); i++) raster_glyph(kExtra[i]);
    g_ready = g_glyph_n > 0;
    return g_ready;
}

void bf_win_font_shutdown(void) {
    if (g_font) {
        DeleteObject(g_font);
        g_font = NULL;
    }
    if (g_dc) {
        DeleteDC(g_dc);
        g_dc = NULL;
    }
    if (g_font_path[0]) {
        RemoveFontResourceExW(g_font_path, FR_PRIVATE, 0);
        g_font_path[0] = 0;
    }
    g_ready = 0;
}

int bf_win_font_ready(void) { return g_ready; }

const unsigned char *bf_win_font_pixels(void) { return g_atlas; }

void bf_win_font_white_uv(float *u, float *v) {
    float t = g_ready ? (1.5f / (float)BF_WIN_FONT_ATLAS) : 0.5f;
    if (u) *u = t;
    if (v) *v = t;
}

int bf_win_font_glyph(uint32_t cp, float *u0, float *v0, float *u1, float *v1,
                      float *advance, float *bearing_x, float *bearing_y,
                      float *gw, float *gh) {
    Glyph *g;
    if (!g_ready) return 0;
    g = slot_for(cp);
    if (!g) g = slot_for((uint32_t)'?');
    if (!g) return 0;
    if (u0) *u0 = g->u0;
    if (v0) *v0 = g->v0;
    if (u1) *u1 = g->u1;
    if (v1) *v1 = g->v1;
    if (advance) *advance = g->advance;
    if (bearing_x) *bearing_x = g->bearing_x;
    if (bearing_y) *bearing_y = g->bearing_y;
    if (gw) *gw = g->gw;
    if (gh) *gh = g->gh;
    return 1;
}
