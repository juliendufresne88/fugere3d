/* Rendu OpenGL 3.3 : puits 3D, pièces, fantôme, aperçu, HUD, effets.
   Même scène que le client Windows D3D11. */
#include "renderer_gl.h"
#include "creatif_linux.h"
#include "fx_linux.h"
#include "gl_linux.h"
#include "hud.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_FLIES 96
#define MAX_PARTS 384
#define HUD_VERT_CAP 300000

struct BfLinuxRenderer {
    int width, height;
    GLuint prog3, prog_ui;
    GLuint vao3, vbo_cube;
    GLuint vao_ui, vbo_ui;
    GLuint font_tex;
    int cube_count;
    BfFly flies[MAX_FLIES];
    int fly_n;
    BfParticle parts[MAX_PARTS];
    BfHudVert *hud;
    int last_phase;
    float viewProj[16];
    float eye[3];
    float flash;
    BfLinuxFx *fx;
};

static const char kVS3[] =
    "#version 330 core\n"
    "layout(location=0) in vec3 pos;\n"
    "layout(location=1) in vec3 nrm;\n"
    "uniform mat4 viewProj;\n"
    "uniform mat4 world;\n"
    "out vec3 vNrm;\n"
    "void main(){\n"
    "  vec4 wp = world * vec4(pos,1.0);\n"
    "  gl_Position = viewProj * wp;\n"
    "  gl_Position.z = gl_Position.z * 2.0 - gl_Position.w;\n"
    "  vNrm = mat3(world) * nrm;\n"
    "}\n";

static const char kFS3[] =
    "#version 330 core\n"
    "in vec3 vNrm;\n"
    "uniform vec4 color;\n"
    "uniform vec4 params;\n"
    "uniform vec4 lightDir;\n"
    "uniform vec4 fillDir;\n"
    "uniform vec4 ambient;\n"
    "uniform vec4 lightColor;\n"
    "uniform vec4 cameraPos;\n"
    "uniform vec4 rimColor;\n"
    "out vec4 frag;\n"
    "void main(){\n"
    "  vec3 n = normalize(vNrm);\n"
    "  float ndl = max(dot(n, normalize(-lightDir.xyz)), 0.0);\n"
    "  float ndf = max(dot(n, normalize(-fillDir.xyz)), 0.0);\n"
    "  vec3 lit = color.rgb * (ambient.xyz + lightColor.xyz * ndl + vec3(0.16,0.15,0.13) * ndf);\n"
    "  float rim = pow(1.0 - max(dot(n, normalize(vec3(0.0, 0.35, 1.0))), 0.0), 2.2);\n"
    "  float spec = pow(max(dot(n, normalize(normalize(-lightDir.xyz) + vec3(0.0, 0.2, 1.0))), 0.0), 28.0);\n"
    "  lit += rimColor.xyz * rim * 0.55;\n"
    "  lit += lightColor.xyz * spec * 0.28;\n"
    "  if (params.x > 0.5) lit = color.rgb;\n"
    "  float a = color.a; if (params.y > 0.5) a *= 0.42;\n"
    "  lit += params.z * 0.35;\n"
    "  frag = vec4(lit, a);\n"
    "}\n";

static const char kVSUI[] =
    "#version 330 core\n"
    "layout(location=0) in vec2 pos;\n"
    "layout(location=1) in vec2 uv;\n"
    "layout(location=2) in vec4 col;\n"
    "uniform vec2 screen;\n"
    "out vec2 vUV; out vec4 vCol;\n"
    "void main(){\n"
    "  gl_Position = vec4(pos.x / screen.x * 2.0 - 1.0, 1.0 - pos.y / screen.y * 2.0, 0.0, 1.0);\n"
    "  vUV = uv; vCol = col;\n"
    "}\n";

static const char kFSUI[] =
    "#version 330 core\n"
    "in vec2 vUV; in vec4 vCol;\n"
    "uniform sampler2D fontTex;\n"
    "out vec4 frag;\n"
    "void main(){\n"
    "  vec4 c = vCol;\n"
    "  if (vUV.x >= 0.0) c.a *= texture(fontTex, vUV).a;\n"
    "  frag = c;\n"
    "}\n";

static GLuint compile(GLenum type, const char *src) {
    GLuint s = bf_glCreateShader(type);
    GLint ok = 0;
    bf_glShaderSource(s, 1, &src, NULL);
    bf_glCompileShader(s);
    bf_glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        char log[1024];
        bf_glGetShaderInfoLog(s, sizeof(log), NULL, log);
        fprintf(stderr, "shader: %s\n", log);
        bf_glDeleteShader(s);
        return 0;
    }
    return s;
}

static GLuint program(const char *vs, const char *fs) {
    GLuint v = compile(GL_VERTEX_SHADER, vs);
    GLuint f = compile(GL_FRAGMENT_SHADER, fs);
    GLuint p;
    GLint ok = 0;
    if (!v || !f) return 0;
    p = bf_glCreateProgram();
    bf_glAttachShader(p, v);
    bf_glAttachShader(p, f);
    bf_glLinkProgram(p);
    bf_glGetProgramiv(p, GL_LINK_STATUS, &ok);
    bf_glDeleteShader(v);
    bf_glDeleteShader(f);
    if (!ok) {
        char log[1024];
        bf_glGetProgramInfoLog(p, sizeof(log), NULL, log);
        fprintf(stderr, "programme: %s\n", log);
        bf_glDeleteProgram(p);
        return 0;
    }
    return p;
}

int bf_linux_renderer_create(BfLinuxRenderer **out, int width, int height) {
    BfLinuxRenderer *r;
    BfVert *mesh;
    int need;
    if (!out) return 0;
    *out = NULL;
    r = (BfLinuxRenderer *)calloc(1, sizeof(*r));
    if (!r) return 0;
    r->width = width < 2 ? 2 : width;
    r->height = height < 2 ? 2 : height;
    r->prog3 = program(kVS3, kFS3);
    r->prog_ui = program(kVSUI, kFSUI);
    if (!r->prog3 || !r->prog_ui) {
        bf_linux_renderer_destroy(r);
        return 0;
    }
    need = bf_mesh_rounded_cube(NULL, 0);
    if (need < 3) need = 3;
    mesh = (BfVert *)malloc((size_t)need * sizeof(BfVert));
    if (!mesh) {
        bf_linux_renderer_destroy(r);
        return 0;
    }
    r->cube_count = bf_mesh_rounded_cube(mesh, need);
    bf_glGenVertexArrays(1, &r->vao3);
    bf_glGenBuffers(1, &r->vbo_cube);
    bf_glBindVertexArray(r->vao3);
    bf_glBindBuffer(GL_ARRAY_BUFFER, r->vbo_cube);
    bf_glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(r->cube_count * (int)sizeof(BfVert)), mesh, GL_STATIC_DRAW);
    bf_glEnableVertexAttribArray(0);
    bf_glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, sizeof(BfVert), (void *)0);
    bf_glEnableVertexAttribArray(1);
    bf_glVertexAttribPointer(1, 3, GL_FLOAT, GL_FALSE, sizeof(BfVert), (void *)(3 * sizeof(float)));
    free(mesh);

    bf_glGenVertexArrays(1, &r->vao_ui);
    bf_glGenBuffers(1, &r->vbo_ui);
    bf_glBindVertexArray(r->vao_ui);
    bf_glBindBuffer(GL_ARRAY_BUFFER, r->vbo_ui);
    bf_glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(HUD_VERT_CAP * (int)sizeof(BfHudVert)), NULL, GL_DYNAMIC_DRAW);
    bf_glEnableVertexAttribArray(0);
    bf_glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, sizeof(BfHudVert), (void *)0);
    bf_glEnableVertexAttribArray(1);
    bf_glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, sizeof(BfHudVert), (void *)(2 * sizeof(float)));
    bf_glEnableVertexAttribArray(2);
    bf_glVertexAttribPointer(2, 4, GL_FLOAT, GL_FALSE, sizeof(BfHudVert), (void *)(4 * sizeof(float)));
    bf_glBindVertexArray(0);

    r->hud = (BfHudVert *)malloc(sizeof(BfHudVert) * HUD_VERT_CAP);
    if (!r->hud) {
        bf_linux_renderer_destroy(r);
        return 0;
    }
    *out = r;
    return 1;
}

void bf_linux_renderer_destroy(BfLinuxRenderer *r) {
    if (!r) return;
    if (r->font_tex) bf_glDeleteTextures(1, &r->font_tex);
    if (r->vbo_ui) bf_glDeleteBuffers(1, &r->vbo_ui);
    if (r->vbo_cube) bf_glDeleteBuffers(1, &r->vbo_cube);
    if (r->vao_ui) bf_glDeleteVertexArrays(1, &r->vao_ui);
    if (r->vao3) bf_glDeleteVertexArrays(1, &r->vao3);
    if (r->prog_ui) bf_glDeleteProgram(r->prog_ui);
    if (r->prog3) bf_glDeleteProgram(r->prog3);
    free(r->hud);
    free(r);
}

int bf_linux_renderer_resize(BfLinuxRenderer *r, int width, int height) {
    if (!r) return 0;
    r->width = width < 2 ? 2 : width;
    r->height = height < 2 ? 2 : height;
    return 1;
}

int bf_linux_renderer_width(const BfLinuxRenderer *r) { return r ? r->width : 0; }
int bf_linux_renderer_height(const BfLinuxRenderer *r) { return r ? r->height : 0; }

int bf_linux_renderer_set_font(BfLinuxRenderer *r, const unsigned char *rgba, int w, int h) {
    if (!r || !rgba || w < 2 || h < 2) return 0;
    if (r->font_tex) bf_glDeleteTextures(1, &r->font_tex);
    bf_glGenTextures(1, &r->font_tex);
    bf_glBindTexture(GL_TEXTURE_2D, r->font_tex);
    bf_glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    bf_glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, rgba);
    bf_glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    bf_glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    bf_glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    bf_glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    return 1;
}

void bf_linux_draw_set_camera(BfLinuxRenderer *r, const float viewProj[16],
                              const float eye[3], float flash) {
    if (!r) return;
    memcpy(r->viewProj, viewProj, sizeof(r->viewProj));
    memcpy(r->eye, eye, sizeof(r->eye));
    r->flash = flash;
}

void bf_linux_draw_begin(BfLinuxRenderer *r, float cr, float cg, float cb) {
    if (!r) return;
    bf_glViewport(0, 0, r->width, r->height);
    bf_glClearColor(cr, cg, cb, 1.0f);
    bf_glEnable(GL_DEPTH_TEST);
    bf_glDepthFunc(GL_LESS);
    bf_glDepthMask(GL_TRUE);
    bf_glEnable(GL_CULL_FACE);
    bf_glCullFace(GL_BACK);
    bf_glFrontFace(GL_CCW);
    bf_glDisable(GL_BLEND);
    bf_glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
    bf_glUseProgram(r->prog3);
    bf_glBindVertexArray(r->vao3);
}

void bf_linux_draw_cube(BfLinuxRenderer *r, const float world[16],
                        float cr, float cg, float cb, float a, int unlit, int ghost) {
    GLint loc;
    float color[4], params[4];
    float lightDir[4] = {-0.35f, -0.82f, -0.45f, 0};
    float fillDir[4] = {0.55f, -0.25f, -0.40f, 0};
    float ambient[4] = {0.28f, 0.27f, 0.26f, 0};
    float lightColor[4] = {0.96f, 0.92f, 0.84f, 0};
    float cameraPos[4] = {r->eye[0], r->eye[1], r->eye[2], 1};
    float rimColor[4] = {0.26f, 0.19f, 0.15f, 0};
    if (!r) return;
    color[0] = cr; color[1] = cg; color[2] = cb; color[3] = a;
    params[0] = unlit ? 1.0f : 0.0f;
    params[1] = ghost ? 1.0f : 0.0f;
    params[2] = params[3] = 0;
    loc = bf_glGetUniformLocation(r->prog3, "viewProj");
    bf_glUniformMatrix4fv(loc, 1, GL_FALSE, r->viewProj);
    loc = bf_glGetUniformLocation(r->prog3, "world");
    bf_glUniformMatrix4fv(loc, 1, GL_FALSE, world);
    bf_glUniform4fv(bf_glGetUniformLocation(r->prog3, "color"), 1, color);
    bf_glUniform4fv(bf_glGetUniformLocation(r->prog3, "params"), 1, params);
    bf_glUniform4fv(bf_glGetUniformLocation(r->prog3, "lightDir"), 1, lightDir);
    bf_glUniform4fv(bf_glGetUniformLocation(r->prog3, "fillDir"), 1, fillDir);
    bf_glUniform4fv(bf_glGetUniformLocation(r->prog3, "ambient"), 1, ambient);
    bf_glUniform4fv(bf_glGetUniformLocation(r->prog3, "lightColor"), 1, lightColor);
    bf_glUniform4fv(bf_glGetUniformLocation(r->prog3, "cameraPos"), 1, cameraPos);
    bf_glUniform4fv(bf_glGetUniformLocation(r->prog3, "rimColor"), 1, rimColor);
    params[2] = r->flash;
    bf_glUniform4fv(bf_glGetUniformLocation(r->prog3, "params"), 1, params);
    if (a < 0.999f || ghost) {
        bf_glEnable(GL_BLEND);
        bf_glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
        bf_glDepthMask(GL_FALSE);
    } else {
        bf_glDisable(GL_BLEND);
        bf_glDepthMask(GL_TRUE);
    }
    bf_glDrawArrays(GL_TRIANGLES, 0, r->cube_count);
}

void bf_linux_draw_hud_quads(BfLinuxRenderer *r, const void *verts, int nverts) {
    if (!r || !verts || nverts < 3) return;
    bf_glDisable(GL_DEPTH_TEST);
    bf_glDisable(GL_CULL_FACE);
    bf_glEnable(GL_BLEND);
    bf_glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    bf_glUseProgram(r->prog_ui);
    bf_glUniform2f(bf_glGetUniformLocation(r->prog_ui, "screen"), (float)r->width, (float)r->height);
    bf_glUniform1i(bf_glGetUniformLocation(r->prog_ui, "fontTex"), 0);
    bf_glActiveTexture(GL_TEXTURE0);
    if (r->font_tex) bf_glBindTexture(GL_TEXTURE_2D, r->font_tex);
    bf_glBindVertexArray(r->vao_ui);
    bf_glBindBuffer(GL_ARRAY_BUFFER, r->vbo_ui);
    bf_glBufferSubData(GL_ARRAY_BUFFER, 0, (GLsizeiptr)nverts * (GLsizeiptr)sizeof(BfHudVert), verts);
    bf_glDrawArrays(GL_TRIANGLES, 0, nverts);
    bf_glBindVertexArray(0);
}

void bf_linux_draw_bind_cubes(BfLinuxRenderer *r) {
    if (!r) return;
    bf_glUseProgram(r->prog3);
    bf_glBindVertexArray(r->vao3);
    bf_glEnable(GL_DEPTH_TEST);
}

void bf_linux_draw_end(BfLinuxRenderer *r) {
    (void)r;
    bf_glBindVertexArray(0);
    bf_glUseProgram(0);
}

static void spawn_clear(BfLinuxRenderer *r, BfGame *g) {
    int n = bf_event_cell_count(g);
    int i;
    for (i = 0; i < n; i++) {
        int col = 0, row = 0, piece = 1;
        float rgb[3], x, y, z;
        bf_event_cell(g, i, &col, &row, &piece);
        if (r->fly_n < MAX_FLIES) {
            bf_fly_init(&r->flies[r->fly_n], col, row, piece, col * 17 + row * 9 + i);
            r->fly_n++;
        }
        bf_palette(0, piece > 0 ? piece : 1, rgb);
        bf_cell_origin(col, row, &x, &y, &z);
        bf_particle_burst(r->parts, MAX_PARTS, x, y, z, rgb[0], rgb[1], rgb[2], col + row * 10, 12);
    }
}

void bf_linux_renderer_event(BfLinuxRenderer *r, BfGame *g) {
    if (!r || !g) return;
    if (bf_event_type(g) == BF_EVT_CLEAR) spawn_clear(r, g);
}

static void step_fx(BfLinuxRenderer *r, float dt) {
    int i, w = 0;
    for (i = 0; i < r->fly_n; i++) {
        if (!bf_fly_step(&r->flies[i], dt)) r->flies[w++] = r->flies[i];
    }
    r->fly_n = w;
    bf_particle_integrate(r->parts, MAX_PARTS, dt);
}

static void fill_camera(BfLinuxRenderer *r, BfGame *g, const BfView *view) {
    float eye[3], target[3], up[3], fov = 42.0f;
    float viewM[16], proj[16], vp[16];
    BfRect field, next;
    int playing = view->phase == BF_PHASE_PLAY || view->phase == BF_PHASE_PAUSE || view->phase == BF_PHASE_OVER;
    bf_hud_holes(view, (float)r->width, (float)r->height, &field, &next);
    (void)next;
    if (playing && field.w > 8.0f) {
        bf_camera_playfield(g, (float)r->width, (float)r->height, &field, eye, target, up, &fov, proj);
    } else {
        bf_camera_look(g, eye, target, up, &fov);
        bf_mat4_perspective(proj, fov, (float)r->width / (float)r->height, 0.12f, 160.0f);
    }
    bf_mat4_look_at(viewM, eye, target, up);
    bf_mat4_mul(vp, proj, viewM);
    bf_linux_draw_set_camera(r, vp, eye, view->flash);
}

static void draw_well(BfLinuxRenderer *r) {
    float m[16];
    float cell = BF_CELL;
    float x0 = (0.0f - 4.5f) * cell;
    float x1 = (9.0f - 4.5f) * cell;
    float yMid = 10.2f, yH = 22.5f, zMid = -0.15f, zD = 1.40f;
    float wallX = 0.55f;
    float leftInner = x0 - 0.70f;
    float rightInner = x1 + 0.70f;
    float xW = (rightInner - leftInner) + wallX;
    bf_mat4_trs(m, 0, yMid, -0.85f, 0, 0, 0, 12.2f, yH, 0.40f);
    bf_linux_draw_cube(r, m, 0.012f, 0.012f, 0.016f, 1, 1, 0);
    bf_mat4_trs(m, leftInner, yMid, zMid, 0, 0, 0, wallX, yH, zD);
    bf_linux_draw_cube(r, m, 0.012f, 0.012f, 0.016f, 1, 1, 0);
    bf_mat4_trs(m, rightInner, yMid, zMid, 0, 0, 0, wallX, yH, zD);
    bf_linux_draw_cube(r, m, 0.012f, 0.012f, 0.016f, 1, 1, 0);
    bf_mat4_trs(m, 0, yMid + yH * 0.5f, zMid, 0, 0, 0, xW, 0.55f, zD);
    bf_linux_draw_cube(r, m, 0.012f, 0.012f, 0.016f, 1, 1, 0);
    bf_mat4_trs(m, 0, yMid - yH * 0.5f, zMid, 0, 0, 0, xW, 0.55f, zD);
    bf_linux_draw_cube(r, m, 0.012f, 0.012f, 0.016f, 1, 1, 0);
    bf_mat4_trs(m, 0, -1.08f, 0.55f, 0, 0, 0, 14.4f, 0.42f, 7.6f);
    bf_linux_draw_cube(r, m, 0.40f, 0.08f, 0.06f, 1, 0, 0);
}

static void draw_block_at(BfLinuxRenderer *r, int col, int row, int piece, int level, int ghost) {
    float ox, oy, oz, m[16], rgb[3];
    bf_cell_origin(col, row, &ox, &oy, &oz);
    bf_palette(level, piece > 0 ? piece : 1, rgb);
    if (ghost) {
        bf_mat4_trs(m, ox, oy, oz, 0, 0, 0, 0.92f, 0.92f, 0.92f);
        bf_linux_draw_cube(r, m, 0.88f, 0.90f, 0.94f, 0.55f, 1, 1);
    } else {
        bf_mat4_trs(m, ox, oy, oz, 0, 0, 0, 1.0f, 1.0f, 1.0f);
        bf_linux_draw_cube(r, m, rgb[0], rgb[1], rgb[2], 1, 0, 0);
    }
}

static void draw_board(BfLinuxRenderer *r, BfGame *g, const BfView *view) {
    int x, y, i, n, gn;
    int xs[4], ys[4], gxs[4], gys[4];
    int playing = view->phase == BF_PHASE_PLAY || view->phase == BF_PHASE_PAUSE || view->phase == BF_PHASE_OVER;
    if (!playing) return;
    for (y = 0; y < BF_ROWS; y++) {
        for (x = 0; x < BF_COLS; x++) {
            int piece = bf_board(g, x, y);
            if (piece) draw_block_at(r, x, y, piece, view->level, 0);
        }
    }
    if (view->active_on) {
        n = bf_active_cells(g, xs, ys);
        gn = bf_ghost_cells(g, gxs, gys);
        for (i = 0; i < gn; i++) {
            int k, overlap = 0;
            for (k = 0; k < n; k++)
                if (gxs[i] == xs[k] && gys[i] == ys[k]) overlap = 1;
            if (!overlap) draw_block_at(r, gxs[i], gys[i], view->active_piece, view->level, 1);
        }
        for (i = 0; i < n; i++)
            draw_block_at(r, xs[i], ys[i], view->active_piece, view->level, 0);
    }
}

static void draw_fx(BfLinuxRenderer *r, const BfView *view) {
    int i;
    float m[16], rgb[3];
    for (i = 0; i < r->fly_n; i++) {
        BfFly *f = &r->flies[i];
        bf_palette(view->level, f->piece > 0 ? f->piece : 1, rgb);
        bf_mat4_trs(m, f->x, f->y, f->z, f->age * f->spin, 0, f->age * 1.4f, 0.92f, 0.92f, 0.92f);
        bf_linux_draw_cube(r, m, rgb[0], rgb[1], rgb[2], 0.85f, 0, 0);
    }
    for (i = 0; i < MAX_PARTS; i++) {
        BfParticle *p = &r->parts[i];
        float s;
        if (p->life <= 0.0f) continue;
        s = p->size > 0.05f ? p->size : 0.18f;
        bf_mat4_trs(m, p->x, p->y, p->z, 0, 0, 0, s, s, s);
        bf_linux_draw_cube(r, m, p->r, p->g, p->b, p->life / (p->maxlife > 0.01f ? p->maxlife : 1.0f), 1, 0);
    }
}

static void draw_next(BfLinuxRenderer *r, const BfView *view) {
    BfRect field, next;
    float proj[16], viewM[16], vp[16];
    float eye[3] = {0, 0, 8.5f}, target[3] = {0, 0, 0}, up[3] = {0, 1, 0};
    int xs[4], ys[4], i, n;
    float minx = 9, maxx = -9, miny = 9, maxy = -9, cx, cy;
    if (view->next0 < 1) return;
    bf_hud_holes(view, (float)r->width, (float)r->height, &field, &next);
    if (next.w < 8.0f || next.h < 8.0f) return;
    n = bf_piece_cells(view->next0, 0, xs, ys);
    for (i = 0; i < n; i++) {
        if ((float)xs[i] < minx) minx = (float)xs[i];
        if ((float)xs[i] > maxx) maxx = (float)xs[i];
        if ((float)ys[i] < miny) miny = (float)ys[i];
        if ((float)ys[i] > maxy) maxy = (float)ys[i];
    }
    cx = (minx + maxx) * 0.5f;
    cy = (miny + maxy) * 0.5f;
    bf_mat4_perspective_rect(proj, 35.0f, 0.12f, 40.0f, (float)r->width, (float)r->height,
                             next.x, next.y, next.w, next.h);
    bf_mat4_look_at(viewM, eye, target, up);
    bf_mat4_mul(vp, proj, viewM);
    bf_linux_draw_set_camera(r, vp, eye, 0);
    for (i = 0; i < n; i++) {
        float m[16], rgb[3];
        bf_palette(view->level, view->next0, rgb);
        bf_mat4_trs(m, ((float)xs[i] - cx) * 0.95f, ((float)ys[i] - cy) * 0.95f, 0,
                    0.35f, view->time_sec * 0.6f, 0, 0.9f, 0.9f, 0.9f);
        bf_linux_draw_cube(r, m, rgb[0], rgb[1], rgb[2], 1, 0, 0);
    }
}

static void draw_intro_actor(BfLinuxRenderer *r, const BfView *view) {
    BfPart parts[96];
    int n, i, who;
    float m[16];
    if (view->phase != BF_PHASE_INTRO && view->phase != BF_PHASE_TITLE) return;
    who = view->phase == BF_PHASE_INTRO ? view->intro_character : view->selected_character;
    if (who <= 0) return;
    n = bf_character_parts(who, view->pose, view->time_sec, view->pose_t, view->speech_face, parts, 96);
    for (i = 0; i < n; i++) {
        bf_mat4_trs(m, parts[i].x, parts[i].y + (view->phase == BF_PHASE_TITLE ? 2.0f : 8.0f),
                    parts[i].z, 0, view->intro_spin, 0,
                    parts[i].sx, parts[i].sy, parts[i].sz);
        bf_linux_draw_cube(r, m, parts[i].r, parts[i].g, parts[i].b, 1, 0, 0);
    }
}

static void draw_hud(BfLinuxRenderer *r, BfGame *g, const BfView *view) {
    int nv;
    if (!r->hud) return;
    nv = bf_hud_build(g, view, (float)r->width, (float)r->height, r->hud, HUD_VERT_CAP);
    nv = bf_linux_creatif_draw(view, (float)r->width, (float)r->height, r->hud, HUD_VERT_CAP, nv);
    /* Survit à -DNDEBUG : journalise, sans faire planter le jeu. */
    (void)bf_hud_signaler_plafond();
    (void)bf_linux_creatif_signaler_plafond();
    if (bf_quads_perdus() != 0)
        fprintf(stderr, "plafond chutes : %d quad(s) perdu(s)\n", bf_quads_perdus());
    if (bf_logo_art_perdus() != 0)
        fprintf(stderr, "plafond logo : %d rectangle(s) perdu(s)\n", bf_logo_art_perdus());
    bf_linux_draw_hud_quads(r, r->hud, nv);
}

void bf_linux_renderer_set_fx(BfLinuxRenderer *r, void *fx) {
    if (r) r->fx = (BfLinuxFx *)fx;
}

void bf_linux_renderer_frame(BfLinuxRenderer *r, BfGame *g, const BfView *view, float dt_sec) {
    float rgb[3];
    if (!r || !g || !view) return;
    if (dt_sec < 0) dt_sec = 0;
    if (dt_sec > 0.05f) dt_sec = 0.05f;
    if (view->phase != r->last_phase && view->phase == BF_PHASE_TITLE) {
        r->fly_n = 0;
        memset(r->parts, 0, sizeof(r->parts));
    }
    r->last_phase = view->phase;
    step_fx(r, dt_sec);
    bf_palette(view->phase == BF_PHASE_TITLE ? 0 : view->level, 3, rgb);
    fill_camera(r, g, view);
    if (r->fx && bf_fx_intro_active(r->fx)) {
        bf_fx_intro_draw(r->fx, r);
        return;
    }
    bf_linux_draw_begin(r, 0.04f + rgb[0] * 0.05f, 0.045f + rgb[1] * 0.05f, 0.07f + rgb[2] * 0.06f);
    if (r->fx && (view->phase == BF_PHASE_TITLE || view->phase == BF_PHASE_INTRO))
        bf_fx_draw_globe(r->fx, r, view->time_sec, r->width, r->height);
    bf_glUseProgram(r->prog3);
    bf_glBindVertexArray(r->vao3);
    draw_well(r);
    draw_intro_actor(r, view);
    draw_board(r, g, view);
    draw_fx(r, view);
    if (r->fx) bf_fx_draw_vfx(r->fx, r, view, dt_sec);
    bf_glUseProgram(r->prog3);
    bf_glBindVertexArray(r->vao3);
    draw_next(r, view);
    draw_hud(r, g, view);
    /* Le titre 3D Windows passe devant le HUD, dans le cadre du logo. */
    if (r->fx) {
        bf_linux_draw_bind_cubes(r);
        bf_fx_draw_title_3d(r->fx, r, view);
    }
    bf_linux_draw_end(r);
}

int bf_linux_renderer_screenshot(BfLinuxRenderer *r, const char *path) {
    unsigned char *pix, *flip;
    FILE *f;
    int y, w, h;
    if (!r || !path) return 0;
    w = r->width;
    h = r->height;
    pix = (unsigned char *)malloc((size_t)w * (size_t)h * 4u);
    flip = (unsigned char *)malloc((size_t)w * 4u);
    if (!pix || !flip) {
        free(pix);
        free(flip);
        return 0;
    }
    bf_glReadPixels(0, 0, w, h, GL_RGBA, GL_UNSIGNED_BYTE, pix);
    for (y = 0; y < h / 2; y++) {
        unsigned char *a = pix + (size_t)y * (size_t)w * 4u;
        unsigned char *b = pix + (size_t)(h - 1 - y) * (size_t)w * 4u;
        memcpy(flip, a, (size_t)w * 4u);
        memcpy(a, b, (size_t)w * 4u);
        memcpy(b, flip, (size_t)w * 4u);
    }
    f = fopen(path, "wb");
    if (!f) {
        free(pix);
        free(flip);
        return 0;
    }
    fprintf(f, "P6\n%d %d\n255\n", w, h);
    for (y = 0; y < w * h; y++) fwrite(pix + y * 4, 1, 3, f);
    fclose(f);
    free(pix);
    free(flip);
    return 1;
}
