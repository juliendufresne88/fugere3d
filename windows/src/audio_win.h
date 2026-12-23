#ifndef BF_WIN_AUDIO_H
#define BF_WIN_AUDIO_H

#include "blocfugeur.h"

/* Charge XAudio2 dynamiquement et ouvre une voix source 48 kHz stéréo float.
   1 = périphérique prêt, 0 = mode silencieux (aucun blocage). */
int bf_win_audio_start(BfGame *game);

/* Même fil que bf_game_tick : remplit le ring du cœur puis soumet à XAudio2.
   Pause ou volume 0 : sortie silencieuse. Sans périphérique : avance quand même
   le ring pour ne pas figer l'état audio du cœur. */
void bf_win_audio_pump(BfGame *game);

void bf_win_audio_stop(void);

/* 1 si XAudio2 joue réellement, 0 en repli silencieux. */
int bf_win_audio_active(void);

#endif
