#ifndef BF_WIN_CREATIF_H
#define BF_WIN_CREATIF_H

#include "blocfugeur.h"
#include "hud.h"

void bf_win_creatif_start(const char *save_dir);
void bf_win_creatif_stop(void);
void bf_win_creatif_letter(int letter, double now_ms);
void bf_win_creatif_event(BfGame *game, int type);
void bf_win_creatif_tick(BfGame *game, float dt_sec, int phase);
int bf_win_creatif_record_depart(void);
int bf_win_creatif_record_battu(int score);
/* Ajoute slogans, commentateur, succès, fin de partie et secret au HUD déjà construit. */
int bf_win_creatif_draw(const BfView *view, float W, float H, BfHudVert *out, int cap, int nv);
int bf_win_creatif_sommets_perdus(void);
void bf_win_creatif_sommets_perdus_reset(void);
int bf_win_creatif_signaler_plafond(void);

#endif
