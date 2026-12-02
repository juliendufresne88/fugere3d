/* Tetris Gilligan — mode caché. Règles NES type A + bloc Jell-O anti-trou noir. */
#include "gilligan.h"
#include "blocfugeur.h"

#include <string.h>

/* ---------------- Code secret ---------------- */

void tg_secret_reset(TgSecret *s) {
    int t = s ? s->triggered : 0;
    if (!s) return;
    memset(s, 0, sizeof *s);
    s->triggered = t;
}

int tg_secret_music(TgSecret *s, int source, double now_ms) {
    if (!s || (source != TG_SRC_KEY && source != TG_SRC_MOUSE)) return 0;
    if (s->count > 0 && (s->source != source || now_ms - s->last_ms > TG_SECRET_GAP_MS || now_ms < s->last_ms)) {
        s->count = 0; /* série cassée : délai dépassé ou autre moyen d'entrée */
    }
    s->source = source;
    s->last_ms = now_ms;
    s->count++;
    if (s->count >= TG_SECRET_PRESSES) {
        s->count = 0;
        s->source = TG_SRC_NONE;
        s->triggered++;
        return 1;
    }
    return 0;
}

void tg_secret_other(TgSecret *s) {
    if (!s) return;
    s->count = 0;
    s->source = TG_SRC_NONE;
}

/* ---------------- Pièces (tables de rotation NES, y vers le bas) ---------------- */

/* 1 Barre (I), 2 Carré (O), 3 Té (T), 4 Crochet gauche (J), 5 Crochet droit (L), 6 Esse (S), 7 Zède (Z) */
static const signed char kShapes[8][4][8] = {
    {{0}},
    { {-2,0, -1,0, 0,0, 1,0}, {0,-2, 0,-1, 0,0, 0,1}, {-2,0, -1,0, 0,0, 1,0}, {0,-2, 0,-1, 0,0, 0,1} },
    { {-1,0, 0,0, -1,1, 0,1}, {-1,0, 0,0, -1,1, 0,1}, {-1,0, 0,0, -1,1, 0,1}, {-1,0, 0,0, -1,1, 0,1} },
    { {-1,0, 0,0, 1,0, 0,1}, {0,-1, -1,0, 0,0, 0,1}, {-1,0, 0,0, 1,0, 0,-1}, {0,-1, 0,0, 1,0, 0,1} },
    { {-1,0, 0,0, 1,0, 1,1}, {0,-1, 0,0, -1,1, 0,1}, {-1,-1, -1,0, 0,0, 1,0}, {0,-1, 1,-1, 0,0, 0,1} },
    { {-1,0, 0,0, 1,0, -1,1}, {-1,-1, 0,-1, 0,0, 0,1}, {1,-1, -1,0, 0,0, 1,0}, {0,-1, 0,0, 0,1, 1,1} },
    { {0,0, 1,0, -1,1, 0,1}, {0,-1, 0,0, 1,0, 1,1}, {0,0, 1,0, -1,1, 0,1}, {0,-1, 0,0, 1,0, 1,1} },
    { {-1,0, 0,0, 0,1, 1,1}, {1,-1, 0,0, 1,0, 0,1}, {-1,0, 0,0, 0,1, 1,1}, {1,-1, 0,0, 1,0, 0,1} },
};

static const char *kNames[9] = {"", "Barre", "Carré", "Té", "Crochet gauche", "Crochet droit", "Esse", "Zède", "Jell-O"};

const char *tg_piece_name(int piece) {
    return (piece >= 0 && piece <= 8) ? kNames[piece] : "";
}

int tg_piece_cells(int piece, int rot, int px, int py, int *out) {
    int i;
    if (piece < 1 || piece > 7) return 0;
    rot &= 3;
    for (i = 0; i < 4; i++) {
        out[i * 2] = px + kShapes[piece][rot][i * 2];
        out[i * 2 + 1] = py - kShapes[piece][rot][i * 2 + 1]; /* y du plateau vers le haut */
    }
    return 4;
}

int tg_cell(const TgGame *g, int x, int y) {
    if (!g || x < 0 || x >= TG_W || y < 0 || y >= TG_H) return -1;
    return g->board[y][x];
}

static int fits(const TgGame *g, int piece, int rot, int px, int py) {
    int c[8], i;
    if (!tg_piece_cells(piece, rot, px, py, c)) return 0;
    for (i = 0; i < 4; i++) {
        int x = c[i * 2], y = c[i * 2 + 1];
        if (x < 0 || x >= TG_W || y < 0) return 0;
        if (y < TG_H && g->board[y][x]) return 0;
    }
    return 1;
}

int tg_active_cells(const TgGame *g, int *out) {
    if (!g || g->piece == 0) return 0;
    return tg_piece_cells(g->piece, g->rot, g->px, g->py, out);
}

int tg_ghost_y(const TgGame *g) {
    int y;
    if (!g || g->piece == 0) return 0;
    y = g->py;
    while (fits(g, g->piece, g->rot, g->px, y - 1)) y--;
    return y;
}

int tg_gravity_frames(int level) {
    /* Même départ que la NES (48 images au niveau 0), mais progression douce : chaque niveau
       accélère d'au plus ~20 % (la NES passe de 13 à 8 images au niveau 8, d'où la « mort subite »). */
    static const int k[30] = {48, 43, 38, 33, 28, 24, 20, 17, 15, 13, 12, 11, 10, 9, 8, 7, 7, 6, 6, 5,
                              5, 5, 4, 4, 4, 3, 3, 3, 2, 2};
    if (level < 0) level = 0;
    if (level < 30) return k[level];
    return 1;
}

int tg_score_for(int lines, int level) {
    static const int base[5] = {0, 40, 100, 300, 1200};
    if (lines < 0 || lines > 4 || level < 0) return 0;
    return base[lines] * (level + 1);
}

/* ---------------- Hasard façon NES ---------------- */

static unsigned rnd(TgGame *g) {
    g->rng = g->rng * 1103515245u + 12345u;
    return (g->rng >> 16) & 0x7FFF;
}

static int roll_piece(TgGame *g, int prev) {
    int p = (int)(rnd(g) % 8);
    if (p == 0 || p == 8 || p == prev) p = 1 + (int)(rnd(g) % 7); /* relance unique, comme la ROM */
    if (p < 1 || p > 7) p = 1;
    return p;
}

static int roll_jello(TgGame *g) {
    /* Jamais dans les 3 premières pièces, jamais deux de suite ; ~1 chance sur 7 ensuite,
       garantie après 14 pièces sans Jell-O. */
    if (g->spawns < 3 || g->since_jello < 2) return 0;
    if (g->since_jello >= 14) return 1;
    return (rnd(g) % 7) == 0;
}

static void spawn(TgGame *g) {
    g->piece = g->next;
    g->jello = g->next_jello;
    g->rot = 0;
    g->px = 5;
    g->py = TG_VISIBLE - 1;
    g->grav_ctr = 0;
    g->soft_rows = 0;
    g->fast = 0;
    g->spawns++;
    g->since_jello = g->jello ? 0 : g->since_jello + 1;
    g->stats[g->jello ? TG_JELLO : g->piece]++;
    g->next = roll_piece(g, g->piece);
    g->next_jello = roll_jello(g);
    if (!fits(g, g->piece, g->rot, g->px, g->py)) {
        g->over = 1;
        g->events |= TG_EV_OVER;
    }
}

void tg_init(TgGame *g, unsigned seed, int start_level) {
    if (!g) return;
    memset(g, 0, sizeof *g);
    g->rng = seed ? seed : 1u;
    if (start_level < 0) start_level = 0;
    if (start_level > 19) start_level = 19;
    g->start_level = start_level;
    g->level = start_level;
    g->since_jello = 99;
    g->next = roll_piece(g, 0);
    g->next_jello = 0;
    spawn(g);
}

int tg_fill_holes(TgGame *g, int x0, int x1) {
    int x, y, n = 0;
    if (!g) return 0;
    if (x0 < 0) x0 = 0;
    if (x1 >= TG_W) x1 = TG_W - 1;
    for (x = x0; x <= x1; x++) {
        int top = -1;
        for (y = TG_H - 1; y >= 0; y--) {
            if (g->board[y][x]) { top = y; break; }
        }
        for (y = 0; y < top; y++) {
            if (!g->board[y][x]) {
                g->board[y][x] = TG_JELLO;
                n++;
            }
        }
    }
    return n;
}

static int clear_lines(TgGame *g) {
    int y, x, n = 0, dst = 0;
    for (y = 0; y < TG_H; y++) {
        int full = 1;
        for (x = 0; x < TG_W; x++) if (!g->board[y][x]) { full = 0; break; }
        if (full) { n++; continue; }
        if (dst != y) memcpy(g->board[dst], g->board[y], TG_W);
        dst++;
    }
    for (; dst < TG_H; dst++) memset(g->board[dst], 0, TG_W);
    return n;
}

static void lock_piece(TgGame *g) {
    int c[8], i, minx = TG_W, maxx = -1, maxy = 0, n, lvl_before;
    tg_active_cells(g, c);
    for (i = 0; i < 4; i++) {
        int x = c[i * 2], y = c[i * 2 + 1];
        if (y >= 0 && y < TG_H) g->board[y][x] = (unsigned char)(g->jello ? TG_JELLO : g->piece);
        if (x < minx) minx = x;
        if (x > maxx) maxx = x;
        if (y > maxy) maxy = y;
    }
    g->events |= TG_EV_LOCK;
    g->last_jello_fill = 0;
    if (g->jello) {
        /* Le Jell-O coule dans les trous sous lui et autour (colonne voisine de chaque côté). */
        g->last_jello_fill = tg_fill_holes(g, minx - 1, maxx + 1);
        g->jello_filled_total += g->last_jello_fill;
        g->jello_locked++;
        g->events |= TG_EV_JELLO;
    }
    g->score += g->soft_rows;
    n = clear_lines(g);
    g->last_clear = n;
    lvl_before = g->level;
    if (n > 0) {
        int first;
        g->score += tg_score_for(n, g->level);
        g->lines += n;
        g->events |= TG_EV_CLEAR;
        g->clear_flash = 20;
        first = bf_first_level_lines(g->start_level);
        if (g->lines >= first) {
            int lv = g->start_level + 1 + (g->lines - first) / 10;
            if (lv > g->level) g->level = lv;
        }
        if (g->level != lvl_before) g->events |= TG_EV_LEVEL;
    }
    if (g->score > TG_SCORE_CAP) g->score = TG_SCORE_CAP;
    g->piece = 0;
    {
        int a = 10 + (maxy * 8) / 19;
        if (a < 10) a = 10;
        if (a > 18) a = 18;
        g->are = a + (n > 0 ? 20 : 0);
    }
}

static void try_move(TgGame *g, int dx) {
    if (fits(g, g->piece, g->rot, g->px + dx, g->py)) g->px += dx;
    else g->das_ctr = 16; /* mur : DAS chargé, comme la NES */
}

void tg_frame(TgGame *g, unsigned keys) {
    unsigned pressed;
    int grav, step = 0;
    if (!g || g->over) return;
    pressed = keys & ~g->prev_keys;
    g->prev_keys = keys;
    if (g->clear_flash > 0) g->clear_flash--;
    if (g->piece == 0) {
        if (--g->are <= 0) spawn(g);
        return;
    }
    /* Rotation sans décalage de mur */
    if (pressed & TG_K_CW) {
        if (fits(g, g->piece, g->rot + 1, g->px, g->py)) g->rot = (g->rot + 1) & 3;
    }
    if (pressed & TG_K_CCW) {
        if (fits(g, g->piece, g->rot + 3, g->px, g->py)) g->rot = (g->rot + 3) & 3;
    }
    /* DAS : immédiat, puis 16 images, puis toutes les 6 */
    if ((keys & TG_K_LEFT) && !(keys & TG_K_RIGHT)) {
        if (pressed & TG_K_LEFT) { g->das_ctr = 0; try_move(g, -1); }
        else if (++g->das_ctr >= 16) { g->das_ctr = 10; try_move(g, -1); }
    } else if ((keys & TG_K_RIGHT) && !(keys & TG_K_LEFT)) {
        if (pressed & TG_K_RIGHT) { g->das_ctr = 0; try_move(g, 1); }
        else if (++g->das_ctr >= 16) { g->das_ctr = 10; try_move(g, 1); }
    }
    if (pressed & TG_K_FAST) g->fast = 1;
    grav = tg_gravity_frames(g->level);
    if (grav < 1) grav = 1;
    g->grav_ctr++;
    if ((keys & TG_K_SOFT) || g->fast) {
        int soft = grav < 2 ? grav : 2; /* 1/2 G, ou la gravité si plus rapide */
        if (g->grav_ctr >= soft) { step = 1; g->soft_rows++; }
    } else if (g->grav_ctr >= grav) {
        step = 1;
    }
    if (step) {
        g->grav_ctr = 0;
        if (fits(g, g->piece, g->rot, g->px, g->py - 1)) {
            g->py--;
        } else {
            if ((keys & TG_K_SOFT) || g->fast) g->soft_rows--; /* la dernière rangée n'a pas été descendue */
            if (g->soft_rows < 0) g->soft_rows = 0;
            lock_piece(g);
        }
    }
}

int tg_tick(TgGame *g, unsigned keys, double dt_ms) {
    const double frame_ms = 1000.0 / 60.0988;
    int n = 0;
    if (!g) return 0;
    if (dt_ms < 0) dt_ms = 0;
    g->acc_ms += dt_ms;
    while (g->acc_ms >= frame_ms && n < 6) {
        g->acc_ms -= frame_ms;
        tg_frame(g, keys);
        n++;
    }
    if (g->acc_ms > frame_ms * 6) g->acc_ms = 0;
    return n;
}

int tg_take_events(TgGame *g) {
    int e;
    if (!g) return 0;
    e = g->events;
    g->events = 0;
    return e;
}

void tg_debug_set_cell(TgGame *g, int x, int y, int v) {
    if (g && x >= 0 && x < TG_W && y >= 0 && y < TG_H) g->board[y][x] = (unsigned char)v;
}

void tg_debug_set_active(TgGame *g, int piece, int rot, int x, int y, int jello) {
    if (!g) return;
    g->piece = piece;
    g->rot = rot & 3;
    g->px = x;
    g->py = y;
    g->jello = jello;
    g->soft_rows = 0;
    g->fast = 0;
}

void tg_debug_drop_lock(TgGame *g) {
    if (!g || g->piece == 0) return;
    while (fits(g, g->piece, g->rot, g->px, g->py - 1)) g->py--;
    lock_piece(g);
}
