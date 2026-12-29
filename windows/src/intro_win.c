/* Intro Windows : carton Krackhead Productions, titre de glace, note de guitare.
   Durées identiques à IceIntroController (Mac) et bf_fx_intro_* (Linux). */
#include "intro_win.h"
#include "paths_win.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <mmsystem.h>

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define STBTT_STATIC
#define STB_TRUETYPE_IMPLEMENTATION
#include "stb_truetype.h"

/* Le carton crédit demande ~2320 éclats et le titre ~1580.
   Un plafond unique trop bas laissait le titre sans aucun bloc. */
#define MAX_SHARDS 12000
#define GROUP_SHARDS 5600
#define CREDIT_S 3.0f
#define FALL_S 4.4f
#define ROTATE_S 5.2f

typedef struct Shard {
    float tx, ty, tz, drop, delay;
    float lrx, lry, lrz;
    float sx, sy, sz;
    float rgb[3];
    unsigned seed;
    int group;
} Shard;

static int g_on;
static float g_t;
static int g_guitar;
static Shard g_shards[MAX_SHARDS];
static int g_n;

static float hash01(unsigned s) {
    s ^= s << 13;
    s ^= s >> 17;
    s ^= s << 5;
    return (s & 0xffffffu) / 16777215.0f;
}

static float smooth(float t) {
    if (t < 0) t = 0;
    if (t > 1) t = 1;
    return t * t * (3.0f - 2.0f * t);
}

static int load_ttf(unsigned char **out) {
    char dir[MAX_PATH], path[MAX_PATH];
    FILE *f;
    long sz;
    if (!bf_win_exe_dir(dir, (int)sizeof(dir))) return 0;
    if (!bf_win_join(path, (int)sizeof(path), dir, "fonts\\LiberationSans-Bold.ttf") ||
        !bf_win_file_exists(path)) {
        if (!bf_win_join(path, (int)sizeof(path), dir, "LiberationSans-Bold.ttf") ||
            !bf_win_file_exists(path)) {
            if (!bf_win_join(path, (int)sizeof(path), dir, "fonts\\LiberationSans-Regular.ttf"))
                return 0;
        }
    }
    f = fopen(path, "rb");
    if (!f) return 0;
    fseek(f, 0, SEEK_END);
    sz = ftell(f);
    rewind(f);
    *out = (unsigned char *)malloc((size_t)sz);
    if (!*out || fread(*out, 1, (size_t)sz, f) != (size_t)sz) {
        free(*out);
        fclose(f);
        return 0;
    }
    fclose(f);
    return 1;
}

static int next_cp(const char **p) {
    const unsigned char *s = (const unsigned char *)*p;
    int cp;
    if (!s || !*s) return 0;
    if (s[0] < 0x80) {
        *p += 1;
        return s[0];
    }
    if ((s[0] & 0xE0) == 0xC0 && (s[1] & 0xC0) == 0x80) {
        cp = ((s[0] & 0x1F) << 6) | (s[1] & 0x3F);
        *p += 2;
        return cp;
    }
    *p += 1;
    return '?';
}

static int line_width(const stbtt_fontinfo *info, const char *text, float scale) {
    int width = 0;
    const char *q = text ? text : "";
    while (*q) {
        int adv, lsb, cp = next_cp(&q);
        stbtt_GetCodepointHMetrics(info, cp, &adv, &lsb);
        width += (int)(adv * scale);
    }
    return width;
}

static void raster_lines(unsigned char *bmp, int pw, int ph, const char *a, const char *b) {
    unsigned char *ttf = NULL;
    stbtt_fontinfo info;
    float scale, y, px;
    memset(bmp, 0, (size_t)pw * (size_t)ph);
    if (!load_ttf(&ttf) || !stbtt_InitFont(&info, ttf, 0)) {
        free(ttf);
        return;
    }
    px = 78.0f;
    scale = stbtt_ScaleForPixelHeight(&info, px);
    while (px > 28.0f && (line_width(&info, a, scale) > pw - 48 ||
                          (b && line_width(&info, b, scale) > pw - 48))) {
        px -= 2.0f;
        scale = stbtt_ScaleForPixelHeight(&info, px);
    }
    y = b ? 100.0f : 140.0f;
    {
        const char *lines[2] = {a, b};
        int li, count = b ? 2 : 1;
        for (li = 0; li < count; li++) {
            const char *p = lines[li];
            float x = ((float)pw - (float)line_width(&info, p, scale)) * 0.5f;
            while (*p) {
                int adv, lsb, x0, y0, x1, y1, gw, gh, row, col, cp;
                unsigned char *g;
                cp = next_cp(&p);
                stbtt_GetCodepointHMetrics(&info, cp, &adv, &lsb);
                stbtt_GetCodepointBitmapBox(&info, cp, scale, scale, &x0, &y0, &x1, &y1);
                gw = x1 - x0;
                gh = y1 - y0;
                if (gw > 0 && gh > 0) {
                    g = (unsigned char *)malloc((size_t)gw * (size_t)gh);
                    if (g) {
                        stbtt_MakeCodepointBitmap(&info, g, gw, gh, gw, scale, scale, cp);
                        for (row = 0; row < gh; row++) {
                            int py = (int)y + y0 + row;
                            if (py < 0 || py >= ph) continue;
                            for (col = 0; col < gw; col++) {
                                int px = (int)x + x0 + col;
                                unsigned char v;
                                if (px < 0 || px >= pw) continue;
                                v = g[row * gw + col];
                                if (v > bmp[py * pw + px]) bmp[py * pw + px] = v;
                            }
                        }
                        free(g);
                    }
                }
                x += adv * scale;
            }
            y += 92.0f;
        }
    }
    free(ttf);
}

static void plan_line(const unsigned char *bmp, int pw, int ph, float worldW, float worldH, int group) {
    int x, y, step = group == 0 ? 2 : 3;
    int group_n = 0;
    /* Carton crédit : un cube plus petit par échantillon, peu de rotation,
       pour que « Krackhead » et « Productions » restent lisibles. */
    float jitter = group == 0 ? 0.035f : 0.16f;
    float spin = group == 0 ? 0.18f : 0.7f;
    for (y = 0; y < ph; y += step) {
        for (x = 0; x < pw; x += step) {
            unsigned char v = bmp[y * pw + x];
            unsigned seed;
            int bits, k;
            if (v < 48 || g_n >= MAX_SHARDS || group_n >= GROUP_SHARDS) continue;
            seed = (unsigned)(x * 131 + y * 17 + v);
            bits = group == 0 ? 1 : 1 + (int)(hash01(seed) * 1.4f);
            for (k = 0; k < bits && g_n < MAX_SHARDS && group_n < GROUP_SHARDS; k++) {
                Shard *s = &g_shards[g_n++];
                group_n++;
                unsigned s2 = seed + (unsigned)k * 97u;
                float u = ((float)x / (float)(pw - 1) - 0.5f) * worldW;
                float w = (0.5f - (float)y / (float)(ph - 1)) * worldH;
                float edge = hash01(s2 + 11);
                float sz = group == 0 ? (0.048f + edge * 0.028f) : (0.11f + edge * 0.16f);
                s->tx = u + (hash01(s2) - 0.5f) * jitter;
                s->ty = w + (hash01(s2 + 3) - 0.5f) * jitter;
                s->tz = (hash01(s2 + 7) - 0.5f) * (group == 0 ? 0.08f : 0.22f);
                s->drop = 7.5f + hash01(s2 + 31) * 5.5f;
                s->delay = 0.04f * fabsf(u) / (worldW > 1 ? worldW : 1) + hash01(s2 + 29) * 0.38f;
                s->lrx = (hash01(s2 + 37) - 0.5f) * spin;
                s->lry = (hash01(s2 + 41) - 0.5f) * spin;
                s->lrz = (hash01(s2 + 43) - 0.5f) * spin;
                s->sx = sz * (0.82f + hash01(s2 + 47) * 0.28f);
                s->sy = sz * (0.82f + hash01(s2 + 53) * 0.28f);
                s->sz = sz * (0.70f + hash01(s2 + 59) * 0.30f);
                s->rgb[0] = group == 0 ? 0.90f + hash01(s2 + 13) * 0.10f : 0.72f + hash01(s2 + 13) * 0.26f;
                s->rgb[1] = group == 0 ? 0.95f + hash01(s2 + 17) * 0.05f : 0.90f + hash01(s2 + 17) * 0.10f;
                s->rgb[2] = 1.0f;
                s->seed = s2;
                s->group = group;
            }
        }
    }
}

static void play_guitar(void) {
    char dir[MAX_PATH], path[MAX_PATH];
    if (g_guitar) return;
    g_guitar = 1;
    if (!bf_win_exe_dir(dir, (int)sizeof(dir))) return;
    if (bf_win_join(path, (int)sizeof(path), dir, "sounds\\intro-guitar-note.wav") &&
        bf_win_file_exists(path)) {
        PlaySoundA(path, NULL, SND_FILENAME | SND_ASYNC | SND_NODEFAULT);
        return;
    }
    if (bf_win_join(path, (int)sizeof(path), dir, "intro-guitar-note.wav") &&
        bf_win_file_exists(path))
        PlaySoundA(path, NULL, SND_FILENAME | SND_ASYNC | SND_NODEFAULT);
}

void bf_win_intro_start(void) {
    unsigned char bmp[720 * 240];
    const char *skip = getenv("BF_SKIP_INTRO");
    g_n = 0;
    if (skip && skip[0] && skip[0] != '0') {
        g_on = 0;
        return;
    }
    raster_lines(bmp, 720, 240, "Krackhead", "Productions");
    plan_line(bmp, 720, 240, 13.6f, 6.2f, 0);
    raster_lines(bmp, 720, 240, "Bloc Fugère", "3D");
    plan_line(bmp, 720, 240, 20.8f, 7.4f, 1);
    g_t = 0;
    g_on = 1;
    g_guitar = 0;
}

void bf_win_intro_skip(void) {
    g_on = 0;
    PlaySoundA(NULL, NULL, 0);
}

void bf_win_intro_tick(float dt) {
    float assembled = CREDIT_S + FALL_S;
    if (!g_on) return;
    if (dt < 0) dt = 0;
    if (dt > 0.10f) dt = 0.10f;
    g_t += dt;
    if (!g_guitar && g_t >= assembled - 0.04f) play_guitar();
    if (g_t >= assembled + ROTATE_S) g_on = 0;
}

int bf_win_intro_active(void) { return g_on; }
float bf_win_intro_time(void) { return g_t; }

float bf_win_intro_flash(void) {
    float assembled = CREDIT_S + FALL_S;
    float d = fabsf(g_t - assembled);
    if (!g_on || d >= 0.32f) return 0;
    return 1.0f - d / 0.32f;
}

void bf_win_intro_camera(float eye[3], float target[3], float *fov) {
    float t = g_t;
    float assembled = CREDIT_S + FALL_S;
    float farEye[3] = {0.15f, 1.35f, 21.5f};
    float hunt[3] = {-2.4f, -0.85f, 12.2f};
    float hero[3] = {0.28f, 0.48f, 13.4f};
    float u, thrust, fall_start = CREDIT_S * 0.35f;
    if (!eye || !target || !fov) return;
    target[0] = 0;
    target[1] = sinf(t * 0.75f) * 0.12f;
    target[2] = 0;
    if (t < fall_start) thrust = 0.28f;
    else if (t < assembled) thrust = 0.94f;
    else {
        float s = smooth((t - assembled) / 1.15f);
        thrust = (1.0f - s) * 0.94f;
    }
    if (t < CREDIT_S) {
        u = smooth(t / CREDIT_S);
        eye[0] = farEye[0] + (hunt[0] - farEye[0]) * (u * 0.28f);
        eye[1] = farEye[1] + (hunt[1] - farEye[1]) * (u * 0.28f);
        eye[2] = farEye[2] + (hunt[2] - farEye[2]) * (u * 0.28f);
        *fov = 30.0f + u * 3.0f;
    } else if (t < assembled) {
        u = smooth((t - CREDIT_S) / FALL_S);
        eye[0] = farEye[0] + (hunt[0] - farEye[0]) * u + sinf(t * 1.6f) * 0.32f * thrust;
        eye[1] = farEye[1] + (hunt[1] - farEye[1]) * u + cosf(t * 1.05f) * 0.18f;
        eye[2] = farEye[2] + (hunt[2] - farEye[2]) * u;
        *fov = 33.0f + thrust * 9.0f;
    } else {
        u = smooth((t - assembled) / ROTATE_S);
        eye[0] = hunt[0] + (hero[0] - hunt[0]) * u;
        eye[1] = hunt[1] + (hero[1] - hunt[1]) * u;
        eye[2] = hunt[2] + (hero[2] - hunt[2]) * u;
        *fov = 42.0f + (31.0f - 42.0f) * u;
    }
}

int bf_win_intro_shard_count(void) { return g_on ? g_n : 0; }

int bf_win_intro_shard(int i, float *x, float *y, float *z,
                       float *rx, float *ry, float *rz,
                       float *sx, float *sy, float *sz,
                       float rgb[3], float *fade) {
    const Shard *s;
    float t = g_t, local, e, rot = 0, fd = 1;
    if (!g_on || i < 0 || i >= g_n) return 0;
    s = &g_shards[i];
    if (s->group == 0) {
        float fallP;
        if (t > CREDIT_S + 0.85f) return 0;
        if (t > CREDIT_S) fd = 1.0f - (t - CREDIT_S) / 0.85f;
        fallP = t / 1.35f;
        if (fallP < 0) fallP = 0;
        if (fallP > 1) fallP = 1;
        local = (fallP - s->delay) / (1.0f - s->delay > 0.001f ? 1.0f - s->delay : 0.001f);
    } else {
        float lt = t - (CREDIT_S - 0.25f);
        float fallP;
        if (lt < 0) return 0;
        fallP = lt / FALL_S;
        if (fallP > 1.0f) {
            fallP = 1.0f;
            rot = (lt - FALL_S) * 0.85f;
        }
        if (fallP < 0) fallP = 0;
        local = (fallP - s->delay) / (1.0f - s->delay > 0.001f ? 1.0f - s->delay : 0.001f);
        fd = lt / 0.28f;
        if (fd > 1.0f) fd = 1.0f;
    }
    if (local < 0) local = 0;
    if (local > 1) local = 1;
    e = local * local * (3.0f - 2.0f * local);
    *x = s->tx;
    *y = s->ty + s->drop * (1.0f - e);
    if (local < 1.0f) *y += sinf(local * 3.14159265f) * (1.0f - local) * 0.12f;
    *z = s->tz;
    if (rot != 0.0f) {
        float c = cosf(rot), sn = sinf(rot);
        float yr = *y * c - *z * sn;
        float zr = *y * sn + *z * c;
        *y = yr;
        *z = zr;
    }
    *rx = s->lrx + rot;
    *ry = s->lry;
    *rz = s->lrz;
    *sx = s->sx;
    *sy = s->sy;
    *sz = s->sz;
    rgb[0] = s->rgb[0];
    rgb[1] = s->rgb[1];
    rgb[2] = s->rgb[2];
    *fade = fd;
    return 1;
}
