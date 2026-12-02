#include "blocfugeur.h"

#include <math.h>

#define BF_R 0.12f
#define BF_H (0.5f - BF_R)

static BfVert mkv(float x, float y, float z, float nx, float ny, float nz) {
    float len = sqrtf(nx * nx + ny * ny + nz * nz);
    BfVert v;
    if (len < 1e-8f) len = 1.0f;
    v.x = x;
    v.y = y;
    v.z = z;
    v.nx = nx / len;
    v.ny = ny / len;
    v.nz = nz / len;
    return v;
}

static void emit_outward(BfVert *o, int *n, int cap, BfVert a, BfVert b, BfVert c) {
    float cx = (a.x + b.x + c.x) / 3.0f;
    float cy = (a.y + b.y + c.y) / 3.0f;
    float cz = (a.z + b.z + c.z) / 3.0f;
    float e1x = b.x - a.x, e1y = b.y - a.y, e1z = b.z - a.z;
    float e2x = c.x - a.x, e2y = c.y - a.y, e2z = c.z - a.z;
    float nx = e1y * e2z - e1z * e2y;
    float ny = e1z * e2x - e1x * e2z;
    float nz = e1x * e2y - e1y * e2x;
    BfVert p0, p1, p2;
    if (nx * nx + ny * ny + nz * nz < 1e-12f) return;
    if (nx * cx + ny * cy + nz * cz < 0) {
        p0 = a;
        p1 = c;
        p2 = b;
    } else {
        p0 = a;
        p1 = b;
        p2 = c;
    }
    if (o && *n + 3 <= cap) {
        o[*n] = p0;
        o[*n + 1] = p1;
        o[*n + 2] = p2;
    }
    *n += 3;
}

static void emit_face(BfVert *o, int *n, int cap,
                      float ax, float ay, float az,
                      float bx, float by, float bz,
                      float cx, float cy, float cz,
                      float dx, float dy, float dz,
                      float nx, float ny, float nz) {
    emit_outward(o, n, cap,
                 mkv(ax, ay, az, nx, ny, nz),
                 mkv(bx, by, bz, nx, ny, nz),
                 mkv(cx, cy, cz, nx, ny, nz));
    emit_outward(o, n, cap,
                 mkv(ax, ay, az, nx, ny, nz),
                 mkv(cx, cy, cz, nx, ny, nz),
                 mkv(dx, dy, dz, nx, ny, nz));
}

static void edge_point(int along, int axisA, int signA, int axisB, int signB,
                       float ang, float t, float p[3], float nrm[3]) {
    float ca = cosf(ang), sa = sinf(ang);
    p[0] = p[1] = p[2] = 0;
    nrm[0] = nrm[1] = nrm[2] = 0;
    p[along] = t;
    p[axisB] = (float)signB * BF_H + (float)signB * BF_R * ca;
    p[axisA] = (float)signA * BF_H + (float)signA * BF_R * sa;
    nrm[axisB] = (float)signB * ca;
    nrm[axisA] = (float)signA * sa;
}

int bf_mesh_rounded_cube(BfVert *out, int cap) {
    const int seg = 3;
    int n = 0;
    int axis, sa, sb, i, j, sx, sy, sz;
    const float h = BF_H;
    const float o = 0.5f;

    emit_face(out, &n, cap, -h, -h, o, h, -h, o, h, h, o, -h, h, o, 0, 0, 1);
    emit_face(out, &n, cap, h, -h, -o, -h, -h, -o, -h, h, -o, h, h, -o, 0, 0, -1);
    emit_face(out, &n, cap, o, -h, h, o, -h, -h, o, h, -h, o, h, h, 1, 0, 0);
    emit_face(out, &n, cap, -o, -h, -h, -o, -h, h, -o, h, h, -o, h, -h, -1, 0, 0);
    emit_face(out, &n, cap, -h, o, h, h, o, h, h, o, -h, -h, o, -h, 0, 1, 0);
    emit_face(out, &n, cap, -h, -o, -h, h, -o, -h, h, -o, h, -h, -o, h, 0, -1, 0);

    for (axis = 0; axis < 3; axis++) {
        int axisA = (axis + 1) % 3;
        int axisB = (axis + 2) % 3;
        for (sa = -1; sa <= 1; sa += 2) {
            for (sb = -1; sb <= 1; sb += 2) {
                for (i = 0; i < seg; i++) {
                    float a0 = (float)i / (float)seg * 1.5707963f;
                    float a1 = (float)(i + 1) / (float)seg * 1.5707963f;
                    float t0 = -h, t1 = h;
                    float p00[3], n00[3], p10[3], n10[3], p11[3], n11[3], p01[3], n01[3];
                    edge_point(axis, axisA, sa, axisB, sb, a0, t0, p00, n00);
                    edge_point(axis, axisA, sa, axisB, sb, a1, t0, p10, n10);
                    edge_point(axis, axisA, sa, axisB, sb, a1, t1, p11, n11);
                    edge_point(axis, axisA, sa, axisB, sb, a0, t1, p01, n01);
                    emit_outward(out, &n, cap,
                                 mkv(p00[0], p00[1], p00[2], n00[0], n00[1], n00[2]),
                                 mkv(p10[0], p10[1], p10[2], n10[0], n10[1], n10[2]),
                                 mkv(p11[0], p11[1], p11[2], n11[0], n11[1], n11[2]));
                    emit_outward(out, &n, cap,
                                 mkv(p00[0], p00[1], p00[2], n00[0], n00[1], n00[2]),
                                 mkv(p11[0], p11[1], p11[2], n11[0], n11[1], n11[2]),
                                 mkv(p01[0], p01[1], p01[2], n01[0], n01[1], n01[2]));
                }
            }
        }
    }

    for (sx = -1; sx <= 1; sx += 2) {
        for (sy = -1; sy <= 1; sy += 2) {
            for (sz = -1; sz <= 1; sz += 2) {
                for (i = 0; i < seg; i++) {
                    for (j = 0; j < seg; j++) {
                        float u0 = (float)i / (float)seg * 1.5707963f;
                        float u1 = (float)(i + 1) / (float)seg * 1.5707963f;
                        float v0 = (float)j / (float)seg * 1.5707963f;
                        float v1 = (float)(j + 1) / (float)seg * 1.5707963f;
                        float angs[4][2] = {{u0, v0}, {u1, v0}, {u1, v1}, {u0, v1}};
                        BfVert vs[4];
                        int k;
                        for (k = 0; k < 4; k++) {
                            float ax = angs[k][0], ay = angs[k][1];
                            float dx = cosf(ax) * cosf(ay);
                            float dy = sinf(ay);
                            float dz = sinf(ax) * cosf(ay);
                            float px = (float)sx * h + (float)sx * BF_R * dx;
                            float py = (float)sy * h + (float)sy * BF_R * dy;
                            float pz = (float)sz * h + (float)sz * BF_R * dz;
                            vs[k] = mkv(px, py, pz, (float)sx * dx, (float)sy * dy, (float)sz * dz);
                        }
                        emit_outward(out, &n, cap, vs[0], vs[1], vs[2]);
                        emit_outward(out, &n, cap, vs[0], vs[2], vs[3]);
                    }
                }
            }
        }
    }
    return n;
}
