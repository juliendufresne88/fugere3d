/* Migration de dossiers de sauvegarde : copie seulement, jamais d'écrasement. */
#include "bf_save_migrate.h"

#include <stdio.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#else
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

#define BF_MIG_PATH 1200

static int path_exists(const char *path) {
#ifdef _WIN32
    return path && path[0] && GetFileAttributesA(path) != INVALID_FILE_ATTRIBUTES;
#else
    struct stat st;
    return path && path[0] && stat(path, &st) == 0;
#endif
}

static int path_is_dir(const char *path) {
#ifdef _WIN32
    DWORD attr;
    if (!path || !path[0]) return 0;
    attr = GetFileAttributesA(path);
    return attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_DIRECTORY);
#else
    struct stat st;
    return path && path[0] && stat(path, &st) == 0 && S_ISDIR(st.st_mode);
#endif
}

static int path_is_file(const char *path) {
#ifdef _WIN32
    DWORD attr;
    if (!path || !path[0]) return 0;
    attr = GetFileAttributesA(path);
    return attr != INVALID_FILE_ATTRIBUTES && !(attr & FILE_ATTRIBUTE_DIRECTORY);
#else
    struct stat st;
    return path && path[0] && stat(path, &st) == 0 && S_ISREG(st.st_mode);
#endif
}

static int make_dir(const char *path) {
    if (!path || !path[0]) return 0;
    if (path_is_dir(path)) return 1;
#ifdef _WIN32
    return CreateDirectoryA(path, NULL) || GetLastError() == ERROR_ALREADY_EXISTS;
#else
    return mkdir(path, 0755) == 0 || path_is_dir(path);
#endif
}

static int make_dir_parents(const char *path) {
    char tmp[BF_MIG_PATH];
    size_t n, i;
    if (!path || !path[0]) return 0;
    n = strlen(path);
    if (n >= sizeof(tmp)) return 0;
    memcpy(tmp, path, n + 1);
    for (i = 1; i < n; i++) {
        if (tmp[i] == '/' || tmp[i] == '\\') {
            char saved = tmp[i];
            tmp[i] = 0;
            if (tmp[0] && !make_dir(tmp)) return 0;
            tmp[i] = saved;
        }
    }
    return make_dir(tmp);
}

static int join_path(char *out, int cap, const char *dir, const char *name) {
    int n;
    char sep = '/';
    if (!out || cap < 4 || !dir || !name) return 0;
    if (strchr(dir, '\\') && !strchr(dir, '/')) sep = '\\';
    n = snprintf(out, (size_t)cap, "%s%c%s", dir, sep, name);
    return n > 0 && n < cap;
}

static int copy_bytes(const char *src, const char *dst) {
    FILE *in, *out;
    char buf[8192];
    size_t n;
    int ok = 1;
    in = fopen(src, "rb");
    if (!in) return 0;
    out = fopen(dst, "wb");
    if (!out) {
        fclose(in);
        return 0;
    }
    while ((n = fread(buf, 1, sizeof(buf), in)) > 0) {
        if (fwrite(buf, 1, n, out) != n) {
            ok = 0;
            break;
        }
    }
    if (ferror(in)) ok = 0;
    if (fclose(out) != 0) ok = 0;
    fclose(in);
    return ok;
}

int bf_save_migrate_file(const char *old_path, const char *new_path) {
    char tmp[BF_MIG_PATH];
    int n;
    if (!old_path || !new_path || !old_path[0] || !new_path[0]) return 0;
    if (!path_is_file(old_path)) return 1;
    if (path_exists(new_path)) return 1;
    n = snprintf(tmp, sizeof(tmp), "%s.migrating", new_path);
    if (n < 0 || n >= (int)sizeof(tmp)) return 0;
    if (!copy_bytes(old_path, tmp)) {
        remove(tmp);
        return 0;
    }
    if (path_exists(new_path)) {
        remove(tmp);
        return 1;
    }
    if (rename(tmp, new_path) != 0) {
        remove(tmp);
        return 0;
    }
    return 1;
}

int bf_save_migrate_dir(const char *old_dir, const char *new_dir) {
    int ok = 1;
    if (!old_dir || !new_dir || !old_dir[0] || !new_dir[0]) return 0;
    if (!path_is_dir(old_dir)) return 1;
    if (!make_dir_parents(new_dir)) return 0;

#ifdef _WIN32
    {
        char pattern[BF_MIG_PATH];
        WIN32_FIND_DATAA fd;
        HANDLE h;
        if (!join_path(pattern, (int)sizeof(pattern), old_dir, "*")) return 0;
        h = FindFirstFileA(pattern, &fd);
        if (h == INVALID_HANDLE_VALUE) return 1;
        do {
            char src[BF_MIG_PATH], dst[BF_MIG_PATH];
            if (strcmp(fd.cFileName, ".") == 0 || strcmp(fd.cFileName, "..") == 0) continue;
            if (!join_path(src, (int)sizeof(src), old_dir, fd.cFileName)) {
                ok = 0;
                continue;
            }
            if (!join_path(dst, (int)sizeof(dst), new_dir, fd.cFileName)) {
                ok = 0;
                continue;
            }
            if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
                if (!bf_save_migrate_dir(src, dst)) ok = 0;
            } else if (!bf_save_migrate_file(src, dst)) {
                ok = 0;
            }
        } while (FindNextFileA(h, &fd));
        FindClose(h);
    }
#else
    {
        DIR *d = opendir(old_dir);
        struct dirent *ent;
        if (!d) return 0;
        while ((ent = readdir(d)) != NULL) {
            char src[BF_MIG_PATH], dst[BF_MIG_PATH];
            if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
            if (!join_path(src, (int)sizeof(src), old_dir, ent->d_name)) {
                ok = 0;
                continue;
            }
            if (!join_path(dst, (int)sizeof(dst), new_dir, ent->d_name)) {
                ok = 0;
                continue;
            }
            if (path_is_dir(src)) {
                if (!bf_save_migrate_dir(src, dst)) ok = 0;
            } else if (path_is_file(src)) {
                if (!bf_save_migrate_file(src, dst)) ok = 0;
            }
        }
        closedir(d);
    }
#endif
    return ok;
}
