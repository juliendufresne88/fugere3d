#define _POSIX_C_SOURCE 200809L
#include "paths_linux.h"
#include "bf_save_migrate.h"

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

static void linux_mkdir_parents(const char *path) {
    char tmp[1024];
    char *p;
    if (!path || !path[0]) return;
    snprintf(tmp, sizeof(tmp), "%s", path);
    for (p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = 0;
            mkdir(tmp, 0755);
            *p = '/';
        }
    }
    mkdir(tmp, 0755);
}

static int linux_migrate_one(const char *old_dir, const char *new_dir) {
    struct stat st;
    if (!old_dir || !old_dir[0] || !new_dir || !new_dir[0]) return 0;
    /* stat suit un ancien dossier racine qui est un lien. */
    if (stat(old_dir, &st) != 0 || !S_ISDIR(st.st_mode)) return 0;
    return bf_save_migrate_dir(old_dir, new_dir);
}

static int linux_flag_present(const char *dir) {
    char flag[1100];
    struct stat st;
    if (snprintf(flag, sizeof(flag), "%s/blocfugere-migre", dir) >= (int)sizeof(flag)) return 0;
    return stat(flag, &st) == 0;
}

static void linux_flag_write(const char *dir) {
    char flag[1100];
    FILE *f;
    if (snprintf(flag, sizeof(flag), "%s/blocfugere-migre", dir) >= (int)sizeof(flag)) return;
    f = fopen(flag, "wb");
    if (f) fclose(f);
}

int bf_linux_save_dir(char *out, int cap) {
    const char *xdg_data = getenv("XDG_DATA_HOME");
    const char *xdg_cfg = getenv("XDG_CONFIG_HOME");
    const char *home = getenv("HOME");
    char data_root[768];
    char cfg_root[768];
    char old[1024];
    int n;
    if (!out || cap < 8) return 0;
    if (xdg_data && xdg_data[0])
        snprintf(data_root, sizeof(data_root), "%s", xdg_data);
    else if (home && home[0])
        snprintf(data_root, sizeof(data_root), "%s/.local/share", home);
    else
        snprintf(data_root, sizeof(data_root), ".");
    if (xdg_cfg && xdg_cfg[0])
        snprintf(cfg_root, sizeof(cfg_root), "%s", xdg_cfg);
    else if (home && home[0])
        snprintf(cfg_root, sizeof(cfg_root), "%s/.config", home);
    else
        snprintf(cfg_root, sizeof(cfg_root), ".");

    n = snprintf(out, (size_t)cap, "%s/KrackheadProductions/BlocFugere3D", data_root);
    if (n < 0 || n >= cap) {
        snprintf(out, (size_t)cap, ".");
        return 1;
    }

    /* Anciens dossiers : copie seulement, jamais d'écrasement ni de suppression. */
    if (!linux_flag_present(out)) {
        int mig = 0;
        snprintf(old, sizeof(old), "%s/KrackheadProductions/BlocFugeur3D", data_root);
        if (linux_migrate_one(old, out) != 0) mig = 1;
        snprintf(old, sizeof(old), "%s/CrackheadProductions/BlocFugeur3D", data_root);
        if (linux_migrate_one(old, out) != 0) mig = 1;
        snprintf(old, sizeof(old), "%s/CrackheadProductions/BlocFugere3D", data_root);
        if (linux_migrate_one(old, out) != 0) mig = 1;
        snprintf(old, sizeof(old), "%s/bloc-fugeur-3d", data_root);
        if (linux_migrate_one(old, out) != 0) mig = 1;
        snprintf(old, sizeof(old), "%s/bloc-fugeur", data_root);
        if (linux_migrate_one(old, out) != 0) mig = 1;
        snprintf(old, sizeof(old), "%s/bloc-fugere-3d", data_root);
        if (linux_migrate_one(old, out) != 0) mig = 1;
        snprintf(old, sizeof(old), "%s/KrackheadProductions/BlocFugeur3D", cfg_root);
        if (linux_migrate_one(old, out) != 0) mig = 1;
        snprintf(old, sizeof(old), "%s/bloc-fugeur-3d", cfg_root);
        if (linux_migrate_one(old, out) != 0) mig = 1;
        snprintf(old, sizeof(old), "%s/bloc-fugeur", cfg_root);
        if (linux_migrate_one(old, out) != 0) mig = 1;
        linux_mkdir_parents(out);
        if (mig == 0) linux_flag_write(out);
    } else {
        linux_mkdir_parents(out);
    }
    return 1;
}
