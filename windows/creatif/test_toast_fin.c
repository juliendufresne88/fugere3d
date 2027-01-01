/* Vérifie la copie Windows des helpers de toast de fin. */
#include "bf_creatif.h"
#include "blocfugeur.h"

#include <math.h>
#include <stdio.h>

static int fails;

static void check(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "ECHEC: %s\n", msg);
        fails++;
    }
}

static int proche(float a, float b) {
    float d = fabsf(a - b);
    float scale = fabsf(a);
    if (fabsf(b) > scale) scale = fabsf(b);
    if (d < 0.01f) return 1;
    return scale > 0.0f && d <= scale * 1.0e-5f;
}

static int chevauche(float ax, float ay, float aw, float ah,
                     float bx, float by, float bw, float bh) {
    if (aw <= 0.0f || ah <= 0.0f || bw <= 0.0f || bh <= 0.0f) return 0;
    if (ax + aw <= bx || bx + bw <= ax) return 0;
    if (ay + ah <= by || by + bh <= ay) return 0;
    return 1;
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

int main(void) {
    static const float res[][2] = {
        {640.0f, 480.0f}, {960.0f, 640.0f}, {1024.0f, 768.0f}, {1280.0f, 800.0f},
        {1920.0f, 1080.0f}, {2560.0f, 1440.0f}, {3840.0f, 2160.0f}
    };
    int i;
    check(proche(bf_toast_fin_y(1.0f), 56.0f), "y = 56u");
    check(proche(BF_TOAST_FIN_H, 26.0f), "hauteur = 26u");
    check(proche(bf_toast_fin_x(1920.0f, 1080.0f), 1920.0f * 0.18f), "x = 18 % si les panneaux dégagent");
    check(proche(bf_toast_fin_w(1920.0f, 1080.0f), 1920.0f * 0.64f), "largeur = 64 % si les panneaux dégagent");
    for (i = 0; i < 7; i++) {
        float W = res[i][0], H = res[i][1];
        float u = bf_ui_unit(W, H);
        float tx, ty, tw, th, ax, aw;
        BfPlayChrome pc;
        BfOverChrome oc;
        if (u < 0.7f) u = 0.7f;
        toast_attendu(W, H, &ax, &aw);
        tx = bf_toast_fin_x(W, H);
        ty = bf_toast_fin_y(u);
        tw = bf_toast_fin_w(W, H);
        th = BF_TOAST_FIN_H * u;
        check(proche(ty, 56.0f * u), "y = 56u");
        check(proche(tx, ax), "x suit le dégagement des panneaux");
        check(proche(tw, aw), "largeur suit le dégagement des panneaux");
        check(proche(th, 26.0f * u), "h = 26u");
        bf_play_chrome(W, H, &pc);
        bf_over_chrome(W, H, &oc);
        check(tx + 0.01f >= pc.left.x + pc.left.w + 4.0f * u, "4u après le panneau gauche");
        check(tx + tw <= pc.right.x - 4.0f * u + 0.01f, "4u avant le panneau droit");
        if (W >= 1920.0f) {
            check(proche(tx, W * 0.18f), "large : x = 18 %");
            check(proche(tw, W * 0.64f), "large : largeur = 64 %");
        }
        check(!chevauche(tx, ty, tw, th, pc.left.x, pc.left.y, pc.left.w, pc.left.h), "panneau gauche");
        check(!chevauche(tx, ty, tw, th, pc.right.x, pc.right.y, pc.right.w, pc.right.h), "panneau droit");
        check(!chevauche(tx, ty, tw, th, oc.card.x, oc.card.y, oc.card.w, oc.card.h), "boîte de fin");
        if (oc.line.w > 0.0f)
            check(!chevauche(tx, ty, tw, th, oc.line.x, oc.line.y, oc.line.w, oc.line.h), "ligne Hélène");
        check(!chevauche(tx, ty, tw, th, 16.0f * u, BF_COM_BANDE_Y * u,
                         W - 32.0f * u, BF_COM_BANDE_H * u), "bandeau");
        {
            BfRect bande;
            BfTitleChrome tc;
            bf_com_bande_rect(BF_PHASE_TITLE, W, H, &bande);
            bf_title_chrome(W, H, &tc);
            check(!chevauche(bande.x, bande.y, bande.w, bande.h,
                             tc.title.x, tc.title.y, tc.title.w, tc.title.h),
                  "bandeau titre hors du logo");
            check(bande.y + 0.5f >= tc.title.y + tc.title.h, "bandeau titre sous le logo");
            check(bande.y + bande.h <= tc.card.y + 0.5f, "bandeau titre au-dessus de la carte");
        }
    }
    if (fails) return 1;
    printf("toast windows: ok\n");
    return 0;
}
