/* Record de départ Linux : capture à l'entrée en PLAY, puis
   bat = (recordDepart > 0 && score > recordDepart).
   Le HUD réel doit appeler bf_linux_creatif_record_battu : les wrappers
   mémorisent record_battu et les autres arguments reçus au dessin. */
#include "creatif_linux.h"
#include "blocfugeur.h"
#include "bf_creatif.h"

#include <stdio.h>
#include <string.h>

enum {
    RECORD_DEPART = 200,
    SCORE_SOUS = 199,
    SCORE_EGAL = 200,
    SCORE_DESSUS = 201,
    SCORE_SANS_RECORD = 240
};

static int g_fail;
static int g_titre_emis;
static int g_sous_emis;
static int g_titre_score, g_titre_level, g_titre_lines, g_titre_best, g_titre_battu;
static int g_sous_score, g_sous_level, g_sous_lines, g_sous_battu;

/* Mémorise les arguments du dessin HUD.
   Lié avec -Wl,--wrap=bf_over_titre et -Wl,--wrap=bf_over_sous_titre. */
const char *__real_bf_over_titre(int score, int level, int lines, int best, int record_battu);
const char *__real_bf_over_sous_titre(int score, int level, int lines, int record_battu);

const char *__wrap_bf_over_titre(int score, int level, int lines, int best, int record_battu) {
    g_titre_emis++;
    g_titre_score = score;
    g_titre_level = level;
    g_titre_lines = lines;
    g_titre_best = best;
    g_titre_battu = record_battu;
    return __real_bf_over_titre(score, level, lines, best, record_battu);
}

const char *__wrap_bf_over_sous_titre(int score, int level, int lines, int record_battu) {
    g_sous_emis++;
    g_sous_score = score;
    g_sous_level = level;
    g_sous_lines = lines;
    g_sous_battu = record_battu;
    return __real_bf_over_sous_titre(score, level, lines, record_battu);
}

static void check(int cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "ECHEC: %s\n", msg);
        g_fail++;
    }
}

static void vider_evenements(BfGame *g) {
    while (bf_poll_event(g))
        bf_linux_creatif_event(g, bf_event_type(g));
}

static void attendre_piece(BfGame *g) {
    BfView v;
    int i;
    bf_view(g, &v);
    for (i = 0; i < 120 && !v.active_on && v.phase == BF_PHASE_PLAY; i++) {
        bf_debug_frames(g, 1, 0);
        bf_view(g, &v);
    }
}

static void ligne_simple(BfGame *g) {
    bf_debug_fill_row(g, 0, BF_PIECE_BARRE);
    bf_debug_resolve(g);
    attendre_piece(g);
    bf_linux_creatif_tick(g, 0.016f, BF_PHASE_PLAY);
    vider_evenements(g);
}

/* Descente lente NES : +1 par case, puis verrou par gravité naturelle. */
static void ajouter_soft(BfGame *g, int n) {
    BfView v;
    int i, y0, dropped, faits = 0;
    while (faits < n) {
        int paquet = n - faits;
        if (paquet > 12) paquet = 12;
        attendre_piece(g);
        bf_debug_force_active(g, BF_PIECE_CARRE, 0, 3, 18);
        bf_view(g, &v);
        y0 = v.active_y;
        dropped = 0;
        for (i = 0; i < 80 && dropped < paquet && v.phase == BF_PHASE_PLAY; i++) {
            bf_debug_frames(g, 1, BF_KEY_SOFT);
            bf_view(g, &v);
            dropped = y0 - v.active_y;
        }
        bf_debug_frames(g, 2, 0);
        for (i = 0; i < 2000; i++) {
            bf_debug_frames(g, 1, 0);
            bf_view(g, &v);
            if (!v.active_on || v.phase != BF_PHASE_PLAY) break;
        }
        attendre_piece(g);
        bf_linux_creatif_tick(g, 0.016f, BF_PHASE_PLAY);
        vider_evenements(g);
        if (dropped <= 0) break;
        faits += dropped;
    }
}

static void atteindre_score(BfGame *g, int cible) {
    BfView v;
    int ligne = bf_line_score(1, 0);
    bf_view(g, &v);
    while (v.score + ligne <= cible && v.phase == BF_PHASE_PLAY) {
        ligne_simple(g);
        bf_view(g, &v);
    }
    if (v.score < cible && v.phase == BF_PHASE_PLAY)
        ajouter_soft(g, cible - v.score);
    bf_view(g, &v);
    if (v.score != cible)
        fprintf(stderr, "score obtenu %d, cible %d\n", v.score, cible);
    check(v.score == cible, "score exact atteint");
}

static void finir_partie(BfGame *g) {
    BfView v;
    int x, y, i;
    /* Colonne 0 libre : aucune ligne pleine, donc le score ne bouge pas. */
    for (y = 0; y < BF_VISIBLE; y++) {
        for (x = 1; x < BF_COLS; x++)
            bf_debug_set_cell(g, x, y, BF_PIECE_TE);
    }
    bf_view(g, &v);
    for (i = 0; i < 4000 && v.phase == BF_PHASE_PLAY; i++) {
        bf_debug_frames(g, 1, 0);
        bf_view(g, &v);
    }
    vider_evenements(g);
}

static void demarrer(BfGame *g, int record) {
    BfScores s;
    bf_scores_clear(&s);
    if (record > 0) bf_scores_add(&s, record);
    bf_game_apply_scores(g, &s);
    bf_debug_begin_play(g);
    bf_linux_creatif_tick(g, 0.016f, BF_PHASE_PLAY);
    vider_evenements(g);
}

static BfGame *neuf(void) {
    BfGame *g = bf_game_create(7);
    check(g != 0, "partie");
    return g;
}

static void dessiner_fin(BfGame *g, BfView *v) {
    static BfHudVert hud[180000];
    int nv;
    bf_view(g, v);
    check(v->phase == BF_PHASE_OVER, "partie en fin pour le dessin HUD");
    g_titre_emis = 0;
    g_sous_emis = 0;
    nv = bf_hud_build(g, v, 1280.0f, 800.0f, hud, 180000);
    nv = bf_linux_creatif_draw(v, 1280.0f, 800.0f, hud, 180000, nv);
    check(nv > 0, "HUD de fin construit");
    check(g_titre_emis == 1, "titre de fin dessine une seule fois");
    check(g_sous_emis == 1, "sous-titre de fin dessine une seule fois");
}

static void verifier_dessin(const BfView *v, int attendu, const char *msg) {
    check(g_titre_battu == attendu, msg);
    check(g_sous_battu == attendu, msg);
    check(g_titre_score == v->score, "titre : score du HUD");
    check(g_sous_score == v->score, "sous-titre : score du HUD");
    check(g_titre_level == v->level, "titre : niveau du HUD");
    check(g_sous_level == v->level, "sous-titre : niveau du HUD");
    check(g_titre_lines == v->lines, "titre : lignes du HUD");
    check(g_sous_lines == v->lines, "sous-titre : lignes du HUD");
    check(g_titre_best == v->best, "titre : best du HUD");
}

static int nourrir(const char *code, double t0) {
    int i, hit = 0;
    for (i = 0; code[i]; i++)
        hit = bf_linux_creatif_letter((unsigned char)code[i], t0 + i * 80.0);
    return hit;
}

int main(void) {
    BfGame *g;
    BfView v;
    int depart;
    int bat_zero, bat_egal, bat_dessus;

    /* Règle dérivée du record de départ, sans constante de score figée. */
    bat_zero = (0 > 0 && SCORE_SANS_RECORD > 0) ? 1 : 0;
    bat_egal = (RECORD_DEPART > 0 && SCORE_EGAL > RECORD_DEPART) ? 1 : 0;
    bat_dessus = (RECORD_DEPART > 0 && SCORE_DESSUS > RECORD_DEPART) ? 1 : 0;
    check(bat_zero == 0, "record 0 : pas de nouveau record");
    check(bat_egal == 0, "egalite : pas battu");
    check(bat_dessus == 1, "score au-dessus du depart");

    bf_linux_creatif_start("/tmp/bf-linux-record-test");

    /* Record 200, score 199 : pas battu. */
    g = neuf();
    if (!g) return 1;
    demarrer(g, RECORD_DEPART);
    check(bf_linux_creatif_record_depart() == RECORD_DEPART, "record de depart 200");
    atteindre_score(g, SCORE_SOUS);
    finir_partie(g);
    bf_linux_creatif_tick(g, 0.016f, BF_PHASE_OVER);
    dessiner_fin(g, &v);
    check(v.score == SCORE_SOUS, "fin a 199");
    verifier_dessin(&v, 0, "199 contre 200 : HUD record non battu");
    bf_game_destroy(g);

    /* Record 200, score 200 : pas battu. */
    g = neuf();
    if (!g) return 1;
    demarrer(g, RECORD_DEPART);
    atteindre_score(g, SCORE_EGAL);
    finir_partie(g);
    bf_linux_creatif_tick(g, 0.016f, BF_PHASE_OVER);
    dessiner_fin(g, &v);
    check(v.score == SCORE_EGAL, "fin a 200");
    verifier_dessin(&v, 0, "200 contre 200 : HUD record non battu");
    bf_game_destroy(g);

    /* Record 200, score 201 : battu. Pause puis reprise : le titre reste. */
    g = neuf();
    if (!g) return 1;
    demarrer(g, RECORD_DEPART);
    atteindre_score(g, SCORE_DESSUS);
    bf_view(g, &v);
    check(v.score == SCORE_DESSUS, "score 201");
    check(v.best == v.score, "view.best suit le score");
    check(bf_linux_creatif_record_battu(v.score) == 1, "201 bat le depart 200");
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
    check(bf_linux_creatif_record_depart() == RECORD_DEPART, "pause : record de depart inchange");
    check(bf_linux_creatif_record_battu(v.score) == 1, "pause : record toujours battu");
    finir_partie(g);
    bf_linux_creatif_tick(g, 0.016f, BF_PHASE_OVER);
    dessiner_fin(g, &v);
    check(v.score == SCORE_DESSUS, "fin a 201");
    check(bf_linux_creatif_record_depart() == RECORD_DEPART, "fin apres pause : record de depart 200");
    verifier_dessin(&v, 1, "201 contre 200 : HUD record battu");
    bf_game_destroy(g);

    /* Première partie sans record : départ 0, pas battu même avec un gros score. */
    g = neuf();
    if (!g) return 1;
    demarrer(g, 0);
    bf_view(g, &v);
    depart = bf_linux_creatif_record_depart();
    check(depart == 0, "premiere partie : record de depart 0");
    atteindre_score(g, SCORE_SANS_RECORD);
    bf_view(g, &v);
    check(v.score == SCORE_SANS_RECORD, "premiere partie : gros score");
    finir_partie(g);
    bf_linux_creatif_tick(g, 0.016f, BF_PHASE_OVER);
    dessiner_fin(g, &v);
    check(bf_linux_creatif_record_depart() == 0, "premiere partie : depart reste 0");
    verifier_dessin(&v, 0, "premiere partie : HUD record non battu");

    /* Deuxième partie : le record de départ est recapturé depuis le score précédent. */
    bf_debug_begin_play(g);
    bf_linux_creatif_tick(g, 0.016f, BF_PHASE_PLAY);
    bf_view(g, &v);
    check(v.best == SCORE_SANS_RECORD, "deuxieme partie : best = score precedent");
    check(bf_linux_creatif_record_depart() == SCORE_SANS_RECORD,
          "deuxieme partie : record de depart recapture");
    check(bf_linux_creatif_record_battu(v.score) == 0, "deuxieme partie : score 0 ne bat pas");
    finir_partie(g);
    bf_linux_creatif_tick(g, 0.016f, BF_PHASE_OVER);
    bf_view(g, &v);

    /* Toast de succès en fin de partie : sous le bandeau du commentateur. */
    {
        static BfHudVert hud[180000];
        int nv, i;
        int ntoast = 0, nbande = 0;
        float tx0 = 1e9f, ty0 = 1e9f, tx1 = -1e9f, ty1 = -1e9f;
        float bx0 = 1e9f, by0 = 1e9f, bx1 = -1e9f, by1 = -1e9f;
        float u = bf_ui_unit(1280.0f, 800.0f);
        if (u < 0.7f) u = 0.7f;
        bf_linux_creatif_event(g, BF_EVT_GAMEOVER);
        bf_linux_creatif_tick(g, 0.0f, BF_PHASE_OVER);
        nv = bf_linux_creatif_draw(&v, 1280.0f, 800.0f, hud, 180000, 0);
        check(nv > 0 && nv < 180000, "overlay de fin dans le tampon");
        for (i = 0; i < nv; i++) {
            if (hud[i].u >= 0.0f) continue;
            if (hud[i].r > 0.40f && hud[i].r < 0.44f && hud[i].g > 0.10f && hud[i].g < 0.14f) {
                ntoast++;
                if (hud[i].x < tx0) tx0 = hud[i].x;
                if (hud[i].y < ty0) ty0 = hud[i].y;
                if (hud[i].x > tx1) tx1 = hud[i].x;
                if (hud[i].y > ty1) ty1 = hud[i].y;
            } else if (hud[i].r < 0.10f && hud[i].g < 0.09f && hud[i].b < 0.07f && hud[i].a > 0.6f) {
                nbande++;
                if (hud[i].x < bx0) bx0 = hud[i].x;
                if (hud[i].y < by0) by0 = hud[i].y;
                if (hud[i].x > bx1) bx1 = hud[i].x;
                if (hud[i].y > by1) by1 = hud[i].y;
            }
        }
        check(ntoast >= 6, "toast de succes dessine en fin de partie");
        check(nbande >= 6, "bandeau du commentateur dessine en fin de partie");
        if (ty0 < bf_toast_fin_y(u) - 0.5f || ty0 > bf_toast_fin_y(u) + 0.5f)
            fprintf(stderr, "toast de fin a y=%.1f, attendu %.1f\n", ty0, bf_toast_fin_y(u));
        check(ty0 > bf_toast_fin_y(u) - 0.5f && ty0 < bf_toast_fin_y(u) + 0.5f,
              "toast de fin a la hauteur partagee");
        check(ty0 >= by1, "toast de fin sous le bandeau du commentateur");
        check(tx0 + 1.0f >= bf_toast_fin_x(1280.0f, 800.0f) &&
              tx1 - 1.0f <= bf_toast_fin_x(1280.0f, 800.0f) + bf_toast_fin_w(1280.0f, 800.0f),
              "toast de fin dans la largeur partagee");
        check(by1 > by0 && (by1 - by0) > BF_COM_BANDE_H * u - 0.5f &&
              (by1 - by0) < BF_COM_BANDE_H * u + 0.5f,
              "bandeau du commentateur a la hauteur partagee");
    }

    /* Options ouvertes : pas de surcouche du commentateur. */
    {
        static BfHudVert hud[180000];
        int nv, i, nbande = 0;
        BfView vo = v;
        vo.options_open = 1;
        nv = bf_linux_creatif_draw(&vo, 1280.0f, 800.0f, hud, 180000, 0);
        for (i = 0; i < nv; i++) {
            if (hud[i].u < 0.0f && hud[i].r < 0.10f && hud[i].g < 0.09f &&
                hud[i].b < 0.07f && hud[i].a > 0.6f)
                nbande++;
        }
        check(nv == 0, "options ouvertes : overlay creatif vide");
        check(nbande == 0, "options ouvertes : pas de bandeau commentateur");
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
