/* Sortie XAudio2 branchée sur bf_audio_render / bf_audio_read.
   La synthèse reste celle du cœur (musique puce, tocs de menu, stingers).
   XAudio2 est chargé à l'exécution : pas de DLL tierce, repli silencieux. */
#include "audio_win.h"
#include "audio_dev_win.h"
#include "sfx_win.h"

#define WIN32_LEAN_AND_MEAN
#define COBJMACROS
#define CINTERFACE
#include <windows.h>
#include <mmreg.h>
#include <xaudio2.h>

#include <string.h>

#define BF_AUD_RATE 48000
#define BF_AUD_FRAMES 2048
#define BF_AUD_SLOTS 4
#define BF_AUD_TARGET 4096

typedef HRESULT(WINAPI *BfXAudio2CreateFn)(IXAudio2 **, UINT32, XAUDIO2_PROCESSOR);

static HMODULE g_dll;
static BfXAudio2CreateFn g_create;
static IXAudio2 *g_xa;
static IXAudio2MasteringVoice *g_master;
static IXAudio2SourceVoice *g_source;
static float g_storage[BF_AUD_SLOTS][BF_AUD_FRAMES * 2];
static float g_discard[BF_AUD_FRAMES * 2];
static int g_slot;
static int g_ok;
static int g_com;
static int g_was_pause;
static BfGame *g_game;

static void drain_ring(BfGame *game) {
    int guard = 0;
    if (!game) return;
    while (bf_audio_queued(game) > 0 && guard < 64) {
        bf_audio_read(game, g_discard, BF_AUD_FRAMES);
        guard++;
    }
}

static void keep_core_clock(BfGame *game) {
    int have;
    if (!game) return;
    have = bf_audio_queued(game);
    if (have < BF_AUD_TARGET)
        bf_audio_render(game, BF_AUD_RATE, BF_AUD_TARGET - have);
    drain_ring(game);
}

static void fill_core(BfGame *game) {
    int have;
    if (!game) return;
    have = bf_audio_queued(game);
    if (have < BF_AUD_TARGET)
        bf_audio_render(game, BF_AUD_RATE, BF_AUD_TARGET - have);
}

static int submit_frames(BfGame *game, int silent) {
    XAUDIO2_VOICE_STATE st;
    XAUDIO2_BUFFER xb;
    float *buf;
    HRESULT hr;
    if (!g_ok || !g_source) return 0;
    memset(&st, 0, sizeof(st));
    IXAudio2SourceVoice_GetState(g_source, &st, 0);
    if (st.BuffersQueued >= 3) return 0;
    buf = g_storage[g_slot];
    g_slot = (g_slot + 1) % BF_AUD_SLOTS;
    if (silent || !game) {
        memset(buf, 0, sizeof(g_storage[0]));
    } else {
        fill_core(game);
        bf_audio_read(game, buf, BF_AUD_FRAMES);
    }
    /* WAV SFX par-dessus la synthèse du cœur. Fichier manquant : le mix n'ajoute rien. */
    {
        float gain = 1.0f;
        BfView view;
        if (game) {
            memset(&view, 0, sizeof(view));
            bf_view(game, &view);
            gain = (float)view.volume / 10.0f;
            if (gain < 0.0f) gain = 0.0f;
            if (gain > 1.0f) gain = 1.0f;
        }
        bf_win_sfx_mix(buf, BF_AUD_FRAMES, BF_AUD_RATE, silent && gain <= 0.0f ? 0.0f : gain);
    }
    memset(&xb, 0, sizeof(xb));
    xb.AudioBytes = (UINT32)(BF_AUD_FRAMES * 2 * (int)sizeof(float));
    xb.pAudioData = (const BYTE *)buf;
    hr = IXAudio2SourceVoice_SubmitSourceBuffer(g_source, &xb, NULL);
    return SUCCEEDED(hr) ? 1 : 0;
}

static void flush_voice(void) {
    if (!g_source) return;
    IXAudio2SourceVoice_Stop(g_source, 0, XAUDIO2_COMMIT_NOW);
    IXAudio2SourceVoice_FlushSourceBuffers(g_source);
    IXAudio2SourceVoice_Start(g_source, 0, XAUDIO2_COMMIT_NOW);
}

static HMODULE load_xaudio2(void) {
    static const wchar_t *names[] = {L"xaudio2_9.dll", L"xaudio2_8.dll", L"xaudio2_7.dll"};
    int i;
    HMODULE m;
    for (i = 0; i < 3; i++) {
        m = LoadLibraryW(names[i]);
        if (m) return m;
    }
    return NULL;
}

int bf_win_audio_start(BfGame *game) {
    WAVEFORMATEX fmt;
    HRESULT hr;
    int i;

    bf_win_audio_stop();
    g_game = game;
    g_was_pause = 0;
    bf_win_sfx_start();
    if (!game) return 0;

    hr = CoInitializeEx(NULL, COINIT_MULTITHREADED);
    if (SUCCEEDED(hr) || hr == S_FALSE) g_com = 1;
    else if (hr == RPC_E_CHANGED_MODE) g_com = 0;
    else g_com = 0;

    /* PR #12 : repli si XAudio2 manque ou si CreateMasteringVoice échoue.
       Sans périphérique, Wine 9 plante au lieu de renvoyer un HRESULT. */
    if (!bf_win_audio_output_present()) return 0;

    g_dll = load_xaudio2();
    if (!g_dll) return 0;
    g_create = (BfXAudio2CreateFn)(void *)GetProcAddress(g_dll, "XAudio2Create");
    if (!g_create) {
        bf_win_audio_stop();
        return 0;
    }
    if (FAILED(g_create(&g_xa, 0, XAUDIO2_DEFAULT_PROCESSOR)) || !g_xa) {
        bf_win_audio_stop();
        return 0;
    }
    if (FAILED(IXAudio2_CreateMasteringVoice(g_xa, &g_master, XAUDIO2_DEFAULT_CHANNELS,
                                             XAUDIO2_DEFAULT_SAMPLERATE, 0, NULL, NULL,
                                             AudioCategory_GameEffects)) ||
        !g_master) {
        bf_win_audio_stop();
        return 0;
    }

    memset(&fmt, 0, sizeof(fmt));
    fmt.wFormatTag = WAVE_FORMAT_IEEE_FLOAT;
    fmt.nChannels = 2;
    fmt.nSamplesPerSec = BF_AUD_RATE;
    fmt.wBitsPerSample = 32;
    fmt.nBlockAlign = 8;
    fmt.nAvgBytesPerSec = BF_AUD_RATE * 8;
    if (FAILED(IXAudio2_CreateSourceVoice(g_xa, &g_source, &fmt, 0, XAUDIO2_DEFAULT_FREQ_RATIO,
                                          NULL, NULL, NULL)) ||
        !g_source) {
        bf_win_audio_stop();
        return 0;
    }

    g_ok = 1;
    g_slot = 0;
    fill_core(game);
    for (i = 0; i < 3; i++) {
        if (!submit_frames(game, 0)) break;
    }
    if (FAILED(IXAudio2SourceVoice_Start(g_source, 0, XAUDIO2_COMMIT_NOW))) {
        bf_win_audio_stop();
        return 0;
    }
    return 1;
}

void bf_win_audio_pump(BfGame *game) {
    BfView v;
    int silent = 0;
    int i;
    if (!game) game = g_game;
    if (!game) return;

    memset(&v, 0, sizeof(v));
    bf_view(game, &v);
    /* Pause = silence, aligné sur gilligantetris PR #7. Volume 0 : le cœur
       écrit déjà des zéros ; on force quand même la sortie à zéro. */
    if (v.phase == BF_PHASE_PAUSE || v.volume <= 0) silent = 1;

    if (!g_ok) {
        keep_core_clock(game);
        g_was_pause = (v.phase == BF_PHASE_PAUSE) ? 1 : 0;
        return;
    }

    if (v.phase == BF_PHASE_PAUSE) {
        if (!g_was_pause) {
            drain_ring(game);
            flush_voice();
        }
        g_was_pause = 1;
    } else if (g_was_pause) {
        drain_ring(game);
        flush_voice();
        g_was_pause = 0;
    }

    if (silent) drain_ring(game);

    for (i = 0; i < 3; i++) {
        if (!submit_frames(game, silent)) break;
    }
}

void bf_win_audio_stop(void) {
    bf_win_sfx_stop();
    g_ok = 0;
    if (g_source) {
        IXAudio2SourceVoice_Stop(g_source, 0, XAUDIO2_COMMIT_NOW);
        IXAudio2SourceVoice_DestroyVoice(g_source);
        g_source = NULL;
    }
    if (g_master) {
        IXAudio2MasteringVoice_DestroyVoice(g_master);
        g_master = NULL;
    }
    if (g_xa) {
        IXAudio2_Release(g_xa);
        g_xa = NULL;
    }
    if (g_dll) {
        FreeLibrary(g_dll);
        g_dll = NULL;
    }
    g_create = NULL;
    g_game = NULL;
    g_slot = 0;
    g_was_pause = 0;
    if (g_com) {
        CoUninitialize();
        g_com = 0;
    }
}

int bf_win_audio_active(void) { return g_ok; }
