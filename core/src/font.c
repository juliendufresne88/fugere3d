#include "blocfugeur.h"

#include <string.h>

static uint32_t canon(uint32_t cp) {
    if (cp >= 'a' && cp <= 'z') return cp - 32u;
    switch (cp) {
    case 0xE0: return 0xC0;
    case 0xE2: return 0xC2;
    case 0xE7: return 0xC7;
    case 0xE8: return 0xC8;
    case 0xE9: return 0xC9;
    case 0xEA: return 0xCA;
    case 0xEB: return 0xCB;
    case 0xEE: return 0xCE;
    case 0xEF: return 0xCF;
    case 0xF4: return 0xD4;
    case 0xF9: return 0xD9;
    case 0xFB: return 0xDB;
    case 0x153: return 0x152;
    default: return cp;
    }
}

static void clear_rows(uint8_t rows[8]) { memset(rows, 0, 8); }

static void put(uint8_t rows[8], const uint8_t src[8]) { memcpy(rows, src, 8); }

static void accent(uint8_t rows[8], int kind) {
    if (kind == 1) rows[0] = (uint8_t)(rows[0] | 0x38);       /* aigu */
    else if (kind == 2) rows[0] = (uint8_t)(rows[0] | 0x0E);  /* grave */
    else if (kind == 3) rows[0] = (uint8_t)(rows[0] | 0x1C);  /* circonflexe */
    else if (kind == 4) rows[0] = (uint8_t)(rows[0] | 0x22);  /* tréma */
}

/* bit 0 = colonne de gauche, rangée 0 = haut (réservée aux accents) */
static int base_glyph(uint32_t cp, uint8_t rows[8]) {
    static const uint8_t A[8] = {0, 0x1C, 0x22, 0x22, 0x3E, 0x22, 0x22, 0x22};
    static const uint8_t B[8] = {0, 0x1E, 0x22, 0x22, 0x1E, 0x22, 0x22, 0x1E};
    static const uint8_t C[8] = {0, 0x1C, 0x22, 0x02, 0x02, 0x02, 0x22, 0x1C};
    static const uint8_t D[8] = {0, 0x1E, 0x22, 0x22, 0x22, 0x22, 0x22, 0x1E};
    static const uint8_t E[8] = {0, 0x3E, 0x02, 0x02, 0x1E, 0x02, 0x02, 0x3E};
    static const uint8_t F[8] = {0, 0x3E, 0x02, 0x02, 0x1E, 0x02, 0x02, 0x02};
    static const uint8_t G[8] = {0, 0x1C, 0x22, 0x02, 0x3A, 0x22, 0x22, 0x1C};
    static const uint8_t H[8] = {0, 0x22, 0x22, 0x22, 0x3E, 0x22, 0x22, 0x22};
    static const uint8_t I[8] = {0, 0x1C, 0x08, 0x08, 0x08, 0x08, 0x08, 0x1C};
    static const uint8_t J[8] = {0, 0x20, 0x20, 0x20, 0x20, 0x22, 0x22, 0x1C};
    static const uint8_t K[8] = {0, 0x22, 0x12, 0x0A, 0x06, 0x0A, 0x12, 0x22};
    static const uint8_t L[8] = {0, 0x02, 0x02, 0x02, 0x02, 0x02, 0x02, 0x3E};
    static const uint8_t M[8] = {0, 0x22, 0x36, 0x2A, 0x22, 0x22, 0x22, 0x22};
    static const uint8_t N[8] = {0, 0x22, 0x26, 0x2A, 0x32, 0x22, 0x22, 0x22};
    static const uint8_t O[8] = {0, 0x1C, 0x22, 0x22, 0x22, 0x22, 0x22, 0x1C};
    static const uint8_t P[8] = {0, 0x1E, 0x22, 0x22, 0x1E, 0x02, 0x02, 0x02};
    static const uint8_t Q[8] = {0, 0x1C, 0x22, 0x22, 0x22, 0x2A, 0x12, 0x2C};
    static const uint8_t R[8] = {0, 0x1E, 0x22, 0x22, 0x1E, 0x0A, 0x12, 0x22};
    static const uint8_t S[8] = {0, 0x1C, 0x22, 0x02, 0x1C, 0x20, 0x22, 0x1C};
    static const uint8_t T[8] = {0, 0x3E, 0x08, 0x08, 0x08, 0x08, 0x08, 0x08};
    static const uint8_t U[8] = {0, 0x22, 0x22, 0x22, 0x22, 0x22, 0x22, 0x1C};
    static const uint8_t V[8] = {0, 0x22, 0x22, 0x22, 0x22, 0x14, 0x14, 0x08};
    static const uint8_t W[8] = {0, 0x22, 0x22, 0x22, 0x2A, 0x2A, 0x36, 0x22};
    static const uint8_t X[8] = {0, 0x22, 0x14, 0x08, 0x08, 0x14, 0x22, 0x22};
    static const uint8_t Y[8] = {0, 0x22, 0x22, 0x14, 0x08, 0x08, 0x08, 0x08};
    static const uint8_t Z[8] = {0, 0x3E, 0x20, 0x10, 0x08, 0x04, 0x02, 0x3E};
    static const uint8_t D0[8] = {0, 0x1C, 0x22, 0x26, 0x2A, 0x32, 0x22, 0x1C};
    static const uint8_t D1[8] = {0, 0x08, 0x0C, 0x08, 0x08, 0x08, 0x08, 0x1C};
    static const uint8_t D2[8] = {0, 0x1C, 0x22, 0x20, 0x18, 0x04, 0x02, 0x3E};
    static const uint8_t D3[8] = {0, 0x3E, 0x10, 0x08, 0x18, 0x20, 0x22, 0x1C};
    static const uint8_t D4[8] = {0, 0x10, 0x18, 0x14, 0x12, 0x3E, 0x10, 0x10};
    static const uint8_t D5[8] = {0, 0x3E, 0x02, 0x1E, 0x20, 0x20, 0x22, 0x1C};
    static const uint8_t D6[8] = {0, 0x18, 0x04, 0x02, 0x1E, 0x22, 0x22, 0x1C};
    static const uint8_t D7[8] = {0, 0x3E, 0x20, 0x10, 0x08, 0x04, 0x04, 0x04};
    static const uint8_t D8[8] = {0, 0x1C, 0x22, 0x22, 0x1C, 0x22, 0x22, 0x1C};
    static const uint8_t D9[8] = {0, 0x1C, 0x22, 0x22, 0x3C, 0x20, 0x10, 0x0C};
    static const uint8_t DOT[8] = {0, 0, 0, 0, 0, 0, 0x08, 0};
    static const uint8_t COMMA[8] = {0, 0, 0, 0, 0, 0x08, 0x08, 0x04};
    static const uint8_t EXCL[8] = {0, 0x08, 0x08, 0x08, 0x08, 0x08, 0, 0x08};
    static const uint8_t QUEST[8] = {0, 0x1C, 0x22, 0x10, 0x08, 0x08, 0, 0x08};
    static const uint8_t APOS[8] = {0x0C, 0x08, 0x04, 0, 0, 0, 0, 0};
    static const uint8_t HYPH[8] = {0, 0, 0, 0x1C, 0, 0, 0, 0};
    static const uint8_t COLON[8] = {0, 0, 0x08, 0, 0, 0x08, 0, 0};
    static const uint8_t SEMI[8] = {0, 0, 0x08, 0, 0, 0x08, 0x08, 0x04};
    static const uint8_t LP[8] = {0, 0x10, 0x08, 0x04, 0x04, 0x04, 0x08, 0x10};
    static const uint8_t RP[8] = {0, 0x04, 0x08, 0x10, 0x10, 0x10, 0x08, 0x04};
    static const uint8_t PLUS[8] = {0, 0, 0x08, 0x08, 0x3E, 0x08, 0x08, 0};
    static const uint8_t SLASH[8] = {0, 0x20, 0x10, 0x08, 0x08, 0x04, 0x02, 0};
    static const uint8_t LAQUO[8] = {0, 0x22, 0x14, 0x08, 0x14, 0x22, 0, 0};
    static const uint8_t RAQUO[8] = {0, 0x22, 0x14, 0x08, 0x14, 0x22, 0, 0};
    static const uint8_t CED[8] = {0, 0x1C, 0x22, 0x02, 0x02, 0x22, 0x1C, 0x0C};
    static const uint8_t LIG[8] = {0, 0x1C, 0x22, 0x22, 0x2E, 0x22, 0x22, 0x2E};
    static const uint8_t COPY[8] = {0x1C, 0x22, 0x4D, 0x51, 0x4D, 0x22, 0x1C, 0};
    switch (cp) {
    case ' ': clear_rows(rows); return 1;
    case 'A': put(rows, A); return 1;
    case 'B': put(rows, B); return 1;
    case 'C': put(rows, C); return 1;
    case 'D': put(rows, D); return 1;
    case 'E': put(rows, E); return 1;
    case 'F': put(rows, F); return 1;
    case 'G': put(rows, G); return 1;
    case 'H': put(rows, H); return 1;
    case 'I': put(rows, I); return 1;
    case 'J': put(rows, J); return 1;
    case 'K': put(rows, K); return 1;
    case 'L': put(rows, L); return 1;
    case 'M': put(rows, M); return 1;
    case 'N': put(rows, N); return 1;
    case 'O': put(rows, O); return 1;
    case 'P': put(rows, P); return 1;
    case 'Q': put(rows, Q); return 1;
    case 'R': put(rows, R); return 1;
    case 'S': put(rows, S); return 1;
    case 'T': put(rows, T); return 1;
    case 'U': put(rows, U); return 1;
    case 'V': put(rows, V); return 1;
    case 'W': put(rows, W); return 1;
    case 'X': put(rows, X); return 1;
    case 'Y': put(rows, Y); return 1;
    case 'Z': put(rows, Z); return 1;
    case '0': put(rows, D0); return 1;
    case '1': put(rows, D1); return 1;
    case '2': put(rows, D2); return 1;
    case '3': put(rows, D3); return 1;
    case '4': put(rows, D4); return 1;
    case '5': put(rows, D5); return 1;
    case '6': put(rows, D6); return 1;
    case '7': put(rows, D7); return 1;
    case '8': put(rows, D8); return 1;
    case '9': put(rows, D9); return 1;
    case '.': put(rows, DOT); return 1;
    case ',': put(rows, COMMA); return 1;
    case '!': put(rows, EXCL); return 1;
    case '?': put(rows, QUEST); return 1;
    case '\'': put(rows, APOS); return 1;
    case '-': put(rows, HYPH); return 1;
    case ':': put(rows, COLON); return 1;
    case ';': put(rows, SEMI); return 1;
    case '(': put(rows, LP); return 1;
    case ')': put(rows, RP); return 1;
    case '+': put(rows, PLUS); return 1;
    case '/': put(rows, SLASH); return 1;
    case 0xAB: put(rows, LAQUO); return 1;
    case 0xBB: put(rows, RAQUO); return 1;
    case 0xC7: put(rows, CED); return 1;
    case 0x152: put(rows, LIG); return 1;
    case 0xA9: put(rows, COPY); return 1;
    default: break;
    }
    if (cp == 0xC9 || cp == 0xC8 || cp == 0xCA || cp == 0xCB) {
        put(rows, E);
        accent(rows, cp == 0xC9 ? 1 : cp == 0xC8 ? 2 : cp == 0xCA ? 3 : 4);
        return 1;
    }
    if (cp == 0xC0 || cp == 0xC2) {
        put(rows, A);
        accent(rows, cp == 0xC0 ? 2 : 3);
        return 1;
    }
    if (cp == 0xCE || cp == 0xCF) {
        put(rows, I);
        accent(rows, cp == 0xCE ? 3 : 4);
        return 1;
    }
    if (cp == 0xD4) {
        put(rows, O);
        accent(rows, 3);
        return 1;
    }
    if (cp == 0xD9 || cp == 0xDB) {
        put(rows, U);
        accent(rows, cp == 0xD9 ? 2 : 3);
        return 1;
    }
    return 0;
}

int bf_glyph_rows(uint32_t cp, uint8_t rows[8]) {
    if (!rows) return 0;
    clear_rows(rows);
    return base_glyph(canon(cp), rows);
}

static const uint32_t kAtlas[] = {
    ' ', 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'N', 'O', 'P', 'Q', 'R',
    'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '.',
    ',', '!', '?', '\'', '-', ':', ';', '(', ')', '+', '/', 0xAB, 0xBB, 0xA9, 0xC0, 0xC2, 0xC7, 0xC8,
    0xC9, 0xCA, 0xCB, 0xCE, 0xCF, 0xD4, 0xD9, 0xDB, 0x152};

int bf_font_codepoint_count(void) { return (int)(sizeof(kAtlas) / sizeof(kAtlas[0])); }

uint32_t bf_font_codepoint_at(int index) {
    if (index < 0 || index >= bf_font_codepoint_count()) return 0;
    return kAtlas[index];
}

int bf_font_index(uint32_t cp) {
    uint32_t c = canon(cp);
    int i, n = bf_font_codepoint_count();
    for (i = 0; i < n; i++)
        if (kAtlas[i] == c) return i;
    return -1;
}

uint32_t bf_utf8_next(const char **ps) {
    const unsigned char *s;
    uint32_t cp;
    if (!ps || !*ps) return 0;
    s = (const unsigned char *)*ps;
    if (*s == 0) return 0;
    if (s[0] < 0x80) {
        *ps += 1;
        return s[0];
    }
    /* Ne pas lire au-delà du NUL : une séquence tronquée ne doit pas déborder. */
    if ((s[0] & 0xE0) == 0xC0) {
        if (s[1] == 0 || (s[1] & 0xC0) != 0x80) {
            *ps += 1;
            return 0xFFFD;
        }
        cp = ((uint32_t)(s[0] & 0x1F) << 6) | (uint32_t)(s[1] & 0x3F);
        *ps += 2;
        return cp;
    }
    if ((s[0] & 0xF0) == 0xE0) {
        if (s[1] == 0 || (s[1] & 0xC0) != 0x80) {
            *ps += 1;
            return 0xFFFD;
        }
        if (s[2] == 0 || (s[2] & 0xC0) != 0x80) {
            *ps += 2;
            return 0xFFFD;
        }
        cp = ((uint32_t)(s[0] & 0x0F) << 12) | ((uint32_t)(s[1] & 0x3F) << 6) | (uint32_t)(s[2] & 0x3F);
        *ps += 3;
        return cp;
    }
    *ps += 1;
    return 0xFFFD;
}
