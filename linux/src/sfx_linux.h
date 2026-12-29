#ifndef BF_LINUX_SFX_H
#define BF_LINUX_SFX_H

#include "blocfugeur.h"

int bf_linux_sfx_start(void);
void bf_linux_sfx_stop(void);
void bf_linux_sfx_event(const BfGame *g, int type, int a, int b);
void bf_linux_sfx_menu(int hit_id);
void bf_linux_sfx_phase(int phase);
void bf_linux_sfx_keys(int phase, uint32_t keys, uint32_t prev_keys);
void bf_linux_sfx_play(const char *id);
void bf_linux_sfx_pump(float gain, int silent);
int bf_linux_sfx_loaded_count(void);

#endif
