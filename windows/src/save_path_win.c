#include "save_path_win.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdlib.h>
#include <string.h>

char *bf_win_wide_to_utf8_alloc(const wchar_t *wide) {
    int n;
    char *out;
    if (!wide || !wide[0]) return NULL;
    n = WideCharToMultiByte(CP_UTF8, 0, wide, -1, NULL, 0, NULL, NULL);
    if (n <= 1) return NULL;
    out = (char *)malloc((size_t)n);
    if (!out) return NULL;
    if (WideCharToMultiByte(CP_UTF8, 0, wide, -1, out, n, NULL, NULL) != n) {
        free(out);
        return NULL;
    }
    return out;
}

char *bf_win_path_join_alloc(const char *dir, const char *leaf) {
    size_t nd, nl;
    char *out;
    if (!dir || !dir[0] || !leaf || !leaf[0]) return NULL;
    nd = strlen(dir);
    nl = strlen(leaf);
    out = (char *)malloc(nd + 1 + nl + 1);
    if (!out) return NULL;
    memcpy(out, dir, nd);
    out[nd] = '\\';
    memcpy(out + nd + 1, leaf, nl + 1);
    return out;
}
