/* Intro glace Windows : carton Crackheads Productions, puis Bloc-Fugeur 3D
   en éclats, rasterisés avec Liberation Sans. Une note de guitare à l'assemblage. */
#include "intro_win.h"
#include "paths_win.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <mmsystem.h>

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define STB_TRUETYPE_IMPLEMENTATION
#define STBTT_STATIC
#include "stb_truetype.h"

#define BF_INTRO_CREDIT 3.0f
#define BF_INTRO_FALL 4.4f
#define BF_INTRO_ROTATE 5.2f
#define BF_INTRO_BMP_W 720
#define BF_INTRO_BMP_H 240
#define BF_INTRO_MAX 3600

typedef struct Shard {
    float tx, ty, tz, drop, delay;
    float lrx, lry, lrz;
    float sx, sy, sz;
    float rgb[3];
    unsigned seed;
    int group;
} Shard;

static Shard g_shards[BF_INTRO_MAX];
static int g_n;
static int g_on;
static float g_t;
static int g_guitar;
static DWORD g_t0;

static float hash01(unsigned s) {
    s ^= s << 13;
    s ^= s >> 17;
    s ^= s << 5;
    return (float)(s & 0xffffffu) / 16777215.0f;
}

static int load_bold(unsigned char **out, int *n) {
    char dir[MAX_PATH], path[MAX_PATH];
    static const char *rels[] = {
        "fonts\\LiberationSans-Bold.ttf",
        "LiberationSans-Bold.ttf",
        "fonts\\LiberationSans-Regular.ttf",
        "LiberationSans-Regular.ttf"
    };
    int i;
    FILE *f;
    long sz;
    *out = NULL;
    *n = 0;
    bf_win_exe_dir(dir, (int)sizeof(dir));
    for (i = 0; i < 4; i++) {
        if (!bf_win_join(path, (int)sizeof(path), dir, rels[i])) continue;
        f = fopen(path, "rb");
        if (!f) continue;
        if (fseek(f, 0, SEEK_END) != 0) {
            fclose(f);
            continue;
        }
        sz = ftell(f);
        rewind(f);
        if (sz < 64 || sz > 8 * 1024 * 1024) {
            fclose(f);
            continue;
        }
        *out = (unsigned char *)malloc((size_t)sz);
        if (!*out || fread(*out, 1, (size_t)sz, f) != (size_t)sz) {
            free(*out);
            *out = NULL;
            fclose(f);
            continue;
        }
        fclose(f);
        *n = (int)sz;
        return 1;
    }
    return 0;
}

static float line_width(stbtt_fontinfo *info, const char *text, float scale) {
    float w = 0;
    int i;
    for (i = 0; text[i]; i++) {
        int adv, lsb;
        stbtt_GetCodepointHMetrics(info, (unsigned char)text[i], &adv, &lsb);
        w += (float)adv * scale;
        if (text[i + 1])
            w += scale * (float)stbtt_GetCodepointKernAdvance(info, (unsigned char)text[i],
                                                              (unsigned char)text[i + 1]);
        (void)lsb;
    }
    return w;
}

static void blit_line(stbtt_fontinfo *info, unsigned char *bmp, const char *text,
                      float scale, float baseline) {
    float x = ((float)BF_INTRO_BMP_W - line_width(info, text, scale)) * 0.5f;
    int i;
    for (i = 0; text[i]; i++) {
        int adv, lsb, x0, y0, x1, y1, gw, gh, px, py, gx, gy;
        unsigned char *glyph;
        stbtt_GetCodepointHMetrics(info, (unsigned char)text[i], &adv, &lsb);
        stbtt_GetCodepointBitmapBox(info, (unsigned char)text[i], scale, scale, &x0, &y0, &x1, &y1);
        gw = x1 - x0;
        gh = y1 - y0;
        if (gw > 0 && gh > 0) {
            glyph = (unsigned char *)malloc((size_t)gw * (size_t)gh);
            if (glyph) {
                stbtt_MakeCodepointBitmap(info, glyph, gw, gh, gw, scale, scale,
                                          (unsigned char)text[i]);
                px = (int)(x + (float)x0);
                py = (int)(baseline + (float)y0);
                for (gy = 0; gy < gh; gy++) {
                    int yy = py + gy;
                    if (yy < 0 || yy >= BF_INTRO_BMP_H) continue;
                    for (gx = 0; gx < gw; gx++) {
                        int xx = px + gx;
                        unsigned char v = glyph[gy * gw + gx];
                        if (xx < 0 || xx >= BF_INTRO_BMP_W) continue;
                        if (v > bmp[yy * BF_INTRO_BMP_W + xx])
                            bmp[yy * BF_INTRO_BMP_W + xx] = v;
                    }
                }
                free(glyph);
            }
        }
        x += (float)adv * scale;
        if (text[i + 1])
            x += scale * (float)stbtt_GetCodepointKernAdvance(info, (unsigned char)text[i],
                                                              (unsigned char)text[i + 1]);
    }
}

static void plan_bitmap(const unsigned char *bmp, float world_w, float world_h, int group) {
    int x, y, step = 3;
    for (y = 0; y < BF_INTRO_BMP_H && g_n < BF_INTRO_MAX; y += step) {
        for (x = 0; x < BF_INTRO_BMP_W && g_n < BF_INTRO_MAX; x += step) {
            unsigned char v = bmp[y * BF_INTRO_BMP_W + x];
            float u, w;
            unsigned seed;
            int bits, k;
            if (v < 48) continue;
            u = ((float)x / (float)(BF_INTRO_BMP_W - 1) - 0.5f) * world_w;
            w = (0.5f - (float)y / (float)(BF_INTRO_BMP_H - 1)) * world_h;
            seed = (unsigned)(x * 131 + y * 17 + (int)v * 9 + g_n * 3);
            bits = 1;
            for (k = 0; k < bits && g_n < BF_INTRO_MAX; k++) {
                unsigned s2 = seed + (unsigned)(k * 97);
                Shard *s = &g_shards[g_n++];
                float edge = hash01(s2 + 11u);
                float sz = 0.070f + edge * 0.040f;
                int frost = hash01(s2 + 19u) < 0.22f;
                memset(s, 0, sizeof(*s));
                s->tx = u + (hash01(s2) - 0.5f) * 0.16f;
                s->ty = w + (hash01(s2 + 3u) - 0.5f) * 0.16f;
                s->tz = (hash01(s2 + 7u) - 0.5f) * 0.22f;
                s->drop = 7.5f + hash01(s2 + 31u) * 5.5f;
                s->delay = 0.04f * fabsf(u) / (world_w > 1.0f ? world_w : 1.0f) + hash01(s2 + 29u) * 0.38f;
                s->lrx = (hash01(s2 + 37u) - 0.5f) * 0.7f;
                s->lry = (hash01(s2 + 41u) - 0.5f) * 0.7f;
                s->lrz = (hash01(s2 + 43u) - 0.5f) * 0.7f;
                s->sx = sz * (0.7f + hash01(s2 + 47u) * 0.8f);
                s->sy = sz * (0.7f + hash01(s2 + 53u) * 0.8f);
                s->sz = sz * (0.7f + hash01(s2 + 59u) * 0.8f);
                if (group == 1) {
                    /* Titre : briques très colorées, une teinte par zone du mot. */
                    static const float pop[4][3] = {
                        {1.00f, 0.18f, 0.10f}, {1.00f, 0.55f, 0.06f},
                        {0.14f, 0.48f, 1.00f}, {0.95f, 0.20f, 0.88f}
                    };
                    int li = (int)((u / world_w + 0.5f) * 4.0f);
                    if (li < 0) li = 0;
                    if (li > 3) li = 3;
                    s->rgb[0] = pop[li][0];
                    s->rgb[1] = pop[li][1];
                    s->rgb[2] = pop[li][2];
                } else if (frost) {
                    s->rgb[0] = 0.93f;
                    s->rgb[1] = 0.97f;
                    s->rgb[2] = 1.00f;
                } else {
                    s->rgb[0] = 0.72f + hash01(s2 + 13u) * 0.26f;
                    s->rgb[1] = 0.90f + hash01(s2 + 17u) * 0.10f;
                    s->rgb[2] = 0.98f;
                }
                s->seed = s2;
                s->group = group;
            }
        }
    }
}

static void raster_pair(stbtt_fontinfo *info, const char *a, const char *b,
                        float world_w, float world_h, int group) {
    unsigned char *bmp = (unsigned char *)calloc((size_t)BF_INTRO_BMP_W * (size_t)BF_INTRO_BMP_H, 1);
    float scale, px = 92.0f;
    int ascent, descent, line_gap;
    if (!bmp) return;
    stbtt_GetFontVMetrics(info, &ascent, &descent, &line_gap);
    while (px > 18.0f) {
        scale = stbtt_ScaleForPixelHeight(info, px);
        if (line_width(info, a, scale) <= (float)BF_INTRO_BMP_W - 36.0f &&
            line_width(info, b, scale) <= (float)BF_INTRO_BMP_W - 36.0f)
            break;
        px -= 1.0f;
    }
    scale = stbtt_ScaleForPixelHeight(info, px);
    blit_line(info, bmp, a, scale, 78.0f + (float)ascent * scale * 0.15f);
    blit_line(info, bmp, b, scale, 168.0f + (float)ascent * scale * 0.15f);
    plan_bitmap(bmp, world_w, world_h, group);
    free(bmp);
    (void)descent;
    (void)line_gap;
}

static void play_guitar(void) {
    char dir[MAX_PATH], path[MAX_PATH], sounds[MAX_PATH];
    bf_win_exe_dir(dir, (int)sizeof(dir));
    if (bf_win_join(sounds, (int)sizeof(sounds), dir, "sounds") &&
        bf_win_join(path, (int)sizeof(path), sounds, "intro-guitar-note.wav") &&
        bf_win_file_exists(path)) {
        PlaySoundA(path, NULL, SND_FILENAME | SND_ASYNC | SND_NODEFAULT);
        return;
    }
    if (bf_win_join(path, (int)sizeof(path), dir, "intro-guitar-note.wav") &&
        bf_win_file_exists(path))
        PlaySoundA(path, NULL, SND_FILENAME | SND_ASYNC | SND_NODEFAULT);
}

void bf_win_intro_start(void) {
    unsigned char *ttf = NULL;
    int n = 0;
    stbtt_fontinfo info;
    const char *skip = getenv("BF_SKIP_INTRO");
    g_on = 0;
    g_n = 0;
    g_t = 0;
    g_guitar = 0;
    if (skip && skip[0] == '1') return;
    if (!load_bold(&ttf, &n) || !stbtt_InitFont(&info, ttf, stbtt_GetFontOffsetForIndex(ttf, 0))) {
        free(ttf);
        return;
    }
    raster_pair(&info, "Crackheads", "Productions", 13.6f, 6.2f, 0);
    raster_pair(&info, "Bloc-Fugeur", "3D", 20.8f, 7.4f, 1);
    free(ttf);
    if (g_n < 8) return;
    g_t0 = GetTickCount();
    g_on = 1;
}

void bf_win_intro_skip(void) {
    if (!g_on) return;
    g_on = 0;
    PlaySoundA(NULL, NULL, 0);
}

void bf_win_intro_tick(float dt_sec) {
    float assembled;
    if (!g_on) return;
    (void)dt_sec;
    /* Horloge murale : le générique dure 12,6 s même si une image D3D11 est lente. */
    g_t = (float)(GetTickCount() - g_t0) / 1000.0f;
    assembled = BF_INTRO_CREDIT + BF_INTRO_FALL;
    if (!g_guitar && g_t >= assembled - 0.04f) {
        play_guitar();
        g_guitar = 1;
    }
    if (g_t >= assembled + BF_INTRO_ROTATE) g_on = 0;
}

int bf_win_intro_active(void) { return g_on; }
float bf_win_intro_time(void) { return g_t; }
int bf_win_intro_shard_count(void) { return g_n; }

int bf_win_intro_shard(int i, float *x, float *y, float *z,
                       float *rx, float *ry, float *rz,
                       float *sx, float *sy, float *sz,
                       float *cr, float *cg, float *cb, float *a) {
    const Shard *s;
    float local, e, fade = 1.0f, rot = 0.0f, yy, zz, bounce;
    if (!g_on || i < 0 || i >= g_n) return 0;
    s = &g_shards[i];
    if (s->group == 0) {
        if (g_t > BF_INTRO_CREDIT + 0.85f) return 0;
        if (g_t > BF_INTRO_CREDIT) fade = 1.0f - (g_t - BF_INTRO_CREDIT) / 0.85f;
        local = g_t / 1.35f;
    } else {
        float lt = g_t - (BF_INTRO_CREDIT - 0.25f);
        if (lt < 0) return 0;
        local = lt / BF_INTRO_FALL;
        if (local > 1.0f) {
            local = 1.0f;
            rot = (lt - BF_INTRO_FALL) * 0.85f;
        }
        fade = lt / 0.28f;
        if (fade > 1.0f) fade = 1.0f;
    }
    if (fade <= 0.01f) return 0;
    local = (local - s->delay) / (1.0f - s->delay > 0.001f ? 1.0f - s->delay : 0.001f);
    if (local < 0) local = 0;
    if (local > 1) local = 1;
    e = local * local * (3.0f - 2.0f * local);
    bounce = (local >= 1.0f) ? 0.0f : sinf(local * 3.14159265f) * (1.0f - local) * 0.12f;
    yy = s->ty + s->drop * (1.0f - e) + bounce;
    zz = s->tz;
    if (rot != 0.0f) {
        float c = cosf(rot), sn = sinf(rot);
        float yr = yy * c - zz * sn;
        float zr = yy * sn + zz * c;
        yy = yr;
        zz = zr;
    }
    if (x) *x = s->tx;
    if (y) *y = yy;
    if (z) *z = zz;
    if (rx) *rx = s->lrx + rot;
    if (ry) *ry = s->lry;
    if (rz) *rz = s->lrz;
    if (sx) *sx = s->sx;
    if (sy) *sy = s->sy;
    if (sz) *sz = s->sz;
    if (cr) *cr = s->rgb[0] * fade;
    if (cg) *cg = s->rgb[1] * fade;
    if (cb) *cb = s->rgb[2] * fade;
    if (a) *a = 0.55f + 0.40f * fade;
    (void)s->seed;
    return 1;
}
