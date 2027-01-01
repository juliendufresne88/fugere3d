/* HUD et écrans Windows : mise en page du cœur (chrome + hits).
   Texte : PixelFont 5×7 du cœur (même table que le Mac), accents compris. */
#include "hud.h"
#include "textes_qc.h"
#include "bf_creatif.h"
#include "creatif_win.h"
#include "intro_win.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

#define HUD_QUAD_CAP 8192

static int utf8_cps(const char *s) {
    int n = 0;
    if (!s) return 0;
    while (*s) {
        unsigned char c = (unsigned char)*s;
        if ((c & 0xC0) != 0x80) n++;
        s++;
    }
    return n;
}

static void utf8_prefix(char *dst, int cap, const char *src, int cps) {
    int n = 0, used = 0;
    if (!dst || cap < 1) return;
    dst[0] = 0;
    if (!src || cps <= 0) return;
    while (*src && n < cps) {
        unsigned char c = (unsigned char)*src;
        int need = 1, i;
        if ((c & 0xE0) == 0xC0) need = 2;
        else if ((c & 0xF0) == 0xE0) need = 3;
        else if ((c & 0xF8) == 0xF0) need = 4;
        if (used + need >= cap) break;
        for (i = 0; i < need && src[i]; i++) dst[used++] = src[i];
        src += need;
        n++;
    }
    dst[used] = 0;
}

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

static BfUiPalette g_look;

static void look_emit(void *ctx, float x, float y, float w, float h,
                      float r, float g, float b, float a) {
    (void)ctx;
    quad(x, y, w, h, r, g, b, a);
}

static void frame_rect(float x, float y, float w, float h, float t,
                       float r, float g, float b, float a) {
    float thick = t;
    (void)r;
    (void)g;
    (void)b;
    (void)a;
    if (thick < 7.0f) thick = 7.0f;
    bf_brick_frame_draw(x, y, w, h, thick, &g_look, look_emit, NULL);
}

/* PixelFont 5×7 : l'échelle historique Liberation (~1) devient ~14 points Mac. */
static float pixel_from_legacy(float scale) {
    if (scale < 0.6f) scale = 0.6f;
    if (scale < 3.2f) scale *= 2.0f;
    return scale;
}

static void draw_text(float x, float y, float scale, const char *s,
                      float r, float g, float b, float maxw, int center) {
    bf_pixel_draw(s, x, y, pixel_from_legacy(scale), maxw, center, r, g, b, look_emit, NULL);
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
    int lv = (phase == BF_PHASE_TITLE || phase == BF_PHASE_INTRO) ? 0 : level;
    bf_ui_cycle_palette(lv, &g_look);
    bg[0] = g_look.bg[0];
    bg[1] = g_look.bg[1];
    bg[2] = g_look.bg[2];
    panel[0] = g_look.panel[0];
    panel[1] = g_look.panel[1];
    panel[2] = g_look.panel[2];
    accent[0] = g_look.accent[0];
    accent[1] = g_look.accent[1];
    accent[2] = g_look.accent[2];
    text[0] = g_look.text[0];
    text[1] = g_look.text[1];
    text[2] = g_look.text[2];
}

static int hit_is(const BfView *v, int id) {
    return v && (v->hover_id == id || v->focus_id == id);
}

static void button(const BfView *v, const BfRect *r, int id, const char *label,
                   float accent[3], float text[3], int selected) {
    float fill_r, fill_g, fill_b, ink_r, ink_g, ink_b, thick, ty, sc;
    int play = (id == BF_HIT_START) || (label && strcmp(label, "JOUER") == 0);
    (void)accent;
    if (!r || r->w < 4.0f || r->h < 4.0f) return;
    /* Boutons Mac : max(7, 5,5 u). La carte titre garde 11 u. */
    thick = 7.0f;
    if (play) {
        fill_r = g_look.accent[0];
        fill_g = g_look.accent[1];
        fill_b = g_look.accent[2];
        ink_r = g_look.well[0];
        ink_g = g_look.well[1];
        ink_b = g_look.well[2];
    } else if (selected) {
        fill_r = g_look.accent[0] * 0.45f + g_look.well[0] * 0.55f;
        fill_g = g_look.accent[1] * 0.45f + g_look.well[1] * 0.55f;
        fill_b = g_look.accent[2] * 0.45f + g_look.well[2] * 0.55f;
        ink_r = text[0];
        ink_g = text[1];
        ink_b = text[2];
    } else {
        fill_r = g_look.panel[0];
        fill_g = g_look.panel[1];
        fill_b = g_look.panel[2];
        ink_r = text[0];
        ink_g = text[1];
        ink_b = text[2];
    }
    if (hit_is(v, id)) {
        fill_r = fill_r * 0.7f + g_look.frame[0] * 0.3f;
        fill_g = fill_g * 0.7f + g_look.frame[1] * 0.3f;
        fill_b = fill_b * 0.7f + g_look.frame[2] * 0.3f;
    }
    /* Mac Renderer.swift:2340-2354 : trois couches de halo, puis le contour, tous deux pulsés. */
    if (selected && id >= BF_HIT_LEVEL0 && id < BF_HIT_LEVEL0 + 10) {
        float p = bf_ui_glow(v ? v->time_sec : 0.0f);
        float hs = r->h / 36.0f;
        int layer;
        if (hs < 1.0f) hs = 1.0f;
        for (layer = 3; layer >= 1; layer--) {
            float e = (float)layer * (2.0f + 2.0f * p) * hs;
            float a = (0.07f + 0.08f * p) * (float)(4 - layer) / 3.0f;
            quad(r->x - e, r->y - e, r->w + 2.0f * e, r->h + 2.0f * e, 1.0f, 0.86f, 0.18f, a);
        }
    }
    quad(r->x, r->y, r->w, r->h, fill_r, fill_g, fill_b, 0.96f);
    frame_rect(r->x, r->y, r->w, r->h, thick, 0, 0, 0, 1);
    if (selected && id >= BF_HIT_LEVEL0 && id < BF_HIT_LEVEL0 + 10) {
        float p = bf_ui_glow(v ? v->time_sec : 0.0f);
        float k = r->h / 12.0f;
        float a = 0.55f + 0.45f * p;
        if (k < 3.0f) k = 3.0f;
        quad(r->x - 1.0f, r->y - 1.0f, r->w + 2.0f, k, 1.0f, 0.90f, 0.25f, a);
        quad(r->x - 1.0f, r->y + r->h - k + 1.0f, r->w + 2.0f, k, 1.0f, 0.90f, 0.25f, a);
        quad(r->x - 1.0f, r->y - 1.0f, k, r->h + 2.0f, 1.0f, 0.90f, 0.25f, a);
        quad(r->x + r->w - k + 1.0f, r->y - 1.0f, k, r->h + 2.0f, 1.0f, 0.90f, 0.25f, a);
    }
    sc = bf_pixel_scale(19.0f, 1.0f);
    ty = r->y + r->h * 0.5f - 6.5f * sc;
    bf_pixel_draw(label, r->x + thick + 4.0f, ty, sc, r->w - (thick + 4.0f) * 2.0f, 1,
                  ink_r, ink_g, ink_b, look_emit, NULL);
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

static void style_button_label(const BfView *v, char *buf, int cap) {
    int st;
    const char *sn;
    if (!buf || cap < 2) return;
    buf[0] = 0;
    if (!v) {
        snprintf(buf, (size_t)cap, "STYLE :");
        return;
    }
    st = v->music_playing;
    if (st < 0) st = v->music_style;
    sn = bf_music_style_name(st);
    if (!sn || !sn[0]) sn = "—";
    if (v->music_style == BF_MUSIC_STYLE_RANDOM)
        snprintf(buf, (size_t)cap, "STYLE :  Aléatoire (%s)", sn);
    else
        snprintf(buf, (size_t)cap, "STYLE :  %s", sn);
}

static void hud_title(const BfGame *g, const BfView *v, float W, float H) {
    BfTitleChrome tc;
    BfArtQuad heads[HUD_QUAD_CAP];
    float bg[3], panel[3], accent[3], text[3];
    float u, sloganW, sloganX;
    int i, n, hover_who = 0, focus_who = 0;
    char buf[96];
    pal_level(v->phase, v->level, bg, panel, accent, text);
    bf_title_chrome(W, H, &tc);
    u = tc.u > 0.4f ? tc.u : 1.0f;

    n = bf_menu_fall(v->time_sec, W, H, u, tc.card.y, heads, HUD_QUAD_CAP);
    draw_art_quads(heads, n);
    n = bf_menu_decor(v->time_sec, W, H, u, heads, HUD_QUAD_CAP);
    draw_art_quads(heads, n);

    quad(tc.card.x, tc.card.y, tc.card.w, tc.card.h, panel[0], panel[1], panel[2], 0.90f);
    frame_rect(tc.card.x, tc.card.y, tc.card.w, tc.card.h, BF_BRICK_THICK_U * u, 0.72f, 0.52f, 0.38f, 1.0f);

    {
        /* Mac Hud.swift:777-778 et :804-826 : cardPad = framePad(11 u) = 23 u,
           aide et NIVEAU DE DÉPART à 17 pt. */
        float card_pad = BF_BRICK_THICK_U * u + 12.0f * u;
        float hint_s = bf_pixel_scale(17.0f, u);
        float band_top = tc.card.y + BF_BRICK_THICK_U * u;
        float band_bot = tc.drop.y;
        float hint_y = (band_top + band_bot) * 0.5f - 6.5f * hint_s;
        if (card_pad < 20.0f * u) card_pad = 20.0f * u;
        if (hint_y + 3.0f * hint_s < band_top) hint_y = band_top - 3.0f * hint_s;
        if (hint_y + 10.0f * hint_s > band_bot) hint_y = band_bot - 10.0f * hint_s;
        bf_pixel_draw(bf_ui(BF_UI_MODE_HINT), tc.card.x + card_pad, hint_y, hint_s,
                      tc.card.w - card_pad * 2.0f, 1, text[0], text[1], text[2], look_emit, NULL);
        bf_title_style_label(g, v, buf, (int)sizeof(buf));
        button(v, &tc.drop, BF_HIT_STYLE_MENU, buf, accent, text, v->style_dd_open);
        bf_pixel_draw(bf_ui_start_level_label(), tc.card.x + card_pad, tc.level_lbl_y,
                      bf_pixel_scale(17.0f, u), tc.card.w - card_pad * 2.0f, 1,
                      accent[0], accent[1], accent[2], look_emit, NULL);
    }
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
        if (tc.char_name[i].w > 8.0f && tc.char_name[i].h > 4.0f) {
            float pts = 12.0f, sc, th, ty;
            sc = bf_pixel_scale(pts, u);
            while (pts > 7.0f && bf_pixel_width(nm, sc) > tc.char_name[i].w) {
                pts -= 1.0f;
                sc = bf_pixel_scale(pts, u);
            }
            th = (float)BF_PIXEL_LINE_ROWS * sc;
            ty = tc.char_name[i].y + (tc.char_name[i].h - th) * 0.5f;
            if (ty < tc.char_name[i].y) ty = tc.char_name[i].y;
            bf_pixel_draw(nm, tc.char_name[i].x, ty, sc, tc.char_name[i].w, 1,
                          accent[0], accent[1], accent[2], look_emit, NULL);
        }
    }

    bf_title_art_draw(v->time_sec, tc.title.x, tc.title.y, tc.title.w, tc.title.h,
                      accent[0], accent[1], accent[2], look_emit, NULL);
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
        style_button_label(v, style_buf, (int)sizeof(style_buf));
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
    line = bf_win_qc_speech_affiche(v);
    /* Le cœur révèle l'intro lettre par lettre dans speech_text. On suit le même compte. */
    if (v->phase == BF_PHASE_INTRO && line && line[0]) {
        static char shown[512];
        utf8_prefix(shown, (int)sizeof(shown), line, utf8_cps(v->speech_text));
        line = shown;
    }
    draw_text(barH + 8.0f * u, barY + 68.0f * u, 1.25f, line ? line : "",
              text[0], text[1], text[2], W - barH - 40.0f * u, 0);
    /* Lignes d'intro QC que le cœur de cette pile ne déclenche pas encore. */
    if (v->phase == BF_PHASE_INTRO) {
        int core_n = bf_intro_lines(who);
        int qc_n = bf_win_qc_intro_lines(who);
        int extra;
        float ey = barY + 84.0f * u;
        if (qc_n > core_n && v->intro_line >= core_n - 1) {
            for (extra = core_n; extra < qc_n; extra++) {
                const char *more = bf_win_qc_speech(who, BF_SPEECH_INTRO, extra);
                if (more && more[0]) {
                    draw_text(barH + 8.0f * u, ey, 1.05f, more,
                              text[0], text[1], text[2], W - barH - 40.0f * u, 0);
                    ey += 16.0f * u;
                }
            }
        }
    }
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
        {
            char style_buf[96];
            style_button_label(v, style_buf, (int)sizeof(style_buf));
            button(v, &pc.style, BF_HIT_STYLE_MENU, style_buf, accent, text, 0);
        }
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
        draw_text(pc.speech.x + 10.0f, pc.speech.y + 24.0f, 1.05f, bf_win_qc_speech_affiche(v),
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
    button(v, &zc.resume, BF_HIT_RESUME, "REPRENDRE", accent, text, 1);
    button(v, &zc.menu, BF_HIT_MENU, "MENU", accent, text, 0);
    button(v, &zc.music, BF_HIT_MUSIC, v->music_on ? "MUSIQUE : OUI" : "MUSIQUE : NON",
           accent, text, v->music_on);
    button(v, &zc.voice, BF_HIT_VOICE, v->voice_on ? "VOIX : OUI" : "VOIX : NON",
           accent, text, v->voice_on);
    {
        char style_buf[96];
        style_button_label(v, style_buf, (int)sizeof(style_buf));
        button(v, &zc.style, BF_HIT_STYLE_MENU, style_buf, accent, text, 0);
    }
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
        int depart = bf_win_creatif_record_depart();
        int bat = (depart > 0 && v->score > depart) ? 1 : 0;
        draw_text(oc.card.x + pad, oc.card.y + pad, 1.15f,
                  bf_over_titre(v->score, v->level, v->lines, v->best, bat),
                  accent[0], accent[1], accent[2], oc.card.w - pad * 2.0f, 1);
        draw_text(oc.card.x + pad, oc.card.y + pad + 26.0f * oc.u, 1.0f,
                  bf_over_sous_titre(v->score, v->level, v->lines, bat),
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
    (void)g_look;
    (void)panel;
    (void)accent;
    (void)text;

    if (bf_win_intro_active()) {
        float u = bf_ui_unit(W, H);
        float line_h = 22.0f * u;
        float y = H - 16.0f * u - line_h;
        draw_text(16.0f * u, y, 1.05f, "Une touche ou un clic pour passer",
                  0.86f, 0.88f, 0.92f, W - 32.0f * u, 1);
        return g_nv;
    }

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

    if (view->flash > 0.02f)
        quad(0, 0, W, H, 1.0f, 1.0f, 1.0f, view->flash > 1.0f ? 0.55f : view->flash * 0.55f);

    return g_nv;
}
