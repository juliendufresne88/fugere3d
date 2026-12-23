/* Charge le cœur par la bibliothèque partagée (pas en recompilant les .c)
 * et vérifie le contrat d'intro : OK / JOUER entre, Échap / PASSER sort vers la partie.
 * Lancer avec : make -C core test-shared
 */
#include "blocfugeur.h"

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
    BfGame *g;
    BfView v;
    BfHit hits[64];
    BfIntroChrome chrome;
    int n, i, saw_skip;

    expect(bf_build_id() && strcmp(bf_build_id(), "bloc-fugeur-3d-nes") == 0, "build id");

    g = bf_game_create(1);
    expect(g != 0, "create");
    if (!g) return 1;
    bf_view(g, &v);
    expect(v.phase == BF_PHASE_TITLE, "starts on title");

    bf_game_tick(g, BF_KEY_OK, 16);
    bf_view(g, &v);
    expect(v.phase == BF_PHASE_INTRO, "OK starts intro");
    expect(v.intro_character != 0, "intro character");
    expect(v.speech_text && v.speech_text[0] != '\0', "intro line text");
    expect(bf_intro_lines(v.intro_character) > 0, "intro line count");
    expect(bf_speech_line(v.intro_character, BF_SPEECH_INTRO, 0) != 0, "intro line from core");

    bf_intro_chrome(1280.0f, 720.0f, &chrome);
    expect(chrome.skip.w > 1.0f && chrome.skip.h > 1.0f, "skip rectangle");
    saw_skip = 0;
    n = bf_ui_hits(g, 1280.0f, 720.0f, hits, 64);
    for (i = 0; i < n; i++) {
        if (hits[i].id == BF_HIT_SKIP) saw_skip = 1;
    }
    expect(saw_skip, "skip hit while intro is up");

    bf_game_tick(g, 0, 16);
    bf_game_tick(g, BF_KEY_BACK, 16);
    bf_view(g, &v);
    expect(v.phase == BF_PHASE_PLAY, "BACK skips intro into play");
    bf_game_destroy(g);

    g = bf_game_create(2);
    expect(g != 0, "second create");
    if (!g) return 1;
    bf_game_click(g, BF_HIT_START);
    bf_view(g, &v);
    expect(v.phase == BF_PHASE_INTRO, "START click starts intro");
    bf_game_click(g, BF_HIT_SKIP);
    bf_view(g, &v);
    expect(v.phase == BF_PHASE_PLAY, "SKIP click leaves intro");
    bf_game_destroy(g);

    if (fails) {
        fprintf(stderr, "%d failure(s)\n", fails);
        return 1;
    }
    printf("test_shared: intro via shared library ok\n");
    return 0;
}
