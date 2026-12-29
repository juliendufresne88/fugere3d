/*
 * Succès / trophées québécois de Bloc Fugère 3D.
 * Débloqués par les évènements réels du cœur. Sauvegarde texte locale.
 * Les chaînes renvoyées sont des littéraux stables (jamais NULL).
 */
#ifndef BF_SUCCES_H
#define BF_SUCCES_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    BF_SUC_PREMIERE = 1,
    BF_SUC_QUADRUPLE = 2,
    BF_SUC_COMBO = 3,
    BF_SUC_CONTREMAITRE = 4,
    BF_SUC_ROI = 5,
    BF_SUC_MARCOTTE = 6,
    BF_SUC_SURVIVANT = 7,
    BF_SUC_RECORD = 8,
    BF_SUC_ASSURANCES = 9,
    BF_SUC_TOURTIERE = 10,
    BF_SUC_JOUAL = 11,
    BF_SUC_CENT_LIGNES = 12,
    BF_SUC_OWEN = 13,
    BF_SUC_DEPART = 14,
    BF_SUC_DOUBLE = 15,
    BF_SUC_TRIPLE = 16,
    BF_SUC_CINQUANTE = 17,
    BF_SUC_MILLE = 18,
    BF_SUC_DEUX_QUAD = 19,
    BF_SUC_SERIE5 = 20,
    BF_SUC_CHUTE = 21,
    BF_SUC_PALIER3 = 22,
    BF_SUC_DIX_LIGNES = 23,
    BF_SUC_HOLD = 24,
    BF_SUC_COUNT = 24
};

#define BF_SUC_TOAST_CAP 16

typedef struct BfSucces {
    uint32_t bits;
    int streak;
    int pending_lock;
    int was_high;
    int recovered;
    int best_ref;
    int start_level;
    int toast[BF_SUC_TOAST_CAP];
    int toast_n;
    int dirty;
    int quad_n;
    int hard_n;
    int hold_n;
} BfSucces;

void bf_succes_clear(BfSucces *s);
void bf_succes_session(BfSucces *s, int best, int start_level);

int bf_succes_count(void);
const char *bf_succes_nom(int id);
const char *bf_succes_desc(int id);
int bf_succes_debloque(const BfSucces *s, int id);
int bf_succes_nb(const BfSucces *s);

/* Débloque un succès. Renvoie 1 seulement la première fois. */
int bf_succes_unlock(BfSucces *s, int id);

/* Réagit à un évènement du cœur. Renvoie le dernier identifiant nouvellement débloqué, sinon 0. */
int bf_succes_event(BfSucces *s, int evt, int a, int score, int best, int level, int lines);

/* Pile en danger / survie, et niveau de départ 9. */
int bf_succes_pulse(BfSucces *s, int stack_high, int score, int best, int level, int lines, int phase_play);

int bf_succes_take_toast(BfSucces *s);
int bf_succes_dirty(const BfSucces *s);
void bf_succes_clear_dirty(BfSucces *s);

int bf_succes_load(const char *path, BfSucces *s);
int bf_succes_save(const char *path, const BfSucces *s);

#ifdef __cplusplus
}
#endif

#endif
