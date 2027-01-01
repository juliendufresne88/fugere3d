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
#include <wchar.h>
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
#define BF_MIG_OK 0
#define BF_MIG_FAIL 1

/* Crochet de test : appelé juste avant le renommage exclusif du temporaire. */
void (*bf_save_migrate_test_before_rename)(const char *tmp_path, const char *new_path);
/* Crochet de test : si non nul, le listage du dossier source échoue. */
int bf_save_migrate_test_fail_list;
/* Crochet de test : si non nul, la fin de listage est traitée comme une erreur. */
int bf_save_migrate_test_fail_list_end;

#ifdef _WIN32
static int utf8_to_wide(const char *in, wchar_t *out, int cap) {
    int n;
    if (!in || !out || cap < 2) return 0;
    n = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, in, -1, out, cap);
    return n > 0 && n <= cap;
}

static int wide_to_utf8(const wchar_t *in, char *out, int cap) {
    int n;
    if (!in || !out || cap < 2) return 0;
    n = WideCharToMultiByte(CP_UTF8, 0, in, -1, out, cap, NULL, NULL);
    return n > 0 && n <= cap;
}
#endif

#ifdef _WIN32
/* 1 = présent, 0 = absent, -1 = conversion UTF-8 impossible ou autre échec.
 * FindFirstFileW ne suit pas un lien ou une jonction. */
static int win_query_nofollow(const char *path, DWORD *attr) {
    wchar_t w[BF_MIG_PATH];
    WIN32_FIND_DATAW fd;
    HANDLE h;
    DWORD err;
    if (!path || !path[0]) return 0;
    if (!utf8_to_wide(path, w, BF_MIG_PATH)) return -1;
    h = FindFirstFileW(w, &fd);
    if (h == INVALID_HANDLE_VALUE) {
        err = GetLastError();
        if (err == ERROR_FILE_NOT_FOUND || err == ERROR_PATH_NOT_FOUND) return 0;
        return -1;
    }
    FindClose(h);
    if (attr) *attr = fd.dwFileAttributes;
    return 1;
}
#endif

/* 1 = oui, 0 = non, -1 = échec (conversion UTF-8 sous Windows). */
static int path_exists(const char *path) {
#ifdef _WIN32
    return win_query_nofollow(path, NULL);
#else
    struct stat st;
    return path && path[0] && lstat(path, &st) == 0;
#endif
}

static int path_is_link(const char *path) {
#ifdef _WIN32
    DWORD attr = 0;
    int q = win_query_nofollow(path, &attr);
    if (q <= 0) return q;
    return (attr & FILE_ATTRIBUTE_REPARSE_POINT) != 0;
#else
    struct stat st;
    return path && path[0] && lstat(path, &st) == 0 && S_ISLNK(st.st_mode);
#endif
}

static int path_is_dir(const char *path) {
#ifdef _WIN32
    DWORD attr = 0;
    int q = win_query_nofollow(path, &attr);
    if (q <= 0) return q;
    return (attr & FILE_ATTRIBUTE_DIRECTORY) && !(attr & FILE_ATTRIBUTE_REPARSE_POINT);
#else
    struct stat st;
    if (!path || !path[0] || lstat(path, &st) != 0) return 0;
    if (S_ISLNK(st.st_mode)) return 0;
    return S_ISDIR(st.st_mode);
#endif
}

static int path_is_file(const char *path) {
#ifdef _WIN32
    DWORD attr = 0;
    int q = win_query_nofollow(path, &attr);
    if (q <= 0) return q;
    return !(attr & FILE_ATTRIBUTE_DIRECTORY) && !(attr & FILE_ATTRIBUTE_REPARSE_POINT);
#else
    struct stat st;
    if (!path || !path[0] || lstat(path, &st) != 0) return 0;
    if (S_ISLNK(st.st_mode)) return 0;
    return S_ISREG(st.st_mode);
#endif
}

/* Création de la destination : un ancêtre comme /tmp sous macOS peut être un lien.
 * On accepte un répertoire déjà résolu. La source, elle, reste inspectée par lstat. */
static int path_is_resolved_dir(const char *path) {
#ifdef _WIN32
    wchar_t w[BF_MIG_PATH];
    DWORD attr;
    if (!path || !path[0] || !utf8_to_wide(path, w, BF_MIG_PATH)) return 0;
    attr = GetFileAttributesW(w);
    return attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_DIRECTORY);
#else
    struct stat st;
    return path && path[0] && stat(path, &st) == 0 && S_ISDIR(st.st_mode);
#endif
}

static int make_dir(const char *path) {
#ifdef _WIN32
    wchar_t w[BF_MIG_PATH];
#endif
    if (!path || !path[0]) return 0;
    if (path_is_resolved_dir(path)) return 1;
#ifdef _WIN32
    if (!utf8_to_wide(path, w, BF_MIG_PATH)) return 0;
    return CreateDirectoryW(w, NULL) || GetLastError() == ERROR_ALREADY_EXISTS;
#else
    return mkdir(path, 0755) == 0 || path_is_resolved_dir(path);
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

static int remove_path(const char *path) {
#ifdef _WIN32
    wchar_t w[BF_MIG_PATH];
    if (!utf8_to_wide(path, w, BF_MIG_PATH)) return 0;
    return DeleteFileW(w) != 0;
#else
    return remove(path) == 0;
#endif
}

#ifndef _WIN32
/* Ouvre dst en création exclusive. NULL + EEXIST si le fichier est déjà là. */
static FILE *open_exclusive_write(const char *path) {
    return fopen(path, "wbx");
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
#endif

static unsigned migrate_pid(void) {
#ifdef _WIN32
    return (unsigned)GetCurrentProcessId();
#else
    return (unsigned)getpid();
#endif
}

#ifdef _WIN32
/* Copie exclusive vers un temporaire. 1 = créé, 0 = échec, -1 = nom déjà pris. */
static int copy_exclusive_tmp(const char *src, const char *tmp) {
    wchar_t wsrc[BF_MIG_PATH], wtmp[BF_MIG_PATH];
    if (!utf8_to_wide(src, wsrc, BF_MIG_PATH) || !utf8_to_wide(tmp, wtmp, BF_MIG_PATH))
        return 0;
    if (CopyFileW(wsrc, wtmp, TRUE)) return 1;
    if (GetLastError() == ERROR_FILE_EXISTS || GetLastError() == ERROR_ALREADY_EXISTS)
        return -1;
    return 0;
}

static int create_exclusive_tmp_copy(char *tmp, int cap, const char *old_path, const char *new_path) {
    int n, i, rc;
    n = snprintf(tmp, (size_t)cap, "%s.migrating", new_path);
    if (n < 0 || n >= cap) return 0;
    rc = copy_exclusive_tmp(old_path, tmp);
    if (rc > 0) return 1;
    if (rc == 0) return 0;
    for (i = 0; i < 64; i++) {
        n = snprintf(tmp, (size_t)cap, "%s.migrating.%u.%d", new_path, migrate_pid(), i);
        if (n < 0 || n >= cap) return 0;
        rc = copy_exclusive_tmp(old_path, tmp);
        if (rc > 0) return 1;
        if (rc == 0) return 0;
    }
    return -1;
}
#else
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
#endif

/* Renomme tmp vers dst sans jamais écraser dst. 0 = ok, EEXIST = dst déjà là. */
static int rename_noreplace(const char *tmp, const char *dst) {
#ifdef _WIN32
    wchar_t wtmp[BF_MIG_PATH], wdst[BF_MIG_PATH];
    if (!utf8_to_wide(tmp, wtmp, BF_MIG_PATH) || !utf8_to_wide(dst, wdst, BF_MIG_PATH))
        return BF_MIG_FAIL;
    /* MoveFileExW sans MOVEFILE_REPLACE_EXISTING refuse d'écraser. */
    if (MoveFileExW(wtmp, wdst, MOVEFILE_WRITE_THROUGH)) return 0;
    if (path_exists(dst) > 0) return EEXIST;
    return BF_MIG_FAIL;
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
    int created, renamed;
#ifndef _WIN32
    FILE *out;
    int closed_ok;
#endif
    if (!old_path || !new_path || !old_path[0] || !new_path[0]) return BF_MIG_FAIL;
    {
        int is_link = path_is_link(old_path);
        int is_file = path_is_file(old_path);
        int dest = path_exists(new_path);
        /* Conversion UTF-8 impossible : échec, pas un succès silencieux. */
        if (is_link < 0 || is_file < 0 || dest < 0) return BF_MIG_FAIL;
        /* Lien, jonction ou source absente : rien à copier. */
        if (is_link || !is_file) return BF_MIG_OK;
        if (dest) return BF_MIG_OK;
    }
#ifdef _WIN32
    created = create_exclusive_tmp_copy(tmp, (int)sizeof(tmp), old_path, new_path);
    if (created <= 0) return BF_MIG_FAIL;
#else
    created = create_exclusive_tmp(tmp, (int)sizeof(tmp), new_path, &out);
    /* Noms temporaires épuisés ou autre échec : erreur, rien n'est copié. */
    if (created <= 0) return BF_MIG_FAIL;
    if (!copy_bytes_to(out, old_path)) {
        fclose(out);
        remove_path(tmp);
        return BF_MIG_FAIL;
    }
    closed_ok = fclose(out) == 0;
    if (!closed_ok) {
        remove_path(tmp);
        return BF_MIG_FAIL;
    }
#endif
    if (bf_save_migrate_test_before_rename)
        bf_save_migrate_test_before_rename(tmp, new_path);
    {
        int dest = path_exists(new_path);
        if (dest < 0) {
            remove_path(tmp);
            return BF_MIG_FAIL;
        }
        if (dest) {
            remove_path(tmp);
            return BF_MIG_OK;
        }
    }
    renamed = rename_noreplace(tmp, new_path);
    if (renamed == 0) return BF_MIG_OK;
    remove_path(tmp);
    if (renamed == EEXIST) return BF_MIG_OK;
    return BF_MIG_FAIL;
}

int bf_save_migrate_dir(const char *old_dir, const char *new_dir) {
    int rc = BF_MIG_OK;
    if (!old_dir || !new_dir || !old_dir[0] || !new_dir[0]) return BF_MIG_FAIL;
    {
        int is_link = path_is_link(old_dir);
        int is_dir = path_is_dir(old_dir);
        /* Conversion UTF-8 impossible : échec, le drapeau ne doit pas être posé. */
        if (is_link < 0 || is_dir < 0) return BF_MIG_FAIL;
        /* Un lien ou une jonction n'est ni copié ni parcouru. */
        if (is_link || !is_dir) return BF_MIG_OK;
    }
    if (!make_dir_parents(new_dir)) return BF_MIG_FAIL;

#ifdef _WIN32
    {
        char pattern[BF_MIG_PATH];
        wchar_t wpattern[BF_MIG_PATH];
        WIN32_FIND_DATAW fd;
        HANDLE h;
        DWORD err;
        if (!join_path(pattern, (int)sizeof(pattern), old_dir, "*")) return BF_MIG_FAIL;
        if (!utf8_to_wide(pattern, wpattern, BF_MIG_PATH)) return BF_MIG_FAIL;
        if (bf_save_migrate_test_fail_list) return BF_MIG_FAIL;
        h = FindFirstFileW(wpattern, &fd);
        if (h == INVALID_HANDLE_VALUE) {
            err = GetLastError();
            /* Dossier vide : rien à copier. Tout autre échec de listage est une erreur. */
            if (err == ERROR_FILE_NOT_FOUND) return BF_MIG_OK;
            return BF_MIG_FAIL;
        }
        do {
            char name[BF_MIG_PATH], src[BF_MIG_PATH], dst[BF_MIG_PATH];
            if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0) continue;
            if (!wide_to_utf8(fd.cFileName, name, (int)sizeof(name))) {
                rc = BF_MIG_FAIL;
                continue;
            }
            if (!join_path(src, (int)sizeof(src), old_dir, name)) {
                rc = BF_MIG_FAIL;
                continue;
            }
            if (!join_path(dst, (int)sizeof(dst), new_dir, name)) {
                rc = BF_MIG_FAIL;
                continue;
            }
            /* Lien symbolique ou jonction : ni copié, ni parcouru. */
            if (fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) continue;
            if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
                if (bf_save_migrate_dir(src, dst) != BF_MIG_OK) rc = BF_MIG_FAIL;
            } else if (bf_save_migrate_file(src, dst) != BF_MIG_OK) {
                rc = BF_MIG_FAIL;
            }
        } while (FindNextFileW(h, &fd));
        err = GetLastError();
        if (bf_save_migrate_test_fail_list_end) err = ERROR_ACCESS_DENIED;
        /* Fin normale seulement si ERROR_NO_MORE_FILES. Toute autre erreur : échec, à retenter. */
        if (err != ERROR_NO_MORE_FILES) rc = BF_MIG_FAIL;
        FindClose(h);
    }
#else
    {
        DIR *d;
        struct dirent *ent;
        if (bf_save_migrate_test_fail_list) return BF_MIG_FAIL;
        d = opendir(old_dir);
        if (!d) return BF_MIG_FAIL;
        for (;;) {
            char src[BF_MIG_PATH], dst[BF_MIG_PATH];
            errno = 0;
            ent = readdir(d);
            if (!ent) {
                int list_errno = errno;
                if (bf_save_migrate_test_fail_list_end) list_errno = EIO;
                /* NULL + errno 0 : fin normale. NULL + errno ≠ 0 : échec, à retenter. */
                if (list_errno != 0) rc = BF_MIG_FAIL;
                break;
            }
            if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
#ifdef DT_LNK
            if (ent->d_type == DT_LNK) continue;
#endif
            if (!join_path(src, (int)sizeof(src), old_dir, ent->d_name)) {
                rc = BF_MIG_FAIL;
                continue;
            }
            if (!join_path(dst, (int)sizeof(dst), new_dir, ent->d_name)) {
                rc = BF_MIG_FAIL;
                continue;
            }
            /* lstat : DT_UNKNOWN possible, et un lien n'est ni copié ni parcouru. */
            if (path_is_link(src)) continue;
            if (path_is_dir(src)) {
                if (bf_save_migrate_dir(src, dst) != BF_MIG_OK) rc = BF_MIG_FAIL;
            } else if (path_is_file(src)) {
                if (bf_save_migrate_file(src, dst) != BF_MIG_OK) rc = BF_MIG_FAIL;
            }
        }
        closedir(d);
    }
#endif
    return rc;
}
