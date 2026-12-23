/* Sortie SDL branchée sur la synthèse du cœur. Repli silencieux sans carte son. */
#include "audio_linux.h"

#include <SDL.h>
#include <string.h>

#define BF_AUD_RATE 48000
#define BF_AUD_FRAMES 1024
#define BF_AUD_TARGET 4096

static SDL_AudioDeviceID g_dev;
static int g_ok;

int bf_linux_audio_start(void) {
    SDL_AudioSpec want, have;
    if (g_ok) return 1;
    if (!SDL_WasInit(SDL_INIT_AUDIO)) {
        if (SDL_InitSubSystem(SDL_INIT_AUDIO) != 0) return 0;
    }
    SDL_zero(want);
    want.freq = BF_AUD_RATE;
    want.format = AUDIO_F32SYS;
    want.channels = 2;
    want.samples = BF_AUD_FRAMES;
    want.callback = NULL;
    g_dev = SDL_OpenAudioDevice(NULL, 0, &want, &have, 0);
    if (!g_dev) return 0;
    SDL_PauseAudioDevice(g_dev, 0);
    g_ok = 1;
    return 1;
}

void bf_linux_audio_stop(void) {
    if (g_dev) SDL_CloseAudioDevice(g_dev);
    g_dev = 0;
    g_ok = 0;
}

int bf_linux_audio_active(void) { return g_ok; }

void bf_linux_audio_silence(void) {
    if (g_dev) SDL_ClearQueuedAudio(g_dev);
}

void bf_linux_audio_pump_raw(const float *stereo, int frames) {
    Uint32 queued;
    if (!g_ok || !stereo || frames <= 0) return;
    queued = SDL_GetQueuedAudioSize(g_dev);
    if (queued > (Uint32)(BF_AUD_RATE * 2 * (int)sizeof(float) / 4)) return;
    SDL_QueueAudio(g_dev, stereo, (Uint32)(frames * 2 * (int)sizeof(float)));
}

void bf_linux_audio_pump_bf(BfGame *g, int silent) {
    float buf[BF_AUD_FRAMES * 2];
    int have;
    if (!g) return;
    have = bf_audio_queued(g);
    if (have < BF_AUD_TARGET)
        bf_audio_render(g, BF_AUD_RATE, BF_AUD_TARGET - have);
    if (silent || !g_ok) {
        while (bf_audio_queued(g) > BF_AUD_FRAMES)
            bf_audio_read(g, buf, BF_AUD_FRAMES);
        if (g_ok) bf_linux_audio_silence();
        return;
    }
    while (bf_audio_queued(g) >= BF_AUD_FRAMES) {
        Uint32 queued = SDL_GetQueuedAudioSize(g_dev);
        if (queued > (Uint32)(BF_AUD_FRAMES * 2 * (int)sizeof(float) * 6)) break;
        bf_audio_read(g, buf, BF_AUD_FRAMES);
        SDL_QueueAudio(g_dev, buf, (Uint32)sizeof(buf));
    }
}
