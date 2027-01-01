/* Garde PlaySoundW : un chemin de plus de 256 caractères ne doit jamais
 * être tronqué. Repli : chemin court, sinon lecture mémoire journalisée. */
#include "paths_win.h"
#include "bf_fs_utf8.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdio.h>
#include <string.h>
#include <wchar.h>

static int fails;

static void expect(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "fail: %s\n", msg);
        fails++;
    }
}

static int write_tiny_wav(const char *utf8) {
    FILE *f = bf_fopen_utf8(utf8, "wb");
    /* En-tête WAV PCM minimal, 8 échantillons silence. */
    unsigned char hdr[44] = {
        'R','I','F','F', 36,0,0,0, 'W','A','V','E',
        'f','m','t',' ', 16,0,0,0, 1,0, 1,0,
        0x40,0x1f,0,0, 0x80,0x3e,0,0, 2,0, 16,0,
        'd','a','t','a', 0,0,0,0
    };
    if (!f) return 0;
    if (fwrite(hdr, 1, 44, f) != 44) {
        fclose(f);
        return 0;
    }
    fclose(f);
    return 1;
}

static int mkdir_utf8(const char *utf8) {
    wchar_t w[BF_WIN_PATH];
    if (!bf_win_utf8_to_wide(utf8, w, BF_WIN_PATH)) return 0;
    if (CreateDirectoryW(w, NULL)) return 1;
    return GetLastError() == ERROR_ALREADY_EXISTS;
}

int main(void) {
    wchar_t wcwd[BF_WIN_PATH];
    char cwd[BF_WIN_PATH], dir[BF_WIN_PATH], wav[BF_WIN_PATH], shortwav[BF_WIN_PATH];
    wchar_t resolved[BF_WIN_PATH];
    int how, i, n;
    DWORD cwd_n;

    cwd_n = GetCurrentDirectoryW((DWORD)BF_WIN_PATH, wcwd);
    expect(cwd_n > 0 && cwd_n < (DWORD)BF_WIN_PATH, "dossier courant");
    n = WideCharToMultiByte(CP_UTF8, 0, wcwd, -1, cwd, BF_WIN_PATH, NULL, NULL);
    expect(n > 0, "dossier courant UTF-8");

    expect(bf_win_join(shortwav, (int)sizeof(shortwav), cwd, "court.wav"), "chemin court");
    expect(write_tiny_wav(shortwav), "écriture wav court");
    how = bf_win_playsound_resolve(shortwav, resolved, BF_WIN_PATH);
    expect(how == 1, "chemin court : PlaySound direct");
    expect(wcslen(resolved) <= (size_t)BF_WIN_PLAYSOUND_MAX, "chemin court sous la limite");

    /* Construit un dossier dont le chemin dépasse 256 caractères. */
    memcpy(dir, cwd, strlen(cwd) + 1);
    for (i = 0; i < 12; i++) {
        char next[BF_WIN_PATH];
        expect(bf_win_join(next, (int)sizeof(next), dir, "segment-chemin-playsound"),
               "segment long");
        expect(mkdir_utf8(next), "création segment long");
        memcpy(dir, next, strlen(next) + 1);
    }
    expect(bf_win_join(wav, (int)sizeof(wav), dir, "note-longue.wav"), "chemin wav long");
    expect(strlen(wav) > 256, "chemin UTF-8 plus long que 256");
    expect(write_tiny_wav(wav), "écriture wav long");

    how = bf_win_playsound_resolve(wav, resolved, BF_WIN_PATH);
    expect(how == 1 || how == 2, "chemin long : repli, pas d'échec silencieux");
    if (how == 1) {
        expect(wcslen(resolved) <= (size_t)BF_WIN_PLAYSOUND_MAX,
               "chemin court de repli sous 256");
        /* Le repli court ne doit pas être une troncature du chemin d'origine. */
        expect(wcsstr(resolved, L"note-longue.wav") != NULL
               || GetFileAttributesW(resolved) != INVALID_FILE_ATTRIBUTES,
               "chemin court pointe encore vers le fichier");
    }
    if (how == 2) {
        /* Mémoire : resolved n'est pas utilisé. On vérifie que le fichier
         * d'origine reste ouvrable en entier, sans nom tronqué. */
        FILE *f = bf_fopen_utf8(wav, "rb");
        expect(f != NULL, "wav long encore ouvrable pour le repli mémoire");
        if (f) fclose(f);
    }

    /* Le nom tronqué à 256 ne doit pas être le résultat. */
    if (how == 1) {
        wchar_t full[BF_WIN_PATH];
        expect(bf_win_utf8_to_wide(wav, full, BF_WIN_PATH), "conversion chemin long");
        if (wcslen(full) > (size_t)BF_WIN_PLAYSOUND_MAX)
            expect(wcscmp(resolved, full) != 0, "PlaySound ne reçoit pas le chemin trop long");
    }

    if (fails) {
        fprintf(stderr, "%d échec(s) playsound chemin\n", fails);
        return 1;
    }
    printf("OK playsound chemin (repli %s)\n", how == 1 ? "court" : "memoire");
    return 0;
}
