/* Jeux secrets jouables dans Bloc-Fugeur 3D, et lanceurs autonomes. */
#include "arcade.h"
#include "audio_linux.h"
#include "font_linux.h"
#include "gl_linux.h"
#include "hud.h"
#include "paths_linux.h"

#include "gilligan.h"
#include "pg_nibbles.h"
#include "pong3d.h"

#include <SDL.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct BfArcade {
    int mode;
    int standalone;
    PgGame *pong;
    PgNibbles nib;
    TgGame gill;
    int gill_level;
    float gill_acc;
    unsigned pong_keys;
    int menu_sel;
    BfHudVert hud[24000];
};

static void hud_quad(BfHudVert *out, int *n, int cap,
                     float x, float y, float w, float h,
                     float r, float g, float b, float a) {
    BfHudVert v[6];
    int i;
    if (*n + 6 > cap || w <= 0 || h <= 0) return;
    v[0] = (BfHudVert){x, y, -1, 0, r, g, b, a};
    v[1] = (BfHudVert){x + w, y, -1, 0, r, g, b, a};
    v[2] = (BfHudVert){x + w, y + h, -1, 0, r, g, b, a};
    v[3] = (BfHudVert){x, y, -1, 0, r, g, b, a};
    v[4] = (BfHudVert){x + w, y + h, -1, 0, r, g, b, a};
    v[5] = (BfHudVert){x, y + h, -1, 0, r, g, b, a};
    for (i = 0; i < 6; i++) out[(*n)++] = v[i];
}

static void hud_text(BfHudVert *out, int *n, int cap, float x, float y, float scale, const char *s,
                     float r, float g, float b) {
    const char *p = s ? s : "";
    float cx = x;
    uint8_t rows[8];
    if (scale < 0.7f) scale = 0.7f;
    while (*p) {
        uint32_t cp = bf_utf8_next(&p);
        int row, col;
        if (!cp) break;
        if (bf_linux_font_ready()) {
            float xoff, yoff, gw, gh, adv, u0, v0, u1, v1;
            if (bf_linux_font_glyph(cp, scale, &xoff, &yoff, &gw, &gh, &adv, &u0, &v0, &u1, &v1) &&
                gw > 0.2f && *n + 6 <= cap) {
                float px = cx + xoff, py = y + bf_linux_font_ascent(scale) + yoff;
                out[(*n)++] = (BfHudVert){px, py, u0, v0, r, g, b, 1};
                out[(*n)++] = (BfHudVert){px + gw, py, u1, v0, r, g, b, 1};
                out[(*n)++] = (BfHudVert){px + gw, py + gh, u1, v1, r, g, b, 1};
                out[(*n)++] = (BfHudVert){px, py, u0, v0, r, g, b, 1};
                out[(*n)++] = (BfHudVert){px + gw, py + gh, u1, v1, r, g, b, 1};
                out[(*n)++] = (BfHudVert){px, py + gh, u0, v1, r, g, b, 1};
            }
            bf_linux_font_glyph(cp, scale, NULL, NULL, NULL, NULL, &adv, NULL, NULL, NULL, NULL);
            cx += adv > 0 ? adv : 8.0f * scale;
        } else if (bf_glyph_rows(cp, rows)) {
            for (row = 0; row < 8; row++)
                for (col = 0; col < 8; col++)
                    if (rows[row] & (uint8_t)(1u << col))
                        hud_quad(out, n, cap, cx + col * scale, y + row * scale, scale, scale, r, g, b, 1);
            cx += 9.0f * scale;
        }
    }
}

static void camera_look(float vp[16], float ex, float ey, float ez,
                        float tx, float ty, float tz, float aspect) {
    float view[16], proj[16];
    float eye[3] = {ex, ey, ez}, target[3] = {tx, ty, tz}, up[3] = {0, 1, 0};
    bf_mat4_perspective(proj, 42.0f, aspect, 0.12f, 180.0f);
    bf_mat4_look_at(view, eye, target, up);
    bf_mat4_mul(vp, proj, view);
}

BfArcade *bf_arcade_create(void) {
    BfArcade *a = (BfArcade *)calloc(1, sizeof(*a));
    return a;
}

void bf_arcade_destroy(BfArcade *a) {
    if (!a) return;
    if (a->pong) pg_game_destroy(a->pong);
    free(a);
}

void bf_arcade_open_menu(BfArcade *a) {
    if (!a) return;
    a->mode = BF_ARCADE_MENU;
    a->menu_sel = 0;
}

void bf_arcade_start(BfArcade *a, int game, unsigned seed) {
    if (!a) return;
    if (seed == 0) seed = 1;
    if (game == BF_ARCADE_PONG) {
        if (a->pong) pg_game_destroy(a->pong);
        a->pong = pg_game_create(seed);
        if (a->pong) {
            pg_scene_init(a->pong);
            pg_debug_begin_play(a->pong);
        }
        a->mode = BF_ARCADE_PONG;
    } else if (game == BF_ARCADE_NIBBLES) {
        pg_nibbles_start(&a->nib, seed);
        a->mode = BF_ARCADE_NIBBLES;
    } else if (game == BF_ARCADE_GILLIGAN) {
        tg_init(&a->gill, seed, 0);
        a->gill_level = 0;
        a->mode = BF_ARCADE_GILLIGAN;
    }
}

int bf_arcade_mode(const BfArcade *a) { return a ? a->mode : BF_ARCADE_NONE; }

static unsigned pong_keys_from_bf(unsigned keys) {
    unsigned k = 0;
    if (keys & BF_KEY_LEFT) k |= PG_KEY_P1_LEFT;
    if (keys & BF_KEY_RIGHT) k |= PG_KEY_P1_RIGHT;
    if (keys & BF_KEY_UP) k |= PG_KEY_P1_UP;
    if (keys & BF_KEY_SOFT) k |= PG_KEY_P1_DOWN;
    if (keys & BF_KEY_PAUSE) k |= PG_KEY_PAUSE;
    if (keys & BF_KEY_BACK) k |= PG_KEY_BACK;
    if (keys & BF_KEY_OK) k |= PG_KEY_OK;
    if (keys) k |= PG_KEY_ANY;
    return k;
}

int bf_arcade_tick(BfArcade *a, unsigned keys, int click_x, int click_y, int clicked,
                   int mouse_x, int mouse_y, float dt, int width, int height) {
    (void)mouse_x;
    (void)mouse_y;
    if (!a || a->mode == BF_ARCADE_NONE) return 0;
    if (a->mode == BF_ARCADE_MENU) {
        if (keys & BF_KEY_UP) a->menu_sel = (a->menu_sel + 2) % 3;
        if (keys & BF_KEY_SOFT) a->menu_sel = (a->menu_sel + 1) % 3;
        if (clicked) {
            float y0 = height * 0.38f;
            int i;
            for (i = 0; i < 3; i++) {
                float y = y0 + i * 56.0f;
                if (click_x > width * 0.28f && click_x < width * 0.72f &&
                    click_y > y && click_y < y + 46.0f) {
                    bf_arcade_start(a, BF_ARCADE_PONG + i, (unsigned)SDL_GetTicks() | 1u);
                    return 1;
                }
            }
        }
        if (keys & BF_KEY_OK) {
            bf_arcade_start(a, BF_ARCADE_PONG + a->menu_sel, (unsigned)SDL_GetTicks() | 1u);
            return 1;
        }
        if ((keys & BF_KEY_BACK) && !a->standalone) {
            a->mode = BF_ARCADE_NONE;
            return 0;
        }
        return 1;
    }
    if ((keys & BF_KEY_BACK) && !a->standalone) {
        if (a->pong) {
            pg_game_destroy(a->pong);
            a->pong = NULL;
        }
        a->mode = BF_ARCADE_MENU;
        return 1;
    }
    if (a->mode == BF_ARCADE_PONG && a->pong) {
        pg_game_tick(a->pong, pong_keys_from_bf(keys), (int)(dt * 1000.0f));
    } else if (a->mode == BF_ARCADE_NIBBLES) {
        if (keys & BF_KEY_RIGHT) pg_nibbles_set_dir(&a->nib, PG_NIB_DIR_RIGHT);
        if (keys & BF_KEY_LEFT) pg_nibbles_set_dir(&a->nib, PG_NIB_DIR_LEFT);
        if (keys & BF_KEY_SOFT) pg_nibbles_set_dir(&a->nib, PG_NIB_DIR_DOWN);
        if (keys & BF_KEY_UP) pg_nibbles_set_dir(&a->nib, PG_NIB_DIR_UP);
        if (keys & BF_KEY_OK) pg_nibbles_action(&a->nib);
        pg_nibbles_tick(&a->nib, dt);
    } else if (a->mode == BF_ARCADE_GILLIGAN) {
        unsigned gk = 0;
        if (keys & BF_KEY_LEFT) gk |= TG_K_LEFT;
        if (keys & BF_KEY_RIGHT) gk |= TG_K_RIGHT;
        if (keys & BF_KEY_SOFT) gk |= TG_K_SOFT;
        if (keys & BF_KEY_ROT_CW) gk |= TG_K_CW;
        if (keys & BF_KEY_ROT_CCW) gk |= TG_K_CCW;
        if (keys & BF_KEY_HARD) gk |= TG_K_FAST;
        tg_tick(&a->gill, gk, dt * 1000.0);
        if (a->gill.over && (keys & BF_KEY_OK))
            tg_init(&a->gill, (unsigned)SDL_GetTicks() | 1u, a->gill_level);
    }
    return 1;
}

static void draw_menu(BfArcade *a, BfLinuxRenderer *r) {
    int n = 0, W = bf_linux_renderer_width(r), H = bf_linux_renderer_height(r);
    const char *labels[3] = {"Pong 3D", "Nibbles 3D", "Tetris Gilligan"};
    int i;
    float vp[16], eye[3] = {0, 4, 14};
    camera_look(vp, 0, 6, 16, 0, 2, 0, (float)W / (float)H);
    bf_linux_draw_set_camera(r, vp, eye, 0);
    bf_linux_draw_begin(r, 0.05f, 0.04f, 0.08f);
    hud_quad(a->hud, &n, 24000, 0, 0, (float)W, (float)H, 0.04f, 0.03f, 0.07f, 0.55f);
    hud_text(a->hud, &n, 24000, W * 0.5f - 90, H * 0.22f, 2.0f, "SALLE SECRETE", 1.0f, 0.86f, 0.28f);
    for (i = 0; i < 3; i++) {
        float y = H * 0.38f + i * 56.0f;
        float sel = (i == a->menu_sel) ? 1.0f : 0.0f;
        hud_quad(a->hud, &n, 24000, W * 0.28f, y, W * 0.44f, 46.0f,
                 0.12f + sel * 0.18f, 0.14f + sel * 0.12f, 0.20f, 0.92f);
        hud_text(a->hud, &n, 24000, W * 0.32f, y + 12.0f, 1.5f, labels[i], 0.95f, 0.95f, 0.97f);
    }
    hud_text(a->hud, &n, 24000, W * 0.28f, H * 0.78f, 1.1f,
             a->standalone ? "Entree : jouer" : "Echap : retour a Bloc-Fugeur 3D",
             0.75f, 0.78f, 0.82f);
    bf_linux_draw_hud_quads(r, a->hud, n);
    bf_linux_draw_end(r);
}

static void draw_pong(BfArcade *a, BfLinuxRenderer *r) {
    PgView v;
    PgSceneBox sb[64];
    int i, ns, n = 0, W = bf_linux_renderer_width(r), H = bf_linux_renderer_height(r);
    float vp[16], eye[3], target[3], up[3], fov, view[16], proj[16], m[16];
    char line[96];
    if (!a->pong) return;
    pg_view(a->pong, &v);
    pg_scene_camera(a->pong, eye, target, up, &fov);
    pg_mat4_perspective(proj, fov, (float)W / (float)H, 0.1f, 400.0f);
    pg_mat4_look_at(view, eye, target, up);
    pg_mat4_mul(vp, proj, view);
    bf_linux_draw_set_camera(r, vp, eye, 0);
    bf_linux_draw_begin(r, 0.03f, 0.04f, 0.08f);
    ns = pg_scene_boxes(a->pong, sb, 64);
    for (i = 0; i < ns; i++) {
        bf_mat4_trs(m, sb[i].pos[0], sb[i].pos[1], sb[i].pos[2], 0, 0, 0,
                    sb[i].size[0], sb[i].size[1], sb[i].size[2]);
        bf_linux_draw_cube(r, m, sb[i].rgba[0], sb[i].rgba[1], sb[i].rgba[2], sb[i].rgba[3],
                           sb[i].glow > 0.1f, sb[i].rgba[3] < 0.99f);
    }
    bf_mat4_trs(m, v.paddle_l[0], v.paddle_l[1], v.paddle_l[2], 0, 0, 0,
                v.paddle_size[0], v.paddle_size[1], v.paddle_size[2]);
    bf_linux_draw_cube(r, m, 0.95f, 0.35f, 0.55f, 1, 0, 0);
    bf_mat4_trs(m, v.paddle_r[0], v.paddle_r[1], v.paddle_r[2], 0, 0, 0,
                v.paddle_size[0], v.paddle_size[1], v.paddle_size[2]);
    bf_linux_draw_cube(r, m, 0.30f, 0.85f, 0.55f, 1, 0, 0);
    bf_mat4_trs(m, v.ball[0], v.ball[1], v.ball[2], v.ball_roll, 0, 0,
                v.ball_radius * 2, v.ball_radius * 2, v.ball_radius * 2);
    bf_linux_draw_cube(r, m, 1.0f, 0.92f, 0.35f, 1, 1, 0);
    snprintf(line, sizeof(line), "%s  %d  -  %d  %s",
             v.name_l ? v.name_l : "G", v.score_l, v.score_r, v.name_r ? v.name_r : "D");
    hud_text(a->hud, &n, 24000, 24, 18, 1.6f, "PONG 3D", 0.55f, 0.90f, 1.0f);
    hud_text(a->hud, &n, 24000, 24, 48, 1.3f, line, 0.95f, 0.95f, 0.97f);
    if (v.phase == PG_PHASE_PAUSE)
        hud_text(a->hud, &n, 24000, W * 0.5f - 40, H * 0.45f, 2.0f, "PAUSE", 1, 0.85f, 0.3f);
    if (v.phase == PG_PHASE_OVER && v.result_text)
        hud_text(a->hud, &n, 24000, 24, 80, 1.3f, v.result_text, 1, 0.8f, 0.3f);
    bf_linux_draw_hud_quads(r, a->hud, n);
    bf_linux_draw_end(r);
}

static void draw_nibbles(BfArcade *a, BfLinuxRenderer *r) {
    int x, y, i, n = 0, W = bf_linux_renderer_width(r), H = bf_linux_renderer_height(r);
    float vp[16], eye[3] = {0, 28, 22}, m[16];
    char line[80];
    camera_look(vp, 0, 26, 20, 0, 0, 0, (float)W / (float)H);
    bf_linux_draw_set_camera(r, vp, eye, 0);
    bf_linux_draw_begin(r, 0.04f, 0.07f, 0.06f);
    for (y = 0; y < PG_NIBBLES_H; y++) {
        for (x = 0; x < PG_NIBBLES_W; x++) {
            float px = (x - PG_NIBBLES_W * 0.5f) * 0.85f;
            float pz = (y - PG_NIBBLES_H * 0.5f) * 0.85f;
            if (pg_nibbles_wall_at(a->nib.level, x, y)) {
                bf_mat4_trs(m, px, 0.35f, pz, 0, 0, 0, 0.80f, 0.70f, 0.80f);
                bf_linux_draw_cube(r, m, 0.18f, 0.42f, 0.55f, 1, 0, 0);
            } else {
                bf_mat4_trs(m, px, -0.08f, pz, 0, 0, 0, 0.82f, 0.08f, 0.82f);
                bf_linux_draw_cube(r, m, 0.10f, 0.16f, 0.14f, 1, 1, 0);
            }
        }
    }
    for (i = 0; i < a->nib.len; i++) {
        float px = (a->nib.sx[i] - PG_NIBBLES_W * 0.5f) * 0.85f;
        float pz = (a->nib.sy[i] - PG_NIBBLES_H * 0.5f) * 0.85f;
        float g = i == 0 ? 0.95f : 0.45f + 0.4f * (1.0f - (float)i / (float)(a->nib.len + 1));
        bf_mat4_trs(m, px, 0.45f, pz, 0, 0, 0, 0.72f, 0.72f, 0.72f);
        bf_linux_draw_cube(r, m, 0.35f, g, 0.28f, 1, 0, 0);
    }
    {
        float px = (a->nib.bat_x - PG_NIBBLES_W * 0.5f) * 0.85f;
        float pz = (a->nib.bat_y - PG_NIBBLES_H * 0.5f) * 0.85f;
        float wing = 0.35f + 0.25f * sinf(a->nib.bat_wing_phase);
        bf_mat4_trs(m, px, 0.7f, pz, 0, a->nib.time_sec, 0, 0.45f, 0.35f, 0.45f);
        bf_linux_draw_cube(r, m, 0.55f, 0.22f, 0.70f, 1, 0, 0);
        bf_mat4_trs(m, px - 0.45f, 0.7f, pz, 0, 0, wing, 0.55f, 0.08f, 0.28f);
        bf_linux_draw_cube(r, m, 0.40f, 0.16f, 0.55f, 1, 0, 0);
        bf_mat4_trs(m, px + 0.45f, 0.7f, pz, 0, 0, -wing, 0.55f, 0.08f, 0.28f);
        bf_linux_draw_cube(r, m, 0.40f, 0.16f, 0.55f, 1, 0, 0);
    }
    snprintf(line, sizeof(line), "NIVEAU %d   VIES %d   SCORE %d", a->nib.level, a->nib.lives, a->nib.score);
    hud_text(a->hud, &n, 24000, 24, 18, 1.6f, "NIBBLES 3D", 0.55f, 0.95f, 0.55f);
    hud_text(a->hud, &n, 24000, 24, 48, 1.2f, line, 0.95f, 0.95f, 0.97f);
    if (a->nib.phase == PG_NIB_INTRO)
        hud_text(a->hud, &n, 24000, 24, 78, 1.2f, "OZZY PREND LE SERPENT  -  ENTREE", 1, 0.8f, 0.4f);
    if (a->nib.phase == PG_NIB_GAME_OVER)
        hud_text(a->hud, &n, 24000, 24, 78, 1.3f, "FIN  -  ENTREE POUR REJOUER", 1, 0.45f, 0.35f);
    bf_linux_draw_hud_quads(r, a->hud, n);
    bf_linux_draw_end(r);
}

static void gill_rgb(int piece, float rgb[3]) {
    static const float pal[9][3] = {
        {0.2f, 0.2f, 0.2f},
        {0.95f, 0.35f, 0.25f},
        {0.95f, 0.75f, 0.20f},
        {0.35f, 0.80f, 0.40f},
        {0.30f, 0.55f, 0.95f},
        {0.75f, 0.40f, 0.90f},
        {0.95f, 0.55f, 0.20f},
        {0.40f, 0.85f, 0.85f},
        {0.55f, 0.90f, 0.35f}
    };
    int i = piece;
    if (i < 0 || i > 8) i = 0;
    rgb[0] = pal[i][0];
    rgb[1] = pal[i][1];
    rgb[2] = pal[i][2];
}

static void draw_gilligan(BfArcade *a, BfLinuxRenderer *r) {
    int x, y, i, n = 0, W = bf_linux_renderer_width(r), H = bf_linux_renderer_height(r);
    float vp[16], eye[3] = {0, 12, 22}, m[16], rgb[3];
    int cells[8];
    char line[80];
    /* Cadrer tout le puits : y = 0 au plancher, pièce d'apparition vers y = 20. */
    camera_look(vp, 0, 12.5f, 34.0f, 0, 10.5f, 0, (float)W / (float)H);
    bf_linux_draw_set_camera(r, vp, eye, 0);
    bf_linux_draw_begin(r, 0.10f, 0.18f, 0.28f);
    bf_mat4_trs(m, 0, -0.6f, 0, 0, 0, 0, 16.0f, 0.4f, 8.0f);
    bf_linux_draw_cube(r, m, 0.86f, 0.74f, 0.42f, 1, 0, 0);
    bf_mat4_trs(m, 0, 10.5f, -1.2f, 0, 0, 0, 12.4f, 23.0f, 0.3f);
    bf_linux_draw_cube(r, m, 0.08f, 0.16f, 0.28f, 1, 1, 0);
    bf_mat4_trs(m, -6.3f, 10.5f, 0, 0, 0, 0, 0.45f, 23.0f, 1.3f);
    bf_linux_draw_cube(r, m, 0.12f, 0.22f, 0.34f, 1, 1, 0);
    bf_mat4_trs(m, 6.3f, 10.5f, 0, 0, 0, 0, 0.45f, 23.0f, 1.3f);
    bf_linux_draw_cube(r, m, 0.12f, 0.22f, 0.34f, 1, 1, 0);
    for (y = 0; y < TG_VISIBLE; y++) {
        for (x = 0; x < TG_W; x++) {
            int piece = tg_cell(&a->gill, x, y);
            if (!piece) continue;
            gill_rgb(piece, rgb);
            bf_mat4_trs(m, (x - 4.5f) * 1.05f, y * 1.05f + 0.5f, 0, 0, 0, 0, 1, 1, 1);
            bf_linux_draw_cube(r, m, rgb[0], rgb[1], rgb[2], 1, piece == TG_JELLO, 0);
        }
    }
    if (tg_active_cells(&a->gill, cells) == 4) {
        gill_rgb(a->gill.jello ? TG_JELLO : a->gill.piece, rgb);
        for (i = 0; i < 4; i++) {
            bf_mat4_trs(m, (cells[i * 2] - 4.5f) * 1.05f, cells[i * 2 + 1] * 1.05f + 0.5f, 0,
                        0, 0, 0, 1, 1, 1);
            bf_linux_draw_cube(r, m, rgb[0], rgb[1], rgb[2], 1, 0, 0);
        }
    }
    snprintf(line, sizeof(line), "SCORE %d   LIGNES %d   NIVEAU %d",
             a->gill.score, a->gill.lines, a->gill.level);
    hud_text(a->hud, &n, 24000, 24, 18, 1.6f, "TETRIS GILLIGAN", 1.0f, 0.86f, 0.35f);
    hud_text(a->hud, &n, 24000, 24, 48, 1.2f, line, 0.95f, 0.95f, 0.97f);
    if (a->gill.over)
        hud_text(a->hud, &n, 24000, 24, 78, 1.3f, "FIN  -  ENTREE POUR REJOUER", 1, 0.45f, 0.35f);
    bf_linux_draw_hud_quads(r, a->hud, n);
    bf_linux_draw_end(r);
}

void bf_arcade_draw(BfArcade *a, BfLinuxRenderer *r) {
    if (!a || !r) return;
    if (a->mode == BF_ARCADE_MENU) draw_menu(a, r);
    else if (a->mode == BF_ARCADE_PONG) draw_pong(a, r);
    else if (a->mode == BF_ARCADE_NIBBLES) draw_nibbles(a, r);
    else if (a->mode == BF_ARCADE_GILLIGAN) draw_gilligan(a, r);
}

void bf_arcade_audio(BfArcade *a, int silent) {
    float buf[2048];
    int have;
    if (!a) return;
    if (a->mode == BF_ARCADE_PONG && a->pong) {
        have = pg_audio_queued(a->pong);
        if (have < 4096) pg_audio_render(a->pong, 48000, 4096 - have);
        if (silent) {
            while (pg_audio_queued(a->pong) > 1024) pg_audio_read(a->pong, buf, 1024);
            bf_linux_audio_silence();
            return;
        }
        while (pg_audio_queued(a->pong) >= 1024) {
            pg_audio_read(a->pong, buf, 1024);
            bf_linux_audio_pump_raw(buf, 1024);
        }
        return;
    }
    /* Nibbles et Gilligan : petite nappe procédurale pour garder un retour sonore. */
    if (!silent && (a->mode == BF_ARCADE_NIBBLES || a->mode == BF_ARCADE_GILLIGAN)) {
        int i;
        float t = a->mode == BF_ARCADE_NIBBLES ? a->nib.time_sec : (float)a->gill.lines;
        for (i = 0; i < 1024; i++) {
            float s = 0.04f * sinf((t + i / 48000.0f) * 220.0f * 6.2831853f);
            buf[i * 2] = s;
            buf[i * 2 + 1] = s;
        }
        bf_linux_audio_pump_raw(buf, 1024);
    }
}

int bf_arcade_run_standalone(int game, int argc, char **argv) {
    SDL_Window *win;
    SDL_GLContext ctx;
    BfLinuxRenderer *ren = NULL;
    BfArcade *arc;
    int running = 1, w = 1280, h = 800;
    Uint64 prev;
    const char *title = "Krackhead Productions";
    int shot = 0;
    const char *shot_path = NULL;
    int i;
    for (i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--shot") && i + 1 < argc) {
            shot = 1;
            shot_path = argv[++i];
        }
    }
    if (game == BF_ARCADE_PONG) title = "Pong 3D";
    else if (game == BF_ARCADE_NIBBLES) title = "Nibbles 3D";
    else if (game == BF_ARCADE_GILLIGAN) title = "Tetris Gilligan";
    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO | SDL_INIT_GAMECONTROLLER | SDL_INIT_TIMER) != 0) {
        fprintf(stderr, "SDL : %s\n", SDL_GetError());
        return 1;
    }
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, 3);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, 3);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK, SDL_GL_CONTEXT_PROFILE_CORE);
    SDL_GL_SetAttribute(SDL_GL_DOUBLEBUFFER, 1);
    SDL_GL_SetAttribute(SDL_GL_DEPTH_SIZE, 24);
    win = SDL_CreateWindow(title, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, w, h,
                           SDL_WINDOW_OPENGL | SDL_WINDOW_RESIZABLE | SDL_WINDOW_ALLOW_HIGHDPI);
    if (!win) return 1;
    ctx = SDL_GL_CreateContext(win);
    if (!ctx || !bf_gl_load()) return 1;
    SDL_GL_SetSwapInterval(1);
    SDL_GL_GetDrawableSize(win, &w, &h);
    if (!bf_linux_renderer_create(&ren, w, h)) return 1;
    if (bf_linux_font_init())
        bf_linux_renderer_set_font(ren, bf_linux_font_atlas_rgba(),
                                   bf_linux_font_atlas_w(), bf_linux_font_atlas_h());
    bf_linux_audio_start();
    arc = bf_arcade_create();
    arc->standalone = 1;
    bf_arcade_start(arc, game, (unsigned)SDL_GetTicks() | 1u);
    prev = SDL_GetPerformanceCounter();
    while (running) {
        SDL_Event e;
        unsigned keys = 0;
        int clicked = 0, cx = 0, cy = 0, mx = 0, my = 0;
        Uint64 now = SDL_GetPerformanceCounter();
        float dt = (float)((now - prev) / (double)SDL_GetPerformanceFrequency());
        const Uint8 *ks;
        prev = now;
        if (dt > 0.05f) dt = 0.05f;
        while (SDL_PollEvent(&e)) {
            if (e.type == SDL_QUIT) running = 0;
            if (e.type == SDL_WINDOWEVENT && e.window.event == SDL_WINDOWEVENT_SIZE_CHANGED) {
                SDL_GL_GetDrawableSize(win, &w, &h);
                bf_linux_renderer_resize(ren, w, h);
            }
            if (e.type == SDL_MOUSEBUTTONDOWN && e.button.button == SDL_BUTTON_LEFT) {
                clicked = 1;
                cx = e.button.x;
                cy = e.button.y;
            }
        }
        SDL_GetMouseState(&mx, &my);
        ks = SDL_GetKeyboardState(NULL);
        if (ks[SDL_SCANCODE_LEFT] || ks[SDL_SCANCODE_A]) keys |= BF_KEY_LEFT;
        if (ks[SDL_SCANCODE_RIGHT] || ks[SDL_SCANCODE_D]) keys |= BF_KEY_RIGHT;
        if (ks[SDL_SCANCODE_DOWN] || ks[SDL_SCANCODE_S]) keys |= BF_KEY_SOFT;
        if (ks[SDL_SCANCODE_UP] || ks[SDL_SCANCODE_W]) keys |= BF_KEY_UP | BF_KEY_ROT_CW;
        if (ks[SDL_SCANCODE_Z]) keys |= BF_KEY_ROT_CCW;
        if (ks[SDL_SCANCODE_SPACE]) keys |= BF_KEY_HARD | BF_KEY_OK;
        if (ks[SDL_SCANCODE_RETURN]) keys |= BF_KEY_OK;
        if (ks[SDL_SCANCODE_P]) keys |= BF_KEY_PAUSE;
        if (ks[SDL_SCANCODE_ESCAPE]) {
            if (arc->standalone) running = 0;
            keys |= BF_KEY_BACK;
        }
        bf_arcade_tick(arc, keys, cx, cy, clicked, mx, my, dt, w, h);
        bf_arcade_audio(arc, 0);
        bf_arcade_draw(arc, ren);
        if (shot && shot_path) {
            bf_linux_renderer_screenshot(ren, shot_path);
            running = 0;
        }
        SDL_GL_SwapWindow(win);
    }
    bf_arcade_destroy(arc);
    bf_linux_audio_stop();
    bf_linux_font_shutdown();
    bf_linux_renderer_destroy(ren);
    SDL_GL_DeleteContext(ctx);
    SDL_DestroyWindow(win);
    SDL_Quit();
    return 0;
}
