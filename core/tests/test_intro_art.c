/* Budgets de l'intro / du titre : les chutes et le logo ne doivent plus
   être tronqués. Plafonds historiques : 8192 quads HUD, 4096 rectangles titre. */
#include "blocfugeur.h"

#include <assert.h>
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
    static const float res[][2] = {
        {640.0f, 480.0f}, {1280.0f, 800.0f}, {1920.0f, 1080.0f},
        {2560.0f, 1440.0f}, {3840.0f, 2160.0f}
    };
    static BfArtQuad q[BF_VOXEL_QUADS_MAX];
    static BfArtQuad tiny[8];
    static BfArtRect art[BF_TITLE_ART_MAX];
    static BfArtRect full[20000];
    static BfArtRect tiny_art[4];
    int t_i, n, nfull, i, r, bad = 0, peak_fall = 0, peak_art = 0;
    CHECK(BF_TITLE_ART_MAX >= 12288);
    CHECK(BF_VOXEL_QUADS_MAX >= 16384);
    /* Marge au-dessus du pic 4K (~16 700 chutes). */
    CHECK(BF_VOXEL_QUADS_MAX >= 24576);

    /* Un petit cap doit incrémenter le compteur, sans écrire hors tampon. */
    bf_quads_perdus_reset();
    n = bf_menu_fall(5.0f, 1280.0f, 800.0f, 1.0f, 80.0f, tiny, 8);
    CHECK(n == 8);
    CHECK(bf_quads_perdus() > 0);
    bf_title_art_perdus_reset();
    n = bf_title_art(3.0f, tiny_art, 4);
    CHECK(n == 4);
    CHECK(bf_title_art_perdus() > 0);

    for (r = 0; r < 5; r++) {
        float W = res[r][0], H = res[r][1];
        BfTitleChrome tc;
        bf_title_chrome(W, H, &tc);
        for (t_i = 0; t_i <= 80; t_i++) {
            float t = (float)t_i * 0.25f;
            bf_quads_perdus_reset();
            n = bf_menu_fall(t, W, H, tc.u, tc.card.y, q, BF_VOXEL_QUADS_MAX);
            if (n > peak_fall) peak_fall = n;
            CHECK(n > 500);
            CHECK(n < BF_VOXEL_QUADS_MAX);
            CHECK(bf_quads_perdus() == 0);
            assert(bf_quads_perdus() == 0);
            for (i = 0; i < n; i++)
                if (!finite_quad(&q[i])) bad++;
            bf_title_art_perdus_reset();
            nfull = bf_title_art(t, full, 20000);
            n = bf_title_art(t, art, BF_TITLE_ART_MAX);
            if (n > peak_art) peak_art = n;
            CHECK(nfull > 4096);
            CHECK(n == nfull);
            CHECK(n < BF_TITLE_ART_MAX);
            CHECK(nfull < 20000);
            CHECK(bf_title_art_perdus() == 0);
            assert(bf_title_art_perdus() == 0);
        }
    }
    CHECK(bad == 0);
    CHECK(peak_fall > 8192);
    CHECK(peak_art > 4096);
    printf("intro art: peak fall=%d peak title=%d, %d ok, %d fail\n",
           peak_fall, peak_art, oks, fails);
    return fails ? 1 : 0;
}
