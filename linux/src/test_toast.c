/* Toast de fin Linux : sommets réellement produits par bf_hud_build.
   Cette branche ne dessine pas le bandeau du commentateur. La zone
   18u..50u est réservée : Mac et Windows y dessinent ce bandeau. */
#include "hud.h"
#include "blocfugeur.h"

#include <stdio.h>
#include <stdlib.h>

#define VERT_CAP 180000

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

/* 18 % / 64 %, puis dégagement d'environ 4u hors des panneaux. */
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

int main(void) {
    static const float res[][2] = {
        {640.0f, 480.0f}, {960.0f, 640.0f}, {1024.0f, 768.0f}, {1280.0f, 800.0f},
        {1920.0f, 1080.0f}, {2560.0f, 1440.0f}, {3840.0f, 2160.0f}
    };
    BfHudVert *hud = (BfHudVert *)malloc(sizeof(BfHudVert) * VERT_CAP);
    BfGame *g = bf_game_create(3);
    int r;
    check(hud != 0 && g != 0, "tampon et partie");
    if (!hud || !g) return 1;
    bf_debug_begin_play(g);

    for (r = 0; r < 7; r++) {
        float W = res[r][0], H = res[r][1];
        BfView v;
        BfPlayChrome pc;
        BfOverChrome oc;
        int nv, i, ntoast = 0;
        float x0 = 1e9f, y0 = 1e9f, x1 = -1e9f, y1 = -1e9f;
        bf_view(g, &v);
        v.phase = BF_PHASE_OVER;
        bf_linux_hud_toast("Succès : Record de la shop", 3.0f);
        nv = bf_hud_build(g, &v, W, H, hud, VERT_CAP);
        check(nv > 6, "HUD de fin construit");
        check(nv < VERT_CAP, "tampon HUD assez grand");
        for (i = 0; i < nv; i++) {
            if (!toast_quad(&hud[i])) continue;
            ntoast++;
            if (hud[i].x < x0) x0 = hud[i].x;
            if (hud[i].y < y0) y0 = hud[i].y;
            if (hud[i].x > x1) x1 = hud[i].x;
            if (hud[i].y > y1) y1 = hud[i].y;
        }
        if (ntoast < 6)
            fprintf(stderr, "toast absent en %.0fx%.0f\n", W, H);
        check(ntoast >= 6, "quad du toast dessine");
        {
            float u = bf_ui_unit(W, H);
            if (u < 0.7f) u = 0.7f;
            if (!boite_attendue(x0, y0, x1 - x0, y1 - y0, W, H, u))
                fprintf(stderr, "toast %.0fx%.0f: x=%.1f y=%.1f w=%.1f h=%.1f\n",
                        W, H, x0, y0, x1 - x0, y1 - y0);
            check(boite_attendue(x0, y0, x1 - x0, y1 - y0, W, H, u),
                  "toast aux cotes attendues");
            /* Cas négatif : un toast à y = -100 ne doit pas passer. */
            check(!boite_attendue(x0, -100.0f, x1 - x0, y1 - y0, W, H, u),
                  "cas negatif y=-100 refuse");
        }
        bf_play_chrome(W, H, &pc);
        bf_over_chrome(W, H, &oc);
        if (chevauche(x0, y0, x1 - x0, y1 - y0, pc.left.x, pc.left.y, pc.left.w, pc.left.h))
            fprintf(stderr, "toast chevauche le panneau gauche en %.0fx%.0f (%.1f..%.1f)\n",
                    W, H, x0, x1);
        if (chevauche(x0, y0, x1 - x0, y1 - y0, pc.right.x, pc.right.y, pc.right.w, pc.right.h))
            fprintf(stderr, "toast chevauche le panneau droit en %.0fx%.0f (%.1f..%.1f)\n",
                    W, H, x0, x1);
        if (chevauche(x0, y0, x1 - x0, y1 - y0, oc.card.x, oc.card.y, oc.card.w, oc.card.h))
            fprintf(stderr, "toast chevauche la boîte de fin en %.0fx%.0f\n", W, H);
        if (oc.line.w > 0.0f &&
            chevauche(x0, y0, x1 - x0, y1 - y0, oc.line.x, oc.line.y, oc.line.w, oc.line.h))
            fprintf(stderr, "toast chevauche la ligne d'Hélène en %.0fx%.0f\n", W, H);
        check(!chevauche(x0, y0, x1 - x0, y1 - y0, pc.left.x, pc.left.y, pc.left.w, pc.left.h),
              "toast hors du panneau gauche");
        check(!chevauche(x0, y0, x1 - x0, y1 - y0, pc.right.x, pc.right.y, pc.right.w, pc.right.h),
              "toast hors du panneau droit");
        check(!chevauche(x0, y0, x1 - x0, y1 - y0, oc.card.x, oc.card.y, oc.card.w, oc.card.h),
              "toast hors de la boîte de fin");
        if (oc.line.w > 0.0f)
            check(!chevauche(x0, y0, x1 - x0, y1 - y0, oc.line.x, oc.line.y, oc.line.w, oc.line.h),
                  "toast hors de la ligne d'Hélène");
        /* Zone réservée du bandeau : Linux #28 ne le dessine pas. */
        {
            float u = bf_ui_unit(W, H);
            if (u < 0.7f) u = 0.7f;
            check(!chevauche(x0, y0, x1 - x0, y1 - y0,
                             16.0f * u, BF_COM_BANDE_Y * u, W - 32.0f * u, BF_COM_BANDE_H * u),
                  "toast hors de la zone réservée du bandeau");
        }
    }

    bf_linux_hud_toast(0, 0);
    bf_game_destroy(g);
    free(hud);
    if (g_fail) {
        fprintf(stderr, "%d echec(s)\n", g_fail);
        return 1;
    }
    printf("toast: ok\n");
    return 0;
}
