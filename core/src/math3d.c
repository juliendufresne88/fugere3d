#include "blocfugeur.h"

#include <math.h>
#include <string.h>

static float bf_radians(float deg) { return deg * 0.01745329251f; }

static void bf_zero(float m[16]) { memset(m, 0, 16 * sizeof(float)); }

void bf_mat4_mul(float out[16], const float a[16], const float b[16]) {
    float r[16];
    int c, row;
    for (c = 0; c < 4; c++) {
        for (row = 0; row < 4; row++) {
            r[c * 4 + row] =
                a[0 * 4 + row] * b[c * 4 + 0] +
                a[1 * 4 + row] * b[c * 4 + 1] +
                a[2 * 4 + row] * b[c * 4 + 2] +
                a[3 * 4 + row] * b[c * 4 + 3];
        }
    }
    memcpy(out, r, sizeof(r));
}

void bf_mat4_perspective(float m[16], float fov_deg, float aspect, float znear, float zfar) {
    float f;
    bf_zero(m);
    if (aspect < 0.01f) aspect = 0.01f;
    f = 1.0f / tanf(bf_radians(fov_deg) * 0.5f);
    m[0] = f / aspect;
    m[5] = f;
    m[10] = zfar / (znear - zfar);
    m[11] = -1.0f;
    m[14] = (zfar * znear) / (znear - zfar);
}

void bf_mat4_perspective_rect(float m[16], float fov_deg, float znear, float zfar,
                              float fb_w, float fb_h,
                              float rect_x, float rect_y, float rect_w, float rect_h)
{
    float aspect, sx, sy, ox, oy, n[16], p[16];
    if (fb_w < 1.0f) fb_w = 1.0f;
    if (fb_h < 1.0f) fb_h = 1.0f;
    if (rect_w < 1.0f) rect_w = 1.0f;
    if (rect_h < 1.0f) rect_h = 1.0f;
    aspect = rect_w / rect_h;
    bf_mat4_perspective(p, fov_deg, aspect, znear, zfar);
    /* NDC x : -1 gauche .. +1 droite. NDC y : -1 bas .. +1 haut.
       Rectangle UI : origine en haut à gauche, y vers le bas. */
    sx = rect_w / fb_w;
    sy = rect_h / fb_h;
    ox = (rect_x + rect_w * 0.5f) / fb_w * 2.0f - 1.0f;
    oy = 1.0f - (rect_y + rect_h * 0.5f) / fb_h * 2.0f;
    bf_zero(n);
    n[0] = sx;
    n[5] = sy;
    n[10] = 1.0f;
    n[12] = ox;
    n[13] = oy;
    n[15] = 1.0f;
    bf_mat4_mul(m, n, p);
}

void bf_mat4_look_at(float m[16], const float eye[3], const float target[3], const float up[3]) {
    float zx, zy, zz, xx, xy, xz, yx, yy, yz, len;
    bf_zero(m);
    zx = eye[0] - target[0];
    zy = eye[1] - target[1];
    zz = eye[2] - target[2];
    len = sqrtf(zx * zx + zy * zy + zz * zz);
    if (len < 1e-6f) len = 1.0f;
    zx /= len;
    zy /= len;
    zz /= len;
    xx = up[1] * zz - up[2] * zy;
    xy = up[2] * zx - up[0] * zz;
    xz = up[0] * zy - up[1] * zx;
    len = sqrtf(xx * xx + xy * xy + xz * xz);
    if (len < 1e-6f) len = 1.0f;
    xx /= len;
    xy /= len;
    xz /= len;
    yx = zy * xz - zz * xy;
    yy = zz * xx - zx * xz;
    yz = zx * xy - zy * xx;
    m[0] = xx;
    m[1] = yx;
    m[2] = zx;
    m[4] = xy;
    m[5] = yy;
    m[6] = zy;
    m[8] = xz;
    m[9] = yz;
    m[10] = zz;
    m[12] = -(xx * eye[0] + xy * eye[1] + xz * eye[2]);
    m[13] = -(yx * eye[0] + yy * eye[1] + yz * eye[2]);
    m[14] = -(zx * eye[0] + zy * eye[1] + zz * eye[2]);
    m[15] = 1.0f;
}

static void rot_x(float m[16], float a) {
    float c = cosf(a), s = sinf(a);
    bf_zero(m);
    m[0] = 1;
    m[5] = c;
    m[6] = s;
    m[9] = -s;
    m[10] = c;
    m[15] = 1;
}

static void rot_y(float m[16], float a) {
    float c = cosf(a), s = sinf(a);
    bf_zero(m);
    m[0] = c;
    m[2] = -s;
    m[5] = 1;
    m[8] = s;
    m[10] = c;
    m[15] = 1;
}

static void rot_z(float m[16], float a) {
    float c = cosf(a), s = sinf(a);
    bf_zero(m);
    m[0] = c;
    m[1] = s;
    m[4] = -s;
    m[5] = c;
    m[10] = 1;
    m[15] = 1;
}

void bf_mat4_trs(float m[16], float tx, float ty, float tz,
                 float rx, float ry, float rz,
                 float sx, float sy, float sz) {
    float s[16], rzm[16], rym[16], rxm[16], t[16];
    float a[16], b[16];
    bf_zero(s);
    s[0] = sx;
    s[5] = sy;
    s[10] = sz;
    s[15] = 1;
    rot_z(rzm, rz);
    rot_x(rxm, rx);
    rot_y(rym, ry);
    bf_zero(t);
    t[0] = t[5] = t[10] = t[15] = 1;
    t[12] = tx;
    t[13] = ty;
    t[14] = tz;
    /* T * Ry * Rx * Rz * S */
    bf_mat4_mul(a, rzm, s);
    bf_mat4_mul(b, rxm, a);
    bf_mat4_mul(a, rym, b);
    bf_mat4_mul(m, t, a);
}

void bf_cell_origin(int col, int row, float *x, float *y, float *z) {
    *x = ((float)col - 4.5f) * BF_CELL;
    *y = (float)row * BF_CELL;
    *z = 0.0f;
}

void bf_fly_init(BfFly *f, int col, int row, int piece, int salt) {
    int s = salt < 0 ? -salt : salt;
    bf_cell_origin(col, row, &f->x, &f->y, &f->z);
    f->vx = (float)((s % 7) - 3) * 1.35f;
    f->vy = 2.4f + (float)(s % 5) * 0.38f;
    f->vz = 18.0f + (float)(s % 4) * 1.6f;
    f->age = 0;
    f->spin = 2.0f + (float)(s % 5);
    f->piece = piece;
}

int bf_fly_step(BfFly *f, float dt) {
    if (dt < 0) dt = 0;
    f->age += dt;
    f->vy -= 5.5f * dt;
    f->x += f->vx * dt;
    f->y += f->vy * dt;
    f->z += f->vz * dt;
    return f->age >= 0.30f;
}

static uint32_t mixhash(uint32_t x) {
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    return x ? x : 0xA341316Cu;
}

int bf_particle_burst(BfParticle *ps, int cap, float x, float y, float z,
                      float r, float g, float b, int salt, int add) {
    int spawned = 0;
    int i, slot;
    uint32_t h;
    if (!ps || cap <= 0 || add <= 0) return 0;
    h = (uint32_t)(salt < 0 ? -salt : salt) * 747796405u + 2891336453u;
    slot = 0;
    for (i = 0; i < add; i++) {
        float rx, ry, rz, sp;
        while (slot < cap && ps[slot].life > 0.0f) slot++;
        if (slot >= cap) break;
        h = mixhash(h + (uint32_t)i * 668u);
        rx = ((h & 1023) / 1023.0f) * 2.0f - 1.0f;
        h = mixhash(h);
        ry = ((h & 1023) / 1023.0f) * 2.0f - 1.0f;
        h = mixhash(h);
        rz = 0.35f + ((h & 1023) / 1023.0f);
        sp = 7.0f + (float)((h >> 12) & 7);
        ps[slot].x = x;
        ps[slot].y = y;
        ps[slot].z = z;
        ps[slot].vx = rx * sp;
        ps[slot].vy = ry * sp * 0.8f + 2.0f;
        ps[slot].vz = rz * sp;
        ps[slot].maxlife = 0.55f + (float)((h >> 8) & 7) * 0.08f;
        ps[slot].life = ps[slot].maxlife;
        ps[slot].r = r;
        ps[slot].g = g;
        ps[slot].b = b;
        ps[slot].size = 0.08f + (float)((h >> 4) & 7) * 0.015f;
        spawned++;
        slot++;
    }
    return spawned;
}

void bf_particle_integrate(BfParticle *ps, int cap, float dt) {
    int i;
    if (!ps || dt <= 0) return;
    for (i = 0; i < cap; i++) {
        if (ps[i].life <= 0.0f) continue;
        ps[i].vy -= 14.0f * dt;
        ps[i].x += ps[i].vx * dt;
        ps[i].y += ps[i].vy * dt;
        ps[i].z += ps[i].vz * dt;
        ps[i].life -= dt;
        if (ps[i].life < 0.0f) ps[i].life = 0.0f;
    }
}
