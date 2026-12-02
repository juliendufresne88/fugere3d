#include "blocfugeur.h"

#include <math.h>

static int addp(BfPart *o, int n, int cap, float x, float y, float z, float sx, float sy, float sz,
                float r, float g, float b) {
    if (!o || n >= cap) return n + 1;
    o[n].x = x;
    o[n].y = y;
    o[n].z = z;
    o[n].sx = sx;
    o[n].sy = sy;
    o[n].sz = sz;
    o[n].r = r;
    o[n].g = g;
    o[n].b = b;
    return n + 1;
}

static int human_base(BfPart *o, int n, int cap, float bob, float skinr, float sking, float skinb,
                      float coat_r, float coat_g, float coat_b, float pant_r, float pant_g, float pant_b) {
    n = addp(o, n, cap, -0.16f, 0.38f + bob, 0, 0.16f, 0.36f, 0.16f, pant_r, pant_g, pant_b);
    n = addp(o, n, cap, 0.16f, 0.38f + bob, 0, 0.16f, 0.36f, 0.16f, pant_r, pant_g, pant_b);
    n = addp(o, n, cap, -0.16f, 0.08f, 0.02f, 0.18f, 0.12f, 0.24f, 0.35f, 0.22f, 0.12f);
    n = addp(o, n, cap, 0.16f, 0.08f, 0.02f, 0.18f, 0.12f, 0.24f, 0.35f, 0.22f, 0.12f);
    n = addp(o, n, cap, 0, 0.95f + bob, 0, 0.52f, 0.58f, 0.32f, coat_r, coat_g, coat_b);
    n = addp(o, n, cap, 0, 1.48f + bob, 0.02f, 0.34f, 0.34f, 0.32f, skinr, sking, skinb);
    n = addp(o, n, cap, -0.34f, 0.95f + bob, 0, 0.14f, 0.42f, 0.14f, coat_r * 0.85f, coat_g * 0.85f, coat_b * 0.85f);
    n = addp(o, n, cap, 0.34f, 0.95f + bob, 0, 0.14f, 0.42f, 0.14f, coat_r * 0.85f, coat_g * 0.85f, coat_b * 0.85f);
    return n;
}

static int hugo(BfPart *o, int cap, float anim, float local_t) {
    float bob = sinf(anim * 2.4f) * 0.04f + local_t * 0.02f;
    int n = 0, i;
    /* Pantalon sombre, tee rouge, chemise bleue ouverte à manches courtes. */
    n = addp(o, n, cap, -0.16f, 0.38f + bob, 0, 0.16f, 0.36f, 0.16f, 0.16f, 0.16f, 0.20f);
    n = addp(o, n, cap, 0.16f, 0.38f + bob, 0, 0.16f, 0.36f, 0.16f, 0.16f, 0.16f, 0.20f);
    n = addp(o, n, cap, -0.16f, 0.08f, 0.02f, 0.18f, 0.12f, 0.24f, 0.23f, 0.16f, 0.13f);
    n = addp(o, n, cap, 0.16f, 0.08f, 0.02f, 0.18f, 0.12f, 0.24f, 0.23f, 0.16f, 0.13f);
    /* Tee rouge, col rond. */
    n = addp(o, n, cap, 0, 0.98f + bob, 0.04f, 0.36f, 0.50f, 0.24f, 0.75f, 0.10f, 0.14f);
    /* Panneaux de chemise bleu rayé, ouverts. */
    n = addp(o, n, cap, -0.28f, 0.98f + bob, 0.02f, 0.16f, 0.52f, 0.20f, 0.16f, 0.35f, 0.58f);
    n = addp(o, n, cap, 0.28f, 0.98f + bob, 0.02f, 0.16f, 0.52f, 0.20f, 0.23f, 0.42f, 0.66f);
    n = addp(o, n, cap, -0.34f, 0.88f + bob, 0.02f, 0.08f, 0.36f, 0.16f, 0.16f, 0.35f, 0.58f); /* manches */
    n = addp(o, n, cap, 0.34f, 0.88f + bob, 0.02f, 0.08f, 0.36f, 0.16f, 0.23f, 0.42f, 0.66f);
    n = addp(o, n, cap, -0.34f, 0.62f + bob, 0.02f, 0.07f, 0.14f, 0.12f, 0.91f, 0.75f, 0.64f);
    n = addp(o, n, cap, 0.34f, 0.62f + bob, 0.02f, 0.07f, 0.14f, 0.12f, 0.91f, 0.75f, 0.64f);
    /* Glyphes blancs (colonnes inventées) et motif dragon rouge/or. */
    n = addp(o, n, cap, -0.28f, 1.02f + bob, 0.16f, 0.03f, 0.22f, 0.02f, 0.96f, 0.94f, 0.90f);
    n = addp(o, n, cap, 0.28f, 1.02f + bob, 0.16f, 0.03f, 0.22f, 0.02f, 0.96f, 0.94f, 0.90f);
    n = addp(o, n, cap, 0.04f, 0.95f + bob, 0.22f, 0.10f, 0.16f, 0.03f, 0.75f, 0.10f, 0.14f);
    n = addp(o, n, cap, 0.08f, 0.90f + bob, 0.24f, 0.06f, 0.08f, 0.02f, 0.83f, 0.63f, 0.14f);
    /* Tête, même teint que Poudy. */
    n = addp(o, n, cap, 0, 1.48f + bob, 0.02f, 0.28f, 0.30f, 0.26f, 0.91f, 0.75f, 0.64f);
    /* Mullet : dessus fourni et court ; côtés jusqu'à la mâchoire ; arrière mince derrière la nuque. */
    n = addp(o, n, cap, 0, 1.70f + bob, 0.00f, 0.24f, 0.12f, 0.24f, 0.54f, 0.33f, 0.16f);
    n = addp(o, n, cap, -0.10f, 1.66f + bob, 0.06f, 0.14f, 0.08f, 0.14f, 0.42f, 0.24f, 0.12f);
    n = addp(o, n, cap, 0.10f, 1.66f + bob, 0.06f, 0.14f, 0.08f, 0.14f, 0.42f, 0.24f, 0.12f);
    n = addp(o, n, cap, -0.22f, 1.42f + bob, 0.00f, 0.07f, 0.18f, 0.10f, 0.42f, 0.24f, 0.12f);
    n = addp(o, n, cap, 0.22f, 1.42f + bob, 0.00f, 0.07f, 0.18f, 0.10f, 0.24f, 0.13f, 0.06f);
    n = addp(o, n, cap, -0.10f, 1.22f + bob, -0.16f, 0.08f, 0.28f, 0.10f, 0.24f, 0.13f, 0.06f);
    n = addp(o, n, cap, 0.10f, 1.22f + bob, -0.16f, 0.08f, 0.28f, 0.10f, 0.24f, 0.13f, 0.06f);
    n = addp(o, n, cap, 0, 1.08f + bob, -0.18f, 0.10f, 0.20f, 0.08f, 0.42f, 0.24f, 0.12f);
    /* Chaîne argent. */
    n = addp(o, n, cap, 0, 1.30f + bob, 0.16f, 0.16f, 0.02f, 0.02f, 0.78f, 0.82f, 0.85f);
    /* Glyphes plus visibles sur les pans de chemise. */
    n = addp(o, n, cap, -0.28f, 1.08f + bob, 0.18f, 0.04f, 0.28f, 0.03f, 0.96f, 0.94f, 0.90f);
    n = addp(o, n, cap, 0.28f, 1.08f + bob, 0.18f, 0.04f, 0.28f, 0.03f, 0.96f, 0.94f, 0.90f);
    (void)i;
    return n;
}


/* Joint au coin de la bouche, plus quelques souffles (intro / cinématiques GPU). */
static int add_joint_parts(BfPart *o, int n, int cap, float x, float y, float z, float anim) {
    float glow = 0.50f + 0.50f * sinf(anim * 8.0f);
    int i;
    glow = glow * glow * (3.0f - 2.0f * glow);
    n = addp(o, n, cap, x + 0.18f, y - 0.08f, z + 0.05f, 0.11f, 0.025f, 0.025f, 0.96f, 0.94f, 0.89f);
    n = addp(o, n, cap, x + 0.28f, y - 0.08f, z + 0.06f, 0.035f, 0.035f, 0.035f,
             1.0f, 0.22f + 0.55f * glow, 0.06f + 0.20f * glow);
    for (i = 0; i < 5; i++) {
        float life = anim * 0.42f + (float)i * 0.17f;
        float k = life - floorf(life);
        float px = x + 0.30f + sinf(anim * 1.7f + (float)i) * 0.10f * k;
        float py = y - 0.06f + k * 0.38f;
        float pz = z + 0.07f + cosf(anim * 1.35f + (float)i) * 0.08f * k;
        float s = 0.035f + 0.055f * k;
        n = addp(o, n, cap, px, py, pz, s, s, s, 0.82f, 0.88f, 0.90f);
    }
    return n;
}

static int add_face(BfPart *o, int n, int cap, float x, float y, float z, int expr,
                    float ir, float ig, float ib) {
    float tilt = 0, lean = 0, brow = 0.08f, mouthw = 0.16f, mouthh = 0.04f, eye = 0.05f;
    int blue;
    expr &= 3;
    if (expr == 0) { mouthw = 0.20f; brow = 0.02f; }
    if (expr == 1) { mouthw = 0.10f; mouthh = 0.10f; brow = 0.14f; eye = 0.07f; y += 0.06f; }
    if (expr == 2) { tilt = 0.08f; mouthw = 0.14f; }
    if (expr == 3) { lean = 0.10f; brow = 0.04f; mouthw = 0.12f; }
    blue = (ib > 0.40f && ir < 0.55f);
    if (blue) {
        float eh = eye * (expr == 2 ? 0.25f : 1.0f);
        n = addp(o, n, cap, x - 0.08f + lean, y + 0.08f + brow, z, eye * 1.15f, eh * 1.15f, 0.03f, 0.92f, 0.95f, 0.98f);
        n = addp(o, n, cap, x + 0.08f + lean, y + 0.08f + brow + tilt, z, eye * 1.15f, eye * 1.15f, 0.03f, 0.92f, 0.95f, 0.98f);
        n = addp(o, n, cap, x - 0.08f + lean, y + 0.08f + brow, z + 0.015f, eye * 0.70f, eh * 0.70f, 0.025f, ir, ig, ib);
        n = addp(o, n, cap, x + 0.08f + lean, y + 0.08f + brow + tilt, z + 0.015f, eye * 0.70f, eye * 0.70f, 0.025f, ir, ig, ib);
        n = addp(o, n, cap, x - 0.08f + lean, y + 0.08f + brow, z + 0.028f, eye * 0.28f, eh * 0.28f, 0.02f, 0.05f, 0.07f, 0.12f);
        n = addp(o, n, cap, x + 0.08f + lean, y + 0.08f + brow + tilt, z + 0.028f, eye * 0.28f, eye * 0.28f, 0.02f, 0.05f, 0.07f, 0.12f);
    } else {
        n = addp(o, n, cap, x - 0.08f + lean, y + 0.08f + brow, z, eye, eye * (expr == 2 ? 0.25f : 1.0f), 0.03f, ir, ig, ib);
        n = addp(o, n, cap, x + 0.08f + lean, y + 0.08f + brow + tilt, z, eye, eye, 0.03f, ir, ig, ib);
    }
    n = addp(o, n, cap, x - 0.08f + lean, y + 0.16f + brow, z, 0.08f, 0.025f, 0.02f, 0.12f, 0.08f, 0.06f);
    n = addp(o, n, cap, x + 0.08f + lean, y + 0.16f + brow + (expr == 3 ? 0.04f : 0), z, 0.08f, 0.025f, 0.02f, 0.12f, 0.08f, 0.06f);
    n = addp(o, n, cap, x + lean, y - 0.08f, z, mouthw, mouthh, 0.03f, 0.55f, 0.12f, 0.16f);
    return n;
}

static int maxime(BfPart *o, int cap, float anim) {
    float bob = sinf(anim * 3.0f) * 0.03f;
    float puff = fmodf(anim * 0.7f, 1.0f);
    int n = 0;
    n = human_base(o, n, cap, bob, 0.90f, 0.74f, 0.60f, 0.08f, 0.08f, 0.09f, 0.10f, 0.10f, 0.12f);
    n = addp(o, n, cap, 0.02f, 1.64f + bob, 0.10f, 0.14f, 0.05f, 0.14f, 0.98f, 0.86f, 0.74f);
    n = addp(o, n, cap, 0, 1.50f + bob, 0.16f, 0.30f, 0.06f, 0.08f, 0.05f, 0.05f, 0.06f);
    n = addp(o, n, cap, 0.22f, 1.18f + bob, 0.16f, 0.05f, 0.16f, 0.05f, 0.75f, 0.78f, 0.82f);
    n = addp(o, n, cap, 0.40f, 1.28f + bob + puff * 0.35f, 0.20f, 0.12f + puff * 0.08f, 0.10f, 0.10f, 0.86f, 0.90f,
             0.92f);
    n = addp(o, n, cap, 0.55f, 1.48f + bob + puff * 0.5f, 0.10f, 0.16f, 0.12f, 0.12f, 0.80f, 0.86f, 0.90f);
    n = addp(o, n, cap, 1.55f, 0.36f, 0, 1.55f, 0.28f, 0.70f, 0.05f, 0.05f, 0.06f);
    n = addp(o, n, cap, 1.85f, 0.64f, 0, 0.72f, 0.26f, 0.58f, 0.20f, 0.45f, 0.62f);
    n = addp(o, n, cap, 0.92f, 0.72f, 0, 0.12f, 0.22f, 0.62f, 0.08f, 0.08f, 0.09f);
    n = addp(o, n, cap, 0.95f, 0.22f, 0.28f, 0.22f, 0.22f, 0.16f, 0.12f, 0.12f, 0.12f);
    n = addp(o, n, cap, 0.95f, 0.22f, -0.28f, 0.22f, 0.22f, 0.16f, 0.12f, 0.12f, 0.12f);
    n = addp(o, n, cap, 2.15f, 0.22f, 0.28f, 0.22f, 0.22f, 0.16f, 0.12f, 0.12f, 0.12f);
    n = addp(o, n, cap, 2.15f, 0.22f, -0.28f, 0.22f, 0.22f, 0.16f, 0.12f, 0.12f, 0.12f);
    n = addp(o, n, cap, 0.95f, 0.22f, 0.28f, 0.10f, 0.10f, 0.08f, 0.70f, 0.70f, 0.72f);
    n = addp(o, n, cap, 2.22f, 0.40f, 0.22f, 0.08f, 0.08f, 0.08f, 0.90f, 0.85f, 0.40f);
    n = addp(o, n, cap, 0.88f, 0.40f, 0.22f, 0.08f, 0.08f, 0.08f, 0.85f, 0.10f, 0.12f);
    return n;
}

static int toucan(BfPart *o, int n, int cap, float x, float y, float z, float flap) {
    n = addp(o, n, cap, x, y, z, 0.36f, 0.28f, 0.30f, 0.10f, 0.10f, 0.12f);
    n = addp(o, n, cap, x - 0.05f, y - 0.02f, z + 0.12f, 0.18f, 0.16f, 0.10f, 0.95f, 0.85f, 0.20f);
    n = addp(o, n, cap, x + 0.42f, y + 0.02f, z + 0.04f, 0.55f, 0.16f, 0.16f, 1.0f, 0.45f, 0.08f);
    n = addp(o, n, cap, x + 0.40f, y - 0.08f, z + 0.04f, 0.40f, 0.08f, 0.12f, 0.95f, 0.35f, 0.06f);
    n = addp(o, n, cap, x + 0.02f, y + 0.08f, z + 0.14f, 0.12f, 0.12f, 0.08f, 0.20f, 0.55f, 0.95f);
    n = addp(o, n, cap, x - 0.10f, y + 0.05f, z, 0.28f, 0.10f, 0.42f + flap, 0.12f, 0.12f, 0.14f);
    n = addp(o, n, cap, x - 0.32f, y + 0.06f, z, 0.16f, 0.10f, 0.14f, 0.15f, 0.55f, 0.25f);
    return n;
}

static int sam(BfPart *o, int cap, float anim, int pose, float local_t) {
    float bob = sinf(anim * 3.4f) * 0.04f;
    float flap = (pose == BF_POSE_FLY) ? sinf(anim * 22.0f) * 0.18f : sinf(anim * 4.0f) * 0.04f;
    float fx = (pose == BF_POSE_FLY) ? -6.0f * local_t : 0.0f;
    float fy = (pose == BF_POSE_FLY) ? 5.0f * local_t : 0.0f;
    int n = 0;
    n = human_base(o, n, cap, bob, 0.93f, 0.76f, 0.62f, 0.80f, 0.12f, 0.10f, 0.12f, 0.16f, 0.35f);
    n = addp(o, n, cap, 0.10f, 1.50f + bob, 0.16f, 0.10f, 0.08f, 0.06f, 0.30f, 0.85f, 0.25f);
    n = addp(o, n, cap, 0.10f, 1.38f + bob, 0.14f, 0.06f, 0.16f, 0.04f, 0.25f, 0.75f, 0.20f);
    n = addp(o, n, cap, 0, 1.70f + bob, 0, 0.38f, 0.08f, 0.38f, 0.95f, 0.89f, 0.66f); /* blond pâle, jumeau d'Hugo */
    n = toucan(o, n, cap, 0.15f + fx, 1.95f + bob + fy, 0.05f, flap);
    return n;
}

static int filou(BfPart *o, int cap, float anim, int pose) {
    float bob = sinf(anim * (pose == BF_POSE_TALK ? 2.8f : 3.0f)) * (pose == BF_POSE_TALK ? 0.06f : 0.04f);
    float howl = (pose == BF_POSE_TALK) ? 0.22f : 0.0f;
    int n = 0;
    int i;
    n = addp(o, n, cap, 0, 0.48f + bob, 0, 0.85f, 0.38f, 0.42f, 0.94f, 0.93f, 0.90f);
    n = addp(o, n, cap, -0.05f, 0.62f + bob, 0, 0.48f, 0.16f, 0.30f, 0.08f, 0.07f, 0.07f);
    n = addp(o, n, cap, -0.55f, 0.22f, 0.16f, 0.12f, 0.28f, 0.12f, 0.94f, 0.93f, 0.90f);
    n = addp(o, n, cap, -0.55f, 0.22f, -0.16f, 0.12f, 0.28f, 0.12f, 0.94f, 0.93f, 0.90f);
    n = addp(o, n, cap, 0.35f, 0.22f, 0.16f, 0.12f, 0.28f, 0.12f, 0.94f, 0.93f, 0.90f);
    n = addp(o, n, cap, 0.35f, 0.22f, -0.16f, 0.12f, 0.28f, 0.12f, 0.94f, 0.93f, 0.90f);
    n = addp(o, n, cap, 0.72f, 0.62f + bob + howl, 0.05f, 0.36f, 0.32f, 0.32f, 0.94f, 0.93f, 0.90f);
    n = addp(o, n, cap, 0.78f, 0.78f + bob + howl, 0.16f, 0.16f, 0.12f, 0.08f, 0.72f, 0.48f, 0.25f);
    n = addp(o, n, cap, 0.78f, 0.78f + bob + howl, -0.08f, 0.14f, 0.10f, 0.08f, 0.72f, 0.48f, 0.25f);
    n = addp(o, n, cap, 0.62f, 0.86f + bob + howl, 0.10f, 0.10f, 0.18f, 0.08f, 0.08f, 0.07f, 0.07f);
    n = addp(o, n, cap, 0.62f, 0.84f + bob + howl, -0.10f, 0.10f, 0.16f, 0.08f, 0.72f, 0.48f, 0.25f);
    n = addp(o, n, cap, 0.92f, 0.58f + bob + howl, 0.05f, 0.08f, 0.08f, 0.08f, 0.08f, 0.07f, 0.07f);
    n = addp(o, n, cap, 0.86f, 0.50f + bob, 0.16f, 0.08f, 0.10f, 0.04f, 0.90f, 0.45f, 0.50f);
    n = addp(o, n, cap, -0.85f, 0.78f + bob, 0, 0.14f, 0.28f, 0.12f, 0.94f, 0.93f, 0.90f);
    for (i = 0; i < 8; i++) {
        float a = anim * 1.7f + (float)i;
        float wx = -0.2f + (float)(i % 4) * 0.22f;
        float wz = ((i & 1) ? 0.22f : -0.22f) + sinf(a) * 0.03f;
        n = addp(o, n, cap, wx, 0.78f + bob, wz, 0.05f, 0.16f, 0.05f, 0.90f, 0.88f, 0.82f);
    }
    /* Os pixel-art / voxel dans la gueule (tourne avec lui à la sélection). */
    {
        float by = 0.48f + bob;
        float bx = 1.10f;
        float bz = 0.12f;
        n = addp(o, n, cap, bx + 0.10f, by, bz, 0.26f, 0.05f, 0.05f, 0.93f, 0.86f, 0.68f);
        n = addp(o, n, cap, bx - 0.10f, by + 0.06f, bz + 0.04f, 0.07f, 0.07f, 0.07f, 0.95f, 0.88f, 0.72f);
        n = addp(o, n, cap, bx - 0.10f, by - 0.06f, bz - 0.04f, 0.07f, 0.07f, 0.07f, 0.90f, 0.82f, 0.64f);
        n = addp(o, n, cap, bx + 0.30f, by + 0.06f, bz + 0.04f, 0.07f, 0.07f, 0.07f, 0.95f, 0.88f, 0.72f);
        n = addp(o, n, cap, bx + 0.30f, by - 0.06f, bz - 0.04f, 0.07f, 0.07f, 0.07f, 0.90f, 0.82f, 0.64f);
    }
    return n;
}

static int owen(BfPart *o, int cap, float anim) {
    float bob = sinf(anim * 2.0f) * 0.03f;
    int n = 0, i;
    /* Corps lourd et mou, sans muscle ; tenue de fonctionnaire. */
    n = addp(o, n, cap, -0.20f, 0.32f + bob, 0, 0.20f, 0.30f, 0.18f, 0.25f, 0.26f, 0.31f);
    n = addp(o, n, cap, 0.20f, 0.32f + bob, 0, 0.20f, 0.30f, 0.18f, 0.25f, 0.26f, 0.31f);
    n = addp(o, n, cap, -0.20f, 0.08f, 0.02f, 0.22f, 0.10f, 0.24f, 0.29f, 0.16f, 0.10f);
    n = addp(o, n, cap, 0.20f, 0.08f, 0.02f, 0.22f, 0.10f, 0.24f, 0.29f, 0.16f, 0.10f);
    /* Ventre très rond et saillant, poitrine molle, sans muscle. */
    n = addp(o, n, cap, 0, 0.68f + bob, 0.16f, 0.58f, 0.36f, 0.52f, 0.77f, 0.83f, 0.91f);
    n = addp(o, n, cap, 0, 0.88f + bob, 0.22f, 0.70f, 0.34f, 0.62f, 0.72f, 0.80f, 0.88f);
    n = addp(o, n, cap, 0, 1.08f + bob, 0.14f, 0.62f, 0.28f, 0.48f, 0.77f, 0.83f, 0.91f);
    n = addp(o, n, cap, 0, 1.22f + bob, 0.06f, 0.50f, 0.18f, 0.36f, 0.70f, 0.78f, 0.86f);
    /* Bras flasques. */
    n = addp(o, n, cap, -0.52f, 0.95f + bob, 0, 0.22f, 0.38f, 0.18f, 0.70f, 0.78f, 0.86f);
    n = addp(o, n, cap, 0.52f, 0.95f + bob, 0, 0.22f, 0.38f, 0.18f, 0.70f, 0.78f, 0.86f);
    n = addp(o, n, cap, -0.52f, 0.62f + bob, 0, 0.18f, 0.22f, 0.16f, 0.86f, 0.70f, 0.58f);
    n = addp(o, n, cap, 0.52f, 0.62f + bob, 0, 0.18f, 0.22f, 0.16f, 0.86f, 0.70f, 0.58f);
    /* Tête, même teint que Hugo. */
    n = addp(o, n, cap, 0, 1.48f + bob, 0.02f, 0.32f, 0.32f, 0.30f, 0.91f, 0.75f, 0.64f);
    /* Touffe poivre et sel, boucles irrégulières. */
    {
        /* Boucles séparées, hauteurs irrégulières, pas une plaque plate. */
        const float tuft[12][6] = {
            { 0.00f, 1.82f, 0.00f, 0.10f, 0.10f, 0.10f},
            {-0.10f, 1.74f, 0.06f, 0.09f, 0.08f, 0.09f},
            { 0.12f, 1.78f,-0.04f, 0.08f, 0.11f, 0.08f},
            {-0.16f, 1.64f, 0.00f, 0.08f, 0.08f, 0.08f},
            { 0.18f, 1.66f, 0.04f, 0.07f, 0.07f, 0.07f},
            { 0.04f, 1.68f, 0.10f, 0.08f, 0.08f, 0.08f},
            {-0.06f, 1.60f,-0.08f, 0.07f, 0.07f, 0.07f},
            { 0.08f, 1.58f, 0.02f, 0.07f, 0.06f, 0.07f},
            {-0.20f, 1.58f, 0.06f, 0.07f, 0.09f, 0.07f},
            { 0.22f, 1.54f,-0.02f, 0.07f, 0.07f, 0.07f},
            { 0.00f, 1.54f, 0.08f, 0.08f, 0.06f, 0.08f},
            {-0.12f, 1.52f, 0.04f, 0.06f, 0.07f, 0.06f}
        };
        const float col[4][3] = {
            {0.35f, 0.23f, 0.13f}, {0.72f, 0.72f, 0.75f},
            {0.24f, 0.16f, 0.09f}, {0.84f, 0.84f, 0.86f}
        };
        for (i = 0; i < 12; i++) {
            const float *c = col[i & 3];
            n = addp(o, n, cap, tuft[i][0], tuft[i][1] + bob, tuft[i][2],
                     tuft[i][3], tuft[i][4], tuft[i][5], c[0], c[1], c[2]);
        }
    }
    /* Chaîne, cravate lâche, lacet + badge. */
    n = addp(o, n, cap, 0, 1.30f + bob, 0.16f, 0.16f, 0.02f, 0.02f, 0.78f, 0.82f, 0.85f);
    n = addp(o, n, cap, 0.02f, 1.00f + bob, 0.22f, 0.06f, 0.28f, 0.03f, 0.42f, 0.11f, 0.16f);
    n = addp(o, n, cap, 0.16f, 1.18f + bob, 0.20f, 0.02f, 0.22f, 0.02f, 0.16f, 0.16f, 0.16f);
    n = addp(o, n, cap, 0.16f, 0.92f + bob, 0.22f, 0.10f, 0.08f, 0.03f, 0.91f, 0.89f, 0.85f);
    n = addp(o, n, cap, 0.16f, 0.92f + bob, 0.24f, 0.04f, 0.03f, 0.02f, 0.16f, 0.22f, 0.42f);
    return n;
}

static int helene(BfPart *o, int cap, float anim) {
    float bob = sinf(anim * 2.2f) * 0.03f;
    float steam = fmodf(anim * 0.8f, 1.0f);
    int n = 0;
    n = human_base(o, n, cap, bob, 0.90f, 0.74f, 0.64f, 0.45f, 0.08f, 0.16f, 0.18f, 0.10f, 0.14f);
    n = addp(o, n, cap, 0, 1.72f + bob, 0, 0.30f, 0.22f, 0.30f, 0.55f, 0.52f, 0.50f);
    n = addp(o, n, cap, 0, 1.18f + bob, 0.20f, 0.10f, 0.10f, 0.06f, 0.85f, 0.70f, 0.25f);
    n = addp(o, n, cap, 0.15f, 0.85f + bob, 0.28f, 0.46f, 0.12f, 0.32f, 0.75f, 0.78f, 0.80f);
    n = addp(o, n, cap, 0.15f, 0.96f + bob, 0.28f, 0.40f, 0.06f, 0.28f, 0.62f, 0.64f, 0.66f);
    n = addp(o, n, cap, 0.15f, 0.90f + bob, 0.28f, 0.36f, 0.08f, 0.24f, 0.55f, 0.32f, 0.16f);
    n = addp(o, n, cap, 0.05f, 1.15f + bob + steam * 0.25f, 0.30f, 0.08f, 0.10f, 0.08f, 0.90f, 0.90f, 0.92f);
    n = addp(o, n, cap, 0.22f, 1.22f + bob + steam * 0.3f, 0.22f, 0.07f, 0.12f, 0.07f, 0.88f, 0.90f, 0.93f);
    return n;
}

int bf_character_parts(int who, int pose, float anim, float local_t, int expression, BfPart *out, int cap) {
    int n = 0;
    float fx = 0, fy = 1.50f, fz = 0.22f;
    if (cap < 0) cap = 0;
    switch (who) {
    case BF_CHAR_HUGO: n = hugo(out, cap, anim, local_t); break;
    case BF_CHAR_MAXIME: n = maxime(out, cap, anim); break;
    case BF_CHAR_SAM: n = sam(out, cap, anim, pose, local_t); break;
    case BF_CHAR_FILOU: n = filou(out, cap, anim, pose); fx = 0.90f; fy = 0.66f; fz = 0.22f; break;
    case BF_CHAR_OWEN: n = owen(out, cap, anim); break;
    case BF_CHAR_HELENE: n = helene(out, cap, anim); break;
    default: n = 0; break;
    }
    if (who >= BF_CHAR_HUGO && who <= BF_CHAR_HELENE) {
        if (who == BF_CHAR_MAXIME)
            n = add_face(out, n, cap, fx, fy, fz, expression, 0.18f, 0.42f, 0.86f);
        else if (who == BF_CHAR_HUGO || who == BF_CHAR_OWEN) {
            n = add_face(out, n, cap, fx, fy, fz, expression, 0.54f, 0.65f, 0.71f);
            n = addp(out, n, cap, fx, fy - 0.02f, fz + 0.03f, 0.12f, 0.025f, 0.03f, 0.36f, 0.20f, 0.09f);
        } else
            n = add_face(out, n, cap, fx, fy, fz, expression, 0.05f, 0.05f, 0.06f);
    }
    if (who == BF_CHAR_SAM)
        n = add_joint_parts(out, n, cap, fx, fy, fz, anim);
    if (n > cap) return cap > 0 ? cap : n;
    return n;
}

static const int k_char_slots[6] = {
    BF_CHAR_HUGO, BF_CHAR_MAXIME, BF_CHAR_SAM,
    BF_CHAR_FILOU, BF_CHAR_OWEN, BF_CHAR_HELENE
};

int bf_char_slot_who(int slot) {
    if (slot < 0 || slot > 5) return 0;
    return k_char_slots[slot];
}

int bf_char_who_slot(int who) {
    int i;
    for (i = 0; i < 6; i++)
        if (k_char_slots[i] == who) return i;
    return 0;
}

int bf_clamp_character(int who) {
    if (who < BF_CHAR_HUGO || who > BF_CHAR_HELENE) return BF_CHAR_HUGO;
    return who;
}

const BfCharEffect *bf_char_effect(int who) {
    static const BfCharEffect table[6] = {
        {BF_CHAR_HUGO, "hugo", 0},
        {BF_CHAR_MAXIME, "maxime", 0},
        {BF_CHAR_SAM, "sam", 0},
        {BF_CHAR_FILOU, "milou", 0},
        {BF_CHAR_OWEN, "owen", 0},
        {BF_CHAR_HELENE, "helene", 0}
    };
    int i;
    who = bf_clamp_character(who);
    for (i = 0; i < 6; i++)
        if (table[i].who == who) return &table[i];
    return &table[0];
}

