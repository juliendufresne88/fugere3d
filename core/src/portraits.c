/* Portraits pixel art partagés et leur version en voxels 3D (projection CPU).
 * Les dessins 24 x 24 reprennent ceux de macos/Faces.swift (v1.1), avec les
 * Hugo (mullet brun, chemise rayee) ; Sam (blond pale, toucan). */
#include "blocfugeur.h"

#include <limits.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

#define PW BF_PORTRAIT_W
#define PH_MAX BF_FIGURE_H
#define PI_F 3.14159265f

/* ---------- animation par défaut (port de FaceDirector.drivers) ---------- */

void bf_face_mood_make(int who, int expr, float t, float speech_rate, BfFaceMood *m) {
    float frac = t * 0.33f - floorf(t * 0.33f);
    float blink = frac < 0.07f ? 0.08f : 1.0f;
    float rate, hz;
    if (!m) return;
    m->who = who;
    m->expr = expr;
    m->time = t;
    m->eye_l = m->eye_r = blink;
    m->mouth = 0.12f;
    m->brow = 0;
    if (who == BF_CHAR_FILOU && expr == BF_FACE_IDLE) {
        m->mouth = 0.35f + 0.25f * fabsf(sinf(PI_F * 1.4f * t));
        m->brow = 0.1f;
        return;
    }
    switch (expr) {
    case BF_FACE_TALK:
        rate = speech_rate > 0.05f ? speech_rate : 0.50f;
        hz = 3.5f * (rate / 0.50f);
        if (hz < 2.5f) hz = 2.5f;
        if (hz > 6.0f) hz = 6.0f;
        m->mouth = 0.22f + 0.58f * fabsf(sinf(PI_F * hz * t));
        m->brow = 0.12f;
        break;
    case BF_FACE_CHEER:
        m->eye_l = m->eye_r = 0.32f;
        m->mouth = 0.82f + 0.12f * sinf(2 * PI_F * 1.2f * t);
        m->brow = 0.5f;
        break;
    case BF_FACE_WINCE:
        m->eye_l = m->eye_r = 0.22f;
        m->mouth = 0.06f;
        m->brow = -0.75f;
        break;
    case BF_FACE_HOWL:
        m->eye_l = m->eye_r = 0.06f;
        m->mouth = 1.0f;
        m->brow = 0.25f + 0.12f * sinf(2 * PI_F * 2.5f * t);
        break;
    case BF_FACE_PROUD:
        m->mouth = 0.48f;
        m->brow = 0.6f;
        break;
    case BF_FACE_GASP:
        if (who == BF_CHAR_SAM) { m->eye_l = 0.1f; m->eye_r = 1; m->mouth = 0.55f; m->brow = 0.35f; }
        else { m->eye_l = m->eye_r = 1; m->mouth = 0.72f; m->brow = 0.85f; }
        break;
    case BF_FACE_WINK:
        m->eye_l = 0.08f;
        m->mouth = 0.38f;
        m->brow = 0.25f;
        break;
    default: break;
    }
    /* Hugo, et Owen (son père, air de famille) : air perpétuellement sonné. */
    if (who == BF_CHAR_HUGO || who == BF_CHAR_OWEN) {
        if (expr != BF_FACE_WINCE && expr != BF_FACE_CHEER && expr != BF_FACE_HOWL) {
            m->brow = 0.45f + 0.08f * sinf(t * 0.7f);
            if (blink >= 0.2f) {
                m->eye_l = 1.0f;
                m->eye_r = 1.0f;
            }
            if (expr != BF_FACE_TALK)
                m->mouth = 0.22f + 0.06f * fabsf(sinf(t * 0.55f));
        }
    }
}

/* ---------- encre : grille de pixels + couche de relief + partie (tête/corps) ---------- */

typedef struct Ink {
    int h;
    uint32_t c[PW * PH_MAX];
    signed char layer[PW * PH_MAX];
    unsigned char body[PW * PH_MAX];
    int part; /* partie en cours de dessin : 0 tête, 1 corps */
} Ink;

static void R(Ink *k, int x, int y, int w, int h, uint32_t col, int layer) {
    int i, j;
    for (j = y; j < y + h; j++) {
        if (j < 0 || j >= k->h) continue;
        for (i = x; i < x + w; i++) {
            if (i < 0 || i >= PW) continue;
            k->c[j * PW + i] = 0xFF000000u | (col & 0xFFFFFFu);
            k->layer[j * PW + i] = (signed char)layer;
            k->body[j * PW + i] = (unsigned char)k->part;
        }
    }
}

#define DARK 0x1A1C24u
#define EYEW 0xF7F4EEu

static void eyes_iris(Ink *k, int x0, int x1, int y, const BfFaceMood *m, uint32_t iris) {
    float op[2];
    int xs[2], e;
    op[0] = m->eye_l; op[1] = m->eye_r; xs[0] = x0; xs[1] = x1;
    for (e = 0; e < 2; e++) {
        int h, ph;
        if (op[e] < 0.18f) { R(k, xs[e], y + 1, 4, 1, DARK, -1); continue; }
        h = (int)(3 * op[e]);
        if (h < 2) h = 2;
        R(k, xs[e], y, 4, h, EYEW, -1);
        ph = h / 2 > 1 ? h / 2 : 1;
        R(k, xs[e] + 1, y + h / 2, 2, ph, iris, -1);
        if (iris != DARK) R(k, xs[e] + 1, y + h / 2, 1, 1, DARK, -1);
    }
}
static void eyes(Ink *k, int x0, int x1, int y, const BfFaceMood *m) {
    eyes_iris(k, x0, x1, y, m, DARK);
}

static void mouth(Ink *k, int x, int y, const BfFaceMood *m, uint32_t lip) {
    int h = (int)(1 + m->mouth * 5);
    int w = 6 + ((m->expr == BF_FACE_HOWL || m->expr == BF_FACE_CHEER) ? 2 : 0);
    if (h < 1) h = 1;
    if (h > 6) h = 6;
    R(k, x, y, w, h, lip, -1);
    if (h >= 3) R(k, x + 1, y + 1, w - 2, h - 2, 0x4A2030u, -2);
}

/* Visage commun Poudy / Fugère (Hugo, et Owen son père) :
 * même structure, yeux bleu-gris, fine moustache, air un peu sonné. */
static void poudy_face(Ink *k, const BfFaceMood *m) {
    uint32_t skin = 0xE8C0A4u, shade = 0xC99478u, shine = 0xF0D2B8u;
    uint32_t browc = 0x5A3218u, stache = 0x5C3416u, iris = 0x8AA6B4u;
    int byL, byR;
    R(k, 7, 7, 10, 12, skin, 0);
    R(k, 8, 6, 8, 1, skin, 0);
    R(k, 8, 18, 8, 3, shade, 1);
    R(k, 9, 7, 6, 1, shine, 1);
    /* Sourcils un peu levés, un plus haut que l'autre (air perdu). */
    byL = 7 + (m->brow < 0 ? 1 : 0) - (m->brow > 0.2f ? 1 : 0);
    if (byL < 6) byL = 6;
    byR = byL + 1;
    R(k, 7, byL, 3, 1, browc, 0);
    R(k, 14, byR, 3, 1, browc, 0);
    eyes_iris(k, 7, 13, 10, m, iris);
    R(k, 9, 14, 6, 1, stache, 0);
    R(k, 10, 15, 4, 1, stache, 0);
    mouth(k, 9, 16, m, 0x7A3040u);
    if (m->expr == BF_FACE_WINCE) {
        R(k, 7, 11, 3, 1, skin, 0);
        R(k, 14, 11, 3, 1, skin, 0);
    }
}

static uint32_t owen_salt(int seed) {
    /* Chaque boucle a sa couleur (châtain, gris, sel) : pas un damier plat. */
    static const uint32_t cols[] = { 0x5A3A22u, 0xB8B8C0u, 0x3E2A18u, 0xD6D6DCu, 0x7A5A3Au, 0x9A9AA4u };
    return cols[(seed < 0 ? -seed : seed) % 6];
}

static void owen_curl(Ink *k, int cx, int cy, int r, int seed, int layer) {
    int i, j, saved = k->part;
    uint32_t c = owen_salt(seed); /* une couleur par boucle, pas de rayures */
    k->part = 2; /* épaisseur uniforme : boule, pas une plaque amincie au sommet */
    for (j = -r; j <= r; j++) {
        for (i = -r; i <= r; i++) {
            if (i * i + j * j <= r * r)
                R(k, cx + i, cy + j, 1, 1, c, layer);
        }
    }
    k->part = saved;
}

/* Hugo, d'apres la reference photo (style seulement, photo non embarquee) :
 * mullet brun long derriere et sur les epaules, plus court sur le dessus ;
 * fine moustache brune ; yeux bleu-gris clairs ; visage mince ;
 * chaine argent sur tee rouge ; chemise bleue rayee ouverte, manches courtes,
 * colonnes glyphes inventees (pas de vrais kanji) et motif guerrier rouge/or. */
static void hugo(Ink *k, const BfFaceMood *m) {
    uint32_t hair = 0x6B3D1Eu, hair_hi = 0x8A5428u, hair_dk = 0x3E2210u;
    /* Dessus fourni et court, en dôme (pas une plaque rectangulaire). */
    R(k, 9, 0, 6, 1, hair_hi, 2);
    R(k, 8, 1, 8, 1, hair, 2);
    R(k, 7, 2, 10, 1, hair_hi, 1);
    R(k, 6, 3, 12, 2, hair, 1);
    R(k, 10, 1, 2, 1, hair_dk, 3);
    R(k, 13, 0, 1, 1, hair, 3);
    /* Frange collée au front, centre rempli pour ne pas laisser de trou. */
    R(k, 7, 5, 10, 2, hair, 1);
    R(k, 8, 5, 3, 2, hair_hi, 1);
    R(k, 14, 5, 3, 2, hair, 1);
    /* Côtés fins, jusqu'à la mâchoire seulement (1 px près du visage). */
    R(k, 6, 5, 1, 12, hair, 1);
    R(k, 17, 5, 1, 12, hair, 1);
    R(k, 5, 8, 1, 8, hair_dk, 0);
    R(k, 18, 8, 1, 8, hair_dk, 0);
    R(k, 5, 16, 2, 3, hair_dk, -2);
    R(k, 17, 16, 2, 3, hair_dk, -2);
    /* Mullet : seulement sur les côtés, derrière le cou, jusqu'aux épaules.
     * Pas de pixels au centre (cou / chemise restent visibles). */
    if (k->h > BF_PORTRAIT_H) {
        R(k, 5, 19, 2, 6, hair_dk, -5);
        R(k, 17, 19, 2, 6, hair_dk, -5);
        R(k, 6, 25, 1, 3, hair, -6);
        R(k, 17, 25, 1, 3, hair, -6);
    }
    poudy_face(k, m);
}

/* Sam : blond pale + toucan. */
static void twin(Ink *k, const BfFaceMood *m, int hugo) {
    uint32_t skin = 0xF0C2A0u;
    uint32_t hair = hugo ? 0xD9A02Au : 0xF2E2A8u;
    uint32_t shade = hugo ? 0xB07E1Cu : 0xD6C68Cu;
    uint32_t brow = hugo ? 0x8A6418u : 0xB8A46Cu;
    int by = 8 + (m->brow < 0 ? 1 : 0);
    R(k, 6, 7, 12, 14, skin, 0);
    R(k, 6, 17, 12, 5, shade, 1);               /* barbe courte, même coupe pour les deux */
    R(k, 5, 5, 14, 3, hair, 1);
    R(k, 5, 8, 2, 6, hair, 1);
    R(k, 17, 8, 2, 6, hair, 1);
    R(k, 6, 7, 12, 1, hair, 1);
    if (hugo) {
        R(k, 5, 1, 14, 2, 0xE6C84Au, 2);        /* casque de chantier */
        R(k, 3, 3, 18, 2, 0xE6C84Au, 2);
        R(k, 2, 5, 20, 1, 0xC9A93Au, 2);
        R(k, 9, 2, 4, 1, 0xF4E7C8u, 3);
    } else {
        R(k, 5, 1, 14, 3, hair, 1);             /* tignasse blond pâle */
        R(k, 4, 3, 16, 3, hair, 1);
        R(k, 8, 2, 3, 1, 0xFFF6D2u, 2);
    }
    R(k, 7, by, 4, 1, brow, 0);
    R(k, 13, by, 4, 1, brow, 0);
    eyes(k, 7, 13, 10, m);
    mouth(k, 9, 15, m, 0x7A3040u);
    /* joint discret au coin droit de la bouche (portraits 2D : grille, tests, spans) */
    {
        float glow = 0.50f + 0.50f * sinf(m->time * 8.0f);
        uint32_t tip = ((uint32_t)((0.95f + 0.05f * glow) * 255.0f) << 16) |
                       ((uint32_t)((0.22f + 0.48f * glow) * 255.0f) << 8) |
                       (uint32_t)((0.06f + 0.12f * glow) * 255.0f);
        int py = 15 + (int)(m->mouth * 2.0f);
        R(k, 15, py, 3, 1, 0xF4F0E4u, 2);
        R(k, 18, py, 1, 1, tip, 3);
        {
            float life = m->time * 0.45f;
            life = life - floorf(life);
            if (life < 0.55f) {
                int rise = (int)(life * 3.0f);
                R(k, 18, py - 1 - rise, 2, 2, 0xD0D8E0u, 2);
            }
        }
    }
    if (m->expr == BF_FACE_WINCE) {
        R(k, 7, 11, 4, 1, skin, 0);
        R(k, 13, 11, 4, 1, skin, 0);
    }
    if (hugo) {
        if (m->expr == BF_FACE_CHEER) {
            R(k, 2, 14, 3, 2, 0x7EC8C8u, 2);
            R(k, 1, 13, 2, 2, 0x5AA0A8u, 2);
        }
    } else {
        int flap = (int)(sinf(m->time * 4) * 2);
        if (m->expr == BF_FACE_GASP || m->eye_l < 0.2f) {
            R(k, 7, 12, 2, 4, 0x3DDC6Eu, -1);
            R(k, 6, 15, 2, 2, 0x2EBE5Cu, -1);
        }
        R(k, 18, 4 + flap, 5, 3, 0xFF7A3Cu, 3);  /* le toucan */
        R(k, 22, 5 + flap, 2, 2, 0xF0C43Au, 3);
        R(k, 17, 3 + flap, 3, 2, DARK, 3);
    }
}

static void maxime(Ink *k, const BfFaceMood *m) {
    uint32_t skin = 0xF2C6A4u, shine = 0xF8D8C0u, brow = 0x8A6A58u;
    /* Crâne chauve (plus de calotte noire), yeux bleus. */
    R(k, 6, 2, 12, 4, skin, 1);
    R(k, 5, 4, 14, 4, skin, 1);
    R(k, 8, 1, 8, 2, shine, 1);
    R(k, 6, 6, 12, 14, skin, 0);
    R(k, 7, 8, 4, 1, brow, 0);
    R(k, 13, 8 + (m->brow > 0 ? -1 : 0), 4, 1, brow, 0);
    eyes_iris(k, 7, 13, 10, m, 0x2E6CC8u);
    mouth(k, 9, 16, m, 0x8C3D48u);
    R(k, 18, 14, 2, 4, 0xC8CED6u, 2);
    if (m->expr == BF_FACE_CHEER || m->expr == BF_FACE_TALK) {
        int puff = 2 + (int)(fabsf(sinf(m->time * 3.5f)) * 3);
        R(k, 20, 12, puff, puff, 0xE4E8EEu, 2);
    }
    if (m->expr == BF_FACE_WINK) R(k, 7, 11, 4, 1, DARK, -1);
}

static void filou(Ink *k, const BfFaceMood *m) {
    uint32_t white = 0xF4F1EAu, tan = 0xC4843Cu, black = 0x1A1A1Eu;
    int ear = m->expr == BF_FACE_HOWL ? -1 : 0, i;
    R(k, 2, 4, 6, 8, black, 1);
    R(k, 16, 4, 6, 8, black, 1);
    R(k, 3, 2, 4, 4, tan, 1);
    R(k, 17, 2, 4, 4, tan, 1);
    R(k, 5, 8, 14, 14, white, 0);
    R(k, 8, 10, 8, 6, tan, 1);
    R(k, 10, 14, 4, 3, black, 2);
    R(k, 2, 4 + ear, 6, 2, white, 1);
    R(k, 16, 4 + ear, 6, 2, white, 1);
    eyes(k, 7, 13, 11, m);
    mouth(k, 8, 17, m, black);
    if (m->expr == BF_FACE_HOWL || m->expr == BF_FACE_CHEER || m->mouth > 0.6f) R(k, 10, 18, 4, 3, 0xE07A8Cu, 0);
    if (m->expr == BF_FACE_IDLE) R(k, 10, 18, 4, 1 + (int)(fabsf(sinf(m->time * 7)) * 2), black, -1);
    for (i = 0; i < 4; i++) R(k, 6 + i * 3, 7, 1, 3, white, 0);
    /* Os pixel-art dans la gueule, dépassant à droite. */
    R(k, 15, 17, 6, 2, 0xE8D8B0u, 3);
    R(k, 14, 16, 2, 4, 0xE8D8B0u, 3);
    R(k, 20, 16, 2, 4, 0xF0E2C0u, 3);
    R(k, 14, 16, 1, 1, 0xD0C090u, 3);
    R(k, 21, 19, 1, 1, 0xD0C090u, 3);
}

static void owen(Ink *k, const BfFaceMood *m) {
    /* Air de famille avec Hugo Poudy (son fils) ; touffe poivre et sel. */
    poudy_face(k, m);
    /* Touffe bouclée, bosselée : boucles isolées, une couleur chacune,
     * hauteurs (layer) irrégulières, trous entre les mèches, collée au crâne. */
    owen_curl(k, 11, 0, 1, 1, 5);
    owen_curl(k, 13, -1, 0, 2, 6);
    owen_curl(k, 14, 1, 1, 3, 4);
    owen_curl(k, 9, 1, 1, 4, 4);
    owen_curl(k, 12, 2, 0, 5, 3);
    owen_curl(k, 16, 1, 0, 6, 5);
    owen_curl(k, 8, 3, 1, 7, 3);
    owen_curl(k, 11, 3, 0, 8, 4);
    owen_curl(k, 14, 3, 1, 9, 3);
    owen_curl(k, 17, 3, 0, 10, 4);
    owen_curl(k, 10, 5, 1, 11, 2);
    owen_curl(k, 13, 5, 1, 0, 2);
    owen_curl(k, 15, 5, 0, 1, 3);
    /* Quelques pixels de racine, pas un bandeau plat. */
    R(k, 9, 6, 2, 1, 0x5A3A22u, 2);
    R(k, 13, 6, 2, 1, 0xB8B8C0u, 2);
    (void)m;
}

static void helene(Ink *k, const BfFaceMood *m) {
    uint32_t skin = 0xF3C8AEu, hair = 0x3A2A33u, dress = 0x8C1E3Au;
    int b = (m->brow < 0 ? 1 : 0);
    R(k, 7, 0, 10, 5, hair, 1);
    R(k, 4, 4, 16, 4, hair, 1);
    R(k, 6, 7, 12, 12, skin, 0);
    R(k, 5, 18, 14, 6, dress, 1);
    R(k, 18, 12, 2, 2, 0xF4E7C8u, 2);
    R(k, 7, 8 + b, 4, 1, hair, 0);
    R(k, 13, 8 + b, 4, 1, hair, 0);
    eyes(k, 7, 13, 10, m);
    mouth(k, 9, 16, m, 0xC43B55u);
    if (m->expr == BF_FACE_CHEER || m->expr == BF_FACE_PROUD) {
        R(k, 6, 15, 2, 1, 0xE8A0A8u, 0);
        R(k, 16, 15, 2, 1, 0xE8A0A8u, 0);
    }
    if (m->expr == BF_FACE_WINCE) R(k, 8, 4, 8, 2, hair, 1);
}


/* Comble les trous du bas du corps (entrejambe, interruptions de jambes)
 * pour qu'on ne voie plus à travers les figurines qui tombent. */
static int ink_filled(const Ink *k, int x, int y) {
    if (x < 0 || y < 0 || x >= PW || y >= k->h) return 0;
    return k->c[y * PW + x] != 0;
}

static void seal_figure_bottom(Ink *k, int who) {
    int x, y;
    const int min_y = 24;
    (void)who;
    if (!k || k->h < 30) return;
    for (x = 0; x < PW; x++) {
        int first = -1, last = -1;
        uint32_t fillc = 0;
        for (y = min_y; y < k->h; y++) {
            if (k->c[y * PW + x]) {
                if (first < 0) first = y;
                last = y;
                fillc = k->c[y * PW + x];
            }
        }
        if (first < 0 || last <= first) continue;
        for (y = first + 1; y < last; y++) {
            if (!k->c[y * PW + x]) {
                uint32_t col = k->c[(y - 1) * PW + x];
                if (!col) col = fillc;
                k->part = 1;
                R(k, x, y, 1, 1, col & 0xFFFFFFu, 0);
            }
        }
    }
    /* Sous le torse : refermer 3 rangs d'entrejambe pour le bas du corps. */
    {
        int xl = PW, xr = -1;
        for (x = 0; x < PW; x++) {
            if (ink_filled(k, x, 29) || ink_filled(k, x, 30)) {
                if (x < xl) xl = x;
                if (x > xr) xr = x;
            }
        }
        if (xr - xl >= 8) {
            int yfill;
            for (yfill = 31; yfill <= 33 && yfill < k->h; yfill++) {
                for (x = xl + 1; x < xr; x++) {
                    uint32_t col;
                    if (k->c[yfill * PW + x]) continue;
                    if (!(ink_filled(k, x - 1, yfill) || ink_filled(k, x + 1, yfill) || ink_filled(k, x, yfill - 1)))
                        continue;
                    if (ink_filled(k, x, yfill - 1)) col = k->c[(yfill - 1) * PW + x];
                    else if (ink_filled(k, x - 1, yfill)) col = k->c[yfill * PW + (x - 1)];
                    else col = k->c[yfill * PW + (x + 1)];
                    k->part = 1;
                    R(k, x, yfill, 1, 1, col & 0xFFFFFFu, 0);
                }
            }
        }
    }
}

/* Petit corps tassé, bras tendus en l'air (figurines qui tombent). */
static void body(Ink *k, int who) {
    uint32_t skin = 0xF0C2A0u, shirt = 0x2F8F83u, pants = 0x2B3A67u, shoe = 0xEDEDEDu;
    k->part = 1;
    if (who == BF_CHAR_FILOU) {
        uint32_t white = 0xF4F1EAu, tan = 0xC4843Cu;
        R(k, 0, 9, 3, 17, white, 0);  /* pattes avant levées */
        R(k, 21, 9, 3, 17, white, 0);
        R(k, 0, 7, 3, 2, tan, 0);
        R(k, 21, 7, 3, 2, tan, 0);
        R(k, 0, 24, 24, 2, white, 0);
        R(k, 4, 24, 16, 8, white, 0);
        R(k, 12, 25, 5, 3, tan, 1);
        R(k, 6, 32, 3, 4, white, 0);
        R(k, 15, 32, 3, 4, white, 0);
        R(k, 6, 36, 3, 2, tan, 0);
        R(k, 15, 36, 3, 2, tan, 0);
        R(k, 20, 29, 4, 2, white, 0);
        k->part = 0;
        return;
    }
    if (who == BF_CHAR_OWEN) {
        uint32_t skin = 0xE8C0A4u, shirt = 0xC5D4E8u, shirt2 = 0xB0C2D8u;
        uint32_t pants = 0x3F4250u, shoe = 0x4A3424u, tie = 0x6B1C2Au;
        uint32_t chain = 0xC8D0D8u, lace = 0x2A2A28u, badge = 0xE8E4D8u, ink = 0x2A3A6Au;
        int x, y;
        /* Cou un peu large, chaîne argent comme Hugo. */
        R(k, 9, 20, 6, 3, skin, 0);
        R(k, 9, 22, 1, 1, chain, 3);
        R(k, 10, 23, 1, 1, chain, 3);
        R(k, 13, 23, 1, 1, chain, 3);
        R(k, 14, 22, 1, 1, chain, 3);
        R(k, 11, 24, 2, 1, chain, 3);
        /* Épaules tombantes, poitrine molle, chemise à manches courtes. */
        k->part = 2;
        R(k, 3, 23, 18, 3, shirt, 0);
        R(k, 4, 26, 16, 2, shirt, 0);
        /* Ventre rond et saillant, mou, sans damier ; le badge repose dessus. */
        for (y = 27; y <= 34; y++) {
            int mid = 12;
            int dy = (y <= 30) ? (y - 27) : (34 - y);
            int inset = (dy <= 0) ? 4 : (dy == 1) ? 2 : (dy == 2) ? 1 : 0;
            for (x = 2 + inset; x <= 21 - inset; x++) {
                int bulge = 3 - abs(x - mid) / 3;
                if (bulge < 1) bulge = 1;
                if (y >= 29 && y <= 32) bulge += 1;
                k->part = 2;
                R(k, x, y, 1, 1, (y >= 31) ? shirt2 : shirt, bulge);
            }
        }
        /* Cravate lâche, un peu de travers, posée sur le ventre. */
        k->part = 1;
        R(k, 12, 24, 2, 2, tie, 4);
        R(k, 11, 26, 2, 4, tie, 5);
        R(k, 12, 30, 2, 2, tie, 6);
        /* Lacet + badge d'employé, devant le ventre. */
        R(k, 14, 23, 1, 7, lace, 5);
        R(k, 13, 30, 4, 3, badge, 6);
        R(k, 14, 31, 2, 1, ink, 6);
        /* Bras flasques, épais, un peu tombants (pas de biceps). */
        k->part = 2;
        R(k, 0, 22, 3, 4, shirt, 0);
        R(k, 21, 22, 3, 4, shirt, 0);
        R(k, 0, 25, 3, 6, shirt, 0);
        R(k, 21, 25, 3, 6, shirt, 0);
        R(k, 0, 30, 3, 3, skin, 0);  /* avant-bras / bas de manche */
        R(k, 21, 30, 3, 3, skin, 0);
        k->part = 1;
        R(k, 0, 19, 3, 4, shirt, 0); /* manches courtes vers le haut (spin / figurine) */
        R(k, 21, 19, 3, 4, shirt, 0);
        R(k, 0, 16, 3, 3, skin, 0);
        R(k, 21, 16, 3, 3, skin, 0);
        /* Pantalon ample, chaussures. */
        R(k, 6, 33, 5, 3, pants, 0);
        R(k, 13, 33, 5, 3, pants, 0);
        R(k, 5, 36, 6, 2, shoe, 0);
        R(k, 13, 36, 6, 2, shoe, 0);
        k->part = 0;
        return;
    }
    if (who == BF_CHAR_MAXIME) { skin = 0xF2C6A4u; shirt = 0x26262Eu; pants = 0x101014u; shoe = 0x5A3A2Au; }
    if (who == BF_CHAR_HELENE) { skin = 0xF3C8AEu; shirt = 0x8C1E3Au; pants = 0x8C1E3Au; shoe = 0x2A1A20u; }
    if (who == BF_CHAR_HUGO) { skin = 0xE8C0A4u; shirt = 0x2A5A94u; pants = 0x2A2A32u; shoe = 0x3A2A22u; }
    R(k, 10, 21, 4, 3, skin, 0);                     /* cou */
    R(k, 0, 9, 2, 17, shirt, 0);                     /* bras levés */
    R(k, 22, 9, 2, 17, shirt, 0);
    R(k, 0, 6, 2, 3, skin, 0);                       /* mains */
    R(k, 22, 6, 2, 3, skin, 0);
    R(k, 0, 24, 24, 2, shirt, 0);                    /* épaules */
    R(k, 5, 24, 14, 7, shirt, 0);                    /* torse */
    if (who == BF_CHAR_SAM) {
        R(k, 9, 27, 6, 2, 0x267368u, 1);             /* poche du coton ouaté */
        R(k, 11, 24, 1, 3, 0xEDEDEDu, 1);            /* cordons */
        R(k, 13, 24, 1, 3, 0xEDEDEDu, 1);
    }
    if (who == BF_CHAR_HUGO) {
        uint32_t tee = 0xC01824u, stripe = 0x163058u, stripe2 = 0x3A6AA8u;
        uint32_t chain = 0xC8D0D8u, glyph = 0xF4F1E8u, gold = 0xD4A024u, warrior = 0xC01820u;
        int x, gy;
        /* Tee rouge col rond, visible dans l'ouverture. */
        R(k, 10, 23, 4, 2, tee, 0);
        R(k, 9, 24, 6, 7, tee, 0);
        /* Chaine argent mince. */
        R(k, 9, 23, 1, 1, chain, 3);
        R(k, 10, 24, 1, 1, chain, 3);
        R(k, 13, 24, 1, 1, chain, 3);
        R(k, 14, 23, 1, 1, chain, 3);
        R(k, 11, 25, 2, 1, chain, 3);
        /* Chemise ouverte plus large, rayures verticales bien visibles, manches courtes. */
        for (x = 4; x <= 8; x++) {
            uint32_t c = (x & 1) ? stripe : stripe2;
            R(k, x, 23, 1, 9, c, 0);
        }
        for (x = 15; x <= 19; x++) {
            uint32_t c = (x & 1) ? stripe : stripe2;
            R(k, x, 23, 1, 9, c, 0);
        }
        /* Manches courtes aussi sur les bras levés. */
        R(k, 0, 18, 2, 8, stripe, 0);
        R(k, 22, 18, 2, 8, stripe2, 0);
        R(k, 9, 23, 1, 9, 0xD8D0C8u, 1); /* boutons */
        /* Colonnes de glyphes inventés, en relief, bien lisibles. */
        for (gy = 0; gy < 7; gy++) {
            int on = (gy == 0 || gy == 2 || gy == 3 || gy == 6);
            if (on) R(k, 5, 24 + gy, 2, 1, glyph, 3);
            if (gy == 1 || gy == 4 || gy == 5) R(k, 5, 24 + gy, 1, 1, glyph, 3);
            if (on) R(k, 17, 24 + gy, 2, 1, glyph, 3);
            if (gy == 1 || gy == 4 || gy == 5) R(k, 18, 24 + gy, 1, 1, glyph, 3);
        }
        /* Motif dragon/guerrier rouge et or, sur le tee. */
        R(k, 11, 26, 3, 4, warrior, 2);
        R(k, 12, 25, 1, 1, warrior, 2);
        R(k, 10, 27, 1, 2, warrior, 2);
        R(k, 14, 27, 1, 3, gold, 2);
        R(k, 12, 27, 1, 1, gold, 2);
        R(k, 13, 28, 1, 1, gold, 2);
    }
    if (who == BF_CHAR_HELENE) {
        R(k, 4, 29, 16, 5, shirt, 0);                /* jupe */
        R(k, 8, 34, 3, 2, skin, 0);
        R(k, 13, 34, 3, 2, skin, 0);
    } else {
        R(k, 7, 31, 4, 5, pants, 0);
        R(k, 13, 31, 4, 5, pants, 0);
    }
    R(k, 6, 36, 5, 2, shoe, 0);
    R(k, 13, 36, 5, 2, shoe, 0);
    k->part = 0;
}

static void draw_ink(Ink *k, const BfFaceMood *m, int with_body) {
    memset(k->c, 0, sizeof(k->c));
    memset(k->layer, 0, sizeof(k->layer));
    memset(k->body, 0, sizeof(k->body));
    k->h = with_body ? BF_FIGURE_H : BF_PORTRAIT_H;
    k->part = 0;
    if (with_body) body(k, m->who);
    switch (m->who) {
    case BF_CHAR_HUGO: hugo(k, m); break;
    case BF_CHAR_SAM: twin(k, m, 0); break;
    case BF_CHAR_MAXIME: maxime(k, m); break;
    case BF_CHAR_FILOU: filou(k, m); break;
    case BF_CHAR_OWEN: owen(k, m); break;
    case BF_CHAR_HELENE: helene(k, m); break;
    default: break;
    }
    if (with_body) seal_figure_bottom(k, m->who);
}

int bf_portrait_pixels(const BfFaceMood *m, int with_body, uint32_t *px, int h) {
    static Ink k;
    int need = with_body ? BF_FIGURE_H : BF_PORTRAIT_H;
    if (!m || !px || h < need) return 0;
    draw_ink(&k, m, with_body);
    memcpy(px, k.c, sizeof(uint32_t) * PW * need);
    return need;
}

/* ---------- voxels ---------- */

typedef struct Face {
    float x[4], y[4];
    float depth;
    float r, g, b;
    int bevel;
} Face;

static Face g_faces[24000];
static int g_nf;

static uint32_t back_color(int who) {
    switch (who) {
    case BF_CHAR_HUGO: return 0x6B3D1Eu;
    case BF_CHAR_SAM: return 0xF2E2A8u;
    case BF_CHAR_MAXIME: return 0x16161Cu;
    case BF_CHAR_FILOU: return 0xF4F1EAu;
    case BF_CHAR_OWEN: return 0x8A7A70u;
    case BF_CHAR_HELENE: return 0x3A2A33u;
    default: return 0x808080u;
    }
}

typedef struct Cam {
    float cy, sy, cp, sp; /* cos/sin lacet, cos/sin tangage */
    float ox, oy, vox, hh;
} Cam;

static void project(const Cam *c, float X, float Y, float Z, float *sx, float *sy, float *d) {
    float x1 = X * c->cy + Z * c->sy;
    float z1 = -X * c->sy + Z * c->cy;
    float y2 = Y * c->cp - z1 * c->sp;
    *d = Y * c->sp + z1 * c->cp;
    *sx = c->ox + x1 * c->vox;
    *sy = c->oy - y2 * c->vox;
}

static const float LK[3] = {-0.50f, 0.68f, 0.54f};
static const float LF[3] = {0.72f, -0.08f, 0.69f};

static int add_face(const Cam *c, const float P[4][3], float nx, float ny, float nz, uint32_t col, float ao) {
    float nx1 = nx * c->cy + nz * c->sy;
    float nz1 = -nx * c->sy + nz * c->cy;
    float ny2 = ny * c->cp - nz1 * c->sp;
    float nz2 = ny * c->sp + nz1 * c->cp;
    float key, fill, sh, dsum = 0;
    float lk, lf;
    Face *f;
    int i;
    if (nz2 <= 0.02f || g_nf >= (int)(sizeof(g_faces) / sizeof(g_faces[0]))) return 0;
    lk = sqrtf(LK[0] * LK[0] + LK[1] * LK[1] + LK[2] * LK[2]);
    lf = sqrtf(LF[0] * LF[0] + LF[1] * LF[1] + LF[2] * LF[2]);
    key = (nx1 * LK[0] + ny2 * LK[1] + nz2 * LK[2]) / lk;
    fill = (nx1 * LF[0] + ny2 * LF[1] + nz2 * LF[2]) / lf;
    if (key < 0) key = 0;
    if (fill < 0) fill = 0;
    sh = (0.40f + 0.62f * key + 0.20f * fill) * (1.0f - ao);
    f = &g_faces[g_nf++];
    for (i = 0; i < 4; i++) {
        float d;
        project(c, P[i][0], P[i][1], P[i][2], &f->x[i], &f->y[i], &d);
        dsum += d;
    }
    f->depth = dsum * 0.25f;
    f->r = ((col >> 16) & 255) / 255.0f * sh;
    f->g = ((col >> 8) & 255) / 255.0f * sh;
    f->b = (col & 255) / 255.0f * sh;
    f->bevel = 1;
    return 1;
}

static int cmp_face(const void *a, const void *b) {
    float da = ((const Face *)a)->depth, db = ((const Face *)b)->depth;
    return da < db ? -1 : (da > db ? 1 : 0);
}

static float clamp01(float v) { return v < 0 ? 0 : (v > 1 ? 1 : v); }
static float frac01(float x) { return x - floorf(x); }

static int g_quads_perdus;

static void noter_quad_perdu(void) {
    if (g_quads_perdus < INT_MAX) g_quads_perdus++;
}

int bf_quads_perdus(void) { return g_quads_perdus; }
void bf_quads_perdus_reset(void) { g_quads_perdus = 0; }

static int emit(BfArtQuad *out, int n, int cap, const float *x, const float *y, float r, float g, float b, float a) {
    int i;
    if (n >= cap) {
        noter_quad_perdu();
        return n;
    }
    /* Les fondus de fumée peuvent passer légèrement sous 0 : un alpha négatif
       inversait le mélange et faisait scintiller les traînées. */
    a = clamp01(a);
    if (a <= 0.002f) return n;
    for (i = 0; i < 4; i++) { out[n].x[i] = x[i]; out[n].y[i] = y[i]; }
    out[n].r = clamp01(r);
    out[n].g = clamp01(g);
    out[n].b = clamp01(b);
    out[n].a = a;
    return n + 1;
}


/* Petit cube éclairé (même projection / ombrage que les têtes). */
static void add_box(const Cam *c, float x0, float y0, float z0, float x1, float y1, float z1, uint32_t col, float ao) {
    float P[4][3];
    P[0][0] = x0; P[0][1] = y1; P[0][2] = z1;
    P[1][0] = x1; P[1][1] = y1; P[1][2] = z1;
    P[2][0] = x1; P[2][1] = y0; P[2][2] = z1;
    P[3][0] = x0; P[3][1] = y0; P[3][2] = z1;
    add_face(c, P, 0, 0, 1, col, ao);
    P[0][0] = x1; P[0][1] = y1; P[0][2] = z0;
    P[1][0] = x0; P[1][1] = y1; P[1][2] = z0;
    P[2][0] = x0; P[2][1] = y0; P[2][2] = z0;
    P[3][0] = x1; P[3][1] = y0; P[3][2] = z0;
    add_face(c, P, 0, 0, -1, col, ao + 0.08f);
    P[0][0] = x1; P[0][1] = y1; P[0][2] = z1;
    P[1][0] = x1; P[1][1] = y1; P[1][2] = z0;
    P[2][0] = x1; P[2][1] = y0; P[2][2] = z0;
    P[3][0] = x1; P[3][1] = y0; P[3][2] = z1;
    add_face(c, P, 1, 0, 0, col, ao + 0.04f);
    P[0][0] = x0; P[0][1] = y1; P[0][2] = z0;
    P[1][0] = x0; P[1][1] = y1; P[1][2] = z1;
    P[2][0] = x0; P[2][1] = y0; P[2][2] = z1;
    P[3][0] = x0; P[3][1] = y0; P[3][2] = z0;
    add_face(c, P, -1, 0, 0, col, ao + 0.06f);
    P[0][0] = x0; P[0][1] = y1; P[0][2] = z0;
    P[1][0] = x1; P[1][1] = y1; P[1][2] = z0;
    P[2][0] = x1; P[2][1] = y1; P[2][2] = z1;
    P[3][0] = x0; P[3][1] = y1; P[3][2] = z1;
    add_face(c, P, 0, 1, 0, col, ao);
    P[0][0] = x0; P[0][1] = y0; P[0][2] = z1;
    P[1][0] = x1; P[1][1] = y0; P[1][2] = z1;
    P[2][0] = x1; P[2][1] = y0; P[2][2] = z0;
    P[3][0] = x0; P[3][1] = y0; P[3][2] = z0;
    add_face(c, P, 0, -1, 0, col, ao + 0.10f);
}

/* Joint allumé au coin de la bouche (Hugo / Sam) : papier blanc, braise qui pulse. Suit le Cam. */
static void add_joint_faces(const Cam *c, const BfFaceMood *m) {
    float mx, my, mz, glow, tipr, tipg, tipb;
    uint32_t paper = 0xF4F0E4u, tip;
    if (!m || m->who != BF_CHAR_SAM) return;
    /* bouche de twin() : mouth(k, 9, 15, ...) largeur 6 → coin droit à x=15 */
    mx = 15.15f - 12.0f;
    my = c->hh - 15.55f;
    mz = 3.35f;
    glow = 0.50f + 0.50f * sinf(m->time * 8.0f);
    glow = glow * glow * (3.0f - 2.0f * glow); /* smoothstep, pulse doux */
    tipr = 0.95f + 0.05f * glow;
    tipg = 0.22f + 0.48f * glow;
    tipb = 0.06f + 0.12f * glow;
    tip = ((uint32_t)(tipr * 255.0f) << 16) | ((uint32_t)(tipg * 255.0f) << 8) | (uint32_t)(tipb * 255.0f);
    add_box(c, mx - 0.15f, my - 0.16f, mz - 0.16f, mx + 1.85f, my + 0.16f, mz + 0.16f, paper, 0.02f);
    add_box(c, mx + 1.85f, my - 0.20f, mz - 0.20f, mx + 2.25f, my + 0.20f, mz + 0.20f, tip, -0.08f * glow);
}

/* Fumée du joint : petits souffles qui montent et vrillent, même style / alpha que les traînées du titre. */
static int emit_joint_smoke(const Cam *c, const BfFaceMood *m, BfArtQuad *out, int n, int cap) {
    float tipx = 17.2f - 12.0f, tipy = c->hh - 15.55f, tipz = 3.55f;
    int p;
    if (!m || m->who != BF_CHAR_SAM) return n;
    for (p = 0; p < 6; p++) {
        float k, life, wx, wy, wz, sx, sy, d, s, a;
        life = frac01(m->time * 0.42f + (float)p * 0.17f + (float)m->who * 0.05f);
        k = ((float)p / 6.0f) * 0.35f + life;
        if (k > 1.0f) k -= 1.0f;
        wx = tipx + sinf(m->time * 1.7f + (float)p * 1.1f) * 0.85f * k;
        wy = tipy + k * 3.6f;
        wz = tipz + cosf(m->time * 1.35f + (float)p * 0.9f) * 0.55f * k;
        project(c, wx, wy, wz, &sx, &sy, &d);
        s = c->vox * (0.55f + 1.55f * k);
        a = 0.28f * (1.0f - k); /* même transparence que les souffles du titre / de la chute */
        if (a < 0.02f) continue;
        {
            float px[4], py[4];
            px[0] = sx; py[0] = sy - s; px[1] = sx + s; py[1] = sy;
            px[2] = sx; py[2] = sy + s; px[3] = sx - s; py[3] = sy;
            n = emit(out, n, cap, px, py, 0.82f, 0.88f, 0.90f, a);
        }
    }
    return n;
}

/* demi-épaisseur de la colonne (x, y) : tête arrondie, corps plus mince.
 * Le sommet (y < 6) s'amincit pour que les cheveux forment un dôme, pas une boîte. */
static int col_r(const Ink *k, int x, int y) {
    float u;
    int r;
    if (k->body[y * PW + x] >= 2) return 3;
    if (k->body[y * PW + x]) return (x >= 4 && x <= 19 && y >= 24 && y < 31) ? 2 : 1;
    u = (x + 0.5f - 12.0f) / 12.5f;
    u = 1.0f - u * u;
    if (u < 0) u = 0;
    r = 1 + (int)floorf(4.0f * sqrtf(u) + 0.5f);
    if (y < 6) {
        int cap = 1 + (y * r) / 6;
        if (cap < r) r = cap;
    }
    return r;
}

int bf_voxel_figure(const BfFaceMood *m, int with_body, float cx, float cy, float vox, float yaw, float pitch,
                    float alpha, BfArtQuad *out, int cap) {
    static Ink k;
    static int zf[PW * PH_MAX], zb[PW * PH_MAX];
    Cam c;
    int x, y, i, n = 0, h;
    uint32_t backc;
    if (!m || !out || cap <= 0 || vox <= 0) return 0;
    draw_ink(&k, m, with_body);
    h = k.h;
    backc = back_color(m->who);
    for (i = 0; i < PW * h; i++) {
        if (!k.c[i]) { zf[i] = zb[i] = 0; continue; }
        x = i % PW; y = i / PW;
        zb[i] = -col_r(&k, x, y);
        zf[i] = col_r(&k, x, y) + k.layer[i];
        if (zf[i] <= zb[i]) zf[i] = zb[i] + 1;
    }
    c.cy = cosf(yaw); c.sy = sinf(yaw); c.cp = cosf(pitch); c.sp = sinf(pitch);
    c.ox = cx; c.oy = cy; c.vox = vox; c.hh = h * 0.5f;

    /* ombre portée derrière la figure : une bande par série de pixels, décalée vers le bas à droite */
    for (y = 0; y < h; y++) {
        x = 0;
        while (x < PW) {
            int x0;
            float px[4], py[4], d, X0, X1, Yt, Yb;
            if (!k.c[y * PW + x]) { x++; continue; }
            x0 = x;
            while (x < PW && k.c[y * PW + x]) x++;
            X0 = x0 - 12.0f; X1 = x - 12.0f; Yt = c.hh - y; Yb = Yt - 1;
            project(&c, X0, Yt, -3.0f, &px[0], &py[0], &d);
            project(&c, X1, Yt, -3.0f, &px[1], &py[1], &d);
            project(&c, X1, Yb, -3.0f, &px[2], &py[2], &d);
            project(&c, X0, Yb, -3.0f, &px[3], &py[3], &d);
            for (i = 0; i < 4; i++) { px[i] += vox * 0.9f; py[i] += vox * 1.3f; }
            n = emit(out, n, cap, px, py, 0.02f, 0.02f, 0.05f, 0.30f * alpha);
        }
    }

    g_nf = 0;
    for (y = 0; y < h; y++) {
        for (x = 0; x < PW; x++) {
            int id = y * PW + x, z, dx, dy;
            uint32_t col = k.c[id];
            float X0 = x - 12.0f, X1 = X0 + 1, Yt = c.hh - y, Yb = Yt - 1;
            float P[4][3], ao = 0;
            if (!col) continue;
            /* face avant : occlusion par les voisins plus saillants, ombre venant d'en haut à gauche */
            for (dy = -1; dy <= 1; dy++) {
                for (dx = -1; dx <= 1; dx++) {
                    int nx = x + dx, ny = y + dy, nid;
                    if ((!dx && !dy) || nx < 0 || ny < 0 || nx >= PW || ny >= h) continue;
                    nid = ny * PW + nx;
                    if (!k.c[nid] || zf[nid] <= zf[id]) continue;
                    ao += 0.05f * (float)(zf[nid] - zf[id]);
                    if (dx <= 0 && dy <= 0) ao += 0.07f;
                }
            }
            if (ao > 0.42f) ao = 0.42f;
            P[0][0] = X0; P[0][1] = Yt; P[0][2] = (float)zf[id];
            P[1][0] = X1; P[1][1] = Yt; P[1][2] = (float)zf[id];
            P[2][0] = X1; P[2][1] = Yb; P[2][2] = (float)zf[id];
            P[3][0] = X0; P[3][1] = Yb; P[3][2] = (float)zf[id];
            add_face(&c, P, 0, 0, 1, col, ao);
            /* face arrière : couleur des cheveux / du dos */
            {
                uint32_t bc = k.body[id] ? col : backc;
                if (m->who == BF_CHAR_HELENE && y >= 18 && !k.body[id]) bc = col;
                P[0][0] = X1; P[1][0] = X0; P[2][0] = X0; P[3][0] = X1;
                for (i = 0; i < 4; i++) P[i][2] = (float)zb[id];
                add_face(&c, P, 0, 0, -1, bc, 0.06f);
            }
            /* côtés et dessus, découpés en voxels unitaires */
            for (dx = -1; dx <= 1; dx += 2) {
                int nx = x + dx, nid = -1;
                float XS = dx > 0 ? X1 : X0;
                if (nx >= 0 && nx < PW && k.c[y * PW + nx]) nid = y * PW + nx;
                for (z = zb[id]; z < zf[id]; z++) {
                    float zc = z + 0.5f, a2 = 0;
                    if (nid >= 0 && zc > zb[nid] && zc < zf[nid]) continue;
                    if (nid >= 0 && z == zf[nid]) a2 = 0.16f; /* creux contre le voisin */
                    P[0][0] = XS; P[0][1] = Yt; P[0][2] = (float)z;
                    P[1][0] = XS; P[1][1] = Yt; P[1][2] = (float)z + 1;
                    P[2][0] = XS; P[2][1] = Yb; P[2][2] = (float)z + 1;
                    P[3][0] = XS; P[3][1] = Yb; P[3][2] = (float)z;
                    add_face(&c, P, (float)dx, 0, 0, col, a2 + 0.04f * (float)(zf[id] - 1 - z) / 6.0f);
                }
            }
            {
                int nid = (y > 0 && k.c[(y - 1) * PW + x]) ? (y - 1) * PW + x : -1;
                for (z = zb[id]; z < zf[id]; z++) {
                    float zc = z + 0.5f, a2 = 0;
                    if (nid >= 0 && zc > zb[nid] && zc < zf[nid]) continue;
                    if (nid >= 0 && z == zf[nid]) a2 = 0.18f;
                    P[0][0] = X0; P[0][1] = Yt; P[0][2] = (float)z;
                    P[1][0] = X1; P[1][1] = Yt; P[1][2] = (float)z;
                    P[2][0] = X1; P[2][1] = Yt; P[2][2] = (float)z + 1;
                    P[3][0] = X0; P[3][1] = Yt; P[3][2] = (float)z + 1;
                    add_face(&c, P, 0, 1, 0, col, a2);
                }
            }
            /* Face inférieure : sans elle, on voyait à travers sous les pieds. */
            {
                int nid = (y + 1 < h && k.c[(y + 1) * PW + x]) ? (y + 1) * PW + x : -1;
                for (z = zb[id]; z < zf[id]; z++) {
                    float zc = z + 0.5f, a2 = 0;
                    if (nid >= 0 && zc > zb[nid] && zc < zf[nid]) continue;
                    if (nid >= 0 && z == zb[nid] - 1) a2 = 0.18f;
                    P[0][0] = X0; P[0][1] = Yb; P[0][2] = (float)z + 1;
                    P[1][0] = X1; P[1][1] = Yb; P[1][2] = (float)z + 1;
                    P[2][0] = X1; P[2][1] = Yb; P[2][2] = (float)z;
                    P[3][0] = X0; P[3][1] = Yb; P[3][2] = (float)z;
                    add_face(&c, P, 0, -1, 0, col, a2);
                }
            }
        }
    }
    add_joint_faces(&c, m);
    qsort(g_faces, (size_t)g_nf, sizeof(Face), cmp_face);
    for (i = 0; i < g_nf; i++) {
        const Face *f = &g_faces[i];
        float minx = f->x[0], maxx = f->x[0], miny = f->y[0], maxy = f->y[0];
        int j;
        for (j = 1; j < 4; j++) {
            if (f->x[j] < minx) minx = f->x[j];
            if (f->x[j] > maxx) maxx = f->x[j];
            if (f->y[j] < miny) miny = f->y[j];
            if (f->y[j] > maxy) maxy = f->y[j];
        }
        if (maxx - minx > 3.5f && maxy - miny > 3.5f) {
            /* liseré clair sur les arêtes, puis la face un peu en retrait : arêtes nettes */
            float ix[4], iy[4], mx = 0, my = 0;
            for (j = 0; j < 4; j++) { mx += f->x[j] * 0.25f; my += f->y[j] * 0.25f; }
            n = emit(out, n, cap, f->x, f->y, f->r * 1.14f + 0.035f, f->g * 1.14f + 0.035f, f->b * 1.14f + 0.035f, alpha);
            for (j = 0; j < 4; j++) { ix[j] = f->x[j] + (mx - f->x[j]) * 0.12f; iy[j] = f->y[j] + (my - f->y[j]) * 0.12f; }
            n = emit(out, n, cap, ix, iy, f->r, f->g, f->b, alpha);
        } else {
            n = emit(out, n, cap, f->x, f->y, f->r, f->g, f->b, alpha);
        }
    }
    n = emit_joint_smoke(&c, m, out, n, cap);
    return n;
}

/* ---------- grille 2 x 3 du menu ---------- */

int bf_menu_heads(float t, float x, float y, float w, float h,
                 int hover_who, int focus_who, int selected_who,
                 BfArtQuad *out, int cap) {
    static const int order[6] = {BF_CHAR_HUGO, BF_CHAR_MAXIME, BF_CHAR_SAM, BF_CHAR_FILOU, BF_CHAR_OWEN, BF_CHAR_HELENE};
    static const int expr[6] = {BF_FACE_IDLE, BF_FACE_TALK, BF_FACE_CHEER, BF_FACE_GASP, BF_FACE_PROUD, BF_FACE_WINCE};
    float cw = w / 3.0f, ch = h / 2.0f, name_h, head_h, vox;
    int i, n = 0;
    if (w < 8 || h < 8) return 0;
    name_h = ch * 0.22f;
    if (name_h < 10.0f) name_h = 10.0f;
    if (name_h > ch * 0.40f) name_h = ch * 0.40f;
    head_h = ch - name_h;
    if (head_h < 8.0f) head_h = 8.0f;
    vox = cw / 27.0f;
    if (head_h / 26.0f < vox) vox = head_h / 26.0f;
    vox = floorf(vox * 2.0f) * 0.5f;
    if (vox < 1.0f) vox = 1.0f;
    for (i = 0; i < 6; i++) {
        BfFaceMood m;
        float tt = t + (float)i * 0.7f;
        int who = order[i];
        int spin = (who == hover_who || who == focus_who);
        float yaw = 0.35f + (float)i * 0.08f;
        float sc = (who == selected_who) ? 1.08f : 1.0f;
        float cx = x + cw * ((float)(i % 3) + 0.5f);
        float cy = y + ch * (float)(i / 3) + head_h * 0.5f;
        if (spin) yaw = 2.0f * PI_F * t / 2.8f + (float)i * 0.15f;
        bf_face_mood_make(who, expr[i], tt, 0.48f, &m);
        n += bf_voxel_figure(&m, 0, cx, cy, vox * sc, yaw, 0.24f, 1.0f, out + n, cap - n);
    }
    return n;
}

/* ---------- figurines et blocs qui tombent depuis le bas du titre ---------- */

static uint32_t hash32(uint32_t v) {
    v ^= v >> 16; v *= 0x7feb352dU; v ^= v >> 15; v *= 0x846ca68bU; v ^= v >> 16;
    return v;
}
static float hash01(uint32_t v) { return (float)(hash32(v) & 0xFFFFu) / 65535.0f; }

static uint32_t trail_color(int who) {
    switch (who) {
    case BF_CHAR_HUGO: return 0x6B3D1Eu;
    case BF_CHAR_SAM: return 0xF2E2A8u;
    case BF_CHAR_MAXIME: return 0x8A90A6u;
    case BF_CHAR_FILOU: return 0xC4843Cu;
    case BF_CHAR_OWEN: return 0x8A7A70u;
    case BF_CHAR_HELENE: return 0xC43B55u;
    default: return 0xFFFFFFu;
    }
}

/* Goutte / grumeau : quadrilatère irrégulier, teintes déjà dans la palette du jeu. */
static int emit_blob(BfArtQuad *out, int n, int cap, float cx, float cy, float rx, float ry, float rot,
                     float r, float g, float b, float a) {
    float c, s, lx[4], ly[4], px[4], py[4];
    int i;
    if (a < 0.02f || rx < 0.2f || ry < 0.2f) return n;
    c = cosf(rot);
    s = sinf(rot);
    lx[0] = -rx; ly[0] = -ry * 0.72f;
    lx[1] = rx * 0.84f; ly[1] = -ry * 0.40f;
    lx[2] = rx * 0.52f; ly[2] = ry;
    lx[3] = -rx * 0.68f; ly[3] = ry * 0.58f;
    for (i = 0; i < 4; i++) {
        px[i] = cx + lx[i] * c - ly[i] * s;
        py[i] = cy + lx[i] * s + ly[i] * c;
    }
    return emit(out, n, cap, px, py, r, g, b, a);
}

/* Vomi (vert Jell-O déjà au jeu) et flaque brune (mêmes bruns que la flaque Gilligan),
   traînée derrière les figurines qui tombent sans fin. */
static int emit_menu_mess(BfArtQuad *out, int n, int cap, float cx, float cy, float fh, float vox,
                          float t, unsigned e) {
    int i;
    for (i = 0; i < 9; i++) {
        float k = (float)i / 9.0f;
        float py = cy - fh * 0.20f - k * fh * 0.95f;
        float px = cx + sinf(t * 3.1f + (float)i * 0.7f + (float)e) * vox * (1.1f + 2.4f * k);
        float rot = t * 0.8f + (float)i;
        float life = 0.82f * (1.0f - k);
        n = emit_blob(out, n, cap, px, py, vox * (1.5f + 2.2f * k), vox * (2.4f + 1.2f * k), rot,
                      0.12f, 0.42f, 0.10f, life * 0.55f);
        n = emit_blob(out, n, cap, px, py - vox * 0.3f, vox * (1.1f + 1.4f * k), vox * (1.8f + k), rot + 0.4f,
                      0.30f, 0.95f, 0.35f, life);
        n = emit_blob(out, n, cap, px - vox * 0.2f, py - vox * 0.8f, vox * (0.45f + 0.3f * k), vox * 0.35f, rot,
                      0.78f, 1.0f, 0.72f, life * 0.7f);
        if ((i % 3) == 0) {
            n = emit_blob(out, n, cap, px + vox * 1.4f, py + vox * 0.6f, vox * 1.3f, vox * 0.9f, rot * 1.3f,
                          0.48f, 0.30f, 0.10f, 0.9f);
            n = emit_blob(out, n, cap, px + vox * 0.4f, py + vox * 0.2f, vox * 0.7f, vox * 0.45f, rot,
                          0.66f, 0.46f, 0.20f, 0.85f);
        }
    }
    n = emit_blob(out, n, cap, cx, cy + fh * 0.15f, vox * 4.2f, vox * 1.3f, 0.2f, 0.26f, 0.15f, 0.05f, 0.72f);
    n = emit_blob(out, n, cap, cx - vox, cy + fh * 0.05f, vox * 1.6f, vox * 0.45f, 0.4f, 1.0f, 0.95f, 0.85f, 0.28f);
    return n;
}

static int diamond(BfArtQuad *out, int n, int cap, float x, float y, float s, float r, float g, float b, float a) {
    float px[4], py[4];
    px[0] = x; py[0] = y - s; px[1] = x + s; py[1] = y; px[2] = x; py[2] = y + s; px[3] = x - s; py[3] = y;
    return emit(out, n, cap, px, py, r, g, b, a);
}


/* Cube / tétromino projeté avec la même Cam que les têtes, trié par profondeur. */
static int emit_spin_piece(BfArtQuad *out, int n, int cap, float cx, float cy, float cell, float yaw, float pitch,
                           float squash, const int *xs, const int *ys, int np, uint32_t col) {
    Cam c;
    int ci, i;
    float mx = 0, my = 0;
    if (np <= 0 || cell < 0.4f) return n;
    if (n >= cap) {
        /* La pièce entière serait coupée : compter au moins un quad perdu. */
        noter_quad_perdu();
        return n;
    }
    if (squash < 0.55f) squash = 0.55f;
    g_nf = 0;
    c.cy = cosf(yaw);
    c.sy = sinf(yaw);
    c.cp = cosf(pitch);
    c.sp = sinf(pitch);
    c.ox = cx;
    c.oy = cy;
    c.vox = cell;
    c.hh = 0;
    for (ci = 0; ci < np; ci++) {
        mx += (float)xs[ci];
        my += (float)ys[ci];
    }
    mx /= (float)np;
    my /= (float)np;
    for (ci = 0; ci < np; ci++) {
        float x0 = ((float)xs[ci] - mx) - 0.5f;
        float y0 = (((float)(-(ys[ci])) + my) - 0.5f) * squash;
        add_box(&c, x0, y0, -0.5f, x0 + 1.0f, y0 + squash, 0.5f, col, 0);
    }
    qsort(g_faces, (size_t)g_nf, sizeof(Face), cmp_face);
    for (i = 0; i < g_nf; i++)
        n = emit(out, n, cap, g_faces[i].x, g_faces[i].y, g_faces[i].r, g_faces[i].g, g_faces[i].b, 1.0f);
    return n;
}

int bf_menu_fall(float t, float W, float H, float unit, float spawn_y, BfArtQuad *out, int cap) {
    /* 6 membres de la famille + 3 tétrominos, 8 colonnes virtuelles, une libre au hasard. */
    enum { NFIG = 6, NBLK = 3, NENT = NFIG + NBLK, NCOL = 8 };
    static const int who[NFIG] = {BF_CHAR_HUGO, BF_CHAR_SAM, BF_CHAR_MAXIME, BF_CHAR_OWEN, BF_CHAR_FILOU, BF_CHAR_HELENE};
    static const int pieces[NBLK] = {BF_PIECE_BARRE, BF_PIECE_TE, BF_PIECE_ESSE};
    float period[NENT], phase[NENT], vox, fw, fh, travel, origin;
    int i, n = 0, e;
    int col_memo[NENT * 256];
    if (W < 16 || H < 16 || !out || cap <= 0) return 0;
    (void)unit;
    if (!(t == t) || t < 0.0f) t = 0.0f;
    if (spawn_y < 0.0f) spawn_y = 0.0f;
    if (spawn_y > H * 0.85f) spawn_y = H * 0.85f;
    vox = (W / (float)NCOL) / 36.0f;
    if (H / (BF_FIGURE_H * 3.6f) < vox) vox = H / (BF_FIGURE_H * 3.6f);
    vox = floorf(vox * 2.0f) * 0.5f;
    if (vox < 1.0f) vox = 1.0f;
    fw = PW * vox;
    fh = BF_FIGURE_H * vox;
    /* Entrée par le haut de l'écran (pieds d'abord), sortie par le bas (tête en dernier), recyclage infini. */
    (void)spawn_y;
    origin = -fh * 1.20f;
    travel = H + fh * 2.40f;
    if (travel < fh) travel = fh;
    for (e = 0; e < NENT; e++) {
        period[e] = (e < NFIG) ? (8.0f + 1.1f * (float)e) : (9.0f + 1.0f * (float)(e - NFIG));
        phase[e] = (e < NFIG) ? ((float)e * 3.1f) : (1.7f + (float)(e - NFIG) * 4.3f);
    }
    for (i = 0; i < NENT * 256; i++) col_memo[i] = -1;

    /* Colonne à la réapparition : parmi les colonnes libres à cet instant, tirage déterministe. */
    /* Forward declaration via nested function is not C — use a loop with memo filled on demand. */
#define COL_AT(E, KC) col_memo[(E) * 256 + ((KC) < 0 ? 0 : ((KC) > 255 ? 255 : (KC)))]

    /* Fill memo in increasing spawn-time order for cycles that can affect time t (and a little after). */
    {
        int filled = 0, guard;
        for (guard = 0; guard < NENT * 80 && filled < NENT * 20; guard++) {
            int best_e = -1, best_kc = 0;
            float best_ts = 1e18f;
            for (e = 0; e < NENT; e++) {
                int maxk = (int)floorf((t + 0.5f + phase[e]) / period[e]) + 1;
                int kc;
                if (maxk > 255) maxk = 255;
                for (kc = 0; kc <= maxk; kc++) {
                    float ts;
                    if (COL_AT(e, kc) >= 0) continue;
                    ts = (float)kc * period[e] - phase[e];
                    /* only assign when all earlier occupants are known: we pick the globally earliest unassigned spawn */
                    if (ts < best_ts || (ts == best_ts && e < best_e)) {
                        best_ts = ts;
                        best_e = e;
                        best_kc = kc;
                    }
                    break; /* first missing cycle for this entity; later ones wait */
                }
            }
            if (best_e < 0) break;
            {
                int used = 0, o, pick, c, kfree = 0, frees[NCOL];
                float ts = best_ts;
                for (o = 0; o < NENT; o++) if (o != best_e) {
                    float ph = (ts + phase[o] - 0.0001f) / period[o];
                    int okc;
                    float ou;
                    if (ph < 0.0f) continue;
                    okc = (int)floorf(ph);
                    ou = ph - (float)okc;
                    if (okc < 0 || okc > 255) continue;
                    if (ou < 0.90f && COL_AT(o, okc) >= 0) used |= 1 << COL_AT(o, okc);
                }
                for (c = 0; c < NCOL; c++)
                    if (!(used & (1 << c))) frees[kfree++] = c;
                if (kfree <= 0) {
                    for (c = 0; c < NCOL; c++) frees[kfree++] = c;
                }
                pick = (int)(hash32(0xC01Au + (uint32_t)best_e * 104729u + (uint32_t)best_kc * 7919u) % (uint32_t)kfree);
                COL_AT(best_e, best_kc) = frees[pick];
                filled++;
            }
        }
    }

    for (e = 0; e < NENT; e++) {
        /* Période (donc vitesse) nouvelle à chaque descente, déterministe. */
        int kc = 0, col, p, guard;
        float acc = 0.0f, per, u, cx, cy, since, teff;
        float band = 0.20f * W;
        uint32_t hx;
        teff = t + phase[e];
        if (teff < 0.0f) teff = 0.0f;
        for (guard = 0; guard < 256; guard++) {
            per = period[e] * (0.62f + 0.76f * hash01(0xA11Eu + (uint32_t)e * 131u + (uint32_t)kc * 9176u));
            if (per < 2.5f) per = 2.5f;
            if (acc + per > teff) break;
            acc += per;
            kc++;
        }
        per = period[e] * (0.62f + 0.76f * hash01(0xA11Eu + (uint32_t)e * 131u + (uint32_t)kc * 9176u));
        if (per < 2.5f) per = 2.5f;
        u = (teff - acc) / per;
        if (u < 0.0f) u = 0.0f;
        if (u > 1.0f) u = 1.0f;
        col = COL_AT(e, kc > 255 ? 255 : kc);
        if (col < 0) col = (e * 3 + kc * 5) % NCOL;
        /* Bandes latérales : pas de chevauchement du slogan, entrée par le haut de l'écran. */
        hx = hash32(0x51DEu + (uint32_t)e * 104729u + (uint32_t)kc * 7919u);
        if (hx & 1u)
            cx = 0.03f * W + band * ((hx >> 8) & 0xFFFFu) / 65535.0f;
        else
            cx = W - 0.03f * W - band + band * ((hx >> 16) & 0xFFFFu) / 65535.0f;
        cy = origin + u * travel;
        since = u * per;
        (void)col;

        if (e < NFIG) {
            uint32_t tc = trail_color(who[e]);
            float tr = ((tc >> 16) & 255) / 255.0f, tg = ((tc >> 8) & 255) / 255.0f, tb = (tc & 255) / 255.0f;
            BfFaceMood m;
            int expr;
            float yaw, pitch, bob;
            /* Signature retenue, d'après les textes (strings.c). Corps raide, bras en l'air. */
            switch (who[e]) {
            case BF_CHAR_HUGO:
                /* casque, jase à dix mètres, craint Laurie (intro L100, quip L103) */
                expr = BF_FACE_WINCE;
                yaw = 0.05f * sinf(t * 0.7f);
                pitch = 0.16f + 0.05f * ((sinf(t * 5.5f) > 0.92f) ? -0.8f : 0.0f); /* petit sursaut */
                bob = (sinf(t * 5.5f) > 0.92f) ? vox * 1.2f : 0.0f;
                break;
            case BF_CHAR_SAM:
                /* toucan qui lui sort de la tête (intro L117) */
                expr = BF_FACE_CHEER;
                yaw = 0.22f * sinf(t * 1.6f + 0.4f); /* le toucan picore / bascule */
                pitch = 0.18f + 0.06f * sinf(t * 2.1f);
                bob = 0.0f;
                break;
            case BF_CHAR_MAXIME:
                /* vapote, le nuage fait pchhh (intro L107-108) */
                expr = BF_FACE_PROUD;
                yaw = 0.10f * sinf(t * 0.55f);
                pitch = 0.14f;
                bob = 0.35f * vox * sinf(t * 0.8f);
                break;
            case BF_CHAR_OWEN:
                /* travailleur social, ferme le dossier, fier (rôle L91, quip L137) */
                expr = BF_FACE_PROUD;
                yaw = 0.04f * sinf(t * 0.45f);
                pitch = 0.18f + 0.10f * sinf(t * 0.9f); /* hochement calme */
                bob = 0.0f;
                break;
            case BF_CHAR_FILOU:
                /* hurle de joie, queue en hélice, gratte (intro L127, quip L130, L132) */
                expr = BF_FACE_HOWL;
                yaw = 0.08f * sinf(t * 2.4f);
                pitch = 0.22f;
                bob = vox * 0.9f * fabsf(sinf(t * 6.0f)); /* gratte / trépigne */
                break;
            case BF_CHAR_HELENE:
            default:
                /* arrive avec la tourtière, petits plats (intro L142, quip L145) */
                expr = BF_FACE_CHEER;
                yaw = 0.06f * sinf(t * 0.65f);
                pitch = 0.17f;
                bob = 0.25f * vox * sinf(t * 1.1f);
                break;
            }
            /* McTwist / backflip / pirouette : tours complets, départ et arrivée debout
               (pieds vers le bas), afin d'entrer par les pieds et de sortir la tête en dernier. */
            {
                float flips = (hash32(0xF11Fu + (uint32_t)e * 17u + (uint32_t)kc) & 1u) ? 2.0f : 1.0f;
                float twists = (hash32(0xF22Fu + (uint32_t)e * 19u + (uint32_t)kc) & 1u) ? 2.0f : 1.5f;
                float tw = u * u * (3.0f - 2.0f * u); /* easing doux aux extrémités */
                yaw += 2.0f * PI_F * twists * tw;
                pitch += 2.0f * PI_F * flips * tw;
                /* Agitation des bras et des jambes (phase continue). */
                bob += vox * 1.1f * sinf(t * 11.0f + (float)e);
                yaw += 0.18f * sinf(t * 9.0f + (float)e * 1.7f);
                pitch += 0.12f * sinf(t * 13.0f + (float)e);
            }
            /* traînée de fumée, au-dessus (ils tombent depuis le titre) */
            for (p = 0; p < 12; p++) {
                float k = (float)p / 12.0f;
                float py = cy - fh * 0.55f - (float)p * vox * 3.2f;
                float px = cx + sinf(t * 1.7f + (float)p * 0.9f + (float)e) * vox * (1.0f + 3.0f * k);
                float s = vox * (2.2f + 3.6f * k);
                float a = 0.30f * (1.0f - k);
                float qx[4], qy[4];
                if (py < spawn_y - s) break; /* la fumée naît sous le titre */
                qx[0] = px - s; qy[0] = py - s; qx[1] = px + s; qy[1] = py - s;
                qx[2] = px + s; qy[2] = py + s; qx[3] = px - s; qy[3] = py + s;
                n = emit(out, n, cap, qx, qy, tr, tg, tb, a);
            }
            if (since < 0.55f) {
                float ev = since / 0.55f;
                int s;
                for (s = 0; s < 8; s++) {
                    float ang = (float)s * (2.0f * PI_F / 8.0f) + (float)e;
                    float rad = fw * (0.18f + 0.40f * ev);
                    n = diamond(out, n, cap, cx + cosf(ang) * rad, origin + sinf(ang) * rad * 0.35f,
                                vox * (1.4f + 1.0f * (1.0f - ev)), 1.0f, 0.93f, 0.45f, 0.75f * (1.0f - ev));
                }
            }
            bf_face_mood_make(who[e], expr, t + (float)e, 0.48f, &m);
            n += bf_voxel_figure(&m, 1, cx, cy + bob, vox, yaw, pitch, 1.0f, out + n, cap - n);
            n = emit_menu_mess(out, n, cap, cx, cy + bob, fh, vox, t, (unsigned)e);

            if (who[e] == BF_CHAR_MAXIME) {
                /* nuage de vape « pchhh » à intervalles */
                float cycle = frac01(t * 0.55f + 0.17f);
                if (cycle < 0.45f) {
                    float life = cycle / 0.45f;
                    int puff;
                    float mx = cx + yaw * vox * 8.0f, my = cy - fh * 0.18f;
                    for (puff = 0; puff < 5; puff++) {
                        float k = (float)puff / 5.0f + life * 0.35f;
                        float px = mx + k * vox * 7.0f + sinf(t * 3.0f + (float)puff) * vox;
                        float py = my - k * vox * 5.0f;
                        float s = vox * (1.4f + 3.0f * k);
                        float a = 0.28f * (1.0f - life) * (1.0f - k);
                        n = diamond(out, n, cap, px, py, s, 0.82f, 0.88f, 0.90f, a);
                    }
                }
            }
            if (who[e] == BF_CHAR_FILOU) {
                /* queue en hélice (quip L130) */
                int s;
                for (s = 0; s < 6; s++) {
                    float ang = t * 7.0f + (float)s * 0.7f;
                    float px = cx + fw * 0.42f + cosf(ang) * vox * (1.2f + 0.35f * (float)s);
                    float py = cy + fh * 0.22f + (float)s * vox * 1.1f + sinf(ang) * vox * 1.3f;
                    n = diamond(out, n, cap, px, py, vox * (1.3f - 0.1f * (float)s), 0.95f, 0.94f, 0.90f, 0.95f);
                }
            }
            if (who[e] == BF_CHAR_HELENE) {
                /* petite tourtière portée devant elle (intro L142, quip L145) */
                float dx = cx + vox * 2.0f, dy = cy + fh * 0.12f + bob;
                float rx = vox * 5.2f, ry = vox * 2.4f;
                float qx[4], qy[4];
                qx[0] = dx - rx; qy[0] = dy; qx[1] = dx; qy[1] = dy - ry;
                qx[2] = dx + rx; qy[2] = dy; qx[3] = dx; qy[3] = dy + ry * 0.55f;
                n = emit(out, n, cap, qx, qy, 0.45f, 0.28f, 0.12f, 0.95f);
                qx[0] = dx - rx * 0.72f; qy[0] = dy - ry * 0.15f;
                qx[1] = dx; qy[1] = dy - ry * 0.72f;
                qx[2] = dx + rx * 0.72f; qy[2] = dy - ry * 0.15f;
                qx[3] = dx; qy[3] = dy + ry * 0.15f;
                n = emit(out, n, cap, qx, qy, 0.82f, 0.62f, 0.28f, 0.95f);
            }
        } else {
            /* Tétrominos 3D (mêmes cubes éclairés que les têtes), rotation perpétuelle sur 2 axes. */
            int piece = pieces[e - NFIG], xs[4], ys[4], np;
            float rgb[3];
            uint32_t col;
            float yaw = t * (0.95f + 0.12f * (float)e) + (float)e * 1.3f;
            float pitch = t * (0.62f + 0.09f * (float)e) + (float)e * 0.7f;
            np = bf_piece_cells(piece, 0, xs, ys);
            bf_piece_rgb(piece, 0, rgb);
            col = ((uint32_t)(clamp01(rgb[0]) * 255.0f) << 16) |
                  ((uint32_t)(clamp01(rgb[1]) * 255.0f) << 8) |
                  (uint32_t)(clamp01(rgb[2]) * 255.0f);
            /* Pendant la chute (et au bas de l'écran), le tétromino se brise en cubes qui dérivent. */
            {
                float shatter = 0.0f;
                if (u > 0.58f) {
                    float s = (u - 0.58f) / 0.42f;
                    shatter = s * s * (3.0f - 2.0f * s);
                }
                if (shatter < 0.08f) {
                    n = emit_spin_piece(out, n, cap, cx, cy, vox * 3.4f, yaw, pitch, 1.0f, xs, ys, np, col);
                } else {
                    int ci;
                    float cell = vox * 3.4f;
                    for (ci = 0; ci < np; ci++) {
                        float ox = ((float)xs[ci] - 1.0f) * cell * (1.0f + 2.2f * shatter);
                        float oy = ((float)ys[ci] - 1.0f) * cell * (1.0f + 2.2f * shatter);
                        float jx = (hash01(0xC0BBu + (uint32_t)e * 13u + (uint32_t)kc * 7u + (uint32_t)ci) - 0.5f) * cell * 6.0f * shatter;
                        float jy = shatter * shatter * cell * 14.0f + (hash01(0xC1CCu + (uint32_t)ci * 9u) - 0.3f) * cell * 4.0f * shatter;
                        float y2 = yaw + shatter * (1.7f + 0.9f * (float)ci);
                        float p2 = pitch + shatter * (2.1f + 0.6f * (float)ci);
                        n = emit_spin_piece(out, n, cap, cx + ox + jx, cy + oy + jy, cell * (1.0f - 0.15f * shatter), y2, p2, 1.0f, xs + ci, ys + ci, 1, col);
                    }
                }
            }
        }
    }
#undef COL_AT
    return n;
}

/* Répulsion des briques de cadre : mode doux (défaut, tests) ou fort (menu principal) :
   zone circulaire autour du curseur, poussée radiale décroissante avec la distance,
   retour par ressort amorti quand le curseur s'éloigne. */
static float g_brick_radius = 78.0f;
static float g_brick_push = 14.0f;
static float g_brick_k = 18.0f;
static float g_brick_damp = 9.0f;

enum { BF_BRICK_CAP = 8192 };
static struct {
    float hx, hy, x, y, vx, vy, seen, lt;
} g_bricks[BF_BRICK_CAP];
static int g_brick_used = 0;
static int g_brick_evicted = 0;
static float g_brick_prev = -1.0f;

void bf_ui_brick_stats(int *used, int *evicted) {
    if (used) *used = g_brick_used;
    if (evicted) *evicted = g_brick_evicted;
}

void bf_ui_brick_repel_mode(int strong) {
    if (strong) {
        g_brick_radius = 210.0f;
        g_brick_push = 70.0f;
        g_brick_k = 20.0f;
        g_brick_damp = 6.5f;
    } else {
        g_brick_radius = 78.0f;
        g_brick_push = 14.0f;
        g_brick_k = 18.0f;
        g_brick_damp = 9.0f;
    }
}

void bf_ui_brick_offset(float hx, float hy, float mx, float my, float t, float *ox, float *oy) {
    /* BF_BRICK_CAP (8192) : menu d'accueil Retina (cadres + rangées du menu STYLE,
       une brique tous les ~12 px). En dessous, la brique la plus ancienne était
       réécrite à chaque image : ressort remis au repos, puis un pas, d'où le
       scintillement en parcourant les styles. */
    float dt, dx, dy, dist, push, tx, ty, k, damp;
    float radius = g_brick_radius;
    float max_push = g_brick_push;
    float tremble_x, tremble_y, ripple_x, ripple_y, s, omega, wave, nx, ny, nlen;
    int i, slot = -1;
    int integrate;
    if (!ox || !oy) return;
    if (!(t == t) || t < 0.0f) t = 0.0f;
    /* Un seul pas d'intégration par cadre (dt=0 si même t) : pas de double intégration. */
    integrate = 0;
    dt = 0.0f;
    if (g_brick_prev < 0.0f) {
        g_brick_prev = t;
    } else if (t > g_brick_prev + 1.0e-6f) {
        g_brick_prev = t;
        {
            int w = 0;
            for (i = 0; i < g_brick_used; i++) {
                if (t - g_bricks[i].seen < 0.25f) {
                    if (w != i) g_bricks[w] = g_bricks[i];
                    w++;
                }
            }
            g_brick_used = w;
        }
    } else {
        dt = 0.0f;
    }
    for (i = 0; i < g_brick_used; i++) {
        if (fabsf(g_bricks[i].hx - hx) < 0.6f && fabsf(g_bricks[i].hy - hy) < 0.6f) {
            slot = i;
            break;
        }
    }
    if (slot < 0) {
        if (g_brick_used >= BF_BRICK_CAP) {
            g_brick_evicted++;
            slot = 0;
            for (i = 1; i < g_brick_used; i++)
                if (g_bricks[i].seen < g_bricks[slot].seen) slot = i;
        } else {
            slot = g_brick_used++;
        }
        g_bricks[slot].hx = hx;
        g_bricks[slot].hy = hy;
        g_bricks[slot].x = hx;
        g_bricks[slot].y = hy;
        g_bricks[slot].vx = 0;
        g_bricks[slot].vy = 0;
        g_bricks[slot].lt = t;
    }
    /* Intégration par brique (et non une seule fois par cadre) : chaque brique avance
       d'un pas de ressort dès que le temps a progressé depuis SA dernière intégration. */
    if (t > g_bricks[slot].lt + 1.0e-6f) {
        dt = t - g_bricks[slot].lt;
        if (dt > 0.12f) dt = 0.016f;
        g_bricks[slot].lt = t;
        integrate = 1;
    }
    g_bricks[slot].hx = hx;
    g_bricks[slot].hy = hy;
    g_bricks[slot].seen = t;
    if (integrate) {
        int has_mouse = (mx == mx && my == my && mx > -10000.0f && my > -10000.0f);
        tx = hx;
        ty = hy;
        if (has_mouse) {
            dx = hx - mx;
            dy = hy - my;
            dist = sqrtf(dx * dx + dy * dy);
            if (dist < 1.0f) dist = 1.0f;
            push = 0.0f;
            if (dist < radius) {
                float w = (radius - dist) / radius;
                w = w * w * (3.0f - 2.0f * w);
                push = w * max_push;
            }
            tx = hx + dx / dist * push;
            ty = hy + dy / dist * push;
        }
        k = g_brick_k;
        damp = g_brick_damp;
        g_bricks[slot].vx += ((tx - g_bricks[slot].x) * k - g_bricks[slot].vx * damp) * dt;
        g_bricks[slot].vy += ((ty - g_bricks[slot].y) * k - g_bricks[slot].vy * damp) * dt;
        g_bricks[slot].x += g_bricks[slot].vx * dt;
        g_bricks[slot].y += g_bricks[slot].vy * dt;
        if (!has_mouse || (fabsf(g_bricks[slot].x - hx) < 0.04f && fabsf(g_bricks[slot].y - hy) < 0.04f
                && fabsf(g_bricks[slot].vx) < 0.04f && fabsf(g_bricks[slot].vy) < 0.04f
                && fabsf(tx - hx) < 0.01f && fabsf(ty - hy) < 0.01f)) {
            if (fabsf(g_bricks[slot].x - hx) < 0.15f && fabsf(g_bricks[slot].y - hy) < 0.15f
                    && fabsf(g_bricks[slot].vx) < 0.2f && fabsf(g_bricks[slot].vy) < 0.2f) {
                g_bricks[slot].x = hx;
                g_bricks[slot].y = hy;
                g_bricks[slot].vx = 0;
                g_bricks[slot].vy = 0;
            }
        }
    }
    /* (a) Tremblement d'origine, analytique, amplitude × TREMBLE_GAIN. */
    tremble_x = BF_BRICK_TREMBLE_GAIN * 1.6f * sinf(t * 1.65f + hx * 0.045f + hy * 0.033f);
    tremble_y = BF_BRICK_TREMBLE_GAIN * 1.3f * sinf(t * 1.85f + hx * 0.03f + hy * 0.05f + 0.7f);
    /* (b) Ondulation voyageuse, analytique (période ~2.2 s, A ~2.2 pt). */
    omega = 6.28318530718f / 2.2f;
    s = hx * 0.085f + hy * 0.085f;
    wave = 2.2f * sinf(omega * t + s);
    nx = sinf(hx * 0.017f + hy * 0.009f);
    ny = cosf(hx * 0.013f + hy * 0.019f);
    nlen = sqrtf(nx * nx + ny * ny);
    if (nlen < 0.2f) { nx = 1.0f; ny = 0.0f; nlen = 1.0f; }
    ripple_x = nx / nlen * wave;
    ripple_y = ny / nlen * wave;
    /* (c) Bulle-ressort déjà dans g_bricks[slot].x/y. Les trois se somment. */
    *ox = g_bricks[slot].x + tremble_x + ripple_x;
    *oy = g_bricks[slot].y + tremble_y + ripple_y;
}


int bf_menu_decor(float t, float W, float H, float unit, BfArtQuad *out, int cap) {
    enum { N = 14 };
    /* Formes : barre, té, esse, carré, elle, plus une petite marche de 3 cubes. */
    static const int shape[6][4][2] = {
        {{0, 0}, {1, 0}, {2, 0}, {3, 0}},
        {{0, 0}, {1, 0}, {2, 0}, {1, 1}},
        {{0, 0}, {1, 0}, {1, 1}, {2, 1}},
        {{0, 0}, {1, 0}, {0, 1}, {1, 1}},
        {{0, 0}, {0, 1}, {0, 2}, {1, 2}},
        {{0, 0}, {1, 0}, {2, 0}, {2, 1}}
    };
    static const int ncell[6] = {4, 4, 4, 4, 4, 4};
    static const uint32_t pal[6] = {0x2E6BFFu, 0x2AD04Cu, 0xE83030u, 0xF0C21Au, 0xF07814u, 0x2BC4D8u};
    /* Voies horizontales seulement : la chute verticale va du haut vers le bas de l'écran. */
    static const float home_x[N] = {
        0.07f, 0.13f, 0.90f, 0.93f,
        0.05f, 0.82f, 0.48f, 0.74f,
        0.26f, 0.96f, 0.18f, 0.62f,
        0.38f, 0.86f
    };
    int i, xs[4], ys[4], np, order[N], n = 0;
    float depth[N], cell0, extent;
    if (W < 16 || H < 16 || !out || cap <= 0) return 0;
    (void)unit;
    if (!(t == t) || t < 0.0f) t = 0.0f;
    cell0 = (W < H ? W : H) / 38.0f;
    if (cell0 < 8.0f) cell0 = 8.0f;
    if (cell0 > 28.0f) cell0 = 28.0f;
    /* Marge : la pièce (diagonale + rotation) est entièrement hors écran
       avant de naître et après avoir disparu sous le dernier pixel. */
    extent = cell0 * 5.5f;
    for (i = 0; i < N; i++) {
        float period = 6.2f + 2.4f * (float)(i % 5);
        float u = frac01(t / period + (float)i * 0.17f);
        /* y croît vers le bas, linéaire, sans rebond ni remontée. */
        float y = -extent + u * (H + 2.0f * extent);
        depth[i] = y;
        order[i] = i;
    }
    for (i = 0; i < N - 1; i++) {
        int j;
        for (j = i + 1; j < N; j++) {
            if (depth[order[j]] < depth[order[i]]) {
                int tmp = order[i];
                order[i] = order[j];
                order[j] = tmp;
            }
        }
    }
    for (i = 0; i < N; i++) {
        int id = order[i];
        int kind = id % 6;
        float period = 6.2f + 2.4f * (float)(id % 5);
        float u = frac01(t / period + (float)id * 0.17f);
        float y = -extent + u * (H + 2.0f * extent);
        float yaw = t * (0.72f + 0.13f * (float)id) + (float)id * 1.1f;
        float pitch = t * (0.48f + 0.09f * (float)id) + (float)id * 0.8f;
        int k;
        np = ncell[kind];
        for (k = 0; k < np; k++) {
            xs[k] = shape[kind][k][0];
            ys[k] = shape[kind][k][1];
        }
        n = emit_spin_piece(out, n, cap, home_x[id] * W, y, cell0, yaw, pitch, 1.0f, xs, ys, np, pal[kind]);
    }
    return n;
}

/* ---------- grosse tête de l'orateur en jeu ---------- */

int bf_speaker_head(const BfFaceMood *m, float on, float off, float x, float y, float w, float h, BfArtQuad *out,
                    int cap) {
    float vox, cx, cy, slide = 0, yaw, e;
    if (!m || !out || cap <= 0 || w < 16 || h < 16 || m->who < BF_CHAR_HUGO || m->who > BF_CHAR_HELENE) return 0;
    if (off >= 0.40f) return 0;
    vox = w / 30.0f;
    if (h / 30.0f < vox) vox = h / 30.0f;
    vox = floorf(vox * 2.0f) * 0.5f;
    if (vox < 1.0f) vox = 1.0f;
    cx = x + w * 0.5f;
    cy = y + h * 0.5f;
    if (on < 0.55f) {
        /* entrée en glissant depuis la gauche, avec un petit rebond */
        float u = on / 0.55f, c1 = 1.70158f, c3 = c1 + 1.0f;
        e = 1.0f + c3 * powf(u - 1.0f, 3.0f) + c1 * powf(u - 1.0f, 2.0f);
        slide = -(x + w) * (1.0f - e);
    }
    if (off >= 0) {
        float u = off / 0.40f;
        slide = -(x + w) * u * u;
    }
    yaw = 0.30f * sinf(m->time * 1.3f);
    cy += sinf(m->time * 2.1f) * vox * 0.6f;
    if (m->expr == BF_FACE_TALK) cy += fabsf(sinf(m->time * 7.0f)) * vox * -0.5f;
    return bf_voxel_figure(m, 0, cx + slide, cy, vox, yaw, 0.12f, 1.0f, out, cap);
}

float bf_ui_glow(float t) {
    float s = 0.5f + 0.5f * sinf(2.0f * PI_F * 0.85f * t);
    return s * s * (3.0f - 2.0f * s);
}
