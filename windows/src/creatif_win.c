/* Pont Windows du chantier créatif : commentateur, succès, joual. */
#include "creatif_win.h"

#include <stdio.h>
#include <string.h>
#include <windows.h>

static BfCommentateur g_com;
static BfSucces g_suc;
static BfJoualSecret g_secret;
static char g_path[1024];
static char g_toast[160];
static float g_toast_vie;
static int g_phase_vue = -1;
static int g_record_depart;
static int g_ready;

/* Déclaré dans hud.c : le HUD Windows partage le même tampon de sommets. */
void bf_hud_quad(float x, float y, float w, float h, float r, float g, float b, float a);
void bf_hud_text(float x, float y, float scale, const char *s,
                 float r, float g, float b, float maxw, int center);

void bf_win_creatif_start(const char *save_dir) {
    bf_com_reset(&g_com);
    bf_succes_clear(&g_suc);
    bf_joual_reset(&g_secret);
    g_toast[0] = 0;
    g_toast_vie = 0;
    g_phase_vue = -1;
    g_record_depart = 0;
    g_path[0] = 0;
    if (save_dir && save_dir[0]) {
        snprintf(g_path, sizeof(g_path), "%s\\succes.txt", save_dir);
        bf_succes_load(g_path, &g_suc);
    }
    g_ready = 1;
}

void bf_win_creatif_save(void) {
    if (!g_ready || !g_path[0]) return;
    if (bf_succes_save(g_path, &g_suc)) bf_succes_clear_dirty(&g_suc);
}

void bf_win_creatif_stop(void) {
    bf_win_creatif_save();
    g_ready = 0;
}

static void take_toast(void) {
    int id = bf_succes_take_toast(&g_suc);
    if (id > 0) {
        snprintf(g_toast, sizeof(g_toast), "Succès : %s", bf_succes_nom(id));
        g_toast_vie = 3.2f;
    }
}

static void save_if_dirty(void) {
    if (bf_succes_dirty(&g_suc)) bf_win_creatif_save();
}

void bf_win_creatif_letter(int letter, double now_ms) {
    int actif;
    if (!g_ready) return;
    if (!((letter >= 65 && letter <= 90) || (letter >= 97 && letter <= 122))) return;
    if (!bf_joual_feed(&g_secret, letter, now_ms)) return;
    actif = bf_joual_actif(&g_secret);
    bf_com_set_joual(&g_com, actif);
    bf_com_annonce_joual(&g_com);
    if (actif) bf_succes_unlock(&g_suc, BF_SUC_JOUAL);
    take_toast();
    save_if_dirty();
}

void bf_win_creatif_event(BfGame *g, int type) {
    BfView v;
    if (!g_ready || !g) return;
    bf_view(g, &v);
    bf_com_event(&g_com, type, bf_event_a(g), v.score, v.best, v.level, v.lines);
    bf_succes_event(&g_suc, type, bf_event_a(g), v.score, v.best, v.level, v.lines);
    take_toast();
    save_if_dirty();
}

void bf_win_creatif_tick(BfGame *g, float dt, int phase) {
    BfView v;
    int joue;
    if (!g_ready || !g) return;
    bf_view(g, &v);
    if (phase == BF_PHASE_PLAY && g_phase_vue != BF_PHASE_PLAY) {
        g_record_depart = v.best;
        bf_com_session(&g_com, v.best);
        bf_succes_session(&g_suc, v.best, v.start_level);
    }
    g_phase_vue = phase;
    bf_com_tick(&g_com, dt);
    if (g_toast_vie > 0.0f) {
        g_toast_vie -= dt;
        if (g_toast_vie < 0.0f) {
            g_toast_vie = 0.0f;
            g_toast[0] = 0;
        }
    }
    joue = phase == BF_PHASE_PLAY ? 1 : 0;
    bf_com_pulse(&g_com, bf_stack_high(g), v.score, v.best, joue);
    bf_succes_pulse(&g_suc, bf_stack_high(g), v.score, v.best, v.level, v.lines, joue);
    take_toast();
    save_if_dirty();
}

void bf_win_creatif_overlay(const BfView *view, float W, float H) {
    float u;
    int n;
    char line[96];
    if (!g_ready || !view) return;
    u = bf_ui_unit(W, H);
    if (u < 0.7f) u = 0.7f;
    if (view->phase == BF_PHASE_TITLE) {
        int i = ((int)(view->time_sec / 5.0f)) % (bf_slogan_count() > 0 ? bf_slogan_count() : 1);
        bf_hud_text(12.0f * u, H - 28.0f * u, 1.05f, bf_slogan(i),
                    0.92f, 0.86f, 0.62f, W - 24.0f * u, 1);
    }
    if (bf_com_vie(&g_com) > 0.0f) {
        const char *texte = bf_com_texte(&g_com);
        if (texte && texte[0]) {
            bf_hud_quad(16.0f * u, 18.0f * u, W - 32.0f * u, 28.0f * u, 0.08f, 0.07f, 0.05f, 0.72f);
            bf_hud_text(16.0f * u + 8.0f * u, 18.0f * u + 7.0f * u, 1.1f, texte,
                        1.0f, 0.92f, 0.55f, W - 48.0f * u, 0);
        }
    }
    if (g_toast_vie > 0.0f && g_toast[0]) {
        bf_hud_quad(W * 0.18f, H - 64.0f * u, W * 0.64f, 26.0f * u, 0.42f, 0.12f, 0.08f, 0.82f);
        bf_hud_text(W * 0.18f, H - 64.0f * u + 6.0f * u, 1.1f, g_toast,
                    1.0f, 0.95f, 0.88f, W * 0.64f, 1);
    }
    if (bf_joual_actif(&g_secret))
        bf_hud_text(16.0f * u, H - 22.0f * u, 1.0f, "JOUAL EN FEU",
                    1.0f, 0.45f, 0.18f, 180.0f * u, 0);
    if (view->phase == BF_PHASE_OVER) {
        int bat = (g_record_depart > 0 && view->score > g_record_depart) ? 1 : 0;
        bf_hud_text(W * 0.5f, 52.0f * u, 1.25f,
                    bf_over_titre(view->score, view->level, view->lines, view->best, bat),
                    1.0f, 0.9f, 0.55f, W - 40.0f * u, 1);
        bf_hud_text(W * 0.5f, 70.0f * u, 1.05f,
                    bf_over_sous_titre(view->score, view->level, view->lines, bat),
                    0.9f, 0.86f, 0.78f, W - 40.0f * u, 1);
    }
    n = bf_succes_nb(&g_suc);
    if (n > 0 && (view->phase == BF_PHASE_TITLE || view->phase == BF_PHASE_OVER)) {
        snprintf(line, sizeof(line), "Succès %d/%d", n, bf_succes_count());
        bf_hud_text(W - 176.0f * u, H - 22.0f * u, 1.0f, line,
                    0.85f, 0.82f, 0.70f, 160.0f * u, 0);
    }
}
