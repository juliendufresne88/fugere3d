/* Migration des sauvegardes : copie, pas d'écrasement, source conservée. */
#include "bf_save_migrate.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#ifdef _WIN32
#include <direct.h>
#else
#include <unistd.h>
#endif

static int fails;

static void expect(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "fail: %s\n", msg);
        fails++;
    }
}

static int make_dir(const char *path) {
#ifdef _WIN32
    return _mkdir(path) == 0;
#else
    return mkdir(path, 0755) == 0;
#endif
}

static void write_text(const char *path, const char *text) {
    FILE *f = fopen(path, "wb");
    if (!f) {
        fprintf(stderr, "fail: cannot write %s\n", path);
        fails++;
        return;
    }
    fputs(text, f);
    fclose(f);
}

static int read_text(const char *path, char *out, int cap) {
    FILE *f = fopen(path, "rb");
    size_t n;
    if (!f) return 0;
    n = fread(out, 1, (size_t)cap - 1, f);
    out[n] = 0;
    fclose(f);
    return 1;
}

static int file_exists(const char *path) {
    struct stat st;
    return stat(path, &st) == 0;
}

int main(void) {
    char root[64];
    char old_dir[320], new_dir[320], nested_old[384], nested_new[384];
    char old_scores[384], new_scores[384], old_chantier[384], new_chantier[384];
    char old_opt[384], new_opt[384], keep[420];
    char buf[128];

    snprintf(root, sizeof(root), "bf-save-migrate-tmp");
    make_dir(root);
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

    expect(bf_save_migrate_dir(old_dir, new_dir) == 1, "copie initiale");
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
    expect(bf_save_migrate_dir(old_dir, new_dir) == 1, "seconde passe");
    expect(read_text(new_scores, buf, (int)sizeof(buf)) && strcmp(buf, "best 9999\n") == 0,
           "donnée neuve non écrasée");
    expect(file_exists(old_scores), "ancienne source toujours là");

    expect(bf_save_migrate_file(old_opt, new_opt) == 1, "fichier déjà présent");
    expect(read_text(new_opt, buf, (int)sizeof(buf)) && strcmp(buf, "volume 8\n") == 0, "options intactes");

    expect(bf_save_migrate_dir("bf-save-migrate-absent-dir", new_dir) == 1, "source absente");

    if (fails) {
        fprintf(stderr, "%d échec(s)\n", fails);
        return 1;
    }
    printf("OK migration sauvegardes\n");
    return 0;
}
