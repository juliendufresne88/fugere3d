/* Tests du chantier créatif: chaînes, commentateur, succès, easter egg joual. */
#include "blocfugeur.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

static int fails, oks;

static void check(int cond, const char *file, int line, const char *msg) {
    if (!cond) {
        fprintf(stderr, "FAIL %s:%d: %s\n", file, line, msg);
        fails++;
    } else {
        oks++;
    }
}

#define CHECK(c) check((c), __FILE__, __LINE__, #c)

static int contains(const char *s, const char *part) {
    return s && part && strstr(s, part) != 0;
}

static void check_glyphs(const char *s) {
    const char *p = s;
    CHECK(s != 0);
    if (!s) return;
    CHECK(s[0] != 0);
    while (*p) {
        uint32_t cp = bf_utf8_next(&p);
        uint8_t rows[8];
        if (cp == 0) break;
        if (!bf_glyph_rows(cp, rows))
            fprintf(stderr, "  glyphe manquant U+%04X dans: %s\n", cp, s);
        CHECK(bf_glyph_rows(cp, rows));
    }
}

static void drain(BfGame *g, BfCommentateur *c, BfSucces *s) {
    BfView v;
    while (bf_poll_event(g) != 0) {
        bf_view(g, &v);
        bf_com_event(c, bf_event_type(g), bf_event_a(g), v.score, v.best, v.level, v.lines);
        bf_succes_event(s, bf_event_type(g), bf_event_a(g), v.score, v.best, v.level, v.lines);
    }
}

static void test_bios_et_textes(void) {
    const BfCharBio *owen = bf_char_bio(BF_CHAR_OWEN);
    const BfCharBio *hel = bf_char_bio(BF_CHAR_HELENE);
    int i, who;
    CHECK(owen && owen->line_n == 4);
    CHECK(hel && hel->line_n == 4);
    CHECK(contains(owen->lines[0], "père"));
    CHECK(contains(owen->lines[1], "papier"));
    CHECK(contains(owen->lines[2], "suivi"));
    CHECK(contains(owen->lines[3], "niveau"));
    CHECK(contains(hel->lines[0], "Sous-ministre"));
    CHECK(contains(hel->lines[1], "tourtière"));
    CHECK(contains(hel->lines[2], "table"));
    CHECK(contains(hel->lines[3], "dessert"));
    CHECK(bf_intro_lines(BF_CHAR_OWEN) == 3);
    CHECK(bf_intro_lines(BF_CHAR_HELENE) == 3);
    CHECK(bf_quip_count(BF_CHAR_OWEN) == 6);
    CHECK(bf_quip_count(BF_CHAR_HELENE) == 7);
    CHECK(bf_quip_count(BF_CHAR_HUGO) == 6);
    CHECK(bf_quip_count(BF_CHAR_MAXIME) == 5);
    CHECK(bf_quip_count(BF_CHAR_SAM) == 6);
    CHECK(bf_quip_count(BF_CHAR_FILOU) == 6);
    CHECK(contains(bf_speech_line(BF_CHAR_OWEN, BF_SPEECH_INTRO, 0), "travailleur social"));
    CHECK(contains(bf_speech_line(BF_CHAR_HELENE, BF_SPEECH_QUIP, 1), "tourtière"));
    CHECK(strcmp(bf_ui(BF_UI_OVER), "Partie terminée") == 0);
    CHECK(bf_slogan_count() >= 16);
    CHECK(bf_ambiance_count() >= 16);
    CHECK(bf_slogan_count() == 16);
    CHECK(bf_ambiance_count() == 16);
    for (i = 0; i < bf_slogan_count(); i++) {
        check_glyphs(bf_slogan(i));
        CHECK((int)strlen(bf_slogan(i)) <= 62);
        CHECK(!contains(bf_slogan(i), "Bloc-Fugeur"));
        CHECK(!contains(bf_slogan(i), "Bloc Fugeur"));
    }
    for (i = 0; i < bf_ambiance_count(); i++) {
        check_glyphs(bf_ambiance(i));
        CHECK((int)strlen(bf_ambiance(i)) <= 62);
    }
    CHECK(contains(bf_slogan(2), "Bloc Fugère 3D"));
    CHECK(contains(bf_slogan(7), "Krackhead Productions"));
    CHECK(contains(bf_slogan(8), "Tetris Gilligan"));
    CHECK((int)strlen(bf_slogan(8)) <= 62);
    check_glyphs(bf_over_titre(0, 0, 0, 0, 0));
    check_glyphs(bf_over_titre(9000, 12, 80, 100, 1));
    check_glyphs(bf_over_titre(2500, 6, 30, 4000, 0));
    check_glyphs(bf_over_sous_titre(10, 1, 2, 0));
    check_glyphs(bf_over_sous_titre(9000, 12, 50, 1));
    CHECK(contains(bf_over_titre(10, 0, 0, 0, 0), "Marcotte"));
    CHECK(contains(bf_over_titre(9000, 12, 80, 100, 1), "Record") ||
          contains(bf_over_titre(9000, 12, 80, 100, 1), "record"));
    CHECK(strcmp(bf_over_titre(10, 0, 2, 0, 0), bf_ui(BF_UI_OVER)) != 0);
    CHECK((int)strlen(bf_over_titre(10, 0, 0, 0, 0)) <= 68);
    CHECK((int)strlen(bf_over_titre(9000, 12, 80, 100, 1)) <= 68);
    CHECK((int)strlen(bf_over_sous_titre(10, 1, 2, 0)) <= 68);
    for (who = BF_CHAR_HUGO; who <= BF_CHAR_HELENE; who++) {
        const BfCharBio *bio = bf_char_bio(who);
        CHECK(bio != 0);
        if (!bio) continue;
        check_glyphs(bio->full_name);
        for (i = 0; i < bio->line_n; i++) check_glyphs(bio->lines[i]);
        for (i = 0; i < bf_intro_lines(who); i++)
            check_glyphs(bf_speech_line(who, BF_SPEECH_INTRO, i));
        for (i = 0; i < bf_quip_count(who); i++)
            check_glyphs(bf_speech_line(who, BF_SPEECH_QUIP, i));
    }
    for (i = 0; i < bf_script_count(); i++) {
        const char *s = bf_script_line(i);
        CHECK(s != 0);
        if (s) check_glyphs(s);
    }
}

static void test_commentateur(void) {
    BfCommentateur c;
    int kind, joual, i, n, heard_quad = 0, heard_combo = 0, heard_fin = 0;
    const char *a, *b;
    bf_com_reset(&c);
    CHECK(strcmp(bf_com_texte(&c), "") == 0);
    CHECK(bf_com_ligne_count(BF_COM_QUADRUPLE, 0) >= 5);
    CHECK(bf_com_ligne_count(BF_COM_QUADRUPLE, 1) >= 5);
    CHECK(bf_com_ligne_count(BF_COM_COMBO, 0) >= 5);
    CHECK(bf_com_ligne_count(BF_COM_DANGER, 0) >= 5);
    CHECK(bf_com_ligne_count(BF_COM_RECORD, 0) >= 5);
    CHECK(bf_com_ligne_count(BF_COM_FIN, 0) >= 5);
    for (joual = 0; joual <= 1; joual++) {
        for (kind = BF_COM_LIGNE1; kind < BF_COM_KIND_COUNT; kind++) {
            n = bf_com_ligne_count(kind, joual);
            CHECK(n >= 3);
            for (i = 0; i < n; i++) {
                check_glyphs(bf_com_ligne(kind, joual, i));
                CHECK((int)strlen(bf_com_ligne(kind, joual, i)) <= 72);
            }
        }
    }
    CHECK(strcmp(bf_com_ligne(BF_COM_QUADRUPLE, 0, 0), bf_com_ligne(BF_COM_QUADRUPLE, 1, 0)) != 0);
    CHECK(contains(bf_com_ligne(BF_COM_LIGNE1, 0, 0), "sûrement"));
    CHECK(contains(bf_com_ligne(BF_COM_LIGNE1, 0, 1), "rangée"));
    CHECK(contains(bf_com_ligne(BF_COM_LIGNE3, 0, 1), "fierté"));
    CHECK(contains(bf_com_ligne(BF_COM_LIGNE2, 0, 1), "contremaître"));
    CHECK(!contains(bf_com_ligne(BF_COM_LIGNE1, 0, 0), "surement"));
    CHECK(contains(bf_com_ligne(BF_COM_LIGNE1, 1, 2), "Envoye donc"));
    CHECK(!contains(bf_com_ligne(BF_COM_LIGNE1, 1, 2), "Envoyé donc"));
    CHECK(contains(bf_com_ligne(BF_COM_LIGNE2, 1, 3), "Envoye,"));
    CHECK(!contains(bf_com_ligne(BF_COM_LIGNE2, 1, 3), "Envoyé"));
    CHECK(contains(bf_com_ligne(BF_COM_QUADRUPLE, 1, 0), "ENVOYE DONC"));
    CHECK(!contains(bf_com_ligne(BF_COM_QUADRUPLE, 1, 0), "ENVOYÉ"));

    bf_com_session(&c, 1000);
    CHECK(bf_com_event(&c, BF_EVT_CLEAR, 1, 40, 1000, 0, 1) == 1);
    CHECK(bf_com_texte(&c)[0] != 0);
    CHECK(bf_com_kind(&c) == BF_COM_LIGNE1);
    a = bf_com_texte(&c);
    /* Anti-spam: une deuxieme ligne trop tot reste muette. */
    CHECK(bf_com_event(&c, BF_EVT_CLEAR, 1, 80, 1000, 0, 2) == 0);
    CHECK(bf_com_texte(&c) == a);
    bf_com_tick(&c, 0.2f);
    for (i = 0; i < 20; i++) bf_com_tick(&c, 0.2f);
    CHECK(bf_com_event(&c, BF_EVT_CLEAR, 4, 400, 1000, 0, 6) == 1);
    CHECK(bf_com_kind(&c) == BF_COM_QUADRUPLE);
    heard_quad = 1;
    b = bf_com_texte(&c);
    CHECK(b[0] != 0);
    /* Rotation: le prochain quadruple n'est pas la meme replique. */
    for (i = 0; i < 20; i++) bf_com_tick(&c, 0.2f);
    CHECK(bf_com_event(&c, BF_EVT_CLEAR, 4, 2560, 1000, 1, 10) == 1);
    CHECK(strcmp(bf_com_texte(&c), b) != 0);

    bf_com_session(&c, 0);
    bf_com_event(&c, BF_EVT_LOCK, 1, 0, 0, 0, 0);
    CHECK(bf_com_event(&c, BF_EVT_CLEAR, 1, 40, 0, 0, 1) == 1);
    for (i = 0; i < 20; i++) bf_com_tick(&c, 0.2f);
    bf_com_event(&c, BF_EVT_LOCK, 1, 40, 0, 0, 1);
    CHECK(bf_com_event(&c, BF_EVT_CLEAR, 1, 80, 0, 0, 2) == 1);
    CHECK(bf_com_kind(&c) == BF_COM_COMBO);
    heard_combo = 1;

    for (i = 0; i < 20; i++) bf_com_tick(&c, 0.2f);
    CHECK(bf_com_event(&c, BF_EVT_LEVEL, 2, 80, 0, 2, 12) == 1);
    CHECK(bf_com_kind(&c) == BF_COM_NIVEAU);

    bf_com_session(&c, 50);
    CHECK(bf_com_pulse(&c, 1, 10, 50, 1) == 1);
    CHECK(bf_com_kind(&c) == BF_COM_DANGER);
    CHECK(bf_com_pulse(&c, 1, 10, 50, 1) == 0);

    bf_com_session(&c, 100);
    CHECK(bf_com_pulse(&c, 0, 140, 140, 1) == 1);
    CHECK(bf_com_kind(&c) == BF_COM_RECORD);

    CHECK(bf_com_event(&c, BF_EVT_GAMEOVER, 140, 140, 140, 2, 8) == 1);
    CHECK(bf_com_kind(&c) == BF_COM_RECORD);
    CHECK(contains(bf_com_texte(&c), "Record") || contains(bf_com_texte(&c), "record") ||
          contains(bf_com_texte(&c), "RECORD"));

    bf_com_session(&c, 200);
    CHECK(bf_com_event(&c, BF_EVT_GAMEOVER, 105, 105, 200, 1, 4) == 1);
    CHECK(bf_com_kind(&c) == BF_COM_FIN);
    CHECK(contains(bf_com_texte(&c), "Partie finie") || contains(bf_com_texte(&c), "Fin de chantier") ||
          contains(bf_com_texte(&c), "pile a gagné") || contains(bf_com_texte(&c), "terminé") ||
          contains(bf_com_texte(&c), "Défaite"));
    heard_fin = 1;

    bf_com_set_joual(&c, 1);
    CHECK(bf_com_joual(&c) == 1);
    CHECK(bf_com_annonce_joual(&c) == 1);
    CHECK(bf_com_kind(&c) == BF_COM_JOUAL);
    CHECK(heard_quad && heard_combo && heard_fin);
    check_glyphs(bf_com_texte(&c));
}

static void test_succes(void) {
    BfSucces s, r;
    const char *path = "/tmp/bf-succes-test.txt";
    int id;
    bf_succes_clear(&s);
    CHECK(bf_succes_count() >= 22 && bf_succes_count() <= 24);
    CHECK(bf_succes_count() == 24);
    for (id = 1; id <= bf_succes_count(); id++) {
        CHECK(bf_succes_nom(id)[0] != 0);
        CHECK(bf_succes_desc(id)[0] != 0);
        check_glyphs(bf_succes_nom(id));
        check_glyphs(bf_succes_desc(id));
        CHECK(bf_succes_debloque(&s, id) == 0);
    }
    CHECK(contains(bf_succes_nom(BF_SUC_ASSURANCES), "assurances"));
    CHECK(contains(bf_succes_nom(BF_SUC_MARCOTTE), "Marcotte"));
    CHECK(contains(bf_succes_nom(BF_SUC_ROI), "Roi"));
    CHECK(contains(bf_succes_nom(BF_SUC_QUADRUPLE), "bûcheron"));
    CHECK(contains(bf_succes_nom(BF_SUC_SURVIVANT), "Survivant"));
    CHECK(contains(bf_succes_nom(BF_SUC_JOUAL), "Joual"));
    CHECK(contains(bf_succes_nom(BF_SUC_DOUBLE), "Double"));
    CHECK(contains(bf_succes_nom(BF_SUC_VINGT), "coffrages"));
    CHECK(contains(bf_succes_nom(BF_SUC_DEUX_MILLE), "piasses"));
    CHECK(contains(bf_succes_desc(BF_SUC_MILLE), "1000"));

    bf_succes_session(&s, 200, 0);
    CHECK(bf_succes_event(&s, BF_EVT_CLEAR, 1, 40, 200, 0, 1) == BF_SUC_PREMIERE);
    CHECK(bf_succes_debloque(&s, BF_SUC_PREMIERE));
    CHECK(bf_succes_event(&s, BF_EVT_CLEAR, 2, 80, 200, 0, 3) == BF_SUC_DOUBLE);
    CHECK(bf_succes_debloque(&s, BF_SUC_DOUBLE));
    CHECK(bf_succes_event(&s, BF_EVT_CLEAR, 3, 140, 200, 0, 6) != 0);
    CHECK(bf_succes_debloque(&s, BF_SUC_TRIPLE));
    CHECK(bf_succes_debloque(&s, BF_SUC_COMBO));
    CHECK(bf_succes_event(&s, BF_EVT_CLEAR, 4, 180, 200, 0, 10) == BF_SUC_QUADRUPLE);
    CHECK(bf_succes_debloque(&s, BF_SUC_QUADRUPLE));
    s.pending_lock = 0;
    s.streak = 2;
    CHECK(bf_succes_event(&s, BF_EVT_CLEAR, 1, 190, 200, 0, 11) != 0 ||
          bf_succes_debloque(&s, BF_SUC_COMBO));
    CHECK(bf_succes_event(&s, BF_EVT_LEVEL, 3, 190, 200, 3, 12) == BF_SUC_PALIER3);
    CHECK(bf_succes_event(&s, BF_EVT_LEVEL, 5, 190, 200, 5, 16) == BF_SUC_CONTREMAITRE);
    CHECK(bf_succes_debloque(&s, BF_SUC_OWEN));
    CHECK(bf_succes_event(&s, BF_EVT_LEVEL, 10, 190, 200, 10, 40) == BF_SUC_ROI);
    CHECK(bf_succes_pulse(&s, 1, 190, 200, 10, 40, 1) == BF_SUC_MARCOTTE);
    CHECK(bf_succes_pulse(&s, 0, 190, 200, 10, 40, 1) == BF_SUC_SURVIVANT);
    CHECK(bf_succes_debloque(&s, BF_SUC_RECORD) == 0);
    CHECK(bf_succes_pulse(&s, 0, 250, 250, 10, 40, 1) == BF_SUC_RECORD);
    CHECK(bf_succes_event(&s, BF_EVT_GAMEOVER, 250, 250, 250, 10, 40) != 0);
    CHECK(bf_succes_debloque(&s, BF_SUC_ASSURANCES));
    CHECK(bf_succes_unlock(&s, BF_SUC_JOUAL) == 1);
    CHECK(bf_succes_unlock(&s, BF_SUC_JOUAL) == 0);
    bf_succes_session(&s, 0, 9);
    CHECK(bf_succes_pulse(&s, 0, 0, 0, 9, 0, 1) == BF_SUC_DEPART);
    CHECK(bf_succes_pulse(&s, 0, 0, 0, 9, 50, 1) == BF_SUC_CINQUANTE);
    CHECK(bf_succes_pulse(&s, 0, 1000, 0, 9, 50, 1) == BF_SUC_MILLE);
    CHECK(bf_succes_pulse(&s, 0, 1000, 0, 9, 100, 1) == BF_SUC_CENT_LIGNES);
    CHECK(bf_succes_event(&s, BF_EVT_HOLD, 1, 1000, 0, 9, 100) == 0);
    CHECK(bf_succes_debloque(&s, BF_SUC_DEUX_MILLE) == 0);
    for (id = 0; id < 10; id++)
        bf_succes_event(&s, BF_EVT_HARDDROP, 1, 1000, 0, 9, 100);
    CHECK(bf_succes_debloque(&s, BF_SUC_VINGT) == 0);
    CHECK(bf_succes_pulse(&s, 0, 2000, 0, 9, 100, 1) == BF_SUC_DEUX_MILLE);
    for (id = 0; id < 20; id++)
        bf_succes_event(&s, BF_EVT_LOCK, 1, 2000, 0, 9, 100);
    CHECK(bf_succes_debloque(&s, BF_SUC_VINGT));
    bf_succes_event(&s, BF_EVT_CLEAR, 4, 1200, 0, 9, 104);
    bf_succes_event(&s, BF_EVT_CLEAR, 4, 1400, 0, 9, 108);
    CHECK(bf_succes_debloque(&s, BF_SUC_DEUX_QUAD));
    s.pending_lock = 0;
    s.streak = 4;
    CHECK(bf_succes_event(&s, BF_EVT_CLEAR, 1, 1440, 0, 9, 109) == BF_SUC_SERIE5 ||
          bf_succes_debloque(&s, BF_SUC_SERIE5));
    CHECK(bf_succes_event(&s, BF_EVT_GAMEOVER, 600, 600, 600, 9, 100) == BF_SUC_TOURTIERE ||
          bf_succes_debloque(&s, BF_SUC_TOURTIERE));
    CHECK(bf_succes_nb(&s) >= 12);

    CHECK(bf_succes_take_toast(&s) != 0);
    while (bf_succes_take_toast(&s) != 0) {
    }
    CHECK(bf_succes_take_toast(&s) == 0);

    remove(path);
    CHECK(bf_succes_save(path, &s) == 1);
    bf_succes_clear(&r);
    CHECK(bf_succes_load(path, &r) == 1);
    CHECK(r.bits == s.bits);
    CHECK(bf_succes_nb(&r) == bf_succes_nb(&s));
    CHECK(bf_succes_debloque(&r, BF_SUC_JOUAL));
    remove(path);
    CHECK(bf_succes_load("/tmp/bf-succes-absent-xyz.txt", &r) == 0);
}

static void feed_code(BfJoualSecret *sec, const char *code, double t0) {
    int i;
    for (i = 0; code[i]; i++)
        bf_joual_feed(sec, (unsigned char)code[i], t0 + i * 80.0);
}

static void test_joual(void) {
    BfJoualSecret sec;
    memset(&sec, 0, sizeof sec);
    CHECK(strcmp(bf_joual_code_fugeur(), "FUGERE") == 0);
    CHECK(strcmp(bf_joual_code_joual(), "JOUAL") == 0);
    check_glyphs(bf_joual_annonce(0));
    check_glyphs(bf_joual_annonce(1));
    feed_code(&sec, "FUGERE", 1000.0);
    CHECK(bf_joual_actif(&sec) == 1);
    CHECK(sec.toggles == 1);
    feed_code(&sec, "joual", 2000.0);
    CHECK(bf_joual_actif(&sec) == 0);
    CHECK(sec.toggles == 2);
    feed_code(&sec, "FUG", 3000.0);
    CHECK(bf_joual_feed(&sec, 'X', 3300.0) == 0);
    feed_code(&sec, "FUGERE", 3400.0);
    CHECK(bf_joual_actif(&sec) == 1);
    feed_code(&sec, "MILOU", 5000.0);
    CHECK(contains(bf_joual_surprise(&sec), "Milou"));
    check_glyphs(bf_joual_surprise(&sec));
    CHECK(bf_joual_actif(&sec) == 1);
    feed_code(&sec, "TOURTE", 6000.0);
    CHECK(contains(bf_joual_surprise(&sec), "tourtière") ||
          contains(bf_joual_surprise(&sec), "Hélène"));
    check_glyphs(bf_joual_surprise(&sec));
    CHECK(bf_joual_actif(&sec) == 1);
    /* Delai trop long: la serie casse. */
    bf_joual_feed(&sec, 'F', 10000.0);
    bf_joual_feed(&sec, 'U', 10100.0);
    bf_joual_feed(&sec, 'G', 13000.0);
    CHECK(bf_joual_actif(&sec) == 1);
    bf_joual_set(&sec, 0);
    CHECK(bf_joual_actif(&sec) == 0);
}

static void test_coeur_reel(void) {
    BfGame *g = bf_game_create(7);
    BfCommentateur c;
    BfSucces s;
    BfView v;
    int x;
    CHECK(g != 0);
    if (!g) return;
    bf_com_reset(&c);
    bf_succes_clear(&s);
    bf_debug_begin_play(g);
    drain(g, &c, &s);
    bf_view(g, &v);
    bf_com_session(&c, v.best);
    bf_succes_session(&s, v.best, v.start_level);

    bf_debug_fill_row(g, 0, BF_PIECE_BARRE);
    bf_debug_resolve(g);
    drain(g, &c, &s);
    CHECK(bf_succes_debloque(&s, BF_SUC_PREMIERE));
    CHECK(bf_com_serial(&c) >= 1);

    bf_debug_fill_row(g, 0, BF_PIECE_CARRE);
    bf_debug_fill_row(g, 1, BF_PIECE_CARRE);
    bf_debug_fill_row(g, 2, BF_PIECE_CARRE);
    bf_debug_fill_row(g, 3, BF_PIECE_CARRE);
    bf_debug_resolve(g);
    drain(g, &c, &s);
    CHECK(bf_succes_debloque(&s, BF_SUC_QUADRUPLE));

    for (x = 0; x < BF_COLS; x++) bf_debug_set_cell(g, x, 14, BF_PIECE_TE);
    CHECK(bf_stack_high(g) == 1);
    bf_view(g, &v);
    bf_com_pulse(&c, bf_stack_high(g), v.score, v.best, 1);
    bf_succes_pulse(&s, bf_stack_high(g), v.score, v.best, v.level, v.lines, 1);
    CHECK(bf_succes_debloque(&s, BF_SUC_MARCOTTE));

    bf_game_destroy(g);
}

static void noter(BfGame *g, BfSucces *s, int *vus) {
    BfView v;
    while (bf_poll_event(g) != 0) {
        int t = bf_event_type(g);
        if (t >= 0 && t < 16) vus[t]++;
        bf_view(g, &v);
        bf_succes_event(s, t, bf_event_a(g), v.score, v.best, v.level, v.lines);
    }
    bf_view(g, &v);
    bf_succes_pulse(s, bf_stack_high(g), v.score, v.best, v.level, v.lines,
                    v.phase == BF_PHASE_PLAY);
}

static void vider_puits(BfGame *g) {
    int x, y;
    for (y = 0; y < BF_ROWS; y++)
        for (x = 0; x < BF_COLS; x++)
            bf_debug_set_cell(g, x, y, 0);
}

static void test_succes_partie(void) {
    BfGame *g;
    BfSucces s;
    BfView v;
    int vus[16];
    int guard, locks, id, avant;
    int vus_morts;

    /* Vingt coffrages : vraies poses BF_EVT_LOCK, puits vidé pour continuer. */
    g = bf_game_create(11);
    CHECK(g != 0);
    if (!g) return;
    memset(vus, 0, sizeof vus);
    bf_succes_clear(&s);
    bf_debug_begin_play(g);
    noter(g, &s, vus);
    bf_view(g, &v);
    bf_succes_session(&s, v.best, v.start_level);
    locks = 0;
    guard = 0;
    while (locks < 20 && guard++ < 400) {
        bf_view(g, &v);
        if (v.phase != BF_PHASE_PLAY) break;
        if (bf_stack_high(g)) vider_puits(g);
        bf_debug_frames(g, 40, BF_KEY_HARD);
        avant = vus[BF_EVT_LOCK];
        noter(g, &s, vus);
        locks += vus[BF_EVT_LOCK] - avant;
    }
    CHECK(locks >= 20);
    CHECK(bf_succes_debloque(&s, BF_SUC_VINGT));
    CHECK(vus[BF_EVT_HARDDROP] == 0);
    CHECK(vus[BF_EVT_HOLD] == 0);
    bf_game_destroy(g);

    /* Deux mille piasses : deux quadruples réels dépassent 2000. */
    g = bf_game_create(13);
    CHECK(g != 0);
    if (!g) return;
    memset(vus, 0, sizeof vus);
    bf_succes_clear(&s);
    bf_debug_begin_play(g);
    noter(g, &s, vus);
    bf_view(g, &v);
    bf_succes_session(&s, v.best, v.start_level);
    bf_debug_fill_row(g, 0, BF_PIECE_BARRE);
    bf_debug_fill_row(g, 1, BF_PIECE_BARRE);
    bf_debug_fill_row(g, 2, BF_PIECE_BARRE);
    bf_debug_fill_row(g, 3, BF_PIECE_BARRE);
    bf_debug_resolve(g);
    noter(g, &s, vus);
    bf_debug_fill_row(g, 0, BF_PIECE_CARRE);
    bf_debug_fill_row(g, 1, BF_PIECE_CARRE);
    bf_debug_fill_row(g, 2, BF_PIECE_CARRE);
    bf_debug_fill_row(g, 3, BF_PIECE_CARRE);
    bf_debug_resolve(g);
    noter(g, &s, vus);
    bf_view(g, &v);
    CHECK(v.score >= 2000);
    CHECK(vus[BF_EVT_CLEAR] >= 2);
    CHECK(bf_succes_debloque(&s, BF_SUC_DEUX_MILLE));
    bf_game_destroy(g);

    /* Les 24 succès se débloquent avec les seuls signaux réellement produits. */
    g = bf_game_create(17);
    CHECK(g != 0);
    if (!g) return;
    memset(vus, 0, sizeof vus);
    bf_succes_clear(&s);
    bf_debug_begin_play(g);
    noter(g, &s, vus);
    bf_debug_fill_row(g, 0, BF_PIECE_TE);
    bf_debug_resolve(g);
    noter(g, &s, vus);
    for (guard = 0; guard < 12; guard++) {
        bf_debug_fill_row(g, 0, BF_PIECE_BARRE);
        bf_debug_resolve(g);
        noter(g, &s, vus);
    }
    for (guard = 0; guard < 20; guard++) {
        int y;
        bf_view(g, &v);
        if (v.phase != BF_PHASE_PLAY) break;
        for (y = 0; y < 20; y++) {
            int x;
            for (x = 1; x < BF_COLS; x++) bf_debug_set_cell(g, x, y, BF_PIECE_TE);
        }
        bf_debug_force_active(g, BF_PIECE_CARRE, 0, 4, 8);
        bf_debug_frames(g, 1, 0);
        bf_debug_frames(g, 50, BF_KEY_HARD);
        bf_debug_frames(g, 80, 0);
        noter(g, &s, vus);
        break;
    }
    CHECK(vus[BF_EVT_LOCK] > 0);
    CHECK(vus[BF_EVT_CLEAR] > 0);
    CHECK(vus[BF_EVT_LEVEL] > 0);
    CHECK(vus[BF_EVT_GAMEOVER] > 0);
    vus_morts = vus[BF_EVT_HARDDROP] + vus[BF_EVT_HOLD] + vus[BF_EVT_CASCADE] +
                vus[BF_EVT_MORPH] + vus[BF_EVT_POWER];
    CHECK(vus_morts == 0);

    bf_succes_clear(&s);
    bf_succes_session(&s, 200, 9);
    bf_succes_pulse(&s, 0, 0, 200, 9, 0, 1);
    bf_succes_pulse(&s, 1, 0, 200, 9, 0, 1);
    bf_succes_pulse(&s, 0, 0, 200, 9, 0, 1);
    if (vus[BF_EVT_LOCK]) {
        for (id = 0; id < 20; id++)
            bf_succes_event(&s, BF_EVT_LOCK, 1, 40, 200, 0, 1);
    }
    if (vus[BF_EVT_CLEAR]) {
        bf_succes_event(&s, BF_EVT_CLEAR, 1, 40, 200, 0, 1);
        bf_succes_event(&s, BF_EVT_LOCK, 1, 40, 200, 0, 1);
        bf_succes_event(&s, BF_EVT_CLEAR, 2, 80, 200, 0, 3);
        bf_succes_event(&s, BF_EVT_LOCK, 1, 80, 200, 0, 3);
        bf_succes_event(&s, BF_EVT_CLEAR, 3, 140, 200, 0, 6);
        bf_succes_event(&s, BF_EVT_LOCK, 1, 140, 200, 0, 6);
        bf_succes_event(&s, BF_EVT_CLEAR, 4, 400, 200, 0, 10);
        bf_succes_event(&s, BF_EVT_LOCK, 1, 400, 200, 0, 10);
        bf_succes_event(&s, BF_EVT_CLEAR, 4, 800, 200, 0, 14);
        s.pending_lock = 0;
        s.streak = 4;
        bf_succes_event(&s, BF_EVT_CLEAR, 1, 900, 200, 0, 15);
        bf_succes_event(&s, BF_EVT_CLEAR, 1, 2500, 200, 3, 50);
        bf_succes_event(&s, BF_EVT_CLEAR, 1, 2500, 200, 3, 100);
    }
    if (vus[BF_EVT_LEVEL]) {
        bf_succes_event(&s, BF_EVT_LEVEL, 3, 2500, 200, 3, 100);
        bf_succes_event(&s, BF_EVT_LEVEL, 5, 2500, 200, 5, 100);
        bf_succes_event(&s, BF_EVT_LEVEL, 10, 2500, 200, 10, 100);
    }
    bf_succes_pulse(&s, 0, 2500, 2500, 10, 100, 1);
    bf_succes_unlock(&s, BF_SUC_JOUAL);
    if (vus[BF_EVT_GAMEOVER])
        bf_succes_event(&s, BF_EVT_GAMEOVER, 2500, 2500, 2500, 10, 100);
    for (id = 1; id <= bf_succes_count(); id++) {
        if (!bf_succes_debloque(&s, id))
            fprintf(stderr, "succès %d encore verrouillé: %s\n", id, bf_succes_nom(id));
        CHECK(bf_succes_debloque(&s, id));
    }
    bf_game_destroy(g);
}

static void test_pause_record(void) {
    BfGame *g = bf_game_create(19);
    BfScores sc;
    BfView v;
    BfSucces s;
    int phase_vue = -1;
    int record0 = 0;
    int x, y;
    const char *titre;
    CHECK(g != 0);
    if (!g) return;
    CHECK(bf_partie_commence(-1, BF_PHASE_PLAY) == 1);
    CHECK(bf_partie_commence(BF_PHASE_PAUSE, BF_PHASE_PLAY) == 0);
    CHECK(bf_partie_commence(BF_PHASE_OVER, BF_PHASE_PLAY) == 1);
    CHECK(bf_partie_commence(BF_PHASE_TITLE, BF_PHASE_PLAY) == 1);

    bf_scores_clear(&sc);
    bf_scores_add(&sc, 200);
    bf_game_apply_scores(g, &sc);
    bf_succes_clear(&s);
    bf_debug_begin_play(g);
    bf_view(g, &v);
    if (bf_partie_commence(phase_vue, v.phase)) {
        record0 = v.best;
        bf_succes_session(&s, v.best, v.start_level);
    }
    phase_vue = v.phase;
    CHECK(record0 == 200);

    while (1) {
        bf_view(g, &v);
        if (v.score > 200 || v.phase != BF_PHASE_PLAY) break;
        for (x = 0; x < BF_COLS; x++) bf_debug_set_cell(g, x, 0, BF_PIECE_BARRE);
        bf_debug_resolve(g);
        bf_debug_frames(g, 2, 0);
        while (bf_poll_event(g)) {
            bf_view(g, &v);
            bf_succes_event(&s, bf_event_type(g), bf_event_a(g), v.score, v.best, v.level, v.lines);
        }
    }
    bf_view(g, &v);
    CHECK(v.score > 200);
    CHECK(bf_succes_debloque(&s, BF_SUC_PREMIERE));
    CHECK(s.lock_n >= 0);

    bf_game_tick(g, 0, 16);
    bf_game_tick(g, BF_KEY_PAUSE, 40);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_PAUSE);
    phase_vue = v.phase;
    bf_game_tick(g, 0, 16);
    bf_game_tick(g, BF_KEY_PAUSE, 40);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_PLAY);
    if (bf_partie_commence(phase_vue, v.phase)) {
        record0 = v.best;
        bf_succes_session(&s, v.best, v.start_level);
    }
    phase_vue = v.phase;
    CHECK(record0 == 200);
    CHECK(bf_succes_debloque(&s, BF_SUC_PREMIERE));
    CHECK(s.best_ref == 200);

    for (y = 0; y < 20; y++)
        for (x = 1; x < BF_COLS; x++)
            bf_debug_set_cell(g, x, y, BF_PIECE_TE);
    bf_debug_force_active(g, BF_PIECE_CARRE, 0, 4, 8);
    bf_debug_frames(g, 1, 0);
    bf_debug_frames(g, 50, BF_KEY_HARD);
    bf_debug_frames(g, 80, 0);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_OVER);
    CHECK(v.score > record0);
    titre = bf_over_titre(v.score, v.level, v.lines, v.best,
                          (record0 > 0 && v.score > record0) ? 1 : 0);
    CHECK(contains(titre, "Record") || contains(titre, "record"));
    bf_game_destroy(g);
}

static int proche(float a, float b) {
    float d = fabsf(a - b);
    float scale = fabsf(a);
    if (fabsf(b) > scale) scale = fabsf(b);
    if (d < 0.01f) return 1;
    return scale > 0.0f && d <= scale * 1.0e-5f;
}

static int rects_chevauchent(float ax, float ay, float aw, float ah,
                             float bx, float by, float bw, float bh) {
    if (aw <= 0.0f || ah <= 0.0f || bw <= 0.0f || bh <= 0.0f) return 0;
    if (ax + aw <= bx || bx + bw <= ax) return 0;
    if (ay + ah <= by || by + bh <= ay) return 0;
    return 1;
}

/* Cotes attendues : 18 % / 64 %, puis x mini et largeur réduite pour
   laisser environ 4u après le panneau gauche et avant le panneau droit. */
static void toast_fin_attendu(float W, float H, float *x, float *w) {
    BfPlayChrome pc;
    float u, gap, x0, x1, xmin, xmax;
    bf_play_chrome(W, H, &pc);
    u = bf_ui_unit(W, H);
    if (u < 0.7f) u = 0.7f;
    gap = 4.0f * u;
    xmin = pc.left.x + pc.left.w + gap;
    xmax = pc.right.x - gap;
    x0 = W * 0.18f;
    x1 = x0 + W * 0.64f;
    if (x0 >= xmin && x1 <= xmax) {
        if (x) *x = x0;
        if (w) *w = W * 0.64f;
        return;
    }
    if (x0 < xmin) x0 = xmin;
    if (x1 > xmax) x1 = xmax;
    if (x1 < x0) x1 = x0;
    if (x) *x = x0;
    if (w) *w = x1 - x0;
}

static void test_toast_fin(void) {
    /* Mac et Windows appellent ces helpers. Linux vérifie en plus les sommets
       dessinés dans linux/src/test_toast.c. Le bandeau 18u..50u est la zone
       du commentateur sur Mac et Windows ; Linux #28 ne le dessine pas. */
    static const float res[][2] = {
        {640.0f, 480.0f}, {960.0f, 640.0f}, {1024.0f, 768.0f}, {1280.0f, 800.0f},
        {1920.0f, 1080.0f}, {2560.0f, 1440.0f}, {3840.0f, 2160.0f}
    };
    int i;
    CHECK(bf_toast_fin_sans_chevauchement() == 1);
    CHECK(proche(BF_COM_BANDE_Y, 18.0f));
    CHECK(proche(BF_COM_BANDE_H, 32.0f));
    CHECK(proche(BF_TOAST_FIN_Y, 56.0f));
    CHECK(proche(BF_TOAST_FIN_H, 26.0f));
    CHECK(proche(BF_TOAST_FIN_X_FRAC, 0.18f));
    CHECK(proche(BF_TOAST_FIN_W_FRAC, 0.64f));
    CHECK(proche(BF_TOAST_FIN_GAP, 4.0f));
    CHECK(proche(bf_toast_fin_y(1.0f), 56.0f));
    CHECK(proche(bf_toast_fin_y(0.5f), 56.0f * 0.7f));
    /* 1920×1080 : 18 % / 64 % dégagent déjà les panneaux. */
    CHECK(proche(bf_toast_fin_x(1920.0f, 1080.0f), 1920.0f * 0.18f));
    CHECK(proche(bf_toast_fin_w(1920.0f, 1080.0f), 1920.0f * 0.64f));

    for (i = 0; i < 7; i++) {
        float W = res[i][0], H = res[i][1];
        float u = bf_ui_unit(W, H);
        float tx, ty, tw, th, ax, aw;
        BfPlayChrome pc;
        BfOverChrome oc;
        if (u < 0.7f) u = 0.7f;
        toast_fin_attendu(W, H, &ax, &aw);
        tx = bf_toast_fin_x(W, H);
        ty = bf_toast_fin_y(u);
        tw = bf_toast_fin_w(W, H);
        th = BF_TOAST_FIN_H * u;
        CHECK(proche(ty, 56.0f * u));
        CHECK(proche(tx, ax));
        CHECK(proche(tw, aw));
        CHECK(proche(th, 26.0f * u));
        bf_play_chrome(W, H, &pc);
        CHECK(tx + 0.01f >= pc.left.x + pc.left.w + 4.0f * u);
        CHECK(tx + tw <= pc.right.x - 4.0f * u + 0.01f);
        /* Aux résolutions larges, 18 % / 64 % restent inchangés. */
        if (W >= 1920.0f) {
            CHECK(proche(tx, W * 0.18f));
            CHECK(proche(tw, W * 0.64f));
        }
        CHECK(!rects_chevauchent(tx, ty, tw, th, 16.0f * u, BF_COM_BANDE_Y * u,
                                 W - 32.0f * u, BF_COM_BANDE_H * u));
        CHECK(!rects_chevauchent(tx, ty, tw, th, pc.left.x, pc.left.y, pc.left.w, pc.left.h));
        CHECK(!rects_chevauchent(tx, ty, tw, th, pc.right.x, pc.right.y, pc.right.w, pc.right.h));
        bf_over_chrome(W, H, &oc);
        CHECK(!rects_chevauchent(tx, ty, tw, th, oc.card.x, oc.card.y, oc.card.w, oc.card.h));
        if (oc.line.w > 0.0f)
            CHECK(!rects_chevauchent(tx, ty, tw, th, oc.line.x, oc.line.y, oc.line.w, oc.line.h));
    }
}

static void test_title_footer(void) {
    static const float res[][2] = {
        {640.0f, 400.0f}, {800.0f, 500.0f}, {960.0f, 640.0f}, {1024.0f, 640.0f},
        {1280.0f, 720.0f}, {1280.0f, 800.0f}, {1440.0f, 900.0f}, {1920.0f, 1080.0f},
        {2560.0f, 1440.0f}, {720.0f, 900.0f}, {500.0f, 800.0f}, {400.0f, 700.0f},
        {3840.0f, 2160.0f}
    };
    int i;
    /* NULL : aucun plantage. */
    bf_title_mode_rect(1280.0f, 800.0f, 0);
    bf_title_theme_rect(1280.0f, 800.0f, 0);
    bf_title_slogan_band(1280.0f, 800.0f, 0);

    for (i = 0; i < 13; i++) {
        float W = res[i][0], H = res[i][1];
        float u = bf_title_footer_u(W, H);
        BfRect slogan, mode, theme;
        float toast_y, toast_h;
        bf_title_slogan_band(W, H, &slogan);
        bf_title_mode_rect(W, H, &mode);
        bf_title_theme_rect(W, H, &theme);
        CHECK(u + 0.0001f >= BF_TITLE_FOOTER_U_MIN);
        CHECK(slogan.w > 8.0f && slogan.h > 8.0f);
        CHECK(mode.w > 8.0f && mode.h > 8.0f);
        CHECK(theme.w > 8.0f && theme.h > 8.0f);
        CHECK(slogan.x >= -0.01f && slogan.y >= -0.01f);
        CHECK(slogan.x + slogan.w <= W + 0.75f);
        CHECK(slogan.y + slogan.h <= H + 0.75f);
        CHECK(mode.x >= -0.01f && mode.y >= -0.01f);
        CHECK(mode.x + mode.w <= W + 0.75f);
        CHECK(mode.y + mode.h <= H + 0.75f);
        CHECK(theme.x + theme.w <= W + 0.75f);
        CHECK(theme.y + theme.h <= H + 0.75f);
        /* La bande slogan reste entièrement au-dessus de MODE et de THÈME. */
        CHECK(slogan.y + slogan.h <= mode.y + 0.01f);
        CHECK(slogan.y + slogan.h <= theme.y + 0.01f);
        CHECK(!rects_chevauchent(slogan.x, slogan.y, slogan.w, slogan.h,
                                 mode.x, mode.y, mode.w, mode.h));
        CHECK(!rects_chevauchent(slogan.x, slogan.y, slogan.w, slogan.h,
                                 theme.x, theme.y, theme.w, theme.h));
        CHECK(fabsf((slogan.y + slogan.h) - (mode.y - BF_TITLE_FOOTER_GAP * u)) < 0.05f ||
              slogan.y <= 8.0f * u + 0.05f);
        toast_y = bf_title_toast_y(W, H);
        toast_h = BF_TOAST_FIN_H * u;
        CHECK(toast_y + toast_h <= slogan.y + 0.05f);
        CHECK(!rects_chevauchent(bf_toast_fin_x(W, H), toast_y, bf_toast_fin_w(W, H), toast_h,
                                 slogan.x, slogan.y, slogan.w, slogan.h));
        CHECK(!rects_chevauchent(bf_toast_fin_x(W, H), toast_y, bf_toast_fin_w(W, H), toast_h,
                                 mode.x, mode.y, mode.w, mode.h));
    }
}

int main(void) {
    test_bios_et_textes();
    test_commentateur();
    test_succes();
    test_joual();
    test_coeur_reel();
    test_succes_partie();
    test_pause_record();
    test_toast_fin();
    test_title_footer();
    printf("%d checks creatif ok, %d echecs\n", oks, fails);
    return fails ? 1 : 0;
}
