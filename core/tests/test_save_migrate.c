/* Migration des sauvegardes : copie, pas d'écrasement, source conservée. */
#ifndef _WIN32
#define _DEFAULT_SOURCE
#endif
#include "bf_save_migrate.h"
#include "blocfugeur.h"
#include "bf_fs_utf8.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#ifdef _WIN32
#include <direct.h>
#include <windows.h>
#include <winioctl.h>
#include <wchar.h>
#else
#include <unistd.h>
#endif

extern void (*bf_save_migrate_test_before_rename)(const char *tmp_path, const char *new_path);
extern int bf_save_migrate_test_fail_list;
extern int bf_save_migrate_test_fail_list_end;
extern int bf_save_migrate_test_fail_entry;
#ifdef _WIN32
extern unsigned long bf_save_migrate_test_force_reparse_tag;
#endif

static int fails;

static void expect(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "fail: %s\n", msg);
        fails++;
    }
}

#ifdef _WIN32
static int utf8_to_wide(const char *in, wchar_t *out, int cap) {
    int n = MultiByteToWideChar(CP_UTF8, 0, in, -1, out, cap);
    return n > 0 && n <= cap;
}
#endif

static int make_dir(const char *path) {
#ifdef _WIN32
    wchar_t w[640];
    if (!utf8_to_wide(path, w, 640)) return 0;
    return CreateDirectoryW(w, NULL) != 0;
#else
    return mkdir(path, 0755) == 0;
#endif
}

static int make_unique_root(char *out, int cap) {
#ifdef _WIN32
    wchar_t wbase[MAX_PATH];
    char base[MAX_PATH * 3];
    unsigned i;
    DWORD n = GetTempPathW((DWORD)(sizeof(wbase) / sizeof(wbase[0])), wbase);
    if (n == 0 || n >= (DWORD)(sizeof(wbase) / sizeof(wbase[0]))) return 0;
    if (WideCharToMultiByte(CP_UTF8, 0, wbase, -1, base, (int)sizeof(base), NULL, NULL) <= 0)
        return 0;
    for (i = 0; i < 10000; i++) {
        wchar_t wout[640];
        int len = snprintf(out, (size_t)cap, "%sbf-save-migrate-%lu-%u",
                           base, (unsigned long)GetCurrentProcessId(), i);
        if (len < 0 || len >= cap) return 0;
        if (!utf8_to_wide(out, wout, 640)) return 0;
        if (_wmkdir(wout) == 0) return 1;
    }
    return 0;
#else
    if (cap < 32) return 0;
    snprintf(out, (size_t)cap, "/tmp/bf-save-migrate-XXXXXX");
    return mkdtemp(out) != NULL;
#endif
}

static void write_text(const char *path, const char *text) {
#ifdef _WIN32
    wchar_t w[640];
    FILE *f;
    if (!utf8_to_wide(path, w, 640)) {
        fprintf(stderr, "fail: chemin utf-8 %s\n", path);
        fails++;
        return;
    }
    f = _wfopen(w, L"wb");
#else
    FILE *f = fopen(path, "wb");
#endif
    if (!f) {
        fprintf(stderr, "fail: cannot write %s\n", path);
        fails++;
        return;
    }
    fputs(text, f);
    fclose(f);
}

static int read_text(const char *path, char *out, int cap) {
#ifdef _WIN32
    wchar_t w[640];
    FILE *f;
    if (!utf8_to_wide(path, w, 640)) return 0;
    f = _wfopen(w, L"rb");
#else
    FILE *f = fopen(path, "rb");
#endif
    size_t n;
    if (!f) return 0;
    n = fread(out, 1, (size_t)cap - 1, f);
    out[n] = 0;
    fclose(f);
    return 1;
}

static int file_exists(const char *path) {
#ifdef _WIN32
    wchar_t w[640];
    if (!utf8_to_wide(path, w, 640)) return 0;
    return GetFileAttributesW(w) != INVALID_FILE_ATTRIBUTES;
#else
    struct stat st;
    return stat(path, &st) == 0;
#endif
}

/* Présence sans suivre un lien : lstat POSIX, FindFirstFileW Windows. */
static int path_present_nofollow(const char *path) {
#ifdef _WIN32
    wchar_t w[640];
    WIN32_FIND_DATAW fd;
    HANDLE h;
    if (!utf8_to_wide(path, w, 640)) return 0;
    h = FindFirstFileW(w, &fd);
    if (h == INVALID_HANDLE_VALUE) return 0;
    FindClose(h);
    return 1;
#else
    struct stat st;
    return lstat(path, &st) == 0;
#endif
}

#ifdef _WIN32
static int path_is_reparse_or_link(const char *path) {
    wchar_t w[640];
    WIN32_FIND_DATAW fd;
    HANDLE h;
    if (!utf8_to_wide(path, w, 640)) return 0;
    h = FindFirstFileW(w, &fd);
    if (h == INVALID_HANDLE_VALUE) return 0;
    FindClose(h);
    return (fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0;
}
#endif

#ifdef _WIN32
#ifndef SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE
#define SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE 0x2
#endif

static int running_under_wine(void) {
    HMODULE ntdll = GetModuleHandleW(L"ntdll.dll");
    return ntdll && GetProcAddress(ntdll, "wine_get_version") != NULL;
}

static int win_create_symlink(const char *link, const char *target, int directory) {
    wchar_t wlink[640], wtarget[640];
    DWORD flags = directory ? (SYMBOLIC_LINK_FLAG_DIRECTORY | SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE) : SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE;
    if (!utf8_to_wide(link, wlink, 640) || !utf8_to_wide(target, wtarget, 640)) return 0;
    return CreateSymbolicLinkW(wlink, wtarget, flags) != 0;
}

static int wine_ln_rel(const char *cwd, const char *target, const char *name, const char *link) {
    wchar_t wcwd[640], wtarget[320], wname[160], wcmd[800];
    STARTUPINFOW si;
    PROCESS_INFORMATION pi;
    int i;
    if (GetFileAttributesW(L"Z:\\bin\\ln") == INVALID_FILE_ATTRIBUTES) return 0;
    if (!utf8_to_wide(cwd, wcwd, 640) || !utf8_to_wide(target, wtarget, 320) || !utf8_to_wide(name, wname, 160))
        return 0;
    if (swprintf(wcmd, 800, L"Z:\\bin\\ln -s %ls %ls", wtarget, wname) < 0) return 0;
    memset(&si, 0, sizeof(si));
    si.cb = sizeof(si);
    memset(&pi, 0, sizeof(pi));
    if (!CreateProcessW(NULL, wcmd, NULL, NULL, FALSE, 0, NULL, wcwd, &si, &pi)) return 0;
    /* Wine n'attend pas toujours un binaire Unix : on attend l'apparition du lien. */
    WaitForSingleObject(pi.hProcess, 5000);
    CloseHandle(pi.hProcess);
    CloseHandle(pi.hThread);
    for (i = 0; i < 50; i++) {
        if (path_present_nofollow(link)) return 1;
        Sleep(100);
    }
    /* Un lien cassé peut exister sans être visible par FindFirstFileW sous Wine. */
    return running_under_wine();
}

/* Crée un lien de dossier, ou une jonction si le lien symbolique est refusé. */
static int win_make_dir_link(const char *link, const char *target_abs, const char *cwd, const char *target_rel, const char *name) {
    if (win_create_symlink(link, target_abs, 1) && path_is_reparse_or_link(link)) return 1;
    if (running_under_wine() && wine_ln_rel(cwd, target_rel, name, link) && path_is_reparse_or_link(link)) return 1;
    return 0;
}

static int win_make_file_link(const char *link, const char *target_abs, const char *cwd, const char *target_rel, const char *name) {
    if (win_create_symlink(link, target_abs, 0) && path_is_reparse_or_link(link)) return 1;
    if (running_under_wine() && wine_ln_rel(cwd, target_rel, name, link) && path_present_nofollow(link)) return 1;
    return 0;
}
#else
static int posix_symlink(const char *target, const char *link) {
    return symlink(target, link) == 0;
}
#endif

static unsigned long checksum_file(const char *path) {
    FILE *f = bf_fopen_utf8(path, "rb");
    unsigned long h = 5381;
    int c;
    if (!f) return 0;
    while ((c = fgetc(f)) != EOF)
        h = ((h << 5) + h) + (unsigned char)c;
    fclose(f);
    return h;
}

static char race_payload[] = "course intacte\n";

static void race_create_dest(const char *tmp_path, const char *new_path) {
    (void)tmp_path;
    write_text(new_path, race_payload);
}

int main(void) {
    char root[320];
    char old_dir[384], new_dir[384], nested_old[448], nested_new[448];
    char old_scores[448], new_scores[448], old_chantier[448], new_chantier[448];
    char old_opt[448], new_opt[448], keep[480];
    char only_new[384], only_new_file[448];
    char neither_old[384], neither_new[384];
    char stale_tmp[460], race_old[448], race_new[448], race_tmp[460];
    char exh_old[448], exh_new[448], exh_tmp[480];
    char buf[128];
    unsigned long stale_sum, stale_sum_after, exh_sum, exh_sum_after;
    unsigned pid;
    int i;

    if (!make_unique_root(root, (int)sizeof(root))) {
        fprintf(stderr, "fail: dossier temporaire unique\n");
        return 1;
    }
    snprintf(old_dir, sizeof(old_dir), "%s/Bloc-Fugeur3D-complet", root);
    snprintf(new_dir, sizeof(new_dir), "%s/Bloc-Fugere3D", root);
    make_dir(old_dir);
    snprintf(old_scores, sizeof(old_scores), "%s/scores.txt", old_dir);
    snprintf(old_chantier, sizeof(old_chantier), "%s/chantier.txt", old_dir);
    snprintf(old_opt, sizeof(old_opt), "%s/options.txt", old_dir);
    snprintf(nested_old, sizeof(nested_old), "%s/logs", old_dir);
    make_dir(nested_old);
    snprintf(keep, sizeof(keep), "%s/music-fade.log", nested_old);
    write_text(old_scores, "best 1200\n");
    write_text(old_chantier, "niveau 3\n");
    write_text(old_opt, "volume 8\n");
    write_text(keep, "log\n");

    expect(bf_save_migrate_dir(old_dir, new_dir) == 0, "copie initiale");
    snprintf(new_scores, sizeof(new_scores), "%s/scores.txt", new_dir);
    snprintf(new_chantier, sizeof(new_chantier), "%s/chantier.txt", new_dir);
    snprintf(new_opt, sizeof(new_opt), "%s/options.txt", new_dir);
    snprintf(nested_new, sizeof(nested_new), "%s/logs/music-fade.log", new_dir);
    expect(read_text(new_scores, buf, (int)sizeof(buf)) && strcmp(buf, "best 1200\n") == 0, "scores copiés");
    expect(read_text(new_chantier, buf, (int)sizeof(buf)) && strcmp(buf, "niveau 3\n") == 0, "chantier copié");
    expect(read_text(new_opt, buf, (int)sizeof(buf)) && strcmp(buf, "volume 8\n") == 0, "options copiées");
    expect(read_text(nested_new, buf, (int)sizeof(buf)) && strcmp(buf, "log\n") == 0, "sous-dossier copié");
    expect(file_exists(old_scores) && file_exists(old_chantier) && file_exists(old_opt), "sources conservées");

    write_text(new_scores, "best 9999\n");
    write_text(old_scores, "best 1\n");
    expect(bf_save_migrate_dir(old_dir, new_dir) == 0, "seconde passe");
    expect(read_text(new_scores, buf, (int)sizeof(buf)) && strcmp(buf, "best 9999\n") == 0,
           "donnée neuve non écrasée");
    expect(file_exists(old_scores), "ancienne source toujours là");

    expect(bf_save_migrate_file(old_opt, new_opt) == 0, "fichier déjà présent");
    expect(read_text(new_opt, buf, (int)sizeof(buf)) && strcmp(buf, "volume 8\n") == 0, "options intactes");

    expect(bf_save_migrate_dir("bf-save-migrate-absent-dir", new_dir) == 0, "source absente");

    /* Seul le nouveau dossier existe. */
    snprintf(only_new, sizeof(only_new), "%s/seulement-nouveau", root);
    make_dir(only_new);
    snprintf(only_new_file, sizeof(only_new_file), "%s/scores.txt", only_new);
    write_text(only_new_file, "deja la\n");
    expect(bf_save_migrate_dir("bf-save-migrate-absent-dir", only_new) == 0, "seul le nouveau");
    expect(read_text(only_new_file, buf, (int)sizeof(buf)) && strcmp(buf, "deja la\n") == 0,
           "seul le nouveau intact");

    /* Aucun des deux dossiers. */
    snprintf(neither_old, sizeof(neither_old), "%s/ni-ancien", root);
    snprintf(neither_new, sizeof(neither_new), "%s/ni-nouveau", root);
    expect(bf_save_migrate_dir(neither_old, neither_new) == 0, "aucun dossier");
    expect(!file_exists(neither_new), "aucun dossier : destination non créée");

    /* Un .migrating préexistant dans la destination n'est ni modifié ni supprimé. */
    snprintf(stale_tmp, sizeof(stale_tmp), "%s/options.txt.migrating", new_dir);
    write_text(stale_tmp, "temporaire etranger\n");
    stale_sum = checksum_file(stale_tmp);
    write_text(old_opt, "volume 3\n");
#ifdef _WIN32
    {
        wchar_t wopt[640];
        expect(utf8_to_wide(new_opt, wopt, 640) && DeleteFileW(wopt), "retire options neuves pour recopier");
    }
#else
    expect(remove(new_opt) == 0, "retire options neuves pour recopier");
#endif
    expect(bf_save_migrate_file(old_opt, new_opt) == 0, "copie malgré .migrating préexistant");
    expect(file_exists(stale_tmp), ".migrating préexistant conservé");
    stale_sum_after = checksum_file(stale_tmp);
    expect(stale_sum != 0 && stale_sum == stale_sum_after, ".migrating préexistant inchangé");
    expect(read_text(stale_tmp, buf, (int)sizeof(buf)) && strcmp(buf, "temporaire etranger\n") == 0,
           "contenu .migrating préexistant");
    expect(read_text(new_opt, buf, (int)sizeof(buf)) && strcmp(buf, "volume 3\n") == 0,
           "copie via temporaire unique");
    expect(file_exists(old_opt), "source options intacte");

    /* Course : la destination apparaît juste avant le renommage. */
    snprintf(race_old, sizeof(race_old), "%s/race-src.txt", old_dir);
    snprintf(race_new, sizeof(race_new), "%s/race-dst.txt", new_dir);
    snprintf(race_tmp, sizeof(race_tmp), "%s.migrating", race_new);
    write_text(race_old, "depuis ancien\n");
    bf_save_migrate_test_before_rename = race_create_dest;
    expect(bf_save_migrate_file(race_old, race_new) == 0, "course destination");
    bf_save_migrate_test_before_rename = NULL;
    expect(read_text(race_new, buf, (int)sizeof(buf)) && strcmp(buf, race_payload) == 0,
           "destination de course intacte");
    expect(file_exists(race_old), "source de course intacte");
    expect(!file_exists(race_tmp), "temporaire de course retiré");

    /* Idempotence : une troisième passe ne change rien. */
    expect(bf_save_migrate_dir(old_dir, new_dir) == 0, "idempotence");
    expect(read_text(new_scores, buf, (int)sizeof(buf)) && strcmp(buf, "best 9999\n") == 0,
           "idempotence : scores neufs");
    expect(file_exists(old_scores) && file_exists(old_chantier) && file_exists(keep),
           "sources toujours intactes");

    /* Les 65 noms temporaires candidats existent déjà : erreur, rien n'est copié. */
    snprintf(exh_old, sizeof(exh_old), "%s/exhaust-src.txt", old_dir);
    snprintf(exh_new, sizeof(exh_new), "%s/exhaust-src.txt", new_dir);
    write_text(exh_old, "source epuisee\n");
#ifdef _WIN32
    pid = (unsigned)GetCurrentProcessId();
#else
    pid = (unsigned)getpid();
#endif
    snprintf(exh_tmp, sizeof(exh_tmp), "%s.migrating", exh_new);
    write_text(exh_tmp, "occupe 0\n");
    exh_sum = checksum_file(exh_tmp);
    for (i = 0; i < 64; i++) {
        snprintf(exh_tmp, sizeof(exh_tmp), "%s.migrating.%u.%d", exh_new, pid, i);
        write_text(exh_tmp, "occupe n\n");
    }
    expect(bf_save_migrate_file(exh_old, exh_new) != 0, "noms temporaires épuisés : erreur");
    expect(!file_exists(exh_new), "noms épuisés : destination non créée");
    expect(file_exists(exh_old), "noms épuisés : source conservée");
    expect(read_text(exh_old, buf, (int)sizeof(buf)) && strcmp(buf, "source epuisee\n") == 0,
           "noms épuisés : contenu source intact");
    snprintf(exh_tmp, sizeof(exh_tmp), "%s.migrating", exh_new);
    exh_sum_after = checksum_file(exh_tmp);
    expect(file_exists(exh_tmp) && exh_sum != 0 && exh_sum == exh_sum_after,
           "noms épuisés : .migrating préexistant intact");
    snprintf(exh_tmp, sizeof(exh_tmp), "%s.migrating.%u.0", exh_new, pid);
    expect(read_text(exh_tmp, buf, (int)sizeof(buf)) && strcmp(buf, "occupe n\n") == 0,
           "noms épuisés : temporaire unique intact");
    expect(bf_save_migrate_dir(old_dir, new_dir) != 0, "dossier : échec si temporaires épuisés");
    expect(!file_exists(exh_new), "dossier : destination toujours absente après échec");

    /* Profil accentué hors page ANSI : la migration doit aboutir au bon endroit. */
    {
        char acc_root[400], acc_old[480], acc_new[480], acc_src[520], acc_dst[520];
        snprintf(acc_root, sizeof(acc_root), "%s/Hélène Łukasz", root);
        expect(make_dir(acc_root), "dossier profil accentué");
        snprintf(acc_old, sizeof(acc_old), "%s/BlocFugeur3D", acc_root);
        snprintf(acc_new, sizeof(acc_new), "%s/BlocFugere3D", acc_root);
        expect(make_dir(acc_old), "ancien dossier sous profil accentué");
        snprintf(acc_src, sizeof(acc_src), "%s/scores.txt", acc_old);
        snprintf(acc_dst, sizeof(acc_dst), "%s/scores.txt", acc_new);
        write_text(acc_src, "best 7\n");
        expect(bf_save_migrate_dir(acc_old, acc_new) == 0, "migration profil accentué");
        expect(read_text(acc_dst, buf, (int)sizeof(buf)) && strcmp(buf, "best 7\n") == 0,
               "fichier migré sous le profil accentué");
        expect(file_exists(acc_src), "source accentuée conservée");
        snprintf(acc_src, sizeof(acc_src), "%s/options.txt", acc_old);
        write_text(acc_src, "music 1\nstyle 0\nvoice 1\nvolume 6\nfull 0\ncharacter 0\n");
        expect(bf_save_migrate_dir(acc_old, acc_new) == 0, "migration options profil accentué");
        {
            BfScores sc;
            BfOptions opt;
            char acc_opt[520];
            snprintf(acc_opt, sizeof(acc_opt), "%s/options.txt", acc_new);
            bf_scores_clear(&sc);
            expect(bf_scores_load(acc_dst, &sc) == 1 && sc.best == 7, "relecture scores migrés");
            bf_options_default(&opt);
            expect(bf_options_load(acc_opt, &opt) == 1 && opt.volume == 6, "relecture options migrées");
            sc.best = 42;
            expect(bf_scores_save(acc_dst, &sc) == 1, "écriture scores profil accentué");
            opt.volume = 9;
            expect(bf_options_save(acc_opt, &opt) == 1, "écriture options profil accentué");
            bf_scores_clear(&sc);
            expect(bf_scores_load(acc_dst, &sc) == 1 && sc.best == 42, "relecture scores écrits");
            bf_options_default(&opt);
            expect(bf_options_load(acc_opt, &opt) == 1 && opt.volume == 9, "relecture options écrites");
        }
    }

    /* Échec de listage : code non nul, le client ne doit pas poser le drapeau migré. */
    {
        char locked[400], locked_new[400], locked_file[440], locked_dst[440];
        int migrated = 0;
        snprintf(locked, sizeof(locked), "%s/liste-impossible", root);
        snprintf(locked_new, sizeof(locked_new), "%s/liste-dest", root);
        expect(make_dir(locked), "dossier à verrouiller");
        snprintf(locked_file, sizeof(locked_file), "%s/scores.txt", locked);
        snprintf(locked_dst, sizeof(locked_dst), "%s/scores.txt", locked_new);
        write_text(locked_file, "secret\n");
        bf_save_migrate_test_fail_list = 1;
        expect(bf_save_migrate_dir(locked, locked_new) != 0, "listage impossible : échec");
        if (bf_save_migrate_dir(locked, locked_new) == 0) migrated = 1;
        bf_save_migrate_test_fail_list = 0;
        expect(!migrated, "échec : drapeau migré non posé");
        expect(!file_exists(locked_dst), "échec de listage : rien n'est copié");
        expect(file_exists(locked_file), "source du dossier illisible conservée");
        expect(bf_save_migrate_dir(locked, locked_new) == 0, "nouvelle tentative après échec");
        expect(read_text(locked_dst, buf, (int)sizeof(buf)) && strcmp(buf, "secret\n") == 0,
               "reprise : fichier copié");
    }

    /* Lien de fichier valide : le contenu de la cible est copié, le drapeau peut être posé. */
    {
        char hors_file[448], file_old[448], file_new[448], file_link[480], file_dst[480], flag[480];
        int file_link_ok = 0;
        int mig_rc;
        snprintf(hors_file, sizeof(hors_file), "%s/hors-lien.txt", root);
        snprintf(file_old, sizeof(file_old), "%s/lien-fichier-ancien", root);
        snprintf(file_new, sizeof(file_new), "%s/lien-fichier-nouveau", root);
        write_text(hors_file, "contenu hors fichier\n");
        expect(make_dir(file_old), "ancien dossier lien fichier");
        snprintf(file_link, sizeof(file_link), "%s/lien-fichier", file_old);
#ifdef _WIN32
        file_link_ok = win_make_file_link(file_link, hors_file, file_old, "../hors-lien.txt", "lien-fichier");
        if (file_link_ok && !path_is_reparse_or_link(file_link)) {
            fprintf(stderr, "note: Wine suit le lien de fichier ; le contenu reste celui de la cible\n");
        }
#else
        file_link_ok = posix_symlink(hors_file, file_link);
#endif
        expect(file_link_ok, "création lien fichier valide");
        mig_rc = bf_save_migrate_dir(file_old, file_new);
        expect(mig_rc == 0, "lien fichier valide : migration réussie");
        snprintf(flag, sizeof(flag), "%s/blocfugere-migre", file_new);
        if (mig_rc == 0) write_text(flag, "");
        expect(mig_rc == 0 && path_present_nofollow(flag), "lien fichier valide : drapeau posé");
        snprintf(file_dst, sizeof(file_dst), "%s/lien-fichier", file_new);
        expect(read_text(file_dst, buf, (int)sizeof(buf)) && strcmp(buf, "contenu hors fichier\n") == 0,
               "contenu du lien fichier copié");
        expect(read_text(hors_file, buf, (int)sizeof(buf)) && strcmp(buf, "contenu hors fichier\n") == 0,
               "cible du lien fichier intacte");
        expect(path_present_nofollow(file_link), "lien fichier source conservé");
    }

    /* Lien cassé : échec, pas de drapeau. */
    {
        char broken_old[448], broken_new[448], broken_link[480], broken_flag[480], missing[480];
        int broken_ok = 0;
        int mig_rc;
        snprintf(broken_old, sizeof(broken_old), "%s/lien-casse-ancien", root);
        snprintf(broken_new, sizeof(broken_new), "%s/lien-casse-nouveau", root);
        snprintf(missing, sizeof(missing), "%s/cible-absente.txt", root);
        expect(make_dir(broken_old), "ancien dossier lien cassé");
        snprintf(broken_link, sizeof(broken_link), "%s/lien-casse", broken_old);
#ifdef _WIN32
        broken_ok = win_make_file_link(broken_link, missing, broken_old, "../cible-absente.txt", "lien-casse");
        if (broken_ok && !path_present_nofollow(broken_link) && running_under_wine()) {
            fprintf(stderr, "note: Wine masque un lien cassé dans FindFirstFileW ; cas non observable ici\n");
            broken_ok = 0;
        }
#else
        broken_ok = posix_symlink(missing, broken_link);
#endif
        if (broken_ok) {
            expect(broken_ok, "création lien cassé");
            mig_rc = bf_save_migrate_dir(broken_old, broken_new);
            expect(mig_rc != 0, "lien cassé : échec");
            snprintf(broken_flag, sizeof(broken_flag), "%s/blocfugere-migre", broken_new);
            expect(!path_present_nofollow(broken_flag), "lien cassé : drapeau non posé");
            expect(path_present_nofollow(broken_link), "lien cassé source conservé");
        } else {
#ifdef _WIN32
            expect(running_under_wine(), "création lien cassé");
#else
            expect(0, "création lien cassé");
#endif
        }
    }

    /* Lien de dossier interne : échec, pas de drapeau, rien du dossier cible n'est copié. */
    {
        char hors_dir[448], hors_secret[480], dir_old[448], dir_new[448], dir_link[480];
        char dir_flag[480], new_secret[512];
        int dir_link_ok = 0;
        int mig_rc;
        snprintf(hors_dir, sizeof(hors_dir), "%s/hors-dossier", root);
        snprintf(hors_secret, sizeof(hors_secret), "%s/secret-hors.txt", hors_dir);
        snprintf(dir_old, sizeof(dir_old), "%s/lien-dossier-ancien", root);
        snprintf(dir_new, sizeof(dir_new), "%s/lien-dossier-nouveau", root);
        expect(make_dir(hors_dir), "dossier hors liens");
        write_text(hors_secret, "secret hors dossier\n");
        expect(make_dir(dir_old), "ancien dossier lien dossier");
        snprintf(dir_link, sizeof(dir_link), "%s/lien-dossier", dir_old);
#ifdef _WIN32
        dir_link_ok = win_make_dir_link(dir_link, hors_dir, dir_old, "../hors-dossier", "lien-dossier");
        if (!dir_link_ok) {
            fprintf(stderr, "note: lien ou jonction de dossier impossible sous cet hôte Windows/Wine\n");
        }
#else
        dir_link_ok = posix_symlink(hors_dir, dir_link);
#endif
        expect(dir_link_ok, "création lien dossier interne");
        mig_rc = bf_save_migrate_dir(dir_old, dir_new);
        expect(mig_rc != 0, "lien dossier interne : échec");
        snprintf(dir_flag, sizeof(dir_flag), "%s/blocfugere-migre", dir_new);
        expect(!path_present_nofollow(dir_flag), "lien dossier interne : drapeau non posé");
        snprintf(new_secret, sizeof(new_secret), "%s/lien-dossier/secret-hors.txt", dir_new);
        expect(!file_exists(new_secret), "lien dossier interne non parcouru");
        expect(read_text(hors_secret, buf, (int)sizeof(buf)) && strcmp(buf, "secret hors dossier\n") == 0,
               "cible du lien dossier intacte");
    }

    /* Ancien dossier racine qui est un lien : suivi, migration réussie. */
    {
        char real_root[448], link_root[448], root_new[448], root_src[480], root_dst[480], flag[480];
        int root_link_ok = 0;
        int mig_rc;
        snprintf(real_root, sizeof(real_root), "%s/racine-reelle", root);
        snprintf(link_root, sizeof(link_root), "%s/racine-lien", root);
        snprintf(root_new, sizeof(root_new), "%s/racine-nouveau", root);
        expect(make_dir(real_root), "racine réelle");
        snprintf(root_src, sizeof(root_src), "%s/scores.txt", real_root);
        write_text(root_src, "racine liée\n");
#ifdef _WIN32
        root_link_ok = win_make_dir_link(link_root, real_root, root, "racine-reelle", "racine-lien");
#else
        root_link_ok = posix_symlink(real_root, link_root);
#endif
        expect(root_link_ok, "création racine liée");
        mig_rc = bf_save_migrate_dir(link_root, root_new);
        expect(mig_rc == 0, "racine liée : migration réussie");
        snprintf(flag, sizeof(flag), "%s/blocfugere-migre", root_new);
        if (mig_rc == 0) write_text(flag, "");
        expect(mig_rc == 0 && path_present_nofollow(flag), "racine liée : drapeau posé");
        snprintf(root_dst, sizeof(root_dst), "%s/scores.txt", root_new);
        expect(read_text(root_dst, buf, (int)sizeof(buf)) && strcmp(buf, "racine liée\n") == 0,
               "contenu de la racine liée copié");
        expect(file_exists(root_src), "source de la racine liée conservée");
    }

    /* Fin de listage en erreur : échec, pas de drapeau, reprise possible. */
    {
        char end_old[400], end_new[400], end_file[440], end_dst[440], end_flag[440];
        int migrated = 0;
        snprintf(end_old, sizeof(end_old), "%s/liste-fin-erreur", root);
        snprintf(end_new, sizeof(end_new), "%s/liste-fin-dest", root);
        expect(make_dir(end_old), "dossier fin de listage");
        snprintf(end_file, sizeof(end_file), "%s/scores.txt", end_old);
        snprintf(end_dst, sizeof(end_dst), "%s/scores.txt", end_new);
        snprintf(end_flag, sizeof(end_flag), "%s/blocfugere-migre", end_new);
        write_text(end_file, "fin\n");
        bf_save_migrate_test_fail_list_end = 1;
        expect(bf_save_migrate_dir(end_old, end_new) != 0, "fin de listage en erreur : échec");
        if (bf_save_migrate_dir(end_old, end_new) == 0) migrated = 1;
        bf_save_migrate_test_fail_list_end = 0;
        expect(!migrated, "fin de listage : drapeau migré non posé");
        expect(!path_present_nofollow(end_flag), "fin de listage : fichier drapeau absent");
        expect(bf_save_migrate_dir(end_old, end_new) == 0, "reprise après erreur de fin de listage");
        expect(read_text(end_dst, buf, (int)sizeof(buf)) && strcmp(buf, "fin\n") == 0,
               "reprise : fichier copié après fin de listage");
        write_text(end_flag, "");
        expect(path_present_nofollow(end_flag), "reprise réussie : drapeau posé");
    }

#ifndef _WIN32
    /* macOS : /tmp est un lien. Un parent lié doit encore permettre de créer la destination. */
    {
        char real_parent[400], link_parent[400], via_old[448], via_new[448];
        char via_src[480], via_dst[480];
        snprintf(real_parent, sizeof(real_parent), "%s/parent-reel", root);
        snprintf(link_parent, sizeof(link_parent), "%s/parent-lien", root);
        expect(make_dir(real_parent), "parent réel");
        expect(symlink(real_parent, link_parent) == 0, "parent lié");
        snprintf(via_old, sizeof(via_old), "%s/ancien", link_parent);
        snprintf(via_new, sizeof(via_new), "%s/nouveau", link_parent);
        expect(make_dir(via_old), "ancien sous parent lié");
        snprintf(via_src, sizeof(via_src), "%s/scores.txt", via_old);
        snprintf(via_dst, sizeof(via_dst), "%s/scores.txt", via_new);
        write_text(via_src, "via lien\n");
        expect(bf_save_migrate_dir(via_old, via_new) == 0, "migration sous parent lié");
        expect(read_text(via_dst, buf, (int)sizeof(buf)) && strcmp(buf, "via lien\n") == 0,
               "fichier migré sous parent lié");
        expect(file_exists(via_src), "source sous parent lié conservée");
    }

    /* XDG_DATA_HOME en lien : les parents sont suivis, la migration réussit. */
    {
        char xdg_real[400], xdg_link[400], xdg_old[480], xdg_new[480];
        char xdg_src[520], xdg_dst[520], flag[520];
        int mig_rc;
        snprintf(xdg_real, sizeof(xdg_real), "%s/xdg-reel", root);
        snprintf(xdg_link, sizeof(xdg_link), "%s/xdg-lien", root);
        expect(make_dir(xdg_real), "XDG réel");
        expect(symlink(xdg_real, xdg_link) == 0, "XDG_DATA_HOME en lien");
        snprintf(xdg_old, sizeof(xdg_old), "%s/KrackheadProductions", xdg_link);
        expect(make_dir(xdg_old), "ancien éditeur sous XDG lié");
        snprintf(xdg_old, sizeof(xdg_old), "%s/KrackheadProductions/BlocFugeur3D", xdg_link);
        snprintf(xdg_new, sizeof(xdg_new), "%s/KrackheadProductions/BlocFugere3D", xdg_link);
        expect(make_dir(xdg_old), "ancien dossier sous XDG lié");
        snprintf(xdg_src, sizeof(xdg_src), "%s/scores.txt", xdg_old);
        snprintf(xdg_dst, sizeof(xdg_dst), "%s/scores.txt", xdg_new);
        write_text(xdg_src, "xdg lien\n");
        mig_rc = bf_save_migrate_dir(xdg_old, xdg_new);
        expect(mig_rc == 0, "XDG_DATA_HOME en lien : migration réussie");
        snprintf(flag, sizeof(flag), "%s/blocfugere-migre", xdg_new);
        if (mig_rc == 0) write_text(flag, "");
        expect(mig_rc == 0 && path_present_nofollow(flag), "XDG_DATA_HOME en lien : drapeau posé");
        expect(read_text(xdg_dst, buf, (int)sizeof(buf)) && strcmp(buf, "xdg lien\n") == 0,
               "fichier migré sous XDG_DATA_HOME lié");
    }
#endif

    /* Entrée illisible : échec, pas de drapeau. */
    {
        char bad_old[400], bad_new[400], bad_file[440], bad_flag[440];
        int migrated = 0;
        snprintf(bad_old, sizeof(bad_old), "%s/entree-illisible", root);
        snprintf(bad_new, sizeof(bad_new), "%s/entree-illisible-dest", root);
        expect(make_dir(bad_old), "dossier entrée illisible");
        snprintf(bad_file, sizeof(bad_file), "%s/scores.txt", bad_old);
        write_text(bad_file, "secret\n");
        bf_save_migrate_test_fail_entry = 1;
        expect(bf_save_migrate_dir(bad_old, bad_new) != 0, "entrée illisible : échec");
        if (bf_save_migrate_dir(bad_old, bad_new) == 0) migrated = 1;
        bf_save_migrate_test_fail_entry = 0;
        expect(!migrated, "entrée illisible : drapeau non posé");
        snprintf(bad_flag, sizeof(bad_flag), "%s/blocfugere-migre", bad_new);
        expect(!path_present_nofollow(bad_flag), "entrée illisible : fichier drapeau absent");
        expect(bf_save_migrate_dir(bad_old, bad_new) == 0, "reprise après entrée illisible");
    }

#ifdef _WIN32
    /* Simulation du filtre de tags : le crochet pose FILE_ATTRIBUTE_REPARSE_POINT
     * et le tag 0x9000001A sur un fichier ordinaire. Ce n'est pas un vrai point
     * de reparse OneDrive / cloud. Wine refuse FSCTL_SET_REPARSE_POINT (erreur 50)
     * et mklink /J. Un vrai placeholder cloud reste à vérifier sur Windows natif. */
    {
        char cloud_old[400], cloud_new[400], cloud_src[440], cloud_dst[440], cloud_flag[440];
        int mig_rc;
        snprintf(cloud_old, sizeof(cloud_old), "%s/cloud-ancien", root);
        snprintf(cloud_new, sizeof(cloud_new), "%s/cloud-nouveau", root);
        expect(make_dir(cloud_old), "simulation filtre tags : dossier");
        snprintf(cloud_src, sizeof(cloud_src), "%s/scores.txt", cloud_old);
        snprintf(cloud_dst, sizeof(cloud_dst), "%s/scores.txt", cloud_new);
        write_text(cloud_src, "onedrive\n");
        /* IO_REPARSE_TAG_CLOUD simulé : ni SYMLINK ni MOUNT_POINT. */
        bf_save_migrate_test_force_reparse_tag = 0x9000001Aul;
        mig_rc = bf_save_migrate_dir(cloud_old, cloud_new);
        bf_save_migrate_test_force_reparse_tag = 0;
        expect(mig_rc == 0, "simulation filtre tags : migration réussie");
        snprintf(cloud_flag, sizeof(cloud_flag), "%s/blocfugere-migre", cloud_new);
        if (mig_rc == 0) write_text(cloud_flag, "");
        expect(mig_rc == 0 && path_present_nofollow(cloud_flag),
               "simulation filtre tags : drapeau posé");
        expect(read_text(cloud_dst, buf, (int)sizeof(buf)) && strcmp(buf, "onedrive\n") == 0,
               "simulation filtre tags : contenu lu normalement");
        expect(file_exists(cloud_src), "simulation filtre tags : source conservée");
    }

    /* Tentative de vrai point de reparse. Wine : non supporté. */
    {
        char real_src[440];
        HANDLE h;
        DWORD ret = 0;
        unsigned char raw[8];
        snprintf(real_src, sizeof(real_src), "%s/reparse-reel.txt", root);
        write_text(real_src, "reparse\n");
        {
            wchar_t w[640];
            expect(utf8_to_wide(real_src, w, 640), "chemin reparse réel");
            h = CreateFileW(w, GENERIC_WRITE, 0, NULL, OPEN_EXISTING,
                            FILE_FLAG_OPEN_REPARSE_POINT, NULL);
        }
        memset(raw, 0, sizeof(raw));
        raw[0] = 0x1A;
        raw[1] = 0x00;
        raw[2] = 0x00;
        raw[3] = 0x90;
        if (h != INVALID_HANDLE_VALUE
            && DeviceIoControl(h, FSCTL_SET_REPARSE_POINT, raw, 8, NULL, 0, &ret, NULL)) {
            WIN32_FIND_DATAW fd;
            HANDLE f;
            wchar_t w[640];
            CloseHandle(h);
            utf8_to_wide(real_src, w, 640);
            f = FindFirstFileW(w, &fd);
            expect(f != INVALID_HANDLE_VALUE
                   && (fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)
                   && fd.dwReserved0 == 0x9000001A,
                   "vrai point de reparse cloud créé");
            if (f != INVALID_HANDLE_VALUE) FindClose(f);
        } else {
            if (h != INVALID_HANDLE_VALUE) CloseHandle(h);
            fprintf(stderr,
                    "note: vrai point de reparse cloud impossible sous cet hôte "
                    "(Wine erreur %lu) ; cas à vérifier sur Windows natif\n",
                    (unsigned long)GetLastError());
            /* Échec attendu sous Wine. Sur Windows natif, un refus (droits,
             * volume) laisse le cas à une vérification manuelle. */
        }
    }

    /* UTF-8 invalide : la conversion échoue, la migration échoue, pas de drapeau. */
    {
        char bad_old[400], bad_new[400], bad_flag[440];
        int migrated = 0;
        int n = snprintf(bad_old, sizeof(bad_old), "%s/utf8-invalide-", root);
        expect(n > 0 && n + 2 < (int)sizeof(bad_old), "chemin UTF-8 invalide");
        bad_old[n] = (char)0xFF;
        bad_old[n + 1] = 0;
        snprintf(bad_new, sizeof(bad_new), "%s/utf8-invalide-dest", root);
        snprintf(bad_flag, sizeof(bad_flag), "%s/blocfugere-migre", bad_new);
        expect(bf_fopen_utf8(bad_old, "r") == NULL, "fopen UTF-8 invalide refusé");
        expect(bf_save_migrate_dir(bad_old, bad_new) != 0, "migration UTF-8 invalide : échec");
        if (bf_save_migrate_dir(bad_old, bad_new) == 0) migrated = 1;
        expect(!migrated, "UTF-8 invalide : drapeau migré non posé");
        expect(!path_present_nofollow(bad_flag), "UTF-8 invalide : fichier drapeau absent");
        expect(!path_present_nofollow(bad_new), "UTF-8 invalide : destination non créée");
        expect(bf_save_migrate_file(bad_old, bad_new) != 0, "fichier UTF-8 invalide : échec");
    }
#endif

    /* Arborescence profonde : la migration ne doit pas déborder la pile. */
    {
        char deep_old[BF_FS_UTF8_PATH], deep_new[BF_FS_UTF8_PATH];
        char cursor[BF_FS_UTF8_PATH], leaf_src[BF_FS_UTF8_PATH], leaf_dst[BF_FS_UTF8_PATH];
        int depth;
        snprintf(deep_old, sizeof(deep_old), "%s/profond-ancien", root);
        snprintf(deep_new, sizeof(deep_new), "%s/profond-nouveau", root);
        expect(make_dir(deep_old), "racine profonde");
        memcpy(cursor, deep_old, strlen(deep_old) + 1);
        for (depth = 0; depth < 200; depth++) {
            char next[BF_FS_UTF8_PATH];
            int n = snprintf(next, sizeof(next), "%s/n", cursor);
            expect(n > 0 && n < (int)sizeof(next), "segment profond");
            expect(make_dir(next), "création niveau profond");
            memcpy(cursor, next, strlen(next) + 1);
        }
        expect(snprintf(leaf_src, sizeof(leaf_src), "%s/scores.txt", cursor) < (int)sizeof(leaf_src),
               "chemin feuille source");
        write_text(leaf_src, "profond\n");
        expect(bf_save_migrate_dir(deep_old, deep_new) == 0, "migration 200 niveaux");
        memcpy(cursor, deep_new, strlen(deep_new) + 1);
        for (depth = 0; depth < 200; depth++) {
            char next[BF_FS_UTF8_PATH];
            expect(snprintf(next, sizeof(next), "%s/n", cursor) < (int)sizeof(next),
                   "segment destination profonde");
            memcpy(cursor, next, strlen(next) + 1);
        }
        expect(snprintf(leaf_dst, sizeof(leaf_dst), "%s/scores.txt", cursor) < (int)sizeof(leaf_dst),
               "chemin feuille destination");
        expect(read_text(leaf_dst, buf, (int)sizeof(buf)) && strcmp(buf, "profond\n") == 0,
               "fichier au fond de l'arbre profond");
    }

    if (fails) {
        fprintf(stderr, "%d échec(s)\n", fails);
        return 1;
    }
    printf("OK migration sauvegardes\n");
    return 0;
}
