/* Plafonds HUD : aucun sommet perdu à l'intro / au titre / en fin de partie. */
#include "creatif_linux.h"
#include "hud.h"
#include "blocfugeur.h"

#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

#define VERT_CAP 300000

static int g_fail;

static void check(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "ECHEC: %s\n", msg);
        g_fail++;
    }
}

int main(void) {
    static const float res[][2] = {
        {640.0f, 480.0f}, {1280.0f, 800.0f}, {1920.0f, 1080.0f},
        {2560.0f, 1440.0f}, {3840.0f, 2160.0f}
    };
    BfHudVert *hud = (BfHudVert *)malloc(sizeof(BfHudVert) * VERT_CAP);
    BfGame *g = bf_game_create(3);
    int r, t_i;
    check(hud != 0 && g != 0, "tampon et partie");
    if (!hud || !g) return 1;
    bf_linux_creatif_start("/tmp/bf-linux-plafonds-test");
    bf_debug_begin_play(g);

    for (r = 0; r < 5; r++) {
        float W = res[r][0], H = res[r][1];
        int peak_title = 0, peak_over = 0;
        for (t_i = 0; t_i <= 40; t_i++) {
            BfView v;
            int nv;
            bf_view(g, &v);
            v.phase = BF_PHASE_TITLE;
            v.time_sec = (float)t_i * 0.5f;
            bf_hud_sommets_perdus_reset();
            bf_linux_creatif_sommets_perdus_reset();
            bf_quads_perdus_reset();
            nv = bf_hud_build(g, &v, W, H, hud, VERT_CAP);
            nv = bf_linux_creatif_draw(&v, W, H, hud, VERT_CAP, nv);
            if (nv > peak_title) peak_title = nv;
            check(nv > 6, "HUD titre construit");
            check(nv < VERT_CAP, "HUD titre sous le plafond");
            check(bf_hud_sommets_perdus() == 0, "titre : 0 sommet HUD perdu");
            check(bf_linux_creatif_sommets_perdus() == 0, "titre : 0 sommet overlay perdu");
            check(bf_quads_perdus() == 0, "titre : 0 quad de chute perdu");
            assert(bf_hud_sommets_perdus() == 0);
        }
        {
            BfView v;
            int nv;
            bf_linux_creatif_tick(g, 0.0f, BF_PHASE_PLAY);
            bf_linux_creatif_event(g, BF_EVT_GAMEOVER);
            bf_view(g, &v);
            v.phase = BF_PHASE_OVER;
            bf_hud_sommets_perdus_reset();
            bf_linux_creatif_sommets_perdus_reset();
            nv = bf_hud_build(g, &v, W, H, hud, VERT_CAP);
            nv = bf_linux_creatif_draw(&v, W, H, hud, VERT_CAP, nv);
            peak_over = nv;
            check(nv > 6 && nv < VERT_CAP, "HUD de fin sous le plafond");
            check(bf_hud_sommets_perdus() == 0, "fin : 0 sommet HUD perdu");
            check(bf_linux_creatif_sommets_perdus() == 0, "fin : 0 sommet overlay perdu");
        }
        printf("plafonds %.0fx%.0f titre=%d fin=%d\n", W, H, peak_title, peak_over);
    }

    bf_linux_creatif_stop();
    bf_game_destroy(g);
    free(hud);
    if (g_fail) {
        fprintf(stderr, "%d echec(s)\n", g_fail);
        return 1;
    }
    printf("plafonds: ok\n");
    return 0;
}
