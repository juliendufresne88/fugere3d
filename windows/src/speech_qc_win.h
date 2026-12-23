#ifndef BF_WIN_SPEECH_QC_H
#define BF_WIN_SPEECH_QC_H

#include "blocfugeur.h"

/* Choisit les index de réplique dans textes_qc.c, sans attendre le cœur PR #11. */
void bf_win_speech_qc_tick(BfGame *game);

int bf_win_speech_qc_who(void);
int bf_win_speech_qc_kind(void);
int bf_win_speech_qc_index(void);
const char *bf_win_speech_qc_texte(void);

#endif
