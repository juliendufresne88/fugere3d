#ifndef BF_WIN_SFX_H
#define BF_WIN_SFX_H

#include "blocfugeur.h"

/* Charge les WAV PCM de assets/audio/sfx. Fichier manquant : repli synthèse du cœur. */
int bf_win_sfx_start(void);
void bf_win_sfx_stop(void);

/* Déclenche un effet à partir d'un évènement du cœur (BF_EVT_*). */
void bf_win_sfx_event(const BfGame *g, int type, int a, int b);

/* Clic menu, pause, rotation / déplacement / chute rapide hors évènement. */
void bf_win_sfx_menu(int hit_id);
void bf_win_sfx_phase(int phase);
void bf_win_sfx_keys(int phase, uint32_t keys, uint32_t prev_keys);

/* Mixe les voix SFX dans un tampon stéréo float déjà rempli par le cœur.
   dst_rate = fréquence de sortie (48 kHz). gain 0..1. */
void bf_win_sfx_mix(float *interleaved_stereo, int frames, int dst_rate, float gain);

int bf_win_sfx_loaded_count(void);

#endif
