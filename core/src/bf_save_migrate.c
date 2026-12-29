/* Migration de dossiers de sauvegarde : copie seulement, jamais d'écrasement. */
#ifndef _WIN32
#define _GNU_SOURCE
#endif
#include "bf_save_migrate.h"

#include <errno.h>
#include <stdio.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <fcntl.h>
#include <io.h>
#include <sys/stat.h>
#else
#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#ifdef __linux__
#include <sys/syscall.h>
#endif
#endif

#define BF_MIG_PATH 1200

/* Crochet de test : appelé juste avant le renommage exclusif du temporaire. */
void (*bf_save_migrate_test_before_rename)(const char *tmp_path, const char *new_path);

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

/* Ouvre dst en création exclusive. NULL + EEXIST si le fichier est déjà là. */
static FILE *open_exclusive_write(const char *path) {
#ifdef _WIN32
    int fd;
    FILE *out;
    fd = _open(path, _O_CREAT | _O_EXCL | _O_WRONLY | _O_BINARY, _S_IREAD | _S_IWRITE);
    if (fd < 0) return NULL;
    out = _fdopen(fd, "wb");
    if (!out) {
        int saved = errno;
        _close(fd);
        remove(path);
        errno = saved;
        return NULL;
    }
    return out;
#else
    return fopen(path, "wbx");
#endif
}

static int copy_bytes_to(FILE *out, const char *src) {
    FILE *in;
    char buf[8192];
    size_t n;
    int ok = 1;
    in = fopen(src, "rb");
    if (!in) return 0;
    while ((n = fread(buf, 1, sizeof(buf), in)) > 0) {
        if (fwrite(buf, 1, n, out) != n) {
            ok = 0;
            break;
        }
    }
    if (ferror(in)) ok = 0;
    fclose(in);
    return ok;
}

static unsigned migrate_pid(void) {
#ifdef _WIN32
    return (unsigned)GetCurrentProcessId();
#else
    return (unsigned)getpid();
#endif
}

/* Crée un temporaire exclusif. 1 = créé (nom dans tmp), 0 = échec, -1 = noms épuisés. */
static int create_exclusive_tmp(char *tmp, int cap, const char *new_path, FILE **out) {
    int n, i;
    FILE *f;
    n = snprintf(tmp, (size_t)cap, "%s.migrating", new_path);
    if (n < 0 || n >= cap) return 0;
    f = open_exclusive_write(tmp);
    if (f) {
        *out = f;
        return 1;
    }
    if (errno != EEXIST) return 0;
    for (i = 0; i < 64; i++) {
        n = snprintf(tmp, (size_t)cap, "%s.migrating.%u.%d", new_path, migrate_pid(), i);
        if (n < 0 || n >= cap) return 0;
        f = open_exclusive_write(tmp);
        if (f) {
            *out = f;
            return 1;
        }
        if (errno != EEXIST) return 0;
    }
    return -1;
}

/* Renomme tmp vers dst sans jamais écraser dst. 0 = ok, EEXIST = dst déjà là. */
static int rename_noreplace(const char *tmp, const char *dst) {
#ifdef _WIN32
    /* MinGW rename / MoveFile refuse d'écraser une destination existante. */
    if (rename(tmp, dst) == 0) return 0;
    if (path_exists(dst)) return EEXIST;
    return errno ? errno : EIO;
#else
    int rc;
#ifdef __linux__
#if defined(__GLIBC__) && defined(__GLIBC_PREREQ) && __GLIBC_PREREQ(2, 28)
    rc = renameat2(AT_FDCWD, tmp, AT_FDCWD, dst, RENAME_NOREPLACE);
#else
    rc = (int)syscall(SYS_renameat2, AT_FDCWD, tmp, AT_FDCWD, dst, RENAME_NOREPLACE);
#endif
    if (rc == 0) return 0;
    if (errno == EEXIST) return EEXIST;
    if (errno != EINVAL && errno != ENOSYS) return errno;
#elif defined(__APPLE__)
    rc = renamex_np(tmp, dst, RENAME_EXCL);
    if (rc == 0) return 0;
    if (errno == EEXIST) return EEXIST;
    if (errno != EINVAL && errno != ENOSYS) return errno;
#else
    (void)rc;
#endif
    if (link(tmp, dst) == 0) {
        unlink(tmp);
        return 0;
    }
    if (errno == EEXIST) return EEXIST;
    return errno;
#endif
}

int bf_save_migrate_file(const char *old_path, const char *new_path) {
    char tmp[BF_MIG_PATH];
    FILE *out;
    int created, closed_ok, renamed;
    if (!old_path || !new_path || !old_path[0] || !new_path[0]) return 0;
    if (!path_is_file(old_path)) return 1;
    if (path_exists(new_path)) return 1;
    created = create_exclusive_tmp(tmp, (int)sizeof(tmp), new_path, &out);
    /* Noms temporaires épuisés ou autre échec : erreur, rien n'est copié. */
    if (created <= 0) return 0;
    if (!copy_bytes_to(out, old_path)) {
        fclose(out);
        remove(tmp);
        return 0;
    }
    closed_ok = fclose(out) == 0;
    if (!closed_ok) {
        remove(tmp);
        return 0;
    }
    if (bf_save_migrate_test_before_rename)
        bf_save_migrate_test_before_rename(tmp, new_path);
    if (path_exists(new_path)) {
        remove(tmp);
        return 1;
    }
    renamed = rename_noreplace(tmp, new_path);
    if (renamed == 0) return 1;
    remove(tmp);
    if (renamed == EEXIST) return 1;
    return 0;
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
