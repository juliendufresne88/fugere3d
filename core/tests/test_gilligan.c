/* Tests du mode caché Tetris Gilligan : code secret (clavier + souris) et moteur NES + Jell-O. */
#include "gilligan.h"
#include "blocfugeur.h"

#include <stdio.h>
#include <string.h>

static int fails, oks;
static void check(int c, int line, const char *m) {
    if (!c) { fprintf(stderr, "FAIL test_gilligan.c:%d: %s\n", line, m); fails++; } else oks++;
}
#define CHECK(c) check((c), __LINE__, #c)

static void test_secret_keyboard(void) {
    TgSecret s; int i, hit = 0;
    memset(&s, 0, sizeof s);
    for (i = 0; i < 5; i++) CHECK(tg_secret_music(&s, TG_SRC_KEY, 1000.0 + i * 300) == 0);
    hit = tg_secret_music(&s, TG_SRC_KEY, 1000.0 + 5 * 300);
    CHECK(hit == 1);                 /* déclenche exactement au 6e appui */
    CHECK(s.triggered == 1 && s.count == 0);
    /* 5 appuis seulement : rien */
    for (i = 0; i < 5; i++) CHECK(tg_secret_music(&s, TG_SRC_KEY, 5000.0 + i * 100) == 0);
    /* délai dépassé (> 1,5 s) : la série repart à 1 */
    CHECK(tg_secret_music(&s, TG_SRC_KEY, 5000.0 + 4 * 100 + 1600) == 0);
    CHECK(s.count == 1);
}

static void test_secret_mouse(void) {
    TgSecret s; int i;
    memset(&s, 0, sizeof s);
    for (i = 0; i < 5; i++) CHECK(tg_secret_music(&s, TG_SRC_MOUSE, i * 250.0) == 0);
    CHECK(tg_secret_music(&s, TG_SRC_MOUSE, 5 * 250.0) == 1);
}

static void test_secret_breaks(void) {
    TgSecret s; int i;
    memset(&s, 0, sizeof s);
    /* autre entrée au milieu : cassé */
    for (i = 0; i < 3; i++) tg_secret_music(&s, TG_SRC_KEY, i * 100.0);
    tg_secret_other(&s);
    for (i = 0; i < 5; i++) CHECK(tg_secret_music(&s, TG_SRC_KEY, 400.0 + i * 100) == 0);
    CHECK(tg_secret_music(&s, TG_SRC_KEY, 900.0) == 1);
    /* mélange clavier/souris : la série repart */
    for (i = 0; i < 5; i++) tg_secret_music(&s, TG_SRC_KEY, 2000.0 + i * 100);
    CHECK(tg_secret_music(&s, TG_SRC_MOUSE, 2600.0) == 0);
    CHECK(s.count == 1);
    /* 16 appuis au total, dont seulement les 6 derniers consécutifs : déclenche au 16e */
    memset(&s, 0, sizeof s);
    for (i = 0; i < 9; i++) CHECK(tg_secret_music(&s, TG_SRC_KEY, i * 100.0) == 0 || i == 5);
    memset(&s, 0, sizeof s);
    for (i = 0; i < 4; i++) tg_secret_music(&s, TG_SRC_KEY, i * 100.0);
    tg_secret_other(&s);
    for (i = 0; i < 5; i++) tg_secret_music(&s, TG_SRC_KEY, 1000.0 + i * 100);
    CHECK(tg_secret_music(&s, TG_SRC_KEY, 5000.0) == 0); /* pause trop longue */
    for (i = 0; i < 4; i++) CHECK(tg_secret_music(&s, TG_SRC_KEY, 5100.0 + i * 100) == 0);
    CHECK(tg_secret_music(&s, TG_SRC_KEY, 5500.0) == 1);  /* 16e appui = 6e consécutif */
}

static void test_scoring(void) {
    TgGame g; int i;
    CHECK(tg_score_for(1, 0) == 40);
    CHECK(tg_score_for(2, 0) == 100);
    CHECK(tg_score_for(3, 0) == 300);
    CHECK(tg_score_for(4, 0) == 1200);
    CHECK(tg_score_for(4, 9) == 12000);
    /* plafond 999999 */
    tg_init(&g, 7, 0);
    g.score = 999000;
    for (i = 0; i < TG_W; i++) if (i != 4) { int y; for (y = 0; y < 4; y++) tg_debug_set_cell(&g, i, y, 1); }
    tg_debug_set_active(&g, 1, 1, 4, 10, 0); /* barre verticale dans le puits */
    tg_debug_drop_lock(&g);
    CHECK(g.last_clear == 4);
    CHECK(g.score == TG_SCORE_CAP);
}

static void test_gravity_and_levels(void) {
    TgGame g; int i, y0;
    tg_init(&g, 3, 0);
    y0 = g.py;
    for (i = 0; i < tg_gravity_frames(0) - 1; i++) tg_frame(&g, 0);
    CHECK(g.py == y0);
    tg_frame(&g, 0);
    CHECK(g.py == y0 - 1); /* 48 images par rangée au niveau 0 */
    CHECK(tg_gravity_frames(0) == 48);
    for (i = 1; i < 30; i++) {
        /* courbe lissée : jamais plus de 25 % d'accélération d'un niveau au suivant tant qu'on a >= 4 images */
        if (tg_gravity_frames(i) >= 4) CHECK(tg_gravity_frames(i - 1) * 4 <= tg_gravity_frames(i) * 5);
        CHECK(tg_gravity_frames(i) <= tg_gravity_frames(i - 1));
    }
    CHECK(tg_gravity_frames(8) > bf_gravity_frames(8)); /* plus de pic NES au niveau 8 */
    /* niveau +1 après 10 lignes */
    tg_init(&g, 3, 0);
    for (i = 0; i < 10; i++) {
        int x;
        memset(g.board, 0, sizeof g.board);
        for (x = 0; x < TG_W; x++) if (x != 0) tg_debug_set_cell(&g, x, 0, 2);
        tg_debug_set_active(&g, 1, 1, 0, 10, 0);
        tg_debug_drop_lock(&g);
    }
    CHECK(g.lines == 10);
    CHECK(g.level == 1);
    /* pas de réserve : la touche n'existe pas ; rotation sans décalage de mur */
    tg_init(&g, 3, 0);
    tg_debug_set_active(&g, 1, 1, 0, 10, 0);
    tg_frame(&g, TG_K_CW);
    CHECK(g.rot == 1); /* la barre horizontale ne rentre pas contre le mur gauche */
}

static void test_jello(void) {
    TgGame g; int x, y, filled;
    tg_init(&g, 11, 0);
    /* colonnes 3..6 : un toit en y=3 avec des trous dessous */
    for (x = 2; x <= 7; x++) tg_debug_set_cell(&g, x, 3, 3);
    tg_debug_set_cell(&g, 4, 0, 5);
    tg_debug_set_active(&g, 2, 0, 5, 10, 1); /* carré Jell-O au-dessus de x=4..5 */
    tg_debug_drop_lock(&g);
    CHECK(g.jello_locked == 1);
    filled = g.last_jello_fill;
    /* colonnes 3..6 (pièce 4..5 ± 1) : 4 colonnes × 3 rangées - 1 case déjà pleine = 11 */
    CHECK(filled == 11);
    for (x = 3; x <= 6; x++) for (y = 0; y < 3; y++) CHECK(tg_cell(&g, x, y) != 0);
    CHECK(tg_cell(&g, 2, 0) == 0); /* hors de portée : pas touché */
    CHECK(tg_cell(&g, 4, 4) == TG_JELLO && tg_cell(&g, 5, 5) == TG_JELLO);
    /* le Jell-O qui comble des trous peut compléter des lignes */
    tg_init(&g, 11, 0);
    for (x = 0; x < TG_W; x++) tg_debug_set_cell(&g, x, 1, 4);
    for (x = 0; x < TG_W; x++) if (x < 3 || x > 6) tg_debug_set_cell(&g, x, 0, 4);
    tg_debug_set_active(&g, 2, 0, 5, 10, 1);
    tg_debug_drop_lock(&g);
    CHECK(g.last_clear == 2);
    CHECK(g.score == 100);
}

static void test_game_over_and_fuzz(void) {
    TgGame g; int i, f;
    tg_init(&g, 99, 5);
    for (f = 0; f < 200000 && !g.over; f++) {
        unsigned k = (unsigned)((f * 2654435761u) >> 26) & 63u;
        tg_frame(&g, k);
        {
            int c[8], n = tg_active_cells(&g, c);
            for (i = 0; i < n; i++) CHECK(c[i * 2] >= 0 && c[i * 2] < TG_W && c[i * 2 + 1] >= 0);
        }
    }
    CHECK(g.over == 1); /* sans stratégie, la pile finit par déborder */
    CHECK(g.score <= TG_SCORE_CAP);
    CHECK(g.stats[TG_JELLO] > 0); /* des Jell-O sont apparus */
}

int main(void) {
    test_secret_keyboard();
    test_secret_mouse();
    test_secret_breaks();
    test_scoring();
    test_gravity_and_levels();
    test_jello();
    test_game_over_and_fuzz();
    printf("gilligan: %d checks ok, %d echecs\n", oks, fails);
    return fails ? 1 : 0;
}
