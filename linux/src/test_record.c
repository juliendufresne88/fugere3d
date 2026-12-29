/* Record de départ Linux : capture à l'entrée en PLAY, puis
   bat = (recordDepart > 0 && score > recordDepart).
   view.best = max(record, score), donc score > view.best reste toujours 0. */
#include "creatif_linux.h"
#include "blocfugeur.h"
#include "bf_creatif.h"

#include <stdio.h>
#include <string.h>

static int g_fail;

static void check(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "ECHEC: %s\n", msg);
        g_fail++;
    }
}

static void monter_score(BfGame *g, int cible) {
    BfView v;
    int garde = 0;
    while (garde++ < 80) {
        int x;
        bf_view(g, &v);
        if (v.score > cible || v.phase != BF_PHASE_PLAY) return;
        for (x = 0; x < BF_COLS; x++) bf_debug_set_cell(g, x, 0, BF_PIECE_BARRE);
        bf_debug_resolve(g);
        bf_debug_frames(g, 2, 0);
        bf_linux_creatif_tick(g, 0.016f, BF_PHASE_PLAY);
        while (bf_poll_event(g))
            bf_linux_creatif_event(g, bf_event_type(g));
    }
}

int main(void) {
    BfGame *g;
    BfScores s;
    BfView v;
    int depart, bat, vieux;
    const char *titre, *sous;

    check((0 > 0 && 10 > 0) == 0, "record 0 : pas de nouveau record");
    check((200 > 0 && 200 > 200) == 0, "egalite : pas battu");
    check((200 > 0 && 240 > 200) == 1, "score au-dessus du depart");

    g = bf_game_create(7);
    check(g != 0, "partie");
    if (!g) return 1;

    bf_linux_creatif_start("/tmp/bf-linux-record-test");
    bf_scores_clear(&s);
    bf_scores_add(&s, 200);
    bf_game_apply_scores(g, &s);
    bf_debug_begin_play(g);
    bf_linux_creatif_tick(g, 0.016f, BF_PHASE_PLAY);
    bf_view(g, &v);
    depart = bf_linux_creatif_record_depart();
    check(v.best == 200, "best de vue au depart");
    check(depart == 200, "record de depart capture");
    check(bf_linux_creatif_record_battu(v.score) == 0, "score 0 ne bat pas 200");

    monter_score(g, 200);
    bf_view(g, &v);
    vieux = (v.best > 0 && v.score > v.best) ? 1 : 0;
    bat = bf_linux_creatif_record_battu(v.score);
    check(v.score > 200, "score a depasse le record de depart");
    check(v.best == v.score, "view.best suit le score");
    check(vieux == 0, "score > view.best vaut toujours 0");
    check(bat == 1, "record battu via le depart");
    titre = bf_over_titre(v.score, v.level, v.lines, v.best, bat);
    sous = bf_over_sous_titre(v.score, v.level, v.lines, bat);
    check(titre && strstr(titre, "Record de la shop") != 0, "titre de record");
    check(sous && strstr(sous, "Owen va le noter") != 0, "sous-titre de record");

    bf_linux_creatif_stop();
    bf_game_destroy(g);

    if (g_fail) {
        fprintf(stderr, "%d echec(s)\n", g_fail);
        return 1;
    }
    printf("record: ok\n");
    return 0;
}
