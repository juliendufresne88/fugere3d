/* Plateau aux couleurs du drapeau de l'arène. Port C de SectionTables.swift. */
#include "tables.h"

#include <math.h>

enum { SH_RECT = 0, SH_BAR, SH_STAR, SH_DISC };

typedef struct {
    int kind;
    float a, b, c, d, e;
    unsigned color;
    int layer;
} Shape;

typedef struct {
    unsigned base, line, rail_top, rail_low;
    const Shape *shapes;
    int n;
} Flag;

#define R(u0, v0, u1, v1, col, lay) {SH_RECT, u0, v0, u1, v1, 0, col, lay}
#define B(ua, va, ub, vb, th, col, lay) {SH_BAR, ua, va, ub, vb, th, col, lay}
#define S(u, v, r, col, lay) {SH_STAR, u, v, r, 0, 0, col, lay}
#define D(u, v, r, col, lay) {SH_DISC, u, v, r, 0, 0, col, lay}

static const Shape kNY[] = {
    R(0, 0, 1.f / 3, 1, 0x003884, 0), R(1.f / 3, 0, 2.f / 3, 1, 0xF4F4F4, 0), R(2.f / 3, 0, 1, 1, 0xFF6319, 0),
    D(0.5f, 0.5f, 0.12f, 0x003884, 1), D(0.5f, 0.5f, 0.06f, 0xF4F4F4, 2)
};
static const Shape kAZ[] = {
    R(0, 0.5f, 1, 1, 0x002868, 0),
    B(0.5f, 0.5f, 0.0f, 0.18f, 0.085f, 0xBF0A30, 1), B(0.5f, 0.5f, 0.13f, 0.0f, 0.085f, 0xBF0A30, 1),
    B(0.5f, 0.5f, 0.37f, 0.0f, 0.085f, 0xBF0A30, 1), B(0.5f, 0.5f, 0.63f, 0.0f, 0.085f, 0xBF0A30, 1),
    B(0.5f, 0.5f, 0.87f, 0.0f, 0.085f, 0xBF0A30, 1), B(0.5f, 0.5f, 1.0f, 0.18f, 0.085f, 0xBF0A30, 1),
    S(0.5f, 0.5f, 0.15f, 0xCE5C17, 2)
};
static const Shape kCA[] = {
    R(0, 0.88f, 1, 1, 0xB22234, 0), S(0.1f, 0.13f, 0.07f, 0xB22234, 1),
    R(0.36f, 0.44f, 0.64f, 0.66f, 0x6B3E1E, 1), R(0.6f, 0.38f, 0.71f, 0.52f, 0x6B3E1E, 1),
    R(0.38f, 0.66f, 0.42f, 0.75f, 0x6B3E1E, 1), R(0.58f, 0.66f, 0.62f, 0.75f, 0x6B3E1E, 1),
    R(0.3f, 0.75f, 0.7f, 0.79f, 0x3C7A2E, 1)
};
static const Shape kTX[] = {
    R(0, 0, 1.f / 3, 1, 0x002868, 0), R(1.f / 3, 0.5f, 1, 1, 0xBF0A30, 0), S(1.f / 6, 0.5f, 0.17f, 0xF4F4F4, 1)
};
static const Shape kFL[] = {
    B(0, 0, 1, 1, 0.14f, 0xC8102E, 0), B(0, 1, 1, 0, 0.14f, 0xC8102E, 0),
    D(0.5f, 0.5f, 0.13f, 0x1E5AA8, 1), D(0.5f, 0.5f, 0.08f, 0xF2C230, 2)
};
static const Shape kCHI[] = {
    R(0, 1.f / 6, 1, 2.f / 6, 0x41B6E6, 0), R(0, 4.f / 6, 1, 5.f / 6, 0x41B6E6, 0),
    S(0.2f, 0.5f, 0.09f, 0xE4002B, 1), S(0.4f, 0.5f, 0.09f, 0xE4002B, 1),
    S(0.6f, 0.5f, 0.09f, 0xE4002B, 1), S(0.8f, 0.5f, 0.09f, 0xE4002B, 1)
};
static const Shape kMA[] = {
    R(0.4f, 0.22f, 0.6f, 0.7f, 0x14316B, 0), R(0.44f, 0.7f, 0.56f, 0.8f, 0x14316B, 0),
    R(0.485f, 0.3f, 0.515f, 0.64f, 0xF2C230, 1), S(0.44f, 0.3f, 0.035f, 0xF4F4F4, 1)
};
static const Shape kCO[] = {
    R(0, 0, 1, 1.f / 3, 0x002868, 0), R(0, 2.f / 3, 1, 1, 0x002868, 0),
    D(0.42f, 0.5f, 0.25f, 0xBF0A30, 1), D(0.42f, 0.5f, 0.13f, 0xFFD700, 2), R(0.5f, 0.43f, 0.6f, 0.57f, 0xF4F4F4, 2)
};
static const Shape kYUC[] = {
    R(0, 0, 1.f / 3, 1, 0x2E8B57, 0), R(1.f / 3, 0, 1, 1.f / 3, 0xC1272D, 0), R(1.f / 3, 2.f / 3, 1, 1, 0xC1272D, 0),
    S(1.f / 6, 0.14f, 0.06f, 0xF4F4F4, 1), S(1.f / 6, 0.32f, 0.06f, 0xF4F4F4, 1), S(1.f / 6, 0.50f, 0.06f, 0xF4F4F4, 1),
    S(1.f / 6, 0.68f, 0.06f, 0xF4F4F4, 1), S(1.f / 6, 0.86f, 0.06f, 0xF4F4F4, 1)
};
static const Shape kJAL[] = {
    R(0, 0, 0.5f, 1, 0x1F3A93, 0), R(0.42f, 0.3f, 0.58f, 0.7f, 0xD4AF37, 1), R(0.45f, 0.36f, 0.55f, 0.62f, 0x1F3A93, 2),
    D(0.5f, 0.49f, 0.05f, 0xC8102E, 3)
};
static const Shape kMX[] = {
    R(0, 0, 1.f / 3, 1, 0x006847, 0), R(1.f / 3, 0, 2.f / 3, 1, 0xF4F4F4, 0), R(2.f / 3, 0, 1, 1, 0xCE1126, 0),
    D(0.5f, 0.48f, 0.1f, 0x8B5A2B, 1), R(0.47f, 0.58f, 0.53f, 0.62f, 0x2E7D32, 1), D(0.5f, 0.47f, 0.04f, 0xC9A227, 2)
};
static const Shape kRU[] = {
    R(0, 0, 1, 1.f / 3, 0xF4F4F4, 0), R(0, 1.f / 3, 1, 2.f / 3, 0x0039A6, 0), R(0, 2.f / 3, 1, 1, 0xD52B1E, 0)
};
static const Shape kMOW[] = {
    R(0.42f, 0.42f, 0.6f, 0.6f, 0xE6E6E6, 1), R(0.47f, 0.28f, 0.53f, 0.43f, 0xE6E6E6, 1),
    R(0.5f, 0.3f, 0.56f, 0.38f, 0x2F6EBA, 2), B(0.38f, 0.7f, 0.6f, 0.3f, 0.02f, 0xE8C46A, 2),
    R(0.42f, 0.6f, 0.45f, 0.68f, 0xE6E6E6, 1), R(0.57f, 0.6f, 0.6f, 0.68f, 0xE6E6E6, 1)
};
static const Shape kSPE[] = {
    B(0.32f, 0.2f, 0.68f, 0.8f, 0.06f, 0xF4F4F4, 1), B(0.68f, 0.2f, 0.32f, 0.8f, 0.06f, 0xF4F4F4, 1),
    R(0.27f, 0.74f, 0.37f, 0.8f, 0xF4F4F4, 1), R(0.63f, 0.74f, 0.73f, 0.8f, 0xF4F4F4, 1),
    R(0.485f, 0.14f, 0.515f, 0.86f, 0xE8C33A, 2), D(0.5f, 0.14f, 0.05f, 0xE8C33A, 2)
};
static const Shape kTA[] = {R(0, 0, 1, 0.45f, 0x00A651, 0), R(0, 0.55f, 1, 1, 0xE31E24, 0)};
static const Shape kSVE[] = {R(0, 0.4f, 1, 0.6f, 0x0E5FA6, 0), R(0, 0.6f, 1, 1, 0x2E8B3E, 0)};
static const Shape kQC[] = {
    R(0.46f, 0, 0.54f, 1, 0xF4F4F4, 1), R(0, 0.433f, 1, 0.567f, 0xF4F4F4, 1),
    /* quatre fleurs de lys stylisées */
    R(0.23f - 0.094f, 0.22f - 0.143f, 0.23f + 0.094f, 0.22f + 0.065f, 0xF4F4F4, 1),
    B(0.23f - 0.008f, 0.22f + 0.013f, 0.23f - 0.070f, 0.22f - 0.091f, 0.042f, 0xF4F4F4, 1),
    B(0.23f + 0.008f, 0.22f + 0.013f, 0.23f + 0.070f, 0.22f - 0.091f, 0.042f, 0xF4F4F4, 1),
    R(0.23f - 0.062f, 0.22f + 0.026f, 0.23f + 0.062f, 0.22f + 0.057f, 0xF4F4F4, 1),
    R(0.23f - 0.012f, 0.22f + 0.057f, 0.23f + 0.012f, 0.22f + 0.130f, 0xF4F4F4, 1),
    R(0.77f - 0.094f, 0.22f - 0.143f, 0.77f + 0.094f, 0.22f + 0.065f, 0xF4F4F4, 1),
    B(0.77f - 0.008f, 0.22f + 0.013f, 0.77f - 0.070f, 0.22f - 0.091f, 0.042f, 0xF4F4F4, 1),
    B(0.77f + 0.008f, 0.22f + 0.013f, 0.77f + 0.070f, 0.22f - 0.091f, 0.042f, 0xF4F4F4, 1),
    R(0.77f - 0.062f, 0.22f + 0.026f, 0.77f + 0.062f, 0.22f + 0.057f, 0xF4F4F4, 1),
    R(0.77f - 0.012f, 0.22f + 0.057f, 0.77f + 0.012f, 0.22f + 0.130f, 0xF4F4F4, 1),
    R(0.23f - 0.094f, 0.76f - 0.143f, 0.23f + 0.094f, 0.76f + 0.065f, 0xF4F4F4, 1),
    B(0.23f - 0.008f, 0.76f + 0.013f, 0.23f - 0.070f, 0.76f - 0.091f, 0.042f, 0xF4F4F4, 1),
    B(0.23f + 0.008f, 0.76f + 0.013f, 0.23f + 0.070f, 0.76f - 0.091f, 0.042f, 0xF4F4F4, 1),
    R(0.23f - 0.062f, 0.76f + 0.026f, 0.23f + 0.062f, 0.76f + 0.057f, 0xF4F4F4, 1),
    R(0.23f - 0.012f, 0.76f + 0.057f, 0.23f + 0.012f, 0.76f + 0.130f, 0xF4F4F4, 1),
    R(0.77f - 0.094f, 0.76f - 0.143f, 0.77f + 0.094f, 0.76f + 0.065f, 0xF4F4F4, 1),
    B(0.77f - 0.008f, 0.76f + 0.013f, 0.77f - 0.070f, 0.76f - 0.091f, 0.042f, 0xF4F4F4, 1),
    B(0.77f + 0.008f, 0.76f + 0.013f, 0.77f + 0.070f, 0.76f - 0.091f, 0.042f, 0xF4F4F4, 1),
    R(0.77f - 0.062f, 0.76f + 0.026f, 0.77f + 0.062f, 0.76f + 0.057f, 0xF4F4F4, 1),
    R(0.77f - 0.012f, 0.76f + 0.057f, 0.77f + 0.012f, 0.76f + 0.130f, 0xF4F4F4, 1)
};
static const Shape kBC[] = {
    R(0, 0, 1, 0.5f, 0x012169, 0),
    B(0, 0, 1, 0.5f, 0.10f, 0xF4F4F4, 1), B(0, 0.5f, 1, 0, 0.10f, 0xF4F4F4, 1),
    B(0, 0, 1, 0.5f, 0.035f, 0xC8102E, 2), B(0, 0.5f, 1, 0, 0.035f, 0xC8102E, 2),
    R(0.4f, 0, 0.6f, 0.5f, 0xF4F4F4, 3), R(0, 0.165f, 1, 0.335f, 0xF4F4F4, 3),
    R(0.44f, 0, 0.56f, 0.5f, 0xC8102E, 4), R(0, 0.20f, 1, 0.30f, 0xC8102E, 4),
    D(0.5f, 0.62f, 0.13f, 0xF2B33D, 1),
    R(0, 0.62f, 1, 0.69f, 0x1B4D8C, 2), R(0, 0.76f, 1, 0.83f, 0x1B4D8C, 2), R(0, 0.90f, 1, 0.97f, 0x1B4D8C, 2)
};
static const Shape kON[] = {
    R(0, 0, 0.5f, 0.5f, 0x012169, 0),
    B(0, 0, 0.5f, 0.5f, 0.10f, 0xF4F4F4, 1), B(0, 0.5f, 0.5f, 0, 0.10f, 0xF4F4F4, 1),
    B(0, 0, 0.5f, 0.5f, 0.035f, 0xC8102E, 2), B(0, 0.5f, 0.5f, 0, 0.035f, 0xC8102E, 2),
    R(0.20f, 0, 0.30f, 0.5f, 0xF4F4F4, 3), R(0, 0.165f, 0.5f, 0.335f, 0xF4F4F4, 3),
    R(0.22f, 0, 0.28f, 0.5f, 0xC8102E, 4), R(0, 0.20f, 0.5f, 0.30f, 0xC8102E, 4),
    R(0.68f, 0.3f, 0.82f, 0.68f, 0x1D7A3A, 1), R(0.68f, 0.3f, 0.82f, 0.4f, 0xF4F4F4, 2),
    R(0.735f, 0.3f, 0.765f, 0.4f, 0xC8102E, 3), R(0.68f, 0.335f, 0.82f, 0.365f, 0xC8102E, 3),
    D(0.71f, 0.52f, 0.035f, 0xF2C230, 2), D(0.75f, 0.52f, 0.035f, 0xF2C230, 2), D(0.79f, 0.52f, 0.035f, 0xF2C230, 2)
};
static const Shape kAB[] = {
    R(0.4f, 0.2f, 0.6f, 0.3f, 0xF4F4F4, 1), R(0.49f, 0.2f, 0.51f, 0.3f, 0xC8102E, 2), R(0.4f, 0.24f, 0.6f, 0.26f, 0xC8102E, 2),
    R(0.4f, 0.3f, 0.6f, 0.48f, 0x5A9AD6, 1), R(0.4f, 0.44f, 0.6f, 0.52f, 0xF4F4F4, 2),
    R(0.4f, 0.52f, 0.6f, 0.62f, 0x2F7D4E, 1), R(0.4f, 0.62f, 0.6f, 0.8f, 0xF2C230, 1)
};
static const Shape kMB[] = {
    R(0, 0, 0.5f, 0.5f, 0x012169, 0),
    B(0, 0, 0.5f, 0.5f, 0.10f, 0xF4F4F4, 1), B(0, 0.5f, 0.5f, 0, 0.10f, 0xF4F4F4, 1),
    B(0, 0, 0.5f, 0.5f, 0.035f, 0xC8102E, 2), B(0, 0.5f, 0.5f, 0, 0.035f, 0xC8102E, 2),
    R(0.20f, 0, 0.30f, 0.5f, 0xF4F4F4, 3), R(0, 0.165f, 0.5f, 0.335f, 0xF4F4F4, 3),
    R(0.22f, 0, 0.28f, 0.5f, 0xC8102E, 4), R(0, 0.20f, 0.5f, 0.30f, 0xC8102E, 4),
    R(0.68f, 0.3f, 0.82f, 0.7f, 0x1D7A3A, 1), R(0.68f, 0.3f, 0.82f, 0.4f, 0xF4F4F4, 2),
    R(0.735f, 0.3f, 0.765f, 0.4f, 0xC8102E, 3), R(0.68f, 0.335f, 0.82f, 0.365f, 0xC8102E, 3),
    R(0.71f, 0.5f, 0.79f, 0.62f, 0x6B3E1E, 2), R(0.785f, 0.52f, 0.81f, 0.6f, 0x6B3E1E, 2)
};
static const Shape kNS[] = {
    B(0, 0, 1, 1, 0.16f, 0x005EB8, 1), B(0, 1, 1, 0, 0.16f, 0x005EB8, 1),
    R(0.42f, 0.3f, 0.58f, 0.7f, 0xF2C230, 2), R(0.46f, 0.4f, 0.54f, 0.62f, 0xC8102E, 3), R(0.52f, 0.36f, 0.55f, 0.44f, 0xC8102E, 3)
};
static const Shape kNB[] = {
    R(0, 0, 1, 0.33f, 0xEF3340, 0), R(0.3f, 0.12f, 0.66f, 0.24f, 0xF2C230, 1), R(0.64f, 0.06f, 0.74f, 0.17f, 0xF2C230, 1),
    R(0.3f, 0.55f, 0.7f, 0.64f, 0x1A1A1A, 1), R(0.49f, 0.38f, 0.51f, 0.55f, 0x1A1A1A, 1), R(0.43f, 0.4f, 0.57f, 0.51f, 0x1A1A1A, 1),
    R(0, 0.7f, 1, 1, 0xF4F4F4, 0), R(0, 0.75f, 1, 0.81f, 0x003DA5, 1), R(0, 0.87f, 1, 0.93f, 0x003DA5, 1)
};
static const Shape kSK[] = {
    R(0, 0, 1, 0.5f, 0x006A4E, 0), R(0.1f, 0.1f, 0.22f, 0.18f, 0xC8102E, 1), R(0.1f, 0.18f, 0.22f, 0.4f, 0x1D7A3A, 1),
    D(0.13f, 0.3f, 0.03f, 0xFFC72C, 2), D(0.16f, 0.3f, 0.03f, 0xFFC72C, 2), D(0.19f, 0.3f, 0.03f, 0xFFC72C, 2),
    B(0.82f, 0.95f, 0.82f, 0.58f, 0.02f, 0x2E7D32, 1),
    D(0.8f, 0.52f, 0.05f, 0xE4572E, 2), D(0.84f, 0.52f, 0.05f, 0xE4572E, 2), D(0.82f, 0.46f, 0.05f, 0xE4572E, 2)
};
static const Shape kNL[] = {
    R(0.00f, 0.00f, 0.07f, 0.41f, 0x1B4F9C, 0), R(0.07f, 0.00f, 0.14f, 0.34f, 0x1B4F9C, 0),
    R(0.14f, 0.00f, 0.21f, 0.27f, 0x1B4F9C, 0), R(0.21f, 0.00f, 0.28f, 0.20f, 0x1B4F9C, 0),
    R(0.28f, 0.00f, 0.35f, 0.13f, 0x1B4F9C, 0), R(0.35f, 0.00f, 0.42f, 0.06f, 0x1B4F9C, 0),
    R(0.00f, 0.59f, 0.07f, 1.00f, 0x1B4F9C, 0), R(0.07f, 0.66f, 0.14f, 1.00f, 0x1B4F9C, 0),
    R(0.14f, 0.73f, 0.21f, 1.00f, 0x1B4F9C, 0), R(0.21f, 0.80f, 0.28f, 1.00f, 0x1B4F9C, 0),
    R(0.28f, 0.87f, 0.35f, 1.00f, 0x1B4F9C, 0), R(0.35f, 0.94f, 0.42f, 1.00f, 0x1B4F9C, 0),
    R(0.55f, 0.05f, 0.625f, 0.45f, 0xC8102E, 0), R(0.625f, 0.12f, 0.70f, 0.45f, 0xC8102E, 0),
    R(0.70f, 0.18f, 0.775f, 0.45f, 0xC8102E, 0), R(0.775f, 0.25f, 0.85f, 0.45f, 0xC8102E, 0),
    R(0.85f, 0.32f, 0.925f, 0.45f, 0xC8102E, 0), R(0.925f, 0.38f, 1.00f, 0.45f, 0xC8102E, 0),
    R(0.55f, 0.55f, 0.625f, 0.95f, 0xC8102E, 0), R(0.625f, 0.55f, 0.70f, 0.88f, 0xC8102E, 0),
    R(0.70f, 0.55f, 0.775f, 0.82f, 0xC8102E, 0), R(0.775f, 0.55f, 0.85f, 0.75f, 0xC8102E, 0),
    R(0.85f, 0.55f, 0.925f, 0.68f, 0xC8102E, 0), R(0.925f, 0.55f, 1.00f, 0.62f, 0xC8102E, 0),
    B(0.5f, 0.5f, 0.98f, 0.5f, 0.07f, 0xF2C230, 1), D(0.52f, 0.5f, 0.06f, 0xF2C230, 1)
};

#define FLAG(base, line, top, low, arr) {base, line, top, low, arr, (int)(sizeof(arr) / sizeof((arr)[0]))}

static const Flag kFlags[PG_ARENA_COUNT] = {
    FLAG(0xF4F4F4, 0x1A1A2A, 0x003884, 0xFF6319, kNY),
    FLAG(0xFED700, 0xF4F4F4, 0xBF0A30, 0x002868, kAZ),
    FLAG(0xF4F4F4, 0x1A1A2A, 0xB22234, 0x6B3E1E, kCA),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x002868, 0xBF0A30, kTX),
    FLAG(0xF4F4F4, 0x1A1A2A, 0xC8102E, 0x1E5AA8, kFL),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x41B6E6, 0xE4002B, kCHI),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x14316B, 0xF2C230, kMA),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x002868, 0xBF0A30, kCO),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x2E8B57, 0xC1272D, kYUC),
    FLAG(0xE8B10D, 0xF4F4F4, 0x1F3A93, 0xE8B10D, kJAL),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x006847, 0xCE1126, kMX),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x006847, 0xCE1126, kMX),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x006847, 0xCE1126, kMX),
    FLAG(0xF4F4F4, 0xF2C230, 0x0039A6, 0xD52B1E, kRU),
    FLAG(0x9B1B1E, 0xF4F4F4, 0xE8C46A, 0x2F6EBA, kMOW),
    FLAG(0xD52B1E, 0xF4F4F4, 0xE8C33A, 0xF4F4F4, kSPE),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x00A651, 0xE31E24, kTA),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x0E5FA6, 0x2E8B3E, kSVE),
    FLAG(0x003DA5, 0xF4F4F4, 0xF4F4F4, 0x003DA5, kQC),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x1B4D8C, 0xF2B33D, kBC),
    FLAG(0xC8102E, 0xF4F4F4, 0x012169, 0xF2C230, kON),
    FLAG(0x1F3C88, 0xF4F4F4, 0xF2C230, 0xF4F4F4, kAB),
    FLAG(0xC8102E, 0xF4F4F4, 0x012169, 0x2F7D4E, kMB),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x005EB8, 0xF2C230, kNS),
    FLAG(0xF2C230, 0x1A1A2A, 0xEF3340, 0x003DA5, kNB),
    FLAG(0xFFC72C, 0x1A1A2A, 0x006A4E, 0xFFC72C, kSK),
    FLAG(0xF4F4F4, 0x1A1A2A, 0x1B4F9C, 0xC8102E, kNL)
};

static void hex3(unsigned h, float o[3]) {
    o[0] = ((h >> 16) & 255) / 255.f;
    o[1] = ((h >> 8) & 255) / 255.f;
    o[2] = (h & 255) / 255.f;
}

static void readable(unsigned h, float o[3]) {
    float lum;
    hex3(h, o);
    lum = 0.2126f * o[0] + 0.7152f * o[1] + 0.0722f * o[2];
    if (lum > 0.7f) {
        float k = 0.68f / lum;
        o[0] *= k;
        o[1] *= k * 0.99f;
        o[2] *= k * 0.96f;
    } else {
        o[0] *= 0.9f;
        o[1] *= 0.9f;
        o[2] *= 0.9f;
    }
}

static const Flag *flag_of(int arena) {
    if (arena < 0 || arena >= PG_ARENA_COUNT) return 0;
    return &kFlags[arena];
}

void pg_linux_recolor_table(int arena, PgSceneBox *boxes, int n) {
    const Flag *f = flag_of(arena);
    float base[3], line[3], top[3], low[3];
    int i;
    if (!f || !boxes || n < 14) return;
    readable(f->base, base);
    hex3(f->line, line);
    hex3(f->rail_top, top);
    hex3(f->rail_low, low);
    boxes[0].rgba[0] = base[0];
    boxes[0].rgba[1] = base[1];
    boxes[0].rgba[2] = base[2];
    boxes[0].pos[1] -= 0.05f;
    for (i = 0; i < 5; i++) {
        int idx = (i == 0) ? 1 : (9 + i);
        boxes[idx].rgba[0] = line[0];
        boxes[idx].rgba[1] = line[1];
        boxes[idx].rgba[2] = line[2];
    }
    for (i = 2; i <= 3; i++) {
        boxes[i].rgba[0] = top[0];
        boxes[i].rgba[1] = top[1];
        boxes[i].rgba[2] = top[2];
    }
    for (i = 6; i <= 7; i++) {
        boxes[i].rgba[0] = top[0];
        boxes[i].rgba[1] = top[1];
        boxes[i].rgba[2] = top[2];
    }
    for (i = 8; i <= 9; i++) {
        boxes[i].rgba[0] = low[0];
        boxes[i].rgba[1] = low[1];
        boxes[i].rgba[2] = low[2];
    }
}

static int emit(PgLinuxFlagBox *out, int *n, int cap, float x, float y, float z,
                float sx, float sy, float sz, float rot, unsigned col) {
    PgLinuxFlagBox *b;
    if (*n >= cap) return 0;
    b = &out[(*n)++];
    b->x = x;
    b->y = y;
    b->z = z;
    b->sx = sx;
    b->sy = sy;
    b->sz = sz;
    b->rot = rot;
    readable(col, b->rgb);
    return 1;
}

int pg_linux_flag_boxes(int arena, float W, float L, PgLinuxFlagBox *out, int cap) {
    const Flag *f = flag_of(arena);
    static const float layer_top[5] = {-0.045f, -0.035f, -0.025f, -0.015f, -0.005f};
    int n = 0, i, k, q;
    if (!f || !out || cap <= 0 || W < 1.f || L < 1.f) return 0;
    for (i = 0; i < f->n; i++) {
        const Shape *s = &f->shapes[i];
        int layer = s->layer;
        float y0 = -0.07f, y1, cy, sy;
        if (layer < 0) layer = 0;
        if (layer > 4) layer = 4;
        y1 = layer_top[layer];
        cy = (y0 + y1) * 0.5f;
        sy = y1 - y0;
        if (s->kind == SH_RECT) {
            float v0 = s->b < s->d ? s->b : s->d;
            float v1 = s->b < s->d ? s->d : s->b;
            float u0 = s->a < s->c ? s->a : s->c;
            float u1 = s->a < s->c ? s->c : s->a;
            float xa, xb, za, zb, sx, sz;
            xa = -W * 0.5f + v0 * W;
            xb = -W * 0.5f + v1 * W;
            za = L * 0.5f - u1 * L;
            zb = L * 0.5f - u0 * L;
            sx = xb - xa - 0.02f;
            sz = zb - za - 0.02f;
            if (sx < 0.01f) sx = 0.01f;
            if (sz < 0.01f) sz = 0.01f;
            emit(out, &n, cap, (xa + xb) * 0.5f, cy, (za + zb) * 0.5f, sx, sy, sz, 0, s->color);
        } else if (s->kind == SH_BAR) {
            float xa = -W * 0.5f + s->b * W, xb = -W * 0.5f + s->d * W;
            float za = L * 0.5f - s->a * L, zb = L * 0.5f - s->c * L;
            float dx = xb - xa, dz = zb - za;
            float len = sqrtf(dx * dx + dz * dz);
            float t = s->e * W;
            float ln = len - t * 0.9f;
            if (ln < 0.05f) ln = 0.05f;
            emit(out, &n, cap, (xa + xb) * 0.5f, cy, (za + zb) * 0.5f, t, sy, ln, atan2f(dx, dz), s->color);
        } else if (s->kind == SH_STAR) {
            float cx = -W * 0.5f + s->b * W, cz = L * 0.5f - s->a * L, rad = s->c * W;
            for (k = 0; k < 6; k++) {
                float ang = (float)k * 3.14159265f / 3.f;
                float dx = sinf(ang), dz = cosf(ang);
                emit(out, &n, cap, cx + dx * rad * 0.3f, cy, cz + dz * rad * 0.3f, rad * 0.34f, sy, rad * 0.6f, ang, s->color);
                emit(out, &n, cap, cx + dx * rad * 0.72f, cy, cz + dz * rad * 0.72f, rad * 0.16f, sy, rad * 0.56f, ang, s->color);
            }
            for (q = 0; q < 2; q++)
                emit(out, &n, cap, cx, cy, cz, rad * 0.5f, sy, rad * 0.5f, (float)q * 3.14159265f / 4.f, s->color);
        } else if (s->kind == SH_DISC) {
            float d = s->c * W * 2.f * 0.89f;
            float cx = -W * 0.5f + s->b * W, cz = L * 0.5f - s->a * L;
            for (q = 0; q < 4; q++)
                emit(out, &n, cap, cx, cy, cz, d, sy, d, (float)q * 3.14159265f / 8.f, s->color);
        }
    }
    {
        float fc_y = ( -0.07f + layer_top[4]) * 0.5f;
        float fc_h = layer_top[4] - (-0.07f);
        float e = 0.12f;
        unsigned fc = 0x14141C;
        emit(out, &n, cap, -W * 0.5f + e * 0.5f + 0.01f, fc_y, 0, e, fc_h, L - 0.04f, 0, fc);
        emit(out, &n, cap, W * 0.5f - e * 0.5f - 0.01f, fc_y, 0, e, fc_h, L - 0.04f, 0, fc);
        emit(out, &n, cap, 0, fc_y, -L * 0.5f + e * 0.5f + 0.01f, W - 0.04f, fc_h, e, 0, fc);
        emit(out, &n, cap, 0, fc_y, L * 0.5f - e * 0.5f - 0.01f, W - 0.04f, fc_h, e, 0, fc);
        for (k = -1; k <= 1; k += 2) {
            for (q = -1; q <= 1; q += 2) {
                emit(out, &n, cap, (float)k * (W * 0.5f - 0.5f), fc_y, (float)q * (L * 0.5f - 0.5f),
                     0.5f, fc_h, 0.5f, 3.14159265f / 4.f, f->line);
            }
        }
    }
    return n;
}
