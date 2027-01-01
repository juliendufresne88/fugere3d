/* Accès fichiers de profil : UTF-8 vers UTF-16 sous Windows, fopen sous POSIX. */
#include "bf_fs_utf8.h"

#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <wchar.h>
#else
#include <stdio.h>
#endif

#ifdef _WIN32
#define BF_WIDE_CAP 4096

static int wine_host(void) {
    static int cached = -1;
    HMODULE ntdll;
    if (cached >= 0) return cached;
    ntdll = GetModuleHandleW(L"ntdll.dll");
    cached = (ntdll && GetProcAddress(ntdll, "wine_get_version")) ? 1 : 0;
    return cached;
}

static void slash_to_backslash(wchar_t *path) {
    wchar_t *p;
    if (!path) return;
    for (p = path; *p; p++) {
        if (*p == L'/') *p = L'\\';
    }
}

static int is_absolute_wide(const wchar_t *path) {
    if (!path || !path[0]) return 0;
    if (path[0] == L'\\' && path[1] == L'\\') return 1;
    if (((path[0] >= L'A' && path[0] <= L'Z') || (path[0] >= L'a' && path[0] <= L'z'))
        && path[1] == L':')
        return 1;
    return 0;
}

static int already_prefixed(const wchar_t *path) {
    return path && path[0] == L'\\' && path[1] == L'\\'
        && (path[2] == L'?' || path[2] == L'.') && path[3] == L'\\';
}

static int is_sep(wchar_t c) {
    return c == L'\\' || c == L'/';
}

/* Longueur de la racine : C:\, \\serveur\partage, \\?\C:\, \\?\UNC\serveur\partage.
 * 0 si le chemin n'est pas une racine absolue reconnue. */
static int wide_root_len(const wchar_t *path) {
    const wchar_t *p = path;
    int unc = 0;
    if (!path || !path[0]) return 0;
    if (is_sep(path[0]) && is_sep(path[1]) && (path[2] == L'?' || path[2] == L'.') && is_sep(path[3])) {
        p = path + 4;
        if ((p[0] == L'U' || p[0] == L'u') && (p[1] == L'N' || p[1] == L'n')
            && (p[2] == L'C' || p[2] == L'c') && is_sep(p[3])) {
            p += 4;
            unc = 1;
        } else if (((p[0] >= L'A' && p[0] <= L'Z') || (p[0] >= L'a' && p[0] <= L'z')) && p[1] == L':') {
            return (int)(p - path) + (p[2] && is_sep(p[2]) ? 3 : 2);
        } else {
            return 0;
        }
    } else if (is_sep(path[0]) && is_sep(path[1])) {
        p = path + 2;
        unc = 1;
    } else if (((path[0] >= L'A' && path[0] <= L'Z') || (path[0] >= L'a' && path[0] <= L'z'))
               && path[1] == L':') {
        return path[2] && is_sep(path[2]) ? 3 : 2;
    } else {
        return 0;
    }
    if (!unc) return 0;
    /* serveur */
    if (!p[0] || is_sep(p[0])) return 0;
    while (*p && !is_sep(*p)) p++;
    if (!is_sep(*p)) return 0;
    p++;
    /* partage : on ne remonte jamais au-dessus */
    if (!p[0] || is_sep(p[0])) return 0;
    while (*p && !is_sep(*p)) p++;
    if (is_sep(*p)) p++;
    return (int)(p - path);
}

/* Retire « . » et « .. » d'un chemin absolu. 1 = ok. */
static int normalize_absolute_wide(const wchar_t *src, wchar_t *out, int cap) {
    int root, n = 0, i;
    if (!src || !out || cap < 2) return 0;
    root = wide_root_len(src);
    if (root <= 0) {
        size_t len = wcslen(src);
        if ((int)len + 1 > cap) return 0;
        memcpy(out, src, (len + 1) * sizeof(wchar_t));
        return 1;
    }
    if (root >= cap) return 0;
    memcpy(out, src, (size_t)root * sizeof(wchar_t));
    n = root;
    if (n > 0 && is_sep(out[n - 1])) n--;
    out[n] = 0;
    i = root;
    while (src[i]) {
        int start, len, dots;
        while (is_sep(src[i])) i++;
        if (!src[i]) break;
        start = i;
        while (src[i] && !is_sep(src[i])) i++;
        len = i - start;
        dots = (len == 1 && src[start] == L'.') ? 1
             : (len == 2 && src[start] == L'.' && src[start + 1] == L'.') ? 2 : 0;
        if (dots == 1) continue;
        if (dots == 2) {
            if (n > root) {
                while (n > root && !is_sep(out[n - 1])) n--;
                if (n > root && is_sep(out[n - 1])) n--;
                out[n] = 0;
            }
            continue;
        }
        if (n + 1 + len + 1 > cap) return 0;
        if (n > 0 && !is_sep(out[n - 1])) out[n++] = L'\\';
        memcpy(out + n, src + start, (size_t)len * sizeof(wchar_t));
        n += len;
        out[n] = 0;
    }
    /* Racine lecteur sans segment : garder le slash final C:\ */
    if (n == root - 1 && root >= 3 && is_sep(src[root - 1])) {
        if (n + 2 > cap) return 0;
        out[n++] = L'\\';
        out[n] = 0;
    }
    return 1;
}

/* Copie src vers out en ajoutant \\?\ ou \\?\UNC\ si le chemin est long. */
static int copy_with_long_prefix(const wchar_t *src, wchar_t *out, int cap) {
    size_t len;
    if (!src || !out || cap < 2) return 0;
    len = wcslen(src);
    if (wine_host() || already_prefixed(src) || len < (size_t)(MAX_PATH - 1)) {
        if ((int)len + 1 > cap) return 0;
        memcpy(out, src, (len + 1) * sizeof(wchar_t));
        return 1;
    }
    if (src[0] == L'\\' && src[1] == L'\\') {
        /* \\serveur\partage -> \\?\UNC\serveur\partage */
        if ((int)len + 6 + 1 > cap) return 0;
        memcpy(out, L"\\\\?\\UNC", 7 * sizeof(wchar_t));
        memcpy(out + 7, src + 1, len * sizeof(wchar_t));
        return 1;
    }
    if ((int)len + 4 + 1 > cap) return 0;
    memcpy(out, L"\\\\?\\", 4 * sizeof(wchar_t));
    memcpy(out + 4, src, (len + 1) * sizeof(wchar_t));
    return 1;
}

int bf_win_utf8_to_wide(const char *utf8, wchar_t *out, int cap) {
    wchar_t tmp[BF_WIDE_CAP];
    wchar_t full[BF_WIDE_CAP];
    wchar_t norm[BF_WIDE_CAP];
    const wchar_t *src;
    int n;
    DWORD m;
    if (!utf8 || !out || cap < 2) return 0;
    n = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8, -1, tmp, BF_WIDE_CAP);
    if (n <= 0) return 0;
    slash_to_backslash(tmp);
    src = tmp;
    if (!wine_host() && wcslen(tmp) >= (size_t)(MAX_PATH - 1) && !is_absolute_wide(tmp)
        && !already_prefixed(tmp)) {
        m = GetFullPathNameW(tmp, (DWORD)BF_WIDE_CAP, full, NULL);
        if (m == 0 || m >= (DWORD)BF_WIDE_CAP) return 0;
        src = full;
    }
    /* \\?\ ne résout ni « . » ni « .. ». On normalise avant le préfixe. */
    if (wide_root_len(src) > 0) {
        if (!normalize_absolute_wide(src, norm, BF_WIDE_CAP)) return 0;
        src = norm;
    }
    return copy_with_long_prefix(src, out, cap);
}

static int mode_to_wide(const char *mode, wchar_t *out, int cap) {
    int i;
    if (!mode || !mode[0] || !out || cap < 2) return 0;
    for (i = 0; mode[i] && i < cap - 1; i++)
        out[i] = (wchar_t)(unsigned char)mode[i];
    if (mode[i]) return 0;
    out[i] = 0;
    return 1;
}
#endif

FILE *bf_fopen_utf8(const char *path, const char *mode) {
#ifdef _WIN32
    wchar_t wpath[BF_WIDE_CAP], wmode[16];
    if (!bf_win_utf8_to_wide(path, wpath, BF_WIDE_CAP) || !mode_to_wide(mode, wmode, 16))
        return NULL;
    return _wfopen(wpath, wmode);
#else
    if (!path || !mode) return NULL;
    return fopen(path, mode);
#endif
}

int bf_rename_utf8(const char *from, const char *to) {
#ifdef _WIN32
    wchar_t wfrom[BF_WIDE_CAP], wto[BF_WIDE_CAP];
    if (!bf_win_utf8_to_wide(from, wfrom, BF_WIDE_CAP) || !bf_win_utf8_to_wide(to, wto, BF_WIDE_CAP))
        return -1;
    /* Les sauvegardes remplacent le fichier précédent, comme rename POSIX. */
    return MoveFileExW(wfrom, wto, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) ? 0 : -1;
#else
    if (!from || !to) return -1;
    return rename(from, to);
#endif
}
