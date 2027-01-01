/* Plafonds HUD : aucun sommet perdu à l'intro / au titre / en fin de partie.
   Un petit plafond de test doit faire monter chaque compteur. */
#include "creatif_linux.h"
#include "hud.h"
#include "blocfugeur.h"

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

static int nourrir(const char *code, double t0) {
    int i, hit = 0;
    for (i = 0; code[i]; i++)
        hit = bf_linux_creatif_letter((unsigned char)code[i], t0 + (double)i * 80.0);
    return hit;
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
            BfArtRect art[BF_TITLE_ART_MAX];
            int nv, nart;
            bf_view(g, &v);
            v.phase = BF_PHASE_TITLE;
            v.time_sec = (float)t_i * 0.5f;
            bf_hud_sommets_perdus_reset();
            bf_linux_creatif_sommets_perdus_reset();
            bf_quads_perdus_reset();
            bf_logo_art_perdus_reset();
            nv = bf_hud_build(g, &v, W, H, hud, VERT_CAP);
            nv = bf_linux_creatif_draw(&v, W, H, hud, VERT_CAP, nv);
            nart = bf_title_art(v.time_sec, art, BF_TITLE_ART_MAX);
            if (nv > peak_title) peak_title = nv;
            check(nv > 6, "HUD titre construit");
            check(nv < VERT_CAP, "HUD titre sous le plafond");
            check(nart > 0 && nart < BF_TITLE_ART_MAX, "logo titre sous le plafond");
            check(bf_hud_sommets_perdus() == 0, "titre : 0 sommet HUD perdu");
            check(bf_linux_creatif_sommets_perdus() == 0, "titre : 0 sommet overlay perdu");
            check(bf_quads_perdus() == 0, "titre : 0 quad de chute perdu");
            check(bf_logo_art_perdus() == 0, "titre : 0 rectangle de logo perdu");
            check(bf_hud_signaler_plafond(), "titre : signal HUD a 0");
            check(bf_linux_creatif_signaler_plafond(), "titre : signal overlay a 0");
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
            check(bf_hud_signaler_plafond(), "fin : signal HUD a 0");
            check(bf_linux_creatif_signaler_plafond(), "fin : signal overlay a 0");
        }
        printf("plafonds %.0fx%.0f titre=%d fin=%d\n", W, H, peak_title, peak_over);
    }

    /* Petits plafonds : chaque compteur doit devenir > 0. */
    {
        BfView v;
        BfArtRect tiny_art[4];
        int nv, nart;
        bf_view(g, &v);
        v.phase = BF_PHASE_TITLE;
        v.time_sec = 4.0f;

        bf_hud_sommets_perdus_reset();
        nv = bf_hud_build(g, &v, 1280.0f, 800.0f, hud, 24);
        check(nv == 24, "HUD coupe au petit plafond de sommets");
        check(bf_hud_sommets_perdus() > 0, "petit plafond : sommets HUD perdus > 0");
        check(!bf_hud_signaler_plafond(), "petit plafond : signal HUD en echec");

        check(nourrir("JOUAL", 90000.0) == 1, "JOUAL pour l'overlay");
        bf_hud_quads_max_test(0);
        nv = bf_hud_build(g, &v, 1280.0f, 800.0f, hud, VERT_CAP);
        check(nv > 24 && nv < VERT_CAP - 8, "HUD normal avant overlay serre");
        bf_linux_creatif_sommets_perdus_reset();
        nv = bf_linux_creatif_draw(&v, 1280.0f, 800.0f, hud, nv, nv);
        check(bf_linux_creatif_sommets_perdus() > 0, "petit plafond : sommets overlay perdus > 0");
        check(!bf_linux_creatif_signaler_plafond(), "petit plafond : signal overlay en echec");

        bf_quads_perdus_reset();
        bf_hud_quads_max_test(8);
        nv = bf_hud_build(g, &v, 1280.0f, 800.0f, hud, VERT_CAP);
        check(nv > 6, "HUD construit avec peu de quads");
        check(bf_quads_perdus() > 0, "petit plafond : quads de chute perdus > 0");
        bf_hud_quads_max_test(0);

        bf_logo_art_perdus_reset();
        nart = bf_title_art(3.0f, tiny_art, 4);
        check(nart == 4, "logo coupe au petit plafond");
        check(bf_logo_art_perdus() > 0, "petit plafond : rectangles de logo perdus > 0");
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
