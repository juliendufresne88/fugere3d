/* Garde PlaySoundW : 256 wchar_t, zéro final compris, donc 255 utiles.
 * 255 passe tel quel. 256 et 257 : repli court, sinon lecture mémoire.
 * Jamais de troncature. */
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

/* Construit cwd\\aaa….wav dont la longueur wide vaut exactement want. */
static int path_with_wide_len(const char *cwd, int want, char *out, int cap) {
    wchar_t wcwd[BF_WIN_PATH], wout[BF_WIN_PATH];
    char name[BF_WIN_PATH];
    int cwd_len, pad, i;
    if (!bf_win_utf8_to_wide(cwd, wcwd, BF_WIN_PATH)) return 0;
    cwd_len = (int)wcslen(wcwd);
    pad = want - cwd_len - 1 - 4;
    if (pad < 1 || pad + 5 > (int)sizeof(name)) return 0;
    for (i = 0; i < pad; i++) name[i] = 'a';
    memcpy(name + pad, ".wav", 5);
    if (!bf_win_join(out, cap, cwd, name)) return 0;
    if (!bf_win_utf8_to_wide(out, wout, BF_WIN_PATH)) return 0;
    return (int)wcslen(wout) == want;
}

static void check_fallback(const char *wav, int want_len, const char *label) {
    wchar_t resolved[BF_WIN_PATH], full[BF_WIN_PATH];
    int how;
    char msg[120];

    expect(write_tiny_wav(wav), label);
    expect(bf_win_utf8_to_wide(wav, full, BF_WIN_PATH), "conversion borne");
    snprintf(msg, sizeof(msg), "%s : longueur wide %d", label, want_len);
    expect((int)wcslen(full) == want_len, msg);

    how = bf_win_playsound_resolve(wav, resolved, BF_WIN_PATH);
    snprintf(msg, sizeof(msg), "%s : repli court ou mémoire", label);
    expect(how == 1 || how == 2, msg);
    if (how == 1) {
        snprintf(msg, sizeof(msg), "%s : chemin court <= %d utiles",
                 label, BF_WIN_PLAYSOUND_MAX);
        expect(wcslen(resolved) <= (size_t)BF_WIN_PLAYSOUND_MAX, msg);
        snprintf(msg, sizeof(msg), "%s : pas le chemin trop long", label);
        expect(wcscmp(resolved, full) != 0, msg);
        expect(GetFileAttributesW(resolved) != INVALID_FILE_ATTRIBUTES,
               "chemin court pointe encore vers le fichier");
    }
    if (how == 2) {
        FILE *f = bf_fopen_utf8(wav, "rb");
        snprintf(msg, sizeof(msg), "%s : wav encore ouvrable pour la mémoire", label);
        expect(f != NULL, msg);
        if (f) fclose(f);
    }
}

int main(void) {
    wchar_t wcwd[BF_WIN_PATH], resolved[BF_WIN_PATH], full[BF_WIN_PATH];
    char cwd[BF_WIN_PATH], wav255[BF_WIN_PATH], wav256[BF_WIN_PATH], wav257[BF_WIN_PATH];
    int how, n;
    DWORD cwd_n;

    cwd_n = GetCurrentDirectoryW((DWORD)BF_WIN_PATH, wcwd);
    expect(cwd_n > 0 && cwd_n < (DWORD)BF_WIN_PATH, "dossier courant");
    n = WideCharToMultiByte(CP_UTF8, 0, wcwd, -1, cwd, BF_WIN_PATH, NULL, NULL);
    expect(n > 0, "dossier courant UTF-8");

    expect(BF_WIN_PLAYSOUND_BUF == 256, "tampon PlaySoundW de 256");
    expect(BF_WIN_PLAYSOUND_MAX == BF_WIN_PLAYSOUND_BUF - 1, "255 caractères utiles");

    expect(path_with_wide_len(cwd, BF_WIN_PLAYSOUND_MAX, wav255, (int)sizeof(wav255)),
           "chemin de 255 caractères utiles");
    expect(write_tiny_wav(wav255), "écriture wav 255");
    expect(bf_win_utf8_to_wide(wav255, full, BF_WIN_PATH), "conversion 255");
    expect(wcslen(full) == (size_t)BF_WIN_PLAYSOUND_MAX, "borne 255 exacte");
    how = bf_win_playsound_resolve(wav255, resolved, BF_WIN_PATH);
    expect(how == 1, "255 : PlaySound direct");
    expect(wcslen(resolved) == (size_t)BF_WIN_PLAYSOUND_MAX, "255 : longueur inchangée");
    expect(wcscmp(resolved, full) == 0, "255 : passe tel quel");

    expect(path_with_wide_len(cwd, BF_WIN_PLAYSOUND_BUF, wav256, (int)sizeof(wav256)),
           "chemin de 256 caractères");
    check_fallback(wav256, BF_WIN_PLAYSOUND_BUF, "256");

    expect(path_with_wide_len(cwd, BF_WIN_PLAYSOUND_BUF + 1, wav257, (int)sizeof(wav257)),
           "chemin de 257 caractères");
    check_fallback(wav257, BF_WIN_PLAYSOUND_BUF + 1, "257");

    if (fails) {
        fprintf(stderr, "%d échec(s) playsound chemin\n", fails);
        return 1;
    }
    printf("OK playsound chemin (bornes 255, 256, 257)\n");
    return 0;
}
