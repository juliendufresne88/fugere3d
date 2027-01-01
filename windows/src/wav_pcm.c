/* Décodeur WAV PCM RIFF 16 bits. Ignore les chunks annexes (LIST, fact, etc.). */
#include "wav_pcm.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include "bf_fs_utf8.h"
#endif

static unsigned rd_u16(const unsigned char *p) {
    return (unsigned)p[0] | ((unsigned)p[1] << 8);
}

static unsigned rd_u32(const unsigned char *p) {
    return (unsigned)p[0] | ((unsigned)p[1] << 8) | ((unsigned)p[2] << 16) | ((unsigned)p[3] << 24);
}

void bf_wav_free(BfWavPcm *w) {
    if (!w) return;
    free(w->samples);
    w->samples = NULL;
    w->channels = 0;
    w->rate = 0;
    w->frames = 0;
}

int bf_wav_load(const char *path, BfWavPcm *out) {
    FILE *f;
    unsigned char hdr[12];
    unsigned char chunk[8];
    unsigned char fmt[16];
    long data_pos = -1;
    unsigned data_bytes = 0;
    int have_fmt = 0;
    int audio_fmt = 0, channels = 0, rate = 0, bits = 0, block_align = 0;
    size_t nread;
    int frames;

    if (!out) return 0;
    memset(out, 0, sizeof(*out));
    if (!path || !path[0]) return 0;
#ifdef _WIN32
    f = bf_fopen_utf8(path, "rb");
#else
    f = fopen(path, "rb");
#endif
    if (!f) return 0;
    if (fread(hdr, 1, 12, f) != 12 || memcmp(hdr, "RIFF", 4) != 0 || memcmp(hdr + 8, "WAVE", 4) != 0) {
        fclose(f);
        return 0;
    }
    while (fread(chunk, 1, 8, f) == 8) {
        unsigned sz = rd_u32(chunk + 4);
        unsigned skip = sz + (sz & 1u);
        if (memcmp(chunk, "fmt ", 4) == 0) {
            if (sz < 16 || fread(fmt, 1, 16, f) != 16) {
                fclose(f);
                return 0;
            }
            audio_fmt = (int)rd_u16(fmt);
            channels = (int)rd_u16(fmt + 2);
            rate = (int)rd_u32(fmt + 4);
            block_align = (int)rd_u16(fmt + 12);
            bits = (int)rd_u16(fmt + 14);
            have_fmt = 1;
            if (sz > 16) {
                if (fseek(f, (long)(sz - 16 + (sz & 1u)), SEEK_CUR) != 0) {
                    fclose(f);
                    return 0;
                }
            } else if (sz & 1u) {
                if (fseek(f, 1, SEEK_CUR) != 0) {
                    fclose(f);
                    return 0;
                }
            }
            continue;
        }
        if (memcmp(chunk, "data", 4) == 0) {
            data_pos = ftell(f);
            data_bytes = sz;
            if (fseek(f, (long)skip, SEEK_CUR) != 0) {
                fclose(f);
                return 0;
            }
            continue;
        }
        if (fseek(f, (long)skip, SEEK_CUR) != 0) {
            fclose(f);
            return 0;
        }
    }
    if (!have_fmt || data_pos < 0 || audio_fmt != 1 || bits != 16 ||
        (channels != 1 && channels != 2) || rate < 8000 || rate > 96000 ||
        block_align != channels * 2 || data_bytes < (unsigned)block_align) {
        fclose(f);
        return 0;
    }
    frames = (int)(data_bytes / (unsigned)block_align);
    if (frames <= 0) {
        fclose(f);
        return 0;
    }
    out->samples = (int16_t *)malloc((size_t)frames * (size_t)channels * sizeof(int16_t));
    if (!out->samples) {
        fclose(f);
        return 0;
    }
    if (fseek(f, data_pos, SEEK_SET) != 0) {
        bf_wav_free(out);
        fclose(f);
        return 0;
    }
    nread = fread(out->samples, (size_t)block_align, (size_t)frames, f);
    fclose(f);
    if (nread != (size_t)frames) {
        bf_wav_free(out);
        return 0;
    }
    out->channels = channels;
    out->rate = rate;
    out->frames = frames;
    return 1;
}
