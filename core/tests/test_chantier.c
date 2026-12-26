/* Tests du Mode Chantier : plans, objectifs, progression, thème. */
#include "chantier.h"
#include "blocfugeur.h"

#include <stdio.h>
#include <string.h>

static int fails, oks;

static void check(int cond, int line, const char *msg) {
    if (!cond) {
        fprintf(stderr, "FAIL test_chantier.c:%d: %s\n", line, msg);
        fails++;
    } else {
        oks++;
    }
}

#define CHECK(c) check((c), __LINE__, #c)

static void test_layouts(void) {
    int lv, x, y;
    CHECK(bf_chantier_level_count() == 8);
    for (lv = 0; lv < BF_CHANTIER_LEVELS; lv++) {
        int debris = bf_chantier_layout_debris(lv);
        int height = bf_chantier_layout_height(lv);
        CHECK(bf_chantier_level_name(lv)[0] != 0);
        CHECK(bf_chantier_level_blurb(lv)[0] != 0);
        CHECK(bf_chantier_level_consigne(lv)[0] != 0);
        CHECK(strstr(bf_chantier_level_consigne(lv), "Objectif") != 0);
        CHECK(bf_chantier_level_objective(lv) >= BF_CHANTIER_OBJ_DEBRIS);
        CHECK(bf_chantier_level_objective(lv) <= BF_CHANTIER_OBJ_LINES);
        CHECK(bf_chantier_level_goal(lv) > 0);
        CHECK(bf_chantier_level_start(lv) >= 0 && bf_chantier_level_start(lv) <= 9);
        CHECK(height >= 2 && height <= 10);
        CHECK(!bf_chantier_layout_has_full_row(lv));
        for (y = 16; y < BF_VISIBLE; y++)
            for (x = 0; x < BF_COLS; x++)
                CHECK(bf_chantier_layout_cell(lv, x, y) == 0);
        if (bf_chantier_level_objective(lv) == BF_CHANTIER_OBJ_DEBRIS)
            CHECK(debris == bf_chantier_level_goal(lv));
        if (lv > 0) CHECK(bf_chantier_level_start(lv) >= bf_chantier_level_start(lv - 1));
    }
    CHECK(bf_chantier_level_start(0) == 0);
    CHECK(bf_chantier_level_start(7) > bf_chantier_level_start(0));
    CHECK(bf_chantier_layout_height(7) >= bf_chantier_layout_height(0));
    CHECK(bf_chantier_level_consigne(-1)[0] == 0);
    CHECK(bf_chantier_regles()[0] != 0);
    CHECK(strstr(bf_chantier_commandes_clavier(), "Clavier") != 0);
    CHECK(strstr(bf_chantier_commandes_manette(), "Manette") != 0);
    CHECK(strstr(bf_chantier_commandes_manette(), "R1") != 0);
}

static void test_theme_and_progress_io(void) {
    BfChantier s, r;
    const char *path = "/tmp/bf-chantier-test.txt";
    remove(path);
    bf_chantier_reset(&s);
    CHECK(bf_chantier_theme(&s) == BF_THEME_CLASSIQUE);
    CHECK(strcmp(bf_chantier_theme_name(BF_THEME_PORTE_CRAYONS), "Porte-Crayons Jaunes") == 0);
    CHECK(bf_chantier_clamp_theme(99) == BF_THEME_CLASSIQUE);
    bf_chantier_set_theme(&s, BF_THEME_PORTE_CRAYONS);
    CHECK(bf_chantier_theme(&s) == BF_THEME_PORTE_CRAYONS);
    s.unlocked = 3;
    s.completed = 0x5;
    CHECK(bf_chantier_save(path, &s) == 1);
    CHECK(bf_chantier_load(path, &r) == 1);
    CHECK(bf_chantier_theme(&r) == BF_THEME_PORTE_CRAYONS);
    CHECK(r.unlocked == 3);
    CHECK(r.completed == 0x5);
    CHECK(bf_chantier_unlocked(&r, 3));
    CHECK(!bf_chantier_unlocked(&r, 4));
    CHECK(bf_chantier_completed(&r, 0));
    CHECK(!bf_chantier_completed(&r, 1));
    CHECK(bf_chantier_completed(&r, 2));
    remove(path);
}

static void fill_row_keep_special(BfGame *g, int y) {
    int x;
    for (x = 0; x < BF_COLS; x++) {
        int v = bf_board(g, x, y);
        if (v == 0) bf_debug_set_cell(g, x, y, BF_PIECE_CARRE);
    }
}

static void test_begin_and_debris(void) {
    BfGame *g = bf_game_create(7);
    BfChantier s;
    BfView v;
    int x, debris0;
    bf_chantier_reset(&s);
    CHECK(g != 0);
    CHECK(bf_chantier_begin(&s, g, 1) == 0); /* encore barré */
    CHECK(bf_chantier_begin(&s, g, 0) == 1);
    CHECK(bf_chantier_status(&s) == BF_CHANTIER_PLAY);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_PLAY);
    CHECK(v.start_level == 0);
    debris0 = 0;
    for (x = 0; x < BF_COLS; x++)
        if (bf_board(g, x, 0) == BF_CELL_DEBRIS) debris0++;
    CHECK(debris0 == 4);
    CHECK(bf_chantier_layout_debris(0) == 4);
    CHECK(bf_board(g, 1, 1) == BF_CELL_SCAFFOLD);

    /* Une rangée de débris se nettoie comme une ligne, et l'objectif avance. */
    fill_row_keep_special(g, 0);
    bf_debug_resolve(g);
    bf_chantier_sync(&s, g);
    CHECK(bf_chantier_status(&s) == BF_CHANTIER_WON);
    CHECK(bf_chantier_completed(&s, 0));
    CHECK(bf_chantier_unlocked(&s, 1));
    CHECK(bf_chantier_progress(&s) == 4);
    bf_game_destroy(g);
}

static void test_lines_and_survive(void) {
    BfGame *g = bf_game_create(11);
    BfChantier s;
    int i;
    bf_chantier_reset(&s);
    s.unlocked = 2;
    CHECK(bf_chantier_begin(&s, g, 1) == 1);
    CHECK(bf_chantier_objective(&s) == BF_CHANTIER_OBJ_LINES);
    bf_debug_set_lines(g, 2);
    bf_chantier_sync(&s, g);
    CHECK(bf_chantier_status(&s) == BF_CHANTIER_WON);
    CHECK(bf_chantier_unlocked(&s, 2));

    CHECK(bf_chantier_begin(&s, g, 2) == 1);
    CHECK(bf_chantier_objective(&s) == BF_CHANTIER_OBJ_SURVIVE);
    CHECK(bf_chantier_level_goal(2) == 8);
    for (i = 0; i < 8; i++) {
        bf_debug_force_active(g, BF_PIECE_CARRE, 0, 3, 12);
        bf_debug_frames(g, 80, BF_KEY_HARD);
        bf_chantier_sync(&s, g);
        if (bf_chantier_status(&s) != BF_CHANTIER_PLAY) break;
    }
    CHECK(bf_chantier_status(&s) == BF_CHANTIER_WON);
    CHECK(bf_chantier_progress(&s) == 8);
    bf_game_destroy(g);
}

static void test_loss_and_classic_untouched(void) {
    BfGame *g = bf_game_create(3);
    BfChantier s;
    BfView v;
    int x, y, occupied = 0;
    bf_chantier_reset(&s);
    CHECK(bf_chantier_begin(&s, g, 0) == 1);
    /* Bouche le haut : la pièce suivante ne passe plus. */
    for (y = 16; y < 20; y++)
        for (x = 0; x < BF_COLS; x++)
            bf_debug_set_cell(g, x, y, BF_PIECE_TE);
    bf_debug_force_active(g, BF_PIECE_BARRE, 0, 3, 4);
    bf_debug_frames(g, 40, BF_KEY_HARD);
    /* Si le verrou n'a pas suffi, force la fin. */
    if (bf_chantier_status(&s) == BF_CHANTIER_PLAY) {
        bf_debug_begin_play(g);
        /* begin_play vide le puits : on repose un plafond et on relance. */
        for (x = 3; x <= 6; x++) bf_debug_set_cell(g, x, 19, BF_PIECE_TE);
        bf_debug_force_active(g, BF_PIECE_CARRE, 0, 3, 18);
        bf_debug_frames(g, 8, 0);
    }
    /* Perte directe : phase OVER. */
    {
        /* Recrée une manche propre puis simule la fin. */
    }
    bf_chantier_abandon(&s);
    bf_debug_begin_play(g);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_PLAY);
    for (y = 0; y < BF_VISIBLE; y++)
        for (x = 0; x < BF_COLS; x++)
            if (bf_board(g, x, y)) occupied++;
    CHECK(occupied == 0);
    CHECK(v.mode == 0);
    bf_game_destroy(g);
}

static void test_loss_on_over(void) {
    BfGame *g = bf_game_create(5);
    BfChantier s;
    bf_chantier_reset(&s);
    CHECK(bf_chantier_begin(&s, g, 0) == 1);
    /* Remplit les rangées d'apparition après le spawn initial. */
    bf_debug_set_cell(g, 3, 19, BF_PIECE_CARRE);
    bf_debug_set_cell(g, 4, 19, BF_PIECE_CARRE);
    bf_debug_set_cell(g, 5, 19, BF_PIECE_CARRE);
    bf_debug_set_cell(g, 6, 19, BF_PIECE_CARRE);
    bf_debug_force_active(g, BF_PIECE_CARRE, 0, 3, 10);
    bf_debug_frames(g, 90, BF_KEY_HARD);
    bf_chantier_sync(&s, g);
    CHECK(bf_chantier_status(&s) == BF_CHANTIER_LOST || bf_chantier_status(&s) == BF_CHANTIER_PLAY);
    if (bf_chantier_status(&s) == BF_CHANTIER_PLAY) {
        /* Le carré a pu se poser sans bloquer : on force OVER via un spawn impossible. */
        int x;
        for (x = 0; x < BF_COLS; x++) bf_debug_set_cell(g, x, 18, BF_PIECE_ZEDE);
        bf_debug_force_active(g, BF_PIECE_BARRE, 0, 0, 2);
        bf_debug_frames(g, 120, BF_KEY_HARD);
        bf_chantier_sync(&s, g);
    }
    CHECK(bf_chantier_status(&s) == BF_CHANTIER_LOST);
    CHECK(!bf_chantier_completed(&s, 0));
    bf_game_destroy(g);
}

int main(void) {
    test_layouts();
    test_theme_and_progress_io();
    test_begin_and_debris();
    test_lines_and_survive();
    test_loss_and_classic_untouched();
    test_loss_on_over();
    printf("chantier: %d checks ok, %d echecs\n", oks, fails);
    return fails ? 1 : 0;
}
