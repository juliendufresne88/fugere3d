#ifndef BF_WIN_PAD_H
#define BF_WIN_PAD_H

#include "blocfugeur.h"

#include <stdint.h>

typedef struct BfWinPadOut {
    uint32_t keys;     /* masque BF_KEY_* à fusionner avec le clavier */
    int music_toggle;  /* 1 = front montant Y, comme la touche M */
} BfWinPadOut;

/* Charge XInput dynamiquement (xinput1_4 / 1_3 / 9_1_0). 1 = DLL trouvée. */
int bf_win_pad_start(void);
void bf_win_pad_stop(void);

/* Lit la première manette branchée. Hors focus : masque vide.
   En partie : directions tenues (DAS du cœur). Dans les menus : répétition. */
void bf_win_pad_poll(BfGame *game, int focused, uint32_t now_ms, BfWinPadOut *out);

#endif
