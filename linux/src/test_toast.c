/* Toast de fin Linux : sommets du HUD + overlay créatif.
   Un seul toast visible, comme Windows. Le bandeau occupe 18u..50u. */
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

static int chevauche(float ax, float ay, float aw, float ah,
                     float bx, float by, float bw, float bh) {
    if (aw <= 0.0f || ah <= 0.0f || bw <= 0.0f || bh <= 0.0f) return 0;
    if (ax + aw <= bx || bx + bw <= ax) return 0;
    if (ay + ah <= by || by + bh <= ay) return 0;
    return 1;
}

static int proche(float a, float b) {
    float d = a - b;
    if (d < 0.0f) d = -d;
    return d <= 0.5f;
}

static void toast_attendu(float W, float H, float *x, float *w) {
    BfPlayChrome pc;
    float u, gap, x0, x1, xmin, xmax;
    bf_play_chrome(W, H, &pc);
    u = bf_ui_unit(W, H);
    if (u < 0.7f) u = 0.7f;
    gap = 4.0f * u;
    xmin = pc.left.x + pc.left.w + gap;
    xmax = pc.right.x - gap;
    x0 = W * 0.18f;
    x1 = x0 + W * 0.64f;
    if (x0 >= xmin && x1 <= xmax) {
        if (x) *x = x0;
        if (w) *w = W * 0.64f;
        return;
    }
    if (x0 < xmin) x0 = xmin;
    if (x1 > xmax) x1 = xmax;
    if (x1 < x0) x1 = x0;
    if (x) *x = x0;
    if (w) *w = x1 - x0;
}

static int boite_attendue(float x, float y, float w, float h, float W, float H, float u) {
    float ax, aw;
    toast_attendu(W, H, &ax, &aw);
    return proche(x, ax) &&
           proche(y, 56.0f * u) &&
           proche(w, aw) &&
           proche(h, 26.0f * u);
}

static int toast_quad(const BfHudVert *v) {
    return v->u < 0.0f && v->r > 0.40f && v->r < 0.44f &&
           v->g > 0.10f && v->g < 0.14f && v->b > 0.06f && v->b < 0.10f;
}

static int bande_quad(const BfHudVert *v) {
    return v->u < 0.0f && v->r < 0.10f && v->g < 0.09f && v->b < 0.07f && v->a > 0.6f;
}

static int nourrir(const char *code, double t0) {
    int i, hit = 0;
    for (i = 0; code[i]; i++)
        hit = bf_linux_creatif_letter((unsigned char)code[i], t0 + (double)i * 80.0);
    return hit;
}

static int compter_toasts(const BfHudVert *hud, int nv,
                          float *x0, float *y0, float *x1, float *y1) {
    int i, ntoast = 0;
    *x0 = 1e9f;
    *y0 = 1e9f;
    *x1 = -1e9f;
    *y1 = -1e9f;
    for (i = 0; i < nv; i++) {
        if (!toast_quad(&hud[i])) continue;
        ntoast++;
        if (hud[i].x < *x0) *x0 = hud[i].x;
        if (hud[i].y < *y0) *y0 = hud[i].y;
        if (hud[i].x > *x1) *x1 = hud[i].x;
        if (hud[i].y > *y1) *y1 = hud[i].y;
    }
    return ntoast;
}

int main(void) {
    static const float res[][2] = {
        {640.0f, 480.0f}, {800.0f, 600.0f}, {960.0f, 640.0f}, {1024.0f, 768.0f},
        {1280.0f, 720.0f}, {1280.0f, 800.0f}, {1920.0f, 1080.0f}, {2560.0f, 1080.0f},
        {2560.0f, 1440.0f}, {3440.0f, 1440.0f}, {3840.0f, 2160.0f}
    };
    BfHudVert *hud = (BfHudVert *)malloc(sizeof(BfHudVert) * VERT_CAP);
    BfGame *g = bf_game_create(3);
    int r;
    check(hud != 0 && g != 0, "tampon et partie");
    if (!hud || !g) return 1;
    bf_linux_creatif_start("/tmp/bf-linux-toast-test");
    bf_debug_begin_play(g);

    for (r = 0; r < 11; r++) {
        float W = res[r][0], H = res[r][1];
        BfView v;
        BfPlayChrome pc;
        BfOverChrome oc;
        int nv, ntoast;
        float x0, y0, x1, y1;
        bf_view(g, &v);
        v.phase = BF_PHASE_OVER;
        check(nourrir("MILOU", 1000.0 + (double)r * 4000.0) == 2, "MILOU declenche le toast");
        nv = bf_hud_build(g, &v, W, H, hud, VERT_CAP);
        nv = bf_linux_creatif_draw(&v, W, H, hud, VERT_CAP, nv);
        check(nv > 6, "HUD de fin construit");
        check(nv < VERT_CAP, "tampon HUD assez grand");
        ntoast = compter_toasts(hud, nv, &x0, &y0, &x1, &y1);
        if (ntoast < 6)
            fprintf(stderr, "toast absent en %.0fx%.0f\n", W, H);
        check(ntoast >= 6, "quad du toast dessine");
        check(ntoast == 6, "un seul rectangle de toast");
        {
            float u = bf_ui_unit(W, H);
            if (u < 0.7f) u = 0.7f;
            if (!boite_attendue(x0, y0, x1 - x0, y1 - y0, W, H, u))
                fprintf(stderr, "toast %.0fx%.0f: x=%.1f y=%.1f w=%.1f h=%.1f\n",
                        W, H, x0, y0, x1 - x0, y1 - y0);
            check(boite_attendue(x0, y0, x1 - x0, y1 - y0, W, H, u),
                  "toast aux cotes attendues");
            check(!boite_attendue(x0, -100.0f, x1 - x0, y1 - y0, W, H, u),
                  "cas negatif y=-100 refuse");
        }
        bf_play_chrome(W, H, &pc);
        bf_over_chrome(W, H, &oc);
        check(!chevauche(x0, y0, x1 - x0, y1 - y0, pc.left.x, pc.left.y, pc.left.w, pc.left.h),
              "toast hors du panneau gauche");
        check(!chevauche(x0, y0, x1 - x0, y1 - y0, pc.right.x, pc.right.y, pc.right.w, pc.right.h),
              "toast hors du panneau droit");
        check(!chevauche(x0, y0, x1 - x0, y1 - y0, oc.card.x, oc.card.y, oc.card.w, oc.card.h),
              "toast hors de la boîte de fin");
        if (oc.line.w > 0.0f)
            check(!chevauche(x0, y0, x1 - x0, y1 - y0, oc.line.x, oc.line.y, oc.line.w, oc.line.h),
                  "toast hors de la ligne d'Hélène");
        {
            float u = bf_ui_unit(W, H);
            if (u < 0.7f) u = 0.7f;
            check(!chevauche(x0, y0, x1 - x0, y1 - y0,
                             16.0f * u, BF_COM_BANDE_Y * u, W - 32.0f * u, BF_COM_BANDE_H * u),
                  "toast hors du bandeau du commentateur");
        }
    }

    /* En OVER, succès et easter egg actifs : un seul rectangle de toast. */
    {
        BfView v;
        int nv, i, ntoast, nbande = 0;
        float x0, y0, x1, y1;
        float by0 = 1e9f, by1 = -1e9f;
        float W = 1280.0f, H = 800.0f;
        float u = bf_ui_unit(W, H);
        if (u < 0.7f) u = 0.7f;
        bf_linux_creatif_tick(g, 0.0f, BF_PHASE_PLAY);
        bf_linux_creatif_event(g, BF_EVT_GAMEOVER);
        check(nourrir("TOURTE", 40000.0) == 2, "TOURTE declenche le second toast");
        bf_view(g, &v);
        v.phase = BF_PHASE_OVER;
        nv = bf_hud_build(g, &v, W, H, hud, VERT_CAP);
        nv = bf_linux_creatif_draw(&v, W, H, hud, VERT_CAP, nv);
        ntoast = compter_toasts(hud, nv, &x0, &y0, &x1, &y1);
        if (ntoast != 6)
            fprintf(stderr, "OVER deux toasts : %d sommets de toast\n", ntoast);
        check(ntoast == 6, "OVER : un seul rectangle de toast");
        check(boite_attendue(x0, y0, x1 - x0, y1 - y0, W, H, u),
              "OVER : toast unique aux cotes attendues");
        for (i = 0; i < nv; i++) {
            if (!bande_quad(&hud[i])) continue;
            nbande++;
            if (hud[i].y < by0) by0 = hud[i].y;
            if (hud[i].y > by1) by1 = hud[i].y;
        }
        check(nbande >= 6, "bandeau dessine en fin de partie");
        check(proche(by0, BF_COM_BANDE_Y * u), "bandeau a y = 18u");
        check(proche(by1 - by0, BF_COM_BANDE_H * u), "bandeau a la hauteur 32u");
        check(y0 >= by1 - 0.5f, "toast unique sous le bandeau");
    }

    /* Écran titre : le bandeau dessiné ne recouvre pas le logo. */
    {
        static const float titres[][2] = {
            {640.0f, 480.0f}, {800.0f, 600.0f}, {960.0f, 640.0f}, {1024.0f, 768.0f},
            {1280.0f, 720.0f}, {1280.0f, 800.0f}, {1920.0f, 1080.0f}, {2560.0f, 1080.0f},
            {2560.0f, 1440.0f}, {3440.0f, 1440.0f}, {3840.0f, 2160.0f}
        };
        int ti;
        check(nourrir("JOUAL", 80000.0) == 1, "JOUAL fait parler le commentateur");
        for (ti = 0; ti < 11; ti++) {
            float W = titres[ti][0], H = titres[ti][1];
            BfView v;
            BfTitleChrome tc;
            BfRect attendu;
            int nv, i, nbande = 0;
            float by0 = 1e9f, by1 = -1e9f, bx0 = 1e9f, bx1 = -1e9f;
            bf_view(g, &v);
            v.phase = BF_PHASE_TITLE;
            nv = bf_hud_build(g, &v, W, H, hud, VERT_CAP);
            nv = bf_linux_creatif_draw(&v, W, H, hud, VERT_CAP, nv);
            bf_title_chrome(W, H, &tc);
            bf_com_bande_rect(BF_PHASE_TITLE, W, H, &attendu);
            for (i = 0; i < nv; i++) {
                /* Aplat du bandeau seulement (a≈0.82), pas les voxels sombres. */
                if (!(hud[i].u < 0.0f && hud[i].r > 0.07f && hud[i].r < 0.09f &&
                      hud[i].g > 0.06f && hud[i].g < 0.08f &&
                      hud[i].a > 0.80f && hud[i].a < 0.84f))
                    continue;
                nbande++;
                if (hud[i].x < bx0) bx0 = hud[i].x;
                if (hud[i].x > bx1) bx1 = hud[i].x;
                if (hud[i].y < by0) by0 = hud[i].y;
                if (hud[i].y > by1) by1 = hud[i].y;
            }
            if (nbande < 6)
                fprintf(stderr, "bandeau titre absent en %.0fx%.0f\n", W, H);
            check(nbande >= 6, "bandeau dessine sur le titre");
            check(proche(by0, attendu.y), "bandeau titre a la cote partagee");
            check(proche(by1 - by0, attendu.h), "bandeau titre hauteur 32u");
            check(!chevauche(bx0, by0, bx1 - bx0, by1 - by0,
                             tc.title.x, tc.title.y, tc.title.w, tc.title.h),
                  "bandeau titre hors du logo");
            check(by0 + 0.5f >= tc.title.y + tc.title.h, "bandeau titre sous le logo");
            {
                float sy0 = 1e9f, sy1 = -1e9f, sx0 = 1e9f, sx1 = -1e9f;
                float fy0 = 1e9f, fy1 = -1e9f, fx0 = 1e9f, fx1 = -1e9f;
                int ns = 0, nf = 0;
                float u = tc.u > 0.4f ? tc.u : 1.0f;
                float slogan_bas = tc.slogan2_y + 20.0f * u;
                for (i = 0; i < nv; i++) {
                    /* Glyphes des 3 slogans sous le logo : aplat bitmap, alpha plein. */
                    if (hud[i].u < 0.0f && hud[i].a > 0.98f &&
                        hud[i].y >= tc.slogan0_y - 1.0f && hud[i].y <= slogan_bas) {
                        ns++;
                        if (hud[i].x < sx0) sx0 = hud[i].x;
                        if (hud[i].x > sx1) sx1 = hud[i].x;
                        if (hud[i].y < sy0) sy0 = hud[i].y;
                        if (hud[i].y > sy1) sy1 = hud[i].y;
                    }
                    /* Slogan du bas : même teinte, sous le bandeau. La carte
                       réutilise un or proche, donc on ne garde que le bas. */
                    if (hud[i].r > 0.90f && hud[i].r < 0.94f &&
                        hud[i].g > 0.84f && hud[i].g < 0.88f &&
                        hud[i].b > 0.60f && hud[i].b < 0.64f && hud[i].a > 0.98f &&
                        hud[i].y > by1 + 1.0f) {
                        nf++;
                        if (hud[i].x < fx0) fx0 = hud[i].x;
                        if (hud[i].x > fx1) fx1 = hud[i].x;
                        if (hud[i].y < fy0) fy0 = hud[i].y;
                        if (hud[i].y > fy1) fy1 = hud[i].y;
                    }
                }
                if (ns < 6)
                    fprintf(stderr, "slogans logo absents en %.0fx%.0f\n", W, H);
                check(ns >= 6, "slogans du logo dessines");
                check(sy0 + 0.5f >= tc.title.y + tc.title.h, "slogans sous le logo");
                check(!chevauche(sx0, sy0, sx1 - sx0, sy1 - sy0,
                                 tc.title.x, tc.title.y, tc.title.w, tc.title.h),
                      "slogans hors du logo");
                check(!chevauche(bx0, by0, bx1 - bx0, by1 - by0,
                                 sx0, sy0, sx1 - sx0, sy1 - sy0),
                      "bandeau titre hors des slogans du logo");
                check(by0 + 0.5f >= sy1, "bandeau titre sous les slogans du logo");
                if (nf < 6)
                    fprintf(stderr, "slogan du bas absent en %.0fx%.0f\n", W, H);
                check(nf >= 6, "slogan du bas dessine");
                check(!chevauche(bx0, by0, bx1 - bx0, by1 - by0,
                                 fx0, fy0, fx1 - fx0, fy1 - fy0),
                      "bandeau titre hors du slogan du bas");
            }
        }
    }

    bf_linux_creatif_stop();
    bf_game_destroy(g);
    free(hud);
    if (g_fail) {
        fprintf(stderr, "%d echec(s)\n", g_fail);
        return 1;
    }
    printf("toast: ok\n");
    return 0;
}
