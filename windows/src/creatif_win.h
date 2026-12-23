#ifndef BF_WIN_CREATIF_H
#define BF_WIN_CREATIF_H

#include "blocfugeur.h"
#include "hud.h"

void bf_win_creatif_start(const char *save_dir);
void bf_win_creatif_stop(void);
void bf_win_creatif_letter(int letter, double now_ms);
void bf_win_creatif_event(BfGame *g, int type);
void bf_win_creatif_tick(BfGame *g, float dt, int phase);
void bf_win_creatif_save(void);

/* Ajoute slogans, commentateur, succès et fin de partie au HUD déjà commencé. */
void bf_win_creatif_overlay(const BfView *view, float W, float H);

#endif
