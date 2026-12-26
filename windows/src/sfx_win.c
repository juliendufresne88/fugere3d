/* Lecteur SFX WAV pour le client Windows. Mixé par-dessus bf_audio_read.
   Si un fichier manque, l'évènement reste silencieux côté WAV et le cœur
   continue (musique puce, tocs de menu, stingers). */
#include "sfx_win.h"
#include "wav_pcm.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdio.h>
#include <string.h>

#define BF_SFX_MAX 24
#define BF_SFX_VOICES 8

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

static SfxClip g_clips[BF_SFX_MAX];
static int g_nclips;
static SfxVoice g_voices[BF_SFX_VOICES];
static int g_ready;
static int g_last_phase = -1;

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

static int file_exists(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return 0;
    fclose(f);
    return 1;
}

static void exe_dir(char *out, int cap) {
    DWORD n;
    int i;
    if (!out || cap < 4) return;
    n = GetModuleFileNameA(NULL, out, (DWORD)cap);
    if (n == 0 || n >= (DWORD)cap) {
        snprintf(out, (size_t)cap, ".");
        return;
    }
    for (i = (int)n - 1; i >= 0; i--) {
        if (out[i] == '\\' || out[i] == '/') {
            out[i] = 0;
            return;
        }
    }
    snprintf(out, (size_t)cap, ".");
}

static int try_load(SfxClip *clip, const char *path) {
    if (!file_exists(path)) return 0;
    return bf_wav_load(path, &clip->wav);
}

static int load_clip(SfxClip *clip, const char *id) {
    char dir[MAX_PATH];
    char path[MAX_PATH * 2];
    const char *roots[6];
    int i;
    exe_dir(dir, (int)sizeof(dir));
    roots[0] = dir;
    roots[1] = ".";
    roots[2] = "..";
    roots[3] = "../..";
    roots[4] = "../../..";
    roots[5] = NULL;
    snprintf(clip->id, sizeof(clip->id), "%s", id);
    for (i = 0; roots[i]; i++) {
        snprintf(path, sizeof(path), "%s/assets/audio/sfx/%s.wav", roots[i], id);
        if (try_load(clip, path)) return 1;
        snprintf(path, sizeof(path), "%s/sfx/%s.wav", roots[i], id);
        if (try_load(clip, path)) return 1;
    }
    snprintf(path, sizeof(path), "assets/audio/sfx/%s.wav", id);
    if (try_load(clip, path)) return 1;
    return 0;
}

static int find_clip(const char *id) {
    int i;
    for (i = 0; i < g_nclips; i++) {
        if (g_clips[i].ok && strcmp(g_clips[i].id, id) == 0) return i;
    }
    return -1;
}

static void play_id(const char *id) {
    int idx, i, slot = -1;
    if (!g_ready || !id) return;
    idx = find_clip(id);
    if (idx < 0) return; /* repli : synthèse du cœur inchangée */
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

int bf_win_sfx_start(void) {
    int i, n = 0;
    bf_win_sfx_stop();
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
    return n;
}

void bf_win_sfx_stop(void) {
    int i;
    for (i = 0; i < g_nclips; i++) bf_wav_free(&g_clips[i].wav);
    memset(g_clips, 0, sizeof(g_clips));
    memset(g_voices, 0, sizeof(g_voices));
    g_nclips = 0;
    g_ready = 0;
    g_last_phase = -1;
}

void bf_win_sfx_event(const BfGame *g, int type, int a, int b) {
    (void)g;
    (void)b;
    switch (type) {
    case BF_EVT_LOCK:
        play_id("blocs/verrouillage_bloc");
        break;
    case BF_EVT_CLEAR:
        if (a >= 4) play_id("blocs/tetris_quatre_lignes");
        else play_id("blocs/effacement_ligne");
        break;
    case BF_EVT_CASCADE:
        play_id("blocs/combo_cascade");
        break;
    case BF_EVT_HARDDROP:
        play_id("blocs/chute_hard_drop");
        break;
    case BF_EVT_LEVEL:
        play_id("blocs/montee_niveau");
        break;
    case BF_EVT_GAMEOVER:
        play_id("commun/game_over");
        break;
    case BF_EVT_HOLD:
        play_id("blocs/hold_reserve");
        break;
    case BF_EVT_MORPH:
        play_id("blocs/morph_piece");
        break;
    case BF_EVT_POWER:
        if (a == BF_POWER_BOMBE) play_id("blocs/pouvoir_bombe");
        else if (a == BF_POWER_ARC) play_id("blocs/pouvoir_arc_en_ciel");
        else if (a == BF_POWER_PERCEUSE) play_id("blocs/pouvoir_perceuse");
        else if (a == BF_POWER_SECOUSSE) play_id("blocs/pouvoir_secousse");
        else play_id("blocs/pouvoir_bombe");
        break;
    default:
        break;
    }
}

void bf_win_sfx_menu(int hit_id) {
    if (hit_id == BF_HIT_NONE) return;
    if (hit_id == BF_HIT_START || hit_id == BF_HIT_OPTIONS || hit_id == BF_HIT_MUSIC)
        play_id("commun/menu_selection");
    else
        play_id("commun/menu_clic");
}

void bf_win_sfx_phase(int phase) {
    if (g_last_phase == BF_PHASE_PLAY && phase == BF_PHASE_PAUSE) play_id("commun/pause");
    if (g_last_phase != BF_PHASE_OVER && phase == BF_PHASE_OVER) {
        /* BF_EVT_GAMEOVER joue déjà game_over ; rien de plus ici. */
    }
    g_last_phase = phase;
}

void bf_win_sfx_keys(int phase, uint32_t keys, uint32_t prev_keys) {
    uint32_t edge = keys & ~prev_keys;
    if (phase != BF_PHASE_PLAY) return;
    if (edge & (BF_KEY_ROT_CW | BF_KEY_ROT_CCW | BF_KEY_UP)) play_id("blocs/rotation_bloc");
    if (edge & (BF_KEY_LEFT | BF_KEY_RIGHT)) play_id("blocs/deplacement_bloc");
    if (edge & BF_KEY_HARD) play_id("blocs/chute_hard_drop");
    if (edge & BF_KEY_HOLD) play_id("blocs/hold_reserve");
}

void bf_win_sfx_mix(float *interleaved_stereo, int frames, int dst_rate, float gain) {
    int v, i;
    if (!g_ready || !interleaved_stereo || frames <= 0 || dst_rate <= 0) return;
    if (gain <= 0.0f) {
        for (v = 0; v < BF_SFX_VOICES; v++) g_voices[v].on = 0;
        return;
    }
    if (gain > 1.0f) gain = 1.0f;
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
        step = (double)clip->wav.rate / (double)dst_rate;
        for (i = 0; i < frames; i++) {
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
            interleaved_stereo[i * 2] += l * gain;
            interleaved_stereo[i * 2 + 1] += r * gain;
            if (interleaved_stereo[i * 2] > 1.0f) interleaved_stereo[i * 2] = 1.0f;
            if (interleaved_stereo[i * 2] < -1.0f) interleaved_stereo[i * 2] = -1.0f;
            if (interleaved_stereo[i * 2 + 1] > 1.0f) interleaved_stereo[i * 2 + 1] = 1.0f;
            if (interleaved_stereo[i * 2 + 1] < -1.0f) interleaved_stereo[i * 2 + 1] = -1.0f;
            voice->pos += step;
        }
    }
}

int bf_win_sfx_loaded_count(void) {
    int i, n = 0;
    for (i = 0; i < g_nclips; i++)
        if (g_clips[i].ok) n++;
    return n;
}
