/* Budgets de l'intro / du titre : les chutes et le logo ne doivent plus
   être tronqués. Plafonds historiques : 8192 quads HUD, 4096 rectangles titre. */
#include "blocfugeur.h"

#include <math.h>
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

static int finite_quad(const BfArtQuad *q) {
    int i;
    for (i = 0; i < 4; i++) {
        if (!(q->x[i] == q->x[i]) || !(q->y[i] == q->y[i])) return 0;
        if (q->x[i] < -1.0e5f || q->x[i] > 1.0e5f) return 0;
        if (q->y[i] < -1.0e5f || q->y[i] > 1.0e5f) return 0;
    }
    if (q->a <= 0.0f || q->a > 1.0f) return 0;
    return 1;
}

int main(void) {
    static BfArtQuad q[BF_VOXEL_QUADS_MAX];
    static BfArtRect art[BF_TITLE_ART_MAX];
    static BfArtRect full[20000];
    int t_i, n, nfull, i, bad = 0, peak_fall = 0, peak_art = 0;
    CHECK(BF_TITLE_ART_MAX >= 12288);
    CHECK(BF_VOXEL_QUADS_MAX >= 16384);

    for (t_i = 0; t_i <= 80; t_i++) {
        float t = (float)t_i * 0.25f;
        n = bf_menu_fall(t, 1280.0f, 800.0f, 1.0f, 80.0f, q, BF_VOXEL_QUADS_MAX);
        if (n > peak_fall) peak_fall = n;
        CHECK(n > 500);
        CHECK(n < BF_VOXEL_QUADS_MAX);
        for (i = 0; i < n; i++)
            if (!finite_quad(&q[i])) bad++;
        nfull = bf_title_art(t, full, 20000);
        n = bf_title_art(t, art, BF_TITLE_ART_MAX);
        if (n > peak_art) peak_art = n;
        CHECK(nfull > 4096);
        CHECK(n == nfull);
        CHECK(n < BF_TITLE_ART_MAX);
        CHECK(nfull < 20000);
    }
    CHECK(bad == 0);
    CHECK(peak_fall > 8192);
    CHECK(peak_art > 4096);
    printf("intro art: peak fall=%d peak title=%d, %d ok, %d fail\n",
           peak_fall, peak_art, oks, fails);
    return fails ? 1 : 0;
}
