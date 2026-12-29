#ifndef BF_WIN_TEXTES_QC_H
#define BF_WIN_TEXTES_QC_H

#include "blocfugeur.h"

/* Textes de la PR #11, copiés pour le client Windows.
   Le cœur de cette pile n'exporte pas encore ces chaînes. */

const BfCharBio *bf_win_qc_bio(int who);
const char *bf_win_qc_speech(int who, int kind, int index);
int bf_win_qc_intro_lines(int who);
int bf_win_qc_quip_count(int who);

int bf_win_qc_slogan_count(void);
const char *bf_win_qc_slogan(int index);
int bf_win_qc_ambiance_count(void);
const char *bf_win_qc_ambiance(int index);

const char *bf_win_qc_over_titre(int score, int level, int lines, int best, int record_battu);
const char *bf_win_qc_over_sous_titre(int score, int level, int lines, int record_battu);

/* Texte à afficher : réplique QC si l'index existe, sinon le texte du cœur. */
const char *bf_win_qc_speech_affiche(const BfView *v);

#endif
