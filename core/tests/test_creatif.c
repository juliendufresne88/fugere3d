/* Tests du chantier créatif: chaînes, commentateur, succès, easter egg joual. */
#include "blocfugeur.h"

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
    CHECK(bf_com_kind(&c) == BF_COM_FIN);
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
    CHECK(contains(bf_succes_nom(BF_SUC_HOLD), "Hold"));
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
    CHECK(bf_succes_event(&s, BF_EVT_HOLD, 1, 1000, 0, 9, 100) == BF_SUC_HOLD);
    for (id = 0; id < 10; id++)
        bf_succes_event(&s, BF_EVT_HARDDROP, 1, 1000, 0, 9, 100);
    CHECK(bf_succes_debloque(&s, BF_SUC_CHUTE));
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

int main(void) {
    test_bios_et_textes();
    test_commentateur();
    test_succes();
    test_joual();
    test_coeur_reel();
    printf("%d checks creatif ok, %d echecs\n", oks, fails);
    return fails ? 1 : 0;
}
