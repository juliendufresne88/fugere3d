/* Lecture des boucles music/ et music-v4/ (WAV natif, FLAC/M4A/MP3 via Media Foundation).
   Catalogue vide : le cœur garde la puce procédurale. */
#include "music_file_win.h"
#include "paths_win.h"
#include "audio_dev_win.h"

#define WIN32_LEAN_AND_MEAN
#define COBJMACROS
#define CINTERFACE
#include <windows.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <mmreg.h>
#include <xaudio2.h>

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define BF_MUS_RATE 48000
#define BF_MUS_FRAMES 2048
#define BF_MUS_SLOTS 4
#define BF_MUS_MAX_FRAMES (48000 * 60 * 8)

typedef HRESULT(WINAPI *BfXAudio2CreateFn)(IXAudio2 **, UINT32, XAUDIO2_PROCESSOR);
typedef HRESULT(WINAPI *BfMFStartupFn)(ULONG, DWORD);
typedef HRESULT(WINAPI *BfMFShutdownFn)(void);
typedef HRESULT(WINAPI *BfMFCreateReaderFn)(LPCWSTR, IMFAttributes *, IMFSourceReader **);

typedef struct Clip {
    float *pcm;
    int frames;
    int loop_id;
    int bank;
} Clip;

typedef struct Slot {
    Clip clip;
    double pos;
    float env;
    float xfade_t;
    float xfade_dur;
    int incoming;
    int active;
    int index;
} Slot;

static char g_music[MAX_PATH];
static char g_music_v4[MAX_PATH];
static char g_paths[BF_MUSIC_MAX_LOOPS][MAX_PATH];
static char g_paths_v4[BF_MUSIC_MAX_LOOPS][MAX_PATH];
static int g_catalog_n;

static HMODULE g_xa_dll, g_mf_dll, g_mfread_dll;
static BfXAudio2CreateFn g_xa_create;
static BfMFStartupFn g_mf_startup;
static BfMFShutdownFn g_mf_shutdown;
static BfMFCreateReaderFn g_mf_reader;
static IXAudio2 *g_xa;
static IXAudio2MasteringVoice *g_master;
static IXAudio2SourceVoice *g_source;
static float g_out[BF_MUS_SLOTS][BF_MUS_FRAMES * 2];
static int g_slot;
static int g_ok;
static int g_mf_ok;
static int g_com;
static Slot g_a, g_b;
static int g_last_serial = -1;
static int g_ended_armed;
static Clip g_cache;
static Clip g_cache_b;

static int find_loop_file(const char *root, const char *rel_no_ext, char *out, int cap) {
    static const char *exts[] = {"flac", "m4a", "mp3", "wav"};
    char rel[192];
    int i;
    for (i = 0; i < 4; i++) {
        snprintf(rel, sizeof(rel), "%s.%s", rel_no_ext, exts[i]);
        if (!bf_win_join(out, cap, root, rel)) continue;
        if (bf_win_file_exists(out)) return 1;
    }
    return 0;
}

static int scan_catalog(void) {
    char dir[MAX_PATH];
    int id, n = 0, v4 = 0;
    bf_win_exe_dir(dir, (int)sizeof(dir));
    bf_win_join(g_music, (int)sizeof(g_music), dir, "music");
    bf_win_join(g_music_v4, (int)sizeof(g_music_v4), dir, "music-v4");
    memset(g_paths, 0, sizeof(g_paths));
    memset(g_paths_v4, 0, sizeof(g_paths_v4));
    bf_music_catalog_clear();
    bf_music_catalog_clear_v4();

    for (id = 0; id < BF_MUSIC_MAX_LOOPS; id++) {
        char rel[160];
        if (!bf_music_v3_relpath(id, rel, (int)sizeof(rel))) continue;
        if (find_loop_file(g_music, rel, g_paths[id], MAX_PATH)) {
            bf_music_catalog_add(id);
            n++;
        }
    }
    if (n == 0) {
        int nn;
        bf_music_catalog_clear();
        for (nn = 1; nn <= 13; nn++) {
            char rel[160];
            int loop = nn * 4;
            if (!bf_music_legacy_relpath(nn, rel, (int)sizeof(rel))) continue;
            if (find_loop_file(g_music, rel, g_paths[loop], MAX_PATH)) {
                bf_music_catalog_add_legacy(nn);
                n++;
            }
        }
    }
    for (id = 0; id < BF_MUSIC_MAX_LOOPS; id++) {
        char rel[160];
        if (!bf_music_v4_relpath(id, rel, (int)sizeof(rel))) continue;
        if (find_loop_file(g_music_v4, rel, g_paths_v4[id], MAX_PATH)) {
            bf_music_catalog_add_v4(id);
            v4++;
        }
    }
    g_catalog_n = n + v4;
    return g_catalog_n;
}

static void clip_free(Clip *c) {
    if (!c) return;
    free(c->pcm);
    memset(c, 0, sizeof(*c));
    c->loop_id = -1;
}

static int resample_to_48k_stereo(const float *in, int in_frames, int in_ch, int in_rate,
                                  float **out, int *out_frames) {
    int i, n;
    float *dst;
    double step, pos;
    if (!in || in_frames <= 0 || in_ch < 1 || in_rate < 8000) return 0;
    n = (int)((double)in_frames * (double)BF_MUS_RATE / (double)in_rate);
    if (n < 1) n = 1;
    if (n > BF_MUS_MAX_FRAMES) n = BF_MUS_MAX_FRAMES;
    dst = (float *)malloc((size_t)n * 2u * sizeof(float));
    if (!dst) return 0;
    step = (double)in_rate / (double)BF_MUS_RATE;
    pos = 0.0;
    for (i = 0; i < n; i++) {
        int i0 = (int)pos;
        int i1 = i0 + 1;
        float t = (float)(pos - (double)i0);
        float l0, r0, l1, r1;
        if (i0 >= in_frames) i0 = in_frames - 1;
        if (i1 >= in_frames) i1 = in_frames - 1;
        if (in_ch == 1) {
            l0 = r0 = in[i0];
            l1 = r1 = in[i1];
        } else {
            l0 = in[i0 * in_ch];
            r0 = in[i0 * in_ch + 1];
            l1 = in[i1 * in_ch];
            r1 = in[i1 * in_ch + 1];
        }
        dst[i * 2] = l0 + (l1 - l0) * t;
        dst[i * 2 + 1] = r0 + (r1 - r0) * t;
        pos += step;
    }
    *out = dst;
    *out_frames = n;
    return 1;
}

static int load_wav(const char *path, float **out, int *frames, int *ch, int *rate) {
    FILE *f;
    unsigned char hdr[44];
    unsigned int data_bytes = 0, sr = 0, bits = 0, channels = 0, fmt = 0;
    unsigned char *raw = NULL;
    float *pcm = NULL;
    int i, n, bytes_per;
    f = fopen(path, "rb");
    if (!f) return 0;
    if (fread(hdr, 1, 12, f) != 12 || memcmp(hdr, "RIFF", 4) || memcmp(hdr + 8, "WAVE", 4)) {
        fclose(f);
        return 0;
    }
    for (;;) {
        unsigned char chnk[8];
        unsigned int sz;
        if (fread(chnk, 1, 8, f) != 8) break;
        sz = (unsigned int)chnk[4] | ((unsigned int)chnk[5] << 8) |
             ((unsigned int)chnk[6] << 16) | ((unsigned int)chnk[7] << 24);
        if (!memcmp(chnk, "fmt ", 4)) {
            unsigned char fmtb[16];
            if (sz < 16 || fread(fmtb, 1, 16, f) != 16) {
                fclose(f);
                return 0;
            }
            fmt = (unsigned int)fmtb[0] | ((unsigned int)fmtb[1] << 8);
            channels = (unsigned int)fmtb[2] | ((unsigned int)fmtb[3] << 8);
            sr = (unsigned int)fmtb[4] | ((unsigned int)fmtb[5] << 8) |
                 ((unsigned int)fmtb[6] << 16) | ((unsigned int)fmtb[7] << 24);
            bits = (unsigned int)fmtb[14] | ((unsigned int)fmtb[15] << 8);
            if (sz > 16) fseek(f, (long)(sz - 16), SEEK_CUR);
        } else if (!memcmp(chnk, "data", 4)) {
            data_bytes = sz;
            raw = (unsigned char *)malloc(sz);
            if (!raw || fread(raw, 1, sz, f) != sz) {
                free(raw);
                fclose(f);
                return 0;
            }
            break;
        } else {
            fseek(f, (long)sz, SEEK_CUR);
        }
        if (sz & 1) fseek(f, 1, SEEK_CUR);
    }
    fclose(f);
    if (!raw || !channels || !sr || (fmt != 1 && fmt != 3)) {
        free(raw);
        return 0;
    }
    bytes_per = (int)(bits / 8);
    if (bytes_per < 1) {
        free(raw);
        return 0;
    }
    n = (int)(data_bytes / (unsigned int)(bytes_per * (int)channels));
    pcm = (float *)malloc((size_t)n * (size_t)channels * sizeof(float));
    if (!pcm) {
        free(raw);
        return 0;
    }
    for (i = 0; i < n * (int)channels; i++) {
        if (fmt == 3 && bits == 32) {
            float v;
            memcpy(&v, raw + i * 4, 4);
            pcm[i] = v;
        } else if (bits == 16) {
            short s = (short)((unsigned short)raw[i * 2] | ((unsigned short)raw[i * 2 + 1] << 8));
            pcm[i] = (float)s / 32768.0f;
        } else if (bits == 8) {
            pcm[i] = ((int)raw[i] - 128) / 128.0f;
        } else {
            free(raw);
            free(pcm);
            return 0;
        }
    }
    free(raw);
    *out = pcm;
    *frames = n;
    *ch = (int)channels;
    *rate = (int)sr;
    return 1;
}

static int utf8_to_wide(const char *in, wchar_t *out, int cap) {
    int n = MultiByteToWideChar(CP_UTF8, 0, in, -1, out, cap);
    if (n <= 0) n = MultiByteToWideChar(CP_ACP, 0, in, -1, out, cap);
    return n > 0;
}

static int load_mf(const char *path, float **out, int *frames, int *ch, int *rate) {
    IMFSourceReader *reader = NULL;
    IMFMediaType *partial = NULL, *actual = NULL;
    wchar_t wpath[MAX_PATH];
    HRESULT hr;
    UINT32 nch = 0, sr = 0, bits = 0;
    float *acc = NULL;
    int acc_n = 0, acc_cap = 0;
    if (!g_mf_ok || !g_mf_reader) return 0;
    if (!utf8_to_wide(path, wpath, MAX_PATH)) return 0;
    hr = g_mf_reader(wpath, NULL, &reader);
    if (FAILED(hr) || !reader) return 0;
    hr = MFCreateMediaType(&partial);
    if (FAILED(hr)) goto fail;
    IMFMediaType_SetGUID(partial, &MF_MT_MAJOR_TYPE, &MFMediaType_Audio);
    IMFMediaType_SetGUID(partial, &MF_MT_SUBTYPE, &MFAudioFormat_Float);
    hr = IMFSourceReader_SetCurrentMediaType(reader, (DWORD)MF_SOURCE_READER_FIRST_AUDIO_STREAM, NULL, partial);
    if (FAILED(hr)) goto fail;
    hr = IMFSourceReader_GetCurrentMediaType(reader, (DWORD)MF_SOURCE_READER_FIRST_AUDIO_STREAM, &actual);
    if (FAILED(hr) || !actual) goto fail;
    IMFMediaType_GetUINT32(actual, &MF_MT_AUDIO_NUM_CHANNELS, &nch);
    IMFMediaType_GetUINT32(actual, &MF_MT_AUDIO_SAMPLES_PER_SECOND, &sr);
    IMFMediaType_GetUINT32(actual, &MF_MT_AUDIO_BITS_PER_SAMPLE, &bits);
    if (nch < 1 || sr < 8000) goto fail;
    for (;;) {
        DWORD flags = 0;
        IMFSample *sample = NULL;
        IMFMediaBuffer *buf = NULL;
        BYTE *data = NULL;
        DWORD max = 0, cur = 0;
        hr = IMFSourceReader_ReadSample(reader, (DWORD)MF_SOURCE_READER_FIRST_AUDIO_STREAM,
                                        0, NULL, &flags, NULL, &sample);
        if (FAILED(hr)) break;
        if (flags & MF_SOURCE_READERF_ENDOFSTREAM) {
            if (sample) IMFSample_Release(sample);
            break;
        }
        if (!sample) continue;
        hr = IMFSample_ConvertToContiguousBuffer(sample, &buf);
        IMFSample_Release(sample);
        if (FAILED(hr) || !buf) continue;
        IMFMediaBuffer_Lock(buf, &data, &max, &cur);
        if (data && cur >= 4) {
            int samples = (int)(cur / 4);
            int need = acc_n + samples;
            if (need > acc_cap) {
                int ncap = acc_cap ? acc_cap * 2 : 65536;
                float *nbuf;
                while (ncap < need) ncap *= 2;
                nbuf = (float *)realloc(acc, (size_t)ncap * sizeof(float));
                if (!nbuf) {
                    IMFMediaBuffer_Unlock(buf);
                    IMFMediaBuffer_Release(buf);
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
        if (acc_n / (int)nch > BF_MUS_MAX_FRAMES) break;
    }
    IMFMediaType_Release(actual);
    IMFMediaType_Release(partial);
    IMFSourceReader_Release(reader);
    if (!acc || acc_n < (int)nch) {
        free(acc);
        return 0;
    }
    *out = acc;
    *frames = acc_n / (int)nch;
    *ch = (int)nch;
    *rate = (int)sr;
    (void)bits;
    return 1;
fail:
    if (actual) IMFMediaType_Release(actual);
    if (partial) IMFMediaType_Release(partial);
    if (reader) IMFSourceReader_Release(reader);
    free(acc);
    return 0;
}

static int decode_file(const char *path, Clip *clip, int loop_id, int bank) {
    float *raw = NULL, *pcm = NULL;
    int frames = 0, ch = 0, rate = 0, n48 = 0;
    size_t len;
    clip_free(clip);
    if (!path || !path[0]) return 0;
    len = strlen(path);
    if (len > 4 && _stricmp(path + len - 4, ".wav") == 0)
        load_wav(path, &raw, &frames, &ch, &rate);
    if (!raw)
        load_mf(path, &raw, &frames, &ch, &rate);
    if (!raw) return 0;
    if (!resample_to_48k_stereo(raw, frames, ch, rate, &pcm, &n48)) {
        free(raw);
        return 0;
    }
    free(raw);
    clip->pcm = pcm;
    clip->frames = n48;
    clip->loop_id = loop_id;
    clip->bank = bank;
    return 1;
}

static const char *path_for(int loop_id, int bank) {
    if (loop_id < 0 || loop_id >= BF_MUSIC_MAX_LOOPS) return NULL;
    if (bank == BF_MUSIC_BANK_V4) return g_paths_v4[loop_id][0] ? g_paths_v4[loop_id] : NULL;
    return g_paths[loop_id][0] ? g_paths[loop_id] : NULL;
}

static int clip_in_use(const Clip *c) {
    if (!c || !c->pcm) return 0;
    if (g_a.active && g_a.clip.pcm == c->pcm) return 1;
    if (g_b.active && g_b.clip.pcm == c->pcm) return 1;
    return 0;
}

static Clip *clip_get(int loop_id, int bank) {
    const char *path;
    if (g_cache.pcm && g_cache.loop_id == loop_id && g_cache.bank == bank) return &g_cache;
    if (g_cache_b.pcm && g_cache_b.loop_id == loop_id && g_cache_b.bank == bank) return &g_cache_b;
    path = path_for(loop_id, bank);
    if (!path) return NULL;
    if (!g_cache.pcm || !clip_in_use(&g_cache)) {
        if (!decode_file(path, &g_cache, loop_id, bank)) return NULL;
        return &g_cache;
    }
    if (!g_cache_b.pcm || !clip_in_use(&g_cache_b)) {
        if (!decode_file(path, &g_cache_b, loop_id, bank)) return NULL;
        return &g_cache_b;
    }
    return NULL;
}

static void slot_clear(Slot *s) {
    memset(s, 0, sizeof(*s));
    s->index = -1;
    s->clip.loop_id = -1;
}

static HMODULE load_xaudio2(void) {
    static const wchar_t *names[] = {L"xaudio2_9.dll", L"xaudio2_8.dll", L"xaudio2_7.dll"};
    int i;
    for (i = 0; i < 3; i++) {
        HMODULE m = LoadLibraryW(names[i]);
        if (m) return m;
    }
    return NULL;
}

static int start_mf(void) {
    g_mf_dll = LoadLibraryW(L"mfplat.dll");
    g_mfread_dll = LoadLibraryW(L"mfreadwrite.dll");
    if (!g_mf_dll || !g_mfread_dll) return 0;
    g_mf_startup = (BfMFStartupFn)(void *)GetProcAddress(g_mf_dll, "MFStartup");
    g_mf_shutdown = (BfMFShutdownFn)(void *)GetProcAddress(g_mf_dll, "MFShutdown");
    g_mf_reader = (BfMFCreateReaderFn)(void *)GetProcAddress(g_mfread_dll, "MFCreateSourceReaderFromURL");
    if (!g_mf_startup || !g_mf_reader) return 0;
    if (FAILED(g_mf_startup(MF_VERSION, MFSTARTUP_FULL))) return 0;
    g_mf_ok = 1;
    return 1;
}

static int submit_mix(BfGame *game, int silent) {
    XAUDIO2_VOICE_STATE st;
    XAUDIO2_BUFFER xb;
    float *buf;
    int i;
    float gain, rate;
    if (!g_ok || !g_source) return 0;
    memset(&st, 0, sizeof(st));
    IXAudio2SourceVoice_GetState(g_source, &st, 0);
    if (st.BuffersQueued >= 3) return 0;
    buf = g_out[g_slot];
    g_slot = (g_slot + 1) % BF_MUS_SLOTS;
    memset(buf, 0, BF_MUS_FRAMES * 2 * sizeof(float));
    /* Même atténuation que FileMusic.swift : gain fichier × 0,9. */
    gain = game ? bf_music_file_gain(game) * 0.9f : 0.0f;
    rate = game ? bf_music_file_rate(game) : 1.0f;
    if (rate < 0.5f) rate = 0.5f;
    if (rate > 1.8f) rate = 1.8f;
    if (!silent && gain > 0.0f) {
        Slot *slots[2] = {&g_a, &g_b};
        int s;
        for (s = 0; s < 2; s++) {
            Slot *sl = slots[s];
            if (!sl->active || !sl->clip.pcm || sl->clip.frames <= 0) continue;
            for (i = 0; i < BF_MUS_FRAMES; i++) {
                int i0, i1;
                float t, l, r, e;
                if (sl->xfade_dur > 0.0f) {
                    sl->xfade_t += 1.0f / (float)BF_MUS_RATE;
                    e = bf_music_crossfade_gain(sl->xfade_t, sl->xfade_dur, sl->incoming);
                    sl->env = e;
                    if (sl->xfade_t >= sl->xfade_dur) {
                        sl->xfade_dur = 0.0f;
                        sl->env = sl->incoming ? 1.0f : 0.0f;
                        if (!sl->incoming) sl->active = 0;
                    }
                }
                e = sl->env * gain;
                i0 = (int)sl->pos;
                if (i0 >= sl->clip.frames) {
                    if (game && bf_music_file_loop(game)) {
                        sl->pos = 0.0;
                        i0 = 0;
                    } else {
                        sl->active = 0;
                        break;
                    }
                }
                i1 = i0 + 1;
                if (i1 >= sl->clip.frames) i1 = sl->clip.frames - 1;
                t = (float)(sl->pos - (double)i0);
                l = sl->clip.pcm[i0 * 2] + (sl->clip.pcm[i1 * 2] - sl->clip.pcm[i0 * 2]) * t;
                r = sl->clip.pcm[i0 * 2 + 1] + (sl->clip.pcm[i1 * 2 + 1] - sl->clip.pcm[i0 * 2 + 1]) * t;
                buf[i * 2] += l * e;
                buf[i * 2 + 1] += r * e;
                sl->pos += (double)rate;
            }
        }
    }
    memset(&xb, 0, sizeof(xb));
    xb.AudioBytes = (UINT32)(BF_MUS_FRAMES * 2 * (int)sizeof(float));
    xb.pAudioData = (const BYTE *)buf;
    return SUCCEEDED(IXAudio2SourceVoice_SubmitSourceBuffer(g_source, &xb, NULL)) ? 1 : 0;
}

static void start_slot(Slot *s, Clip *clip, int index, float dur, int incoming) {
    s->clip = *clip; /* shallow copy of pointer; cache owns memory */
    s->pos = 0.0;
    s->incoming = incoming;
    s->xfade_dur = dur;
    s->xfade_t = 0.0f;
    s->env = incoming ? 0.0f : 1.0f;
    s->active = 1;
    s->index = index;
}

int bf_win_file_music_start(BfGame *game) {
    WAVEFORMATEX fmt;
    HRESULT hr;
    bf_win_file_music_stop();
    scan_catalog();
    if (game) bf_music_ensure_loop(game);
    hr = CoInitializeEx(NULL, COINIT_MULTITHREADED);
    if (SUCCEEDED(hr) || hr == S_FALSE || hr == RPC_E_CHANGED_MODE) g_com = (hr != RPC_E_CHANGED_MODE);
    start_mf();
    if (!bf_win_audio_output_present()) return 0;
    g_xa_dll = load_xaudio2();
    if (!g_xa_dll) return 0;
    g_xa_create = (BfXAudio2CreateFn)(void *)GetProcAddress(g_xa_dll, "XAudio2Create");
    if (!g_xa_create) return 0;
    if (FAILED(g_xa_create(&g_xa, 0, XAUDIO2_DEFAULT_PROCESSOR)) || !g_xa) return 0;
    if (FAILED(IXAudio2_CreateMasteringVoice(g_xa, &g_master, XAUDIO2_DEFAULT_CHANNELS,
                                             XAUDIO2_DEFAULT_SAMPLERATE, 0, NULL, NULL,
                                             AudioCategory_GameMedia)) ||
        !g_master)
        return 0;
    memset(&fmt, 0, sizeof(fmt));
    fmt.wFormatTag = WAVE_FORMAT_IEEE_FLOAT;
    fmt.nChannels = 2;
    fmt.nSamplesPerSec = BF_MUS_RATE;
    fmt.wBitsPerSample = 32;
    fmt.nBlockAlign = 8;
    fmt.nAvgBytesPerSec = BF_MUS_RATE * 8;
    if (FAILED(IXAudio2_CreateSourceVoice(g_xa, &g_source, &fmt, 0, XAUDIO2_DEFAULT_FREQ_RATIO,
                                          NULL, NULL, NULL)) ||
        !g_source)
        return 0;
    slot_clear(&g_a);
    slot_clear(&g_b);
    clip_free(&g_cache);
    clip_free(&g_cache_b);
    g_last_serial = -1;
    g_ok = 1;
    IXAudio2SourceVoice_Start(g_source, 0, XAUDIO2_COMMIT_NOW);
    return 1;
}

void bf_win_file_music_pump(BfGame *game, float dt_sec) {
    BfView v;
    int silent = 0, want, serial, bank, i;
    int any;
    float dur;
    Clip *clip;
    if (!game) return;
    memset(&v, 0, sizeof(v));
    bf_view(game, &v);
    if (v.phase == BF_PHASE_PAUSE || v.volume <= 0 || !v.music_on) silent = 1;

    bf_music_ensure_loop(game);
    bank = bf_music_file_bank(game);
    want = bf_music_file_index(game);
    serial = bf_music_play_serial(game);

    /* Fin de boucle : prévenir le cœur avant le crossfade, comme Mac. */
    if (!silent && g_a.active && g_a.incoming && g_a.xfade_dur <= 0.0f && g_a.clip.frames > 0) {
        double remain = ((double)g_a.clip.frames - g_a.pos) / (double)BF_MUS_RATE;
        if (remain <= (double)BF_MUSIC_CROSSFADE_DEFAULT_SEC + 0.02 && !g_ended_armed) {
            bf_music_notify_track_ended(game);
            bf_music_ensure_loop(game);
            bank = bf_music_file_bank(game);
            want = bf_music_file_index(game);
            serial = bf_music_play_serial(game);
            g_ended_armed = 1;
        }
        if (remain > 1.0) g_ended_armed = 0;
    } else if (g_b.active && g_b.incoming && g_b.xfade_dur <= 0.0f && g_b.clip.frames > 0) {
        double remain = ((double)g_b.clip.frames - g_b.pos) / (double)BF_MUS_RATE;
        if (remain <= (double)BF_MUSIC_CROSSFADE_DEFAULT_SEC + 0.02 && !g_ended_armed) {
            bf_music_notify_track_ended(game);
            bf_music_ensure_loop(game);
            bank = bf_music_file_bank(game);
            want = bf_music_file_index(game);
            serial = bf_music_play_serial(game);
            g_ended_armed = 1;
        }
        if (remain > 1.0) g_ended_armed = 0;
    }

    clip = (want >= 0) ? clip_get(want, bank) : NULL;
    any = g_a.active || g_b.active;
    bf_game_set_external_music(game, (clip || any) ? 1 : 0);

    if (clip && want >= 0 && serial != g_last_serial) {
        dur = (g_last_serial < 0 || (!g_a.active && !g_b.active))
                  ? 0.40f
                  : bf_music_take_crossfade_seconds(game);
        if (g_a.active && g_a.incoming) {
            g_a.incoming = 0;
            g_a.xfade_dur = dur;
            g_a.xfade_t = 0.0f;
            start_slot(&g_b, clip, want, dur, 1);
        } else if (g_b.active && g_b.incoming) {
            g_b.incoming = 0;
            g_b.xfade_dur = dur;
            g_b.xfade_t = 0.0f;
            start_slot(&g_a, clip, want, dur, 1);
        } else {
            start_slot(&g_a, clip, want, dur, 1);
        }
        g_last_serial = serial;
        g_ended_armed = 0;
    }

    if (!g_ok) return;
    (void)dt_sec;
    for (i = 0; i < 3; i++) {
        if (!submit_mix(game, silent)) break;
    }
}

void bf_win_file_music_stop(void) {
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
    clip_free(&g_cache);
    clip_free(&g_cache_b);
    slot_clear(&g_a);
    slot_clear(&g_b);
    if (g_com) {
        CoUninitialize();
        g_com = 0;
    }
}

int bf_win_file_music_active(void) { return g_ok && (g_a.active || g_b.active); }
int bf_win_file_music_catalog(void) { return g_catalog_n; }
