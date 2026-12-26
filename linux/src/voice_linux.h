#ifndef BF_LINUX_VOICE_H
#define BF_LINUX_VOICE_H

#include "blocfugeur.h"

int bf_linux_voice_start(void);
void bf_linux_voice_stop(void);
void bf_linux_voice_pump(BfGame *game);
void bf_linux_voice_silence(void);

#endif
