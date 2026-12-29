/* Rotation dès l'apparition : chaque pièce tourne au frame 0 du spawn. */
#include "blocfugeur.h"

#include <stdio.h>

static int fails, oks;

static void check(int cond, const char *file, int line, const char *msg) {
    if (!cond) {
        fprintf(stderr, "FAIL %s:%d: %s\n", file, line, msg);
        fails++;
    } else {
        oks++;
    }
}

#define CHECK(c) check((c), __FILE__, __LINE__, #c)

static int spawn_y_of(int piece) {
    int ys[4], i, m = 0;
    bf_piece_cells(piece, 0, 0, ys);
    for (i = 0; i < 4; i++)
        if (ys[i] > m) m = ys[i];
    return (BF_VISIBLE - 1) - m;
}

static void assert_cells_in_well(BfGame *g) {
    int xs[4], ys[4], i, n;
    n = bf_active_cells(g, xs, ys);
    CHECK(n == 4);
    for (i = 0; i < 4; i++) {
        CHECK(xs[i] >= 0 && xs[i] < BF_COLS);
        CHECK(ys[i] >= 0 && ys[i] < BF_ROWS);
    }
}

static void test_spawn_rotate_piece(int piece) {
    BfGame *g = bf_game_create(1000u + (uint32_t)piece);
    BfView v;
    int y0 = spawn_y_of(piece);

    bf_debug_begin_play(g);
    bf_debug_set_level(g, 0);
    bf_debug_force_active(g, piece, 0, 3, y0);
    bf_view(g, &v);
    CHECK(v.active_on == 1);
    CHECK(v.active_piece == piece);
    CHECK(v.active_rot == 0);
    CHECK(v.active_y == y0);

    /* Frame 0 du spawn : rotation horaire immédiate, sans attendre la gravité. */
    bf_debug_frames(g, 1, BF_KEY_ROT_CW);
    bf_view(g, &v);
    CHECK(v.active_on == 1);
    CHECK(v.active_rot == 1);
    assert_cells_in_well(g);

    bf_debug_force_active(g, piece, 0, 3, y0);
    bf_debug_frames(g, 1, BF_KEY_ROT_CCW);
    bf_view(g, &v);
    CHECK(v.active_on == 1);
    CHECK(v.active_rot == 3);
    assert_cells_in_well(g);

    /* Haut = même rotation horaire que X, dès l'apparition. */
    bf_debug_force_active(g, piece, 0, 3, y0);
    bf_debug_frames(g, 1, BF_KEY_UP);
    bf_view(g, &v);
    CHECK(v.active_rot == 1);

    bf_game_destroy(g);
}

static void test_real_spawn_then_rotate(void) {
    BfGame *g = bf_game_create(7);
    BfView v;
    int guard = 0;

    bf_debug_begin_play(g);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_PLAY);
    CHECK(v.active_on == 1);
    CHECK(v.active_rot == 0);
    /* Pas de frames de gravité : on tourne tout de suite. */
    bf_debug_frames(g, 1, BF_KEY_ROT_CW);
    bf_view(g, &v);
    CHECK(v.active_on == 1);
    if (v.active_piece == BF_PIECE_CARRE)
        CHECK(v.active_rot == 1); /* le carré change d'état même si la forme reste */
    else
        CHECK(v.active_rot == 1);
    assert_cells_in_well(g);

    /* Enchaîne quelques spawns réels pour couvrir d'autres pièces. */
    while (guard < 24) {
        bf_debug_frames(g, 1, BF_KEY_HARD);
        bf_view(g, &v);
        if (!v.active_on && v.phase == BF_PHASE_PLAY) {
            /* ARE : avancer jusqu'au spawn suivant. */
            int wait;
            for (wait = 0; wait < 40 && !v.active_on && v.phase == BF_PHASE_PLAY; wait++) {
                bf_debug_frames(g, 1, 0);
                bf_view(g, &v);
            }
            if (v.active_on) {
                int rot0 = v.active_rot;
                bf_debug_frames(g, 1, BF_KEY_ROT_CW);
                bf_view(g, &v);
                CHECK(v.active_on == 1);
                CHECK(v.active_rot == ((rot0 + 1) & 3));
                assert_cells_in_well(g);
            }
        }
        if (v.phase != BF_PHASE_PLAY) break;
        guard++;
    }
    bf_game_destroy(g);
}

int main(void) {
    int piece;
    for (piece = BF_PIECE_BARRE; piece <= BF_PIECE_ZEDE; piece++)
        test_spawn_rotate_piece(piece);
    test_real_spawn_then_rotate();
    printf("spawn-rotate: %d checks ok, %d echecs\n", oks, fails);
    return fails ? 1 : 0;
}
