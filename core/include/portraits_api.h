#ifndef BF_PORTRAITS_API_H
#define BF_PORTRAITS_API_H
/* Portraits pixel art partagés (24 x 24) et leur version en voxels 3D :
 * têtes qui tournent sur Y (grille 2 x 3 du menu), figurines qui tombent en
 * arrière-plan (petits corps tassés, bras en l'air), grosse tête de l'orateur
 * en jeu. Projection CPU : quads triés par profondeur, ombrés, à dessiner dans
 * la passe d'interface comme des triangles (0,1,2) et (0,2,3). */
#include <stdint.h>

#define BF_PORTRAIT_W 24
#define BF_PORTRAIT_H 24
#define BF_FIGURE_H 38          /* tête 24 + petit corps */
#define BF_VOXEL_QUADS_MAX 32768
/* Quads refusés faute de place dans le tampon (dernier appel, ou cumul depuis reset). */
int bf_quads_perdus(void);
void bf_quads_perdus_reset(void);

enum {
    BF_FACE_IDLE = 0, BF_FACE_TALK, BF_FACE_CHEER, BF_FACE_WINCE,
    BF_FACE_HOWL, BF_FACE_PROUD, BF_FACE_GASP, BF_FACE_WINK
};

typedef struct BfFaceMood {
    int who;      /* BF_CHAR_* */
    int expr;     /* BF_FACE_* */
    float time;
    float eye_l, eye_r; /* 0 fermé .. 1 ouvert */
    float mouth;        /* 0 .. 1 */
    float brow;         /* -1 .. 1 */
} BfFaceMood;

typedef struct BfArtQuad {
    float x[4], y[4];   /* pixels écran, sens horaire ou non (pas d'élimination) */
    float r, g, b, a;
} BfArtQuad;

/* Remplit les valeurs animées par défaut (clignement, bouche qui parle...). */
void bf_face_mood_make(int who, int expr, float t, float speech_rate, BfFaceMood *m);
/* Grille 24 x h : 0 = vide, sinon 0xFFRRGGBB. h = 24 (tête) ou BF_FIGURE_H (avec corps). */
int bf_portrait_pixels(const BfFaceMood *m, int with_body, uint32_t *px, int h);

/* Une figure en voxels centrée en (cx, cy), vox = taille d'un pixel en pixels écran. */
int bf_voxel_figure(const BfFaceMood *m, int with_body, float cx, float cy, float vox, float yaw, float pitch,
                    float alpha, BfArtQuad *out, int cap);
/* Grille 2 x 3 de têtes qui tournent (Hugo, Sam, Maxime / Owen, Filou, Hélène) dans le rectangle. */
int bf_menu_heads(float t, float x, float y, float w, float h,
                 int hover_who, int focus_who, int selected_who,
                 BfArtQuad *out, int cap);
/* Figurines (et quelques tétrominos) qui tombent depuis le bas du titre (spawn_y, pixels).
 * 8 colonnes virtuelles invisibles ; à chaque réapparition, une colonne libre au hasard.
 * unit = échelle d'interface. */
int bf_menu_fall(float t, float W, float H, float unit, float spawn_y, BfArtQuad *out, int cap);
/* Grosse tête de l'orateur : on = secondes depuis l'apparition, off = secondes depuis la fin
 * (négatif si encore affichée). Retourne 0 quand elle est sortie. */
int bf_speaker_head(const BfFaceMood *m, float on, float off, float x, float y, float w, float h, BfArtQuad *out,
                    int cap);
/* Blocs / tétrominos 3D du fond du menu : rotation perpétuelle sur 2 axes, sauts, mêmes quads projetés que les têtes. À peindre après bf_menu_fall, avant la carte. */
int bf_menu_decor(float t, float W, float H, float unit, BfArtQuad *out, int cap);
/* Décalage d'une brique de cadre : fuite radiale devant le pointeur, ressort et rebond, flottement. */
/* Gain unique du tremblement d'origine (Julien : un peu plus fort que 1.0). */
#ifndef BF_BRICK_TREMBLE_GAIN
#define BF_BRICK_TREMBLE_GAIN 1.4f
#endif
void bf_ui_brick_offset(float hx, float hy, float mx, float my, float t, float *ox, float *oy);
void bf_ui_brick_repel_mode(int strong); /* 1 = menu principal (fort), 0 = doux */
/* Briques de cadre vivantes et nombre d'éjections (réécriture d'un slot plein). */
void bf_ui_brick_stats(int *used, int *evicted);
/* Pulsation de la brillance jaune des boutons touchés : 0 .. 1, continue. */
float bf_ui_glow(float t);

#endif
