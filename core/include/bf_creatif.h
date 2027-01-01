/*
 * Chantier créatif : slogans, fins de partie vivantes, easter egg joual.
 * N'altère ni les règles ni la physique. Chaînes stables, jamais NULL.
 */
#ifndef BF_CREATIF_H
#define BF_CREATIF_H

#include "bf_commentateur.h"
#include "bf_succes.h"
#include "blocfugeur.h"
#include "blocfugeur.h"

#ifdef __cplusplus
extern "C" {
#endif

#define BF_JOUAL_GAP_MS 2500.0
#define BF_JOUAL_CODE_MAX 8

typedef struct BfJoualSecret {
    char buf[BF_JOUAL_CODE_MAX];
    int n;
    double last_ms;
    int joual;
    int toggles;
    int surprise;
} BfJoualSecret;

void bf_joual_reset(BfJoualSecret *s);
/* Lettre A-Z ou a-z. Renvoie 1 si le joual bascule, 2 si un easter egg parle. */
int bf_joual_feed(BfJoualSecret *s, int letter, double now_ms);
int bf_joual_actif(const BfJoualSecret *s);
void bf_joual_set(BfJoualSecret *s, int on);
const char *bf_joual_annonce(int actif);
const char *bf_joual_code_fugeur(void);
const char *bf_joual_code_joual(void);
const char *bf_joual_surprise(const BfJoualSecret *s);

int bf_slogan_count(void);
const char *bf_slogan(int index);
int bf_ambiance_count(void);
const char *bf_ambiance(int index);

/* Titre de fin selon score, niveau, lignes, record. */
const char *bf_over_titre(int score, int level, int lines, int best, int record_battu);
const char *bf_over_sous_titre(int score, int level, int lines, int record_battu);

/* 1 seulement au vrai début d'une partie. Le retour de PAUSE renvoie 0 :
   le record de départ et la session de succès restent ceux du début. */
int bf_partie_commence(int phase_avant, int phase);

/* Toast de fin : sous le bandeau du commentateur, mêmes cotes que le Mac. */
#define BF_COM_BANDE_Y 18.0f
#define BF_COM_BANDE_H 32.0f
#define BF_COM_BANDE_Y0 BF_COM_BANDE_Y
#define BF_COM_BANDE_Y1 (BF_COM_BANDE_Y + BF_COM_BANDE_H)
#define BF_TOAST_FIN_Y 56.0f
#define BF_TOAST_FIN_H 26.0f
#define BF_TOAST_FIN_X_FRAC 0.18f
#define BF_TOAST_FIN_W_FRAC 0.64f
#define BF_TOAST_FIN_GAP 4.0f
float bf_toast_fin_y(float u);
float bf_toast_fin_x(float W, float H);
float bf_toast_fin_w(float W, float H);
int bf_toast_fin_sans_chevauchement(void);

/* Pied du menu titre : bande slogan au-dessus de MODE CHANTIER et THÈME.
   Mêmes cotes Mac / Windows / Linux. y croît vers le bas. */
#define BF_TITLE_FOOTER_U_MIN 0.7f
#define BF_TITLE_SLOGAN_H 44.0f
#define BF_TITLE_SLOGAN_INSET_X 16.0f
#define BF_TITLE_SLOGAN_TEXT0 6.0f
#define BF_TITLE_SLOGAN_TEXT1 24.0f
#define BF_TITLE_FOOTER_GAP 6.0f
#define BF_TITLE_MODE_W 280.0f
#define BF_TITLE_MODE_H 44.0f
#define BF_TITLE_MODE_W_FRAC 0.42f
#define BF_TITLE_THEME_W 300.0f
#define BF_TITLE_THEME_H 40.0f
#define BF_TITLE_THEME_W_FRAC 0.40f
#define BF_TITLE_BTN_MARGIN 18.0f
float bf_title_footer_u(float W, float H);
void bf_title_mode_rect(float W, float H, BfRect *out);
void bf_title_theme_rect(float W, float H, BfRect *out);
void bf_title_slogan_band(float W, float H, BfRect *out);
float bf_title_toast_y(float W, float H);

#ifdef __cplusplus
}
#endif

#endif
