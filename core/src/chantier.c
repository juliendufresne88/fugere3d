#include "internal.h"
#include "chantier.h"
#include "bf_fs_utf8.h"

#include <stdio.h>
#include <string.h>

/* Plans : 10 colonnes, y = 0 au plancher. '.' vide, '*' débris marqué, '#' échafaudage.
   Aucune rangée pleine au départ. Les rangées 16..19 restent libres pour l'apparition. */
static const char *const kLayout[BF_CHANTIER_LEVELS][12] = {
    {/* 0 Le tas de gravats */
     "..**..**..",
     ".###..###.",
     ".#......#.",
     0},
    {/* 1 Première coulée */
     "###....###",
     "##......##",
     "#........#",
     0},
    {/* 2 Tenir le fort */
     "#........#",
     "#........#",
     "##......##",
     "#........#",
     0},
    {/* 3 Marquage orange */
     ".**..**...",
     ".##....##.",
     "..#....#..",
     ".**....**.",
     0},
    {/* 4 L'échafaud */
     "##......##",
     "#........#",
     "#...##...#",
     "##......##",
     "#........#",
     0},
    {/* 5 Quart de travail */
     "#........#",
     "#........#",
     "##......##",
     "#...##...#",
     "#........#",
     "##......##",
     0},
    {/* 6 Nettoyage général */
     "**......**",
     "##......##",
     ".**....**.",
     "#........#",
     ".**....**.",
     ".#......#.",
     0},
    {/* 7 Dernier étage */
     "###....###",
     "##......##",
     "#...**...#",
     "##......##",
     "#........#",
     "###....###",
     "##......##",
     0},
};

static const char *const kName[BF_CHANTIER_LEVELS] = {
    "Le tas de gravats",
    "Première coulée",
    "Tenir le fort",
    "Marquage orange",
    "L'échafaud",
    "Quart de travail",
    "Nettoyage général",
    "Dernier étage",
};

static const char *const kBlurb[BF_CHANTIER_LEVELS] = {
    "Quatre débris marqués, un plancher encore sage.",
    "Deux lignes pour ouvrir le chantier.",
    "Huit pièces, sans se faire coincer dans les tuyaux.",
    "Huit débris, déjà un peu plus haut.",
    "Quatre lignes entre les montants.",
    "Quatorze pièces, le puits se resserre.",
    "Douze débris dans un vrai fouillis.",
    "Huit lignes, puis on plie boutique.",
};

static const char *const kConsigne[BF_CHANTIER_LEVELS] = {
    "Objectif : nettoyer les 4 débris marqués en orange.",
    "Objectif : compléter 2 lignes.",
    "Objectif : poser 8 pièces sans faire déborder le puits.",
    "Objectif : nettoyer les 8 débris marqués en orange.",
    "Objectif : compléter 4 lignes entre les montants.",
    "Objectif : poser 14 pièces sans faire déborder le puits.",
    "Objectif : nettoyer les 12 débris marqués en orange.",
    "Objectif : compléter 8 lignes, puis on plie boutique.",
};

static const int kObj[BF_CHANTIER_LEVELS] = {
    BF_CHANTIER_OBJ_DEBRIS,
    BF_CHANTIER_OBJ_LINES,
    BF_CHANTIER_OBJ_SURVIVE,
    BF_CHANTIER_OBJ_DEBRIS,
    BF_CHANTIER_OBJ_LINES,
    BF_CHANTIER_OBJ_SURVIVE,
    BF_CHANTIER_OBJ_DEBRIS,
    BF_CHANTIER_OBJ_LINES,
};

static const int kGoal[BF_CHANTIER_LEVELS] = {4, 2, 8, 8, 4, 14, 12, 8};
static const int kStart[BF_CHANTIER_LEVELS] = {0, 0, 1, 1, 2, 2, 3, 4};

static int cell_from_glyph(char c) {
    if (c == '*') return BF_CELL_DEBRIS;
    if (c == '#') return BF_CELL_SCAFFOLD;
    return 0;
}

int bf_chantier_level_count(void) { return BF_CHANTIER_LEVELS; }

const char *bf_chantier_level_name(int level) {
    if (level < 0 || level >= BF_CHANTIER_LEVELS) return "";
    return kName[level];
}

const char *bf_chantier_level_blurb(int level) {
    if (level < 0 || level >= BF_CHANTIER_LEVELS) return "";
    return kBlurb[level];
}

const char *bf_chantier_level_consigne(int level) {
    if (level < 0 || level >= BF_CHANTIER_LEVELS) return "";
    return kConsigne[level];
}

const char *bf_chantier_regles(void) {
    return "Les débris orange partent seulement avec une ligne complète. "
           "L'échafaudage gris bloque les pièces, sans remplir une rangée tout seul.";
}

const char *bf_chantier_commandes_clavier(void) {
    return "Clavier : flèches pour bouger, X ou haut pour tourner, Z antihoraire, Espace chute, P pause.";
}

const char *bf_chantier_commandes_manette(void) {
    return "Manette : D-pad ou stick pour bouger, A horaire, B antihoraire, Haut / R1 / RT chute, Menu pause.";
}

int bf_chantier_level_objective(int level) {
    if (level < 0 || level >= BF_CHANTIER_LEVELS) return 0;
    return kObj[level];
}

int bf_chantier_level_goal(int level) {
    if (level < 0 || level >= BF_CHANTIER_LEVELS) return 0;
    return kGoal[level];
}

int bf_chantier_level_start(int level) {
    if (level < 0 || level >= BF_CHANTIER_LEVELS) return 0;
    return kStart[level];
}

int bf_chantier_layout_cell(int level, int x, int y) {
    const char *row;
    if (level < 0 || level >= BF_CHANTIER_LEVELS) return 0;
    if (x < 0 || x >= BF_COLS || y < 0 || y >= 12) return 0;
    row = kLayout[level][y];
    if (!row) return 0;
    return cell_from_glyph(row[x]);
}

int bf_chantier_layout_debris(int level) {
    int x, y, n = 0;
    for (y = 0; y < 12; y++)
        for (x = 0; x < BF_COLS; x++)
            if (bf_chantier_layout_cell(level, x, y) == BF_CELL_DEBRIS) n++;
    return n;
}

int bf_chantier_layout_height(int level) {
    int y, h = 0;
    for (y = 0; y < 12; y++) {
        int x, any = 0;
        for (x = 0; x < BF_COLS; x++)
            if (bf_chantier_layout_cell(level, x, y)) any = 1;
        if (any) h = y + 1;
    }
    return h;
}

int bf_chantier_layout_has_full_row(int level) {
    int y, x;
    for (y = 0; y < 12; y++) {
        int full = 1;
        for (x = 0; x < BF_COLS; x++)
            if (!bf_chantier_layout_cell(level, x, y)) full = 0;
        if (full) return 1;
    }
    return 0;
}

void bf_chantier_reset(BfChantier *s) {
    if (!s) return;
    memset(s, 0, sizeof(*s));
    s->theme = BF_THEME_CLASSIQUE;
    s->unlocked = 0;
    s->status = BF_CHANTIER_IDLE;
}

int bf_chantier_clamp_theme(int theme) {
    if (theme < 0 || theme >= BF_THEME_COUNT) return BF_THEME_CLASSIQUE;
    return theme;
}

void bf_chantier_set_theme(BfChantier *s, int theme) {
    if (!s) return;
    s->theme = bf_chantier_clamp_theme(theme);
}

int bf_chantier_theme(const BfChantier *s) {
    if (!s) return BF_THEME_CLASSIQUE;
    return bf_chantier_clamp_theme(s->theme);
}

const char *bf_chantier_theme_name(int theme) {
    if (bf_chantier_clamp_theme(theme) == BF_THEME_PORTE_CRAYONS) return "Porte-Crayons Jaunes";
    return "Classique";
}

int bf_chantier_unlocked(const BfChantier *s, int level) {
    if (!s || level < 0 || level >= BF_CHANTIER_LEVELS) return 0;
    return level <= s->unlocked;
}

int bf_chantier_completed(const BfChantier *s, int level) {
    if (!s || level < 0 || level >= BF_CHANTIER_LEVELS) return 0;
    return (s->completed & (1 << level)) != 0;
}

int bf_chantier_load(const char *path, BfChantier *s) {
    FILE *f;
    char key[32];
    int val;
    bf_chantier_reset(s);
    if (!path || !s) return 0;
    f = bf_fopen_utf8(path, "r");
    if (!f) return 0;
    while (fscanf(f, "%31s %d", key, &val) == 2) {
        if (!strcmp(key, "theme")) s->theme = bf_chantier_clamp_theme(val);
        else if (!strcmp(key, "unlock")) s->unlocked = val;
        else if (!strcmp(key, "done")) s->completed = val;
    }
    fclose(f);
    if (s->unlocked < 0) s->unlocked = 0;
    if (s->unlocked >= BF_CHANTIER_LEVELS) s->unlocked = BF_CHANTIER_LEVELS - 1;
    s->completed &= (1 << BF_CHANTIER_LEVELS) - 1;
    s->theme = bf_chantier_clamp_theme(s->theme);
    return 1;
}

int bf_chantier_save(const char *path, const BfChantier *s) {
    FILE *f;
    if (!path || !s) return 0;
    f = bf_fopen_utf8(path, "w");
    if (!f) return 0;
    fprintf(f, "theme %d\nunlock %d\ndone %d\n", bf_chantier_theme(s), s->unlocked, s->completed);
    fclose(f);
    return 1;
}

static void apply_layout(BfGame *g, int level) {
    int x, y;
    for (y = 0; y < BF_ROWS; y++)
        for (x = 0; x < BF_COLS; x++)
            g->board[y][x] = 0;
    for (y = 0; y < 12; y++)
        for (x = 0; x < BF_COLS; x++)
            g->board[y][x] = (uint8_t)bf_chantier_layout_cell(level, x, y);
}

static int count_debris(const BfGame *g) {
    int x, y, n = 0;
    for (y = 0; y < BF_VISIBLE; y++)
        for (x = 0; x < BF_COLS; x++)
            if (g->board[y][x] == BF_CELL_DEBRIS) n++;
    return n;
}

static int count_locked(const BfGame *g) {
    int i, n = 0;
    for (i = 1; i <= 7; i++) n += g->spawned[i];
    if (g->active_on && g->phase == BF_PHASE_PLAY) n -= 1;
    if (n < 0) n = 0;
    return n;
}

int bf_chantier_begin(BfChantier *s, BfGame *g, int level) {
    if (!s || !g) return 0;
    if (level < 0 || level >= BF_CHANTIER_LEVELS) return 0;
    if (!bf_chantier_unlocked(s, level)) return 0;
    bf_debug_set_start_level(g, kStart[level]);
    bf_debug_begin_play(g);
    apply_layout(g, level);
    s->active = 1;
    s->level = level;
    s->status = BF_CHANTIER_PLAY;
    s->objective = kObj[level];
    s->goal = kGoal[level];
    s->progress = 0;
    s->debris_left = count_debris(g);
    s->pieces_locked = 0;
    bf_chantier_sync(s, g);
    return s->status == BF_CHANTIER_PLAY;
}

void bf_chantier_abandon(BfChantier *s) {
    if (!s) return;
    s->active = 0;
    s->status = BF_CHANTIER_IDLE;
    s->progress = 0;
    s->debris_left = 0;
    s->pieces_locked = 0;
}

void bf_chantier_sync(BfChantier *s, BfGame *g) {
    int won = 0;
    if (!s || !g || !s->active) return;
    if (s->status == BF_CHANTIER_WON || s->status == BF_CHANTIER_LOST) return;

    s->debris_left = count_debris(g);
    s->pieces_locked = count_locked(g);

    if (s->objective == BF_CHANTIER_OBJ_DEBRIS) {
        s->progress = s->goal - s->debris_left;
        if (s->progress < 0) s->progress = 0;
        if (s->debris_left <= 0) won = 1;
    } else if (s->objective == BF_CHANTIER_OBJ_SURVIVE) {
        s->progress = s->pieces_locked;
        if (s->progress > s->goal) s->progress = s->goal;
        if (s->pieces_locked >= s->goal) won = 1;
    } else if (s->objective == BF_CHANTIER_OBJ_LINES) {
        s->progress = g->lines;
        if (s->progress > s->goal) s->progress = s->goal;
        if (g->lines >= s->goal) won = 1;
    }

    if (won) {
        s->status = BF_CHANTIER_WON;
        s->completed |= (1 << s->level);
        if (s->level + 1 > s->unlocked && s->level + 1 < BF_CHANTIER_LEVELS)
            s->unlocked = s->level + 1;
        if (s->level == BF_CHANTIER_LEVELS - 1) s->unlocked = BF_CHANTIER_LEVELS - 1;
        return;
    }
    if (g->phase == BF_PHASE_OVER) s->status = BF_CHANTIER_LOST;
}

int bf_chantier_status(const BfChantier *s) {
    if (!s) return BF_CHANTIER_IDLE;
    return s->status;
}

int bf_chantier_progress(const BfChantier *s) {
    if (!s) return 0;
    return s->progress;
}

int bf_chantier_goal(const BfChantier *s) {
    if (!s) return 0;
    return s->goal;
}

int bf_chantier_objective(const BfChantier *s) {
    if (!s) return 0;
    return s->objective;
}

const char *bf_chantier_objective_text(const BfChantier *s) {
    static char buf[96];
    if (!s || !s->active) return "";
    if (s->objective == BF_CHANTIER_OBJ_DEBRIS)
        snprintf(buf, sizeof(buf), "Débris marqués : %d / %d", s->goal - s->debris_left, s->goal);
    else if (s->objective == BF_CHANTIER_OBJ_SURVIVE)
        snprintf(buf, sizeof(buf), "Pièces posées : %d / %d", s->pieces_locked, s->goal);
    else if (s->objective == BF_CHANTIER_OBJ_LINES)
        snprintf(buf, sizeof(buf), "Lignes : %d / %d", s->progress, s->goal);
    else
        buf[0] = 0;
    return buf;
}

int bf_chantier_cell_kind(const BfGame *g, int x, int y) {
    int v;
    if (!g) return 0;
    v = bf_board(g, x, y);
    if (v == BF_CELL_DEBRIS || v == BF_CELL_SCAFFOLD) return v;
    return 0;
}

