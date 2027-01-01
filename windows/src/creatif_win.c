/* Pont Windows du chantier créatif : commentateur, succès, joual,
   slogans, fins de partie et bandeau du secret voix/musique.
   Les textes viennent du cœur déjà fusionné (bf_slogan, bf_over_titre). */
#include "creatif_win.h"
#include "secret_win.h"
#include "intro_win.h"

#include "bf_creatif.h"
#include "font_win.h"

#include <limits.h>
#include <stdio.h>
#include <string.h>

static BfCommentateur g_com;
static BfSucces g_suc;
static BfJoualSecret g_secret;
static char g_toast[160];
static float g_toast_vie;
static char g_suc_path[1024];
static int g_phase = -1;
static int g_record0;
static int g_ready;
static int g_sommets_perdus;

int bf_win_creatif_sommets_perdus(void) { return g_sommets_perdus; }
void bf_win_creatif_sommets_perdus_reset(void) { g_sommets_perdus = 0; }

int bf_win_creatif_signaler_plafond(void) {
    if (g_sommets_perdus == 0) return 1;
    fprintf(stderr, "plafond overlay Windows : %d sommet(s) perdu(s)\n", g_sommets_perdus);
    return 0;
}

static void emit(BfHudVert *out, int cap, int *nv, float x, float y, float u, float v,
                 float r, float g, float b, float a) {
    BfHudVert *p;
    if (*nv >= cap) {
        if (g_sommets_perdus < INT_MAX) g_sommets_perdus++;
        return;
    }
    p = &out[(*nv)++];
    p->x = x;
    p->y = y;
    p->u = u;
    p->v = v;
    p->r = r;
    p->g = g;
    p->b = b;
    p->a = a;
}

static void quad(BfHudVert *out, int cap, int *nv, float x, float y, float w, float h,
                 float r, float g, float b, float a) {
    if (w <= 0 || h <= 0 || a <= 0) return;
    emit(out, cap, nv, x, y, -1, 0, r, g, b, a);
    emit(out, cap, nv, x + w, y, -1, 0, r, g, b, a);
    emit(out, cap, nv, x + w, y + h, -1, 0, r, g, b, a);
    emit(out, cap, nv, x, y, -1, 0, r, g, b, a);
    emit(out, cap, nv, x + w, y + h, -1, 0, r, g, b, a);
    emit(out, cap, nv, x, y + h, -1, 0, r, g, b, a);
}

static void text(BfHudVert *out, int cap, int *nv, float x, float y, float scale,
                 const char *s, float r, float g, float b, float maxw, int center) {
    const char *p;
    float tw, cx, baseline;
    if (!s) s = "";
    if (bf_win_font_ready()) {
        tw = bf_win_font_width(s, scale);
        if (maxw > 4.0f && tw > maxw && tw > 1.0f) {
            scale *= maxw / tw;
            tw = bf_win_font_width(s, scale);
        }
        cx = x;
        if (center && maxw > 1.0f) cx = x + (maxw - tw) * 0.5f;
        baseline = y + bf_win_font_ascent(scale);
        p = s;
        while (*p) {
            uint32_t cp = bf_utf8_next(&p);
            float xoff, yoff, gw, gh, adv, u0, v0, u1, v1;
            if (!cp) break;
            if (bf_win_font_glyph(cp, scale, &xoff, &yoff, &gw, &gh, &adv, &u0, &v0, &u1, &v1)) {
                float px = cx + xoff, py = baseline + yoff;
                emit(out, cap, nv, px, py, u0, v0, r, g, b, 1);
                emit(out, cap, nv, px + gw, py, u1, v0, r, g, b, 1);
                emit(out, cap, nv, px + gw, py + gh, u1, v1, r, g, b, 1);
                emit(out, cap, nv, px, py, u0, v0, r, g, b, 1);
                emit(out, cap, nv, px + gw, py + gh, u1, v1, r, g, b, 1);
                emit(out, cap, nv, px, py + gh, u0, v1, r, g, b, 1);
                cx += adv;
            }
        }
        return;
    }
    /* Repli bitmap du cœur, déjà utilisé par le HUD. */
    p = s;
    cx = x;
    while (*p) {
        uint8_t rows[8];
        uint32_t cp = bf_utf8_next(&p);
        int row, col;
        if (!cp) break;
        if (bf_glyph_rows(cp, rows)) {
            for (row = 0; row < 8; row++) {
                for (col = 0; col < 8; col++) {
                    if (rows[row] & (uint8_t)(1u << col))
                        quad(out, cap, nv, cx + (float)col * scale, y + (float)row * scale,
                             scale, scale, r, g, b, 1);
                }
            }
        }
        cx += 9.0f * scale;
    }
}

static void prendre_toast(void) {
    int id = bf_succes_take_toast(&g_suc);
    if (id > 0) {
        snprintf(g_toast, sizeof(g_toast), "Succès : %s", bf_succes_nom(id));
        g_toast_vie = 3.2f;
    }
}

static void sauver_si_besoin(void) {
    if (!g_suc_path[0]) return;
    if (bf_succes_dirty(&g_suc)) {
        if (bf_succes_save(g_suc_path, &g_suc))
            bf_succes_clear_dirty(&g_suc);
    }
}

void bf_win_creatif_start(const char *save_dir) {
    bf_com_reset(&g_com);
    bf_succes_clear(&g_suc);
    bf_joual_reset(&g_secret);
    g_toast[0] = 0;
    g_toast_vie = 0;
    g_phase = -1;
    g_record0 = 0;
    g_suc_path[0] = 0;
    if (save_dir && save_dir[0])
        snprintf(g_suc_path, sizeof(g_suc_path), "%s\\succes.txt", save_dir);
    if (g_suc_path[0]) bf_succes_load(g_suc_path, &g_suc);
    g_ready = 1;
}

void bf_win_creatif_stop(void) {
    sauver_si_besoin();
    g_ready = 0;
}

int bf_win_creatif_record_depart(void) {
    return g_record0;
}

int bf_win_creatif_record_battu(int score) {
    return (g_record0 > 0 && score > g_record0) ? 1 : 0;
}

void bf_win_creatif_letter(int letter, double now_ms) {
    if (!g_ready) return;
    if (!((letter >= 65 && letter <= 90) || (letter >= 97 && letter <= 122))) return;
    {
        int hit = bf_joual_feed(&g_secret, letter, now_ms);
        if (hit == 1) {
            int actif = bf_joual_actif(&g_secret);
            bf_com_set_joual(&g_com, actif);
            bf_com_annonce_joual(&g_com);
            if (actif) bf_succes_unlock(&g_suc, BF_SUC_JOUAL);
            prendre_toast();
            sauver_si_besoin();
        } else if (hit == 2) {
            const char *surprise = bf_joual_surprise(&g_secret);
            if (surprise && surprise[0]) {
                snprintf(g_toast, sizeof(g_toast), "%s", surprise);
                g_toast_vie = 3.2f;
            }
        }
    }
}

void bf_win_creatif_event(BfGame *game, int type) {
    BfView v;
    if (!g_ready || !game) return;
    memset(&v, 0, sizeof(v));
    bf_view(game, &v);
    bf_com_event(&g_com, type, bf_event_a(game), v.score, v.best, v.level, v.lines);
    bf_succes_event(&g_suc, type, bf_event_a(game), v.score, v.best, v.level, v.lines);
    prendre_toast();
    sauver_si_besoin();
}

void bf_win_creatif_tick(BfGame *game, float dt_sec, int phase) {
    BfView v;
    int joue;
    if (!g_ready || !game) return;
    memset(&v, 0, sizeof(v));
    bf_view(game, &v);
    if (bf_partie_commence(g_phase, phase)) {
        g_record0 = v.best;
        bf_com_session(&g_com, v.best);
        bf_succes_session(&g_suc, v.best, v.start_level);
    }
    g_phase = phase;
    bf_com_tick(&g_com, dt_sec);
    if (g_toast_vie > 0.0f) {
        g_toast_vie -= dt_sec;
        if (g_toast_vie < 0.0f) {
            g_toast_vie = 0.0f;
            g_toast[0] = 0;
        }
    }
    joue = (phase == BF_PHASE_PLAY) ? 1 : 0;
    bf_com_pulse(&g_com, bf_stack_high(game), v.score, v.best, joue);
    bf_succes_pulse(&g_suc, bf_stack_high(game), v.score, v.best, v.level, v.lines, joue);
    prendre_toast();
    sauver_si_besoin();
}

int bf_win_creatif_draw(const BfView *view, float W, float H, BfHudVert *out, int cap, int nv) {
    float u;
    int n;
    char ligne[64];
    if (!g_ready || !view || !out) return nv;
    g_sommets_perdus = 0;
    u = bf_ui_unit(W, H);
    if (u < 0.7f) u = 0.7f;
    if (view->phase == BF_PHASE_TITLE && !bf_win_intro_active()) {
        int ns = bf_slogan_count();
        int na = bf_ambiance_count();
        int si = ((int)(view->time_sec / 5.0f)) % (ns > 0 ? ns : 1);
        int ai = ((int)(view->time_sec / 7.0f)) % (na > 0 ? na : 1);
        BfTitleChrome tc;
        float frame = 16.0f * u;
        float line_h = 22.0f * u;
        float gap = 8.0f * u;
        float block_h = line_h * 2.0f + gap;
        float card_bottom, quit_bottom, safe_top;
        float x = 12.0f * u, maxw = W - 24.0f * u;
        float slogan_y, ambiance_y;
        int center = 1;
        bf_title_chrome(W, H, &tc);
        card_bottom = tc.card.y + tc.card.h;
        quit_bottom = tc.quit.y + tc.quit.h;
        safe_top = card_bottom;
        if (quit_bottom > safe_top) safe_top = quit_bottom;
        safe_top += 10.0f * u;
        /* Sous la carte seulement s'il reste la place des deux lignes et du cadre. */
        if (H - frame - safe_top >= block_h) {
            slogan_y = H - frame - line_h;
            ambiance_y = slogan_y - gap - line_h;
        } else {
            /* La carte descend trop bas : les lignes passent dans la marge latérale,
               hors du bouton QUITTER et au-dessus du cadre. */
            float left_w = tc.card.x - 20.0f * u;
            float right_x = tc.card.x + tc.card.w + 10.0f * u;
            float right_w = W - right_x - 10.0f * u;
            center = 0;
            slogan_y = H - frame - line_h;
            ambiance_y = slogan_y - gap - line_h;
            if (left_w >= right_w && left_w > 80.0f * u) {
                x = 10.0f * u;
                maxw = left_w;
            } else if (right_w > 80.0f * u) {
                x = right_x;
                maxw = right_w;
            } else {
                /* Fenêtre trop étroite : on garde le bas, sous QUITTER, sans toucher le cadre. */
                center = 1;
                x = 12.0f * u;
                maxw = W - 24.0f * u;
                if (ambiance_y < quit_bottom + 6.0f * u) {
                    ambiance_y = quit_bottom + 6.0f * u;
                    slogan_y = ambiance_y + gap + line_h;
                }
                if (slogan_y + line_h > H - frame) {
                    slogan_y = H - frame - line_h;
                    ambiance_y = slogan_y - gap - line_h;
                }
            }
        }
        if (na > 0)
            text(out, cap, &nv, x, ambiance_y, 0.9f, bf_ambiance(ai),
                 0.78f, 0.82f, 0.70f, maxw, center);
        text(out, cap, &nv, x, slogan_y, 1.05f, bf_slogan(si),
             0.92f, 0.86f, 0.62f, maxw, center);
    }
    if (bf_com_vie(&g_com) > 0.0f) {
        const char *texte = bf_com_texte(&g_com);
        if (texte && texte[0]) {
            BfRect bande;
            bf_com_bande_rect(view->phase, W, H, &bande);
            quad(out, cap, &nv, bande.x, bande.y, bande.w, bande.h, 0.08f, 0.07f, 0.05f, 0.72f);
            text(out, cap, &nv, bande.x + 8.0f * u, bande.y + 4.0f * u, 1.15f, texte, 1.0f, 0.92f, 0.55f, bande.w - 16.0f * u, 0);
        }
    }
    if (g_toast_vie > 0.0f && g_toast[0]) {
        float toast_y = H - 64.0f * u;
        /* En fin de partie : y = 56u, sous le bandeau du commentateur (18u à 50u). */
        if (view->phase == BF_PHASE_OVER)
            toast_y = bf_toast_fin_y(u);
        /* Sur le titre, le pied de page occupe le bas : le toast remonte au-dessus. */
        else if (view->phase == BF_PHASE_TITLE && !bf_win_intro_active())
            toast_y = H - 16.0f * u - 22.0f * u - 8.0f * u - 22.0f * u - 10.0f * u - 26.0f * u;
        quad(out, cap, &nv, bf_toast_fin_x(W, H), toast_y, bf_toast_fin_w(W, H), BF_TOAST_FIN_H * u, 0.42f, 0.12f, 0.08f, 0.82f);
        text(out, cap, &nv, bf_toast_fin_x(W, H) + 8.0f * u, toast_y + 6.0f * u, 1.1f, g_toast,
             1.0f, 0.95f, 0.88f, bf_toast_fin_w(W, H) - 16.0f * u, 1);
    }
    if (bf_joual_actif(&g_secret))
        text(out, cap, &nv, 16.0f * u, 14.0f * u, 1.0f, "JOUAL EN FEU", 1.0f, 0.45f, 0.18f, 180.0f * u, 0);
    if (bf_win_secret_message()[0]) {
        const char *msg = bf_win_secret_message();
        quad(out, cap, &nv, W * 0.12f, H * 0.42f, W * 0.76f, 32.0f * u, 0.10f, 0.08f, 0.06f, 0.88f);
        text(out, cap, &nv, W * 0.12f, H * 0.42f + 8.0f * u, 1.05f, msg, 1.0f, 0.92f, 0.55f, W * 0.76f, 1);
    }
    /* Titre et sous-titre de fin : un seul chemin, hud_over() dans hud.c. */
    n = bf_succes_nb(&g_suc);
    if (n > 0 && (view->phase == BF_PHASE_TITLE || view->phase == BF_PHASE_OVER)) {
        snprintf(ligne, sizeof(ligne), "Succès %d/%d", n, bf_succes_count());
        text(out, cap, &nv, W - 176.0f * u, 14.0f * u, 1.0f, ligne, 0.85f, 0.82f, 0.70f, 160.0f * u, 0);
    }
    return nv;
}
