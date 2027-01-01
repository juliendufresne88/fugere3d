#include "bf_creatif.h"
#include "blocfugeur.h"

#include <string.h>

static void rect_zero(BfRect *out) {
    if (!out) return;
    out->x = 0.0f;
    out->y = 0.0f;
    out->w = 0.0f;
    out->h = 0.0f;
}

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

float bf_title_footer_u(float W, float H) {
    float u = bf_ui_unit(W, H);
    if (u < BF_TITLE_FOOTER_U_MIN) u = BF_TITLE_FOOTER_U_MIN;
    return u;
}

void bf_title_mode_rect(float W, float H, BfRect *out) {
    float u, w, h;
    if (!out) return;
    rect_zero(out);
    if (W < 32.0f || H < 32.0f) return;
    u = bf_title_footer_u(W, H);
    w = BF_TITLE_MODE_W * u;
    if (w > W * BF_TITLE_MODE_W_FRAC) w = W * BF_TITLE_MODE_W_FRAC;
    h = BF_TITLE_MODE_H * u;
    out->w = w;
    out->h = h;
    out->x = W - w - BF_TITLE_BTN_MARGIN * u;
    out->y = H - h - BF_TITLE_BTN_MARGIN * u;
}

void bf_title_theme_rect(float W, float H, BfRect *out) {
    float u, w, h;
    if (!out) return;
    rect_zero(out);
    if (W < 32.0f || H < 32.0f) return;
    u = bf_title_footer_u(W, H);
    w = BF_TITLE_THEME_W * u;
    if (w > W * BF_TITLE_THEME_W_FRAC) w = W * BF_TITLE_THEME_W_FRAC;
    h = BF_TITLE_THEME_H * u;
    out->w = w;
    out->h = h;
    out->x = BF_TITLE_BTN_MARGIN * u;
    out->y = H - h - BF_TITLE_BTN_MARGIN * u;
}

void bf_title_slogan_band(float W, float H, BfRect *out) {
    BfRect mode, theme;
    float u, footer_top, gap;
    if (!out) return;
    rect_zero(out);
    if (W < 32.0f || H < 32.0f) return;
    u = bf_title_footer_u(W, H);
    bf_title_mode_rect(W, H, &mode);
    bf_title_theme_rect(W, H, &theme);
    footer_top = mode.y;
    if (theme.y < footer_top) footer_top = theme.y;
    gap = BF_TITLE_FOOTER_GAP * u;
    out->x = BF_TITLE_SLOGAN_INSET_X * u;
    out->w = W - 2.0f * BF_TITLE_SLOGAN_INSET_X * u;
    if (out->w < 8.0f) out->w = 8.0f;
    out->h = BF_TITLE_SLOGAN_H * u;
    /* Au-dessus de MODE (et de THÈME) : la bande d'origine collait au bas et les recouvrait. */
    out->y = footer_top - gap - out->h;
    if (out->y < 8.0f * u) out->y = 8.0f * u;
}

float bf_title_toast_y(float W, float H) {
    BfRect band;
    float u;
    bf_title_slogan_band(W, H, &band);
    u = bf_title_footer_u(W, H);
    return band.y - BF_TITLE_FOOTER_GAP * u - BF_TOAST_FIN_H * u;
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
