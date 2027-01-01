#include "bf_creatif.h"
#include "blocfugeur.h"

#include <string.h>

static int letter_up(int letter) {
    if (letter >= 'a' && letter <= 'z') return letter - 32;
    return letter;
}

static int buf_eq(const BfJoualSecret *s, const char *code) {
    int n, i;
    if (!s || !code) return 0;
    n = (int)strlen(code);
    if (s->n < n) return 0;
    for (i = 0; i < n; i++) {
        if (s->buf[s->n - n + i] != code[i]) return 0;
    }
    return 1;
}

static void buf_push(BfJoualSecret *s, char ch) {
    if (s->n < BF_JOUAL_CODE_MAX) {
        s->buf[s->n++] = ch;
        return;
    }
    memmove(s->buf, s->buf + 1, BF_JOUAL_CODE_MAX - 1);
    s->buf[BF_JOUAL_CODE_MAX - 1] = ch;
}

void bf_joual_reset(BfJoualSecret *s) {
    int joual, toggles;
    if (!s) return;
    joual = s->joual;
    toggles = s->toggles;
    memset(s, 0, sizeof(*s));
    s->joual = joual;
    s->toggles = toggles;
}

int bf_joual_feed(BfJoualSecret *s, int letter, double now_ms) {
    int ch;
    if (!s) return 0;
    ch = letter_up(letter);
    if (ch < 'A' || ch > 'Z') {
        s->n = 0;
        return 0;
    }
    if (s->n > 0 && (now_ms - s->last_ms) > BF_JOUAL_GAP_MS) s->n = 0;
    buf_push(s, (char)ch);
    s->last_ms = now_ms;
    if (buf_eq(s, "FUGERE") || buf_eq(s, "FUGEUR") || buf_eq(s, "JOUAL")) {
        s->joual = s->joual ? 0 : 1;
        s->toggles++;
        s->surprise = 0;
        s->n = 0;
        return 1;
    }
    if (buf_eq(s, "MILOU")) {
        s->surprise = 1;
        s->n = 0;
        return 2;
    }
    if (buf_eq(s, "TOURTE")) {
        s->surprise = 2;
        s->n = 0;
        return 2;
    }
    return 0;
}

int bf_joual_actif(const BfJoualSecret *s) {
    return (s && s->joual) ? 1 : 0;
}

void bf_joual_set(BfJoualSecret *s, int on) {
    if (!s) return;
    s->joual = on ? 1 : 0;
}

const char *bf_joual_annonce(int actif) {
    return actif ? "Joual en feu: commentateur de chantier."
                 : "Commentateur de chantier: ton de shop.";
}

int bf_partie_commence(int phase_avant, int phase) {
    return phase == BF_PHASE_PLAY && phase_avant != BF_PHASE_PLAY && phase_avant != BF_PHASE_PAUSE;
}

float bf_toast_fin_y(float u) {
    if (u < 0.7f) u = 0.7f;
    return BF_TOAST_FIN_Y * u;
}

/* 18 % / 64 % tant que ça dégage les panneaux ; sinon x mini et largeur réduite. */
static void toast_fin_boite(float W, float H, float *x, float *w) {
    BfPlayChrome pc;
    float u, gap, x0, x1, xmin, xmax;
    if (W < 8.0f) W = 8.0f;
    if (H < 8.0f) H = 8.0f;
    bf_play_chrome(W, H, &pc);
    u = bf_ui_unit(W, H);
    if (u < 0.7f) u = 0.7f;
    gap = BF_TOAST_FIN_GAP * u;
    xmin = pc.left.x + pc.left.w + gap;
    xmax = pc.right.x - gap;
    x0 = W * BF_TOAST_FIN_X_FRAC;
    x1 = x0 + W * BF_TOAST_FIN_W_FRAC;
    /* Sans contrainte, garder 18 % / 64 % tels quels : (x+w)-x peut
       s'écarter de w selon l'arrondi flottant. */
    if (x0 >= xmin && x1 <= xmax) {
        if (x) *x = x0;
        if (w) *w = W * BF_TOAST_FIN_W_FRAC;
        return;
    }
    if (x0 < xmin) x0 = xmin;
    if (x1 > xmax) x1 = xmax;
    if (x1 < x0) x1 = x0;
    if (x) *x = x0;
    if (w) *w = x1 - x0;
}

float bf_toast_fin_x(float W, float H) {
    float x = 0.0f;
    toast_fin_boite(W, H, &x, 0);
    return x;
}

float bf_toast_fin_w(float W, float H) {
    float w = 0.0f;
    toast_fin_boite(W, H, 0, &w);
    return w;
}

int bf_toast_fin_sans_chevauchement(void) {
    return BF_TOAST_FIN_Y >= BF_COM_BANDE_Y1 &&
           BF_TOAST_FIN_Y + BF_TOAST_FIN_H > BF_TOAST_FIN_Y &&
           BF_COM_BANDE_Y1 > BF_COM_BANDE_Y0;
}

float bf_com_bande_u(float W, float H) {
    float u = bf_ui_unit(W, H);
    if (u < BF_COM_BANDE_U_MIN) u = BF_COM_BANDE_U_MIN;
    return u;
}

void bf_com_bande_rect(int phase, float W, float H, BfRect *out) {
    float u;
    BfTitleChrome tc;
    if (!out) return;
    out->x = 0.0f;
    out->y = 0.0f;
    out->w = 0.0f;
    out->h = 0.0f;
    if (W < 32.0f || H < 32.0f) return;
    u = bf_com_bande_u(W, H);
    out->x = 16.0f * u;
    out->w = W - 32.0f * u;
    if (out->w < 8.0f) out->w = 8.0f;
    out->h = BF_COM_BANDE_H * u;
    if (phase == BF_PHASE_TITLE) {
        /* Mac pose le logo via bf_title_chrome ; le bandeau 18u le recouvrait.
           On le glisse sous les 3 slogans du logo, au-dessus de la carte. */
        bf_title_chrome(W, H, &tc);
        out->y = tc.card.y - BF_COM_BANDE_GAP * u - out->h;
        if (out->y < tc.slogan2_y + 20.0f * tc.u)
            out->y = tc.slogan2_y + 20.0f * tc.u;
        if (out->y + out->h > tc.card.y - 2.0f * u)
            out->y = tc.card.y - 2.0f * u - out->h;
        if (out->y < tc.title.y + tc.title.h + BF_COM_BANDE_GAP * u)
            out->y = tc.title.y + tc.title.h + BF_COM_BANDE_GAP * u;
    } else {
        out->y = BF_COM_BANDE_Y * u;
    }
}

const char *bf_joual_code_fugeur(void) { return "FUGERE"; }
const char *bf_joual_code_joual(void) { return "JOUAL"; }

const char *bf_joual_surprise(const BfJoualSecret *s) {
    if (!s) return "";
    if (s->surprise == 1)
        return "Milou a entendu le code. Il hurle de joie, sans même une ligne.";
    if (s->surprise == 2)
        return "Code tourtière. Hélène dit: mange un peu, le chantier attend.";
    return "";
}
