/* Vérifie que les assets à côté de l'exe restent lisibles dans un dossier accentué. */
#include "paths_win.h"
#include "wav_pcm.h"
#include "bf_fs_utf8.h"

#include <stdio.h>
#include <string.h>

static int fails;

static void expect(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "fail: %s\n", msg);
        fails++;
    }
}

int main(void) {
    char dir[BF_WIN_PATH], font[BF_WIN_PATH], wav[BF_WIN_PATH], ttf_alt[BF_WIN_PATH];
    FILE *f;
    BfWavPcm pcm;
    unsigned char mag[4];

    expect(bf_win_exe_dir(dir, (int)sizeof(dir)), "dossier exe");
    expect(strstr(dir, "Hélène") != NULL || strstr(dir, "Lukasz") != NULL
           || strstr(dir, "Łukasz") != NULL,
           "dossier exe accentué");
    expect(bf_win_join(font, (int)sizeof(font), dir, "fonts\\LiberationSans-Regular.ttf"),
           "chemin police");
    if (!bf_win_file_exists(font)) {
        expect(bf_win_join(ttf_alt, (int)sizeof(ttf_alt), dir, "LiberationSans-Regular.ttf"),
               "chemin police racine");
        memcpy(font, ttf_alt, strlen(ttf_alt) + 1);
    }
    expect(bf_win_file_exists(font), "police présente à côté de l'exe");
    f = bf_fopen_utf8(font, "rb");
    expect(f != NULL, "ouverture police UTF-8");
    if (f) {
        expect(fread(mag, 1, 4, f) == 4, "lecture en-tête police");
        fclose(f);
    }

    expect(bf_win_join(wav, (int)sizeof(wav), dir, "assets\\audio\\sfx\\blocs\\verrouillage_bloc.wav"),
           "chemin wav");
    expect(bf_win_file_exists(wav), "wav présent à côté de l'exe");
    expect(bf_wav_load(wav, &pcm) == 1, "décodage wav depuis dossier accentué");
    if (pcm.samples) bf_wav_free(&pcm);

    /* Même recherche que voice_win.c : voices/<nom> à côté de l'exe. */
    expect(bf_win_join(wav, (int)sizeof(wav), dir, "voices\\helene_intro_0.mp3"),
           "chemin voix");
    expect(bf_win_file_exists(wav), "voix présente dans le dossier accentué");
    f = bf_fopen_utf8(wav, "rb");
    expect(f != NULL, "ouverture voix UTF-8 depuis dossier accentué");
    if (f) {
        unsigned char head[3];
        expect(fread(head, 1, 3, f) == 3, "lecture en-tête voix");
        expect((head[0] == 'I' && head[1] == 'D' && head[2] == '3')
               || (head[0] == 0xFF && (head[1] & 0xE0) == 0xE0),
               "en-tête MP3 de la voix");
        fclose(f);
    }

    if (fails) {
        fprintf(stderr, "%d échec(s) assets unicode\n", fails);
        return 1;
    }
    printf("OK assets unicode\n");
    return 0;
}
