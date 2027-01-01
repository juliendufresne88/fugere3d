/* Look Mac partagé : PixelFont 5×7, briques 11 u, libellés titre, logo 2D, immeubles. */
#include "blocfugeur.h"
#include "bf_hud_look.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

typedef struct BfPixelGlyph {
    const char *key;
    uint8_t rows[7];
} BfPixelGlyph;

/* Table PixelFont 5x7 extraite de macos/Sources/BlocFugeur3D/PixelFont.swift.
   bit 4 = colonne de gauche. Ne pas éditer à la main. */
static const BfPixelGlyph kPixelGlyphs[] = {
    {"A", {0x0E, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11}},
    {"B", {0x1E, 0x11, 0x11, 0x1E, 0x11, 0x11, 0x1E}},
    {"C", {0x0F, 0x10, 0x10, 0x10, 0x10, 0x10, 0x0F}},
    {"D", {0x1E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x1E}},
    {"E", {0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x1F}},
    {"F", {0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x10}},
    {"G", {0x0E, 0x11, 0x10, 0x17, 0x11, 0x11, 0x0F}},
    {"H", {0x11, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11}},
    {"I", {0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x1F}},
    {"J", {0x07, 0x02, 0x02, 0x02, 0x12, 0x12, 0x0C}},
    {"K", {0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11}},
    {"L", {0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1F}},
    {"M", {0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11}},
    {"N", {0x11, 0x19, 0x15, 0x13, 0x11, 0x11, 0x11}},
    {"O", {0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E}},
    {"P", {0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10, 0x10}},
    {"Q", {0x0E, 0x11, 0x11, 0x11, 0x15, 0x12, 0x0D}},
    {"R", {0x1E, 0x11, 0x11, 0x1E, 0x14, 0x12, 0x11}},
    {"S", {0x0F, 0x10, 0x10, 0x0E, 0x01, 0x01, 0x1E}},
    {"T", {0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04}},
    {"U", {0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E}},
    {"V", {0x11, 0x11, 0x11, 0x11, 0x11, 0x0A, 0x04}},
    {"W", {0x11, 0x11, 0x11, 0x15, 0x15, 0x15, 0x0A}},
    {"X", {0x11, 0x11, 0x0A, 0x04, 0x0A, 0x11, 0x11}},
    {"Y", {0x11, 0x11, 0x0A, 0x04, 0x04, 0x04, 0x04}},
    {"Z", {0x1F, 0x01, 0x02, 0x04, 0x08, 0x10, 0x1F}},
    {"a", {0x00, 0x00, 0x0E, 0x01, 0x0F, 0x11, 0x0F}},
    {"b", {0x10, 0x10, 0x1E, 0x11, 0x11, 0x11, 0x1E}},
    {"c", {0x00, 0x00, 0x0F, 0x10, 0x10, 0x10, 0x0F}},
    {"d", {0x01, 0x01, 0x0F, 0x11, 0x11, 0x11, 0x0F}},
    {"e", {0x00, 0x00, 0x0E, 0x11, 0x1F, 0x10, 0x0E}},
    {"f", {0x06, 0x09, 0x08, 0x1C, 0x08, 0x08, 0x08}},
    {"g", {0x00, 0x0F, 0x11, 0x11, 0x0F, 0x01, 0x0E}},
    {"h", {0x10, 0x10, 0x1E, 0x11, 0x11, 0x11, 0x11}},
    {"i", {0x04, 0x00, 0x0C, 0x04, 0x04, 0x04, 0x0E}},
    {"j", {0x02, 0x00, 0x06, 0x02, 0x02, 0x12, 0x0C}},
    {"k", {0x10, 0x10, 0x12, 0x14, 0x18, 0x14, 0x12}},
    {"l", {0x0C, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E}},
    {"m", {0x00, 0x00, 0x1A, 0x15, 0x15, 0x11, 0x11}},
    {"n", {0x00, 0x00, 0x1E, 0x11, 0x11, 0x11, 0x11}},
    {"o", {0x00, 0x00, 0x0E, 0x11, 0x11, 0x11, 0x0E}},
    {"p", {0x00, 0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10}},
    {"q", {0x00, 0x0F, 0x11, 0x11, 0x0F, 0x01, 0x01}},
    {"r", {0x00, 0x00, 0x16, 0x18, 0x10, 0x10, 0x10}},
    {"s", {0x00, 0x00, 0x0F, 0x10, 0x0E, 0x01, 0x1E}},
    {"t", {0x04, 0x04, 0x1F, 0x04, 0x04, 0x05, 0x02}},
    {"u", {0x00, 0x00, 0x11, 0x11, 0x11, 0x13, 0x0D}},
    {"v", {0x00, 0x00, 0x11, 0x11, 0x11, 0x0A, 0x04}},
    {"w", {0x00, 0x00, 0x11, 0x11, 0x15, 0x15, 0x0A}},
    {"x", {0x00, 0x00, 0x11, 0x0A, 0x04, 0x0A, 0x11}},
    {"y", {0x00, 0x11, 0x11, 0x0F, 0x01, 0x01, 0x0E}},
    {"z", {0x00, 0x00, 0x1F, 0x02, 0x04, 0x08, 0x1F}},
    {"0", {0x0E, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0E}},
    {"1", {0x04, 0x0C, 0x04, 0x04, 0x04, 0x04, 0x0E}},
    {"2", {0x0E, 0x11, 0x01, 0x06, 0x08, 0x10, 0x1F}},
    {"3", {0x1E, 0x01, 0x01, 0x0E, 0x01, 0x01, 0x1E}},
    {"4", {0x02, 0x06, 0x0A, 0x12, 0x1F, 0x02, 0x02}},
    {"5", {0x1F, 0x10, 0x1E, 0x01, 0x01, 0x11, 0x0E}},
    {"6", {0x06, 0x08, 0x10, 0x1E, 0x11, 0x11, 0x0E}},
    {"7", {0x1F, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08}},
    {"8", {0x0E, 0x11, 0x11, 0x0E, 0x11, 0x11, 0x0E}},
    {"9", {0x0E, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C}},
    {".", {0x00, 0x00, 0x00, 0x00, 0x00, 0x0C, 0x0C}},
    {",", {0x00, 0x00, 0x00, 0x00, 0x06, 0x02, 0x04}},
    {"!", {0x04, 0x04, 0x04, 0x04, 0x04, 0x00, 0x04}},
    {"?", {0x0E, 0x11, 0x01, 0x02, 0x04, 0x00, 0x04}},
    {"'", {0x04, 0x04, 0x08, 0x00, 0x00, 0x00, 0x00}},
    {":", {0x00, 0x0C, 0x0C, 0x00, 0x0C, 0x0C, 0x00}},
    {";", {0x00, 0x06, 0x06, 0x00, 0x06, 0x02, 0x04}},
    {"-", {0x00, 0x00, 0x00, 0x1F, 0x00, 0x00, 0x00}},
    {"(", {0x02, 0x04, 0x08, 0x08, 0x08, 0x04, 0x02}},
    {")", {0x08, 0x04, 0x02, 0x02, 0x02, 0x04, 0x08}},
    {"/", {0x01, 0x02, 0x02, 0x04, 0x08, 0x08, 0x10}},
    {"+", {0x00, 0x04, 0x04, 0x1F, 0x04, 0x04, 0x00}},
    {"=", {0x00, 0x00, 0x1F, 0x00, 0x1F, 0x00, 0x00}},
    {"*", {0x00, 0x15, 0x0E, 0x04, 0x0E, 0x15, 0x00}},
    {"#", {0x0A, 0x0A, 0x1F, 0x0A, 0x1F, 0x0A, 0x0A}},
    {"%", {0x19, 0x1A, 0x02, 0x04, 0x08, 0x0B, 0x13}},
    {"&", {0x0C, 0x12, 0x14, 0x08, 0x15, 0x12, 0x0D}},
    {"_", {0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1F}},
    {"\"", {0x0A, 0x0A, 0x14, 0x00, 0x00, 0x00, 0x00}},
    {"<", {0x02, 0x04, 0x08, 0x10, 0x08, 0x04, 0x02}},
    {">", {0x08, 0x04, 0x02, 0x01, 0x02, 0x04, 0x08}},
    {"[", {0x0E, 0x08, 0x08, 0x08, 0x08, 0x08, 0x0E}},
    {"]", {0x0E, 0x02, 0x02, 0x02, 0x02, 0x02, 0x0E}},
    {"@", {0x0E, 0x11, 0x17, 0x15, 0x17, 0x10, 0x0E}},
    {"\\", {0x10, 0x08, 0x08, 0x04, 0x02, 0x02, 0x01}},
    {".acute", {0x02, 0x04, 0x08, 0x00, 0x00, 0x00, 0x00}},
    {".grave", {0x08, 0x04, 0x02, 0x00, 0x00, 0x00, 0x00}},
    {".circ", {0x04, 0x0A, 0x11, 0x00, 0x00, 0x00, 0x00}},
    {".dieres", {0x0A, 0x00, 0x0A, 0x00, 0x00, 0x00, 0x00}},
    {".tilde", {0x00, 0x0A, 0x15, 0x00, 0x00, 0x00, 0x00}},
    {".cedilla", {0x00, 0x00, 0x00, 0x00, 0x04, 0x02, 0x0C}},
    {".doti", {0x00, 0x00, 0x0C, 0x04, 0x04, 0x04, 0x0E}},
    {".dotj", {0x00, 0x00, 0x06, 0x02, 0x02, 0x12, 0x0C}},
    {".oe", {0x00, 0x00, 0x0E, 0x15, 0x1F, 0x10, 0x0E}},
    {".OE", {0x0E, 0x11, 0x15, 0x1F, 0x14, 0x11, 0x0E}},
    {".laquo", {0x09, 0x12, 0x04, 0x12, 0x09, 0x00, 0x00}},
    {".raquo", {0x12, 0x09, 0x04, 0x09, 0x12, 0x00, 0x00}},
    {".ellip", {0x00, 0x00, 0x00, 0x00, 0x00, 0x15, 0x00}},
    {".dot", {0x00, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00}},
    {".copy", {0x0E, 0x11, 0x17, 0x14, 0x17, 0x11, 0x0E}},
};


enum { ACC_NONE = 0, ACC_ACUTE, ACC_GRAVE, ACC_CIRC, ACC_DIERES, ACC_TILDE, ACC_CEDILLA };

typedef struct Piece {
    const char *key;
    int accent;
    int dotless;
} Piece;

static const uint8_t *glyph_rows(const char *key) {
    int i, n = (int)(sizeof(kPixelGlyphs) / sizeof(kPixelGlyphs[0]));
    if (!key || !key[0]) return NULL;
    for (i = 0; i < n; i++)
        if (strcmp(kPixelGlyphs[i].key, key) == 0) return kPixelGlyphs[i].rows;
    return NULL;
}

static Piece piece_for(uint32_t v) {
    Piece p;
    p.key = "?";
    p.accent = ACC_NONE;
    p.dotless = 0;
    switch (v) {
    case 32: p.key = ""; return p;
    case 10: case 13: p.key = "\n"; return p;
    case 0x0153: p.key = ".oe"; return p;
    case 0x0152: p.key = ".OE"; return p;
    case 0x00AB: p.key = ".laquo"; return p;
    case 0x00BB: p.key = ".raquo"; return p;
    case 0x2026: p.key = ".ellip"; return p;
    case 0x00B7: case 0x2022: p.key = ".dot"; return p;
    case 0x00A9: p.key = ".copy"; return p;
    case 0x2019: case 0x2018: p.key = "'"; return p;
    case 0x201C: case 0x201D: p.key = "\""; return p;
    case 0x2013: case 0x2014: p.key = "-"; return p;
    case 0x00A0: p.key = ""; return p;
    case 0x00E9: p.accent = ACC_ACUTE; p.key = "e"; break;
    case 0x00E8: p.accent = ACC_GRAVE; p.key = "e"; break;
    case 0x00EA: p.accent = ACC_CIRC; p.key = "e"; break;
    case 0x00EB: p.accent = ACC_DIERES; p.key = "e"; break;
    case 0x00E0: p.accent = ACC_GRAVE; p.key = "a"; break;
    case 0x00E2: p.accent = ACC_CIRC; p.key = "a"; break;
    case 0x00E4: p.accent = ACC_DIERES; p.key = "a"; break;
    case 0x00F9: p.accent = ACC_GRAVE; p.key = "u"; break;
    case 0x00FB: p.accent = ACC_CIRC; p.key = "u"; break;
    case 0x00FC: p.accent = ACC_DIERES; p.key = "u"; break;
    case 0x00F4: p.accent = ACC_CIRC; p.key = "o"; break;
    case 0x00F6: p.accent = ACC_DIERES; p.key = "o"; break;
    case 0x00EE: p.accent = ACC_CIRC; p.key = "i"; break;
    case 0x00EF: p.accent = ACC_DIERES; p.key = "i"; break;
    case 0x00EC: p.accent = ACC_GRAVE; p.key = "i"; break;
    case 0x00ED: p.accent = ACC_ACUTE; p.key = "i"; break;
    case 0x00E7: p.accent = ACC_CEDILLA; p.key = "c"; break;
    case 0x00C9: p.accent = ACC_ACUTE; p.key = "E"; break;
    case 0x00C8: p.accent = ACC_GRAVE; p.key = "E"; break;
    case 0x00CA: p.accent = ACC_CIRC; p.key = "E"; break;
    case 0x00CB: p.accent = ACC_DIERES; p.key = "E"; break;
    case 0x00C0: p.accent = ACC_GRAVE; p.key = "A"; break;
    case 0x00C2: p.accent = ACC_CIRC; p.key = "A"; break;
    case 0x00C4: p.accent = ACC_DIERES; p.key = "A"; break;
    case 0x00C7: p.accent = ACC_CEDILLA; p.key = "C"; break;
    case 0x00D4: p.accent = ACC_CIRC; p.key = "O"; break;
    case 0x00D6: p.accent = ACC_DIERES; p.key = "O"; break;
    case 0x00D9: p.accent = ACC_GRAVE; p.key = "U"; break;
    case 0x00DB: p.accent = ACC_CIRC; p.key = "U"; break;
    case 0x00DC: p.accent = ACC_DIERES; p.key = "U"; break;
    case 0x00CE: p.accent = ACC_CIRC; p.key = "I"; break;
    case 0x00CF: p.accent = ACC_DIERES; p.key = "I"; break;
    case 0x00C1: p.accent = ACC_ACUTE; p.key = "A"; break;
    case 0x00D1: p.accent = ACC_TILDE; p.key = "N"; break;
    case 0x00F1: p.accent = ACC_TILDE; p.key = "n"; break;
    case 0x00FF: p.accent = ACC_DIERES; p.key = "y"; break;
    default: {
        static char one[2];
        if (v >= 32 && v < 127) {
            one[0] = (char)v;
            one[1] = 0;
            p.key = one;
        }
        break;
    }
    }
    if (p.accent != ACC_NONE && (strcmp(p.key, "i") == 0 || strcmp(p.key, "j") == 0))
        p.dotless = 1;
    if (p.key[0] && !glyph_rows(p.key) && p.key[0] != '\n')
        p.key = "?";
    return p;
}

static const char *accent_key(int a) {
    switch (a) {
    case ACC_ACUTE: return ".acute";
    case ACC_GRAVE: return ".grave";
    case ACC_CIRC: return ".circ";
    case ACC_DIERES: return ".dieres";
    case ACC_TILDE: return ".tilde";
    case ACC_CEDILLA: return ".cedilla";
    default: return "";
    }
}

int bf_pixel_has_accent(uint32_t cp) {
    return piece_for(cp).accent != ACC_NONE;
}

float bf_pixel_scale(float points, float u) {
    if (u < 0.4f) u = 0.4f;
    if (points < 1.0f) points = 1.0f;
    return points * u / (float)BF_PIXEL_ROWS;
}

static int utf8_len(const char *s) {
    int n = 0;
    if (!s) return 0;
    while (*s) {
        bf_utf8_next(&s);
        n++;
    }
    return n;
}

float bf_pixel_width(const char *s, float scale) {
    if (scale < 0.4f) scale = 0.4f;
    return (float)utf8_len(s) * (float)BF_PIXEL_ADVANCE * scale;
}

static void emit_bits(const uint8_t *rows, float x, float y, float scale,
                      float r, float g, float b, BfLookQuadFn emit, void *ctx) {
    int row, col;
    if (!rows || !emit) return;
    for (row = 0; row < BF_PIXEL_ROWS; row++) {
        col = 0;
        while (col < BF_PIXEL_COLS) {
            int run;
            if ((rows[row] & (uint8_t)(1u << (4 - col))) == 0) {
                col++;
                continue;
            }
            run = 1;
            while (col + run < BF_PIXEL_COLS &&
                   (rows[row] & (uint8_t)(1u << (4 - (col + run)))))
                run++;
            emit(ctx, x + (float)col * scale, y + (float)row * scale,
                 (float)run * scale, scale, r, g, b, 1.0f);
            col += run;
        }
    }
}

void bf_pixel_draw(const char *s, float x, float y, float scale, float maxw, int center,
                   float r, float g, float b, BfLookQuadFn emit, void *ctx) {
    const char *p;
    float tw, cx;
    if (!s) s = "";
    if (!emit) return;
    if (scale < 0.4f) scale = 0.4f;
    tw = bf_pixel_width(s, scale);
    if (maxw > 4.0f && tw > maxw && tw > 1.0f) {
        scale *= maxw / tw;
        if (scale < 0.45f) scale = 0.45f;
        tw = bf_pixel_width(s, scale);
    }
    cx = x;
    if (center && maxw > 1.0f) cx = x + (maxw - tw) * 0.5f;
    p = s;
    while (*p) {
        uint32_t cp = bf_utf8_next(&p);
        Piece pc;
        const char *key;
        const uint8_t *rows;
        if (!cp) break;
        pc = piece_for(cp);
        if (!pc.key[0] || pc.key[0] == '\n') {
            cx += (float)BF_PIXEL_ADVANCE * scale;
            continue;
        }
        key = pc.key;
        if (pc.dotless) key = (pc.key[0] == 'i') ? ".doti" : ".dotj";
        rows = glyph_rows(key);
        if (rows) emit_bits(rows, cx, y + 3.0f * scale, scale, r, g, b, emit, ctx);
        if (pc.accent != ACC_NONE) {
            const uint8_t *ar = glyph_rows(accent_key(pc.accent));
            if (ar) {
                float ay = (pc.accent == ACC_CEDILLA) ? (y + 8.0f * scale) : y;
                emit_bits(ar, cx, ay, scale, r, g, b, emit, ctx);
            }
        }
        cx += (float)BF_PIXEL_ADVANCE * scale;
    }
}

static void hex3(unsigned hex, float o[3]) {
    o[0] = (float)((hex >> 16) & 255) / 255.0f;
    o[1] = (float)((hex >> 8) & 255) / 255.0f;
    o[2] = (float)(hex & 255) / 255.0f;
}

void bf_ui_cycle_palette(int level, BfUiPalette *out) {
    static const unsigned bg[] = {0x0E1428,0x1A1028,0x07140F,0x160E22,0x1A100A,0x07141C,0x1A0A0E,0x101408,0x0C0C14,0x1A0E18};
    static const unsigned brick[] = {0xD86A4E,0xE8833A,0x3F9A62,0xA15CFF,0xE08A32,0x3AA4C8,0xE23B4A,0x8AAA38,0x7A7E98,0xFF5F9A};
    static const unsigned light[] = {0xF0B09A,0xFFC49A,0xA8E0B8,0xE0C2FF,0xFFD0A0,0xB8ECFF,0xFFB0A8,0xD8F090,0xC8CCE0,0xFFC0DC};
    static const unsigned mortar[] = {0x2A140F,0x2C140C,0x0C1C12,0x1A1024,0x241408,0x0A1820,0x24080C,0x141A08,0x101018,0x240814};
    static const unsigned well[] = {0x070A14,0x100816,0x04100C,0x0C0814,0x100A06,0x040C12,0x100408,0x080C04,0x08080E,0x100810};
    static const unsigned frame[] = {0xF4E7C8,0xF8DCC4,0xE5F2D4,0xF3E0FF,0xF6E4C4,0xD8F4F8,0xFFD8CE,0xEAF2C8,0xE0E4F0,0xFFE0F0};
    static const unsigned text[] = {0xF6F1E2,0xFFF4E8,0xF3FFE8,0xF8F0FF,0xFFF6E6,0xF0FBFF,0xFFF0EC,0xF8FFE6,0xF4F6FF,0xFFF0F8};
    static const unsigned accent[] = {0x5DFFB0,0xFFD15A,0xD6FF4A,0xFF6BC8,0xFFE08A,0x7AF0FF,0xFFB15A,0xE6FF6A,0xF2F4FF,0x7AF0FF};
    static const unsigned panel[] = {0x12182C,0x221432,0x0C1C14,0x1A1230,0x24160E,0x0C1A26,0x240C12,0x141C0C,0x12141E,0x24101C};
    int i;
    if (!out) return;
    if (level < 0) level = 0;
    i = (level / 10) % 10;
    hex3(bg[i], out->bg);
    hex3(panel[i], out->panel);
    hex3(brick[i], out->brick);
    hex3(light[i], out->brick_light);
    hex3(mortar[i], out->mortar);
    hex3(well[i], out->well);
    hex3(frame[i], out->frame);
    hex3(text[i], out->text);
    hex3(accent[i], out->accent);
}

const char *bf_ui_start_level_label(void) { return "NIVEAU DE DÉPART"; }

static void tune_pretty(int index, char *buf, int cap) {
    const char *folder;
    if (!buf || cap < 2) return;
    buf[0] = 0;
    if (index < 0) {
        snprintf(buf, (size_t)cap, "--");
        return;
    }
    folder = bf_music_tune_folder(bf_music_loop_tune(index));
    if (!folder) {
        snprintf(buf, (size_t)cap, "--");
        return;
    }
    if (strcmp(folder, "korobeiniki") == 0) snprintf(buf, (size_t)cap, "Korobeiniki");
    else if (strcmp(folder, "fee-dragee") == 0) snprintf(buf, (size_t)cap, "Fée Dragée");
    else snprintf(buf, (size_t)cap, "%s", folder[0] ? folder : "--");
}

void bf_title_style_label(const BfGame *g, const BfView *v, char *buf, int cap) {
    int st;
    const char *sn;
    char style[64], tune[32];
    if (!buf || cap < 2) return;
    buf[0] = 0;
    if (!v) {
        snprintf(buf, (size_t)cap, "STYLE :");
        return;
    }
    st = v->music_playing;
    if (st < 0 || st > 23) st = v->music_style;
    sn = bf_music_style_name(st);
    if (!sn || !sn[0]) sn = "—";
    if (v->music_style == BF_MUSIC_STYLE_RANDOM)
        snprintf(style, sizeof(style), "Aléatoire (%s)", sn);
    else
        snprintf(style, sizeof(style), "%s", sn);
    {
        /* Mac Hud.swift:121-124 et :824 : tunePretty(bf_music_file_index).
           Index -1 → « -- ». Dès qu'un fichier est chargé, le vrai nom. */
        int idx = g ? bf_music_file_index(g) : -1;
        tune_pretty(idx, tune, (int)sizeof(tune));
    }
    snprintf(buf, (size_t)cap, "STYLE :  %s  %s", style, tune);
}

static void paint_sand_brick(float hx, float hy, float bw, float bh,
                             const BfUiPalette *pal, int alt,
                             BfLookQuadFn emit, void *ctx) {
    float sand[3] = {0.84f, 0.22f, 0.14f};
    float c[3], hi[3], lo[3], face[3], light[3];
    float x = hx - bw * 0.5f, y = hy - bh * 0.5f;
    float bev, k = alt ? 1.0f : 0.86f;
    int i;
    if (!pal || !emit || bw < 1.0f || bh < 1.0f) return;
    for (i = 0; i < 3; i++) {
        face[i] = pal->brick[i];
        light[i] = pal->brick_light[i];
        c[i] = (sand[i] * 0.70f + face[i] * 0.30f) * k;
        hi[i] = sand[i] * 0.40f + light[i] * 0.60f;
        lo[i] = c[i] * 0.50f;
        if (hi[i] > 1.0f) hi[i] = 1.0f;
    }
    bev = bw < bh ? bw : bh;
    bev *= 0.22f;
    if (bev < 1.4f) bev = 1.4f;
    emit(ctx, x + 1.2f, y + 1.6f, bw, bh, c[0] * 0.35f, c[1] * 0.35f, c[2] * 0.35f, 0.55f);
    emit(ctx, x, y, bw, bh, c[0] * 0.62f, c[1] * 0.62f, c[2] * 0.62f, 1.0f);
    emit(ctx, x, y, bw - bev, bev, hi[0] * 1.15f > 1.0f ? 1.0f : hi[0] * 1.15f,
         hi[1] * 1.15f > 1.0f ? 1.0f : hi[1] * 1.15f,
         hi[2] * 1.15f > 1.0f ? 1.0f : hi[2] * 1.15f, 1.0f);
    emit(ctx, x, y + bev, bev, bh - 2.0f * bev, c[0] * 1.08f, c[1] * 1.08f, c[2] * 1.08f, 1.0f);
    emit(ctx, x + bev, y + bev, bw - 2.0f * bev, bh - 2.0f * bev, c[0], c[1], c[2], 1.0f);
    emit(ctx, x + bw - bev, y + bev, bev, bh - bev, lo[0], lo[1], lo[2], 1.0f);
    emit(ctx, x + bev, y + bh - bev, bw - bev, bev, lo[0] * 0.9f, lo[1] * 0.9f, lo[2] * 0.9f, 1.0f);
}

void bf_brick_frame_draw(float x, float y, float w, float h, float thick,
                         const BfUiPalette *pal, BfLookQuadFn emit, void *ctx) {
    float t, br, th, px, py;
    int alt;
    if (!emit || w < 4.0f || h < 4.0f) return;
    t = thick < 7.0f ? 7.0f : thick;
    br = t * 1.55f;
    if (br < 12.0f) br = 12.0f;
    th = t;
    if (th < 7.0f) th = 7.0f;
    if (th > (w < h ? w : h) * 0.42f) th = (w < h ? w : h) * 0.42f;
    alt = 0;
    px = x;
    while (px < x + w - 0.5f) {
        float bw = br - 1.4f;
        if (bw > x + w - px) bw = x + w - px;
        if (bw < 3.0f) break;
        paint_sand_brick(px + bw * 0.5f, y + th * 0.5f, bw, th, pal, alt, emit, ctx);
        paint_sand_brick(px + bw * 0.5f, y + h - th * 0.5f, bw, th, pal, !alt, emit, ctx);
        px += br;
        alt = !alt;
    }
    alt = 1;
    py = y + th;
    while (py < y + h - th - 0.5f) {
        float bh = br - 1.4f;
        if (bh > y + h - th - py) bh = y + h - th - py;
        if (bh < 3.0f) break;
        paint_sand_brick(x + th * 0.5f, py + bh * 0.5f, th, bh, pal, alt, emit, ctx);
        paint_sand_brick(x + w - th * 0.5f, py + bh * 0.5f, th, bh, pal, !alt, emit, ctx);
        py += br;
        alt = !alt;
    }
}

void bf_title_art_draw(float t, float x, float y, float w, float h,
                       float accent_r, float accent_g, float accent_b,
                       BfLookQuadFn emit, void *ctx) {
    static BfArtRect art[BF_TITLE_ART_MAX];
    float aw = 0, ah = 0, k, ox, oy;
    int n, i;
    if (!emit || w < 2.0f || h < 2.0f) return;
    bf_title_art_size(&aw, &ah);
    if (aw <= 0.0f || ah <= 0.0f) return;
    n = bf_title_art(t, art, BF_TITLE_ART_MAX);
    k = w / aw;
    if (ah * k > h) k = h / ah;
    ox = x + (w - aw * k) * 0.5f;
    oy = y + (h - ah * k) * 0.5f;
    for (i = 0; i < n; i++) {
        float rr = art[i].r, gg = art[i].g, bb = art[i].b;
        if (art[i].tint == BF_ART_TINT_ACCENT) {
            rr = accent_r; gg = accent_g; bb = accent_b;
        }
        emit(ctx, ox + art[i].x * k, oy + art[i].y * k, art[i].w * k, art[i].h * k,
             rr, gg, bb, art[i].a);
    }
}

static float apt_hash(int s) {
    unsigned x = (unsigned)s * 747796405u + 2891336453u;
    x = ((x >> ((x >> 28) + 4u)) ^ x) * 277803737u;
    x = (x >> 22) ^ x;
    return (float)(x & 0xFFFFFFu) / 16777215.0f;
}

static int g_apt_overflow;
static int g_apt_overflow_said;

int bf_menu_apartment_overflow(void) { return g_apt_overflow; }

void bf_menu_apartment_overflow_reset(void) {
    g_apt_overflow = 0;
    g_apt_overflow_said = 0;
}

static int push_box(BfMenuBox *out, int cap, int n, float x, float y, float z,
                    float rx, float ry, float rz, float sx, float sy, float sz,
                    float r, float g, float b) {
    BfMenuBox *o;
    if (!out) return n;
    if (n >= cap) {
        g_apt_overflow++;
        if (!g_apt_overflow_said) {
            g_apt_overflow_said = 1;
            fprintf(stderr, "bf_menu_apartments: tampon plein (%d), boîte perdue\n", cap);
        }
        assert(n < cap);
        return n;
    }
    o = &out[n];
    o->x = x; o->y = y; o->z = z;
    o->rx = rx; o->ry = ry; o->rz = rz;
    o->sx = sx; o->sy = sy; o->sz = sz;
    o->r = r; o->g = g; o->b = b;
    return n + 1;
}

int bf_menu_apartments(float t, float W, float H, BfMenuBox *out, int cap) {
    static const float wall[8][3] = {
        {0.52f, 0.18f, 0.12f}, {0.58f, 0.25f, 0.16f}, {0.40f, 0.12f, 0.09f}, {0.54f, 0.21f, 0.10f},
        {0.46f, 0.20f, 0.14f}, {0.56f, 0.25f, 0.21f}, {0.48f, 0.10f, 0.08f}, {0.42f, 0.17f, 0.12f}
    };
    int i, n = 0, count = 7;
    float travel = 42.0f;
    (void)W;
    (void)H;
    if (!out || cap <= 0) return 0;
    if (!(t == t) || t < 0.0f) t = 0.0f;
    for (i = 0; i < count; i++) {
        float period = travel / (1.6f + 0.7f * apt_hash(i * 19 + 3));
        float u = t / period + (float)i * 0.17f;
        float frac = u - floorf(u);
        int gen = (int)floorf(u);
        int seed = (i + 1) * 97 + gen * 131 + 11;
        int pal = (int)(apt_hash(seed) * 7.99f);
        int floors = 4 + (int)(apt_hash(seed + 5) * 3.99f);
        float side = (i % 2 == 0) ? -1.0f : 1.0f;
        float px = side * (11.5f + apt_hash(seed + 3) * 6.5f);
        float pz = -16.0f - apt_hash(seed + 7) * 10.0f;
        float py = 22.0f - frac * travel;
        float scale = 0.90f + apt_hash(seed + 21) * 0.40f;
        float fw = 2.4f * scale * 1.6f;
        float fd = 2.4f * scale * 0.85f;
        float floorH = 1.10f * scale;
        float plinthH = 0.55f * scale;
        float yaw = (apt_hash(seed + 29) - 0.5f) * 0.45f;
        float tilt = sinf(t * 0.5f + (float)i * 2.1f) * 0.06f;
        float wr = wall[pal][0], wg = wall[pal][1], wb = wall[pal][2];
        int f, w, nWin = 3 + (int)(apt_hash(seed + 11) * 2.99f);
        n = push_box(out, cap, n, px, py + plinthH * 0.5f, pz, tilt, yaw, 0,
                     fw + 0.3f * scale, plinthH, fd + 0.3f * scale, 0.30f, 0.29f, 0.28f);
        for (f = 0; f < floors; f++) {
            float fy = py + plinthH + (float)f * floorH + floorH * 0.5f;
            float fv = 0.86f + 0.28f * apt_hash(seed + 300 + f);
            n = push_box(out, cap, n, px, fy, pz, tilt, yaw, 0, fw, floorH - 0.02f * scale, fd,
                         wr * fv, wg * fv, wb * fv);
            n = push_box(out, cap, n, px, fy + floorH * 0.5f, pz, tilt, yaw, 0,
                         fw + 0.12f * scale, 0.08f * scale, fd + 0.12f * scale, 0.50f, 0.48f, 0.45f);
            if (f > 0) {
                for (w = 0; w < nWin; w++) {
                    float wx = px + ((float)w - (float)(nWin - 1) * 0.5f) * (fw * 0.86f / (float)nWin);
                    int lit = apt_hash(seed + 200 + f * 7 + w) > 0.42f;
                    n = push_box(out, cap, n, wx, fy + floorH * 0.05f, pz + fd * 0.5f + 0.04f,
                                 tilt, yaw, 0, 0.34f * scale, 0.50f * scale, 0.06f * scale,
                                 lit ? 0.62f : 0.09f, lit ? 0.48f : 0.11f, lit ? 0.24f : 0.15f);
                }
            }
        }
        n = push_box(out, cap, n, px, py + plinthH + (float)floors * floorH + 0.08f * scale, pz,
                     tilt, yaw, 0, fw + 0.16f * scale, 0.16f * scale, fd + 0.16f * scale,
                     wr * 0.55f, wg * 0.50f, wb * 0.48f);
    }
    for (i = 0; i < 12; i++) {
        float a = t * 0.35f + (float)i * 0.7f;
        float x = sinf(a) * 13.0f + sinf(t * 0.73f) * 1.3f;
        float y = 3.5f + (float)(i % 6) * 2.8f + cosf(a * 0.8f) * 0.5f;
        float c0 = (i % 3 == 0) ? 0.62f : ((i % 3 == 1) ? 0.46f : 0.70f);
        float c1 = (i % 3 == 0) ? 0.22f : ((i % 3 == 1) ? 0.16f : 0.30f);
        float c2 = (i % 3 == 0) ? 0.15f : ((i % 3 == 1) ? 0.11f : 0.20f);
        n = push_box(out, cap, n, x, y, -9.0f, a, a * 0.4f, 0, 0.42f, 0.42f, 0.42f, c0, c1, c2);
    }
    return n;
}
