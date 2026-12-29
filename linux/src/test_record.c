/* Record de départ Linux : capture à l'entrée en PLAY, puis
   bat = (recordDepart > 0 && score > recordDepart).
   view.best = max(record, score), donc score > view.best reste toujours 0.
   Les titres viennent de bf_over_titre / bf_over_sous_titre : on vérifie
   l'appartenance aux jeux record battu / non battu, sans phrase figée. */
#include "creatif_linux.h"
#include "blocfugeur.h"
#include "bf_creatif.h"

#include <stdio.h>
#include <string.h>

static int g_fail;
static int g_titre_emis;
static int g_sous_emis;

/* Compte les chaînes de fin demandées pendant le dessin HUD + overlay.
   Lié avec -Wl,--wrap=bf_over_titre et -Wl,--wrap=bf_over_sous_titre. */
const char *__real_bf_over_titre(int score, int level, int lines, int best, int record_battu);
const char *__real_bf_over_sous_titre(int score, int level, int lines, int record_battu);

const char *__wrap_bf_over_titre(int score, int level, int lines, int best, int record_battu) {
    g_titre_emis++;
    return __real_bf_over_titre(score, level, lines, best, record_battu);
}

const char *__wrap_bf_over_sous_titre(int score, int level, int lines, int record_battu) {
    g_sous_emis++;
    return __real_bf_over_sous_titre(score, level, lines, record_battu);
}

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

static int dans_pool_titre(const char *s, int record_battu) {
    int score, level, lines, best;
    if (!s || !s[0]) return 0;
    for (score = 0; score <= 9000; score += 40) {
        for (level = 0; level <= 12; level += 2) {
            for (lines = 0; lines <= 80; lines += 5) {
                best = record_battu ? 100 : (score + 400);
                if (strcmp(s, bf_over_titre(score, level, lines, best, record_battu)) == 0)
                    return 1;
            }
        }
    }
    return 0;
}

static int dans_pool_sous(const char *s, int record_battu) {
    int score, level, lines;
    if (!s || !s[0]) return 0;
    for (score = 0; score <= 9000; score += 40) {
        for (level = 0; level <= 12; level += 2) {
            for (lines = 0; lines <= 80; lines += 5) {
                if (strcmp(s, bf_over_sous_titre(score, level, lines, record_battu)) == 0)
                    return 1;
            }
        }
    }
    return 0;
}

static int nourrir(const char *code, double t0) {
    int i, hit = 0;
    for (i = 0; code[i]; i++)
        hit = bf_linux_creatif_letter((unsigned char)code[i], t0 + i * 80.0);
    return hit;
}

int main(void) {
    BfGame *g;
    BfScores s;
    BfView v;
    int depart, bat, vieux;
    const char *titre, *sous, *titre_api, *sous_api;
    const char *titre_sans, *sous_sans;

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

    titre_sans = bf_over_titre(v.score, v.level, v.lines, v.best, 0);
    sous_sans = bf_over_sous_titre(v.score, v.level, v.lines, 0);
    check(titre_sans && titre_sans[0], "titre sans record non vide");
    check(sous_sans && sous_sans[0], "sous-titre sans record non vide");
    check(dans_pool_titre(titre_sans, 0), "titre sans record dans le jeu non battu");
    check(!dans_pool_titre(titre_sans, 1), "titre sans record hors du jeu battu");
    check(dans_pool_sous(sous_sans, 0), "sous-titre sans record dans le jeu non battu");
    check(!dans_pool_sous(sous_sans, 1), "sous-titre sans record hors du jeu battu");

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
    titre_api = bf_over_titre(v.score, v.level, v.lines, v.best, 1);
    sous_api = bf_over_sous_titre(v.score, v.level, v.lines, 1);
    titre_sans = bf_over_titre(v.score, v.level, v.lines, v.best, 0);
    sous_sans = bf_over_sous_titre(v.score, v.level, v.lines, 0);

    check(titre && titre[0], "titre record non vide");
    check(sous && sous[0], "sous-titre record non vide");
    check(titre_api && strcmp(titre, titre_api) == 0, "titre record = API record battu");
    check(sous_api && strcmp(sous, sous_api) == 0, "sous-titre record = API record battu");
    check(dans_pool_titre(titre, 1), "titre record dans le jeu battu");
    check(!dans_pool_titre(titre, 0), "titre record hors du jeu non battu");
    check(dans_pool_sous(sous, 1), "sous-titre record dans le jeu battu");
    check(!dans_pool_sous(sous, 0), "sous-titre record hors du jeu non battu");
    check(titre_sans && titre_sans[0] && strcmp(titre, titre_sans) != 0,
          "record battu et non battu : titres distincts");
    check(sous_sans && sous_sans[0] && strcmp(sous, sous_sans) != 0,
          "record battu et non battu : sous-titres distincts");
    check(dans_pool_titre(titre_sans, 0), "titre non battu reste dans son jeu");
    check(dans_pool_sous(sous_sans, 0), "sous-titre non battu reste dans son jeu");

    /* Record 200, score au-dessus, pause, reprise, fin : le titre de record reste. */
    {
        int depart_avant = bf_linux_creatif_record_depart();
        const char *titre_pause;
        check(depart_avant == 200, "record de depart encore 200 avant la pause");
        check(v.score > 200, "score au-dessus de 200 avant la pause");
        bf_game_tick(g, 0, 16);
        bf_game_tick(g, BF_KEY_PAUSE, 40);
        bf_view(g, &v);
        check(v.phase == BF_PHASE_PAUSE, "pause apres le record");
        bf_linux_creatif_tick(g, 0.016f, BF_PHASE_PAUSE);
        bf_game_tick(g, 0, 16);
        bf_game_tick(g, BF_KEY_PAUSE, 40);
        bf_view(g, &v);
        check(v.phase == BF_PHASE_PLAY, "reprise apres la pause");
        bf_linux_creatif_tick(g, 0.016f, BF_PHASE_PLAY);
        check(bf_linux_creatif_record_depart() == 200, "pause : record de depart inchange");
        check(bf_linux_creatif_record_battu(v.score) == 1, "pause : record toujours battu");
        titre_pause = bf_over_titre(v.score, v.level, v.lines, v.best,
                                    bf_linux_creatif_record_battu(v.score));
        check(dans_pool_titre(titre_pause, 1), "pause : titre de record conserve");
    }

    /* Écran de fin : même enchaînement que renderer_gl.c (HUD, puis overlay).
       Le titre et le sous-titre ne doivent être demandés qu'une fois. */
    {
        static BfHudVert hud[180000];
        int x, y, nv;
        for (y = 0; y < 20; y++) {
            for (x = 1; x < BF_COLS; x++)
                bf_debug_set_cell(g, x, y, BF_PIECE_TE);
        }
        bf_debug_force_active(g, BF_PIECE_CARRE, 0, 4, 8);
        bf_debug_frames(g, 1, 0);
        bf_debug_frames(g, 50, BF_KEY_HARD);
        bf_debug_frames(g, 80, 0);
        bf_view(g, &v);
        check(v.phase == BF_PHASE_OVER, "partie en fin pour le dessin HUD");
        g_titre_emis = 0;
        g_sous_emis = 0;
        nv = bf_hud_build(g, &v, 1280.0f, 720.0f, hud, 180000);
        nv = bf_linux_creatif_draw(&v, 1280.0f, 720.0f, hud, 180000, nv);
        check(nv > 0, "HUD de fin construit");
        if (g_titre_emis != 1)
            fprintf(stderr, "titre de fin emis %d fois\n", g_titre_emis);
        if (g_sous_emis != 1)
            fprintf(stderr, "sous-titre de fin emis %d fois\n", g_sous_emis);
        check(g_titre_emis == 1, "titre de fin dessine une seule fois");
        check(g_sous_emis == 1, "sous-titre de fin dessine une seule fois");
        check(bf_linux_creatif_record_depart() == 200, "fin apres pause : record de depart 200");
        check(dans_pool_titre(bf_over_titre(v.score, v.level, v.lines, v.best,
                                            bf_linux_creatif_record_battu(v.score)), 1),
              "fin apres pause : titre de record");
    }

    /* Toast de succès en fin de partie : en haut, pas sur la réplique d'Hélène. */
    {
        static BfHudVert hud[4096];
        int nv, i, bande = 0;
        float y_bande = -1.0f;
        bf_linux_creatif_event(g, BF_EVT_GAMEOVER);
        nv = bf_linux_creatif_draw(&v, 1280.0f, 720.0f, hud, 4096, 0);
        for (i = 0; i + 5 < nv; i += 6) {
            if (hud[i].u < 0.0f && hud[i].r > 0.40f && hud[i].r < 0.44f &&
                hud[i].g > 0.10f && hud[i].g < 0.14f) {
                bande++;
                y_bande = hud[i].y;
            }
        }
        check(bande >= 1, "toast de succes dessine en fin de partie");
        if (y_bande >= 0.0f && y_bande > 40.0f)
            fprintf(stderr, "toast de fin a y=%.1f\n", y_bande);
        check(y_bande >= 0.0f && y_bande <= 40.0f, "toast de succes en haut de l'ecran de fin");
    }

    /* MILOU / TOURTE : easter egg (retour 2), joual reste eteint, une lettre = un feed. */
    check(bf_linux_creatif_joual_actif() == 0, "joual eteint avant les easter eggs");
    {
        int avant = bf_linux_creatif_lettres_lues();
        int hit_milou = nourrir("MILOU", 3000.0);
        check(hit_milou == 2, "MILOU renvoie 2");
        check(bf_linux_creatif_lettres_lues() == avant + 5, "MILOU : chaque lettre lue une fois");
        check(bf_linux_creatif_joual_actif() == 0, "MILOU laisse le joual eteint");
        avant = bf_linux_creatif_lettres_lues();
        {
            int hit_tourte = nourrir("TOURTE", 5000.0);
            check(hit_tourte == 2, "TOURTE renvoie 2");
            check(bf_linux_creatif_lettres_lues() == avant + 6, "TOURTE : chaque lettre lue une fois");
            check(bf_linux_creatif_joual_actif() == 0, "TOURTE laisse le joual eteint");
        }
    }

    bf_linux_creatif_stop();
    bf_game_destroy(g);

    if (g_fail) {
        fprintf(stderr, "%d echec(s)\n", g_fail);
        return 1;
    }
    printf("record: ok\n");
    return 0;
}
