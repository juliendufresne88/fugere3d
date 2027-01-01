/* Look Mac de l'écran titre et des menus, partagé Windows / Linux.
   PixelFont 5×7 (même table que PixelFont.swift), cadres de briques,
   libellés titre, logo 2D bf_title_art, immeubles du fond. */
#ifndef BF_HUD_LOOK_H
#define BF_HUD_LOOK_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

struct BfGame;
struct BfView;

#define BF_PIXEL_COLS 5
#define BF_PIXEL_ROWS 7
#define BF_PIXEL_ADVANCE 6
#define BF_PIXEL_LINE_ROWS 12
#define BF_BRICK_THICK_U 11.0f
/* 7 tours × (socle + toit + 7 étages × (corps + dalle + 5 fenêtres)) + 12 briques.
   Le pire cas théorique est 334 ; 512 laisse une marge. */
#define BF_MENU_APARTMENT_MAX 512

typedef void (*BfLookQuadFn)(void *ctx, float x, float y, float w, float h,
                             float r, float g, float b, float a);

typedef struct BfUiPalette {
    float bg[3], panel[3], brick[3], brick_light[3], mortar[3];
    float well[3], frame[3], text[3], accent[3];
} BfUiPalette;

typedef struct BfMenuBox {
    float x, y, z;
    float rx, ry, rz;
    float sx, sy, sz;
    float r, g, b;
} BfMenuBox;

/* Palette du cycle Mac (niveau 0 = Nuit baie, accent vert). */
void bf_ui_cycle_palette(int level, BfUiPalette *out);

/* Échelle PixelFont : points Mac * unité / 7 rangées. */
float bf_pixel_scale(float points, float u);

float bf_pixel_width(const char *s, float scale);
/* y = haut du bloc (glyphes à y+3*scale, accents au-dessus). */
void bf_pixel_draw(const char *s, float x, float y, float scale, float maxw, int center,
                   float r, float g, float b, BfLookQuadFn emit, void *ctx);

/* 1 si le glyphe É / é / à … pose un accent visible. */
int bf_pixel_has_accent(uint32_t cp);

const char *bf_ui_start_level_label(void); /* "NIVEAU DE DÉPART" */

/* STYLE :  Puce  Korobeiniki   ou   STYLE :  Aléatoire (Puce)  Fée Dragée
   Mac : Hud.swift:819-825. Sans fichier (index -1), le morceau s'écrit « -- ». */
void bf_title_style_label(const struct BfGame *g, const struct BfView *v, char *buf, int cap);

/* Cadre de briques terre cuite, épaisseur `thick` (titre : 11 u). */
void bf_brick_frame_draw(float x, float y, float w, float h, float thick,
                         const BfUiPalette *pal, BfLookQuadFn emit, void *ctx);

/* Logo bf_title_art peint en 2D dans le rectangle titre. */
void bf_title_art_draw(float t, float x, float y, float w, float h,
                       float accent_r, float accent_g, float accent_b,
                       BfLookQuadFn emit, void *ctx);

/* Immeubles de brique qui tombent à gauche et à droite (fond menu Mac). */
int bf_menu_apartments(float t, float W, float H, BfMenuBox *out, int cap);
/* Boîtes jetées faute de place depuis le dernier reset. 0 = aucune perte. */
int bf_menu_apartment_overflow(void);
void bf_menu_apartment_overflow_reset(void);

#ifdef __cplusplus
}
#endif

#endif
