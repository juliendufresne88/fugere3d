/* Grand titre graphique « Bloc Fugère 3D » de l'écran titre.
 *
 *  - « BLOC » : texte de la police bitmap (teinte d'accent du moteur), deux fois plus grand.
 *  - Le tiret est un joint ; sa braise rougeoie du côté de « Fugère ».
 *  - « Fugère » (deux fois plus grand) est écrit en lettres attachées (cursive) faites de bouffées de boucane
 *    qui ondulent, avec trois plans de profondeur (parallaxe), des volutes qui montent,
 *    se dissipent et se renouvellent, et un filet qui part de la braise et compose le mot.
 *  - « 3D » est plus grand que le reste du titre : blocs biseautés bleus, verts et rouges
 *    (graine fixe). Toutes les 3 à 5 s, un cycle d'animations variées (ordre non répétitif) :
 *    vague-domino, pulsation, éclat partiel vers le PAF, entrée en tétrominos, cascade de
 *    couleurs, gelée, balayage lumineux, ligne qui clignote. Au moins ~85 % des blocs
 *    restent en place ; le 3 et le D restent lisibles.
 *  - Derrière le 3D : une explosion style onomatopée des années 60 (bulle étoilée jaune
 *    et rouge, contour noir, ombre portée) qui pulse et tourne, avec « PAF! ».
 *
 * Tout est produit en rectangles pleins, pour réutiliser les quads d'interface des deux
 * moteurs (Direct3D 11 et Metal). Animation basée sur le temps t (secondes). */
#include "blocfugeur.h"

#include <limits.h>
#include <math.h>
#include <string.h>

#define PI_F 3.14159265f

typedef struct Art {
    BfArtRect *out;
    int cap;
    int n;
} Art;

static int g_title_art_perdus;

int bf_logo_art_perdus(void) { return g_title_art_perdus; }
void bf_logo_art_perdus_reset(void) { g_title_art_perdus = 0; }

static float clamp01(float x) { return x < 0.0f ? 0.0f : (x > 1.0f ? 1.0f : x); }

static void rect(Art *a, float x, float y, float w, float h, float r, float g, float b, float al, int tint) {
    BfArtRect *o;
    if (w <= 0.0f || h <= 0.0f || al <= 0.002f) return;
    if (a->n >= a->cap) {
        if (g_title_art_perdus < INT_MAX) g_title_art_perdus++;
        return;
    }
    if (al > 1.0f) al = 1.0f;
    o = &a->out[a->n++];
    o->x = x;
    o->y = y;
    o->w = w;
    o->h = h;
    o->r = clamp01(r);
    o->g = clamp01(g);
    o->b = clamp01(b);
    o->a = al;
    o->tint = tint;
}

static uint32_t hash32(uint32_t x) {
    x ^= x >> 16;
    x *= 0x7feb352dU;
    x ^= x >> 15;
    x *= 0x846ca68bU;
    x ^= x >> 16;
    return x;
}

static float hash01(uint32_t x) { return (float)(hash32(x) & 0xFFFFu) / 65535.0f; }

static float frac01(float x) { return x - floorf(x); }


/* Disque approché par des bandes horizontales (bouffée de boucane, halo). */
static void disc(Art *a, float cx, float cy, float rad, float r, float g, float b, float al, int strips) {
    int i;
    if (rad <= 0.05f) return;
    if (strips < 2) strips = 2;
    for (i = 0; i < strips; i++) {
        float y0 = -rad + (2.0f * rad) * (float)i / (float)strips;
        float hh = (2.0f * rad) / (float)strips;
        float ym = y0 + hh * 0.5f;
        float half = sqrtf(rad * rad - ym * ym);
        rect(a, cx - half, cy + y0, half * 2.0f, hh + 0.02f, r, g, b, al, BF_ART_TINT_NONE);
    }
}

/* Texte bitmap de la police du jeu (bf_glyph_rows), un rectangle par suite de pixels. */
static float pixel_text(Art *a, const char *s, float x, float y, float px, float r, float g, float b, float al, int tint) {
    float cx = x;
    while (*s) {
        uint8_t rows[8];
        int row, col;
        uint32_t cp = (uint8_t)*s++;
        if (bf_glyph_rows(cp, rows)) {
            for (row = 0; row < 8; row++) {
                col = 0;
                while (col < 8) {
                    if (rows[row] & (1u << col)) {
                        int start = col;
                        while (col < 8 && (rows[row] & (1u << col))) col++;
                        rect(a, cx + (float)(start - 1) * px, y + (float)(row - 1) * px, (float)(col - start) * px, px, r, g, b,
                             al, tint);
                    } else {
                        col++;
                    }
                }
            }
        }
        cx += 6.0f * px;
    }
    return cx;
}

/* ---------------- Fugère en cursive : tracés (u vers la droite, v vers le haut) ---------------- */
typedef struct P2 {
    float x, y;
} P2;

static const P2 kStroke0[] = {{0.00f, 1.70f}, {0.30f, 1.95f}, {0.90f, 2.05f}, {1.50f, 1.98f}, {2.10f, 2.10f}};
static const P2 kStroke1[] = {{1.35f, 2.00f}, {1.20f, 1.40f}, {1.05f, 0.70f}, {0.85f, 0.15f}, {0.55f, -0.05f}, {0.25f, 0.15f}};
static const P2 kStroke2[] = {
    /* barre du F, puis u */
    {0.75f, 1.00f}, {1.15f, 1.08f}, {1.55f, 1.00f}, {1.85f, 0.95f}, {1.80f, 0.45f}, {1.90f, 0.05f}, {2.20f, 0.00f},
    {2.50f, 0.35f}, {2.62f, 0.95f}, {2.60f, 0.40f}, {2.68f, 0.05f}, {2.95f, 0.10f},
    /* g : panse puis boucle descendante */
    {3.30f, 0.55f}, {3.55f, 0.92f}, {3.30f, 1.02f}, {3.05f, 0.75f}, {3.10f, 0.42f}, {3.40f, 0.40f}, {3.62f, 0.85f},
    {3.60f, 0.20f}, {3.50f, -0.55f}, {3.25f, -0.95f}, {2.98f, -0.80f}, {3.10f, -0.45f}, {3.50f, -0.15f}, {3.95f, 0.15f},
    /* è (e + accent grave à part) : Fugère s'écrit F-u-g-è-r-e. */
    {4.35f, 0.45f}, {4.45f, 0.78f}, {4.25f, 0.92f}, {4.02f, 0.65f}, {4.05f, 0.25f}, {4.30f, 0.02f}, {4.70f, 0.15f},
    /* r */
    {4.95f, 0.25f}, {5.00f, 0.70f}, {5.04f, 0.98f}, {5.22f, 0.70f}, {5.48f, 0.90f}, {5.58f, 0.42f}, {5.62f, 0.06f},
    {5.90f, 0.10f},
    /* e final et queue */
    {6.20f, 0.45f}, {6.32f, 0.80f}, {6.12f, 0.94f}, {5.88f, 0.66f}, {5.90f, 0.25f}, {6.18f, 0.02f}, {6.58f, 0.14f},
    {6.95f, 0.32f}, {7.28f, 0.40f}};

/* Accent grave (\) au-dessus du premier e : « Fugère ». */
static const P2 kStrokeGrave[] = {
    {3.98f, 1.55f}, {4.12f, 1.44f}, {4.26f, 1.33f}, {4.40f, 1.23f}, {4.52f, 1.16f}
};
static const P2 kStrokeGrave2[] = {
    {4.00f, 1.46f}, {4.14f, 1.36f}, {4.28f, 1.26f}, {4.42f, 1.18f}
};

/* « BLOC » + joint + « Fugère » : deux fois plus grands. Le « 3D » et le PAF restent à l'échelle d'origine, décalés. */
#define NAME_SCALE 2.0f
#define FUG_X (110.0f * NAME_SCALE)
#define FUG_BASE (46.0f * NAME_SCALE)
#define FUG_SX (13.0f * NAME_SCALE)
#define FUG_SY (11.0f * NAME_SCALE)
#define EMBER_X (105.5f * NAME_SCALE)
#define EMBER_Y (37.0f * NAME_SCALE)
#define TD_OX ((110.0f + 7.38f * 13.0f) * (NAME_SCALE - 1.0f) + 18.0f)
#define TD_OY ((BF_TITLE_ART_H - 72.0f) * 0.5f)

static P2 to_canvas(P2 p) {
    P2 o;
    o.x = FUG_X + p.x * FUG_SX;
    o.y = FUG_BASE - p.y * FUG_SY;
    return o;
}

static P2 catmull(P2 p0, P2 p1, P2 p2, P2 p3, float t) {
    float t2 = t * t, t3 = t2 * t;
    P2 o;
    o.x = 0.5f * ((2.0f * p1.x) + (-p0.x + p2.x) * t + (2.0f * p0.x - 5.0f * p1.x + 4.0f * p2.x - p3.x) * t2 +
                  (-p0.x + 3.0f * p1.x - 3.0f * p2.x + p3.x) * t3);
    o.y = 0.5f * ((2.0f * p1.y) + (-p0.y + p2.y) * t + (2.0f * p0.y - 5.0f * p1.y + 4.0f * p2.y - p3.y) * t2 +
                  (-p0.y + 3.0f * p1.y - 3.0f * p2.y + p3.y) * t3);
    return o;
}

#define MAX_PATH 1024
typedef struct Path {
    P2 p[MAX_PATH];
    float s[MAX_PATH]; /* abscisse curviligne cumulée */
    int n;
} Path;

/* Ajoute un tracé lissé ; un saut (lever de plume) n'ajoute pas de longueur. */
static void path_add(Path *path, const P2 *pts, int count, int canvas) {
    int i, k;
    const int sub = 8;
    int first = 1;
    for (i = 0; i + 1 < count; i++) {
        P2 p0 = pts[i > 0 ? i - 1 : 0], p1 = pts[i], p2 = pts[i + 1], p3 = pts[i + 2 < count ? i + 2 : count - 1];
        for (k = (i == 0 ? 0 : 1); k <= sub; k++) {
            P2 q = catmull(p0, p1, p2, p3, (float)k / (float)sub);
            if (canvas) q = to_canvas(q);
            if (path->n >= MAX_PATH) return;
            path->p[path->n] = q;
            if (path->n == 0 || first) {
                path->s[path->n] = path->n == 0 ? 0.0f : path->s[path->n - 1] + 0.001f;
            } else {
                float dx = q.x - path->p[path->n - 1].x, dy = q.y - path->p[path->n - 1].y;
                path->s[path->n] = path->s[path->n - 1] + sqrtf(dx * dx + dy * dy);
            }
            first = 0;
            path->n++;
        }
    }
}

static P2 path_at(const Path *path, float s, int *seg_jump) {
    int lo = 0, hi = path->n - 1;
    P2 o;
    float f;
    if (seg_jump) *seg_jump = 0;
    if (s <= 0.0f) return path->p[0];
    if (s >= path->s[path->n - 1]) return path->p[path->n - 1];
    while (hi - lo > 1) {
        int mid = (lo + hi) / 2;
        if (path->s[mid] <= s) lo = mid;
        else hi = mid;
    }
    f = (s - path->s[lo]) / (path->s[hi] - path->s[lo] + 1e-6f);
    if (seg_jump && path->s[hi] - path->s[lo] < 0.01f) *seg_jump = 1;
    o.x = path->p[lo].x + (path->p[hi].x - path->p[lo].x) * f;
    o.y = path->p[lo].y + (path->p[hi].y - path->p[lo].y) * f;
    return o;
}

static void build_word(Path *path) {
    path->n = 0;
    path_add(path, kStroke0, (int)(sizeof(kStroke0) / sizeof(kStroke0[0])), 1);
    path_add(path, kStroke1, (int)(sizeof(kStroke1) / sizeof(kStroke1[0])), 1);
    path_add(path, kStroke2, (int)(sizeof(kStroke2) / sizeof(kStroke2[0])), 1);
    path_add(path, kStrokeGrave, (int)(sizeof(kStrokeGrave) / sizeof(kStrokeGrave[0])), 1);
    path_add(path, kStrokeGrave2, (int)(sizeof(kStrokeGrave2) / sizeof(kStrokeGrave2[0])), 1);
}

static void build_stream(Path *path) {
    static const P2 kStream[] = {{EMBER_X + 0.5f, EMBER_Y - 1.0f}, {EMBER_X + 1.5f, EMBER_Y - 5.0f}, {EMBER_X - 1.0f, EMBER_Y - 9.0f},
                                 {EMBER_X + 0.0f, EMBER_Y - 13.5f}, {EMBER_X + 3.5f, EMBER_Y - 14.0f}, {FUG_X, FUG_BASE - 1.70f * FUG_SY}};
    path->n = 0;
    path_add(path, kStream, (int)(sizeof(kStream) / sizeof(kStream[0])), 0);
}

/* ---------------- Morceaux du dessin ---------------- */

static float burst_scale(float t);

static void draw_burst(Art *a, float t) {
    /* Bulle étoilée irrégulière : contour noir, rouge, cœur jaune ; ombre portée pour le relief. */
    enum { SPIKES = 15 };
    const float cx = 226.0f + TD_OX, cy = 36.0f + TD_OY;
    float pulse = burst_scale(t);
    float rot = t * 0.18f + 0.12f * sinf(t * 0.9f);
    int layer;
    for (layer = 0; layer < 4; layer++) {
        /* 0 = ombre, 1 = contour de fumée (blanc), 2 = rouge feu, 3 = cœur jaune vif. */
        P2 poly[SPIKES * 2];
        float grow = layer == 0 ? 1.08f : layer == 1 ? 1.10f : layer == 2 ? 0.90f : 0.66f;
        float ox = layer == 0 ? 2.6f : 0.0f, oy = layer == 0 ? 2.6f : 0.0f;
        /* Explosion : jaune / feu saturés (jamais rose). Contour = fumée, pas noir. */
        float lr = layer == 0 ? 0.0f : layer == 1 ? 0.96f : layer == 2 ? 1.00f : 1.00f;
        float lg = layer == 0 ? 0.0f : layer == 1 ? 0.96f : layer == 2 ? 0.38f : 0.92f;
        float lb = layer == 0 ? 0.0f : layer == 1 ? 0.98f : layer == 2 ? 0.05f : 0.12f;
        float al = layer == 0 ? 0.40f : layer == 1 ? 0.72f : 1.0f;
        float twist = layer == 3 ? 0.11f : 0.0f;
        float miny = 1e9f, maxy = -1e9f, y;
        int i;
        for (i = 0; i < SPIKES * 2; i++) {
            float ang = rot + twist + (float)i * PI_F / (float)SPIKES + (hash01(900u + (uint32_t)i) - 0.5f) * 0.14f;
            float rad;
            if (i & 1) rad = 21.0f + 3.5f * hash01(300u + (uint32_t)i);
            else rad = 33.0f + 9.0f * hash01(100u + (uint32_t)i);
            rad *= grow * pulse;
            if (layer == 1) rad += 3.2f; /* halo de fumée autour de l'étoile */
            poly[i].x = cx + ox + cosf(ang) * rad * 1.08f;
            poly[i].y = cy + oy + sinf(ang) * rad * 0.94f;
            if (poly[i].y < miny) miny = poly[i].y;
            if (poly[i].y > maxy) maxy = poly[i].y;
        }
        /* Remplissage par balayage (pair-impair) : une bande par rangée. */
        {
            const float step = 1.15f;
            for (y = miny; y < maxy; y += step) {
                float ym = y + step * 0.5f;
                float xs[SPIKES * 2];
                int nx = 0, j, k;
                for (j = 0; j < SPIKES * 2; j++) {
                    P2 p = poly[j], q = poly[(j + 1) % (SPIKES * 2)];
                    if ((p.y <= ym && q.y > ym) || (q.y <= ym && p.y > ym)) {
                        xs[nx++] = p.x + (ym - p.y) * (q.x - p.x) / (q.y - p.y);
                    }
                }
                for (j = 1; j < nx; j++) {
                    float v = xs[j];
                    k = j - 1;
                    while (k >= 0 && xs[k] > v) {
                        xs[k + 1] = xs[k];
                        k--;
                    }
                    xs[k + 1] = v;
                }
                for (j = 0; j + 1 < nx; j += 2) {
                    float shade = 1.0f;
                    if (layer == 3) shade = 1.0f - 0.10f * clamp01((ym - (cy - 20.0f)) / 40.0f); /* léger dégradé = volume */
                    rect(a, xs[j], y, xs[j + 1] - xs[j], step + 0.05f, lr * shade, lg * shade, lb * shade, al, BF_ART_TINT_NONE);
                }
            }
        }
    }
    /* Points de trame façon bande dessinée sur le jaune */
    {
        int i, j;
        for (j = 0; j < 5; j++)
            for (i = 0; i < 7; i++) {
                float dx = -15.0f + (float)i * 5.0f + (float)(j & 1) * 2.5f, dy = -12.0f + (float)j * 6.0f;
                if (dx * dx / (26.0f * 26.0f) + dy * dy / (21.0f * 21.0f) > 1.0f) continue;
                rect(a, cx + dx * pulse, cy + dy * pulse, 1.1f, 1.1f, 1.0f, 0.62f, 0.10f, 0.55f, BF_ART_TINT_NONE);
            }
    }
    /* Volutes de fumée sur le pourtour de l'explosion. */
    {
        int k;
        float pulse = burst_scale(t);
        float rot = t * 0.18f + 0.12f * sinf(t * 0.9f);
        for (k = 0; k < 16; k++) {
            float ang = rot + (float)k * (2.0f * PI_F / 16.0f) + 0.15f * sinf(t * 1.4f + (float)k);
            float rad0 = (34.0f + 5.0f * hash01(400u + (uint32_t)k)) * pulse;
            float px = cx + cosf(ang) * rad0 * 1.10f;
            float py = cy + sinf(ang) * rad0 * 0.96f;
            float pr = (2.0f + 1.6f * hash01(410u + (uint32_t)k)) * (0.85f + 0.15f * pulse);
            float al = 0.28f + 0.16f * hash01(420u + (uint32_t)k);
            disc(a, px, py, pr * 1.35f, 0.98f, 0.98f, 1.00f, al * 0.35f, 4);
            disc(a, px, py, pr, 1.00f, 1.00f, 1.00f, al, 4);
        }
    }
}

static void draw_paf(Art *a, float t) {
    /* « PAF! » noir, petit, dans la pointe haute de la bulle, au-dessus du 3D. */
    float pulse = 0.85f + 0.35f * burst_scale(t);
    float px = 1.65f * pulse;
    float w = 4.0f * 6.0f * px - px;
    float x = 227.0f + TD_OX - w * 0.5f, y = 3.5f + TD_OY - 6.0f * (pulse - 1.0f);
    int dx, dy;
    for (dy = -1; dy <= 1; dy++)
        for (dx = -1; dx <= 1; dx++)
            if (dx || dy) pixel_text(a, "PAF!", x + (float)dx * 0.7f, y + (float)dy * 0.7f, px, 0.03f, 0.03f, 0.05f, 1.0f, BF_ART_TINT_NONE);
    pixel_text(a, "PAF!", x, y, px, 1.0f, 0.95f, 0.35f, 1.0f, BF_ART_TINT_NONE);
}


/* Tétrominos décoratifs du titre : rotation perpétuelle sur deux axes, vitesse constante,
 * aucun arrêt ni calage sur 0/90/180/270. Les blocs des lettres « 3D » gardent leur
 * repositionnement pour rester lisibles (voir draw_blocks3d). */
static void rot_yx(float x, float y, float z, float yaw, float pitch, float *ox, float *oy, float *oz) {
    float cy = cosf(yaw), sy = sinf(yaw);
    float x1 = x * cy - z * sy;
    float z1 = x * sy + z * cy;
    float cp = cosf(pitch), sp = sinf(pitch);
    *ox = x1;
    *oy = y * cp - z1 * sp;
    *oz = y * sp + z1 * cp;
}

static void spin_cube(Art *a, float cx, float cy, float c, float yaw, float pitch, float r, float g, float b) {
    float ca = fabsf(cosf(yaw)), sa = fabsf(sinf(yaw));
    float cb = fabsf(cosf(pitch)), sb = fabsf(sinf(pitch));
    float cw = c * (ca + 0.58f * sa);
    float ch = c * (cb + 0.50f * sb);
    float ex = sinf(yaw) * c * 0.40f;
    float ey = -sinf(pitch) * c * 0.34f;
    float bx, by, bev, side, top;
    int k2;
    if (cw < c * 0.42f) cw = c * 0.42f;
    if (ch < c * 0.42f) ch = c * 0.42f;
    bx = cx - cw * 0.5f + ex * 0.15f;
    by = cy - ch * 0.5f + ey * 0.15f;
    for (k2 = 3; k2 >= 1; k2--) {
        float f = (float)k2 / 3.0f;
        rect(a, bx + ex * f * 0.35f, by + ey * f * 0.35f, cw, ch, r * 0.32f, g * 0.32f, b * 0.32f, 1.0f, BF_ART_TINT_NONE);
    }
    rect(a, bx - 0.45f, by - 0.45f, cw + 0.9f, ch + 0.9f, 0.03f, 0.03f, 0.05f, 1.0f, BF_ART_TINT_NONE);
    side = fabsf(ex) * 0.85f;
    if (side < 1.0f) side = 1.0f;
    if (ex >= 0.0f)
        rect(a, bx + cw - 0.2f, by + 0.3f, side, ch - 0.4f, r * 0.48f, g * 0.48f, b * 0.48f, 1.0f, BF_ART_TINT_NONE);
    else
        rect(a, bx - side + 0.2f, by + 0.3f, side, ch - 0.4f, r * 0.40f, g * 0.40f, b * 0.40f, 1.0f, BF_ART_TINT_NONE);
    top = fabsf(ey) * 0.85f;
    if (top < 0.9f) top = 0.9f;
    if (ey <= 0.0f)
        rect(a, bx + 0.2f, by - top + 0.2f, cw - 0.3f, top, clamp01(r * 1.35f + 0.08f), clamp01(g * 1.35f + 0.08f),
             clamp01(b * 1.35f + 0.08f), 1.0f, BF_ART_TINT_NONE);
    else
        rect(a, bx + 0.2f, by + ch - 0.2f, cw - 0.3f, top, r * 0.55f, g * 0.55f, b * 0.55f, 1.0f, BF_ART_TINT_NONE);
    bev = (cw < ch ? cw : ch) * 0.18f;
    rect(a, bx, by, cw, ch, r * 0.62f, g * 0.62f, b * 0.62f, 1.0f, BF_ART_TINT_NONE);
    rect(a, bx, by, cw - bev, bev, clamp01(r * 1.42f + 0.08f), clamp01(g * 1.42f + 0.08f), clamp01(b * 1.42f + 0.08f), 1.0f,
         BF_ART_TINT_NONE);
    rect(a, bx, by + bev, bev, ch - 2.0f * bev, clamp01(r * 1.22f + 0.04f), clamp01(g * 1.22f + 0.04f),
         clamp01(b * 1.22f + 0.04f), 1.0f, BF_ART_TINT_NONE);
    rect(a, bx + bev, by + bev, cw - 2.0f * bev, ch - 2.0f * bev, r, g, b, 1.0f, BF_ART_TINT_NONE);
}

static float ease_smooth(float x) {
    if (x < 0.0f) x = 0.0f;
    if (x > 1.0f) x = 1.0f;
    return x * x * (3.0f - 2.0f * x);
}
static float ease_inout(float x) {
    if (x < 0.0f) x = 0.0f;
    if (x > 1.0f) x = 1.0f;
    return x * x * x * (x * (x * 6.0f - 15.0f) + 10.0f);
}
/* Échelle de l'explosion PAF : boucle rétrécit → explose → rétrécit (temps, pas les images). */
static float burst_scale(float t) {
    const float period = 2.35f;
    float u = frac01(t / period);
    /* Repos à 0,54 (avant 0,32) : le jaune explosion dépasse toujours autour du « 3D »,
       même entre deux « PAF! » (Julien, 2 déc. 2026, point 3). */
    if (u < 0.42f) {
        float e = ease_inout(u / 0.42f);
        return 0.54f + 0.08f * (1.0f - e);
    }
    if (u < 0.58f) {
        float s = (u - 0.42f) / 0.16f;
        float e = 1.0f - (1.0f - s) * (1.0f - s) * (1.0f - s);
        return 0.54f + 0.86f * e;
    }
    {
        float e = ease_inout((u - 0.58f) / 0.42f);
        return 1.40f * (1.0f - e) + 0.54f * e;
    }
}

/* Palette saturée du logo : couleurs classiques des pièces de Tetris
 * (I cyan, O jaune, T violet, S vert, Z rouge, J bleu, L orange),
 * plus vert pomme vif et turquoise vif. Aucun rose. */
static const float kLogoPal[9][3] = {
    {0.00f, 0.94f, 0.96f}, /* I cyan      #00F0F5 */
    {0.98f, 0.86f, 0.08f}, /* O jaune     #FADB14 */
    {0.72f, 0.18f, 0.95f}, /* T violet    #B82EF2 */
    {0.12f, 0.86f, 0.22f}, /* S vert      #1FDB38 */
    {0.96f, 0.16f, 0.14f}, /* Z rouge     #F52924 */
    {0.15f, 0.38f, 1.00f}, /* J bleu      #2661FF */
    {1.00f, 0.55f, 0.06f}, /* L orange    #FF8C0F */
    {0.56f, 0.93f, 0.14f}, /* vert pomme  #8EED24 */
    {0.10f, 0.88f, 0.86f}  /* turquoise   #1AE0DB */
};
enum { kLogoPalN = 9 };

static void draw_spin_tetros(Art *a, float t) {

    static const int shape[3][4][2] = {
        {{0, 0}, {1, 0}, {2, 0}, {3, 0}}, /* barre */
        {{0, 0}, {1, 0}, {2, 0}, {1, 1}}, /* té */
        {{0, 0}, {1, 0}, {1, 1}, {2, 1}}  /* esse */
    };
    static const float home[3][2] = {{40.0f * NAME_SCALE, 52.0f * NAME_SCALE}, {104.0f * NAME_SCALE, 52.0f * NAME_SCALE}, {166.0f * NAME_SCALE, 54.0f * NAME_SCALE}};
    int p, c, k, ord[4];
    float depth[4];
    if (!(t == t) || t < 0.0f) t = 0.0f;
    for (p = 0; p < 3; p++) {
        /* Vitesses constantes distinctes : tourne toujours, sans ralentir ni se caler. */
        float yaw = t * (0.90f + 0.16f * (float)p) + (float)p * 1.7f;
        float pitch = t * (0.58f + 0.11f * (float)p) + (float)p * 0.9f;
        float cell = 6.2f;
        float cx = home[p][0], cy = home[p][1];
        float mx = 0, my = 0;
        float pos[4][3];
        for (k = 0; k < 4; k++) {
            mx += (float)shape[p][k][0];
            my += (float)shape[p][k][1];
        }
        mx *= 0.25f;
        my *= 0.25f;
        for (c = 0; c < 4; c++) {
            float lx = ((float)shape[p][c][0] - mx) * cell;
            float ly = ((float)shape[p][c][1] - my) * cell;
            rot_yx(lx, ly, 0.0f, yaw, pitch, &pos[c][0], &pos[c][1], &pos[c][2]);
            depth[c] = pos[c][2];
            ord[c] = c;
        }
        /* loin d'abord, près ensuite */
        for (k = 0; k < 3; k++) {
            int j;
            for (j = k + 1; j < 4; j++) {
                if (depth[ord[j]] < depth[ord[k]]) {
                    int tmp = ord[k];
                    ord[k] = ord[j];
                    ord[j] = tmp;
                }
            }
        }
        for (k = 0; k < 4; k++) {
            int ci = ord[k];
            float sc = 1.0f + pos[ci][2] * 0.018f;
            if (sc < 0.78f) sc = 0.78f;
            if (sc > 1.22f) sc = 1.22f;
            {
                static const int tetro_pal[3] = {0, 2, 3}; /* I cyan, T violet, S vert */
                int pi = tetro_pal[p];
                spin_cube(a, cx + pos[ci][0], cy + pos[ci][1], cell * 0.92f * sc, yaw, pitch, kLogoPal[pi][0], kLogoPal[pi][1], kLogoPal[pi][2]);
            }
        }
    }
}

static void draw_blocks3d(Art *a, float t) {
    /* « 3D » plus grand que BLOC / Fugère. Palette : bleu, vert, rouge (inchangés)
     * plus vert pomme et turquoise. Cycle 3 à 5 s, ordre mélangé sans répétition immédiate.
     * Règle de lisibilité : ~85 % des blocs restent en place ; le 3 et le D se lisent. */
    enum { SEQ_DOMINO = 0, SEQ_PULSE, SEQ_BURST, SEQ_TETRIS, SEQ_CASCADE, SEQ_JELLY, SEQ_GLINT, SEQ_CLEAR, SEQ_N };
    enum { MAXC = 64 };
    const char *txt = "3D";
    const float c = 5.85f;
    const float x0 = 193.0f + TD_OX, top = 9.5f + TD_OY;
    const float pafx = 226.0f + TD_OX, pafy = 8.0f + TD_OY;
    float ang = -0.78f + 0.32f * sinf(t * 0.7f);
    float depth = c * 0.36f;
    float ex = cosf(ang) * depth, ey = sinf(ang) * depth;
    float pulse = 1.0f + 0.055f * sinf(t * 3.2f) + 0.02f * sinf(t * 7.3f);
    struct {
        float bx, by, r, g, b;
        int gi, row, col, id;
    } cells[MAXC];
    int ncell = 0, gi, row, col, pass, i;
    int kind = 0, slot = 0;
    float local = 0, dur = 4.0f, u, acc;
    int aperm[8], bperm[8], k;

    for (gi = 0; gi < 2; gi++) {
        uint8_t rows[8];
        if (!bf_glyph_rows((uint32_t)txt[gi], rows)) continue;
        for (row = 1; row < 8; row++)
            for (col = 1; col < 6; col++) {
                const float *pc;
                if (!(rows[row] & (1u << col))) continue;
                if (ncell >= MAXC) break;
                pc = kLogoPal[hash32(0xB10Cu + (uint32_t)(gi * 64 + row * 8 + col) * 2654435761u) % (uint32_t)kLogoPalN];
                cells[ncell].bx = x0 + (float)(gi * 6 + col - 1) * c;
                cells[ncell].by = top + (float)(row - 1) * c;
                cells[ncell].r = pc[0];
                cells[ncell].g = pc[1];
                cells[ncell].b = pc[2];
                cells[ncell].gi = gi;
                cells[ncell].row = row;
                cells[ncell].col = col;
                cells[ncell].id = ncell;
                ncell++;
            }
    }

    /* Durée 3..5 s, permutation par paquet de 8 sans enchaîner deux fois la même. */
    acc = 0.0f;
    if (!(t == t) || t < 0.0f) t = 0.0f;
    for (slot = 0; slot < 200000; slot++) {
        dur = 3.0f + 2.0f * hash01(0xD00Cu + (uint32_t)slot * 2654435761u);
        if (acc + dur > t) break;
        acc += dur;
    }
    local = t - acc;
    u = dur > 0.001f ? clamp01(local / dur) : 1.0f;
    {
        int pack = slot / 8, idx = slot % 8;
        for (k = 0; k < 8; k++) aperm[k] = k;
        for (k = 7; k > 0; k--) {
            int j = (int)(hash32(0x51ECu + (uint32_t)pack * 7919u + (uint32_t)k * 104729u) % (uint32_t)(k + 1));
            int tmp = aperm[k];
            aperm[k] = aperm[j];
            aperm[j] = tmp;
        }
        if (pack > 0) {
            for (k = 0; k < 8; k++) bperm[k] = k;
            for (k = 7; k > 0; k--) {
                int j = (int)(hash32(0x51ECu + (uint32_t)(pack - 1) * 7919u + (uint32_t)k * 104729u) % (uint32_t)(k + 1));
                int tmp = bperm[k];
                bperm[k] = bperm[j];
                bperm[j] = tmp;
            }
            if (aperm[0] == bperm[7]) {
                int tmp = aperm[0];
                aperm[0] = aperm[1];
                aperm[1] = tmp;
            }
        }
        kind = aperm[idx];
    }

    for (pass = 0; pass < 3; pass++) {
        for (i = 0; i < ncell; i++) {
            float bx = cells[i].bx, by = cells[i].by, cw = c, ch = c;
            float r = cells[i].r, g = cells[i].g, b = cells[i].b;
            float shine = 0, flash = 0, lift = 0, squash = 0, spin = 0;

            if (kind == SEQ_DOMINO) {
                /* Rotation sur soi, l'un après l'autre, en vague. */
                float delay = (float)i / (float)(ncell + 1) * (dur * 0.62f);
                float sp = ease_inout(clamp01((local - delay) / 0.62f));
                spin = sp * PI_F;
            } else if (kind == SEQ_PULSE) {
                /* Respiration calée sur l'explosion (t * 3.2). Les blocs restent en place. */
                float br = 0.07f * sinf(t * 3.2f);
                cw = c * (1.0f + br);
                ch = c * (1.0f + br);
                bx -= (cw - c) * 0.5f;
                by -= (ch - c) * 0.5f;
                shine = 0.22f * (0.5f + 0.5f * sinf(t * 3.2f));
            } else if (kind == SEQ_BURST) {
                /* Quelques blocs (au plus ~15 %) partent vers le PAF, puis reviennent avec un flash. */
                int pick = (hash32(0xB0257u + (uint32_t)slot * 13u + (uint32_t)i) % 7u) == 0u;
                if (pick && i > 0) {
                    float go = 0.0f, back = 0.0f;
                    if (u < 0.42f) go = u / 0.42f;
                    else if (u < 0.55f) go = 1.0f;
                    else {
                        back = clamp01((u - 0.55f) / 0.18f);
                        go = 1.0f - back * back * (3.0f - 2.0f * back);
                    }
                    bx += (pafx - (cells[i].bx + c * 0.5f)) * go * 0.85f;
                    by += (pafy - (cells[i].by + c * 0.5f)) * go * 0.85f;
                    if (u >= 0.55f && u < 0.78f) flash = 1.0f - (u - 0.55f) / 0.23f;
                }
            } else if (kind == SEQ_TETRIS) {
                /* Une rangée à la fois arrive hors champ et se cale, comme une ligne de Tetris. */
                int nrows = 7, rr;
                float row_t, arrive;
                rr = (int)floorf(u * (float)nrows);
                if (rr < 0) rr = 0;
                if (rr > 6) rr = 6;
                row_t = u * (float)nrows - (float)rr;
                if (cells[i].row - 1 == rr) {
                    arrive = ease_inout(row_t);
                    lift = (1.0f - arrive) * -28.0f;
                    spin = (1.0f - arrive) * PI_F;
                    if (row_t > 0.82f) squash = sinf(ease_smooth((row_t - 0.82f) / 0.18f) * PI_F) * 0.18f;
                }
                by += lift;
            } else if (kind == SEQ_CASCADE) {
                /* Ripple bleu → vert → rouge → vert pomme → turquoise, blocs en place. */
                float wave = frac01((float)(cells[i].col + cells[i].row * 2 + cells[i].gi * 3) * 0.08f - u * 1.4f);
                int aidx = (int)(wave * (float)kLogoPalN) % kLogoPalN;
                int bidx = (aidx + 1) % kLogoPalN;
                float f = wave * (float)kLogoPalN - (float)aidx;
                r = kLogoPal[aidx][0] + (kLogoPal[bidx][0] - kLogoPal[aidx][0]) * f;
                g = kLogoPal[aidx][1] + (kLogoPal[bidx][1] - kLogoPal[aidx][1]) * f;
                b = kLogoPal[aidx][2] + (kLogoPal[bidx][2] - kLogoPal[aidx][2]) * f;
            } else if (kind == SEQ_JELLY) {
                /* Écrasement / étirement en gelée, vague légère, en place. */
                float delay = (float)(cells[i].row + cells[i].col) * 0.03f;
                float j = sinf((local - delay) * (2.0f * PI_F / 0.7f)) * expf(-2.2f * clamp01((local - delay) / dur));
                squash = j * 0.22f;
            } else if (kind == SEQ_GLINT) {
                /* Reflet qui court sur les biseaux. */
                float sh = frac01(u * 1.15f + 0.02f * (float)(cells[i].gi * 6 + cells[i].col) - 0.04f * (float)cells[i].row);
                sh = sh * 22.0f - 4.0f - (float)(cells[i].gi * 6 + cells[i].col + cells[i].row);
                shine = (sh > -1.6f && sh < 1.6f) ? 0.62f * (1.0f - fabsf(sh) / 1.6f) : 0.0f;
            } else if (kind == SEQ_CLEAR) {
                /* Ligne blanche qui flash, sans effacer les lettres. Une rangée à la fois. */
                int rr = 1 + (int)floorf(u * 6.99f);
                if (cells[i].row == rr) {
                    float ph = frac01(u * 7.0f);
                    flash = ph < 0.55f ? 1.0f - ph / 0.15f : 0.0f;
                    if (flash < 0) flash = 0;
                    if (flash > 1) flash = 1;
                }
            }

            if (spin != 0.0f) {
                float sx = fabsf(cosf(spin));
                if (sx < 0.16f) sx = 0.16f;
                cw = c * sx;
                bx += (c - cw) * 0.5f;
            }
            if (squash != 0.0f) {
                float ew = c * (1.0f + squash), eh = c * (1.0f - squash * 0.85f);
                if (eh < c * 0.45f) eh = c * 0.45f;
                bx += (c - ew) * 0.5f;
                by += (c - eh);
                cw = ew;
                ch = eh;
            }

            r = r + (1.0f - r) * shine;
            g = g + (1.0f - g) * shine;
            b = b + (1.0f - b) * shine;
            if (flash > 0.0f) {
                r = r + (1.0f - r) * flash;
                g = g + (1.0f - g) * flash;
                b = b + (1.0f - b) * flash;
            }
            (void)pulse;

            if (pass == 0) {
                int k2;
                for (k2 = 3; k2 >= 1; k2--) {
                    float f = (float)k2 / 3.0f;
                    rect(a, bx + ex * f, by + ey * f, cw, ch, cells[i].r * 0.38f, cells[i].g * 0.38f, cells[i].b * 0.38f, 1.0f,
                         BF_ART_TINT_NONE);
                }
            } else if (pass == 1) {
                rect(a, bx - 0.5f, by - 0.5f, cw + 1.0f, ch + 1.0f, 0.03f, 0.03f, 0.05f, 1.0f, BF_ART_TINT_NONE);
            } else {
                float bev = (cw < ch ? cw : ch) * 0.2f;
                rect(a, bx, by, cw, ch, r * 0.48f, g * 0.48f, b * 0.48f, 1.0f, BF_ART_TINT_NONE);
                rect(a, bx, by, cw - bev, bev, clamp01(r * 1.65f + 0.08f), clamp01(g * 1.65f + 0.08f), clamp01(b * 1.65f + 0.08f), 1.0f,
                     BF_ART_TINT_NONE);
                rect(a, bx, by + bev, bev, ch - 2.0f * bev, clamp01(r * 1.38f + 0.05f), clamp01(g * 1.38f + 0.05f),
                     clamp01(b * 1.38f + 0.05f), 1.0f, BF_ART_TINT_NONE);
                rect(a, bx + bev, by + bev, cw - 2.0f * bev, ch - 2.0f * bev, r, g, b, 1.0f, BF_ART_TINT_NONE);
            }
        }
    }
}

static void puff(Art *a, float x, float y, float rad, float shade, float al, int halo);

static void draw_bloc(Art *a, float t) {
    /* « BLOC » blanc, contour vert pomme #8EED24, arêtes extérieures wireframe turquoise #1AE0DB. */
    const float px = 2.8f * NAME_SCALE, x = 4.0f * NAME_SCALE, y = FUG_BASE - 7.0f * 2.8f * NAME_SCALE;
    const float adv = 6.0f * px, letter_h = 7.0f * px;
    const float or_ = 0.56f, og = 0.93f, ob = 0.14f; /* #8EED24 */
    const float wr = 0.10f, wg = 0.88f, wb = 0.86f; /* #1AE0DB */
    const char *txt = "BLOC";
    uint8_t masks[4][8];
    int i, p, gi, row, col;
    memset(masks, 0, sizeof(masks));
    for (gi = 0; gi < 4; gi++) {
        uint8_t rows[8];
        if (bf_glyph_rows((uint32_t)(unsigned char)txt[gi], rows)) {
            for (row = 0; row < 8; row++) masks[gi][row] = rows[row];
        }
    }
#define BLOC_ON(g, r, c) ((c) >= 0 && (c) < 8 && (r) >= 0 && (r) < 8 && (masks[g][r] & (1u << (c))))
    /* Contour dilaté, couleur très visible (pas noir). */
    for (gi = 0; gi < 4; gi++) {
        float cx = x + (float)gi * adv;
        float grow = px * 0.58f;
        for (row = 0; row < 8; row++)
            for (col = 0; col < 8; col++) {
                float qx, qy;
                if (!BLOC_ON(gi, row, col)) continue;
                qx = cx + (float)(col - 1) * px;
                qy = y + (float)(row - 1) * px;
                rect(a, qx - grow, qy - grow, px + 2.0f * grow, px + 2.0f * grow, or_, og, ob, 1.0f, BF_ART_TINT_NONE);
            }
    }
    pixel_text(a, "BLOC", x, y, px, 1.0f, 1.0f, 1.0f, 1.0f, BF_ART_TINT_NONE);
    /* Arêtes extérieures de la silhouette, style wireframe. */
    {
        float tw = px * 0.30f;
        if (tw < 0.40f) tw = 0.40f;
        for (gi = 0; gi < 4; gi++) {
            float cx = x + (float)gi * adv;
            for (row = 0; row < 8; row++)
                for (col = 0; col < 8; col++) {
                    float qx, qy;
                    if (!BLOC_ON(gi, row, col)) continue;
                    qx = cx + (float)(col - 1) * px;
                    qy = y + (float)(row - 1) * px;
                    if (!BLOC_ON(gi, row - 1, col))
                        rect(a, qx - tw * 0.2f, qy - tw, px + tw * 0.4f, tw, wr, wg, wb, 1.0f, BF_ART_TINT_NONE);
                    if (!BLOC_ON(gi, row + 1, col))
                        rect(a, qx - tw * 0.2f, qy + px, px + tw * 0.4f, tw, wr, wg, wb, 1.0f, BF_ART_TINT_NONE);
                    if (!BLOC_ON(gi, row, col - 1))
                        rect(a, qx - tw, qy - tw * 0.2f, tw, px + tw * 0.4f, wr, wg, wb, 1.0f, BF_ART_TINT_NONE);
                    if (!BLOC_ON(gi, row, col + 1))
                        rect(a, qx + px, qy - tw * 0.2f, tw, px + tw * 0.4f, wr, wg, wb, 1.0f, BF_ART_TINT_NONE);
                }
        }
    }
#undef BLOC_ON
    for (i = 0; i < 4; i++) {
        float lx = x + ((float)i + 0.5f) * adv;
        for (p = 0; p < 7; p++) {
            float life = frac01(t * 0.55f + (float)i * 0.19f + (float)p * 0.13f + hash01(800u + (uint32_t)(i * 11 + p)));
            float rise = life * 22.0f * NAME_SCALE;
            float wob = 2.2f * NAME_SCALE * sinf(t * 1.6f + life * 5.0f + (float)i + (float)p);
            float rad = (1.1f + 2.4f * life) * NAME_SCALE * (0.7f + 0.5f * hash01(810u + (uint32_t)(i * 7 + p)));
            float al = 0.42f * (1.0f - life) * clamp01(life * 8.0f);
            float sx = lx + (hash01(820u + (uint32_t)(i * 5 + p)) - 0.5f) * adv * 0.7f + wob;
            float sy = y + letter_h * 0.15f - rise;
            if (sy + rad < 0.4f) continue;
            puff(a, sx, sy, rad, 1.00f, al, (p & 1) == 0);
        }
    }
}

static void draw_joint(Art *a, float t) {
    /* Le tiret devient un joint conique : filtre à gauche (côté Bloc), braise à droite (côté Fugère). */
    const float sc = NAME_SCALE;
    const float x0 = 70.0f * sc, x1 = EMBER_X - 2.0f * sc, cy = EMBER_Y;
    float glow = 0.5f + 0.5f * sinf(t * 3.1f) + 0.18f * sinf(t * 11.7f + 1.3f);
    float x;
    int i;
    /* Pas d'ombre noire sous le titre. */
    for (x = x0; x < x1; x += 1.0f) {
        float f = (x - x0) / (x1 - x0);
        float half = (1.55f + 0.75f * f) * sc; /* cône */
        int filter = x < x0 + 7.0f * sc;
        float r = filter ? 0.86f : 0.97f, g = filter ? 0.66f : 0.95f, b = filter ? 0.42f : 0.90f;
        if (!filter && ((int)((x - x0) / sc) % 6) == 0) { r -= 0.06f; g -= 0.06f; b -= 0.06f; } /* papier roulé */
        rect(a, x, cy - half, 1.02f, half * 2.0f, r, g, b, 1.0f, BF_ART_TINT_NONE);
        rect(a, x, cy - half, 1.02f, half * 0.45f, 1.0f, 1.0f, 1.0f, 0.35f, BF_ART_TINT_NONE); /* reflet */
        if (filter && ((int)((x - x0) / sc) % 2) == 0) rect(a, x + 0.2f * sc, cy - 0.4f * sc, 0.5f * sc, 0.6f * sc, 0.62f, 0.42f, 0.22f, 0.8f, BF_ART_TINT_NONE);
    }
    /* Cendre, puis un petit bout allumé : braise et flammes (beaucoup plus petites). */
    rect(a, x1, cy - 1.15f * sc, 0.7f * sc, 2.3f * sc, 0.45f, 0.43f, 0.42f, 1.0f, BF_ART_TINT_NONE);
    disc(a, EMBER_X + 0.55f * sc, cy, (3.4f + 0.7f * glow) * sc, 1.0f, 0.28f, 0.04f, 0.16f + 0.10f * glow, 5);
    disc(a, EMBER_X + 0.45f * sc, cy, (2.3f + 0.5f * glow) * sc, 1.0f, 0.42f, 0.05f, 0.22f + 0.14f * glow, 5);
    disc(a, EMBER_X + 0.35f * sc, cy, (1.45f + 0.32f * glow) * sc, 1.0f, 0.55f, 0.08f, 0.28f + 0.16f * glow, 4);
    /* Langues de feu, réduites. */
    for (i = 0; i < 4; i++) {
        float flick = 0.5f + 0.5f * sinf(t * (11.0f + (float)i * 1.7f) + (float)i);
        float fh = (1.5f + 2.2f * flick) * sc;
        float fw = (0.40f + 0.28f * flick) * sc;
        float fx = EMBER_X + 0.7f * sc + (hash01(70u + (uint32_t)i) - 0.5f) * 1.1f * sc;
        float fy = cy - 0.55f * sc - fh;
        float fr = 1.0f, fg = 0.28f + 0.55f * flick, fb = 0.05f + 0.12f * flick;
        if (i & 1) { fg = 0.55f + 0.40f * flick; fb = 0.10f; }
        disc(a, fx, fy + fh * 0.55f, fw * 1.45f, fr, fg, fb, 0.22f * flick, 3);
        disc(a, fx, fy + fh * 0.35f, fw, fr, fg, fb, 0.75f + 0.20f * flick, 4);
        disc(a, fx, fy, fw * 0.55f, 1.0f, 0.92f, 0.45f, 0.65f * flick, 3);
        disc(a, fx, fy - fh * 0.08f, fw * 0.28f, 1.0f, 0.97f, 0.72f, 0.40f * flick, 2);
    }
    rect(a, x1 + 0.55f * sc, cy - 1.05f * sc, 1.25f * sc, 2.1f * sc, 0.95f + 0.05f * glow, 0.22f + 0.25f * glow, 0.04f, 1.0f, BF_ART_TINT_NONE);
    rect(a, x1 + 0.85f * sc, cy - 0.65f * sc, 0.70f * sc, 1.25f * sc, 1.0f, 0.62f + 0.32f * glow, 0.16f + 0.28f * glow, 1.0f, BF_ART_TINT_NONE);
    /* Étincelles, plus petites et moins nombreuses. */
    for (i = 0; i < 5; i++) {
        float life = frac01(t * 0.9f + (float)i * 0.23f + hash01(40u + (uint32_t)i));
        float sx = EMBER_X + (0.5f + life * (1.6f + 2.0f * hash01(50u + (uint32_t)i)) * (i & 1 ? 1.0f : -0.4f)) * sc;
        float sy = cy - (0.5f + life * (3.2f + 3.2f * hash01(60u + (uint32_t)i))) * sc;
        rect(a, sx, sy, 0.40f * sc, 0.40f * sc, 1.0f, 0.80f, 0.25f, (1.0f - life) * 0.9f, BF_ART_TINT_NONE);
    }
    /* Boucane du joint : plus fine et moins large, elle monte encore au-dessus du F. */
    {
        float f_top = FUG_BASE - 2.10f * FUG_SY;
        float rise_target = f_top - 18.0f * sc;
        for (i = 0; i < 12; i++) {
            float life = frac01(t * 0.38f + (float)i * 0.047f + hash01(300u + (uint32_t)i));
            float rise = life * (cy - rise_target);
            float wob = 1.5f * sc * sinf(t * 1.3f + life * 6.0f + (float)i);
            float rad = (0.55f + 1.35f * life) * sc;
            float al = 0.36f * (1.0f - life) * clamp01(life * 7.0f);
            puff(a, EMBER_X + 0.6f * sc + wob, cy - 1.2f * sc - rise, rad, 1.00f, al, 0);
        }
    }
}

static void puff(Art *a, float x, float y, float rad, float shade, float al, int halo) {
    float core = al * 1.12f;
    if (core > 0.88f) core = 0.88f;
    if (halo) disc(a, x, y, rad * 1.45f, shade, shade, shade + 0.02f, al * 0.28f, 4);
    /* Halo large puis cœur plus dense : le blanc de la boucane reste le même, le volume se lit. */
    disc(a, x, y, rad * 1.28f, shade, shade, shade + 0.02f, al * 0.34f, 3);
    disc(a, x, y, rad, shade, shade, shade + 0.03f, al, rad > 2.6f ? 5 : rad > 1.3f ? 4 : 3);
    disc(a, x, y, rad * 0.42f, shade, shade, shade + 0.04f, core, 2);
}

static void draw_smoke(Art *a, float t) {
    Path word, stream;
    float total, s;
    int layer, i;
    build_word(&word);
    build_stream(&stream);
    total = word.s[word.n - 1];
    /* Trois plans : blanc et blanc translucide seulement, aucun gris/noir. */
    for (layer = 0; layer < 3; layer++) {
        float d = (float)(layer - 1);
        float par = d * 0.9f * sinf(t * 0.55f);
        float shade = layer == 0 ? 1.00f : layer == 1 ? 1.00f : 1.00f;
        float alpha = layer == 0 ? 0.22f : layer == 1 ? 0.40f : 0.78f;
        float spacing = (layer == 0 ? 1.7f : layer == 1 ? 1.15f : 1.4f) * NAME_SCALE;
        int idx = 0;
        for (s = (float)layer * 0.55f * NAME_SCALE; s < total; s += spacing, idx++) {
            int jump = 0;
            P2 p = path_at(&word, s, &jump);
            float h = hash01(1000u + (uint32_t)(idx * 3 + layer));
            float wob = sinf(t * 1.7f + s * 0.31f + h * 6.0f);
            float x = p.x + par * NAME_SCALE + 0.45f * NAME_SCALE * wob;
            float y = p.y + 0.55f * NAME_SCALE * sinf(t * 1.25f + s * 0.23f + 1.0f + h * 4.0f) - d * 0.6f * NAME_SCALE;
            float rad = ((layer == 0 ? 1.55f : layer == 1 ? 1.65f : 1.25f) + 0.35f * sinf(t * 2.1f + s * 0.5f + h * 5.0f)) * NAME_SCALE;
            if (jump) continue;
            if ((idx % 3) == 1 && layer == 2) continue; /* avant : bouffées éparses pour la profondeur */
            puff(a, x, y, rad, shade, alpha, layer == 1 && (idx % 3) == 0);
        }
    }
    /* Volutes : partent du mot, montent en spirale, grossissent, se dissipent et renaissent. */
    for (i = 0; i < 48; i++) {
        float period = 3.0f + 1.5f * hash01(2000u + (uint32_t)i);
        float u = frac01(t / period + hash01(2100u + (uint32_t)i));
        float s0 = hash01(2200u + (uint32_t)i) * total;
        P2 p = path_at(&word, s0, 0);
        float swirl = 2.2f * NAME_SCALE * u * sinf(u * 5.0f + hash01(2300u + (uint32_t)i) * 6.28f);
        float x = p.x + swirl + 1.2f * NAME_SCALE * u;
        float y = p.y - 16.0f * NAME_SCALE * u * u * (3.0f - 2.0f * u);
        float rad = (0.9f + 3.4f * u) * NAME_SCALE;
        float al = 0.46f * (1.0f - u) * clamp01(u * 8.0f);
        if (y - rad < 0.5f) continue;
        puff(a, x, y, rad, 1.00f, al, 0);
    }
    /* Filet de boucane : de la braise vers le F, puis il parcourt le mot en le « composant ». */
    {
        float slen = stream.s[stream.n - 1];
        for (i = 0; i < 16; i++) {
            float u = frac01(t * 0.42f + (float)i / 16.0f);
            P2 p = path_at(&stream, u * slen, 0);
            float rad = (0.6f + 1.2f * u) * NAME_SCALE;
            float x = p.x + 0.6f * NAME_SCALE * sinf(t * 2.4f + (float)i);
            puff(a, x, p.y, rad, 1.00f, 0.28f + 0.40f * u, 0);
        }
        /* traceur lumineux qui court le long des lettres */
        for (i = 0; i < 6; i++) {
            float u = frac01(t / 7.0f) * total - (float)i * 2.2f;
            int jump = 0;
            P2 p;
            if (u < 0.0f) continue;
            p = path_at(&word, u, &jump);
            if (jump) continue;
            puff(a, p.x, p.y, (1.9f - 0.2f * (float)i) * NAME_SCALE, 1.0f, 0.55f - 0.08f * (float)i, i == 0);
        }
    }
}

void bf_title_art_size(float *w, float *h) {
    if (w) *w = BF_TITLE_ART_W;
    if (h) *h = BF_TITLE_ART_H;
}

int bf_title_art(float t, BfArtRect *out, int cap) {
    Art a;
    if (!out || cap <= 0) return 0;
    if (!(t == t)) t = 0.0f; /* NaN */
    a.out = out;
    a.cap = cap;
    a.n = 0;
    draw_burst(&a, t);
    draw_paf(&a, t);
    draw_blocks3d(&a, t);
    draw_bloc(&a, t);
    draw_joint(&a, t);
    draw_smoke(&a, t);
    draw_spin_tetros(&a, t);
    return a.n;
}
