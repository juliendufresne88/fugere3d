#include "paths_win.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdio.h>
#include <string.h>

int bf_win_exe_dir(char *out, int cap) {
    char buf[MAX_PATH];
    DWORD n;
    char *slash;
    if (!out || cap < 4) return 0;
    n = GetModuleFileNameA(NULL, buf, MAX_PATH);
    if (n == 0 || n >= MAX_PATH) {
        snprintf(out, (size_t)cap, ".");
        return 1;
    }
    slash = strrchr(buf, '\\');
    if (!slash) slash = strrchr(buf, '/');
    if (slash) *slash = 0;
    else snprintf(buf, sizeof(buf), ".");
    if ((int)strlen(buf) >= cap) {
        snprintf(out, (size_t)cap, ".");
        return 1;
    }
    memcpy(out, buf, strlen(buf) + 1);
    return 1;
}

int bf_win_join(char *out, int cap, const char *a, const char *b) {
    int n;
    if (!out || cap < 2 || !a || !b) return 0;
    n = snprintf(out, (size_t)cap, "%s\\%s", a, b);
    return n > 0 && n < cap;
}

int bf_win_file_exists(const char *path) {
    DWORD attr;
    if (!path || !path[0]) return 0;
    attr = GetFileAttributesA(path);
    return (attr != INVALID_FILE_ATTRIBUTES) && !(attr & FILE_ATTRIBUTE_DIRECTORY);
}
