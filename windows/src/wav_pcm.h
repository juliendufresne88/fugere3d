#ifndef BF_WAV_PCM_H
#define BF_WAV_PCM_H

#include <stdint.h>

/* Décodeur WAV PCM RIFF léger (16 bits, mono ou stéréo). Aucune bibliothèque tierce. */
typedef struct BfWavPcm {
    int channels;
    int rate;
    int frames;
    int16_t *samples; /* interleaved, frames * channels */
} BfWavPcm;

/* 1 = lu, 0 = fichier absent ou format non pris en charge. */
int bf_wav_load(const char *path, BfWavPcm *out);
void bf_wav_free(BfWavPcm *w);

#endif
