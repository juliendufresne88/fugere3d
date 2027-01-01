/* Voix des personnages : clips dans voices/, repli SAPI français.
   Noms Mac : {hugo|maxime|sam|milou|owen|helene}_{intro|quip|over}_{index}.{mp3|wav|m4a|flac} */
#include "voice_win.h"
#include "paths_win.h"
#include "audio_dev_win.h"
#include "speech_qc_win.h"
#include "bf_fs_utf8.h"

#define WIN32_LEAN_AND_MEAN
#define COBJMACROS
#define CINTERFACE
#include <windows.h>
#include <sapi.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <mmreg.h>
#include <xaudio2.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define BF_VO_RATE 48000

typedef HRESULT(WINAPI *BfXAudio2CreateFn)(IXAudio2 **, UINT32, XAUDIO2_PROCESSOR);
typedef HRESULT(WINAPI *BfMFStartupFn)(ULONG, DWORD);
typedef HRESULT(WINAPI *BfMFShutdownFn)(void);
typedef HRESULT(WINAPI *BfMFCreateReaderFn)(LPCWSTR, IMFAttributes *, IMFSourceReader **);

static const char *kWho[] = {"", "hugo", "maxime", "sam", "milou", "owen", "helene"};
static const char *kKind[] = {"", "intro", "quip", "over"};

static HMODULE g_xa_dll, g_mf_dll, g_mfread_dll;
static BfXAudio2CreateFn g_xa_create;
static BfMFStartupFn g_mf_startup;
static BfMFShutdownFn g_mf_shutdown;
static BfMFCreateReaderFn g_mf_reader;
static IXAudio2 *g_xa;
static IXAudio2MasteringVoice *g_master;
static IXAudio2SourceVoice *g_source;
static ISpVoice *g_sapi;
static float *g_pcm;
static int g_frames;
static int g_mf_ok;
static int g_com;
static int g_ok;
static uint32_t g_last_serial;
static int g_sapi_speaking;
static int g_clip_playing;

static int utf8_to_wide(const char *in, wchar_t *out, int cap) {
    int n = MultiByteToWideChar(CP_UTF8, 0, in, -1, out, cap);
    if (n <= 0) n = MultiByteToWideChar(CP_ACP, 0, in, -1, out, cap);
    return n > 0;
}

static int load_mf_voice(const char *path, float **out, int *frames) {
    IMFSourceReader *reader = NULL;
    IMFMediaType *partial = NULL, *actual = NULL;
    wchar_t wpath[BF_WIN_PATH];
    HRESULT hr;
    UINT32 nch = 0, sr = 0;
    float *acc = NULL;
    int acc_n = 0, acc_cap = 0, i, n, out_n;
    float *dst;
    double step, pos;
    if (!g_mf_ok || !bf_win_utf8_to_wide(path, wpath, BF_WIN_PATH)) return 0;
    hr = g_mf_reader(wpath, NULL, &reader);
    if (FAILED(hr) || !reader) return 0;
    if (FAILED(MFCreateMediaType(&partial))) goto fail;
    IMFMediaType_SetGUID(partial, &MF_MT_MAJOR_TYPE, &MFMediaType_Audio);
    IMFMediaType_SetGUID(partial, &MF_MT_SUBTYPE, &MFAudioFormat_Float);
    if (FAILED(IMFSourceReader_SetCurrentMediaType(reader, (DWORD)MF_SOURCE_READER_FIRST_AUDIO_STREAM, NULL, partial)))
        goto fail;
    if (FAILED(IMFSourceReader_GetCurrentMediaType(reader, (DWORD)MF_SOURCE_READER_FIRST_AUDIO_STREAM, &actual)) || !actual)
        goto fail;
    IMFMediaType_GetUINT32(actual, &MF_MT_AUDIO_NUM_CHANNELS, &nch);
    IMFMediaType_GetUINT32(actual, &MF_MT_AUDIO_SAMPLES_PER_SECOND, &sr);
    if (nch < 1 || sr < 8000) goto fail;
    for (;;) {
        DWORD flags = 0;
        IMFSample *sample = NULL;
        IMFMediaBuffer *buf = NULL;
        BYTE *data = NULL;
        DWORD maxb = 0, cur = 0;
        hr = IMFSourceReader_ReadSample(reader, (DWORD)MF_SOURCE_READER_FIRST_AUDIO_STREAM, 0, NULL, &flags, NULL, &sample);
        if (FAILED(hr)) break;
        if (flags & MF_SOURCE_READERF_ENDOFSTREAM) {
            if (sample) IMFSample_Release(sample);
            break;
        }
        if (!sample) continue;
        if (SUCCEEDED(IMFSample_ConvertToContiguousBuffer(sample, &buf)) && buf) {
            IMFMediaBuffer_Lock(buf, &data, &maxb, &cur);
            if (data && cur >= 4) {
                int samples = (int)(cur / 4);
                int need = acc_n + samples;
                if (need > acc_cap) {
                    int ncap = acc_cap ? acc_cap * 2 : 32768;
                    float *nbuf;
                    while (ncap < need) ncap *= 2;
                    nbuf = (float *)realloc(acc, (size_t)ncap * sizeof(float));
                    if (!nbuf) {
                        IMFMediaBuffer_Unlock(buf);
                        IMFMediaBuffer_Release(buf);
                        IMFSample_Release(sample);
                        goto fail;
                    }
                    acc = nbuf;
                    acc_cap = ncap;
                }
                memcpy(acc + acc_n, data, (size_t)samples * sizeof(float));
                acc_n += samples;
            }
            IMFMediaBuffer_Unlock(buf);
            IMFMediaBuffer_Release(buf);
        }
        IMFSample_Release(sample);
        if (acc_n > 48000 * 30) break;
    }
    IMFMediaType_Release(actual);
    IMFMediaType_Release(partial);
    IMFSourceReader_Release(reader);
    if (!acc || acc_n < (int)nch) {
        free(acc);
        return 0;
    }
    n = acc_n / (int)nch;
    out_n = (int)((double)n * (double)BF_VO_RATE / (double)sr);
    if (out_n < 1) out_n = 1;
    dst = (float *)malloc((size_t)out_n * 2u * sizeof(float));
    if (!dst) {
        free(acc);
        return 0;
    }
    step = (double)sr / (double)BF_VO_RATE;
    pos = 0;
    for (i = 0; i < out_n; i++) {
        int i0 = (int)pos;
        int i1 = i0 + 1;
        float t = (float)(pos - i0);
        float l0, r0, l1, r1;
        if (i0 >= n) i0 = n - 1;
        if (i1 >= n) i1 = n - 1;
        if (nch == 1) {
            l0 = r0 = acc[i0];
            l1 = r1 = acc[i1];
        } else {
            l0 = acc[i0 * (int)nch];
            r0 = acc[i0 * (int)nch + 1];
            l1 = acc[i1 * (int)nch];
            r1 = acc[i1 * (int)nch + 1];
        }
        dst[i * 2] = l0 + (l1 - l0) * t;
        dst[i * 2 + 1] = r0 + (r1 - r0) * t;
        pos += step;
    }
    free(acc);
    *out = dst;
    *frames = out_n;
    return 1;
fail:
    if (actual) IMFMediaType_Release(actual);
    if (partial) IMFMediaType_Release(partial);
    if (reader) IMFSourceReader_Release(reader);
    free(acc);
    return 0;
}

static int clip_path(int who, int kind, int index, char *out, int cap) {
    char dir[BF_WIN_PATH], voices[BF_WIN_PATH], name[80];
    static const char *exts[] = {"mp3", "wav", "m4a", "flac"};
    int i;
    if (who < 1 || who > 6 || kind < 1 || kind > 3) return 0;
    bf_win_exe_dir(dir, (int)sizeof(dir));
    bf_win_join(voices, (int)sizeof(voices), dir, "voices");
    for (i = 0; i < 4; i++) {
        snprintf(name, sizeof(name), "%s_%s_%d.%s", kWho[who], kKind[kind], index, exts[i]);
        if (bf_win_join(out, cap, voices, name) && bf_win_file_exists(out)) return 1;
        if (bf_win_join(out, cap, dir, name) && bf_win_file_exists(out)) return 1;
    }
    return 0;
}

static void stop_playback(void) {
    if (g_source) {
        IXAudio2SourceVoice_Stop(g_source, 0, XAUDIO2_COMMIT_NOW);
        IXAudio2SourceVoice_FlushSourceBuffers(g_source);
    }
    if (g_sapi) ISpVoice_Speak(g_sapi, NULL, SPF_PURGEBEFORESPEAK, NULL);
    free(g_pcm);
    g_pcm = NULL;
    g_frames = 0;
    g_clip_playing = 0;
    g_sapi_speaking = 0;
}

static int start_clip(const char *path, float gain) {
    XAUDIO2_BUFFER xb;
    if (!g_ok || !g_source) return 0;
    stop_playback();
    if (!load_mf_voice(path, &g_pcm, &g_frames) || !g_pcm) return 0;
    memset(&xb, 0, sizeof(xb));
    xb.AudioBytes = (UINT32)(g_frames * 2 * (int)sizeof(float));
    xb.pAudioData = (const BYTE *)g_pcm;
    xb.Flags = XAUDIO2_END_OF_STREAM;
    IXAudio2SourceVoice_SetVolume(g_source, gain, XAUDIO2_COMMIT_NOW);
    if (FAILED(IXAudio2SourceVoice_SubmitSourceBuffer(g_source, &xb, NULL))) {
        stop_playback();
        return 0;
    }
    IXAudio2SourceVoice_Start(g_source, 0, XAUDIO2_COMMIT_NOW);
    g_clip_playing = 1;
    return 1;
}

static int start_sapi(const char *text, float rate, float gain) {
    wchar_t wtext[512];
    USHORT vol;
    long sapi_rate;
    if (!g_sapi || !text || !text[0]) return 0;
    if (!utf8_to_wide(text, wtext, 512)) return 0;
    stop_playback();
    vol = (USHORT)(gain * 100.0f);
    if (vol > 100) vol = 100;
    ISpVoice_SetVolume(g_sapi, vol);
    sapi_rate = (long)((rate - 0.48f) * 20.0f);
    if (sapi_rate < -5) sapi_rate = -5;
    if (sapi_rate > 5) sapi_rate = 5;
    ISpVoice_SetRate(g_sapi, sapi_rate);
    if (FAILED(ISpVoice_Speak(g_sapi, wtext, SPF_ASYNC | SPF_IS_NOT_XML, NULL))) return 0;
    g_sapi_speaking = 1;
    return 1;
}

static int still_speaking(void) {
    if (g_clip_playing && g_source) {
        XAUDIO2_VOICE_STATE st;
        memset(&st, 0, sizeof(st));
        IXAudio2SourceVoice_GetState(g_source, &st, 0);
        if (st.BuffersQueued == 0) g_clip_playing = 0;
    }
    if (g_sapi_speaking && g_sapi) {
        SPVOICESTATUS st;
        memset(&st, 0, sizeof(st));
        if (SUCCEEDED(ISpVoice_GetStatus(g_sapi, &st, NULL))) {
            if (st.dwRunningState != SPRS_IS_SPEAKING) g_sapi_speaking = 0;
        }
    }
    return g_clip_playing || g_sapi_speaking;
}

int bf_win_voice_start(void) {
    WAVEFORMATEX fmt;
    HRESULT hr;
    static const wchar_t *xa_names[] = {L"xaudio2_9.dll", L"xaudio2_8.dll", L"xaudio2_7.dll"};
    int i;
    bf_win_voice_stop();
    hr = CoInitializeEx(NULL, COINIT_MULTITHREADED);
    if (SUCCEEDED(hr) || hr == S_FALSE) g_com = 1;
    g_mf_dll = LoadLibraryW(L"mfplat.dll");
    g_mfread_dll = LoadLibraryW(L"mfreadwrite.dll");
    if (g_mf_dll && g_mfread_dll) {
        g_mf_startup = (BfMFStartupFn)(void *)GetProcAddress(g_mf_dll, "MFStartup");
        g_mf_shutdown = (BfMFShutdownFn)(void *)GetProcAddress(g_mf_dll, "MFShutdown");
        g_mf_reader = (BfMFCreateReaderFn)(void *)GetProcAddress(g_mfread_dll, "MFCreateSourceReaderFromURL");
        if (g_mf_startup && g_mf_reader && SUCCEEDED(g_mf_startup(MF_VERSION, MFSTARTUP_FULL)))
            g_mf_ok = 1;
    }
    if (bf_win_audio_output_present()) {
    for (i = 0; i < 3; i++) {
        g_xa_dll = LoadLibraryW(xa_names[i]);
        if (g_xa_dll) break;
    }
    if (g_xa_dll) {
        g_xa_create = (BfXAudio2CreateFn)(void *)GetProcAddress(g_xa_dll, "XAudio2Create");
        if (g_xa_create && SUCCEEDED(g_xa_create(&g_xa, 0, XAUDIO2_DEFAULT_PROCESSOR)) && g_xa) {
            if (SUCCEEDED(IXAudio2_CreateMasteringVoice(g_xa, &g_master, XAUDIO2_DEFAULT_CHANNELS,
                                                        XAUDIO2_DEFAULT_SAMPLERATE, 0, NULL, NULL,
                                                        AudioCategory_Speech))) {
                memset(&fmt, 0, sizeof(fmt));
                fmt.wFormatTag = WAVE_FORMAT_IEEE_FLOAT;
                fmt.nChannels = 2;
                fmt.nSamplesPerSec = BF_VO_RATE;
                fmt.wBitsPerSample = 32;
                fmt.nBlockAlign = 8;
                fmt.nAvgBytesPerSec = BF_VO_RATE * 8;
                IXAudio2_CreateSourceVoice(g_xa, &g_source, &fmt, 0, XAUDIO2_DEFAULT_FREQ_RATIO, NULL, NULL, NULL);
            }
        }
    }
    }
    hr = CoCreateInstance(&CLSID_SpVoice, NULL, CLSCTX_ALL, &IID_ISpVoice, (void **)&g_sapi);
    if (FAILED(hr)) g_sapi = NULL;
    g_ok = (g_source != NULL) || (g_sapi != NULL);
    g_last_serial = 0;
    return g_ok;
}

void bf_win_voice_pump(BfGame *game) {
    BfView v;
    char path[BF_WIN_PATH];
    float gain;
    int started = 0;
    if (!game) return;
    memset(&v, 0, sizeof(v));
    bf_view(game, &v);
    if (!v.voice_on || v.phase == BF_PHASE_PAUSE) {
        if (bf_game_voice_busy(game) || g_clip_playing || g_sapi_speaking) {
            stop_playback();
            bf_game_set_voice_busy(game, 0);
        }
        return;
    }
    gain = bf_voice_gain(game);
    if (v.speech_who != 0 && v.speech_serial != g_last_serial && v.speech_text && v.speech_text[0]) {
        const char *dit = bf_win_speech_qc_texte();
        int who = bf_win_speech_qc_who() ? bf_win_speech_qc_who() : v.speech_who;
        int kind = bf_win_speech_qc_kind() ? bf_win_speech_qc_kind() : v.speech_kind;
        int index = bf_win_speech_qc_texte()[0] ? bf_win_speech_qc_index() : v.speech_index;
        if (!dit || !dit[0]) dit = v.speech_text;
        g_last_serial = v.speech_serial;
        if (clip_path(who, kind, index, path, (int)sizeof(path))) {
            started = start_clip(path, gain);
            if (started)
                bf_game_set_speech_audio_ms(game, (int)((g_frames * 1000) / BF_VO_RATE));
        }
        if (!started) {
            started = start_sapi(dit, v.speech_rate, gain);
            if (started) {
                int ms = (int)strlen(dit) * 70;
                if (ms < 800) ms = 800;
                bf_game_set_speech_audio_ms(game, ms);
            }
        }
        bf_game_set_voice_busy(game, started ? 1 : 0);
    } else if (bf_game_voice_busy(game) && !still_speaking()) {
        bf_game_set_voice_busy(game, 0);
    }
}

void bf_win_voice_stop(void) {
    stop_playback();
    g_ok = 0;
    if (g_sapi) {
        ISpVoice_Release(g_sapi);
        g_sapi = NULL;
    }
    if (g_source) {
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
    if (g_xa_dll) {
        FreeLibrary(g_xa_dll);
        g_xa_dll = NULL;
    }
    if (g_mf_ok && g_mf_shutdown) g_mf_shutdown();
    g_mf_ok = 0;
    if (g_mfread_dll) {
        FreeLibrary(g_mfread_dll);
        g_mfread_dll = NULL;
    }
    if (g_mf_dll) {
        FreeLibrary(g_mf_dll);
        g_mf_dll = NULL;
    }
    if (g_com) {
        CoUninitialize();
        g_com = 0;
    }
}
