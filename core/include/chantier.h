/*
 * Mode Chantier — campagne de niveaux dessinés, et thème Porte-Crayons Jaunes.
 * Module autonome : le mode Classique et ses règles restent inchangés.
 * Les cases de chantier utilisent les identifiants 8 (débris marqué) et
 * 9 (échafaudage). Le puits Classique n'écrit jamais ces valeurs.
 */
#ifndef BLOCFUGEUR_CHANTIER_H
#define BLOCFUGEUR_CHANTIER_H

/* blocfugeur.h inclut ce fichier en fin de contrat, comme gilligan.h. */
#ifndef BLOCFUGEUR_H
#include "blocfugeur.h"
#endif

#ifdef __cplusplus
extern "C" {
#endif

#define BF_CHANTIER_LEVELS 8
#define BF_CELL_DEBRIS 8
#define BF_CELL_SCAFFOLD 9

enum {
    BF_CHANTIER_OBJ_DEBRIS = 1,
    BF_CHANTIER_OBJ_SURVIVE = 2,
    BF_CHANTIER_OBJ_LINES = 3
};

enum {
    BF_CHANTIER_IDLE = 0,
    BF_CHANTIER_PLAY = 1,
    BF_CHANTIER_WON = 2,
    BF_CHANTIER_LOST = 3
};

enum {
    BF_THEME_CLASSIQUE = 0,
    BF_THEME_PORTE_CRAYONS = 1,
    BF_THEME_COUNT = 2
};

typedef struct BfChantier {
    int theme;
    int unlocked;     /* plus haut index jouable, 0 .. BF_CHANTIER_LEVELS-1 */
    int completed;    /* masque des niveaux réussis */
    int active;       /* 1 = une manche de chantier est en cours ou vient de finir */
    int level;        /* index 0 .. 7 */
    int status;
    int progress;
    int goal;
    int objective;
    int debris_left;
    int pieces_locked;
} BfChantier;

int bf_chantier_level_count(void);
const char *bf_chantier_level_name(int level);
const char *bf_chantier_level_blurb(int level);
const char *bf_chantier_level_consigne(int level);
const char *bf_chantier_regles(void);
const char *bf_chantier_commandes_clavier(void);
const char *bf_chantier_commandes_manette(void);
int bf_chantier_level_objective(int level);
int bf_chantier_level_goal(int level);
int bf_chantier_level_start(int level);
/* 0 vide, 8 débris marqué, 9 échafaudage. y = 0 au plancher. */
int bf_chantier_layout_cell(int level, int x, int y);
int bf_chantier_layout_debris(int level);
int bf_chantier_layout_height(int level);
int bf_chantier_layout_has_full_row(int level);

void bf_chantier_reset(BfChantier *s);
int bf_chantier_clamp_theme(int theme);
void bf_chantier_set_theme(BfChantier *s, int theme);
int bf_chantier_theme(const BfChantier *s);
const char *bf_chantier_theme_name(int theme);

int bf_chantier_unlocked(const BfChantier *s, int level);
int bf_chantier_completed(const BfChantier *s, int level);

int bf_chantier_load(const char *path, BfChantier *s);
int bf_chantier_save(const char *path, const BfChantier *s);

/* Prépare le puits : départ NES, puis pose le plan du niveau. 1 si lancé. */
int bf_chantier_begin(BfChantier *s, BfGame *g, int level);
void bf_chantier_sync(BfChantier *s, BfGame *g);
void bf_chantier_abandon(BfChantier *s);

int bf_chantier_status(const BfChantier *s);
int bf_chantier_progress(const BfChantier *s);
int bf_chantier_goal(const BfChantier *s);
int bf_chantier_objective(const BfChantier *s);
const char *bf_chantier_objective_text(const BfChantier *s);
int bf_chantier_cell_kind(const BfGame *g, int x, int y);

#ifdef __cplusplus
}
#endif

#endif
