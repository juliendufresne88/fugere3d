#ifndef BF_LINUX_CREATIF_H
#define BF_LINUX_CREATIF_H

#include "blocfugeur.h"
#include "hud.h"

void bf_linux_creatif_start(const char *save_dir);
void bf_linux_creatif_stop(void);
void bf_linux_creatif_letter(int letter, double now_ms);
void bf_linux_creatif_event(BfGame *game, int type);
void bf_linux_creatif_tick(BfGame *game, float dt_sec, int phase);
int bf_linux_creatif_record_depart(void);
int bf_linux_creatif_record_battu(int score);
/* Ajoute slogans, commentateur, succès et fin de partie au HUD déjà construit. */
int bf_linux_creatif_draw(const BfView *view, float W, float H, BfHudVert *out, int cap, int nv);

#endif
