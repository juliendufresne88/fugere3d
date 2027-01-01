#include "internal.h"
#include "bf_fs_utf8.h"

_Static_assert(BF_DD_COUNT == BF_MUSIC_STYLE_COUNT, "liste STYLE = catalogue");
_Static_assert(BF_DD_VISIBLE >= 2 && BF_DD_VISIBLE <= BF_DD_COUNT, "fenetre de la liste");

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define BF_FIELD BF_VISIBLE

/* Rotation avec wall-kicks et ceiling-kicks. y vers le haut, 0 = bas.
   Les rangées BF_VISIBLE .. BF_ROWS-1 sont la zone d'apparition. */
static const int8_t SHAPE[8][4][4][2] = {
    {{{0}}},
    {/* I */
     {{0, 0}, {1, 0}, {2, 0}, {3, 0}},
     {{2, 0}, {2, 1}, {2, 2}, {2, 3}},
     {{0, 1}, {1, 1}, {2, 1}, {3, 1}},
     {{1, 0}, {1, 1}, {1, 2}, {1, 3}}},
    {/* O */
     {{1, 0}, {2, 0}, {1, 1}, {2, 1}},
     {{1, 0}, {2, 0}, {1, 1}, {2, 1}},
     {{1, 0}, {2, 0}, {1, 1}, {2, 1}},
     {{1, 0}, {2, 0}, {1, 1}, {2, 1}}},
    {/* T */
     {{0, 0}, {1, 0}, {2, 0}, {1, 1}},
     {{1, 0}, {1, 1}, {1, 2}, {2, 1}},
     {{0, 1}, {1, 1}, {2, 1}, {1, 0}},
     {{1, 0}, {1, 1}, {1, 2}, {0, 1}}},
    {/* J */
     {{0, 1}, {0, 0}, {1, 0}, {2, 0}},
     {{1, 2}, {2, 2}, {1, 1}, {1, 0}},
     {{0, 1}, {1, 1}, {2, 1}, {2, 0}},
     {{1, 2}, {1, 1}, {1, 0}, {0, 0}}},
    {/* L */
     {{2, 1}, {0, 0}, {1, 0}, {2, 0}},
     {{1, 2}, {1, 1}, {1, 0}, {2, 0}},
     {{0, 1}, {1, 1}, {2, 1}, {0, 0}},
     {{0, 2}, {1, 2}, {1, 1}, {1, 0}}},
    {/* S */
     {{1, 1}, {2, 1}, {0, 0}, {1, 0}},
     {{1, 2}, {1, 1}, {2, 1}, {2, 0}},
     {{0, 2}, {1, 2}, {1, 1}, {2, 1}},
     {{0, 2}, {0, 1}, {1, 1}, {1, 0}}},
    {/* Z */
     {{0, 1}, {1, 1}, {1, 0}, {2, 0}},
     {{2, 2}, {1, 1}, {2, 1}, {1, 0}},
     {{0, 2}, {1, 2}, {1, 1}, {2, 1}},
     {{1, 2}, {0, 1}, {1, 1}, {0, 0}}},
};

static const int kIntroOrder[6] = {
    BF_CHAR_HUGO, BF_CHAR_MAXIME, BF_CHAR_SAM, BF_CHAR_FILOU, BF_CHAR_OWEN, BF_CHAR_HELENE};

static const float kPal[10][7][3] = {
    {{0.20f, 0.85f, 0.95f}, {0.95f, 0.78f, 0.22f}, {0.72f, 0.38f, 0.95f}, {0.30f, 0.48f, 0.98f}, {0.98f, 0.55f, 0.18f}, {0.30f, 0.86f, 0.42f}, {0.95f, 0.28f, 0.34f}},
    {{0.15f, 0.75f, 0.70f}, {0.95f, 0.88f, 0.45f}, {0.20f, 0.55f, 0.62f}, {0.45f, 0.90f, 0.82f}, {0.10f, 0.40f, 0.48f}, {0.70f, 0.95f, 0.55f}, {0.95f, 0.55f, 0.40f}},
    {{0.95f, 0.35f, 0.70f}, {0.98f, 0.70f, 0.85f}, {0.62f, 0.20f, 0.55f}, {0.95f, 0.45f, 0.40f}, {0.80f, 0.25f, 0.70f}, {0.98f, 0.55f, 0.75f}, {0.50f, 0.15f, 0.40f}},
    {{0.95f, 0.72f, 0.28f}, {0.72f, 0.48f, 0.22f}, {0.98f, 0.85f, 0.45f}, {0.55f, 0.32f, 0.18f}, {0.90f, 0.50f, 0.22f}, {0.80f, 0.70f, 0.35f}, {0.45f, 0.25f, 0.15f}},
    {{0.55f, 0.85f, 1.00f}, {0.20f, 0.45f, 0.85f}, {0.75f, 0.92f, 1.00f}, {0.15f, 0.30f, 0.60f}, {0.40f, 0.70f, 0.95f}, {0.85f, 0.95f, 1.00f}, {0.25f, 0.55f, 0.80f}},
    {{0.70f, 0.95f, 0.25f}, {0.95f, 0.90f, 0.20f}, {0.40f, 0.75f, 0.15f}, {0.85f, 0.80f, 0.20f}, {0.55f, 0.90f, 0.30f}, {0.95f, 0.75f, 0.20f}, {0.30f, 0.55f, 0.12f}},
    {{0.85f, 0.15f, 0.28f}, {0.55f, 0.08f, 0.22f}, {0.95f, 0.40f, 0.45f}, {0.40f, 0.10f, 0.18f}, {0.90f, 0.25f, 0.35f}, {0.70f, 0.12f, 0.30f}, {0.98f, 0.60f, 0.55f}},
    {{0.55f, 0.30f, 0.90f}, {0.35f, 0.15f, 0.60f}, {0.75f, 0.55f, 1.00f}, {0.25f, 0.12f, 0.45f}, {0.60f, 0.40f, 0.95f}, {0.45f, 0.22f, 0.75f}, {0.85f, 0.70f, 1.00f}},
    {{0.98f, 0.45f, 0.15f}, {0.95f, 0.25f, 0.20f}, {0.98f, 0.70f, 0.25f}, {0.70f, 0.20f, 0.12f}, {0.95f, 0.55f, 0.30f}, {0.85f, 0.30f, 0.18f}, {1.00f, 0.80f, 0.40f}},
    {{0.40f, 0.90f, 0.75f}, {0.95f, 0.55f, 0.50f}, {0.25f, 0.70f, 0.62f}, {0.98f, 0.70f, 0.62f}, {0.20f, 0.55f, 0.50f}, {0.70f, 0.95f, 0.80f}, {0.90f, 0.40f, 0.45f}},
};

static uint32_t xs32(uint32_t *s) {
    uint32_t x = *s;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    if (!x) x = 0xA341316Cu;
    *s = x;
    return x;
}

uint32_t bf_rng(BfGame *g) { return xs32(&g->rng); }

int bf_nes_apply(int roll8, int reroll7, int previous) {
    if (roll8 < 0) roll8 = 0;
    if (roll8 > 7) roll8 = 7;
    if (reroll7 < 0) reroll7 = 0;
    if (reroll7 > 6) reroll7 = 6;
    if (roll8 == 7 || (previous >= 0 && roll8 == previous)) return reroll7;
    return roll8;
}

int bf_nes_pick(uint32_t *rng, int previous) {
    int roll, reroll = 0;
    if (!rng) return 0;
    roll = (int)(xs32(rng) % 8u);
    if (roll == 7 || (previous >= 0 && roll == previous)) reroll = (int)(xs32(rng) % 7u);
    return bf_nes_apply(roll, reroll, previous);
}

int bf_pick_no_repeat(uint32_t *rng, int count, int last) {
    int p, guard = 0;
    if (count <= 1) return 0;
    if (!rng) return last == 0 ? 1 : 0;
    do {
        p = (int)(xs32(rng) % (uint32_t)count);
        guard++;
    } while (p == last && guard < 12);
    if (p == last) p = (last + 1) % count;
    return p;
}

int bf_gravity_frames(int level) {
    static const int early[9] = {48, 43, 38, 33, 28, 23, 18, 13, 8};
    if (level < 0) level = 0;
    if (level <= 8) return early[level];
    if (level == 9) return 6;
    if (level <= 12) return 5;
    if (level <= 15) return 4;
    if (level <= 18) return 3;
    if (level <= 28) return 2;
    return 1;
}

int bf_line_score(int lines, int level) {
    static const int base[5] = {0, 40, 100, 300, 1200};
    if (lines < 1) return 0;
    if (lines > 4) lines = 4;
    if (level < 0) level = 0;
    return base[lines] * (level + 1);
}

int bf_first_level_lines(int start_level) {
    int hi, lo;
    if (start_level < 0) start_level = 0;
    hi = start_level * 10 + 10;
    lo = start_level * 10 - 50;
    if (lo < 100) lo = 100;
    return hi < lo ? hi : lo;
}

int bf_face_count(int who) {
    if (who >= BF_CHAR_HUGO && who <= BF_CHAR_HELENE) return 4;
    return 0;
}

int bf_stack_high(const BfGame *g) {
    int x, y, h;
    if (!g) return 0;
    for (x = 0; x < BF_COLS; x++) {
        h = 0;
        for (y = 0; y < BF_ROWS; y++)
            if (g->board[y][x]) h = y + 1;
        if (h >= 15) return 1;
    }
    return 0;
}

int bf_piece_stat(const BfGame *g, int piece) {
    if (!g || piece < 1 || piece > 7) return 0;
    return g->spawned[piece];
}

void bf_palette(int level, int piece, float rgb[3]) {
    int pal, idx;
    if (!rgb) return;
    if (piece < 1 || piece > 7) {
        rgb[0] = rgb[1] = rgb[2] = 0.7f;
        return;
    }
    if (level < 0) level = 0;
    pal = level % 10;
    idx = piece - 1;
    rgb[0] = kPal[pal][idx][0];
    rgb[1] = kPal[pal][idx][1];
    rgb[2] = kPal[pal][idx][2];
}

void bf_piece_rgb(int piece, int power, float rgb[3]) {
    (void)power;
    bf_palette(0, piece, rgb);
}

const char *bf_build_id(void) { return "bloc-fugere-3d-nes"; }

static int in_field(int x, int y) { return x >= 0 && x < BF_COLS && y >= 0 && y < BF_ROWS; }

int bf_piece_cells(int piece, int rot, int *xs, int *ys) {
    int i;
    if (piece < 1 || piece > 7) return 0;
    rot &= 3;
    for (i = 0; i < 4; i++) {
        if (xs) xs[i] = SHAPE[piece][rot][i][0];
        if (ys) ys[i] = SHAPE[piece][rot][i][1];
    }
    return 4;
}

static int abs_cells(int piece, int rot, int x, int y, int *xs, int *ys) {
    int i, lx[4], ly[4];
    bf_piece_cells(piece, rot, lx, ly);
    for (i = 0; i < 4; i++) {
        xs[i] = x + lx[i];
        ys[i] = y + ly[i];
    }
    return 4;
}

static int max_local_y(int piece, int rot) {
    int i, ys[4], m = 0;
    bf_piece_cells(piece, rot, 0, ys);
    for (i = 0; i < 4; i++)
        if (ys[i] > m) m = ys[i];
    return m;
}

static int fits_at(const BfGame *g, int piece, int rot, int x, int y) {
    int i, xs[4], ys[4];
    abs_cells(piece, rot, x, y, xs, ys);
    for (i = 0; i < 4; i++) {
        if (!in_field(xs[i], ys[i])) return 0;
        if (g->board[ys[i]][xs[i]]) return 0;
    }
    return 1;
}

static void emit_ev(BfGame *g, const BfEvent *ev) {
    int idx;
    if (g->ev_n >= BF_EV_CAP) {
        g->ev_h = (g->ev_h + 1) % BF_EV_CAP;
        g->ev_n--;
    }
    idx = (g->ev_h + g->ev_n) % BF_EV_CAP;
    g->ev[idx] = *ev;
    g->ev_n++;
}

static void emit_simple(BfGame *g, int type, int a, int b, int c) {
    BfEvent ev;
    memset(&ev, 0, sizeof(ev));
    ev.type = type;
    ev.a = a;
    ev.b = b;
    ev.c = c;
    emit_ev(g, &ev);
}

static float rate_for(int index) {
    static const float r[4] = {0.42f, 0.48f, 0.54f, 0.46f};
    if (index < 0) index = 0;
    return r[index & 3];
}

static int utf8_cps(const char *s) {
    int n = 0;
    if (!s) return 0;
    while (*s) {
        unsigned char c = (unsigned char)*s++;
        if ((c & 0xC0) != 0x80) n++;
    }
    return n;
}

static void utf8_prefix(char *dst, int cap, const char *src, int cps) {
    int used = 0, n = 0, need, i;
    if (!dst || cap <= 1) return;
    dst[0] = 0;
    if (!src || cps <= 0) return;
    while (*src && n < cps) {
        unsigned char c = (unsigned char)*src;
        need = 1;
        if ((c & 0x80) == 0) need = 1;
        else if ((c & 0xE0) == 0xC0) need = 2;
        else if ((c & 0xF0) == 0xE0) need = 3;
        else if ((c & 0xF8) == 0xF0) need = 4;
        if (used + need >= cap) break;
        for (i = 0; i < need && *src; i++) dst[used++] = *src++;
        n++;
    }
    dst[used] = 0;
}

static const char *speech_src(const BfGame *g) {
    const char *s;
    if (!g->speech_who) return "";
    s = bf_speech_line(g->speech_who, g->speech_kind, g->speech_index);
    return s ? s : "";
}

static int speech_fallback_ms(const BfGame *g) {
    int n, ms;
    float rate;
    n = utf8_cps(speech_src(g));
    rate = g->speech_rate > 0.1f ? g->speech_rate : 0.48f;
    ms = (int)(80.0f * (float)n * (0.48f / rate) + 650.0f);
    if (ms < 900) ms = 900;
    if (ms > 15000) ms = 15000;
    return ms;
}

static int speech_wait_ms(const BfGame *g) {
    int wait = g->speech_audio_ms > 0 ? g->speech_audio_ms : speech_fallback_ms(g);
    if (wait < 900) wait = 900;
    if (wait > 15000) wait = 15000;
    return wait;
}

static void refresh_speech_vis(BfGame *g) {
    const char *src = speech_src(g);
    int total = utf8_cps(src);
    int show = total;
    int dur;
    if (g->phase == BF_PHASE_INTRO && total > 0) {
        dur = speech_wait_ms(g);
        show = (int)(((int64_t)total * g->intro_line_ms) / dur) + 1;
        if (show < 1) show = 1;
        if (show > total) show = total;
        if (g->voice_started && !g->voice_busy) show = total;
    }
    utf8_prefix(g->speech_vis, (int)sizeof(g->speech_vis), src, show);
}

void bf_game_set_voice_busy(BfGame *g, int busy) {
    if (!g) return;
    if (busy) {
        g->voice_busy = 1;
        if (!g->voice_started) g->voice_started = 1;
    } else if (g->voice_started) {
        if (g->voice_busy && g->phase == BF_PHASE_INTRO && g->intro_line_ms > 200)
            g->speech_audio_ms = g->intro_line_ms;
        g->voice_busy = 0;
    } else {
        g->voice_busy = 0;
    }
}

int bf_game_voice_busy(const BfGame *g) { return g ? g->voice_busy : 0; }

static void show_speech(BfGame *g, int who, int kind, int index, int face) {
    g->speech_who = who;
    g->speech_kind = kind;
    g->speech_index = index;
    g->speech_face = face;
    g->speech_rate = rate_for(index + face);
    g->speech_ms = 2600;
    g->speech_serial++;
    g->voice_busy = 0;
    g->voice_started = 0;
    g->speech_audio_ms = 0;
    g->intro_line_ms = 0;
    refresh_speech_vis(g);
}

static int row_full(const BfGame *g, int y) {
    int x;
    for (x = 0; x < BF_COLS; x++)
        if (!g->board[y][x]) return 0;
    return 1;
}

static void shift_down_from(BfGame *g, int y) {
    int r, x;
    for (r = y; r < BF_ROWS - 1; r++)
        for (x = 0; x < BF_COLS; x++) g->board[r][x] = g->board[r + 1][x];
    for (x = 0; x < BF_COLS; x++) g->board[BF_ROWS - 1][x] = 0;
}

static int pool_for(int lines, int *out) {
    int n = 0;
    if (lines <= 1) {
        out[n++] = BF_CHAR_HUGO;
        out[n++] = BF_CHAR_SAM;
    } else if (lines == 2) {
        out[n++] = BF_CHAR_MAXIME;
        out[n++] = BF_CHAR_SAM;
    } else if (lines == 3) {
        out[n++] = BF_CHAR_SAM;
    } else {
        out[n++] = BF_CHAR_FILOU;
        out[n++] = BF_CHAR_SAM;
    }
    out[n++] = BF_CHAR_HELENE;
    return n;
}

static void speak_who(BfGame *g, int who) {
    int n, line, face;
    n = bf_quip_count(who);
    if (n <= 0) return;
    line = bf_pick_no_repeat(&g->rng, n, g->last_line[who]);
    face = bf_pick_no_repeat(&g->rng, bf_face_count(who), g->last_face[who]);
    g->last_line[who] = line;
    g->last_face[who] = face;
    show_speech(g, who, BF_SPEECH_QUIP, line, face);
}

static void speak_over_helene(BfGame *g) {
    int face;
    face = bf_pick_no_repeat(&g->rng, bf_face_count(BF_CHAR_HELENE), g->last_face[BF_CHAR_HELENE]);
    g->last_face[BF_CHAR_HELENE] = face;
    show_speech(g, BF_CHAR_HELENE, BF_SPEECH_OVER, 0, face);
}

static void speak_clear(BfGame *g, int lines) {
    int pool[4], n, who;
    n = pool_for(lines, pool);
    who = pool[bf_pick_no_repeat(&g->rng, n, -1)];
    speak_who(g, who);
}

static int are_for_height(int highest) {
    int are;
    if (highest < 0) highest = 0;
    if (highest > 19) highest = 19;
    are = 10 + (highest * 8) / 19;
    if (are < 10) are = 10;
    if (are > 18) are = 18;
    return are;
}

static void clear_naive(BfGame *g) {
    int y, x, n = 0, i, highest = 0;
    int rows[8];
    BfEvent ev;
    for (y = 0; y < BF_ROWS; y++)
        if (row_full(g, y)) {
            if (n < 8) rows[n] = y;
            n++;
        }
    if (n <= 0) return;
    memset(&ev, 0, sizeof(ev));
    ev.type = BF_EVT_CLEAR;
    ev.a = n > 4 ? 4 : n;
    ev.b = n;
    ev.c = bf_line_score(n, g->level);
    for (i = 0; i < n && i < 8; i++) {
        for (x = 0; x < BF_COLS; x++) {
            if (ev.cell_count >= BF_CELL_CAP) break;
            ev.cx[ev.cell_count] = x;
            ev.cy[ev.cell_count] = rows[i];
            ev.cp[ev.cell_count] = g->board[rows[i]][x];
            ev.cell_count++;
        }
    }
    emit_ev(g, &ev);
    g->score += ev.c;
    g->lines += n;
    g->combo = n;
    if (g->shake < 0.25f + 0.2f * (float)n) g->shake = 0.25f + 0.2f * (float)n;
    if (g->flash < 0.2f * (float)n) g->flash = 0.2f * (float)n;
    y = 0;
    while (y < BF_ROWS) {
        if (row_full(g, y)) shift_down_from(g, y);
        else y++;
    }
    speak_clear(g, n > 4 ? 4 : n);
    while (g->lines >= g->lines_to_next) {
        g->level += 1;
        g->lines_to_next += 10;
        emit_simple(g, BF_EVT_LEVEL, g->level, g->lines, 0);
        speak_who(g, BF_CHAR_OWEN);
    }
    (void)highest;
}

static void lock_piece(BfGame *g) {
    int xs[4], ys[4], i, hi = 0, are, lines_before;
    if (!g->active_on) return;
    abs_cells(g->active_piece, g->active_rot, g->active_x, g->active_y, xs, ys);
    for (i = 0; i < 4; i++) {
        if (xs[i] >= 0 && xs[i] < BF_COLS && ys[i] >= 0 && ys[i] < BF_ROWS)
            g->board[ys[i]][xs[i]] = (uint8_t)g->active_piece;
        if (ys[i] > hi) hi = ys[i];
    }
    emit_simple(g, BF_EVT_LOCK, g->active_piece, g->active_x, g->active_y);
    g->score += g->soft_rows;
    g->soft_rows = 0;
    g->fast_drop = 0;
    g->active_on = 0;
    lines_before = g->lines;
    clear_naive(g);
    are = are_for_height(hi);
    /* Nettoyage de lignes : 20 images fixes, puis l'ARE selon la hauteur. */
    if (g->lines != lines_before) are += 20;
    g->are_left = are;
    g->drop_count = 0;
}

static void spawn_piece(BfGame *g) {
    int id, piece, sy;
    id = g->next_id;
    if (id < 0 || id > 6) id = 0;
    piece = id + 1;
    g->prev_id = id;
    g->has_prev = 1;
    g->next_id = bf_nes_pick(&g->rng, g->prev_id);
    g->active_piece = piece;
    g->active_rot = 0;
    g->active_x = 3;
    sy = 19 - max_local_y(piece, 0);
    g->active_y = sy;
    g->active_on = 1;
    g->active_power = 0;
    g->drop_count = 0;
    g->soft_rows = 0;
    g->fast_drop = 0;
    if (piece >= 1 && piece <= 7) g->spawned[piece]++;
    if (!fits_at(g, piece, 0, g->active_x, g->active_y)) {
        g->active_on = 0;
        if (g->score > g->best) g->best = g->score;
        g->phase = BF_PHASE_OVER;
        emit_simple(g, BF_EVT_GAMEOVER, g->score, g->level, g->lines);
        speak_over_helene(g);
        g->shake = 1.0f;
        g->flash = 0.8f;
    }
}

static void begin_play(BfGame *g) {
    g->options_open = 0;
    g->style_dd_open = 0;
    g->voice_busy = 0;
    g->voice_started = 0;
    int i;
    g->phase = BF_PHASE_PLAY;
    g->score = 0;
    g->lines = 0;
    g->level = g->start_level;
    g->lines_to_next = bf_first_level_lines(g->start_level);
    g->combo = 0;
    g->active_on = 0;
    g->has_prev = 0;
    g->prev_id = -1;
    g->next_id = bf_nes_pick(&g->rng, -1);
    g->are_left = 0;
    g->drop_count = 0;
    g->soft_rows = 0;
    g->fast_drop = 0;
    g->das_dir = 0;
    g->das_count = 0;
    g->speech_who = 0;
    g->speech_kind = 0;
    g->speech_ms = 0;
    g->sq_n = 0;
    for (i = 0; i < 8; i++) g->spawned[i] = 0;
    if (g->opt_style >= BF_MUSIC_STYLE_RANDOM || g->opt_style < 0)
        g->resolved_style = (int)(bf_rng(g) % (uint32_t)BF_MUSIC_STYLE_FILE_COUNT);
    else g->resolved_style = g->opt_style;
    bf_music_ensure_loop(g);
    memset(g->board, 0, sizeof(g->board));
    spawn_piece(g);
}

static void start_intro(BfGame *g) {
    g->phase = BF_PHASE_INTRO;
    g->ui_focus = 0;
    g->options_open = 0;
    g->style_dd_open = 0;
    g->intro_i = 0;
    g->intro_who = kIntroOrder[0];
    g->intro_line = 0;
    g->intro_line_ms = 0;
    g->intro_char_ms = 0;
    show_speech(g, g->intro_who, BF_SPEECH_INTRO, 0, 0);
}

static void to_title(BfGame *g) {
    int best = g->best;
    uint32_t rng = g->rng;
    int music = g->opt_music, style = g->opt_style, voice = g->opt_voice, vol = g->opt_volume, full = g->opt_full;
    int character = g->opt_character;
    int start = g->start_level;
    if (g->score > best) best = g->score;
    memset(g->board, 0, sizeof(g->board));
    g->best = best;
    g->rng = rng;
    g->phase = BF_PHASE_TITLE;
    g->ui_focus = 0;
    g->options_open = 0;
    g->style_dd_open = 0;
    g->score = 0;
    g->level = start;
    g->start_level = start;
    g->lines = 0;
    g->active_on = 0;
    g->speech_who = 0;
    g->speech_ms = 0;
    g->opt_music = music;
    g->opt_style = style;
    g->opt_voice = voice;
    g->opt_volume = vol;
    g->opt_full = full;
    g->opt_character = bf_clamp_character(character);
    g->ev_n = 0;
    g->cur_valid = 0;
    g->shake = 0;
    g->flash = 0;
}

static int try_shift(BfGame *g, int dx) {
    if (!g->active_on) return 0;
    if (!fits_at(g, g->active_piece, g->active_rot, g->active_x + dx, g->active_y)) return 0;
    g->active_x += dx;
    return 1;
}

static int try_rotate(BfGame *g, int dir) {
    /* 0 : sur place. Puis murs, sol, et plafond (apparition en haut de grille). */
    static const int kx[14] = {0, -1, 1, 0, -1, 1, -2, 2, 0, -1, 1, 0, -1, 1};
    static const int ky[14] = {0, 0, 0, 1, 1, 1, 0, 0, -1, -1, -1, -2, -2, -2};
    int rot, i, nx, ny;
    if (!g->active_on) return 0;
    rot = (g->active_rot + dir + 4) & 3;
    for (i = 0; i < 14; i++) {
        nx = g->active_x + kx[i];
        ny = g->active_y + ky[i];
        if (fits_at(g, g->active_piece, rot, nx, ny)) {
            g->active_rot = rot;
            g->active_x = nx;
            g->active_y = ny;
            return 1;
        }
    }
    return 0;
}

static void das_tick(BfGame *g, uint32_t keys) {
    int dir = 0;
    if ((keys & BF_KEY_LEFT) && !(keys & BF_KEY_RIGHT)) dir = -1;
    if ((keys & BF_KEY_RIGHT) && !(keys & BF_KEY_LEFT)) dir = 1;
    if (dir == 0) {
        g->das_dir = 0;
        g->das_count = 0;
        return;
    }
    if (dir != g->das_dir) {
        g->das_dir = dir;
        g->das_count = 0;
        try_shift(g, dir);
        return;
    }
    g->das_count++;
    if (g->das_count >= 16 && ((g->das_count - 16) % 6) == 0) try_shift(g, dir);
}

static void drop_tick(BfGame *g, int soft) {
    if (!g->active_on) return;
    if (fits_at(g, g->active_piece, g->active_rot, g->active_x, g->active_y - 1)) {
        g->active_y -= 1;
        if (soft) g->soft_rows += 1;
    } else {
        lock_piece(g);
    }
}

static void play_frame(BfGame *g, uint32_t keys, uint32_t edges) {
    int limit;
    /* Haut = rotation horaire (comme X). Z reste anti-horaire.
       Si le menu déroulant / options est ouvert, UP/DOWN naviguent la liste. */
    if (!g->style_dd_open && !g->options_open) {
        if (edges & (BF_KEY_ROT_CW | BF_KEY_UP)) try_rotate(g, 1);
        if (edges & BF_KEY_ROT_CCW) try_rotate(g, -1);
    }
    das_tick(g, keys);
    if (!g->active_on) {
        if (g->are_left > 0) {
            g->are_left--;
            if (g->are_left == 0 && g->phase == BF_PHASE_PLAY) spawn_piece(g);
        }
        return;
    }
    /* Plus de hard drop instantané (non-NES, 2 pts/case + verrou immédiat).
       Espace (BF_KEY_HARD) : descente rapide style NES, vitesse constante 1/2 G
       (2 images/case, ou la gravité du niveau si elle est déjà plus rapide),
       sans accélération. Un appui lance la chute jusqu'au sol ; les points
       (+1 par case) sont comptés au verrou, comme la descente lente.
       Bas / S (BF_KEY_SOFT) : même vitesse NES, relâchable. */
    if (edges & BF_KEY_HARD) g->fast_drop = 1;
    {
        int fast = (g->fast_drop || (keys & (BF_KEY_SOFT | BF_KEY_HARD))) ? 1 : 0;
        int grav = bf_gravity_frames(g->level);
        limit = fast ? (grav < 2 ? grav : 2) : grav;
        g->drop_count++;
        if (g->drop_count >= limit) {
            g->drop_count = 0;
            drop_tick(g, fast);
        }
    }
}

static void tick_intro(BfGame *g, int dt) {
    int wait;
    g->intro_char_ms += dt;
    g->intro_line_ms += dt;
    refresh_speech_vis(g);
    /* Tant que la voix parle, on ne passe pas à la réplique suivante. */
    if (g->opt_voice && g->voice_busy) return;
    /* Laisser le temps à l'hôte de démarrer la synthèse. */
    if (g->opt_voice && !g->voice_started && g->intro_line_ms < 800) return;
    wait = speech_wait_ms(g) + 280;
    if (g->intro_line_ms < wait) return;
    g->intro_line++;
    if (g->intro_line >= bf_intro_lines(g->intro_who)) {
        g->intro_i++;
        if (g->intro_i >= 6) {
            begin_play(g);
            return;
        }
        g->intro_who = kIntroOrder[g->intro_i];
        g->intro_line = 0;
        g->intro_char_ms = 0;
    }
    show_speech(g, g->intro_who, BF_SPEECH_INTRO, g->intro_line, 0);
}

static void dd_scroll_to(BfGame *g, int sel) {
    if (sel < 0) sel = 0;
    if (sel > BF_MUSIC_STYLE_RANDOM) sel = BF_MUSIC_STYLE_RANDOM;
    g->style_dd_sel = sel;
    if (g->style_dd_scroll > sel) g->style_dd_scroll = sel;
    if (g->style_dd_scroll < sel - (BF_DD_VISIBLE - 1))
        g->style_dd_scroll = sel - (BF_DD_VISIBLE - 1);
    if (g->style_dd_scroll < 0) g->style_dd_scroll = 0;
}

static void dd_apply(BfGame *g, int style, float sec) {
    if (style < 0 || style > BF_MUSIC_STYLE_RANDOM) style = BF_MUSIC_STYLE_RANDOM;
    bf_music_request_style(g, style, sec);
    g->style_dd_open = 0;
}

static int handle_dropdown_keys(BfGame *g, uint32_t edges) {
    if (!g->style_dd_open) return 0;
    if (edges & BF_KEY_UP) {
        dd_scroll_to(g, g->style_dd_sel - 1);
        bf_ui_tick_sound(g);
        return 1;
    }
    if (edges & BF_KEY_SOFT) {
        dd_scroll_to(g, g->style_dd_sel + 1);
        bf_ui_tick_sound(g);
        return 1;
    }
    if (edges & BF_KEY_OK) {
        dd_apply(g, g->style_dd_sel, BF_MUSIC_CROSSFADE_DROPDOWN_SEC);
        bf_ui_tick_sound(g);
        return 1;
    }
    if (edges & (BF_KEY_BACK | BF_KEY_PAUSE)) {
        g->style_dd_open = 0;
        bf_ui_tick_sound(g);
        return 1;
    }
    return 1; /* menu ouvert : on avale le reste */
}

static int handle_menu(BfGame *g, uint32_t edges) {
    if (g->style_dd_open) return handle_dropdown_keys(g, edges);
    if ((edges & BF_KEY_QUITMENU) &&
        (g->options_open || g->phase == BF_PHASE_TITLE || g->phase == BF_PHASE_INTRO
         || g->phase == BF_PHASE_PAUSE || g->phase == BF_PHASE_OVER)) {
        bf_ui_tick_sound(g);
        g->wants_quit = 1;
        return 1;
    }
    if ((edges & BF_KEY_OK) && g->ui_focus == BF_HIT_QUIT) {
        bf_ui_tick_sound(g);
        g->wants_quit = 1;
        return 1;
    }
    if (g->options_open) {
        if (edges & BF_KEY_BACK) {
            g->options_open = 0;
            g->style_dd_open = 0;
            bf_ui_tick_sound(g);
            return 1;
        }
        return 0;
    }
    if (g->phase == BF_PHASE_TITLE) {
        if (g->ui_focus >= BF_HIT_CHAR0 && g->ui_focus < BF_HIT_CHAR0 + 6) {
            int slot = g->ui_focus - BF_HIT_CHAR0;
            int col = slot % 3, row = slot / 3;
            if (edges & BF_KEY_LEFT) { col = (col + 2) % 3; }
            if (edges & BF_KEY_RIGHT) { col = (col + 1) % 3; }
            if (edges & (BF_KEY_UP | BF_KEY_SOFT)) { row = 1 - row; }
            if (edges & (BF_KEY_LEFT | BF_KEY_RIGHT | BF_KEY_UP | BF_KEY_SOFT)) {
                g->ui_focus = BF_HIT_CHAR0 + row * 3 + col;
                bf_ui_tick_sound(g);
                return 1;
            }
            if (edges & BF_KEY_OK) {
                g->opt_character = bf_char_slot_who(slot);
                bf_ui_tick_sound(g);
                return 1;
            }
        }
        if (edges & BF_KEY_LEFT) {
            g->start_level--;
            if (g->start_level < 0) g->start_level = 9;
            bf_ui_tick_sound(g);
        }
        if (edges & BF_KEY_RIGHT) {
            g->start_level++;
            if (g->start_level > 9) g->start_level = 0;
            bf_ui_tick_sound(g);
        }
        if (edges & (BF_KEY_UP | BF_KEY_SOFT)) {
            g->style_dd_open = 1;
            g->style_dd_sel = g->opt_style;
            if (g->style_dd_sel < 0 || g->style_dd_sel > BF_MUSIC_STYLE_RANDOM)
                g->style_dd_sel = 0;
            dd_scroll_to(g, g->style_dd_sel);
            if (edges & BF_KEY_UP) dd_scroll_to(g, g->style_dd_sel - 1);
            if (edges & BF_KEY_SOFT) dd_scroll_to(g, g->style_dd_sel + 1);
            bf_ui_tick_sound(g);
        }
        if (edges & BF_KEY_OK) {
            bf_ui_tick_sound(g);
            start_intro(g);
            return 1;
        }
        return 0;
    }
    if (g->phase == BF_PHASE_INTRO) {
        if (edges & (BF_KEY_OK | BF_KEY_BACK)) {
            begin_play(g);
            return 1;
        }
        return 0;
    }
    if (g->phase == BF_PHASE_PLAY) {
        if (edges & BF_KEY_PAUSE) {
            g->phase = BF_PHASE_PAUSE;
            return 1;
        }
        return 0;
    }
    if (g->phase == BF_PHASE_PAUSE) {
        if (edges & BF_KEY_PAUSE) {
            bf_ui_tick_sound(g);
            g->phase = BF_PHASE_PLAY;
            return 1;
        }
        return 0;
    }
    if (g->phase == BF_PHASE_OVER) {
        if (edges & BF_KEY_OK) {
            bf_ui_tick_sound(g);
            to_title(g);
            return 1;
        }
    }
    return 0;
}

void bf_game_request_quit(BfGame *g) {
    if (g) g->wants_quit = 1;
}

void bf_game_clear_quit(BfGame *g) {
    if (g) g->wants_quit = 0;
}

int bf_game_wants_quit(const BfGame *g) {
    return g && g->wants_quit ? 1 : 0;
}

void bf_game_click(BfGame *g, int id) {
    if (!g || id == BF_HIT_NONE) return;
    if (id == BF_HIT_QUIT) {
        if (bf_music_in_menu(g)) bf_ui_tick_sound(g);
        g->wants_quit = 1;
        return;
    }
    if (bf_music_in_menu(g)) bf_ui_tick_sound(g);
    if (id >= BF_HIT_LEVEL0 && id < BF_HIT_LEVEL0 + 10 && g->phase == BF_PHASE_TITLE) {
        g->start_level = id - BF_HIT_LEVEL0;
        return;
    }
    if (id >= BF_HIT_CHAR0 && id < BF_HIT_CHAR0 + 6 && g->phase == BF_PHASE_TITLE) {
        g->opt_character = bf_char_slot_who(id - BF_HIT_CHAR0);
        return;
    }
    if (id == BF_HIT_START && g->phase == BF_PHASE_TITLE) {
        start_intro(g);
        return;
    }
    if (id == BF_HIT_STYLE_PREV && (g->phase == BF_PHASE_TITLE || g->phase == BF_PHASE_PAUSE || g->options_open)) {
        g->opt_style--;
        if (g->opt_style < 0) g->opt_style = BF_MUSIC_STYLE_RANDOM;
        bf_music_request_style(g, g->opt_style, BF_MUSIC_CROSSFADE_DEFAULT_SEC);
        return;
    }
    if (id == BF_HIT_STYLE_NEXT && (g->phase == BF_PHASE_TITLE || g->phase == BF_PHASE_PAUSE || g->options_open)) {
        g->opt_style++;
        if (g->opt_style > BF_MUSIC_STYLE_RANDOM) g->opt_style = 0;
        bf_music_request_style(g, g->opt_style, BF_MUSIC_CROSSFADE_DEFAULT_SEC);
        return;
    }
    if (id == BF_HIT_OPTIONS) {
        g->options_open = 1;
        g->style_dd_open = 0;
        return;
    }
    if (id == BF_HIT_CLOSE) {
        g->options_open = 0;
        g->style_dd_open = 0;
        return;
    }
    if (id == BF_HIT_STYLE_MENU) {
        g->style_dd_open = g->style_dd_open ? 0 : 1;
        if (g->style_dd_open) {
            g->style_dd_sel = g->opt_style;
            if (g->style_dd_sel < 0 || g->style_dd_sel > BF_MUSIC_STYLE_RANDOM)
                g->style_dd_sel = 0;
            dd_scroll_to(g, g->style_dd_sel);
        }
        return;
    }
    if (id == BF_HIT_DROP_UP) {
        g->style_dd_scroll -= 1;
        if (g->style_dd_scroll < 0) g->style_dd_scroll = 0;
        return;
    }
    if (id == BF_HIT_DROP_DOWN) {
        if (g->style_dd_scroll < BF_DD_COUNT - BF_DD_VISIBLE) g->style_dd_scroll += 1;
        return;
    }
    if (id >= BF_HIT_STYLE_ITEM0 && id < BF_HIT_STYLE_ITEM0 + BF_DD_COUNT) {
        int style = id - BF_HIT_STYLE_ITEM0;
        float sec = g->style_dd_open ? BF_MUSIC_CROSSFADE_DROPDOWN_SEC : BF_MUSIC_CROSSFADE_DEFAULT_SEC;
        dd_apply(g, style, sec);
        return;
    }
    if (id == BF_HIT_MUSIC) {
        g->opt_music = g->opt_music ? 0 : 1;
        return;
    }
    if (id == BF_HIT_VOICE) {
        g->opt_voice = g->opt_voice ? 0 : 1;
        return;
    }
    if (id == BF_HIT_VOL_DN) {
        if (g->opt_volume > 0) g->opt_volume--;
        return;
    }
    if (id == BF_HIT_VOL_UP) {
        if (g->opt_volume < 10) g->opt_volume++;
        return;
    }
    if (id == BF_HIT_FULL) {
        g->opt_full = g->opt_full ? 0 : 1;
        return;
    }
    if (id == BF_HIT_PAUSE && g->phase == BF_PHASE_PLAY) {
        g->phase = BF_PHASE_PAUSE;
        return;
    }
    if (id == BF_HIT_RESUME && g->phase == BF_PHASE_PAUSE) {
        g->phase = BF_PHASE_PLAY;
        return;
    }
    if (id == BF_HIT_MENU && (g->phase == BF_PHASE_PAUSE || g->phase == BF_PHASE_OVER)) {
        to_title(g);
        return;
    }
    if (id == BF_HIT_REPLAY && g->phase == BF_PHASE_OVER) {
        begin_play(g);
        return;
    }
    if (id == BF_HIT_SKIP && g->phase == BF_PHASE_INTRO) {
        begin_play(g);
        return;
    }
}

int bf_game_dropdown_outside_click(BfGame *g) {
    if (!g || !g->style_dd_open) return 0;
    /* Fermeture seule : pas de JOUER, pas de bouton dessous, pas de style appliqué. */
    g->style_dd_open = 0;
    if (bf_music_in_menu(g)) bf_ui_tick_sound(g);
    return 1;
}

int bf_game_hover_id(const BfGame *g) { return g ? g->hover_id : 0; }

void bf_game_set_focus(BfGame *g, int id) {
    if (g) g->ui_focus = id;
}

int bf_game_focus_id(const BfGame *g) { return g ? g->ui_focus : 0; }

int bf_ui_focus_step(const BfHit *hits, int n, int cur, int dir) {
    int i, idx;
    if (!hits || n <= 0) return 0;
    if (dir >= 0) dir = 1;
    else dir = -1;
    idx = -1;
    for (i = 0; i < n; i++) {
        if (hits[i].id == cur) {
            idx = i;
            break;
        }
    }
    if (idx < 0) return hits[dir > 0 ? 0 : n - 1].id;
    idx += dir;
    if (idx < 0) idx = n - 1;
    if (idx >= n) idx = 0;
    return hits[idx].id;
}

static int hit_is_dropdown(int id) {
    if (id == BF_HIT_DROP_UP || id == BF_HIT_DROP_DOWN || id == BF_HIT_STYLE_MENU) return 1;
    if (id >= BF_HIT_STYLE_ITEM0 && id < BF_HIT_STYLE_ITEM0 + BF_DD_COUNT) return 1;
    return 0;
}

int bf_game_focus_step(BfGame *g, float w, float h, int dir) {
    BfHit hits[96];
    BfHit vis[96];
    int n, i, m, id;
    if (!g) return 0;
    n = bf_ui_hits(g, w, h, hits, 96);
    m = 0;
    for (i = 0; i < n && m < 96; i++) {
        if (g->style_dd_open && !hit_is_dropdown(hits[i].id)) continue;
        vis[m++] = hits[i];
    }
    id = bf_ui_focus_step(vis, m, g->ui_focus, dir);
    g->ui_focus = id;
    return id;
}


static int wrap_style(int style) {
    if (style < 0) return BF_MUSIC_STYLE_RANDOM;
    if (style > BF_MUSIC_STYLE_RANDOM) return 0;
    return style;
}

static int audible_style(const BfGame *g, int style) {
    if (style >= 0 && style < BF_MUSIC_STYLE_FILE_COUNT) return style;
    if (g->resolved_style >= 0 && g->resolved_style < BF_MUSIC_STYLE_FILE_COUNT) return g->resolved_style;
    return 0;
}

void bf_game_hover(BfGame *g, int id) {
    int preview = -1;
    int prev;
    if (!g) return;
    prev = g->hover_id;
    g->hover_id = id;
    if (id == BF_HIT_STYLE_NEXT) preview = audible_style(g, wrap_style(g->opt_style + 1));
    else if (id == BF_HIT_STYLE_PREV) preview = audible_style(g, wrap_style(g->opt_style - 1));
    else if (id >= BF_HIT_STYLE_ITEM0 && id < BF_HIT_STYLE_ITEM0 + BF_DD_COUNT)
        preview = audible_style(g, wrap_style(id - BF_HIT_STYLE_ITEM0));
    else if (id == BF_HIT_MUSIC || id == BF_HIT_STYLE_MENU) preview = audible_style(g, g->opt_style);
    g->preview_style = preview;
    if (id != prev && id != BF_HIT_NONE && bf_music_in_menu(g)) bf_ui_tick_sound(g);
}

static void push_hit(BfHit *out, int *n, int cap, int id, float x, float y, float w, float h) {
    if (*n >= cap) return;
    out[*n].id = id;
    out[*n].x = x;
    out[*n].y = y;
    out[*n].w = w;
    out[*n].h = h;
    (*n)++;
}

static void push_rect(BfHit *out, int *n, int cap, int id, const BfRect *r) {
    if (!r) return;
    push_hit(out, n, cap, id, r->x, r->y, r->w, r->h);
}

int bf_ui_hits(const BfGame *g, float w, float h, BfHit *out, int cap) {
    int n = 0, i;
    BfTitleChrome tc;
    BfOptionsChrome oc;
    BfDropChrome dc;
    /* VOL_UP, STYLE_PREV, STYLE_NEXT et FULL ne sont plus des zones :
       le volume est la barre (VOL_DN), le style passe par le menu déroulant. */
    if (!g || !out || cap <= 0 || w < 32 || h < 32) return 0;
    if (g->options_open) {
        bf_options_chrome(w, h, &oc);
        push_rect(out, &n, cap, BF_HIT_VOL_DN, &oc.volume);
        push_rect(out, &n, cap, BF_HIT_VOICE, &oc.voice);
        push_rect(out, &n, cap, BF_HIT_MUSIC, &oc.music);
        for (i = 0; i < oc.style_n; i++)
            push_rect(out, &n, cap, BF_HIT_STYLE_ITEM0 + i, &oc.style[i]);
        push_rect(out, &n, cap, BF_HIT_CLOSE, &oc.close);
        push_rect(out, &n, cap, BF_HIT_QUIT, &oc.quit);
    } else if (g->phase == BF_PHASE_TITLE) {
        bf_title_chrome(w, h, &tc);
        for (i = 0; i < 10; i++) push_rect(out, &n, cap, BF_HIT_LEVEL0 + i, &tc.level[i]);
        push_rect(out, &n, cap, BF_HIT_START, &tc.play);
        push_rect(out, &n, cap, BF_HIT_STYLE_MENU, &tc.drop);
        push_rect(out, &n, cap, BF_HIT_MUSIC, &tc.music);
        push_rect(out, &n, cap, BF_HIT_VOICE, &tc.voice);
        push_rect(out, &n, cap, BF_HIT_OPTIONS, &tc.options);
        push_rect(out, &n, cap, BF_HIT_QUIT, &tc.quit);
        for (i = 0; i < 6; i++)
            if (tc.char_cell[i].w > 4.0f && tc.char_cell[i].h > 4.0f)
                push_rect(out, &n, cap, BF_HIT_CHAR0 + i, &tc.char_cell[i]);
    } else if (g->phase == BF_PHASE_INTRO) {
        BfIntroChrome ic;
        bf_intro_chrome(w, h, &ic);
        push_rect(out, &n, cap, BF_HIT_STYLE_MENU, &ic.style);
        push_rect(out, &n, cap, BF_HIT_SKIP, &ic.skip);
        push_rect(out, &n, cap, BF_HIT_QUIT, &ic.quit);
    } else if (g->phase == BF_PHASE_PLAY) {
        BfPlayChrome pc;
        bf_play_chrome(w, h, &pc);
        push_rect(out, &n, cap, BF_HIT_PAUSE, &pc.pause);
        push_rect(out, &n, cap, BF_HIT_STYLE_MENU, &pc.style);
    } else if (g->phase == BF_PHASE_PAUSE) {
        BfPauseChrome zc;
        bf_pause_chrome(w, h, &zc);
        push_rect(out, &n, cap, BF_HIT_RESUME, &zc.resume);
        push_rect(out, &n, cap, BF_HIT_MENU, &zc.menu);
        push_rect(out, &n, cap, BF_HIT_MUSIC, &zc.music);
        push_rect(out, &n, cap, BF_HIT_VOICE, &zc.voice);
        push_rect(out, &n, cap, BF_HIT_STYLE_MENU, &zc.style);
        push_rect(out, &n, cap, BF_HIT_OPTIONS, &zc.options);
        push_rect(out, &n, cap, BF_HIT_QUIT, &zc.quit);
        push_rect(out, &n, cap, BF_HIT_STYLE_MENU, &zc.top_style);
        push_rect(out, &n, cap, BF_HIT_RESUME, &zc.top_pause);
    } else if (g->phase == BF_PHASE_OVER) {
        BfOverChrome oc;
        bf_over_chrome(w, h, &oc);
        push_rect(out, &n, cap, BF_HIT_REPLAY, &oc.replay);
        push_rect(out, &n, cap, BF_HIT_MENU, &oc.menu);
        push_rect(out, &n, cap, BF_HIT_QUIT, &oc.quit);
    }
    if (g->style_dd_open && !g->options_open) {
        BfRect anchor;
        memset(&dc, 0, sizeof(dc));
        bf_dropdown_anchor(g->phase, w, h, &anchor);
        if (anchor.w > 1.0f && anchor.h > 1.0f) {
            bf_dropdown_chrome(w, h, &anchor, g->style_dd_scroll, &dc);
            push_rect(out, &n, cap, BF_HIT_DROP_UP, &dc.up);
            for (i = 0; i < dc.visible; i++)
                push_rect(out, &n, cap, BF_HIT_STYLE_ITEM0 + dc.first + i, &dc.items[i]);
            push_rect(out, &n, cap, BF_HIT_DROP_DOWN, &dc.down);
        }
    }
    return n;
}

void bf_options_default(BfOptions *o) {
    if (!o) return;
    o->music_on = 1;
    o->style = 0;
    o->voice_on = 1;
    o->volume = 8;
    o->fullscreen = 0;
    o->selected_character = BF_CHAR_HUGO;
}

int bf_options_load(const char *path, BfOptions *o) {
    FILE *f;
    char line[128];
    char key[32];
    int val;
    bf_options_default(o);
    if (!path || !o) return 0;
    f = bf_fopen_utf8(path, "r");
    if (!f) return 0;
    /* Ligne par ligne : une entrée illisible n'empêche plus de lire la suite. */
    while (fgets(line, (int)sizeof(line), f)) {
        if (sscanf(line, "%31s %d", key, &val) != 2) continue;
        if (!strcmp(key, "music")) o->music_on = val ? 1 : 0;
        else if (!strcmp(key, "style")) o->style = val;
        else if (!strcmp(key, "voice")) o->voice_on = val ? 1 : 0;
        else if (!strcmp(key, "volume")) o->volume = val;
        else if (!strcmp(key, "full")) o->fullscreen = val ? 1 : 0;
        else if (!strcmp(key, "character")) o->selected_character = val;
    }
    fclose(f);
    if (o->style < 0 || o->style > BF_MUSIC_STYLE_RANDOM) o->style = 0;
    o->selected_character = bf_clamp_character(o->selected_character);
    if (o->volume < 0) o->volume = 0;
    if (o->volume > 10) o->volume = 10;
    return 1;
}

int bf_options_save(const char *path, const BfOptions *o) {
    FILE *f;
    char tmp[1024];
    int n;
    if (!path || !o) return 0;
    n = snprintf(tmp, sizeof(tmp), "%s.tmp", path);
    if (n < 0 || (size_t)n >= sizeof(tmp)) {
        f = bf_fopen_utf8(path, "w");
        if (!f) return 0;
        if (fprintf(f, "music %d\nstyle %d\nvoice %d\nvolume %d\nfull %d\ncharacter %d\n", o->music_on, o->style, o->voice_on, o->volume,
                    o->fullscreen, bf_clamp_character(o->selected_character)) < 0) {
            fclose(f);
            return 0;
        }
        return fclose(f) == 0;
    }
    f = bf_fopen_utf8(tmp, "w");
    if (!f) return 0;
    if (fprintf(f, "music %d\nstyle %d\nvoice %d\nvolume %d\nfull %d\ncharacter %d\n", o->music_on, o->style, o->voice_on, o->volume,
                o->fullscreen, bf_clamp_character(o->selected_character)) < 0) {
        fclose(f);
        return 0;
    }
    if (fclose(f) != 0) return 0;
    if (bf_rename_utf8(tmp, path) != 0) return 0;
    return 1;
}

void bf_game_apply_options(BfGame *g, const BfOptions *o) {
    if (!g || !o) return;
    g->opt_music = o->music_on ? 1 : 0;
    g->opt_style = o->style;
    if (g->opt_style < 0 || g->opt_style > BF_MUSIC_STYLE_RANDOM) g->opt_style = 0;
    g->opt_voice = o->voice_on ? 1 : 0;
    g->opt_volume = o->volume;
    if (g->opt_volume < 0) g->opt_volume = 0;
    if (g->opt_volume > 10) g->opt_volume = 10;
    g->opt_full = o->fullscreen ? 1 : 0;
    g->opt_character = bf_clamp_character(o->selected_character);
    g->resolved_style = (g->opt_style >= BF_MUSIC_STYLE_RANDOM) ? 0 : g->opt_style;
    bf_music_ensure_loop(g);
}

void bf_game_read_options(const BfGame *g, BfOptions *o) {
    if (!o) return;
    bf_options_default(o);
    if (!g) return;
    o->music_on = g->opt_music;
    o->style = g->opt_style;
    o->voice_on = g->opt_voice;
    o->volume = g->opt_volume;
    o->fullscreen = g->opt_full;
    o->selected_character = bf_clamp_character(g->opt_character);
}

static void decay_fx(BfGame *g, int dt) {
    float d = (float)dt;
    g->shake -= d * 0.0011f;
    if (g->shake < 0) g->shake = 0;
    g->flash -= d * 0.0022f;
    if (g->flash < 0) g->flash = 0;
    if (g->speech_ms > 0 && g->phase != BF_PHASE_INTRO) {
        g->speech_ms -= dt;
        if (g->speech_ms < 0) g->speech_ms = 0;
    }
}


void bf_game_set_speech_audio_ms(BfGame *g, int ms) {
    if (!g) return;
    if (ms < 0) ms = 0;
    if (ms > 30000) ms = 30000;
    g->speech_audio_ms = ms;
}

float bf_voice_gain(const BfGame *g) {
    float v;
    if (!g || !g->opt_voice) return 0.0f;
    v = (float)g->opt_volume / 10.0f * 1.55f;
    if (v < 0.0f) v = 0.0f;
    if (v > 1.0f) v = 1.0f;
    return v;
}

void bf_scores_clear(BfScores *s) {
    if (!s) return;
    memset(s, 0, sizeof(*s));
}

int bf_scores_load(const char *path, BfScores *s) {
    FILE *f;
    char line[128];
    char key[32];
    int val;
    bf_scores_clear(s);
    if (!path || !s) return 0;
    f = bf_fopen_utf8(path, "r");
    if (!f) return 0;
    while (fgets(line, (int)sizeof(line), f)) {
        if (sscanf(line, "%31s %d", key, &val) != 2) continue;
        if (!strcmp(key, "best")) {
            if (val > s->best) s->best = val;
        } else if (!strcmp(key, "score") && val > 0) {
            bf_scores_add(s, val);
        }
    }
    fclose(f);
    if (s->best < (s->n ? s->entries[0] : 0)) s->best = s->n ? s->entries[0] : 0;
    return 1;
}

int bf_scores_save(const char *path, const BfScores *s) {
    FILE *f;
    char tmp[1024];
    int i, n, direct = 0;
    if (!path || !s) return 0;
    n = snprintf(tmp, sizeof(tmp), "%s.tmp", path);
    if (n < 0 || (size_t)n >= sizeof(tmp)) {
        direct = 1;
        f = bf_fopen_utf8(path, "w");
    } else {
        f = bf_fopen_utf8(tmp, "w");
    }
    if (!f) return 0;
    if (fprintf(f, "best %d\n", s->best) < 0) {
        fclose(f);
        return 0;
    }
    for (i = 0; i < s->n && i < BF_SCORES_MAX; i++) {
        if (fprintf(f, "score %d\n", s->entries[i]) < 0) {
            fclose(f);
            return 0;
        }
    }
    if (fclose(f) != 0) return 0;
    if (!direct && bf_rename_utf8(tmp, path) != 0) return 0;
    return 1;
}

int bf_scores_add(BfScores *s, int score) {
    int i, j, placed = 0;
    if (!s || score <= 0) return 0;
    if (score > s->best) s->best = score;
    for (i = 0; i < s->n; i++) {
        if (s->entries[i] == score) return 1;
        if (score > s->entries[i]) break;
    }
    if (s->n < BF_SCORES_MAX) s->n++;
    if (i >= s->n) return (s->n > 0 && s->entries[s->n - 1] == score);
    for (j = s->n - 1; j > i; j--) s->entries[j] = s->entries[j - 1];
    s->entries[i] = score;
    (void)placed;
    return 1;
}

void bf_game_apply_scores(BfGame *g, const BfScores *s) {
    if (!g || !s) return;
    if (s->best > g->best) g->best = s->best;
}

void bf_game_read_best(const BfGame *g, BfScores *s) {
    if (!g || !s) return;
    if (g->best > 0) bf_scores_add(s, g->best);
    if (g->phase == BF_PHASE_OVER && g->score > 0) bf_scores_add(s, g->score);
}

BfGame *bf_game_create(uint32_t seed) {
    BfGame *g = (BfGame *)calloc(1, sizeof(BfGame));
    int i;
    if (!g) return 0;
    g->rng = seed ? seed : 0xC0FFEE01u;
    g->phase = BF_PHASE_TITLE;
    g->level = 0;
    g->start_level = 0;
    g->lines_to_next = bf_first_level_lines(0);
    g->prev_id = -1;
    g->opt_music = 1;
    g->opt_voice = 1;
    g->opt_volume = 8;
    g->opt_character = BF_CHAR_HUGO;
    g->wants_quit = 0;
    g->preview_style = -1;
    g->resolved_style = 0;
    g->menu_style = -1;
    g->menu_prev_style = -1;
    g->menu_puce_steps = 0;
    g->music_play_serial = 0;
    g->music_xfade_sec = BF_MUSIC_CROSSFADE_DEFAULT_SEC;
    g->music_bank = BF_MUSIC_BANK_V3;
    g->music_v4_pos = -1;
    g->music_v4_n = 0;
    g->music_v4_i = 0;
    g->voice_busy = 0;
    g->voice_started = 0;
    g->speech_audio_ms = 0;
    g->speech_vis[0] = 0;
    g->options_open = 0;
    g->style_dd_open = 0;
    g->style_dd_sel = 0;
    g->style_dd_scroll = 0;
    for (i = 0; i < 8; i++) {
        g->last_line[i] = -1;
        g->last_face[i] = -1;
    }
    atomic_init(&g->audio_wr, 0u);
    atomic_init(&g->audio_rd, 0u);
    return g;
}

void bf_game_destroy(BfGame *g) { free(g); }

void bf_game_tick(BfGame *g, uint32_t keys, int dt_ms) {
    uint32_t edges;
    int frames = 0;
    if (!g) return;
    bf_music_ensure_loop(g);
    if (dt_ms < 0) dt_ms = 0;
    if (dt_ms > 5000) dt_ms = 5000;
    edges = keys & ~g->keys_prev;
    g->keys_prev = keys;
    if (g->phase != BF_PHASE_PAUSE) {
        g->time_sec += (double)dt_ms / 1000.0;
        decay_fx(g, dt_ms);
    }
    refresh_speech_vis(g);
    if (handle_menu(g, edges)) return;
    if (g->phase == BF_PHASE_INTRO) {
        tick_intro(g, dt_ms);
        return;
    }
    if (g->phase != BF_PHASE_PLAY) {
        g->frame_acc = 0;
        return;
    }
    g->frame_acc += (int64_t)dt_ms * 600988LL;
    while (g->frame_acc >= 10000000LL && frames < 6) {
        g->frame_acc -= 10000000LL;
        play_frame(g, keys, frames == 0 ? edges : 0);
        frames++;
        if (g->phase != BF_PHASE_PLAY) break;
    }
}

void bf_debug_frames(BfGame *g, int frames, uint32_t keys) {
    int i;
    uint32_t edges;
    if (!g || frames <= 0) return;
    if (frames > 5000) frames = 5000;
    edges = keys & ~g->keys_prev;
    g->keys_prev = keys;
    for (i = 0; i < frames; i++) {
        if (g->phase != BF_PHASE_PLAY) break;
        play_frame(g, keys, i == 0 ? edges : 0);
    }
}

void bf_view(const BfGame *g, BfView *out) {
    float life = 0, zoom = 0;
    if (!out) return;
    memset(out, 0, sizeof(*out));
    out->speech_text = "";
    if (!g) return;
    out->phase = g->phase;
    out->mode = 0;
    out->score = g->score;
    out->best = g->best > g->score ? g->best : g->score;
    out->level = g->level;
    out->lines = g->lines;
    out->combo = g->combo;
    out->hold = 0;
    out->hold_locked = 0;
    out->next0 = (g->phase == BF_PHASE_PLAY || g->phase == BF_PHASE_PAUSE) ? g->next_id + 1 : 0;
    out->next1 = 0;
    out->next2 = 0;
    out->start_level = g->start_level;
    out->speech_face = g->speech_face;
    out->speech_rate = g->speech_rate > 0 ? g->speech_rate : 0.48f;
    out->active_piece = g->active_on ? g->active_piece : 0;
    out->active_rot = g->active_rot;
    out->active_x = g->active_x;
    out->active_y = g->active_y;
    out->active_power = 0;
    out->active_on = g->active_on;
    out->ghost_y = g->active_y;
    if (g->active_on) {
        int gy = g->active_y;
        while (fits_at(g, g->active_piece, g->active_rot, g->active_x, gy - 1)) gy--;
        out->ghost_y = gy;
    }
    out->shake = g->shake;
    out->flash = g->flash;
    out->hue = (float)((g->level % 10) * 36);
    out->time_sec = (float)g->time_sec;
    out->speech_who = g->speech_who;
    out->speech_kind = g->speech_kind;
    out->speech_index = g->speech_index;
    out->speech_serial = g->speech_serial;
    if (g->speech_who) {
        if (g->phase == BF_PHASE_INTRO) {
            life = g->voice_busy ? 1.0f : 0.0f;
        } else {
            life = g->speech_ms <= 0 ? 1.0f : (float)g->speech_ms / 2600.0f;
            if (life < 0) life = 0;
            if (life > 1) life = 1;
            if (!g->voice_busy && g->opt_voice) life = 0;
        }
    }
    out->speech_life = life;
    out->intro_character = (g->phase == BF_PHASE_INTRO) ? g->intro_who : 0;
    out->intro_line = g->intro_line;
    if (g->phase == BF_PHASE_INTRO) {
        zoom = (float)g->intro_char_ms / 700.0f;
        if (zoom < 0) zoom = 0;
        if (zoom > 1) zoom = 1;
        zoom = zoom * zoom * (3.0f - 2.0f * zoom);
    }
    out->intro_zoom = zoom;
    out->intro_spin = (1.0f - zoom) * 2.6f;
    if (g->phase == BF_PHASE_INTRO) {
        out->pose = BF_POSE_INTRO;
        out->pose_t = zoom;
    } else if (g->speech_who == BF_CHAR_SAM && g->speech_kind == BF_SPEECH_QUIP) {
        out->pose = BF_POSE_FLY;
        out->pose_t = 1.0f - life;
    } else {
        out->pose = BF_POSE_TALK;
        out->pose_t = 1.0f - life;
    }
    if (g->phase == BF_PHASE_INTRO && g->speech_who) {
        out->speech_text = g->speech_vis;
    } else {
        out->speech_text = g->speech_who ? bf_speech_line(g->speech_who, g->speech_kind, g->speech_index) : "";
    }
    if (!out->speech_text) out->speech_text = "";
    out->banner_morph = 0;
    out->banner_chain = 0;
    out->banner_power = 0;
    out->banner_power_t = 0;
    out->music_on = g->opt_music ? 1 : 0;
    out->voice_on = g->opt_voice ? 1 : 0;
    out->music_style = g->opt_style;
    if (g->preview_style >= 0 && g->preview_style < BF_MUSIC_STYLE_FILE_COUNT)
        out->music_playing = g->preview_style;
    else if (bf_music_file_index(g) >= 0)
        out->music_playing = bf_music_loop_style(bf_music_file_index(g));
    else
        out->music_playing = 0;
    out->volume = g->opt_volume;
    out->fullscreen = g->opt_full ? 1 : 0;
    out->hover_id = g->hover_id;
    out->focus_id = g->ui_focus;
    out->voice_busy = g->voice_busy;
    out->options_open = g->options_open;
    out->style_dd_open = g->style_dd_open;
    out->style_dd_sel = g->style_dd_sel;
    out->style_dd_scroll = g->style_dd_scroll;
    out->selected_character = bf_clamp_character(g->opt_character);
}

int bf_poll_event(BfGame *g) {
    if (!g || g->ev_n <= 0) {
        if (g) g->cur_valid = 0;
        return 0;
    }
    g->cur = g->ev[g->ev_h];
    g->ev_h = (g->ev_h + 1) % BF_EV_CAP;
    g->ev_n--;
    g->cur_valid = 1;
    return 1;
}
int bf_event_type(const BfGame *g) { return (g && g->cur_valid) ? g->cur.type : 0; }
int bf_event_a(const BfGame *g) { return (g && g->cur_valid) ? g->cur.a : 0; }
int bf_event_b(const BfGame *g) { return (g && g->cur_valid) ? g->cur.b : 0; }
int bf_event_c(const BfGame *g) { return (g && g->cur_valid) ? g->cur.c : 0; }
int bf_event_cell_count(const BfGame *g) { return (g && g->cur_valid) ? g->cur.cell_count : 0; }
void bf_event_cell(const BfGame *g, int index, int *col, int *row, int *piece) {
    if (col) *col = -1;
    if (row) *row = -1;
    if (piece) *piece = 0;
    if (!g || !g->cur_valid || index < 0 || index >= g->cur.cell_count) return;
    if (col) *col = g->cur.cx[index];
    if (row) *row = g->cur.cy[index];
    if (piece) *piece = g->cur.cp[index];
}
int bf_board(const BfGame *g, int x, int y) {
    if (!g || x < 0 || x >= BF_COLS || y < 0 || y >= BF_ROWS) return 0;
    return g->board[y][x];
}
int bf_active_cells(const BfGame *g, int *xs, int *ys) {
    if (!g || !g->active_on) return 0;
    return abs_cells(g->active_piece, g->active_rot, g->active_x, g->active_y, xs, ys);
}
int bf_ghost_cells(const BfGame *g, int *xs, int *ys) {
    int gy;
    if (!g || !g->active_on) return 0;
    gy = g->active_y;
    while (fits_at(g, g->active_piece, g->active_rot, g->active_x, gy - 1)) gy--;
    return abs_cells(g->active_piece, g->active_rot, g->active_x, gy, xs, ys);
}

void bf_camera_look(const BfGame *g, float eye[3], float target[3], float up[3], float *fov_deg) {
    float t = g ? (float)g->time_sec : 0;
    float shake = g ? g->shake : 0;
    float yaw = sinf(t * 0.35f) * 0.08f;
    if (!eye || !target || !up || !fov_deg) return;
    eye[0] = sinf(yaw) * 24.0f;
    eye[1] = 11.5f + sinf(t * 0.8f) * 0.25f;
    eye[2] = cosf(yaw) * 24.0f;
    eye[0] += sinf(t * 47.0f + 1.3f) * shake * 0.35f;
    eye[1] += cosf(t * 53.0f + 0.7f) * shake * 0.25f;
    target[0] = 0;
    target[1] = 9.0f;
    target[2] = 0;
    up[0] = 0;
    up[1] = 1;
    up[2] = 0;
    *fov_deg = 38.0f;
}

void bf_debug_set_cell(BfGame *g, int x, int y, int piece) {
    if (!g || x < 0 || x >= BF_COLS || y < 0 || y >= BF_ROWS) return;
    if (piece < 0 || piece > 7) piece = 0;
    g->board[y][x] = (uint8_t)piece;
}
void bf_debug_fill_row(BfGame *g, int y, int piece) {
    int x;
    if (!g || y < 0 || y >= BF_ROWS) return;
    if (piece < 1 || piece > 7) piece = 1;
    for (x = 0; x < BF_COLS; x++) g->board[y][x] = (uint8_t)piece;
}
void bf_debug_resolve(BfGame *g) {
    if (!g) return;
    clear_naive(g);
}
void bf_debug_begin_play(BfGame *g) {
    if (!g) return;
    begin_play(g);
}
void bf_debug_force_active(BfGame *g, int piece, int rot, int x, int y) {
    if (!g) return;
    g->phase = BF_PHASE_PLAY;
    g->active_on = 1;
    g->active_piece = piece;
    g->active_rot = rot & 3;
    g->active_x = x;
    g->active_y = y;
    g->are_left = 0;
    g->drop_count = 0;
}
void bf_debug_set_power(BfGame *g, int power) { (void)g; (void)power; }
void bf_debug_set_mode(BfGame *g, int mode) {
    if (g) g->mode = mode;
}
void bf_debug_set_level(BfGame *g, int level) {
    if (!g) return;
    if (level < 0) level = 0;
    g->level = level;
}
void bf_debug_set_lines(BfGame *g, int lines) {
    if (!g) return;
    if (lines < 0) lines = 0;
    g->lines = lines;
}
void bf_debug_set_start_level(BfGame *g, int level) {
    if (!g) return;
    if (level < 0) level = 0;
    if (level > 9) level = 9;
    g->start_level = level;
}
void bf_debug_set_shake(BfGame *g, float shake) {
    if (g) g->shake = shake;
}
int bf_debug_count_cells(const BfGame *g) {
    int x, y, n = 0;
    if (!g) return 0;
    for (y = 0; y < BF_ROWS; y++)
        for (x = 0; x < BF_COLS; x++)
            if (g->board[y][x]) n++;
    return n;
}
int bf_debug_check(const BfGame *g) {
    int x, y, i, xs[4], ys[4];
    if (!g) return 1;
    if (g->level < 0) return 2;
    if (g->score < 0) return 3;
    if (g->phase < 0 || g->phase > BF_PHASE_OVER) return 4;
    for (y = 0; y < BF_ROWS; y++)
        for (x = 0; x < BF_COLS; x++)
            if (g->board[y][x] > 7) return 6;
    if (g->active_on && g->phase == BF_PHASE_PLAY) {
        abs_cells(g->active_piece, g->active_rot, g->active_x, g->active_y, xs, ys);
        for (i = 0; i < 4; i++)
            if (!in_field(xs[i], ys[i])) return 8;
    }
    return 0;
}

/* --- Mise en page partagée (Bob et Mac identiques) --- */

float bf_ui_unit(float W, float H) {
    float u = W / 1280.0f, v = H / 800.0f;
    if (v < u) u = v;
    if (u < 0.60f) u = 0.60f;
    if (u > 3.0f) u = 3.0f;
    return u;
}

void bf_title_chrome(float W, float H, BfTitleChrome *o) {
    float u, aw = 0, ah = 0, titleH, titleW, refW, sloganH, comH, chrome, minGrid, cardW, gridW, cardH, total, overflow, top, margin, gap, y, half;
    int i;
    if (!o) return;
    memset(o, 0, sizeof(*o));
    if (W < 32 || H < 32) return;
    u = bf_ui_unit(W, H);
    o->u = u;
    margin = 12.0f * u;
    cardW = W - margin * 2.0f;
    if (cardW > 680.0f * u) cardW = 680.0f * u;
    gridW = cardW - 40.0f * u;
    bf_title_art_size(&aw, &ah);
    if (aw < 1) aw = 256.0f;
    if (ah < 1) ah = 72.0f;
    /* Échelle d'origine (256 de large) : le « 3D » reste à la même taille ; BLOC Fugère, déjà 2× dans l'art, apparaît 2× à l'écran. */
    refW = BF_TITLE_ART_REF_W;
    if (refW < 1) refW = 256.0f;
    titleH = gridW * (ah / refW);
    titleW = gridW * (aw / refW);
    if (titleW > W - margin * 2.0f && titleW > 1.0f) {
        float fit = (W - margin * 2.0f) / titleW;
        titleW *= fit;
        titleH *= fit;
    }
    /* Slogan : 3 lignes de 18 pt entièrement sous le titre (la broche 3D
       déborde un peu du cadre). Bande 8 + 26 + 26 + 28 = 88 u. */
    sloganH = 88.0f * u;
    /* Place pour le bandeau du commentateur sous les slogans du logo. */
    comH = (BF_COM_BANDE_H + BF_COM_BANDE_GAP + 4.0f) * (u < BF_COM_BANDE_U_MIN ? BF_COM_BANDE_U_MIN : u);
    chrome = (12 + 24 + 48 + 36 + 34 + 16 + 46 + 12 + 40 + 16 + 48) * u;
    /* Grille 2x3 + noms : on réserve la place, quitte à réduire le logo. */
    minGrid = 180.0f * u;
    cardH = chrome + minGrid;
    if (cardH > 560.0f * u) cardH = 560.0f * u;
    total = titleH + sloganH + 8.0f * u + comH + cardH;
    if (total > H - margin * 2.0f && titleH > 1.0f) {
        float maxTitle = (H - margin * 2.0f) - sloganH - 8.0f * u - comH - cardH;
        /* Garder un titre lisible : le slogan se centre sur la carte, pas sur un logo écrasé. */
        if (maxTitle < 72.0f * u) maxTitle = 72.0f * u;
        if (titleH > maxTitle) {
            float s = maxTitle / titleH;
            titleH = maxTitle;
            titleW *= s;
        }
        total = titleH + sloganH + 8.0f * u + comH + cardH;
        if (total > H - margin * 2.0f) {
            overflow = total - (H - margin * 2.0f);
            cardH = cardH - overflow;
            if (cardH < chrome + 140.0f * u) cardH = chrome + 140.0f * u;
        }
    }
    top = (H - (titleH + sloganH + 8.0f * u + comH + cardH)) * 0.5f;
    if (top < margin) top = margin;
    o->title.x = (W - titleW) * 0.5f;
    o->title.y = top;
    o->title.w = titleW;
    o->title.h = titleH;
    o->slogan0_y = o->title.y + o->title.h + 8.0f * u;
    o->slogan1_y = o->slogan0_y + 26.0f * u;
    o->slogan2_y = o->slogan0_y + 52.0f * u;
    o->card.x = (W - cardW) * 0.5f;
    o->card.y = o->title.y + o->title.h + sloganH + 8.0f * u + comH;
    o->card.w = cardW;
    o->card.h = cardH;
    if (o->card.h < chrome + minGrid) o->card.h = chrome + minGrid;
    if (o->card.y + o->card.h > H - margin) {
        o->card.h = (H - margin) - o->card.y;
        if (o->card.h < chrome + 80.0f * u) {
            float need = chrome + 80.0f * u;
            float shift = need - o->card.h;
            o->card.h = need;
            if (o->title.y - shift >= margin * 0.5f) {
                o->title.y -= shift;
                o->slogan0_y -= shift;
                o->slogan1_y -= shift;
                o->slogan2_y -= shift;
                o->card.y -= shift;
            }
            if (o->card.y + o->card.h > H - margin)
                o->card.h = (H - margin) - o->card.y;
            if (o->card.h < 8.0f * u) o->card.h = 8.0f * u;
        }
    }
    y = o->card.y + 24.0f * u;
    o->hint_y = y;
    y += 24.0f * u;
    o->style_y = y;
    o->drop.x = o->card.x + 24.0f * u;
    o->drop.y = y;
    o->drop.w = o->card.w - 48.0f * u;
    o->drop.h = 40.0f * u;
    /* 8*u sous le bouton STYLE (pas de contact avec son cadre).
       36*u ensuite : le libellé reste plus haut, avec un vide clair au-dessus des 0–9. */
    y += 48.0f * u;
    o->level_lbl_y = y;
    /* Rangée des niveaux 0-9 : mesurée sur capture, l'espace sous « NIVEAU DE DÉPART » (46 px)
       dépassait celui au-dessus de JOUER (39 px). On remonte la rangée de 1,3 u (≈ 3,5 px à u=2,7)
       pour des marges haut/bas égales ; JOUER ne bouge pas (16 u -> 17,3 u plus bas). */
    y += 34.7f * u;
    gap = 8.0f * u;
    {
        float lw = (o->card.w - 48.0f * u - gap * 9.0f) / 10.0f;
        float lh = 34.0f * u;
        for (i = 0; i < 10; i++) {
            o->level[i].x = o->card.x + 24.0f * u + (float)i * (lw + gap);
            o->level[i].y = y;
            o->level[i].w = lw;
            o->level[i].h = lh;
        }
        y += lh + 17.3f * u;
    }
    o->play.x = o->card.x + 24.0f * u;
    o->play.y = y;
    o->play.w = o->card.w - 48.0f * u;
    o->play.h = 46.0f * u;
    y += 56.0f * u;
    o->toggle_y = y;
    half = (o->card.w - 48.0f * u - 8.0f * u) * 0.5f;
    o->music.x = o->card.x + 24.0f * u;
    o->music.y = y;
    o->music.w = half;
    o->music.h = 40.0f * u;
    o->voice.x = o->card.x + 24.0f * u + half + 8.0f * u;
    o->voice.y = y;
    o->voice.w = half;
    o->voice.h = 40.0f * u;
    y += 48.0f * u;
    o->options.x = o->card.x + 24.0f * u;
    o->options.y = y;
    o->options.w = o->card.w - 48.0f * u;
    o->options.h = 40.0f * u;
    y += 52.0f * u;
    o->quit.w = o->card.w - 48.0f * u;
    o->quit.h = 40.0f * u;
    o->quit.x = o->card.x + 24.0f * u;
    o->quit.y = o->card.y + o->card.h - 24.0f * u - o->quit.h;
    o->grid.x = o->card.x + 24.0f * u;
    o->grid.y = y - 4.0f * u;
    o->grid.w = o->card.w - 48.0f * u;
    o->grid.h = o->quit.y - 10.0f * u - o->grid.y;
    if (o->grid.h < 8.0f * u) o->grid.h = 8.0f * u;
    {
        float cw = o->grid.w / 3.0f, ch = o->grid.h / 2.0f;
        float pad = 6.0f * u;
        float name_h = 18.0f * u;
        if (name_h + pad * 2.0f > ch * 0.45f) name_h = ch * 0.45f - pad;
        if (name_h < 10.0f * u) name_h = 10.0f * u;
        for (i = 0; i < 6; i++) {
            int col = i % 3, row = i / 3;
            BfRect *cell = &o->char_cell[i];
            cell->x = o->grid.x + cw * (float)col;
            cell->y = o->grid.y + ch * (float)row;
            cell->w = cw;
            cell->h = ch;
            o->char_head[i].x = cell->x + pad;
            o->char_head[i].y = cell->y + pad;
            o->char_head[i].w = cell->w - pad * 2.0f;
            o->char_head[i].h = cell->h - pad * 2.0f - name_h;
            if (o->char_head[i].h < 8.0f * u) o->char_head[i].h = 8.0f * u;
            o->char_name[i].x = cell->x + pad;
            o->char_name[i].y = o->char_head[i].y + o->char_head[i].h;
            o->char_name[i].w = cell->w - pad * 2.0f;
            o->char_name[i].h = name_h;
            if (o->char_name[i].y + o->char_name[i].h > cell->y + cell->h - 2.0f * u)
                o->char_name[i].h = (cell->y + cell->h - 2.0f * u) - o->char_name[i].y;
            if (o->char_name[i].h < 1.0f) o->char_name[i].h = 1.0f;
        }
    }
}

void bf_options_chrome(float W, float H, BfOptionsChrome *o) {
    float u, cardW, cardH, y, half, cols, gap, bw, bh;
    int i, c, r, n;
    if (!o) return;
    memset(o, 0, sizeof(*o));
    if (W < 32 || H < 32) return;
    u = bf_ui_unit(W, H);
    o->u = u;
    cardW = W - 24.0f * u;
    if (cardW > 760.0f * u) cardW = 760.0f * u;
    cardH = H - 24.0f * u;
    if (cardH > 640.0f * u) cardH = 640.0f * u;
    o->card.x = (W - cardW) * 0.5f;
    o->card.y = (H - cardH) * 0.5f;
    o->card.w = cardW;
    o->card.h = cardH;
    y = o->card.y + 22.0f * u;
    o->title_y = y;
    y += 36.0f * u;
    o->vol_lbl_y = y;
    y += 18.0f * u;
    o->volume.x = o->card.x + 24.0f * u;
    o->volume.y = y;
    o->volume.w = o->card.w - 48.0f * u;
    o->volume.h = 22.0f * u;
    y += 32.0f * u;
    half = (o->card.w - 56.0f * u) * 0.5f;
    o->voice.x = o->card.x + 24.0f * u;
    o->voice.y = y;
    o->voice.w = half;
    o->voice.h = 34.0f * u;
    o->music.x = o->card.x + 32.0f * u + half;
    o->music.y = y;
    o->music.w = half;
    o->music.h = 34.0f * u;
    y += 46.0f * u;
    o->style_lbl_y = y;
    y += 20.0f * u;
    cols = 4.0f;
    gap = 8.0f * u;
    bw = (o->card.w - 48.0f * u - gap * (cols - 1.0f)) / cols;
    bh = 30.0f * u;
    n = BF_DD_COUNT;
    o->style_n = n;
    for (i = 0; i < n; i++) {
        c = i % 4;
        r = i / 4;
        o->style[i].x = o->card.x + 24.0f * u + (float)c * (bw + gap);
        o->style[i].y = y + (float)r * (bh + gap);
        o->style[i].w = bw;
        o->style[i].h = bh;
    }
    y += (float)((n + 3) / 4) * (bh + gap) + 8.0f * u;
    o->close.x = o->card.x + 24.0f * u;
    o->close.w = o->card.w - 48.0f * u;
    o->close.h = 36.0f * u;
    o->quit.x = o->close.x;
    o->quit.w = o->close.w;
    o->quit.h = 36.0f * u;
    o->quit.y = o->card.y + o->card.h - 16.0f * u - o->quit.h;
    o->close.y = o->quit.y - 8.0f * u - o->close.h;
    if (o->close.y < y) o->close.y = y;
    if (o->close.y + o->close.h + 8.0f * u > o->quit.y)
        o->quit.y = o->close.y + o->close.h + 8.0f * u;
}

void bf_dropdown_chrome(float W, float H, const BfRect *anchor, int scroll, BfDropChrome *o) {
    float u, item_h, box_w, box_h, arrow, x, y, max_y, thick, pad;
    int vis, i, first, n;
    if (!o) return;
    memset(o, 0, sizeof(*o));
    n = BF_DD_COUNT;
    o->count = n;
    if (!anchor || W < 32 || H < 32) return;
    u = bf_ui_unit(W, H);
    item_h = 28.0f * u;
    arrow = 24.0f * u;
    thick = 6.0f * u;
    pad = thick + 4.0f * u;
    box_w = anchor->w;
    if (box_w < 260.0f * u) box_w = 260.0f * u;
    if (box_w > 480.0f * u) box_w = 480.0f * u;
    vis = BF_DD_VISIBLE;
    box_h = pad * 2.0f + arrow * 2.0f + (float)vis * item_h;
    x = anchor->x;
    if (x + box_w > W - 8.0f * u) x = W - 8.0f * u - box_w;
    if (x < 8.0f * u) x = 8.0f * u;
    y = anchor->y + anchor->h + 4.0f * u;
    max_y = H - 8.0f * u - box_h;
    if (y > max_y) y = anchor->y - 4.0f * u - box_h;
    if (y < 8.0f * u) y = 8.0f * u;
    o->box.x = x;
    o->box.y = y;
    o->box.w = box_w;
    o->box.h = box_h;
    o->up.x = x + pad;
    o->up.y = y + pad;
    o->up.w = box_w - pad * 2.0f;
    o->up.h = arrow;
    o->down.x = x + pad;
    o->down.y = y + box_h - pad - arrow;
    o->down.w = box_w - pad * 2.0f;
    o->down.h = arrow;
    if (scroll < 0) scroll = 0;
    if (scroll > n - vis) scroll = n - vis;
    if (scroll < 0) scroll = 0;
    first = scroll;
    o->first = first;
    o->visible = vis;
    for (i = 0; i < vis; i++) {
        o->items[i].x = x + pad;
        o->items[i].y = y + pad + arrow + (float)i * item_h;
        o->items[i].w = box_w - pad * 2.0f;
        o->items[i].h = item_h;
    }
}

void bf_dropdown_anchor(int phase, float W, float H, BfRect *out) {
    if (!out) return;
    memset(out, 0, sizeof(*out));
    if (W < 32.0f || H < 32.0f) return;
    if (phase == BF_PHASE_TITLE) {
        BfTitleChrome tc;
        bf_title_chrome(W, H, &tc);
        *out = tc.drop;
        return;
    }
    if (phase == BF_PHASE_PAUSE) {
        BfPauseChrome zc;
        bf_pause_chrome(W, H, &zc);
        *out = zc.style;
        return;
    }
    if (phase == BF_PHASE_INTRO) {
        BfIntroChrome ic;
        bf_intro_chrome(W, H, &ic);
        *out = ic.style;
        return;
    }
    /* Partie : le bouton STYLE de la colonne gauche, pas l'ancien bandeau centré. */
    {
        BfPlayChrome pc;
        bf_play_chrome(W, H, &pc);
        *out = pc.style;
    }
}

void bf_play_style_button(float W, float H, BfRect *out) {
    float u, pw, ph, margin;
    if (!out) return;
    memset(out, 0, sizeof(*out));
    u = bf_ui_unit(W, H);
    margin = 12.0f * u;
    pw = 92.0f * u;
    ph = 40.0f * u;
    /* Paire STYLE + PAUSE centrée en haut. */
    out->x = (W - (pw + 8.0f * u + pw)) * 0.5f;
    out->y = margin;
    out->w = pw;
    out->h = ph;
    (void)H;
}

float bf_frame_pad(float thick, float u)
{
    float a = thick + 12.0f * u;
    float b = 20.0f * u;
    return a > b ? a : b;
}

static float play_frame_pad(float thick, float u)
{
    return bf_frame_pad(thick, u);
}

void bf_play_chrome(float W, float H, BfPlayChrome *o)
{
    float u, margin, left_w, right_w, inset, y, hole_h, row_h, bar_h;
    float field_x, field_w, field_y, field_b, keys_h, stats_h, mid_y;
    if (!o) return;
    memset(o, 0, sizeof(*o));
    if (W < 8.0f) W = 8.0f;
    if (H < 8.0f) H = 8.0f;
    u = bf_ui_unit(W, H);
    o->u = u;
    margin = 12.0f * u;

    /* Colonnes plus étroites : le puits récupère la largeur et toute la hauteur. */
    left_w = W * 0.17f;
    if (left_w > 220.0f * u) left_w = 220.0f * u;
    if (left_w < 148.0f * u) left_w = 148.0f * u;
    /* Panneau droit plus étroit, toujours lisible (LIGNES, SCORE, TOP, NIVEAU). */
    right_w = W * 0.125f;
    if (right_w > 142.0f * u) right_w = 142.0f * u;
    if (right_w < 118.0f * u) right_w = 118.0f * u;
    o->left.x = margin;
    o->left.y = margin;
    o->left.w = left_w;
    o->left.h = H - margin * 2.0f;
    o->right.x = W - margin - right_w;
    o->right.y = margin;
    o->right.w = right_w;
    o->right.h = H - margin * 2.0f;

    inset = play_frame_pad(7.0f * u, u);

    /* STYLE et PAUSE dans les colonnes, plus de bandeau en haut du puits. */
    o->style.w = o->left.w - inset * 2.0f;
    o->style.h = 32.0f * u;
    o->style.x = o->left.x + inset;
    o->style.y = o->left.y + inset;
    o->pause.w = o->right.w - inset * 2.0f;
    o->pause.h = 32.0f * u;
    o->pause.x = o->right.x + inset;
    o->pause.y = o->right.y + inset;

    /* Boîte TOUCHES : titre + 7 commandes (plus d'interligne, plus grande). */
    keys_h = inset + 8.0f * 22.0f * u + inset;
    o->keys.x = o->left.x + inset;
    o->keys.w = o->left.w - inset * 2.0f;
    o->keys.h = keys_h;
    o->keys.y = o->left.y + o->left.h - inset - keys_h;
    if (o->keys.y < o->style.y + o->style.h + 8.0f * u) {
        o->keys.y = o->style.y + o->style.h + 8.0f * u;
        o->keys.h = o->left.y + o->left.h - inset - o->keys.y;
        if (o->keys.h < 0) o->keys.h = 0;
    }

    /* Statistiques sous STYLE, orateur dans l'espace restant au-dessus de TOUCHES. */
    y = o->style.y + o->style.h + 12.0f * u;
    row_h = 28.0f * u;
    stats_h = 28.0f * u + 7.0f * row_h;
    if (y + stats_h + 10.0f * u > o->keys.y) {
        float avail = o->keys.y - 10.0f * u - (y + 28.0f * u);
        if (avail < 7.0f * 18.0f * u) avail = 7.0f * 18.0f * u;
        row_h = avail / 7.0f;
        stats_h = 28.0f * u + 7.0f * row_h;
    }
    mid_y = y + stats_h + 6.0f * u;
    o->speaker.x = o->left.x + inset;
    o->speaker.y = mid_y;
    o->speaker.w = o->left.w - inset * 2.0f;
    o->speaker.h = o->keys.y - 6.0f * u - mid_y;
    if (o->speaker.h < 36.0f * u) {
        o->speaker.h = 0;
        o->speaker.w = 0;
    }

    /* Aperçu « PROCHAINE » sous PAUSE, avec air autour de la pièce. */
    y = o->pause.y + o->pause.h + 8.0f * u;
    y += (18.0f + 36.0f + 16.0f + 28.0f + 16.0f + 28.0f + 16.0f + 10.0f) * u;
    /* hole_h s'appuie sur la hauteur de fenêtre, pas sur le panneau déjà raccourci. */
    hole_h = 100.0f * u;
    if (hole_h > (H - margin * 2.0f) * 0.20f) hole_h = (H - margin * 2.0f) * 0.20f;
    o->next.x = o->right.x + inset + 10.0f * u;
    o->next.y = y + 10.0f * u;
    o->next.w = o->right.w - inset * 2.0f - 20.0f * u;
    o->next.h = hole_h - 20.0f * u;
    if (o->next.w < 0) o->next.w = 0;
    if (o->next.h < 0) o->next.h = 0;

    /* Le cadre droit s'arrête juste sous la valeur NIVEAU. Le vide sous NIVEAU
       n'accueillait rien (orateur à gauche, répliques sur le puits, bannières
       combo/pouvoir en haut de l'écran si elles sont dessinées). */
    o->right.h = (o->next.y + o->next.h + 82.0f * u) - o->right.y;
    if (o->right.h < o->pause.h + 8.0f * u) o->right.h = o->pause.h + 8.0f * u;

    /* Puits : toute la hauteur restante, seule la marge de sécurité. */
    field_x = o->left.x + o->left.w + 6.0f * u;
    field_w = o->right.x - 6.0f * u - field_x;
    field_y = margin;
    field_b = H - margin;
    o->field.x = field_x;
    o->field.y = field_y;
    o->field.w = field_w;
    o->field.h = field_b - field_y;
    if (o->field.w < 8.0f) o->field.w = 8.0f;
    if (o->field.h < 8.0f) o->field.h = 8.0f;

    /* Dialogue en incrustation sur le bas du puits, sans réserver de bande. */
    bar_h = 52.0f * u;
    if (bar_h > o->field.h * 0.14f) bar_h = o->field.h * 0.14f;
    if (bar_h < 40.0f * u) bar_h = 40.0f * u;
    o->speech.x = o->field.x + 8.0f * u;
    o->speech.w = o->field.w - 16.0f * u;
    o->speech.h = bar_h;
    o->speech.y = o->field.y + o->field.h - bar_h;
    if (o->speech.w < 0) o->speech.w = 0;
}

void bf_intro_chrome(float W, float H, BfIntroChrome *o)
{
    float u, margin, btn_w, btn_h, bar_h;
    if (!o) return;
    memset(o, 0, sizeof(*o));
    if (W < 8.0f) W = 8.0f;
    if (H < 8.0f) H = 8.0f;
    u = bf_ui_unit(W, H);
    o->u = u;
    margin = 12.0f * u;
    btn_w = 92.0f * u;
    btn_h = 40.0f * u;
    /* Assez large pour « STYLE :  Black metal » sans toucher PAUSE. */
    o->style.x = margin;
    o->style.y = margin;
    o->style.w = 220.0f * u;
    o->style.h = btn_h;
    o->pause.x = o->style.x + o->style.w + 8.0f * u;
    o->pause.y = margin;
    o->pause.w = btn_w;
    o->pause.h = btn_h;
    o->skip.w = 140.0f * u;
    o->skip.h = btn_h;
    o->skip.x = W - margin - o->skip.w;
    o->skip.y = margin;
    o->quit.w = 200.0f * u;
    o->quit.h = btn_h;
    o->quit.x = o->skip.x - 8.0f * u - o->quit.w;
    o->quit.y = margin;
    if (o->quit.x < o->pause.x + o->pause.w + 8.0f * u)
        o->quit.x = o->pause.x + o->pause.w + 8.0f * u;
    bar_h = H * 0.28f;
    if (bar_h > 160.0f * u) bar_h = 160.0f * u;
    o->bar.x = margin;
    o->bar.w = W - margin * 2.0f;
    o->bar.h = bar_h;
    o->bar.y = H - margin - bar_h;
}

static void chrome_minmax_card(float W, float H, float max_w, float max_h, float rel_h, BfRect *card)
{
    float u = bf_ui_unit(W, H);
    float cw = W - 40.0f * u;
    float ch = H * rel_h;
    if (cw > max_w) cw = max_w;
    if (ch > max_h) ch = max_h;
    card->w = cw;
    card->h = ch;
    card->x = (W - cw) * 0.5f;
    card->y = (H - ch) * 0.5f;
}

void bf_pause_chrome(float W, float H, BfPauseChrome *o)
{
    float u, pad, bw, bh, y, half;
    BfPlayChrome pc;
    if (!o) return;
    memset(o, 0, sizeof(*o));
    if (W < 8.0f) W = 8.0f;
    if (H < 8.0f) H = 8.0f;
    u = bf_ui_unit(W, H);
    o->u = u;
    chrome_minmax_card(W, H, 640.0f * u, 470.0f * u, 0.70f, &o->card);
    pad = bf_frame_pad(8.0f * u, u);
    bw = o->card.w - pad * 2.0f;
    bh = 40.0f * u;
    y = o->card.y + pad + 56.0f * u;
    o->resume.x = o->card.x + pad; o->resume.y = y; o->resume.w = bw; o->resume.h = bh;
    y += bh + 10.0f * u;
    o->menu.x = o->card.x + pad; o->menu.y = y; o->menu.w = bw; o->menu.h = bh;
    y += bh + 10.0f * u;
    half = (bw - 8.0f * u) * 0.5f;
    o->music.x = o->card.x + pad; o->music.y = y; o->music.w = half; o->music.h = bh;
    o->voice.x = o->music.x + half + 8.0f * u; o->voice.y = y; o->voice.w = half; o->voice.h = bh;
    y += bh + 10.0f * u;
    o->style.x = o->card.x + pad; o->style.y = y; o->style.w = bw; o->style.h = bh;
    y += bh + 10.0f * u;
    o->options.x = o->card.x + pad; o->options.y = y; o->options.w = bw; o->options.h = bh;
    y += bh + 10.0f * u;
    o->quit.x = o->card.x + pad; o->quit.y = y; o->quit.w = bw; o->quit.h = bh;
    if (o->quit.y + o->quit.h > o->card.y + o->card.h - pad) {
        o->quit.y = o->card.y + o->card.h - pad - o->quit.h;
        if (o->quit.y < o->options.y + o->options.h + 4.0f * u)
            o->quit.y = o->options.y + o->options.h + 4.0f * u;
    }
    bf_play_chrome(W, H, &pc);
    o->top_style = pc.style;
    o->top_pause = pc.pause;
}

void bf_over_chrome(float W, float H, BfOverChrome *o)
{
    float u, pad, bw, bh, y;
    BfPlayChrome pc;
    if (!o) return;
    memset(o, 0, sizeof(*o));
    if (W < 8.0f) W = 8.0f;
    if (H < 8.0f) H = 8.0f;
    u = bf_ui_unit(W, H);
    o->u = u;
    chrome_minmax_card(W, H, 540.0f * u, 380.0f * u, 0.58f, &o->card);
    pad = bf_frame_pad(8.0f * u, u);
    bw = (o->card.w - pad * 2.0f - 8.0f * u) * 0.5f;
    bh = 40.0f * u;
    o->quit.w = o->card.w - pad * 2.0f;
    o->quit.h = bh;
    o->quit.x = o->card.x + pad;
    o->quit.y = o->card.y + o->card.h - pad - o->quit.h;
    y = o->quit.y - 10.0f * u - bh;
    o->replay.x = o->card.x + pad; o->replay.y = y; o->replay.w = bw; o->replay.h = bh;
    o->menu.x = o->card.x + o->card.w - pad - bw; o->menu.y = y; o->menu.w = bw; o->menu.h = bh;
    bf_play_chrome(W, H, &pc);
    o->top_style = pc.style;
    o->top_pause = pc.pause;
    /* Passage Hélène : sous le bloc SCORE/TOP (pad+108*u), au-dessus de REJOUER. */
    {
        float inner_x = o->card.x + pad;
        float inner_w = o->card.w - pad * 2.0f;
        float y0 = o->card.y + pad + 108.0f * u;
        float y1 = o->replay.y - 8.0f * u;
        float gap = y1 - y0;
        if (gap < 64.0f * u) {
            y0 = y1 - 64.0f * u;
            if (y0 < o->card.y + pad + 90.0f * u)
                y0 = o->card.y + pad + 90.0f * u;
            gap = y1 - y0;
        }
        o->narration.x = inner_x;
        o->narration.y = y0;
        o->narration.w = inner_w;
        o->narration.h = (gap > 0.0f) ? gap * 0.32f : 0.0f;
        if (o->narration.h < 22.0f * u) o->narration.h = 22.0f * u;
        o->face.w = 52.0f * u;
        o->face.h = 52.0f * u;
        o->face.x = inner_x;
        o->face.y = o->narration.y + o->narration.h + 6.0f * u;
        if (o->face.y + o->face.h > y1) {
            o->face.h = y1 - o->face.y;
            if (o->face.h < 8.0f) {
                o->face.w = 0.0f;
                o->face.h = 0.0f;
            }
        }
        o->badge.x = o->face.x + (o->face.w > 8.0f ? o->face.w + 8.0f * u : 0.0f);
        o->badge.y = o->face.y;
        o->badge.h = 26.0f * u;
        o->badge.w = 220.0f * u;
        if (o->badge.x + o->badge.w > inner_x + inner_w)
            o->badge.w = inner_x + inner_w - o->badge.x;
        if (o->badge.w < 0.0f) o->badge.w = 0.0f;
        o->line.x = o->badge.x;
        o->line.y = o->badge.y + o->badge.h + 4.0f * u;
        o->line.w = inner_x + inner_w - o->line.x;
        o->line.h = y1 - o->line.y;
        if (o->line.w < 0.0f) o->line.w = 0.0f;
        if (o->line.h < 0.0f) o->line.h = 0.0f;
    }
}


void bf_camera_playfield(const BfGame *g, float W, float H, const BfRect *field,
                         float eye[3], float target[3], float up[3], float *fov_deg,
                         float proj[16])
{
    float t, shake, cell, x0, x1, well_w, well_h, mid_y;
    float need_w, need_h, aspect, fit_h, dist, fov, half;
    const float znear = 0.12f, zfar = 160.0f;
    if (!eye || !target || !up || !fov_deg) return;
    t = g ? (float)g->time_sec : 0.0f;
    shake = g ? g->shake : 0.0f;
    cell = BF_CELL;
    x0 = (0.0f - 4.5f) * cell;
    x1 = ((float)(BF_COLS - 1) - 4.5f) * cell;
    /* Cadre de briques + paroi du fond déjà inclus. On remplit field au maximum. */
    well_w = (x1 - x0) + 3.6f;
    well_h = (float)(BF_VISIBLE - 1) * cell + 3.2f;
    mid_y = (((float)(BF_VISIBLE - 1) * cell + 0.95f) + (-0.70f)) * 0.5f;
    need_w = well_w * 1.01f;
    need_h = well_h * 1.01f;
    /* Projection sur tout l'écran (évite les soucis de viewport/MSAA).
       On recule la caméra pour que le puits ait la taille du rectangle
       field : il tient alors dans la colonne centrale, entièrement visible. */
    if (W > 1.0f && H > 1.0f)
        aspect = W / H;
    else
        aspect = 1.0f;
    if (aspect < 0.05f) aspect = 0.05f;
    {
        float fh = (field && field->h > 8.0f) ? field->h : H;
        float fw = (field && field->w > 8.0f) ? field->w : W;
        float fit_w_as_h;
        if (fh < 8.0f) fh = H;
        if (fw < 8.0f) fw = W;
        /* Le puits doit occuper au plus la hauteur/largeur de field, dans le cadre plein écran. */
        fit_h = need_h * (H / fh);
        fit_w_as_h = (need_w * (W / fw)) / aspect;
        if (fit_w_as_h > fit_h) fit_h = fit_w_as_h;
        /* Pas d'air supplémentaire : le puits doit être aussi grand que possible. */
    }
    fov = 42.0f;
    half = tanf(fov * 0.01745329251f * 0.5f);
    if (half < 0.05f) half = 0.05f;
    dist = (fit_h * 0.5f) / half;
    if (dist < 18.0f) dist = 18.0f;
    if (dist > 120.0f) dist = 120.0f;
    target[0] = 0.0f;
    target[1] = mid_y;
    target[2] = 0.0f;
    /* Face au puits, sans orbite latérale (ça décalait le puits vers la droite). */
    eye[0] = 0.0f;
    eye[1] = mid_y + 1.15f;
    eye[2] = dist;
    eye[0] += sinf(t * 47.0f + 1.3f) * shake * 0.35f;
    eye[1] += cosf(t * 53.0f + 0.7f) * shake * 0.25f;
    up[0] = 0.0f;
    up[1] = 1.0f;
    up[2] = 0.0f;
    *fov_deg = fov;
    if (proj) {
        /* Projection symétrique à l'aspect du puits. L'hôte cadre
           ensuite avec un viewport (Metal : origine en bas ; D3D : en haut). */
        (void)W;
        bf_mat4_perspective(proj, fov, aspect, znear, zfar);
    }
}
