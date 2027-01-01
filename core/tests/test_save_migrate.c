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
#include <wchar.h>
#else
#include <unistd.h>
#endif

extern void (*bf_save_migrate_test_before_rename)(const char *tmp_path, const char *new_path);
extern int bf_save_migrate_test_fail_list;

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

static unsigned long checksum_file(const char *path) {
    FILE *f = fopen(path, "rb");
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

    if (fails) {
        fprintf(stderr, "%d échec(s)\n", fails);
        return 1;
    }
    printf("OK migration sauvegardes\n");
    return 0;
}
