/* HUD et écrans Linux : mise en page du cœur (chrome + hits).
   Texte : Liberation Sans si l'atlas est prêt, sinon police bitmap du cœur. */
#include "hud.h"
#include "font_linux.h"
#include "creatif_linux.h"
#include "bf_creatif.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

#include "bf_creatif.h"
#include "bf_succes.h"
#include "paths_linux.h"

#define HUD_QUAD_CAP 8192

static int g_nv;
static int g_cap;
static BfHudVert *g_out;

static void emit(float x, float y, float u, float v, float r, float g, float b, float a) {
    BfHudVert *p;
    if (g_nv >= g_cap) return;
    p = &g_out[g_nv++];
    p->x = x;
    p->y = y;
    p->u = u;
    p->v = v;
    p->r = r;
    p->g = g;
    p->b = b;
    p->a = a;
}

static void quad(float x, float y, float w, float h, float r, float g, float b, float a) {
    if (w <= 0.0f || h <= 0.0f || a <= 0.0f) return;
    /* u < 0 : aplat, pas d'échantillon de police. */
    emit(x, y, -1, 0, r, g, b, a);
    emit(x + w, y, -1, 0, r, g, b, a);
    emit(x + w, y + h, -1, 0, r, g, b, a);
    emit(x, y, -1, 0, r, g, b, a);
    emit(x + w, y + h, -1, 0, r, g, b, a);
    emit(x, y + h, -1, 0, r, g, b, a);
}

static void frame_rect(float x, float y, float w, float h, float t,
                       float r, float g, float b, float a) {
    quad(x, y, w, t, r, g, b, a);
    quad(x, y + h - t, w, t, r, g, b, a);
    quad(x, y, t, h, r, g, b, a);
    quad(x + w - t, y, t, h, r, g, b, a);
}

/* Police du cœur : 8 rangées, bit 0 = gauche. Avance 9 px à l'échelle 1. */
static float glyph_advance(float scale) { return 9.0f * scale; }

static float text_width(const char *s, float scale) {
    float w = 0.0f;
    const char *p = s ? s : "";
    if (bf_linux_font_ready()) return bf_linux_font_width(s, scale);
    while (*p) {
        uint32_t cp = bf_utf8_next(&p);
        if (!cp) break;
        w += glyph_advance(scale);
    }
    return w;
}

static void draw_text(float x, float y, float scale, const char *s,
                      float r, float g, float b, float maxw, int center) {
    const char *p;
    float tw, cx, px, py, cell, baseline;
    uint8_t rows[8];
    int row, col;
    if (!s) s = "";
    if (scale < 0.6f) scale = 0.6f;
    tw = text_width(s, scale);
    if (maxw > 4.0f && tw > maxw && tw > 1.0f) {
        scale *= maxw / tw;
        if (scale < 0.55f) scale = 0.55f;
        tw = text_width(s, scale);
    }
    cx = x;
    if (center && maxw > 1.0f) cx = x + (maxw - tw) * 0.5f;
    p = s;
    if (bf_linux_font_ready()) {
        baseline = y + bf_linux_font_ascent(scale);
        while (*p) {
            uint32_t cp = bf_utf8_next(&p);
            float xoff, yoff, gw, gh, adv, u0, v0, u1, v1;
            if (!cp) break;
            if (bf_linux_font_glyph(cp, scale, &xoff, &yoff, &gw, &gh, &adv, &u0, &v0, &u1, &v1) &&
                gw > 0.2f && gh > 0.2f) {
                px = cx + xoff;
                py = baseline + yoff;
                emit(px, py, u0, v0, r, g, b, 1.0f);
                emit(px + gw, py, u1, v0, r, g, b, 1.0f);
                emit(px + gw, py + gh, u1, v1, r, g, b, 1.0f);
                emit(px, py, u0, v0, r, g, b, 1.0f);
                emit(px + gw, py + gh, u1, v1, r, g, b, 1.0f);
                emit(px, py + gh, u0, v1, r, g, b, 1.0f);
            } else {
                float adv2 = 0.0f;
                bf_linux_font_glyph(cp, scale, NULL, NULL, NULL, NULL, &adv2, NULL, NULL, NULL, NULL);
                cx += adv2;
                continue;
            }
            {
                float adv2 = 0.0f;
                bf_linux_font_glyph(cp, scale, NULL, NULL, NULL, NULL, &adv2, NULL, NULL, NULL, NULL);
                cx += adv2;
            }
        }
        return;
    }
    cell = scale;
    while (*p) {
        uint32_t cp = bf_utf8_next(&p);
        if (!cp) break;
        if (bf_glyph_rows(cp, rows)) {
            for (row = 0; row < 8; row++) {
                for (col = 0; col < 8; col++) {
                    if (rows[row] & (uint8_t)(1u << col)) {
                        px = cx + (float)col * cell;
                        py = y + (float)row * cell;
                        quad(px, py, cell, cell, r, g, b, 1.0f);
                    }
                }
            }
        }
        cx += glyph_advance(scale);
    }
}

static void draw_portrait(float x, float y, float w, float h, int who, int expr, float t) {
    BfFaceMood mood;
    uint32_t px[BF_PORTRAIT_W * BF_PORTRAIT_H];
    int ix, iy;
    float cw, ch;
    if (w < 4.0f || h < 4.0f || who <= 0) return;
    bf_face_mood_make(who, expr, t, 0.48f, &mood);
    if (!bf_portrait_pixels(&mood, 0, px, BF_PORTRAIT_H)) return;
    cw = w / (float)BF_PORTRAIT_W;
    ch = h / (float)BF_PORTRAIT_H;
    for (iy = 0; iy < BF_PORTRAIT_H; iy++) {
        for (ix = 0; ix < BF_PORTRAIT_W; ix++) {
            uint32_t c = px[iy * BF_PORTRAIT_W + ix];
            float cr, cg, cb;
            if ((c >> 24) == 0) continue;
            cr = (float)((c >> 16) & 255) / 255.0f;
            cg = (float)((c >> 8) & 255) / 255.0f;
            cb = (float)(c & 255) / 255.0f;
            quad(x + (float)ix * cw, y + (float)iy * ch, cw + 0.4f, ch + 0.4f, cr, cg, cb, 1.0f);
        }
    }
}

static void pal_level(int phase, int level, float bg[3], float panel[3], float accent[3], float text[3]) {
    float rgb[3];
    int lv = (phase == BF_PHASE_TITLE || phase == BF_PHASE_INTRO) ? 0 : level;
    bf_palette(lv, 1, rgb);
    bg[0] = 0.05f + rgb[0] * 0.04f;
    bg[1] = 0.05f + rgb[1] * 0.04f;
    bg[2] = 0.07f + rgb[2] * 0.05f;
    panel[0] = 0.10f;
    panel[1] = 0.11f;
    panel[2] = 0.14f;
    accent[0] = rgb[0];
    accent[1] = rgb[1];
    accent[2] = rgb[2];
    text[0] = 0.92f;
    text[1] = 0.93f;
    text[2] = 0.95f;
}

static int hit_is(const BfView *v, int id) {
    return v && (v->hover_id == id || v->focus_id == id);
}

static void button(const BfView *v, const BfRect *r, int id, const char *label,
                   float accent[3], float text[3], int selected) {
    float fill = selected ? 0.28f : 0.16f;
    float br = selected ? accent[0] : 0.55f;
    float bgc = selected ? accent[1] : 0.58f;
    float bb = selected ? accent[2] : 0.64f;
    float glow = bf_ui_glow(v ? v->time_sec : 0.0f);
    if (!r || r->w < 4.0f || r->h < 4.0f) return;
    if (hit_is(v, id)) {
        fill = 0.34f + glow * 0.10f;
        br = 1.0f;
        bgc = 0.86f;
        bb = 0.22f;
    }
    quad(r->x, r->y, r->w, r->h, fill, fill + 0.02f, fill + 0.05f, 0.92f);
    frame_rect(r->x, r->y, r->w, r->h, hit_is(v, id) ? 3.0f : 2.0f, br, bgc, bb, 1.0f);
    draw_text(r->x + 4.0f, r->y + r->h * 0.5f - 5.0f, 1.15f, label, text[0], text[1], text[2], r->w - 8.0f, 1);
}

static void draw_art_quads(const BfArtQuad *q, int n) {
    int i;
    for (i = 0; i < n; i++) {
        emit(q[i].x[0], q[i].y[0], -1, 0, q[i].r, q[i].g, q[i].b, q[i].a);
        emit(q[i].x[1], q[i].y[1], -1, 0, q[i].r, q[i].g, q[i].b, q[i].a);
        emit(q[i].x[2], q[i].y[2], -1, 0, q[i].r, q[i].g, q[i].b, q[i].a);
        emit(q[i].x[0], q[i].y[0], -1, 0, q[i].r, q[i].g, q[i].b, q[i].a);
        emit(q[i].x[2], q[i].y[2], -1, 0, q[i].r, q[i].g, q[i].b, q[i].a);
        emit(q[i].x[3], q[i].y[3], -1, 0, q[i].r, q[i].g, q[i].b, q[i].a);
    }
}

void bf_hud_holes(const BfView *view, float W, float H, BfRect *field, BfRect *next) {
    BfPlayChrome pc;
    if (field) memset(field, 0, sizeof(*field));
    if (next) memset(next, 0, sizeof(*next));
    if (!view) return;
    if (view->phase == BF_PHASE_PLAY || view->phase == BF_PHASE_PAUSE || view->phase == BF_PHASE_OVER) {
        bf_play_chrome(W, H, &pc);
        if (field) *field = pc.field;
        if (next) *next = pc.next;
    }
}

static void hud_title(const BfGame *g, const BfView *v, float W, float H) {
    BfTitleChrome tc;
    BfArtQuad heads[HUD_QUAD_CAP];
    float bg[3], panel[3], accent[3], text[3];
    float u, sloganW, sloganX;
    int i, n, hover_who = 0, focus_who = 0;
    char buf[96];
    (void)g;
    pal_level(v->phase, v->level, bg, panel, accent, text);
    bf_title_chrome(W, H, &tc);
    u = tc.u > 0.4f ? tc.u : 1.0f;

    n = bf_menu_fall(v->time_sec, W, H, u, tc.card.y, heads, HUD_QUAD_CAP);
    draw_art_quads(heads, n);
    n = bf_menu_decor(v->time_sec, W, H, u, heads, HUD_QUAD_CAP);
    draw_art_quads(heads, n);

    quad(tc.card.x, tc.card.y, tc.card.w, tc.card.h, panel[0], panel[1], panel[2], 0.90f);
    frame_rect(tc.card.x, tc.card.y, tc.card.w, tc.card.h, 4.0f * u, 0.72f, 0.52f, 0.38f, 1.0f);

    draw_text(tc.card.x + 16.0f * u, tc.hint_y, 1.2f, bf_ui(BF_UI_MODE_HINT),
              text[0], text[1], text[2], tc.card.w - 32.0f * u, 1);

    {
        int st = v->music_playing;
        const char *sn;
        if (st < 0) st = v->music_style;
        sn = bf_music_style_name(st);
        if (!sn || !sn[0]) sn = "—";
        if (v->music_style == BF_MUSIC_STYLE_RANDOM)
            snprintf(buf, sizeof(buf), "STYLE :  ALEATOIRE (%s)", sn);
        else
            snprintf(buf, sizeof(buf), "STYLE :  %s", sn);
        button(v, &tc.drop, BF_HIT_STYLE_MENU, buf, accent, text, v->style_dd_open);
    }

    draw_text(tc.card.x + 16.0f * u, tc.level_lbl_y, 1.15f, "NIVEAU DE DEPART",
              accent[0], accent[1], accent[2], tc.card.w - 32.0f * u, 1);
    for (i = 0; i < 10; i++) {
        snprintf(buf, sizeof(buf), "%d", i);
        button(v, &tc.level[i], BF_HIT_LEVEL0 + i, buf, accent, text, v->start_level == i);
    }
    button(v, &tc.play, BF_HIT_START, "JOUER", accent, text, 1);
    button(v, &tc.music, BF_HIT_MUSIC, v->music_on ? "MUSIQUE : OUI" : "MUSIQUE : NON",
           accent, text, v->music_on);
    button(v, &tc.voice, BF_HIT_VOICE, v->voice_on ? "VOIX : OUI" : "VOIX : NON",
           accent, text, v->voice_on);
    button(v, &tc.options, BF_HIT_OPTIONS, "OPTIONS", accent, text, 0);
    if (tc.quit.w > 8.0f)
        button(v, &tc.quit, BF_HIT_QUIT, "QUITTER", accent, text, 0);

    if (v->hover_id >= BF_HIT_CHAR0 && v->hover_id < BF_HIT_CHAR0 + 6)
        hover_who = bf_char_slot_who(v->hover_id - BF_HIT_CHAR0);
    if (v->focus_id >= BF_HIT_CHAR0 && v->focus_id < BF_HIT_CHAR0 + 6)
        focus_who = bf_char_slot_who(v->focus_id - BF_HIT_CHAR0);
    n = bf_menu_heads(v->time_sec, tc.grid.x, tc.grid.y, tc.grid.w, tc.grid.h,
                      hover_who, focus_who, v->selected_character, heads, HUD_QUAD_CAP);
    draw_art_quads(heads, n);
    for (i = 0; i < 6; i++) {
        int who = bf_char_slot_who(i);
        const char *nm = bf_character_short_name(who);
        if (tc.char_cell[i].w > 4.0f && tc.grid.w < 8.0f)
            draw_portrait(tc.char_head[i].x, tc.char_head[i].y, tc.char_head[i].w, tc.char_head[i].h,
                          who, BF_FACE_IDLE, v->time_sec);
        if (v->selected_character == who)
            frame_rect(tc.char_cell[i].x, tc.char_cell[i].y, tc.char_cell[i].w, tc.char_cell[i].h,
                       2.0f, 1.0f, 0.86f, 0.18f, 1.0f);
        if (tc.char_name[i].w > 8.0f)
            draw_text(tc.char_name[i].x, tc.char_name[i].y, 1.0f, nm,
                      accent[0], accent[1], accent[2], tc.char_name[i].w, 1);
    }

    /* Le logo 3D est dessiné ensuite : BLOC et Fugère restent séparés. */
    sloganW = tc.card.w;
    if (sloganW < tc.title.w) sloganW = tc.title.w;
    if (sloganW > W - 16.0f * u) sloganW = W - 16.0f * u;
    sloganX = (W - sloganW) * 0.5f;
    quad(sloganX, tc.slogan0_y - 4.0f * u, sloganW,
         (tc.slogan2_y + 18.0f * u) - (tc.slogan0_y - 4.0f * u),
         bg[0], bg[1], bg[2], 0.72f);
    draw_text(sloganX, tc.slogan0_y, 1.35f, "DES BLOCS TOMBENT,",
              text[0], text[1], text[2], sloganW, 1);
    draw_text(sloganX, tc.slogan1_y, 1.35f, "LES ASSURANCES PAIENT PAS.",
              text[0], text[1], text[2], sloganW, 1);
    draw_text(sloganX, tc.slogan2_y, 1.35f, "MARCOTTE CREUSE...",
              text[0], text[1], text[2], sloganW, 1);

    /* Fiche bio : survol, puis focus, puis personnage choisi. */
    {
        int bio_who = hover_who ? hover_who : (focus_who ? focus_who : v->selected_character);
        const BfCharBio *bio = bf_char_bio(bio_who);
        float bx = tc.card.x + tc.card.w + 16.0f * u;
        float bw = W - bx - 12.0f * u;
        float by, bh;
        int li;
        if (bw < 160.0f * u) {
            bx = 12.0f * u;
            bw = tc.card.x - 24.0f * u;
        }
        if (bio && (bio->line_n > 0 || (bio->title && bio->title[0])) && bw > 120.0f * u) {
            bh = (28.0f + 18.0f * (float)bio->line_n) * u;
            by = tc.card.y;
            if (by + bh > H - 36.0f * u) bh = H - 36.0f * u - by;
            quad(bx, by, bw, bh, panel[0], panel[1], panel[2], 0.88f);
            frame_rect(bx, by, bw, bh, 2.0f, 0.72f, 0.52f, 0.38f, 1.0f);
            draw_text(bx + 8.0f * u, by + 6.0f * u, 1.15f, bio->name_big,
                      1.0f, 1.0f, 1.0f, bw - 16.0f * u, 0);
            if (bio->title && bio->title[0])
                draw_text(bx + 8.0f * u, by + 22.0f * u, 0.95f, bio->title,
                          1.0f, 0.92f, 0.88f, bw - 16.0f * u, 0);
            for (li = 0; li < bio->line_n && li < BF_BIO_LINES; li++) {
                if (!bio->lines[li] || !bio->lines[li][0]) continue;
                draw_text(bx + 8.0f * u, by + (26.0f + 16.0f * (float)li) * u, 0.95f, bio->lines[li],
                          text[0], text[1], text[2], bw - 16.0f * u, 0);
            }
        }
    }

    /* Bandeau de slogans en rotation, comme le pont créatif Mac / Windows. */
    {
        int ns = bf_slogan_count();
        int na = bf_ambiance_count();
        int si = ((int)(v->time_sec / 5.0f)) % (ns > 0 ? ns : 1);
        int ai = ((int)(v->time_sec / 7.0f)) % (na > 0 ? na : 1);
        float frame = 16.0f * u;
        float line_h = 22.0f * u;
        float gap = 8.0f * u;
        float block_h = line_h * 2.0f + gap;
        float card_bottom = tc.card.y + tc.card.h;
        float quit_bottom = tc.quit.y + tc.quit.h;
        float safe_top = card_bottom;
        float x = 12.0f * u, maxw = W - 24.0f * u;
        float slogan_y, ambiance_y;
        int center = 1;
        if (quit_bottom > safe_top) safe_top = quit_bottom;
        safe_top += 10.0f * u;
        if (H - frame - safe_top >= block_h) {
            slogan_y = H - frame - line_h;
            ambiance_y = slogan_y - gap - line_h;
        } else {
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
            draw_text(x, ambiance_y, 0.9f, bf_ambiance(ai),
                      0.78f, 0.82f, 0.70f, maxw, center);
        draw_text(x, slogan_y, 1.05f, bf_slogan(si),
                  0.92f, 0.86f, 0.62f, maxw, center);
    }
}

static void hud_intro(const BfView *v, float W, float H) {
    BfIntroChrome ic;
    float bg[3], panel[3], accent[3], text[3];
    float u, barH, barY;
    int who;
    const char *line;
    pal_level(v->phase, v->level, bg, panel, accent, text);
    bf_intro_chrome(W, H, &ic);
    u = ic.u > 0.4f ? ic.u : 1.0f;
    {
        char style_buf[96];
        int st = v->music_playing;
        const char *sn;
        if (st < 0) st = v->music_style;
        sn = bf_music_style_name(st);
        if (!sn || !sn[0]) sn = "—";
        if (v->music_style == BF_MUSIC_STYLE_RANDOM)
            snprintf(style_buf, sizeof(style_buf), "STYLE :  ALEATOIRE (%s)", sn);
        else
            snprintf(style_buf, sizeof(style_buf), "STYLE :  %s", sn);
        button(v, &ic.style, BF_HIT_STYLE_MENU, style_buf, accent, text, 0);
    }
    button(v, &ic.pause, BF_HIT_PAUSE, "PAUSE", accent, text, 0);
    button(v, &ic.skip, BF_HIT_SKIP, "PASSER", accent, text, 1);
    if (ic.quit.w > 8.0f) button(v, &ic.quit, BF_HIT_QUIT, "QUITTER", accent, text, 0);
    draw_text(12.0f * u, 12.0f * u + ic.skip.h + 10.0f * u, 1.05f, bf_ui(BF_UI_SKIP_HINT),
              0.78f, 0.82f, 0.90f, W * 0.62f, 0);

    barH = 160.0f * u;
    if (barH > H * 0.28f) barH = H * 0.28f;
    barY = H - 12.0f * u - barH;
    quad(12.0f * u, barY, W - 24.0f * u, barH, panel[0], panel[1], panel[2], 0.94f);
    frame_rect(12.0f * u, barY, W - 24.0f * u, barH, 3.0f, 0.72f, 0.52f, 0.38f, 1.0f);
    who = v->intro_character ? v->intro_character : v->selected_character;
    draw_portrait(20.0f * u, barY + 12.0f * u, barH - 24.0f * u, barH - 24.0f * u,
                  who, v->speech_face, v->time_sec);
    draw_text(barH + 8.0f * u, barY + 16.0f * u, 1.6f, bf_character_name(who),
              accent[0], accent[1], accent[2], W - barH - 40.0f * u, 0);
    draw_text(barH + 8.0f * u, barY + 40.0f * u, 1.1f, bf_character_role(who),
              0.78f, 0.82f, 0.88f, W - barH - 40.0f * u, 0);
    line = v->speech_text ? v->speech_text : "";
    draw_text(barH + 8.0f * u, barY + 68.0f * u, 1.25f, line,
              text[0], text[1], text[2], W - barH - 40.0f * u, 0);
    {
        const BfCharBio *bio = bf_char_bio(who);
        int li;
        float ly = barY + 104.0f * u;
        if (bio) {
            for (li = 0; li < bio->line_n && li < BF_BIO_LINES; li++) {
                if (!bio->lines[li] || !bio->lines[li][0]) continue;
                if (ly + 14.0f * u > barY + barH - 8.0f * u) break;
                draw_text(barH + 8.0f * u, ly, 0.95f, bio->lines[li],
                          0.78f, 0.82f, 0.88f, W - barH - 40.0f * u, 0);
                ly += 14.0f * u;
            }
        }
    }
}

static void hud_play(const BfGame *g, const BfView *v, float W, float H) {
    BfPlayChrome pc;
    float bg[3], panel[3], accent[3], text[3];
    float u, inset, y;
    int i;
    char buf[64];
    static const char *names[8] = {"", "Barre", "Carre", "Te", "Crochet G", "Crochet D", "Esse", "Zede"};
    pal_level(v->phase, v->level, bg, panel, accent, text);
    bf_play_chrome(W, H, &pc);
    u = pc.u > 0.4f ? pc.u : 1.0f;
    inset = bf_frame_pad(7.0f * u, u);

    quad(pc.left.x, pc.left.y, pc.left.w, pc.left.h, panel[0], panel[1], panel[2], 0.90f);
    frame_rect(pc.left.x, pc.left.y, pc.left.w, pc.left.h, 3.0f, 0.72f, 0.52f, 0.38f, 1.0f);
    quad(pc.right.x, pc.right.y, pc.right.w, pc.right.h, panel[0], panel[1], panel[2], 0.90f);
    frame_rect(pc.right.x, pc.right.y, pc.right.w, pc.right.h, 3.0f, 0.72f, 0.52f, 0.38f, 1.0f);

    if (v->phase == BF_PHASE_PLAY || v->phase == BF_PHASE_PAUSE) {
        button(v, &pc.style, BF_HIT_STYLE_MENU, "STYLE :", accent, text, 0);
        button(v, &pc.pause, BF_HIT_PAUSE, "PAUSE", accent, text, 0);
    }

    y = pc.style.y + pc.style.h + 12.0f * u;
    draw_text(pc.left.x + inset, y, 1.1f, "STATISTIQUES", accent[0], accent[1], accent[2],
              pc.left.w - inset * 2.0f, 1);
    y += 22.0f * u;
    for (i = 1; i <= 7; i++) {
        float rgb[3];
        bf_palette(v->level, i, rgb);
        quad(pc.left.x + inset, y + 2.0f, 14.0f * u, 10.0f * u, rgb[0], rgb[1], rgb[2], 1.0f);
        snprintf(buf, sizeof(buf), "%03d  %s", bf_piece_stat(g, i), names[i]);
        draw_text(pc.left.x + inset + 18.0f * u, y, 1.0f, buf, text[0], text[1], text[2],
                  pc.left.w - inset * 2.0f - 18.0f * u, 0);
        y += 20.0f * u;
    }

    if (pc.speaker.h > 32.0f && (v->phase == BF_PHASE_PLAY || v->phase == BF_PHASE_PAUSE)) {
        int who = v->speech_who ? v->speech_who : v->selected_character;
        draw_portrait(pc.speaker.x, pc.speaker.y, pc.speaker.w, pc.speaker.h,
                      who, v->speech_face, v->time_sec);
    }

    if (pc.keys.w > 8.0f && pc.keys.h > 8.0f) {
        static const char *kl[] = {
            "TOUCHES", "Gauche / A", "Droite / D", "Tourner / W ou X",
            "Sens inverse / Z", "Bas / S", "Chute / Espace", "Pause / P"
        };
        float ky = pc.keys.y + 8.0f * u;
        quad(pc.keys.x, pc.keys.y, pc.keys.w, pc.keys.h, panel[0], panel[1], panel[2], 0.96f);
        frame_rect(pc.keys.x, pc.keys.y, pc.keys.w, pc.keys.h, 2.0f, 0.72f, 0.52f, 0.38f, 1.0f);
        for (i = 0; i < 8; i++) {
            draw_text(pc.keys.x + 6.0f, ky, 0.95f, kl[i],
                      i == 0 ? accent[0] : text[0],
                      i == 0 ? accent[1] : text[1],
                      i == 0 ? accent[2] : text[2],
                      pc.keys.w - 12.0f, 1);
            ky += 16.0f * u;
        }
    }

    y = pc.pause.y + pc.pause.h + 8.0f * u;
    draw_text(pc.right.x + inset, y, 0.95f, "LIGNES", accent[0], accent[1], accent[2],
              pc.right.w - inset * 2.0f, 1);
    y += 14.0f * u;
    snprintf(buf, sizeof(buf), "%d", v->lines);
    draw_text(pc.right.x + inset, y, 1.6f, buf, text[0], text[1], text[2],
              pc.right.w - inset * 2.0f, 1);
    y += 26.0f * u;
    draw_text(pc.right.x + inset, y, 0.95f, bf_ui(BF_UI_SCORE), accent[0], accent[1], accent[2],
              pc.right.w - inset * 2.0f, 1);
    y += 14.0f * u;
    snprintf(buf, sizeof(buf), "%d", v->score);
    draw_text(pc.right.x + inset, y, 1.25f, buf, text[0], text[1], text[2],
              pc.right.w - inset * 2.0f, 1);
    y += 22.0f * u;
    draw_text(pc.right.x + inset, y, 0.95f, "TOP", accent[0], accent[1], accent[2],
              pc.right.w - inset * 2.0f, 1);
    y += 14.0f * u;
    snprintf(buf, sizeof(buf), "%d", v->best);
    draw_text(pc.right.x + inset, y, 1.15f, buf, text[0], text[1], text[2],
              pc.right.w - inset * 2.0f, 1);
    y += 22.0f * u;
    draw_text(pc.right.x + inset, y, 0.95f, bf_ui(BF_UI_NEXT), accent[0], accent[1], accent[2],
              pc.right.w - inset * 2.0f, 1);
    frame_rect(pc.next.x - 6.0f, pc.next.y - 6.0f, pc.next.w + 12.0f, pc.next.h + 12.0f,
               2.0f, 0.72f, 0.52f, 0.38f, 1.0f);
    y = pc.next.y + pc.next.h + 16.0f * u;
    draw_text(pc.right.x + inset, y, 0.95f, bf_ui(BF_UI_LEVEL), accent[0], accent[1], accent[2],
              pc.right.w - inset * 2.0f, 1);
    y += 14.0f * u;
    snprintf(buf, sizeof(buf), "%d", v->level);
    draw_text(pc.right.x + inset, y, 1.6f, buf, text[0], text[1], text[2],
              pc.right.w - inset * 2.0f, 1);

    if (v->speech_who && v->speech_text && v->speech_text[0] && pc.speech.w > 80.0f * u) {
        quad(pc.speech.x, pc.speech.y, pc.speech.w, pc.speech.h, panel[0], panel[1], panel[2], 0.94f);
        frame_rect(pc.speech.x, pc.speech.y, pc.speech.w, pc.speech.h, 2.0f, 0.72f, 0.52f, 0.38f, 1.0f);
        draw_text(pc.speech.x + 10.0f, pc.speech.y + 6.0f, 1.1f, bf_character_name(v->speech_who),
                  accent[0], accent[1], accent[2], pc.speech.w - 20.0f, 0);
        draw_text(pc.speech.x + 10.0f, pc.speech.y + 24.0f, 1.05f, v->speech_text,
                  text[0], text[1], text[2], pc.speech.w - 20.0f, 0);
    }
}

static void hud_pause(const BfView *v, float W, float H) {
    BfPauseChrome zc;
    float bg[3], panel[3], accent[3], text[3];
    float pad;
    pal_level(v->phase, v->level, bg, panel, accent, text);
    bf_pause_chrome(W, H, &zc);
    quad(0, 0, W, H, bg[0], bg[1], bg[2], 0.45f);
    pad = bf_frame_pad(8.0f * zc.u, zc.u);
    quad(zc.card.x, zc.card.y, zc.card.w, zc.card.h, panel[0], panel[1], panel[2], 0.96f);
    frame_rect(zc.card.x, zc.card.y, zc.card.w, zc.card.h, 3.0f, 0.72f, 0.52f, 0.38f, 1.0f);
    draw_text(zc.card.x + pad, zc.card.y + pad, 1.2f, bf_ui(BF_UI_PAUSE),
              accent[0], accent[1], accent[2], zc.card.w - pad * 2.0f, 1);
    draw_text(zc.card.x + pad, zc.card.y + pad + 28.0f * zc.u, 0.95f, bf_ui(BF_UI_PAUSE_HELP),
              text[0], text[1], text[2], zc.card.w - pad * 2.0f, 1);
    button(v, &zc.resume, BF_HIT_RESUME, "REPRENDRE", accent, text, 1);
    button(v, &zc.menu, BF_HIT_MENU, "MENU", accent, text, 0);
    button(v, &zc.music, BF_HIT_MUSIC, v->music_on ? "MUSIQUE : OUI" : "MUSIQUE : NON",
           accent, text, v->music_on);
    button(v, &zc.voice, BF_HIT_VOICE, v->voice_on ? "VOIX : OUI" : "VOIX : NON",
           accent, text, v->voice_on);
    button(v, &zc.style, BF_HIT_STYLE_MENU, "STYLE :", accent, text, 0);
    button(v, &zc.options, BF_HIT_OPTIONS, "OPTIONS", accent, text, 0);
    button(v, &zc.quit, BF_HIT_QUIT, "QUITTER", accent, text, 0);
}

static void hud_over(const BfView *v, float W, float H) {
    BfOverChrome oc;
    float bg[3], panel[3], accent[3], text[3];
    float pad;
    char buf[64];
    pal_level(v->phase, v->level, bg, panel, accent, text);
    bf_over_chrome(W, H, &oc);
    quad(0, 0, W, H, bg[0], bg[1], bg[2], 0.45f);
    pad = bf_frame_pad(8.0f * oc.u, oc.u);
    quad(oc.card.x, oc.card.y, oc.card.w, oc.card.h, panel[0], panel[1], panel[2], 0.96f);
    frame_rect(oc.card.x, oc.card.y, oc.card.w, oc.card.h, 3.0f, 0.72f, 0.52f, 0.38f, 1.0f);
    {
        int bat = bf_linux_creatif_record_battu(v->score);
        const char *titre = bf_over_titre(v->score, v->level, v->lines, v->best, bat);
        const char *sous = bf_over_sous_titre(v->score, v->level, v->lines, bat);
        if (!titre || !titre[0]) titre = bf_ui(BF_UI_OVER);
        draw_text(oc.card.x + pad, oc.card.y + pad, 1.15f, titre,
                  accent[0], accent[1], accent[2], oc.card.w - pad * 2.0f, 1);
        if (sous && sous[0])
            draw_text(oc.card.x + pad, oc.card.y + pad + 26.0f * oc.u, 1.0f, sous,
                      0.90f, 0.86f, 0.78f, oc.card.w - pad * 2.0f, 1);
    }
    snprintf(buf, sizeof(buf), "SCORE  %d", v->score);
    draw_text(oc.card.x + pad, oc.card.y + pad + 48.0f * oc.u, 1.2f, buf,
              text[0], text[1], text[2], oc.card.w - pad * 2.0f, 1);
    snprintf(buf, sizeof(buf), "RECORD  %d", v->best);
    draw_text(oc.card.x + pad, oc.card.y + pad + 78.0f * oc.u, 1.1f, buf,
              0.78f, 0.82f, 0.88f, oc.card.w - pad * 2.0f, 1);
    if (oc.narration.w > 8.0f)
        draw_text(oc.narration.x, oc.narration.y, 1.0f, bf_over_narration(),
                  0.78f, 0.82f, 0.88f, oc.narration.w, 0);
    if (oc.face.w > 8.0f)
        draw_portrait(oc.face.x, oc.face.y, oc.face.w, oc.face.h, BF_CHAR_HELENE, BF_FACE_TALK, v->time_sec);
    if (oc.badge.w > 8.0f) {
        quad(oc.badge.x, oc.badge.y, oc.badge.w, oc.badge.h, 0.78f, 0.07f, 0.07f, 0.72f);
        draw_text(oc.badge.x + 4.0f, oc.badge.y + 4.0f, 1.0f, bf_character_name(BF_CHAR_HELENE),
                  1, 1, 1, oc.badge.w - 8.0f, 0);
    }
    if (oc.line.w > 8.0f)
        draw_text(oc.line.x, oc.line.y, 1.05f, bf_over_helene_line(),
                  text[0], text[1], text[2], oc.line.w, 0);
    button(v, &oc.replay, BF_HIT_REPLAY, "REJOUER", accent, text, 1);
    button(v, &oc.menu, BF_HIT_MENU, "MENU", accent, text, 0);
    button(v, &oc.quit, BF_HIT_QUIT, "QUITTER", accent, text, 0);
}

static void hud_options(const BfView *v, float W, float H) {
    BfOptionsChrome oc;
    float bg[3], panel[3], accent[3], text[3];
    char buf[48];
    int i;
    pal_level(v->phase, v->level, bg, panel, accent, text);
    bf_options_chrome(W, H, &oc);
    quad(0, 0, W, H, bg[0], bg[1], bg[2], 0.55f);
    quad(oc.card.x, oc.card.y, oc.card.w, oc.card.h, panel[0], panel[1], panel[2], 0.96f);
    frame_rect(oc.card.x, oc.card.y, oc.card.w, oc.card.h, 3.0f, 0.72f, 0.52f, 0.38f, 1.0f);
    draw_text(oc.card.x, oc.title_y, 1.4f, "OPTIONS", accent[0], accent[1], accent[2], oc.card.w, 1);
    snprintf(buf, sizeof(buf), "VOLUME  %d", v->volume);
    draw_text(oc.card.x, oc.vol_lbl_y, 1.1f, buf, text[0], text[1], text[2], oc.card.w, 1);
    button(v, &oc.volume, BF_HIT_VOL_UP, buf, accent, text, 0);
    button(v, &oc.voice, BF_HIT_VOICE, v->voice_on ? "VOIX : OUI" : "VOIX : NON", accent, text, v->voice_on);
    button(v, &oc.music, BF_HIT_MUSIC, v->music_on ? "MUSIQUE : OUI" : "MUSIQUE : NON", accent, text, v->music_on);
    draw_text(oc.card.x, oc.style_lbl_y, 1.1f, "STYLE MUSICAL", accent[0], accent[1], accent[2], oc.card.w, 1);
    for (i = 0; i < oc.style_n && i < BF_DD_COUNT; i++) {
        const char *nm = bf_music_style_name(i);
        button(v, &oc.style[i], BF_HIT_STYLE_ITEM0 + i, nm ? nm : "", accent, text, v->music_style == i);
    }
    button(v, &oc.close, BF_HIT_CLOSE, "FERMER", accent, text, 1);
    if (oc.quit.w > 8.0f) button(v, &oc.quit, BF_HIT_QUIT, "QUITTER", accent, text, 0);
}

static void hud_dropdown(const BfView *v, float W, float H) {
    BfRect anchor;
    BfDropChrome dd;
    float bg[3], panel[3], accent[3], text[3];
    int i, idx;
    pal_level(v->phase, v->level, bg, panel, accent, text);
    bf_dropdown_anchor(v->phase, W, H, &anchor);
    bf_dropdown_chrome(W, H, &anchor, v->style_dd_scroll, &dd);
    quad(dd.box.x, dd.box.y, dd.box.w, dd.box.h, panel[0], panel[1], panel[2], 0.96f);
    frame_rect(dd.box.x, dd.box.y, dd.box.w, dd.box.h, 2.0f, 0.72f, 0.52f, 0.38f, 1.0f);
    button(v, &dd.up, BF_HIT_DROP_UP, "^", accent, text, 0);
    button(v, &dd.down, BF_HIT_DROP_DOWN, "v", accent, text, 0);
    for (i = 0; i < dd.visible; i++) {
        idx = dd.first + i;
        button(v, &dd.items[i], BF_HIT_STYLE_ITEM0 + idx, bf_music_style_name(idx),
               accent, text, v->style_dd_sel == idx);
    }
}

int bf_hud_build(const BfGame *g, const BfView *view, float W, float H,
                 BfHudVert *out, int cap) {
    float bg[3], panel[3], accent[3], text[3];
    if (!view || !out || cap < 6) return 0;
    g_out = out;
    g_cap = cap;
    g_nv = 0;
    pal_level(view->phase, view->level, bg, panel, accent, text);
    (void)panel;
    (void)accent;
    (void)text;

    if (view->phase == BF_PHASE_TITLE) {
        hud_title(g, view, W, H);
    } else if (view->phase == BF_PHASE_INTRO) {
        hud_intro(view, W, H);
    } else {
        hud_play(g, view, W, H);
        if (view->phase == BF_PHASE_PAUSE && !view->options_open) hud_pause(view, W, H);
        if (view->phase == BF_PHASE_OVER && !view->options_open) hud_over(view, W, H);
    }
    if (view->options_open) hud_options(view, W, H);
    if (view->style_dd_open) hud_dropdown(view, W, H);

    /* Mentions et compteur : hors intro cinématique, comme le Mac. */
    if (view->phase == BF_PHASE_TITLE || view->phase == BF_PHASE_INTRO) {
        float u = bf_ui_unit(W, H);
        float pad, tw, x, y;
        const char *copy;
        if (u < 0.7f) u = 0.7f;
        copy = bf_ui(BF_UI_COPYRIGHT);
        pad = 16.0f * u;
        tw = text_width(copy, 0.95f);
        x = W - pad - tw;
        if (x < pad) x = pad;
        y = H - pad - 12.0f * u;
        if (view->phase == BF_PHASE_INTRO) {
            float barH = 160.0f * u;
            if (barH > H * 0.28f) barH = H * 0.28f;
            y = H - 12.0f * u - barH - pad - 12.0f * u;
            if (y < pad) y = pad;
        }
        draw_text(x, y, 0.95f, copy, 0.72f, 0.52f, 0.38f, tw + 4.0f * u, 0);
    }
    if (view->phase == BF_PHASE_TITLE || view->phase == BF_PHASE_OVER) {
        static BfSucces suc;
        static int loaded;
        char ligne[64];
        int n;
        float u = bf_ui_unit(W, H);
        if (!loaded) {
            char dir[1024], path[1100];
            bf_succes_clear(&suc);
            if (bf_linux_save_dir(dir, (int)sizeof(dir)) &&
                bf_linux_join(path, (int)sizeof(path), dir, "succes.txt"))
                bf_succes_load(path, &suc);
            loaded = 1;
        }
        n = bf_succes_nb(&suc);
        if (n > 0) {
            if (u < 0.7f) u = 0.7f;
            snprintf(ligne, sizeof(ligne), "%s %d/%d", bf_ui(BF_UI_SUCCES), n, bf_succes_count());
            draw_text(W - 176.0f * u, 14.0f * u, 1.0f, ligne, 0.85f, 0.82f, 0.70f, 160.0f * u, 0);
        }
    }

    if (view->flash > 0.02f)
        quad(0, 0, W, H, 1.0f, 1.0f, 1.0f, view->flash > 1.0f ? 0.55f : view->flash * 0.55f);

    return g_nv;
}
