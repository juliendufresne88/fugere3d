#ifndef BF_WIN_SECRET_H
#define BF_WIN_SECRET_H

#include "blocfugeur.h"

void bf_win_secret_reset(void);
/* Clic souris. Renvoie 1 si le clic a été consommé par le secret (5e clic). */
int bf_win_secret_click(BfGame *game, int hit_id, double now_ms);
void bf_win_secret_restore(BfGame *game, int hit_id);
void bf_win_secret_other(void);
void bf_win_secret_tick(float dt_sec);
const char *bf_win_secret_message(void);
int bf_win_secret_pong_present(void);
int bf_win_secret_gilligan_present(void);

#endif
