/* Accès fichiers de profil : UTF-8 vers UTF-16 sous Windows, fopen sous POSIX. */
#include "bf_fs_utf8.h"

#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <wchar.h>
#include <io.h>
#include <direct.h>
#include <sys/stat.h>
#else
#include <sys/stat.h>
#include <unistd.h>
#endif

#ifdef _WIN32
static int utf8_to_wide(const char *in, wchar_t *out, int cap) {
    int n;
    if (!in || !out || cap < 2) return 0;
    n = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, in, -1, out, cap);
    return n > 0 && n <= cap;
}

static int mode_to_wide(const char *mode, wchar_t *out, int cap) {
    int i;
    if (!mode || !out || cap < 2) return 0;
    for (i = 0; mode[i] && i < cap - 1; i++)
        out[i] = (wchar_t)(unsigned char)mode[i];
    if (mode[i]) return 0;
    out[i] = 0;
    return 1;
}
#endif

FILE *bf_fopen_utf8(const char *path, const char *mode) {
#ifdef _WIN32
    wchar_t wpath[1200], wmode[16];
    if (!utf8_to_wide(path, wpath, 1200) || !mode_to_wide(mode, wmode, 16)) return NULL;
    return _wfopen(wpath, wmode);
#else
    if (!path || !mode) return NULL;
    return fopen(path, mode);
#endif
}

int bf_rename_utf8(const char *from, const char *to) {
#ifdef _WIN32
    wchar_t wfrom[1200], wto[1200];
    if (!utf8_to_wide(from, wfrom, 1200) || !utf8_to_wide(to, wto, 1200)) return -1;
    /* Les sauvegardes remplacent le fichier précédent, comme rename POSIX. */
    return MoveFileExW(wfrom, wto, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) ? 0 : -1;
#else
    if (!from || !to) return -1;
    return rename(from, to);
#endif
}

int bf_remove_utf8(const char *path) {
#ifdef _WIN32
    wchar_t wpath[1200];
    if (!utf8_to_wide(path, wpath, 1200)) return -1;
    return _wremove(wpath);
#else
    if (!path) return -1;
    return remove(path);
#endif
}

int bf_mkdir_utf8(const char *path) {
#ifdef _WIN32
    wchar_t wpath[1200];
    if (!utf8_to_wide(path, wpath, 1200)) return -1;
    return _wmkdir(wpath);
#else
    if (!path) return -1;
    return mkdir(path, 0755);
#endif
}

int bf_stat_utf8(const char *path) {
#ifdef _WIN32
    wchar_t wpath[1200];
    struct _stat st;
    if (!utf8_to_wide(path, wpath, 1200)) return -1;
    return _wstat(wpath, &st);
#else
    struct stat st;
    if (!path) return -1;
    return stat(path, &st);
#endif
}

int bf_access_utf8(const char *path) {
#ifdef _WIN32
    wchar_t wpath[1200];
    if (!utf8_to_wide(path, wpath, 1200)) return -1;
    return _waccess(wpath, 0);
#else
    if (!path) return -1;
    return access(path, F_OK);
#endif
}
