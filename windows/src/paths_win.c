#include "paths_win.h"
#include "bf_fs_utf8.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <mmsystem.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

static unsigned char *g_playsound_mem;

int bf_win_exe_dir(char *out, int cap) {
    wchar_t wbuf[BF_WIN_PATH];
    wchar_t *slash;
    DWORD n;
    int utf8_n;
    if (!out || cap < 4) return 0;
    n = GetModuleFileNameW(NULL, wbuf, (DWORD)(sizeof(wbuf) / sizeof(wbuf[0])));
    if (n == 0 || n >= (DWORD)(sizeof(wbuf) / sizeof(wbuf[0]))) {
        snprintf(out, (size_t)cap, ".");
        return 1;
    }
    slash = wcsrchr(wbuf, L'\\');
    if (!slash) slash = wcsrchr(wbuf, L'/');
    if (slash) *slash = 0;
    else {
        snprintf(out, (size_t)cap, ".");
        return 1;
    }
    utf8_n = WideCharToMultiByte(CP_UTF8, 0, wbuf, -1, out, cap, NULL, NULL);
    if (utf8_n <= 0) {
        snprintf(out, (size_t)cap, ".");
        return 1;
    }
    return 1;
}

int bf_win_join(char *out, int cap, const char *a, const char *b) {
    int n;
    if (!out || cap < 2 || !a || !b) return 0;
    n = snprintf(out, (size_t)cap, "%s\\%s", a, b);
    return n > 0 && n < cap;
}

int bf_win_file_exists(const char *path) {
    wchar_t wpath[BF_WIN_PATH];
    DWORD attr;
    if (!path || !path[0]) return 0;
    if (!bf_win_utf8_to_wide(path, wpath, BF_WIN_PATH)) return 0;
    attr = GetFileAttributesW(wpath);
    return (attr != INVALID_FILE_ATTRIBUTES) && !(attr & FILE_ATTRIBUTE_DIRECTORY);
}

int bf_win_playsound_resolve(const char *utf8, wchar_t *out, int cap) {
    wchar_t full[BF_WIN_PATH];
    wchar_t shortp[BF_WIN_PATH];
    DWORD n;
    size_t len;
    if (!utf8 || !out || cap < 2) return 0;
    if (!bf_win_utf8_to_wide(utf8, full, BF_WIN_PATH)) return 0;
    len = wcslen(full);
    if (len <= (size_t)BF_WIN_PLAYSOUND_MAX) {
        if ((int)len + 1 > cap) return 0;
        memcpy(out, full, (len + 1) * sizeof(wchar_t));
        return 1;
    }
    /* Jamais de troncature : PlaySoundW tient 256 wchar_t, zéro final compris. */
    fprintf(stderr, "PlaySoundW: chemin de %u caracteres > %d utiles, repli\n",
            (unsigned)len, BF_WIN_PLAYSOUND_MAX);
    n = GetShortPathNameW(full, shortp, (DWORD)BF_WIN_PATH);
    if (n > 0 && n < (DWORD)BF_WIN_PATH && wcslen(shortp) <= (size_t)BF_WIN_PLAYSOUND_MAX) {
        fprintf(stderr, "PlaySoundW: repli chemin court\n");
        if ((int)wcslen(shortp) + 1 > cap) return 0;
        memcpy(out, shortp, (wcslen(shortp) + 1) * sizeof(wchar_t));
        return 1;
    }
    fprintf(stderr, "PlaySoundW: repli lecture memoire (SND_MEMORY)\n");
    return 2;
}

static int load_wav_bytes(const char *utf8, unsigned char **out, DWORD *n) {
    FILE *f;
    long sz;
    unsigned char *buf;
    *out = NULL;
    *n = 0;
    f = bf_fopen_utf8(utf8, "rb");
    if (!f) return 0;
    if (fseek(f, 0, SEEK_END) != 0) {
        fclose(f);
        return 0;
    }
    sz = ftell(f);
    if (sz < 12 || sz > 8 * 1024 * 1024) {
        fclose(f);
        return 0;
    }
    rewind(f);
    buf = (unsigned char *)malloc((size_t)sz);
    if (!buf || fread(buf, 1, (size_t)sz, f) != (size_t)sz) {
        free(buf);
        fclose(f);
        return 0;
    }
    fclose(f);
    *out = buf;
    *n = (DWORD)sz;
    return 1;
}

void bf_win_play_wav_stop(void) {
    PlaySoundW(NULL, NULL, 0);
    free(g_playsound_mem);
    g_playsound_mem = NULL;
}

int bf_win_play_wav_utf8(const char *utf8, int async) {
    wchar_t wpath[BF_WIN_PATH];
    unsigned char *buf = NULL;
    DWORD n = 0;
    DWORD flags = SND_NODEFAULT | (async ? SND_ASYNC : SND_SYNC);
    int how;
    how = bf_win_playsound_resolve(utf8, wpath, BF_WIN_PATH);
    if (how == 1)
        return PlaySoundW(wpath, NULL, SND_FILENAME | flags) ? 1 : 0;
    if (how != 2) {
        fprintf(stderr, "PlaySoundW: chemin inutilisable, aucun son joué\n");
        return 0;
    }
    if (!load_wav_bytes(utf8, &buf, &n) || n < 12
        || memcmp(buf, "RIFF", 4) != 0 || memcmp(buf + 8, "WAVE", 4) != 0) {
        fprintf(stderr, "PlaySoundW: lecture memoire impossible\n");
        free(buf);
        return 0;
    }
    PlaySoundW(NULL, NULL, 0);
    free(g_playsound_mem);
    g_playsound_mem = buf;
    if (!PlaySoundW((LPCWSTR)g_playsound_mem, NULL, SND_MEMORY | flags)) {
        fprintf(stderr, "PlaySoundW: SND_MEMORY a echoue\n");
        return 0;
    }
    return 1;
}
