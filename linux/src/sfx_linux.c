/* Lecteur SFX WAV Linux. Décode wav_pcm.c et sort sur un périphérique SDL.
   Fichier manquant : l'évènement reste silencieux côté WAV, le cœur continue. */
#include "sfx_linux.h"
#include "paths_linux.h"
#include "wav_pcm.h"

#include <SDL.h>
#include <stdio.h>
#include <string.h>

#define BF_SFX_MAX 24
#define BF_SFX_VOICES 8
#define BF_SFX_RATE 48000
#define BF_SFX_FRAMES 1024

typedef struct SfxClip {
    char id[40];
    BfWavPcm wav;
    int ok;
} SfxClip;

typedef struct SfxVoice {
    int clip;
    double pos;
    int on;
} SfxVoice;

static const char *kIds[BF_SFX_MAX] = {
    "commun/game_over",
    "commun/intro_cinematique_impact",
    "commun/menu_clic",
    "commun/menu_selection",
    "commun/pause",
    "commun/record_nouveau",
    "commun/victoire",
    "blocs/chute_hard_drop",
    "blocs/combo_cascade",
    "blocs/deplacement_bloc",
    "blocs/effacement_ligne",
    "blocs/fievre_combo",
    "blocs/hold_reserve",
    "blocs/montee_niveau",
    "blocs/morph_piece",
    "blocs/pouvoir_arc_en_ciel",
    "blocs/pouvoir_bombe",
    "blocs/pouvoir_perceuse",
    "blocs/pouvoir_secousse",
    "blocs/rotation_bloc",
    "blocs/tetris_quatre_lignes",
    "blocs/verrouillage_bloc",
    NULL};

static SfxClip g_clips[BF_SFX_MAX];
static int g_nclips;
static SfxVoice g_voices[BF_SFX_VOICES];
static int g_ready;
static int g_last_phase = -1;
static SDL_AudioDeviceID g_dev;

static int try_path(SfxClip *clip, const char *path) {
    if (!bf_linux_file_exists(path)) return 0;
    return bf_wav_load(path, &clip->wav);
}

static int load_clip(SfxClip *clip, const char *id) {
    char dir[512], path[768];
    static const char *roots[] = {
        "assets/audio/sfx",
        "../assets/audio/sfx",
        "../../assets/audio/sfx",
        "sfx",
        NULL};
    int i, n;
    snprintf(clip->id, sizeof(clip->id), "%s", id);
    bf_linux_exe_dir(dir, (int)sizeof(dir));
    n = snprintf(path, sizeof(path), "%s/assets/audio/sfx/%s.wav", dir, id);
    if (n > 0 && n < (int)sizeof(path) && try_path(clip, path)) return 1;
    n = snprintf(path, sizeof(path), "%s/sfx/%s.wav", dir, id);
    if (n > 0 && n < (int)sizeof(path) && try_path(clip, path)) return 1;
    for (i = 0; roots[i]; i++) {
        n = snprintf(path, sizeof(path), "%s/%s.wav", roots[i], id);
        if (n > 0 && n < (int)sizeof(path) && try_path(clip, path)) return 1;
    }
    return 0;
}

static int find_clip(const char *id) {
    int i;
    for (i = 0; i < g_nclips; i++) {
        if (g_clips[i].ok && strcmp(g_clips[i].id, id) == 0) return i;
    }
    return -1;
}

void bf_linux_sfx_play(const char *id) {
    int idx, i, slot = -1;
    if (!g_ready || !id) return;
    idx = find_clip(id);
    if (idx < 0) return;
    for (i = 0; i < BF_SFX_VOICES; i++) {
        if (!g_voices[i].on) {
            slot = i;
            break;
        }
    }
    if (slot < 0) slot = 0;
    g_voices[slot].clip = idx;
    g_voices[slot].pos = 0.0;
    g_voices[slot].on = 1;
}

int bf_linux_sfx_start(void) {
    SDL_AudioSpec want;
    int i, n = 0;
    bf_linux_sfx_stop();
    g_nclips = 0;
    for (i = 0; kIds[i]; i++) {
        SfxClip *c = &g_clips[g_nclips];
        memset(c, 0, sizeof(*c));
        c->ok = load_clip(c, kIds[i]);
        if (c->ok) n++;
        g_nclips++;
    }
    memset(g_voices, 0, sizeof(g_voices));
    g_ready = 1;
    g_last_phase = -1;
    if (!SDL_WasInit(SDL_INIT_AUDIO)) {
        if (SDL_InitSubSystem(SDL_INIT_AUDIO) != 0) return n;
    }
    SDL_zero(want);
    want.freq = BF_SFX_RATE;
    want.format = AUDIO_F32SYS;
    want.channels = 2;
    want.samples = BF_SFX_FRAMES;
    g_dev = SDL_OpenAudioDevice(NULL, 0, &want, NULL, 0);
    if (g_dev) SDL_PauseAudioDevice(g_dev, 0);
    return n;
}

void bf_linux_sfx_stop(void) {
    int i;
    for (i = 0; i < g_nclips; i++) bf_wav_free(&g_clips[i].wav);
    memset(g_clips, 0, sizeof(g_clips));
    memset(g_voices, 0, sizeof(g_voices));
    g_nclips = 0;
    g_ready = 0;
    g_last_phase = -1;
    if (g_dev) SDL_CloseAudioDevice(g_dev);
    g_dev = 0;
}

void bf_linux_sfx_event(const BfGame *g, int type, int a, int b) {
    (void)g;
    (void)b;
    switch (type) {
    case BF_EVT_LOCK:
        bf_linux_sfx_play("blocs/verrouillage_bloc");
        break;
    case BF_EVT_CLEAR:
        bf_linux_sfx_play(a >= 4 ? "blocs/tetris_quatre_lignes" : "blocs/effacement_ligne");
        break;
    case BF_EVT_CASCADE:
        bf_linux_sfx_play("blocs/combo_cascade");
        break;
    case BF_EVT_HARDDROP:
        bf_linux_sfx_play("blocs/chute_hard_drop");
        break;
    case BF_EVT_LEVEL:
        bf_linux_sfx_play("blocs/montee_niveau");
        break;
    case BF_EVT_GAMEOVER:
        bf_linux_sfx_play("commun/game_over");
        break;
    case BF_EVT_HOLD:
        bf_linux_sfx_play("blocs/hold_reserve");
        break;
    case BF_EVT_MORPH:
        bf_linux_sfx_play("blocs/morph_piece");
        break;
    case BF_EVT_POWER:
        if (a == BF_POWER_ARC) bf_linux_sfx_play("blocs/pouvoir_arc_en_ciel");
        else if (a == BF_POWER_PERCEUSE) bf_linux_sfx_play("blocs/pouvoir_perceuse");
        else if (a == BF_POWER_SECOUSSE) bf_linux_sfx_play("blocs/pouvoir_secousse");
        else bf_linux_sfx_play("blocs/pouvoir_bombe");
        break;
    default:
        break;
    }
}

void bf_linux_sfx_menu(int hit_id) {
    if (hit_id == BF_HIT_NONE) return;
    if (hit_id == BF_HIT_START || hit_id == BF_HIT_OPTIONS || hit_id == BF_HIT_MUSIC)
        bf_linux_sfx_play("commun/menu_selection");
    else
        bf_linux_sfx_play("commun/menu_clic");
}

void bf_linux_sfx_phase(int phase) {
    if (g_last_phase == BF_PHASE_PLAY && phase == BF_PHASE_PAUSE)
        bf_linux_sfx_play("commun/pause");
    g_last_phase = phase;
}

void bf_linux_sfx_keys(int phase, uint32_t keys, uint32_t prev_keys) {
    uint32_t edge = keys & ~prev_keys;
    if (phase != BF_PHASE_PLAY) return;
    if (edge & (BF_KEY_ROT_CW | BF_KEY_ROT_CCW | BF_KEY_UP))
        bf_linux_sfx_play("blocs/rotation_bloc");
    if (edge & (BF_KEY_LEFT | BF_KEY_RIGHT))
        bf_linux_sfx_play("blocs/deplacement_bloc");
    if (edge & BF_KEY_HARD) bf_linux_sfx_play("blocs/chute_hard_drop");
    if (edge & BF_KEY_HOLD) bf_linux_sfx_play("blocs/hold_reserve");
}

void bf_linux_sfx_pump(float gain, int silent) {
    float buf[BF_SFX_FRAMES * 2];
    int v, i, active = 0;
    if (!g_ready || !g_dev) return;
    if (silent || gain <= 0.0f) {
        for (v = 0; v < BF_SFX_VOICES; v++) g_voices[v].on = 0;
        SDL_ClearQueuedAudio(g_dev);
        return;
    }
    if (gain > 1.0f) gain = 1.0f;
    if (SDL_GetQueuedAudioSize(g_dev) > (Uint32)(BF_SFX_RATE * 2 * (int)sizeof(float) / 8))
        return;
    memset(buf, 0, sizeof(buf));
    for (v = 0; v < BF_SFX_VOICES; v++) {
        SfxVoice *voice = &g_voices[v];
        const SfxClip *clip;
        double step;
        if (!voice->on) continue;
        clip = &g_clips[voice->clip];
        if (!clip->ok || clip->wav.frames <= 0 || clip->wav.rate <= 0) {
            voice->on = 0;
            continue;
        }
        active = 1;
        step = (double)clip->wav.rate / (double)BF_SFX_RATE;
        for (i = 0; i < BF_SFX_FRAMES; i++) {
            int i0, i1;
            float frac, l0, r0, l1, r1, l, r;
            if (voice->pos >= (double)(clip->wav.frames - 1)) {
                voice->on = 0;
                break;
            }
            i0 = (int)voice->pos;
            i1 = i0 + 1;
            if (i1 >= clip->wav.frames) i1 = clip->wav.frames - 1;
            frac = (float)(voice->pos - (double)i0);
            if (clip->wav.channels == 1) {
                l0 = (float)clip->wav.samples[i0] / 32768.0f;
                l1 = (float)clip->wav.samples[i1] / 32768.0f;
                r0 = l0;
                r1 = l1;
            } else {
                l0 = (float)clip->wav.samples[i0 * 2] / 32768.0f;
                r0 = (float)clip->wav.samples[i0 * 2 + 1] / 32768.0f;
                l1 = (float)clip->wav.samples[i1 * 2] / 32768.0f;
                r1 = (float)clip->wav.samples[i1 * 2 + 1] / 32768.0f;
            }
            l = l0 + (l1 - l0) * frac;
            r = r0 + (r1 - r0) * frac;
            buf[i * 2] += l * gain;
            buf[i * 2 + 1] += r * gain;
            if (buf[i * 2] > 1.0f) buf[i * 2] = 1.0f;
            if (buf[i * 2] < -1.0f) buf[i * 2] = -1.0f;
            if (buf[i * 2 + 1] > 1.0f) buf[i * 2 + 1] = 1.0f;
            if (buf[i * 2 + 1] < -1.0f) buf[i * 2 + 1] = -1.0f;
            voice->pos += step;
        }
    }
    if (active) SDL_QueueAudio(g_dev, buf, (Uint32)sizeof(buf));
}

int bf_linux_sfx_loaded_count(void) {
    int i, n = 0;
    for (i = 0; i < g_nclips; i++)
        if (g_clips[i].ok) n++;
    return n;
}
