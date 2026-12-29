#define _POSIX_C_SOURCE 200809L
#include "paths_linux.h"

#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

int bf_linux_exe_dir(char *out, int cap) {
    char buf[PATH_MAX];
    ssize_t n;
    char *slash;
    if (!out || cap < 4) return 0;
    n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);
    if (n <= 0) {
        snprintf(out, (size_t)cap, ".");
        return 1;
    }
    buf[n] = 0;
    slash = strrchr(buf, '/');
    if (slash) *slash = 0;
    else snprintf(buf, sizeof(buf), ".");
    if ((int)strlen(buf) >= cap) {
        snprintf(out, (size_t)cap, ".");
        return 1;
    }
    memcpy(out, buf, strlen(buf) + 1);
    return 1;
}

int bf_linux_join(char *out, int cap, const char *a, const char *b) {
    int n;
    if (!out || cap < 2 || !a || !b) return 0;
    n = snprintf(out, (size_t)cap, "%s/%s", a, b);
    return n > 0 && n < cap;
}

int bf_linux_file_exists(const char *path) {
    struct stat st;
    if (!path || !path[0]) return 0;
    return stat(path, &st) == 0 && S_ISREG(st.st_mode);
}

int bf_linux_save_dir(char *out, int cap) {
    const char *xdg = getenv("XDG_DATA_HOME");
    const char *home = getenv("HOME");
    int n;
    if (!out || cap < 8) return 0;
    if (xdg && xdg[0])
        n = snprintf(out, (size_t)cap, "%s/KrackheadProductions/BlocFugeur3D", xdg);
    else if (home && home[0])
        n = snprintf(out, (size_t)cap, "%s/.local/share/KrackheadProductions/BlocFugeur3D", home);
    else
        n = snprintf(out, (size_t)cap, ".");
    if (n < 0 || n >= cap) {
        snprintf(out, (size_t)cap, ".");
        return 1;
    }
    {
        char tmp[1024];
        char *p;
        snprintf(tmp, sizeof(tmp), "%s", out);
        for (p = tmp + 1; *p; p++) {
            if (*p == '/') {
                *p = 0;
                mkdir(tmp, 0755);
                *p = '/';
            }
        }
        mkdir(tmp, 0755);
    }
    return 1;
}
