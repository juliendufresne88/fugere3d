#include "paths_win.h"
#include "bf_fs_utf8.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdio.h>
#include <string.h>
#include <wchar.h>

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
