/* Test hôte du décodeur WAV PCM (Linux / macOS). */
#include "../windows/src/wav_pcm.h"

#include <stdio.h>
#include <string.h>

static int fails;

static void check(int cond, const char *msg) {
    if (cond) printf("  OK     %s\n", msg);
    else {
        printf("  ÉCHEC  %s\n", msg);
        fails++;
    }
}

int main(void) {
    BfWavPcm w;
    int ok;
    printf("=== wav_pcm ===\n");
    ok = bf_wav_load("assets/audio/sfx/blocs/verrouillage_bloc.wav", &w);
    check(ok == 1, "verrouillage_bloc.wav décodé");
    if (ok) {
        check(w.channels == 2, "stéréo");
        check(w.rate == 44100, "44,1 kHz");
        check(w.frames > 1000, "durée non vide");
        check(w.samples != NULL, "échantillons présents");
        bf_wav_free(&w);
    }
    ok = bf_wav_load("assets/audio/sfx/commun/menu_clic.wav", &w);
    check(ok == 1, "menu_clic.wav décodé");
    if (ok) bf_wav_free(&w);
    ok = bf_wav_load("assets/audio/sfx/manquant.wav", &w);
    check(ok == 0, "fichier absent : échec propre");
    printf("RÉSULTAT wav_pcm : %s\n", fails ? "ÉCHEC" : "OK");
    return fails ? 1 : 0;
}
