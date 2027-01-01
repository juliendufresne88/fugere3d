/* Chemin de sauvegarde plus long que 1023 octets UTF-8, sans troncature. */
#include "save_path_win.h"
#include "bf_fs_utf8.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int fails;

static void expect(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "fail: %s\n", msg);
        fails++;
    }
}

int main(void) {
    wchar_t wcwd[BF_FS_UTF8_PATH];
    char *cwd, *dir, *opt;
    int n = 0;
    FILE *f;

    expect(GetCurrentDirectoryW(BF_FS_UTF8_PATH, wcwd) > 0, "dossier courant");
    cwd = bf_win_wide_to_utf8_alloc(wcwd);
    expect(cwd != NULL, "dossier courant UTF-8");
    dir = cwd ? bf_win_path_join_alloc(cwd, "Hélène Łukasz") : NULL;
    expect(dir != NULL, "segment accentué");
    if (dir) {
        wchar_t w[BF_FS_UTF8_PATH];
        expect(bf_win_utf8_to_wide(dir, w, BF_FS_UTF8_PATH)
               && (CreateDirectoryW(w, NULL) || GetLastError() == ERROR_ALREADY_EXISTS),
               "création dossier accentué");
    }
    while (dir && strlen(dir) <= 1023 && n < 80) {
        char *next = bf_win_path_join_alloc(dir, "segment-sauvegarde-long");
        wchar_t w[BF_FS_UTF8_PATH];
        free(dir);
        dir = next;
        expect(dir != NULL, "allongement du chemin");
        if (dir) {
            expect(bf_win_utf8_to_wide(dir, w, BF_FS_UTF8_PATH)
                   && (CreateDirectoryW(w, NULL) || GetLastError() == ERROR_ALREADY_EXISTS),
                   "création segment long");
        }
        n++;
    }
    expect(dir && strlen(dir) > 1023, "chemin UTF-8 plus long que 1023 octets");
    expect(dir && strstr(dir, "Hélène") != NULL, "chemin accentué conservé");
    opt = dir ? bf_win_path_join_alloc(dir, "options.txt") : NULL;
    expect(opt && strlen(opt) > 1023, "options.txt au-delà de 1023 octets");
    expect(opt && strstr(opt, "options.txt") != NULL, "suffixe options.txt intact");
    if (opt) {
        f = bf_fopen_utf8(opt, "wb");
        expect(f != NULL, "écriture options.txt sur chemin long");
        if (f) {
            fputs("ok\n", f);
            fclose(f);
        }
        f = bf_fopen_utf8(opt, "rb");
        expect(f != NULL, "relecture options.txt sur chemin long");
        if (f) fclose(f);
    }

    free(opt);
    free(dir);
    free(cwd);
    if (fails) {
        fprintf(stderr, "%d échec(s) chemin sauvegarde\n", fails);
        return 1;
    }
    printf("OK chemin sauvegarde long\n");
    return 0;
}
