/* Vérifie le secret : 5 clics sur VOIX ou MUSIQUE, série cassée sinon. */
#include "secret.h"
#include "blocfugeur.h"

#include <stdio.h>

static int g_fail;

static void check(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "ECHEC: %s\n", msg);
        g_fail++;
    }
}

int main(void) {
    BfLinuxSecret s;
    int i;
    bf_secret_reset(&s);
    for (i = 0; i < 4; i++)
        check(bf_secret_click(&s, BF_HIT_VOICE, 1.0 + i * 0.2, 1, 1) == 0, "voix avant le 5e");
    check(bf_secret_click(&s, BF_HIT_VOICE, 1.8, 0, 1) == 1, "5e clic VOIX");
    check(s.voice_before == 1, "voix restaurable");

    bf_secret_reset(&s);
    for (i = 0; i < 4; i++)
        check(bf_secret_click(&s, BF_HIT_MUSIC, 2.0 + i * 0.2, 1, 1) == 0, "musique avant le 5e");
    check(bf_secret_click(&s, BF_HIT_MUSIC, 2.8, 1, 0) == 1, "5e clic MUSIQUE");

    bf_secret_reset(&s);
    bf_secret_click(&s, BF_HIT_VOICE, 3.0, 1, 1);
    bf_secret_click(&s, BF_HIT_MUSIC, 3.1, 1, 1);
    check(s.count == 1, "changer d'icône recommence la série");

    bf_secret_reset(&s);
    bf_secret_click(&s, BF_HIT_VOICE, 4.0, 1, 1);
    check(bf_secret_click(&s, BF_HIT_VOICE, 5.0, 1, 1) == 0, "délai trop long");
    check(s.count == 1, "nouvelle série après délai");

    if (g_fail) {
        fprintf(stderr, "%d echec(s)\n", g_fail);
        return 1;
    }
    printf("secret: ok\n");
    return 0;
}
