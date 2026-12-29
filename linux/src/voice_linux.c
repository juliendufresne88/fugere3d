/* Voix des personnages : mêmes clips ElevenLabs que Mac et Windows.
   voices/<perso>_<intro|quip|over>_<index>.mp3, décodés par dr_mp3. */
#include "voice_linux.h"
#include "paths_linux.h"

#include <SDL.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define DR_MP3_IMPLEMENTATION
#include "dr_mp3.h"

#define BF_VO_RATE 48000

static const char *kWho[] = {"", "hugo", "maxime", "sam", "milou", "owen", "helene"};
static const char *kKind[] = {"", "intro", "quip", "over"};

static SDL_AudioDeviceID g_dev;
static int g_ok;
static uint32_t g_last_serial;
static int g_playing;
static int g_hold_ms;
static Uint32 g_hold_until;

static int clip_path(int who, int kind, int index, char *out, int cap) {
    char dir[512], voices[640], name[80], path[768];
    static const char *roots[] = {"", "../macos/", "../../macos/"};
    int i, r, n;
    if (who < 1 || who > 6 || kind < 1 || kind > 3 || !out || cap < 8) return 0;
    snprintf(name, sizeof(name), "%s_%s_%d.mp3", kWho[who], kKind[kind], index);
    bf_linux_exe_dir(dir, (int)sizeof(dir));
    for (r = 0; r < 3; r++) {
        n = snprintf(voices, sizeof(voices), "%s/%svoices", dir, roots[r]);
        if (n > 0 && n < (int)sizeof(voices) &&
            bf_linux_join(path, (int)sizeof(path), voices, name) && bf_linux_file_exists(path)) {
            if ((int)strlen(path) >= cap) return 0;
            memcpy(out, path, strlen(path) + 1);
            return 1;
        }
        n = snprintf(path, sizeof(path), "%s/%s%s", dir, roots[r], name);
        if (n > 0 && n < (int)sizeof(path) && bf_linux_file_exists(path)) {
            if ((int)strlen(path) >= cap) return 0;
            memcpy(out, path, strlen(path) + 1);
            return 1;
        }
    }
    /* Lancement depuis linux/ ou la racine du dépôt. */
    for (i = 0; i < 2; i++) {
        const char *base = i == 0 ? "voices" : "../macos/voices";
        if (bf_linux_join(path, (int)sizeof(path), base, name) && bf_linux_file_exists(path)) {
            if ((int)strlen(path) >= cap) return 0;
            memcpy(out, path, strlen(path) + 1);
            return 1;
        }
    }
    return 0;
}

static int decode_clip(const char *path, float gain, float **out, int *frames) {
    drmp3_config cfg;
    drmp3_uint64 n = 0;
    float *src;
    float *dst;
    int src_n, dst_n, i, ch, sr;
    double step, pos;
    if (!path || !out || !frames) return 0;
    *out = NULL;
    *frames = 0;
    memset(&cfg, 0, sizeof(cfg));
    src = drmp3_open_file_and_read_pcm_frames_f32(path, &cfg, &n, NULL);
    if (!src || n == 0 || cfg.channels < 1 || cfg.sampleRate < 8000) {
        if (src) drmp3_free(src, NULL);
        return 0;
    }
    src_n = (int)n;
    ch = (int)cfg.channels;
    sr = (int)cfg.sampleRate;
    dst_n = (int)((double)src_n * (double)BF_VO_RATE / (double)sr + 0.5);
    if (dst_n < 1) dst_n = 1;
    dst = (float *)malloc((size_t)dst_n * 2u * sizeof(float));
    if (!dst) {
        drmp3_free(src, NULL);
        return 0;
    }
    if (gain < 0) gain = 0;
    if (gain > 1) gain = 1;
    step = (double)sr / (double)BF_VO_RATE;
    pos = 0;
    for (i = 0; i < dst_n; i++) {
        int i0 = (int)pos;
        int i1 = i0 + 1;
        float frac = (float)(pos - (double)i0);
        float l0, r0, l1, r1, l, r;
        if (i0 >= src_n) i0 = src_n - 1;
        if (i1 >= src_n) i1 = src_n - 1;
        if (ch == 1) {
            l0 = r0 = src[i0];
            l1 = r1 = src[i1];
        } else {
            l0 = src[i0 * ch];
            r0 = src[i0 * ch + 1];
            l1 = src[i1 * ch];
            r1 = src[i1 * ch + 1];
        }
        l = l0 + (l1 - l0) * frac;
        r = r0 + (r1 - r0) * frac;
        dst[i * 2] = l * gain;
        dst[i * 2 + 1] = r * gain;
        pos += step;
    }
    drmp3_free(src, NULL);
    *out = dst;
    *frames = dst_n;
    return 1;
}

static void stop_clip(void) {
    if (g_dev) SDL_ClearQueuedAudio(g_dev);
    g_playing = 0;
    g_hold_ms = 0;
    g_hold_until = 0;
}

static int start_clip(const char *path, float gain, int *duration_ms) {
    float *pcm = NULL;
    int frames = 0;
    if (!g_ok || !g_dev) return 0;
    stop_clip();
    if (!decode_clip(path, gain, &pcm, &frames) || !pcm) return 0;
    if (SDL_QueueAudio(g_dev, pcm, (Uint32)(frames * 2 * (int)sizeof(float))) != 0) {
        free(pcm);
        return 0;
    }
    free(pcm);
    g_playing = 1;
    if (duration_ms) *duration_ms = (frames * 1000) / BF_VO_RATE;
    return 1;
}

static int still_speaking(void) {
    if (g_playing && g_dev) {
        if (SDL_GetQueuedAudioSize(g_dev) == 0) g_playing = 0;
    }
    if (g_hold_until && SDL_GetTicks() < g_hold_until) return 1;
    if (g_hold_until && SDL_GetTicks() >= g_hold_until) {
        g_hold_until = 0;
        g_hold_ms = 0;
    }
    return g_playing;
}

int bf_linux_voice_start(void) {
    SDL_AudioSpec want;
    if (g_ok) return 1;
    if (!SDL_WasInit(SDL_INIT_AUDIO)) {
        if (SDL_InitSubSystem(SDL_INIT_AUDIO) != 0) return 0;
    }
    SDL_zero(want);
    want.freq = BF_VO_RATE;
    want.format = AUDIO_F32SYS;
    want.channels = 2;
    want.samples = 1024;
    want.callback = NULL;
    g_dev = SDL_OpenAudioDevice(NULL, 0, &want, NULL, 0);
    if (!g_dev) return 0;
    SDL_PauseAudioDevice(g_dev, 0);
    g_ok = 1;
    g_last_serial = 0;
    return 1;
}

void bf_linux_voice_silence(void) { stop_clip(); }

void bf_linux_voice_pump(BfGame *game) {
    BfView v;
    char path[1024];
    float gain;
    int started = 0;
    int ms = 0;
    if (!game) return;
    memset(&v, 0, sizeof(v));
    bf_view(game, &v);
    if (!v.voice_on || v.phase == BF_PHASE_PAUSE) {
        if (bf_game_voice_busy(game) || g_playing || g_hold_until) {
            stop_clip();
            bf_game_set_voice_busy(game, 0);
        }
        return;
    }
    gain = bf_voice_gain(game);
    if (v.speech_who != 0 && v.speech_serial != g_last_serial && v.speech_text && v.speech_text[0]) {
        g_last_serial = v.speech_serial;
        if (clip_path(v.speech_who, v.speech_kind, v.speech_index, path, (int)sizeof(path)))
            started = start_clip(path, gain, &ms);
        if (started) {
            bf_game_set_speech_audio_ms(game, ms > 0 ? ms : 800);
        } else {
            /* Pas de clip : on garde la durée de lecture pour l'intro, comme le repli Mac. */
            ms = (int)strlen(v.speech_text) * 70;
            if (ms < 800) ms = 800;
            stop_clip();
            g_hold_ms = ms;
            g_hold_until = SDL_GetTicks() + (Uint32)ms;
            bf_game_set_speech_audio_ms(game, ms);
            started = 1;
        }
        bf_game_set_voice_busy(game, started ? 1 : 0);
    } else if (bf_game_voice_busy(game) && !still_speaking()) {
        bf_game_set_voice_busy(game, 0);
    }
}

void bf_linux_voice_stop(void) {
    stop_clip();
    if (g_dev) SDL_CloseAudioDevice(g_dev);
    g_dev = 0;
    g_ok = 0;
    g_last_serial = 0;
}
