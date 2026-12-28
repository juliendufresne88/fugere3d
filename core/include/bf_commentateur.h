/*
 * Commentateur québécois de Bloc Fugère 3D.
 * Module autonome : réagit aux moments forts, sans toucher aux règles ni à la physique.
 * Les chaînes renvoyées sont des littéraux stables (jamais NULL).
 */
#ifndef BF_COMMENTATEUR_H
#define BF_COMMENTATEUR_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    BF_COM_NONE = 0,
    BF_COM_LIGNE1 = 1,
    BF_COM_LIGNE2 = 2,
    BF_COM_LIGNE3 = 3,
    BF_COM_QUADRUPLE = 4,
    BF_COM_COMBO = 5,
    BF_COM_NIVEAU = 6,
    BF_COM_DANGER = 7,
    BF_COM_RECORD = 8,
    BF_COM_FIN = 9,
    BF_COM_JOUAL = 10,
    BF_COM_KIND_COUNT = 11
};

#define BF_COM_COOLDOWN_SEC 2.4f
#define BF_COM_LIFE_SEC 3.6f
#define BF_COM_DANGER_HOLD_SEC 8.0f

typedef struct BfCommentateur {
    int joual;
    int streak;
    int pending_lock;
    int danger_latch;
    int record_latch;
    int best_ref;
    int last_kind;
    int rot[BF_COM_KIND_COUNT];
    float cooldown;
    float life;
    float danger_hold;
    uint32_t serial;
    const char *text;
} BfCommentateur;

void bf_com_reset(BfCommentateur *c);
void bf_com_session(BfCommentateur *c, int best);
void bf_com_set_joual(BfCommentateur *c, int on);
int bf_com_joual(const BfCommentateur *c);
void bf_com_tick(BfCommentateur *c, float dt);

/* Réagit à un évènement du cœur (BF_EVT_*). Renvoie 1 si une nouvelle réplique est prête. */
int bf_com_event(BfCommentateur *c, int evt, int a, int score, int best, int level, int lines);
int bf_com_annonce_joual(BfCommentateur *c);

/* À appeler chaque image : pile en danger, record en cours. */
int bf_com_pulse(BfCommentateur *c, int stack_high, int score, int best, int phase_play);

const char *bf_com_texte(const BfCommentateur *c);
float bf_com_vie(const BfCommentateur *c);
uint32_t bf_com_serial(const BfCommentateur *c);
int bf_com_kind(const BfCommentateur *c);

int bf_com_ligne_count(int kind, int joual);
const char *bf_com_ligne(int kind, int joual, int index);

#ifdef __cplusplus
}
#endif

#endif
