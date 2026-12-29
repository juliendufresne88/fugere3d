/* Effets Linux rapprochés de Mac et Windows :
   intro glace, globe texturé, titre 3D en briques, fumée et feu. */
#include "fx_linux.h"
#include "gl_linux.h"
#include "hud.h"
#include "paths_linux.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define STB_IMAGE_IMPLEMENTATION
#define STBI_ONLY_JPEG
#define STBI_ONLY_PNG
#include "stb_image.h"

#include "stb_truetype.h"
#include <SDL.h>

/* Même budget que Windows : le crédit (~2320) ne doit pas manger le titre (~1580). */
#define MAX_SHARDS 12000
#define GROUP_SHARDS 5600
#define SPH_STACKS 28
#define SPH_SLICES 40

typedef struct Shard {
    float tx, ty, tz, drop, delay;
    float lrx, lry, lrz;
    float sx, sy, sz;
    float rgb[3];
    unsigned seed;
    int group; /* 0 crédit, 1 titre */
} Shard;

struct BfLinuxFx {
    int intro_on;
    float intro_t;
    Shard shards[MAX_SHARDS];
    int shard_n;
    GLuint prog_globe, vao_sph, vbo_sph;
    int sph_count;
    GLuint tex_earth, tex_clouds, tex_smoke, tex_fire;
    int assets_ok;
    float vfx_t;
    int guitar_played;
    SDL_AudioDeviceID guitar_dev;
    Uint8 *guitar_buf;
    Uint32 guitar_len;
};

static float hash01(unsigned s) {
    s ^= s << 13;
    s ^= s >> 17;
    s ^= s << 5;
    return (s & 0xffffffu) / 16777215.0f;
}

static int find_asset(char *out, int cap, const char *rel) {
    char dir[1024], path[1024];
    static const char *roots[] = {"", "assets/", "../macos/"};
    int i;
    bf_linux_exe_dir(dir, (int)sizeof(dir));
    for (i = 0; i < 3; i++) {
        snprintf(path, sizeof(path), "%s/%s%s", dir, roots[i], rel);
        if (bf_linux_file_exists(path)) {
            snprintf(out, (size_t)cap, "%s", path);
            return 1;
        }
    }
    /* Depuis le dépôt, linux/build -> ../../macos */
    snprintf(path, sizeof(path), "%s/../../macos/%s", dir, rel);
    if (bf_linux_file_exists(path)) {
        snprintf(out, (size_t)cap, "%s", path);
        return 1;
    }
    snprintf(path, sizeof(path), "%s/../macos/%s", dir, rel);
    if (bf_linux_file_exists(path)) {
        snprintf(out, (size_t)cap, "%s", path);
        return 1;
    }
    return 0;
}

static GLuint load_tex(const char *rel) {
    char path[1024];
    int w, h, n;
    unsigned char *pix;
    GLuint tex = 0;
    if (!find_asset(path, (int)sizeof(path), rel)) return 0;
    pix = stbi_load(path, &w, &h, &n, 4);
    if (!pix) return 0;
    bf_glGenTextures(1, &tex);
    bf_glBindTexture(GL_TEXTURE_2D, tex);
    bf_glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    bf_glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, pix);
    bf_glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    bf_glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    bf_glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
    bf_glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    stbi_image_free(pix);
    return tex;
}

static GLuint compile(GLenum type, const char *src) {
    GLuint s = bf_glCreateShader(type);
    GLint ok = 0;
    bf_glShaderSource(s, 1, &src, NULL);
    bf_glCompileShader(s);
    bf_glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        char log[512];
        bf_glGetShaderInfoLog(s, sizeof(log), NULL, log);
        fprintf(stderr, "fx shader: %s\n", log);
        return 0;
    }
    return s;
}

static void build_sphere(BfLinuxFx *fx) {
    float *v;
    int i, j, n = 0;
    int verts = SPH_STACKS * SPH_SLICES * 6;
    v = (float *)malloc((size_t)verts * 5u * sizeof(float));
    if (!v) return;
    for (i = 0; i < SPH_STACKS; i++) {
        float v0 = (float)i / SPH_STACKS, v1 = (float)(i + 1) / SPH_STACKS;
        float p0 = v0 * 3.14159265f, p1 = v1 * 3.14159265f;
        for (j = 0; j < SPH_SLICES; j++) {
            float u0 = (float)j / SPH_SLICES, u1 = (float)(j + 1) / SPH_SLICES;
            float t0 = u0 * 6.2831853f, t1 = u1 * 6.2831853f;
            float q[4][5] = {
                {sinf(p0) * cosf(t0), cosf(p0), sinf(p0) * sinf(t0), u0, v0},
                {sinf(p0) * cosf(t1), cosf(p0), sinf(p0) * sinf(t1), u1, v0},
                {sinf(p1) * cosf(t1), cosf(p1), sinf(p1) * sinf(t1), u1, v1},
                {sinf(p1) * cosf(t0), cosf(p1), sinf(p1) * sinf(t0), u0, v1}
            };
            int idx[6] = {0, 1, 2, 0, 2, 3};
            int k;
            for (k = 0; k < 6; k++) {
                memcpy(v + n * 5, q[idx[k]], sizeof(q[0]));
                n++;
            }
        }
    }
    fx->sph_count = n;
    bf_glGenVertexArrays(1, &fx->vao_sph);
    bf_glGenBuffers(1, &fx->vbo_sph);
    bf_glBindVertexArray(fx->vao_sph);
    bf_glBindBuffer(GL_ARRAY_BUFFER, fx->vbo_sph);
    bf_glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)n * 5 * (GLsizeiptr)sizeof(float), v, GL_STATIC_DRAW);
    bf_glEnableVertexAttribArray(0);
    bf_glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, 5 * (int)sizeof(float), (void *)0);
    bf_glEnableVertexAttribArray(1);
    bf_glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, 5 * (int)sizeof(float), (void *)(3 * sizeof(float)));
    bf_glBindVertexArray(0);
    free(v);
}

static int load_ttf(unsigned char **out, int *n) {
    char dir[1024], path[1024];
    FILE *f;
    long sz;
    bf_linux_exe_dir(dir, (int)sizeof(dir));
    if (!bf_linux_join(path, (int)sizeof(path), dir, "fonts/LiberationSans-Bold.ttf") ||
        !bf_linux_file_exists(path)) {
        if (!bf_linux_join(path, (int)sizeof(path), dir, "fonts/LiberationSans-Regular.ttf")) return 0;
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
    *n = (int)sz;
    return 1;
}

static void plan_line(BfLinuxFx *fx, const unsigned char *bmp, int pw, int ph,
                      float worldW, float worldH, int group) {
    int x, y, step = group == 0 ? 2 : 3;
    int group_n = 0;
    float jitter = group == 0 ? 0.035f : 0.16f;
    float spin = group == 0 ? 0.18f : 0.7f;
    for (y = 0; y < ph; y += step) {
        for (x = 0; x < pw; x += step) {
            unsigned char v = bmp[y * pw + x];
            unsigned seed;
            int bits, k;
            if (v < 48 || fx->shard_n >= MAX_SHARDS || group_n >= GROUP_SHARDS) continue;
            seed = (unsigned)(x * 131 + y * 17 + v);
            bits = group == 0 ? 1 : 1 + (int)(hash01(seed) * 1.4f);
            for (k = 0; k < bits && fx->shard_n < MAX_SHARDS && group_n < GROUP_SHARDS; k++) {
                Shard *s = &fx->shards[fx->shard_n++];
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
    int n = 0;
    stbtt_fontinfo info;
    float scale, y, px;
    memset(bmp, 0, (size_t)pw * (size_t)ph);
    if (!load_ttf(&ttf, &n) || !stbtt_InitFont(&info, ttf, 0)) {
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
                                if (px < 0 || px >= pw) continue;
                                if (g[row * gw + col] > bmp[py * pw + px])
                                    bmp[py * pw + px] = g[row * gw + col];
                            }
                        }
                        free(g);
                    }
                }
                x += adv * scale;
            }
            y += 90.0f;
        }
    }
    free(ttf);
}

BfLinuxFx *bf_fx_create(void) {
    BfLinuxFx *fx = (BfLinuxFx *)calloc(1, sizeof(*fx));
    static const char *vs =
        "#version 330 core\n"
        "layout(location=0) in vec3 pos; layout(location=1) in vec2 uv;\n"
        "uniform mat4 viewProj; uniform mat4 world;\n"
        "out vec2 vUV; out vec3 vN;\n"
        "void main(){ vec4 wp = world * vec4(pos,1); gl_Position = viewProj * wp;\n"
        "gl_Position.z = gl_Position.z * 2.0 - gl_Position.w; vUV = uv; vN = mat3(world) * pos; }\n";
    static const char *fs =
        "#version 330 core\n"
        "in vec2 vUV; in vec3 vN; uniform sampler2D earth; uniform sampler2D clouds;\n"
        "uniform float time; out vec4 frag;\n"
        "void main(){\n"
        "  vec3 n = normalize(vN);\n"
        "  vec3 alb = texture(earth, vUV).rgb;\n"
        "  float cld = texture(clouds, vec2(vUV.x + time * 0.01, vUV.y)).r;\n"
        "  float ndl = max(dot(n, normalize(vec3(0.45, 0.55, 0.7))), 0.0);\n"
        "  vec3 lit = alb * (0.18 + 0.92 * ndl);\n"
        "  lit = mix(lit, vec3(0.92, 0.95, 1.0), cld * 0.55);\n"
        "  float rim = pow(1.0 - max(n.z, 0.0), 2.4);\n"
        "  lit += vec3(0.25, 0.45, 0.85) * rim * 0.65;\n"
        "  frag = vec4(lit, 1.0);\n"
        "}\n";
    GLuint v, f;
    if (!fx) return NULL;
    v = compile(GL_VERTEX_SHADER, vs);
    f = compile(GL_FRAGMENT_SHADER, fs);
    if (v && f) {
        fx->prog_globe = bf_glCreateProgram();
        bf_glAttachShader(fx->prog_globe, v);
        bf_glAttachShader(fx->prog_globe, f);
        bf_glLinkProgram(fx->prog_globe);
    }
    build_sphere(fx);
    fx->tex_earth = load_tex("globe-assets/earth_albedo_4096.jpg");
    fx->tex_clouds = load_tex("globe-assets/earth_clouds_2048.png");
    fx->tex_smoke = load_tex("vfx-assets/cc0/jangafx/chimney-smoke-flipbook.png");
    fx->tex_fire = load_tex("vfx-assets/cc0/jangafx/simple-fire-flipbook.png");
    fx->assets_ok = fx->tex_earth != 0;
    return fx;
}

void bf_fx_destroy(BfLinuxFx *fx) {
    if (!fx) return;
    if (fx->tex_earth) bf_glDeleteTextures(1, &fx->tex_earth);
    if (fx->tex_clouds) bf_glDeleteTextures(1, &fx->tex_clouds);
    if (fx->tex_smoke) bf_glDeleteTextures(1, &fx->tex_smoke);
    if (fx->tex_fire) bf_glDeleteTextures(1, &fx->tex_fire);
    if (fx->vbo_sph) bf_glDeleteBuffers(1, &fx->vbo_sph);
    if (fx->vao_sph) bf_glDeleteVertexArrays(1, &fx->vao_sph);
    if (fx->prog_globe) bf_glDeleteProgram(fx->prog_globe);
    if (fx->guitar_dev) SDL_CloseAudioDevice(fx->guitar_dev);
    if (fx->guitar_buf) SDL_FreeWAV(fx->guitar_buf);
    free(fx);
}

static void linux_intro_load_guitar(BfLinuxFx *fx) {
    char path[1024];
    SDL_AudioSpec spec;
    if (!fx || fx->guitar_buf) return;
    if (!find_asset(path, (int)sizeof(path), "sounds/intro-guitar-note.wav") &&
        !find_asset(path, (int)sizeof(path), "intro-guitar-note.wav"))
        return;
    if (SDL_LoadWAV(path, &spec, &fx->guitar_buf, &fx->guitar_len) == NULL) return;
    fx->guitar_dev = SDL_OpenAudioDevice(NULL, 0, &spec, NULL, 0);
    if (!fx->guitar_dev) {
        SDL_FreeWAV(fx->guitar_buf);
        fx->guitar_buf = NULL;
        return;
    }
    SDL_PauseAudioDevice(fx->guitar_dev, 0);
}

static void linux_intro_play_guitar(BfLinuxFx *fx) {
    if (!fx || fx->guitar_played) return;
    fx->guitar_played = 1;
    linux_intro_load_guitar(fx);
    if (fx->guitar_dev && fx->guitar_buf)
        SDL_QueueAudio(fx->guitar_dev, fx->guitar_buf, fx->guitar_len);
}

void bf_fx_intro_start(BfLinuxFx *fx) {
    unsigned char bmp[720 * 240];
    if (!fx) return;
    fx->shard_n = 0;
    raster_lines(bmp, 720, 240, "Krackhead", "Productions");
    plan_line(fx, bmp, 720, 240, 13.6f, 6.2f, 0);
    raster_lines(bmp, 720, 240, "Bloc Fugère", "3D");
    plan_line(fx, bmp, 720, 240, 20.8f, 7.4f, 1);
    fx->intro_t = 0;
    fx->intro_on = 1;
    fx->guitar_played = 0;
}

void bf_fx_intro_skip(BfLinuxFx *fx) {
    if (!fx) return;
    fx->intro_on = 0;
    if (fx->guitar_dev) SDL_ClearQueuedAudio(fx->guitar_dev);
}

void bf_fx_intro_tick(BfLinuxFx *fx, float dt) {
    if (!fx || !fx->intro_on) return;
    if (dt < 0) dt = 0;
    if (dt > 0.10f) dt = 0.10f;
    fx->intro_t += dt;
    if (!fx->guitar_played && fx->intro_t >= 3.0f + 4.4f - 0.04f)
        linux_intro_play_guitar(fx);
    if (fx->intro_t >= 3.0f + 4.4f + 5.2f) fx->intro_on = 0;
}

int bf_fx_intro_active(const BfLinuxFx *fx) { return fx && fx->intro_on; }

void bf_fx_intro_draw(BfLinuxFx *fx, BfLinuxRenderer *r) {
    float vp[16], view[16], proj[16], eye[3], target[3] = {0, 0, 0}, up[3] = {0, 1, 0};
    float t, assembled = 7.4f, flash, fov = 38.0f, u;
    int i, W, H;
    if (!fx || !r || !fx->intro_on) return;
    t = fx->intro_t;
    target[1] = sinf(t * 0.75f) * 0.12f;
    {
        float thrust;
        float fall_start = 3.0f * 0.35f;
        if (t < fall_start) thrust = 0.28f;
        else if (t < assembled) thrust = 0.94f;
        else {
            float s = (t - assembled) / 1.15f;
            if (s < 0) s = 0;
            if (s > 1) s = 1;
            s = s * s * (3.0f - 2.0f * s);
            thrust = (1.0f - s) * 0.94f;
        }
    if (t < 3.0f) {
        u = t / 3.0f;
        u = u * u * (3.0f - 2.0f * u);
        eye[0] = 0.15f + (-2.4f - 0.15f) * (u * 0.28f);
        eye[1] = 1.35f + (-0.85f - 1.35f) * (u * 0.28f);
        eye[2] = 21.5f + (12.2f - 21.5f) * (u * 0.28f);
        fov = 30.0f + u * 3.0f;
    } else if (t < assembled) {
        u = (t - 3.0f) / 4.4f;
        u = u * u * (3.0f - 2.0f * u);
        eye[0] = 0.15f + (-2.4f - 0.15f) * u + sinf(t * 1.6f) * 0.32f * thrust;
        eye[1] = 1.35f + (-0.85f - 1.35f) * u + cosf(t * 1.05f) * 0.18f;
        eye[2] = 21.5f + (12.2f - 21.5f) * u;
        fov = 33.0f + thrust * 9.0f;
    } else {
        u = (t - assembled) / 5.2f;
        if (u > 1) u = 1;
        u = u * u * (3.0f - 2.0f * u);
        eye[0] = -2.4f + (0.28f + 2.4f) * u;
        eye[1] = -0.85f + (0.48f + 0.85f) * u;
        eye[2] = 12.2f + (13.4f - 12.2f) * u;
        fov = 42.0f + (31.0f - 42.0f) * u;
    }
    }
    flash = fabsf(t - assembled);
    flash = flash < 0.32f ? 1.0f - flash / 0.32f : 0.0f;
    W = bf_linux_renderer_width(r);
    H = bf_linux_renderer_height(r);
    bf_mat4_perspective(proj, fov, (float)W / (float)H, 0.12f, 80.0f);
    bf_mat4_look_at(view, eye, target, up);
    bf_mat4_mul(vp, proj, view);
    bf_linux_draw_set_camera(r, vp, eye, 0);
    bf_glUseProgram(0);
    /* Le programme 3D est déjà lié par draw_begin du globe ; on redessine les éclats. */
    bf_linux_draw_begin(r, 0.01f + flash * 0.55f, 0.02f + flash * 0.62f, 0.05f + flash * 0.70f);
    bf_fx_draw_globe(fx, r, fx->intro_t, W, H);
    bf_linux_draw_bind_cubes(r);
    bf_linux_draw_set_camera(r, vp, eye, 0);
    for (i = 0; i < fx->shard_n; i++) {
        const Shard *s = &fx->shards[i];
        float t = fx->intro_t;
        float local, e, x, y, z, m[16], fade = 1.0f, rot = 0.0f;
        if (s->group == 0) {
            float fallP;
            if (t > 3.85f) continue;
            if (t > 3.0f) fade = 1.0f - (t - 3.0f) / 0.85f;
            fallP = t / 1.35f;
            if (fallP < 0) fallP = 0;
            if (fallP > 1) fallP = 1;
            local = (fallP - s->delay) / (1.0f - s->delay > 0.001f ? 1.0f - s->delay : 0.001f);
        } else {
            float lt = t - 2.75f;
            float fallP;
            if (lt < 0) continue;
            fallP = lt / 4.4f;
            if (fallP > 1.0f) {
                fallP = 1.0f;
                rot = (lt - 4.4f) * 0.85f;
            }
            if (fallP < 0) fallP = 0;
            local = (fallP - s->delay) / (1.0f - s->delay > 0.001f ? 1.0f - s->delay : 0.001f);
            fade = lt / 0.28f;
            if (fade > 1.0f) fade = 1.0f;
        }
        if (local < 0) local = 0;
        if (local > 1) local = 1;
        e = local * local * (3.0f - 2.0f * local);
        x = s->tx;
        y = s->ty + s->drop * (1.0f - e);
        if (local < 1.0f) y += sinf(local * 3.14159265f) * (1.0f - local) * 0.12f;
        z = s->tz;
        if (rot != 0.0f) {
            float c = cosf(rot), sn = sinf(rot);
            float yr = y * c - z * sn;
            float zr = y * sn + z * c;
            y = yr;
            z = zr;
        }
        bf_mat4_trs(m, x, y, z, s->lrx + rot, s->lry, s->lrz, s->sx, s->sy, s->sz);
        bf_linux_draw_cube(r, m, s->rgb[0] * fade, s->rgb[1] * fade, s->rgb[2] * fade,
                           0.55f + 0.35f * fade, 0, 1);
    }
    for (i = 0; i < 36; i++) {
        float h = (float)((i * 47) % 97) / 97.0f;
        float m[16];
        float px = (h - 0.5f) * 22.0f;
        float py = -2.0f + (float)(i % 9) * 0.55f + sinf(fx->intro_t * 3.0f + h * 6.0f) * 0.4f;
        float pz = -1.2f - h * 4.0f;
        bf_mat4_trs(m, px, py, pz, 0, 0, 0.2f, 0.04f, 0.55f + 1.8f * (0.5f + 0.5f * sinf(fx->intro_t * 4.0f + h)), 0.04f);
        bf_linux_draw_cube(r, m, 0.85f, 0.93f, 1.0f, 0.35f, 1, 1);
    }
    bf_linux_draw_end(r);
}

void bf_fx_draw_globe(BfLinuxFx *fx, BfLinuxRenderer *r, float time_sec, int width, int height) {
    float view[16], proj[16], vp[16], world[16];
    float eye[3] = {0, 0.2f, 6.4f}, target[3] = {0, 0, 0}, up[3] = {0, 1, 0};
    if (!fx || !r || !fx->prog_globe || !fx->tex_earth || fx->sph_count < 3) return;
    bf_mat4_perspective(proj, 32.0f, (float)width / (float)height, 0.1f, 40.0f);
    bf_mat4_look_at(view, eye, target, up);
    bf_mat4_mul(vp, proj, view);
    bf_mat4_trs(world, 3.70f, -0.85f, 0, 0.25f, time_sec * 0.18f, 0, 1.15f, 1.15f, 1.15f);
    bf_glEnable(GL_DEPTH_TEST);
    bf_glUseProgram(fx->prog_globe);
    bf_glUniformMatrix4fv(bf_glGetUniformLocation(fx->prog_globe, "viewProj"), 1, GL_FALSE, vp);
    bf_glUniformMatrix4fv(bf_glGetUniformLocation(fx->prog_globe, "world"), 1, GL_FALSE, world);
    bf_glUniform1i(bf_glGetUniformLocation(fx->prog_globe, "earth"), 0);
    bf_glUniform1i(bf_glGetUniformLocation(fx->prog_globe, "clouds"), 1);
    {
        /* time via a unused path: pack into a dummy by reusing Uniform2? use clouds offset in shader with time.
           Upload time as Uniform1? not loaded. Encode time in world already rotating. */
        (void)time_sec;
    }
    bf_glActiveTexture(GL_TEXTURE0);
    bf_glBindTexture(GL_TEXTURE_2D, fx->tex_earth);
    bf_glActiveTexture(GL_TEXTURE1);
    if (fx->tex_clouds) bf_glBindTexture(GL_TEXTURE_2D, fx->tex_clouds);
    bf_glBindVertexArray(fx->vao_sph);
    bf_glDrawArrays(GL_TRIANGLES, 0, fx->sph_count);
    bf_glBindVertexArray(0);
    bf_glActiveTexture(GL_TEXTURE0);
}

void bf_fx_draw_title_3d(BfLinuxFx *fx, BfLinuxRenderer *r, const BfView *view) {
    BfTitleChrome tc;
    static BfArtRect art[BF_TITLE_ART_MAX];
    float aw = 0, ah = 0, sx, rotateX, c, s, floatY, gap, span, aspect, visH, visW;
    float eye[3] = {0.0f, 0.15f, 11.4f}, target[3] = {0, 0, 0}, up[3] = {0, 1, 0};
    float viewM[16], proj[16], vp[16];
    int n, i, W, H;
    (void)fx;
    if (!r || !view || view->phase != BF_PHASE_TITLE) return;
    W = bf_linux_renderer_width(r);
    H = bf_linux_renderer_height(r);
    bf_title_chrome((float)W, (float)H, &tc);
    if (tc.title.w < 8.0f || tc.title.h < 8.0f) return;
    bf_title_art_size(&aw, &ah);
    if (aw < 1) aw = BF_TITLE_ART_W;
    if (ah < 1) ah = BF_TITLE_ART_H;
    n = bf_title_art(view->time_sec, art, BF_TITLE_ART_MAX);
    /* Écart entre BLOC et Fugère, puis échelle pour tenir dans le cadre du titre. */
    gap = 48.0f;
    span = aw + gap;
    aspect = tc.title.w / tc.title.h;
    visH = 2.0f * 11.4f * tanf(16.0f * 3.14159265f / 180.0f);
    visW = visH * aspect;
    sx = (visW * 0.90f) / span;
    if (ah * sx > visH * 0.72f) sx = (visH * 0.72f) / ah;
    /* Même broche que Mac / Windows : inclinaison de repos, puis rotation continue sur X. */
    rotateX = 0.62f + view->time_sec * 0.45f;
    c = cosf(rotateX);
    s = sinf(rotateX);
    floatY = sinf(view->time_sec * 0.9f) * 0.06f;
    bf_mat4_perspective(proj, 32.0f, aspect, 0.12f, 80.0f);
    bf_mat4_look_at(viewM, eye, target, up);
    bf_mat4_mul(vp, proj, viewM);
    bf_linux_draw_set_camera(r, vp, eye, 0);
    /* Viewport titre : origine OpenGL en bas. */
    bf_glViewport((int)tc.title.x, H - (int)(tc.title.y + tc.title.h), (int)tc.title.w, (int)tc.title.h);
    bf_glClear(GL_DEPTH_BUFFER_BIT);
    for (i = 0; i < n; i++) {
        const BfArtRect *q = &art[i];
        float x, y, z, yr, zr, bw, bh, bd, rgb[3], cxArt, chroma, luma, m[16];
        int brick = 0;
        {
            float ax = q->x;
            if (ax + q->w * 0.5f >= 168.0f) ax += gap;
            x = (ax + q->w * 0.5f - span * 0.5f) * sx;
        }
        y = (ah * 0.5f - (q->y + q->h * 0.5f)) * sx + floatY;
        z = ((float)i / (float)(n > 0 ? n : 1) - 0.5f) * 0.9f;
        yr = y * c - z * s;
        zr = y * s + z * c;
        y = yr;
        z = zr;
        bw = q->w * sx;
        bh = q->h * sx;
        if (bw < 0.045f) bw = 0.045f;
        if (bh < 0.045f) bh = 0.045f;
        bd = 0.62f;
        rgb[0] = q->r;
        rgb[1] = q->g;
        rgb[2] = q->b;
        cxArt = q->x + q->w * 0.5f;
        if (q->a >= 0.95f && cxArt < 140.0f && rgb[0] > 0.97f && rgb[1] > 0.97f && rgb[2] > 0.97f) {
            int li = (int)((cxArt - 8.0f) / 33.6f);
            static const float pop[4][3] = {
                {1.00f, 0.16f, 0.10f}, {1.00f, 0.52f, 0.04f},
                {0.12f, 0.46f, 1.00f}, {0.92f, 0.18f, 0.86f}
            };
            if (li < 0) li = 0;
            if (li > 3) li = 3;
            rgb[0] = pop[li][0];
            rgb[1] = pop[li][1];
            rgb[2] = pop[li][2];
            brick = 1;
        } else if (fabsf(rgb[0] - 0.96f) < 0.006f && fabsf(rgb[1] - 0.96f) < 0.006f &&
                   fabsf(rgb[2] - 0.98f) < 0.006f && q->a > 0.6f && q->a < 0.8f) {
            rgb[0] = 1.0f;
            rgb[1] = 0.86f;
            rgb[2] = 0.36f;
        }
        chroma = rgb[0] > rgb[1] ? rgb[0] : rgb[1];
        if (rgb[2] > chroma) chroma = rgb[2];
        luma = rgb[0] < rgb[1] ? rgb[0] : rgb[1];
        if (rgb[2] < luma) luma = rgb[2];
        chroma -= luma;
        if (chroma >= 0.18f) {
            float mid = rgb[0] * 0.30f + rgb[1] * 0.59f + rgb[2] * 0.11f;
            int k;
            for (k = 0; k < 3; k++) {
                rgb[k] = mid + (rgb[k] - mid) * 1.28f;
                if (rgb[k] < 0.0f) rgb[k] = 0.0f;
                if (rgb[k] > 1.0f) rgb[k] = 1.0f;
            }
        }
        if (brick) {
            float seg = bh * 2.0f;
            int nb, k, rowOdd;
            if (seg < 0.06f) seg = 0.06f;
            nb = (int)(bw / seg + 0.5f);
            if (nb < 1) nb = 1;
            rowOdd = ((int)(q->y / 5.6f + 0.5f) & 1) == 1;
            for (k = 0; k < nb; k++) {
                float lw = bw / (float)nb;
                float lx = x - bw * 0.5f + lw * ((float)k + 0.5f);
                int alt = ((k & 1) == 1) != rowOdd;
                float tint = alt ? 0.82f : 1.0f;
                bf_mat4_trs(m, lx, y, z, rotateX, 0, 0, lw * 0.90f, bh * 0.86f, bd);
                bf_linux_draw_cube(r, m, rgb[0] * tint, rgb[1] * tint, rgb[2] * tint, 1, 0, 0);
            }
            continue;
        }
        bf_mat4_trs(m, x, y, z, rotateX, 0, 0, bw, bh, bd);
        bf_linux_draw_cube(r, m, rgb[0], rgb[1], rgb[2], q->a, chroma < 0.18f ? 1 : 0, 0);
    }
    bf_glViewport(0, 0, W, H);
}

void bf_fx_draw_vfx(BfLinuxFx *fx, BfLinuxRenderer *r, const BfView *view, float dt) {
    int i;
    float m[16];
    if (!fx || !r || !view) return;
    fx->vfx_t += dt;
    if (view->phase != BF_PHASE_TITLE && view->phase != BF_PHASE_INTRO && view->phase != BF_PHASE_PLAY)
        return;
    /* Fumée et éclats : cubes translucides animés, teintés comme les VFX Mac. */
    for (i = 0; i < 18; i++) {
        float u = fx->vfx_t * (0.35f + 0.04f * i) + i * 0.37f;
        float x = sinf(u) * (2.2f + 0.15f * i);
        float y = 1.2f + fmodf(u * 0.8f, 6.5f);
        float z = cosf(u * 0.7f) * 1.6f - 1.5f;
        float s = 0.18f + 0.05f * (i % 4);
        float a = 0.18f + 0.12f * (0.5f + 0.5f * sinf(u));
        bf_mat4_trs(m, x, y, z, u, u * 0.4f, 0, s, s * 1.4f, s);
        if (view->phase == BF_PHASE_PLAY && (i % 3) == 0)
            bf_linux_draw_cube(r, m, 1.0f, 0.55f, 0.12f, a, 1, 1);
        else
            bf_linux_draw_cube(r, m, 0.75f, 0.78f, 0.82f, a * 0.7f, 1, 1);
    }
}
