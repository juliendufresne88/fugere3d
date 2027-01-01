/* Helpers fichiers UTF-8 : aller-retour, erreurs, renommage. */
#ifndef _WIN32
#define _DEFAULT_SOURCE
#endif
#include "bf_fs_utf8.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <wchar.h>
#include <direct.h>
#else
#include <sys/stat.h>
#include <unistd.h>
#endif

static int fails;

static void expect(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "fail: %s\n", msg);
        fails++;
    }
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
        int len = snprintf(out, (size_t)cap, "%sbf-fs-utf8-%lu-%u",
                           base, (unsigned long)GetCurrentProcessId(), i);
        if (len < 0 || len >= cap) return 0;
        if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, out, -1, wout, 640) <= 0)
            return 0;
        if (_wmkdir(wout) == 0) return 1;
    }
    return 0;
#else
    if (cap < 32) return 0;
    snprintf(out, (size_t)cap, "/tmp/bf-fs-utf8-XXXXXX");
    return mkdtemp(out) != NULL;
#endif
}

static int write_text(const char *path, const char *text) {
    FILE *f = bf_fopen_utf8(path, "wb");
    if (!f) return 0;
    fputs(text, f);
    return fclose(f) == 0;
}

static int read_text(const char *path, char *out, int cap) {
    FILE *f = bf_fopen_utf8(path, "rb");
    size_t n;
    if (!f) return 0;
    n = fread(out, 1, (size_t)cap - 1, f);
    out[n] = 0;
    fclose(f);
    return 1;
}

int main(void) {
    char root[400];
    char acc_dir[480], src[520], dst[520], missing[520];
    char buf[64];
    char long_path[5000];

    if (!make_unique_root(root, (int)sizeof(root))) {
        fprintf(stderr, "fail: dossier temporaire unique\n");
        return 1;
    }

    snprintf(acc_dir, sizeof(acc_dir), "%s/Hélène Łukasz", root);
#ifdef _WIN32
    {
        wchar_t wdir[640];
        expect(MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, acc_dir, -1, wdir, 640) > 0
               && CreateDirectoryW(wdir, NULL),
               "dossier accentué");
    }
#else
    expect(mkdir(acc_dir, 0755) == 0, "dossier accentué");
#endif
    snprintf(src, sizeof(src), "%s/scores.txt", acc_dir);
    snprintf(dst, sizeof(dst), "%s/scores-renomme.txt", acc_dir);
    expect(write_text(src, "best 3\n"), "écriture UTF-8 accentuée");
    expect(read_text(src, buf, (int)sizeof(buf)) && strcmp(buf, "best 3\n") == 0,
           "relecture UTF-8 accentuée");
    expect(bf_rename_utf8(src, dst) == 0, "renommage UTF-8");
    expect(read_text(dst, buf, (int)sizeof(buf)) && strcmp(buf, "best 3\n") == 0,
           "contenu après renommage");
    expect(bf_fopen_utf8(src, "rb") == NULL, "source absente après renommage");

    expect(bf_fopen_utf8(NULL, "rb") == NULL, "chemin NULL refusé");
    expect(bf_fopen_utf8(dst, NULL) == NULL, "mode NULL refusé");
    expect(bf_fopen_utf8(dst, "") == NULL, "mode vide refusé");
    expect(bf_fopen_utf8(dst, "mode-invalide-trop-long") == NULL, "mode invalide refusé");

    snprintf(missing, sizeof(missing), "%s/absent.txt", acc_dir);
    expect(bf_rename_utf8(missing, dst) != 0, "renommage d'un fichier absent : échec");
    expect(read_text(dst, buf, (int)sizeof(buf)) && strcmp(buf, "best 3\n") == 0,
           "destination intacte après échec de renommage");
    expect(bf_rename_utf8(NULL, dst) != 0, "renommage source NULL");
    expect(bf_rename_utf8(dst, NULL) != 0, "renommage destination NULL");

    memset(long_path, 'a', sizeof(long_path) - 1);
    long_path[sizeof(long_path) - 1] = 0;
    expect(bf_fopen_utf8(long_path, "rb") == NULL, "chemin trop long : tampon trop petit");
    expect(bf_rename_utf8(long_path, dst) != 0, "renommage chemin trop long : échec");

#ifdef _WIN32
    {
        char bad[8];
        wchar_t w[8];
        wchar_t wok[64];
        bad[0] = (char)0xFF;
        bad[1] = 0;
        expect(bf_fopen_utf8(bad, "rb") == NULL, "UTF-8 invalide : fopen refusé");
        expect(bf_rename_utf8(bad, dst) != 0, "UTF-8 invalide : rename refusé");
        expect(bf_win_utf8_to_wide(bad, wok, 64) == 0, "UTF-8 invalide : conversion refusée");
        expect(bf_win_utf8_to_wide("Hélène", w, 2) == 0, "tampon trop petit : conversion refusée");
        expect(bf_win_utf8_to_wide("Hélène Łukasz", wok, 64) == 1, "conversion profil accentué");
        expect(bf_win_utf8_to_wide(NULL, wok, 64) == 0, "conversion chemin NULL");
        expect(bf_win_utf8_to_wide("ok", NULL, 64) == 0, "conversion sortie NULL");
        expect(bf_win_utf8_to_wide("ok", wok, 1) == 0, "conversion capacité 1");
    }

    /* « . » et « .. » : Windows ne les résout pas derrière \\?\. */
    {
        wchar_t w[BF_FS_UTF8_PATH];
        char longdot[BF_FS_UTF8_PATH];
        int i, n;
        expect(bf_win_utf8_to_wide("C:\\Bloc\\jeu\\.\\scores.txt", w, BF_FS_UTF8_PATH), "conversion point");
        expect(wcsstr(w, L"\\.") == NULL && wcsstr(w, L"\\..") == NULL, "point retiré");
        expect(wcsstr(w, L"C:\\Bloc\\jeu\\scores.txt") != NULL, "point : chemin conservé");

        expect(bf_win_utf8_to_wide("C:\\Bloc\\jeu\\..\\scores.txt", w, BF_FS_UTF8_PATH), "conversion deux-points");
        expect(wcsstr(w, L"\\..") == NULL, "deux-points retirés");
        expect(wcsstr(w, L"C:\\Bloc\\scores.txt") != NULL, "deux-points : un niveau");

        expect(bf_win_utf8_to_wide("C:\\Bloc\\a\\b\\..\\..\\scores.txt", w, BF_FS_UTF8_PATH),
               "conversion plusieurs deux-points");
        expect(wcsstr(w, L"C:\\Bloc\\scores.txt") != NULL, "plusieurs deux-points");

        expect(bf_win_utf8_to_wide("C:\\..\\..\\Windows", w, BF_FS_UTF8_PATH), "conversion racine");
        expect(wcsstr(w, L"\\..") == NULL, "racine : pas de remontée");
        expect(wcsncmp(w[0] == L'\\' && w[1] == L'\\' && w[2] == L'?' ? w + 4 : w, L"C:\\Windows", 10) == 0
               || wcsstr(w, L"C:\\Windows") != NULL,
               "racine lecteur conservée");

        expect(bf_win_utf8_to_wide("\\\\serveur\\partage\\a\\..\\b", w, BF_FS_UTF8_PATH), "conversion UNC");
        expect(wcsstr(w, L"\\..") == NULL, "UNC : deux-points retirés");
        expect(wcsstr(w, L"serveur\\partage\\b") != NULL, "UNC : partage conservé");
        expect(wcsstr(w, L"serveur\\b") == NULL, "UNC : partage non sauté");

        expect(bf_win_utf8_to_wide("\\\\serveur\\partage\\..\\..\\x", w, BF_FS_UTF8_PATH),
               "conversion UNC racine");
        expect(wcsstr(w, L"serveur\\partage") != NULL, "UNC : racine de partage conservée");
        expect(wcsstr(w, L"\\x") != NULL, "UNC : segment après racine");

        n = snprintf(longdot, sizeof(longdot), "%s", root);
        expect(n > 0, "racine chemin long point");
        for (i = 0; i < 12; i++) {
            char piece[40];
            snprintf(piece, sizeof(piece), "\\dotseg-%02d-xxxxxxxx", i);
            n = (int)strlen(longdot);
            expect(n + (int)strlen(piece) < (int)sizeof(longdot), "assemblage long point");
            memcpy(longdot + n, piece, strlen(piece) + 1);
        }
        n = (int)strlen(longdot);
        expect(n > 260, "chemin point dépasse 260");
        snprintf(longdot + n, sizeof(longdot) - (size_t)n, "\\.");
        expect(bf_win_utf8_to_wide(longdot, w, BF_FS_UTF8_PATH), "conversion long avec point");
        expect(wcsstr(w, L"\\.") == NULL, "chemin long : point retiré");
        longdot[n] = 0;
        snprintf(longdot + n, sizeof(longdot) - (size_t)n, "\\..\\dotseg-11-xxxxxxxx");
        expect(bf_win_utf8_to_wide(longdot, w, BF_FS_UTF8_PATH), "conversion long avec deux-points");
        expect(wcsstr(w, L"\\..") == NULL, "chemin long : deux-points retirés");
    }

    /* Chemin plus long que MAX_PATH : ouvert grâce au préfixe \\?\ sous Windows natif. */
    {
        char deep[BF_FS_UTF8_PATH];
        char piece[32];
        wchar_t wdeep[BF_FS_UTF8_PATH];
        int i;
        int n = snprintf(deep, sizeof(deep), "%s", root);
        expect(n > 0 && n < (int)sizeof(deep), "racine chemin long");
        for (i = 0; i < 12; i++) {
            snprintf(piece, sizeof(piece), "\\segment-long-%02d-xxxx", i);
            n = (int)strlen(deep);
            expect(n + (int)strlen(piece) < (int)sizeof(deep), "assemblage chemin long");
            memcpy(deep + n, piece, strlen(piece) + 1);
            expect(bf_win_utf8_to_wide(deep, wdeep, BF_FS_UTF8_PATH), "conversion segment long");
            if (!CreateDirectoryW(wdeep, NULL) && GetLastError() != ERROR_ALREADY_EXISTS) {
                expect(0, "création dossier chemin long");
                break;
            }
        }
        n = (int)strlen(deep);
        expect(n > MAX_PATH, "chemin assemblé dépasse MAX_PATH");
        snprintf(deep + n, sizeof(deep) - (size_t)n, "\\fichier.txt");
        expect(write_text(deep, "long\n"), "écriture chemin long");
        expect(read_text(deep, buf, (int)sizeof(buf)) && strcmp(buf, "long\n") == 0,
               "relecture chemin long");
    }
#endif

    if (fails) {
        fprintf(stderr, "%d échec(s)\n", fails);
        return 1;
    }
    printf("OK fs utf8\n");
    return 0;
}
