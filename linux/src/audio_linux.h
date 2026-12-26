#ifndef BF_LINUX_AUDIO_H
#define BF_LINUX_AUDIO_H

#include "blocfugeur.h"

int bf_linux_audio_start(void);
void bf_linux_audio_stop(void);
int bf_linux_audio_active(void);
void bf_linux_audio_pump_bf(BfGame *g, int silent);
void bf_linux_audio_pump_raw(const float *stereo, int frames);
void bf_linux_audio_silence(void);

#endif
