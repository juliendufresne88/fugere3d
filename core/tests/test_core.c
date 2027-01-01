#include "blocfugeur.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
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

static int contains_ci(const char *s, const char *part) {
    size_t n, m, i, j;
    if (!s || !part) return 0;
    n = strlen(s);
    m = strlen(part);
    if (m == 0) return 1;
    for (i = 0; i + m <= n; i++) {
        int ok = 1;
        for (j = 0; j < m; j++) {
            char a = s[i + j], b = part[j];
            if (a >= 'A' && a <= 'Z') a = (char)(a - 'A' + 'a');
            if (b >= 'A' && b <= 'Z') b = (char)(b - 'A' + 'a');
            if (a != b) {
                ok = 0;
                break;
            }
        }
        if (ok) return 1;
    }
    return 0;
}

static void test_strings(void) {
    int i, n = bf_script_count();
    CHECK(n > 40);
    CHECK(strcmp(bf_speech_line(BF_CHAR_SAM, BF_SPEECH_QUIP, 0), "J'ai eu du gaz dans l'œil") == 0);
    CHECK(contains(bf_speech_line(BF_CHAR_HUGO, BF_SPEECH_INTRO, 0), "Vanier"));
    CHECK(contains(bf_speech_line(BF_CHAR_HUGO, BF_SPEECH_INTRO, 1), "informaticien"));
    CHECK(contains(bf_speech_line(BF_CHAR_HUGO, BF_SPEECH_INTRO, 2), "Laurie"));
    CHECK(strcmp(bf_speech_line(BF_CHAR_MAXIME, BF_SPEECH_QUIP, 0), "Vapoteuse !") == 0);
    CHECK(strcmp(bf_speech_line(BF_CHAR_MAXIME, BF_SPEECH_QUIP, 4), "Badou, asti qu'un chicks, Badou, asti qu'un chicks") == 0);
    CHECK(strcmp(bf_speech_line(BF_CHAR_HELENE, BF_SPEECH_QUIP, 0), "Hélène, Hélène") == 0);
    CHECK(contains(bf_character_name(BF_CHAR_FILOU), "Milou"));
    CHECK(contains(bf_character_name(BF_CHAR_FILOU), "Milou"));
    CHECK(!contains(bf_character_name(BF_CHAR_FILOU), "Brochepoil"));
    CHECK(contains(bf_character_short_name(BF_CHAR_FILOU), "Milou"));
    CHECK(!contains(bf_character_short_name(BF_CHAR_FILOU), "Brochepoil"));
    CHECK(contains(bf_character_short_name(BF_CHAR_MAXIME), "Maxime"));
    CHECK(contains(bf_character_short_name(BF_CHAR_HELENE), "Hélène"));
    CHECK(bf_clamp_character(0) == BF_CHAR_HUGO);
    CHECK(bf_clamp_character(99) == BF_CHAR_HUGO);
    CHECK(bf_char_slot_who(0) == BF_CHAR_HUGO);
    CHECK(bf_char_slot_who(1) == BF_CHAR_MAXIME);
    CHECK(bf_char_slot_who(3) == BF_CHAR_FILOU);
    CHECK(bf_char_who_slot(BF_CHAR_FILOU) == 3);
    CHECK(bf_char_effect(BF_CHAR_MAXIME) != 0);
    CHECK(bf_char_effect(BF_CHAR_MAXIME)->reserved == 0);
    CHECK(bf_char_effect(BF_CHAR_FILOU)->reserved == 0);
    CHECK(contains(bf_character_role(BF_CHAR_FILOU), "poils durs"));
    CHECK(contains(bf_speech_line(BF_CHAR_OWEN, BF_SPEECH_INTRO, 0), "travailleur social"));
    CHECK(contains(bf_speech_line(BF_CHAR_HELENE, BF_SPEECH_QUIP, 1), "tourtière"));
    CHECK(bf_quip_count(BF_CHAR_HUGO) >= 4);
    CHECK(bf_quip_count(BF_CHAR_MAXIME) == 5);
    CHECK(bf_quip_count(BF_CHAR_SAM) == 6);
    CHECK(bf_face_count(BF_CHAR_HUGO) == 4);
    CHECK(bf_face_count(BF_CHAR_SAM) == 4);
    CHECK(contains(bf_ui(BF_UI_TITLE), "Bloc Fugère 3D"));
    CHECK(strcmp(bf_mode_name(BF_MODE_MORPHOMANIE), bf_mode_name(BF_MODE_TEMPETE)) != 0);
    for (i = 0; i < n; i++) {
        const char *s = bf_script_line(i);
        const char *p;
        CHECK(s != 0);
        if (!s) continue;
        CHECK(!contains_ci(s, "tetris"));
        CHECK(!contains_ci(s, "tintin"));
        CHECK(!contains_ci(s, "snowy"));
        p = s;
        while (*p) {
            uint32_t cp = bf_utf8_next(&p);
            uint8_t rows[8];
            int known;
            if (cp == 0) break;
            known = bf_glyph_rows(cp, rows);
            if (!known) fprintf(stderr, "  glyphe manquant U+%04X dans: %s\n", cp, s);
            CHECK(known);
        }
    }
    {
        uint8_t rows[8];
        int k;
        CHECK(bf_glyph_rows(' ', rows));
        CHECK(rows[0] == 0 && rows[4] == 0);
        CHECK(bf_glyph_rows('A', rows));
        CHECK(rows[1] != 0 || rows[2] != 0);
        CHECK(bf_glyph_rows(0xE9, rows)); /* é */
        CHECK(rows[0] != 0);
        for (k = '0'; k <= '9'; k++) CHECK(bf_glyph_rows((uint32_t)k, rows));
    }
    CHECK(strcmp(bf_over_narration(),
                 "Hélène arrive avec la fourchette. Les p'tits plats sont chauds.") == 0);
    CHECK(strcmp(bf_over_helene_line(),
                 "C'est correct, mon grand, mange un peu, on recommence.") == 0);
    CHECK(strcmp(bf_speech_line(BF_CHAR_HELENE, BF_SPEECH_OVER, 0),
                 bf_over_helene_line()) == 0);
    /* Les répliques aléatoires existantes ne changent pas. */
    CHECK(strcmp(bf_speech_line(BF_CHAR_HELENE, BF_SPEECH_QUIP, 2),
                 "C'est correct, mon grand. Mange un peu, on recommence.") == 0);
    {
        const char *over[2];
        int oi;
        over[0] = bf_over_narration();
        over[1] = bf_over_helene_line();
        for (oi = 0; oi < 2; oi++) {
            const char *p = over[oi];
            while (*p) {
                uint32_t cp = bf_utf8_next(&p);
                uint8_t rows[8];
                if (cp == 0) break;
                CHECK(bf_glyph_rows(cp, rows));
            }
        }
    }
    /* Q quitte le jeu : le libellé ne doit plus dire « retour au menu ». */
    CHECK(strcmp(bf_ui(BF_UI_QUITMENU), "Q : quitter le jeu") == 0);
    CHECK(!contains(bf_ui(BF_UI_QUITMENU), "retour au menu"));
    CHECK(contains(bf_ui(BF_UI_SKIP_HINT), "Échap"));
    {
        int id;
        for (id = 0; id < BF_UI_COUNT; id++) {
            const char *s = bf_ui(id);
            const char *p;
            CHECK(s != 0 && s[0] != 0);
            p = s;
            while (*p) {
                uint32_t cp = bf_utf8_next(&p);
                uint8_t rows[8];
                if (cp == 0) break;
                if (!bf_glyph_rows(cp, rows))
                    fprintf(stderr, "  glyphe UI manquant U+%04X dans: %s\n", cp, s);
                CHECK(bf_glyph_rows(cp, rows));
            }
        }
    }
}

static void test_mesh_math_fly(void) {
    int need = bf_mesh_rounded_cube(0, 0);
    BfVert *v;
    int n, i, bad_n = 0, bad_w = 0;
    float m[16], view[16], proj[16], eye[3], target[3], up[3];
    BfFly fly;
    BfParticle ps[64];
    CHECK(need > 100);
    v = (BfVert *)calloc((size_t)need, sizeof(BfVert));
    n = bf_mesh_rounded_cube(v, need);
    CHECK(n == need);
    for (i = 0; i < n; i++) {
        float ln;
        if (fabsf(v[i].x) > 0.52f || fabsf(v[i].y) > 0.52f || fabsf(v[i].z) > 0.52f) bad_n++;
        ln = sqrtf(v[i].nx * v[i].nx + v[i].ny * v[i].ny + v[i].nz * v[i].nz);
        if (fabsf(ln - 1.0f) > 0.05f) bad_n++;
        if (v[i].nx * v[i].x + v[i].ny * v[i].y + v[i].nz * v[i].z < 0.05f) bad_n++;
    }
    CHECK(bad_n == 0);
    for (i = 0; i + 2 < n; i += 3) {
        float cx = (v[i].x + v[i + 1].x + v[i + 2].x) / 3.0f;
        float cy = (v[i].y + v[i + 1].y + v[i + 2].y) / 3.0f;
        float cz = (v[i].z + v[i + 1].z + v[i + 2].z) / 3.0f;
        float e1x = v[i + 1].x - v[i].x, e1y = v[i + 1].y - v[i].y, e1z = v[i + 1].z - v[i].z;
        float e2x = v[i + 2].x - v[i].x, e2y = v[i + 2].y - v[i].y, e2z = v[i + 2].z - v[i].z;
        float nx = e1y * e2z - e1z * e2y;
        float ny = e1z * e2x - e1x * e2z;
        float nz = e1x * e2y - e1y * e2x;
        if (nx * cx + ny * cy + nz * cz <= 0) bad_w++;
    }
    CHECK(bad_w == 0);
    free(v);

    bf_mat4_trs(m, 2, 3, 4, 0, 0, 0, 1, 1, 1);
    CHECK(fabsf(m[12] - 2) < 1e-4f && fabsf(m[13] - 3) < 1e-4f && fabsf(m[14] - 4) < 1e-4f);
    eye[0] = 0;
    eye[1] = 0;
    eye[2] = 8;
    target[0] = target[1] = target[2] = 0;
    up[0] = 0;
    up[1] = 1;
    up[2] = 0;
    bf_mat4_look_at(view, eye, target, up);
    bf_mat4_perspective(proj, 50, 1.6f, 0.1f, 100);
    {
        float p[4] = {0, 0, 0, 1};
        float vp[4], clip[4];
        int r;
        for (r = 0; r < 4; r++)
            vp[r] = view[r] * p[0] + view[4 + r] * p[1] + view[8 + r] * p[2] + view[12 + r] * p[3];
        CHECK(vp[2] < -1.0f);
        for (r = 0; r < 4; r++)
            clip[r] = proj[r] * vp[0] + proj[4 + r] * vp[1] + proj[8 + r] * vp[2] + proj[12 + r] * vp[3];
        CHECK(fabsf(clip[3]) > 0.1f);
        CHECK(fabsf(clip[0] / clip[3]) < 0.05f);
        CHECK(clip[2] / clip[3] > 0.0f && clip[2] / clip[3] < 1.0f);
    }

    bf_fly_init(&fly, 4, 2, BF_PIECE_TE, 3);
    CHECK(fly.z == 0);
    {
        int burst = 0;
        int steps;
        float z0 = fly.z;
        for (steps = 0; steps < 40 && !burst; steps++) burst = bf_fly_step(&fly, 0.02f);
        CHECK(burst == 1);
        CHECK(fly.z > z0 + 1.0f);
    }
    memset(ps, 0, sizeof(ps));
    CHECK(bf_particle_burst(ps, 64, 0, 1, 0, 1, 0, 0, 7, 20) == 20);
    for (i = 0; i < 20; i++) CHECK(ps[i].vz > 0);
    {
        float life = ps[0].life;
        float vy = ps[0].vy;
        bf_particle_integrate(ps, 64, 0.05f);
        CHECK(ps[0].life < life);
        CHECK(ps[0].vy < vy);
    }
}

static void test_music(void) {
    BfTone a[8], b[8];
    int n1, n2, i, saw = 0, noise = 0;
    float f0 = 0, f1 = 0, f2 = 0;
    n1 = bf_music_tones(3, BF_MODE_CLASSIQUE, 4, 0, a, 8);
    n2 = bf_music_tones(3, BF_MODE_CLASSIQUE, 4, 0, b, 8);
    CHECK(n1 > 0 && n1 == n2);
    CHECK(memcmp(a, b, (size_t)n1 * sizeof(BfTone)) == 0);
    for (i = 0; i < n1; i++) CHECK(a[i].freq >= 40.0f && a[i].freq <= 2000.0f);
    n1 = bf_stinger_tones(BF_CHAR_MAXIME, 0, a, 8);
    for (i = 0; i < n1; i++) {
        if (a[i].wave == BF_WAVE_SAW) saw++;
        if (a[i].wave == BF_WAVE_NOISE) noise++;
    }
    CHECK(saw >= 2 && noise >= 1);
    n1 = bf_stinger_tones(BF_CHAR_OWEN, 0, a, 8);
    CHECK(n1 >= 3);
    f0 = a[0].freq;
    f1 = a[1].freq;
    f2 = a[2].freq;
    CHECK(fabsf(f1 / f0 - 1.26f) < 0.05f);
    CHECK(fabsf(f2 / f0 - 1.50f) < 0.05f);
    CHECK(bf_stinger_tones(BF_CHAR_FILOU, 1, a, 8) > 0);
    CHECK(bf_music_style_count() == 25);
    CHECK(bf_music_base_bpm(2) == 92);
    CHECK(bf_music_base_bpm(4) != bf_music_base_bpm(8));
    CHECK(strcmp(bf_music_style_name(24), "Aleatoire") == 0);
    CHECK(strcmp(bf_music_style_name(0), "Puce") == 0);
    CHECK(strcmp(bf_music_style_name(14), "Trance") == 0);
    CHECK(strcmp(bf_music_style_name(23), "Trip-hop") == 0);
    CHECK(strcmp(bf_music_style_slug(2), "hip-hop") == 0);
    n1 = bf_music_tones(0, 8, 0, 0, a, 8);
    saw = 0;
    for (i = 0; i < n1; i++)
        if (a[i].wave == BF_WAVE_KICK) saw++;
    CHECK(saw == 0);
    n1 = bf_music_tones(0, 5, 0, 0, a, 8);
    saw = 0;
    for (i = 0; i < n1; i++)
        if (a[i].freq < 100.0f && a[i].wave != BF_WAVE_KICK) saw++;
    CHECK(saw >= 1);
    n2 = bf_music_tones(0, 2, 4, 0, b, 8);
    noise = 0;
    for (i = 0; i < n2; i++)
        if (b[i].wave == BF_WAVE_NOISE) noise++;
    CHECK(noise >= 1);
}

static float render_peak(BfGame *g, int frames) {
    static float buf[4096 * 2];
    float pk = 0;
    int done = 0, i;
    while (done < frames) {
        int n = frames - done > 4096 ? 4096 : frames - done;
        bf_audio_render(g, 48000, n);
        bf_audio_read(g, buf, n);
        for (i = 0; i < n * 2; i++) pk = fabsf(buf[i]) > pk ? fabsf(buf[i]) : pk;
        done += n;
    }
    return pk;
}


static void fill_catalog_all(void) {
    int i;
    bf_music_catalog_clear();
    for (i = 0; i < BF_MUSIC_MAX_LOOPS; i++) bf_music_catalog_add(i);
}

static void test_menu_music_shuffle(void) {
    BfGame *g;
    BfOptions o;
    int i, a, b, st;
    fill_catalog_all();
    g = bf_game_create(11);
    bf_options_default(&o);
    o.music_on = 1;
    o.volume = 10;
    o.style = 5;
    bf_game_apply_options(g, &o);
    bf_music_ensure_loop(g);
    CHECK(bf_music_catalog_count() == 96);
    CHECK(bf_music_file_loop(g) == 0);
    a = bf_music_file_index(g);
    CHECK(a >= 0 && a < BF_MUSIC_MAX_LOOPS);
    for (i = 0; i < 40; i++) {
        b = a;
        bf_music_notify_track_ended(g);
        a = bf_music_file_index(g);
        CHECK(a >= 0 && a < BF_MUSIC_MAX_LOOPS);
        CHECK(a != b);
    }
    bf_debug_begin_play(g);
    bf_music_ensure_loop(g);
    a = bf_music_file_index(g);
    CHECK(a >= 0 && bf_music_loop_style(a) == 5);
    CHECK(bf_music_file_loop(g) == 0);
    for (i = 0; i < 12; i++) {
        b = a;
        bf_music_notify_track_ended(g);
        a = bf_music_file_index(g);
        CHECK(bf_music_loop_style(a) == 5);
        CHECK(a != b);
    }
    bf_game_click(g, BF_HIT_PAUSE);
    CHECK(fabsf(bf_music_file_gain(g) - 1.0f) < 1e-4f);
    CHECK(bf_music_file_loop(g) == 0);
    a = bf_music_file_index(g);
    bf_music_notify_track_ended(g);
    CHECK(bf_music_file_index(g) != a);
    bf_game_destroy(g);
    g = bf_game_create(3);
    bf_options_default(&o);
    o.music_on = 0;
    o.volume = 10;
    bf_game_apply_options(g, &o);
    CHECK(bf_music_file_gain(g) == 0.0f);
    bf_game_hover(g, BF_HIT_START);
    CHECK(render_peak(g, 48000) > 0.01f);
    bf_game_destroy(g);
    (void)st;
}

static void test_music_files(void) {
    BfGame *g;
    BfOptions o;
    int st, a, ids[8], n;
    fill_catalog_all();
    g = bf_game_create(7);
    bf_options_default(&o);
    o.music_on = 1;
    o.volume = 10;
    o.style = 0;
    bf_game_apply_options(g, &o);
    bf_music_ensure_loop(g);
    /* Au titre, le menu enchaîne toutes les boucles (pas seulement le style de partie). */
    CHECK(bf_music_file_index(g) >= 0 && bf_music_file_index(g) < BF_MUSIC_MAX_LOOPS);
    CHECK(bf_music_file_loop(g) == 0);
    for (st = 0; st < BF_MUSIC_STYLE_FILE_COUNT; st++) {
        o.style = st;
        bf_game_apply_options(g, &o);
        bf_debug_begin_play(g);
        bf_music_ensure_loop(g);
        a = bf_music_file_index(g);
        CHECK(a >= 0 && bf_music_loop_style(a) == st);
        n = bf_music_collect_loops(st, ids, 8);
        CHECK(n == 4);
        CHECK(bf_music_file_loop(g) == 0);
    }
    o.style = BF_MUSIC_STYLE_RANDOM;
    bf_game_apply_options(g, &o);
    bf_debug_begin_play(g);
    bf_music_ensure_loop(g);
    a = bf_music_file_index(g);
    CHECK(a >= 0 && a < BF_MUSIC_MAX_LOOPS);
    o.style = 3;
    bf_game_apply_options(g, &o);
    bf_debug_begin_play(g);
    bf_debug_set_level(g, 0);
    CHECK(fabsf(bf_music_file_rate(g) - 1.0f) < 1e-4f);
    bf_debug_set_level(g, 10);
    CHECK(fabsf(bf_music_file_rate(g) - 1.20f) < 1e-4f);
    bf_debug_set_level(g, 29);
    CHECK(fabsf(bf_music_file_rate(g) - 1.40f) < 1e-4f);
    bf_debug_fill_row(g, 14, 1);
    bf_debug_set_cell(g, 0, 14, 1);
    if (bf_stack_high(g)) CHECK(fabsf(bf_music_file_rate(g) - 1.40f * 1.32f) < 1e-3f);
    CHECK(fabsf(bf_music_file_gain(g) - 1.0f) < 1e-4f);
    o.volume = 5;
    bf_game_apply_options(g, &o);
    CHECK(fabsf(bf_music_file_gain(g) - 0.5f) < 1e-4f);
    o.music_on = 0;
    bf_game_apply_options(g, &o);
    CHECK(bf_music_file_gain(g) == 0.0f);
    bf_game_destroy(g);

    /* Fichier manquant : la puce procédurale joue, même si ext_music est demandé. */
    bf_music_catalog_clear();
    g = bf_game_create(9);
    bf_options_default(&o);
    o.music_on = 1;
    o.volume = 10;
    o.voice_on = 0;
    o.style = 6;
    bf_game_apply_options(g, &o);
    bf_debug_begin_play(g);
    bf_game_set_external_music(g, 1);
    CHECK(bf_music_file_index(g) == -1);
    CHECK(render_peak(g, 48000) > 0.01f);
    bf_game_destroy(g);
    /* Nouvelle partie, catalogue rempli + ext_music : silence de la synthèse. */
    fill_catalog_all();
    g = bf_game_create(9);
    bf_options_default(&o);
    o.music_on = 1;
    o.volume = 10;
    o.voice_on = 0;
    o.style = 6;
    bf_game_apply_options(g, &o);
    bf_debug_begin_play(g);
    bf_music_ensure_loop(g);
    bf_game_set_external_music(g, 1);
    CHECK(bf_music_file_index(g) >= 0);
    CHECK(render_peak(g, 48000) < 1e-6f);
    bf_game_set_external_music(g, 0);
    CHECK(render_peak(g, 48000) > 0.01f);
    bf_game_destroy(g);
    bf_music_catalog_clear();
}

static int mock_exists(const char *rel, void *ctx) {
    const char *list = (const char *)ctx;
    const char *p;
    size_t n;
    if (!rel || !list) return 0;
    n = strlen(rel);
    p = list;
    while (*p) {
        const char *nl = strchr(p, '\n');
        size_t m = nl ? (size_t)(nl - p) : strlen(p);
        if (m == n && memcmp(p, rel, n) == 0) return 1;
        p = nl ? nl + 1 : p + m;
        if (!nl) break;
    }
    return 0;
}

static void test_music_v3_loader(void) {
    char path[160];
    int ids[BF_MUSIC_MAX_LOOPS], n, i, a, b, last;
    BfGame *g;
    BfOptions o;
    const char *v3 =
        "korobeiniki/03-hip-hop-v1.flac\n"
        "korobeiniki/03-hip-hop-v2.flac\n"
        "fee-dragee/03-hip-hop-v1.mp3\n"
        "fee-dragee/03-hip-hop-v2.m4a\n"
        "korobeiniki/01-puce-v1.flac\n";
    const char *legacy =
        "01-guitare-electrique.flac\n"
        "02-hip-hop.mp3\n"
        "13-folklore.m4a\n";

    CHECK(bf_music_loop_id(2, 0, 0) == 8);
    CHECK(bf_music_loop_style(8) == 2);
    CHECK(bf_music_loop_tune(8) == 0);
    CHECK(bf_music_loop_variant(8) == 0);
    CHECK(bf_music_v3_relpath(8, path, 160));
    CHECK(strcmp(path, "korobeiniki/03-hip-hop-v1") == 0);
    CHECK(bf_music_v3_relpath(bf_music_loop_id(2, 1, 1), path, 160));
    CHECK(strcmp(path, "fee-dragee/03-hip-hop-v2") == 0);
    CHECK(strcmp(bf_music_tune_folder(0), "korobeiniki") == 0);
    CHECK(strcmp(bf_music_tune_folder(1), "fee-dragee") == 0);

    n = bf_music_scan(mock_exists, (void *)v3);
    CHECK(n == 5);
    CHECK(bf_music_catalog_is_v3() == 1);
    CHECK(bf_music_style_has_file(2) == 1);
    CHECK(bf_music_style_has_file(0) == 1);
    CHECK(bf_music_style_has_file(5) == 0);
    CHECK(bf_music_collect_loops(2, ids, BF_MUSIC_MAX_LOOPS) == 4);
    CHECK(bf_music_collect_loops(-1, ids, BF_MUSIC_MAX_LOOPS) == 5);

    /* Repli 01-13 si aucun fichier v3. */
    n = bf_music_scan(mock_exists, (void *)legacy);
    CHECK(n == 3);
    CHECK(bf_music_catalog_is_v3() == 0);
    CHECK(bf_music_style_has_file(1) == 1); /* guitare */
    CHECK(bf_music_style_has_file(2) == 1);
    CHECK(bf_music_style_has_file(13) == 1);
    CHECK(bf_music_style_has_file(0) == 0);
    CHECK(bf_music_loop_relpath(4, path, 160));
    CHECK(strcmp(path, "01-guitare-electrique") == 0);

    /* Jamais la même boucle deux fois de suite dès qu'il y en a au moins 2. */
    fill_catalog_all();
    g = bf_game_create(42);
    bf_options_default(&o);
    o.music_on = 1;
    o.volume = 8;
    o.style = 24;
    bf_game_apply_options(g, &o);
    bf_music_ensure_loop(g);
    last = bf_music_file_index(g);
    CHECK(last >= 0);
    for (i = 0; i < 80; i++) {
        bf_music_notify_track_ended(g);
        a = bf_music_file_index(g);
        CHECK(a >= 0 && a != last);
        last = a;
    }
    /* Style choisi : uniquement ses 4 boucles. */
    o.style = 11;
    bf_game_apply_options(g, &o);
    bf_debug_begin_play(g);
    bf_music_ensure_loop(g);
    a = bf_music_file_index(g);
    CHECK(bf_music_loop_style(a) == 11);
    for (i = 0; i < 16; i++) {
        b = a;
        bf_music_notify_track_ended(g);
        a = bf_music_file_index(g);
        CHECK(bf_music_loop_style(a) == 11);
        CHECK(a != b);
    }
    bf_game_destroy(g);
    bf_music_catalog_clear();
    /* Sans fichier : pas de boucle, puce procédurale. */
    g = bf_game_create(1);
    CHECK(bf_music_file_index(g) == -1);
    bf_game_destroy(g);
}

static void test_characters(void) {
    BfPart parts[80];
    int who, n, i, white = 0, tan = 0, black = 0;
    for (who = BF_CHAR_HUGO; who <= BF_CHAR_HELENE; who++) {
        n = bf_character_parts(who, BF_POSE_TALK, 0.4f, 0.2f, 0, parts, 80);
        CHECK(n >= 8);
        for (i = 0; i < n; i++) {
            CHECK(parts[i].sx > 0 && parts[i].sy > 0 && parts[i].sz > 0);
        }
    }
    n = bf_character_parts(BF_CHAR_FILOU, BF_POSE_TALK, 0.2f, 0, 1, parts, 80);
    for (i = 0; i < n; i++) {
        if (parts[i].r > 0.9f && parts[i].g > 0.9f && parts[i].b > 0.85f) white++;
        if (parts[i].r > 0.6f && parts[i].r < 0.85f && parts[i].g > 0.35f && parts[i].g < 0.6f && parts[i].b < 0.4f)
            tan++;
        if (parts[i].r < 0.15f && parts[i].g < 0.15f && parts[i].b < 0.15f) black++;
    }
    CHECK(white >= 1 && tan >= 1 && black >= 1);
    n = bf_character_parts(BF_CHAR_SAM, BF_POSE_FLY, 0, 0, 2, parts, 80);
    {
        int found = 0;
        for (i = 0; i < n; i++)
            if (parts[i].r > 0.9f && parts[i].g > 0.3f && parts[i].g < 0.6f && parts[i].b < 0.2f && parts[i].x > -1.0f)
                found++;
        CHECK(found >= 1);
    }
    n = bf_character_parts(BF_CHAR_SAM, BF_POSE_FLY, 1.2f, 1.0f, 3, parts, 80);
    {
        int found = 0;
        for (i = 0; i < n; i++)
            if (parts[i].r > 0.9f && parts[i].g > 0.3f && parts[i].g < 0.6f && parts[i].b < 0.2f && parts[i].x < -2.0f &&
                parts[i].y > 3.0f)
                found++;
        CHECK(found >= 1);
    }
}

static void test_rules(void) {
    BfGame *g;
    BfView v;
    int i, x, y, xs[4], ys[4];
    static const int expect_g[11] = {48, 43, 38, 33, 28, 23, 18, 13, 8, 6, 5};
    CHECK(bf_gravity_frames(0) == 48);
    for (i = 0; i <= 8; i++) CHECK(bf_gravity_frames(i) == expect_g[i]);
    CHECK(bf_gravity_frames(9) == 6);
    CHECK(bf_gravity_frames(10) == 5 && bf_gravity_frames(12) == 5);
    CHECK(bf_gravity_frames(13) == 4 && bf_gravity_frames(15) == 4);
    CHECK(bf_gravity_frames(16) == 3 && bf_gravity_frames(18) == 3);
    CHECK(bf_gravity_frames(19) == 2 && bf_gravity_frames(28) == 2);
    CHECK(bf_gravity_frames(29) == 1 && bf_gravity_frames(80) == 1);
    CHECK(bf_line_score(1, 0) == 40);
    CHECK(bf_line_score(2, 0) == 100);
    CHECK(bf_line_score(3, 0) == 300);
    CHECK(bf_line_score(4, 0) == 1200);
    CHECK(bf_line_score(4, 9) == 12000);
    CHECK(bf_line_score(1, 5) == 40 * 6);
    for (i = 0; i <= 9; i++) {
        int want = i * 10 + 10;
        int alt = i * 10 - 50;
        if (alt < 100) alt = 100;
        if (want > alt) want = alt;
        CHECK(bf_first_level_lines(i) == want);
    }
    CHECK(bf_nes_apply(3, 1, 0) == 3);
    CHECK(bf_nes_apply(7, 4, 0) == 4);
    CHECK(bf_nes_apply(2, 5, 2) == 5);
    CHECK(bf_nes_apply(2, 2, 2) == 2);
    {
        uint32_t s = 99;
        int seen[7] = {0};
        int prev = -1;
        for (i = 0; i < 400; i++) {
            int p = bf_nes_pick(&s, prev);
            CHECK(p >= 0 && p < 7);
            seen[p]++;
            prev = p;
        }
        for (i = 0; i < 7; i++) CHECK(seen[i] > 0);
    }
    {
        uint32_t s = 1;
        int last = -1, seen[6] = {0};
        for (i = 0; i < 300; i++) {
            int p = bf_pick_no_repeat(&s, 6, last);
            CHECK(p >= 0 && p < 6);
            CHECK(p != last);
            seen[p]++;
            last = p;
        }
        for (i = 0; i < 6; i++) CHECK(seen[i] > 0);
    }
    g = bf_game_create(3);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_TITLE);
    CHECK(v.start_level == 0);
    bf_game_tick(g, BF_KEY_RIGHT, 40);
    bf_view(g, &v);
    CHECK(v.start_level == 1);
    bf_game_tick(g, 0, 20);
    bf_game_tick(g, BF_KEY_OK, 40);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_INTRO);
    CHECK(v.speech_who == BF_CHAR_HUGO);
    bf_game_tick(g, 0, 20);
    bf_game_tick(g, BF_KEY_BACK, 40);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_PLAY);
    CHECK(v.level == 1);
    CHECK(v.hold == 0 && v.next1 == 0);
    CHECK(v.next0 >= 1 && v.next0 <= 7);
    {
        int y0 = v.active_y, x0 = v.active_x;
        bf_debug_frames(g, 4, BF_KEY_HOLD);
        bf_view(g, &v);
        CHECK(v.hold == 0);
        CHECK(v.active_x == x0);
        CHECK(v.active_y == y0);
    }
    bf_debug_force_active(g, BF_PIECE_BARRE, 0, 3, 10);
    bf_debug_frames(g, 1, BF_KEY_LEFT);
    bf_view(g, &v);
    CHECK(v.active_x == 2);
    bf_debug_frames(g, 15, BF_KEY_LEFT);
    bf_view(g, &v);
    CHECK(v.active_x == 2);
    bf_debug_frames(g, 1, BF_KEY_LEFT);
    bf_view(g, &v);
    CHECK(v.active_x == 1);
    bf_debug_force_active(g, BF_PIECE_BARRE, 0, 0, 10);
    bf_debug_frames(g, 1, 0);
    bf_debug_frames(g, 1, BF_KEY_LEFT);
    bf_view(g, &v);
    CHECK(v.active_x == 0);
    bf_debug_force_active(g, BF_PIECE_BARRE, 1, 7, 5);
    bf_debug_frames(g, 1, 0);
    bf_debug_frames(g, 1, BF_KEY_ROT_CW);
    bf_view(g, &v);
    CHECK(v.active_rot == 2); /* kick au mur droit */
    bf_active_cells(g, xs, ys);
    for (i = 0; i < 4; i++) CHECK(xs[i] >= 0 && xs[i] < 10 && ys[i] >= 0 && ys[i] < 20);
    bf_debug_set_level(g, 0);
    bf_debug_force_active(g, BF_PIECE_CARRE, 0, 3, 12);
    bf_debug_frames(g, 2, BF_KEY_SOFT);
    bf_view(g, &v);
    CHECK(v.active_y == 11);
    CHECK(v.score == 0);
    bf_game_destroy(g);

    g = bf_game_create(8);
    bf_debug_set_start_level(g, 0);
    bf_debug_begin_play(g);
    bf_debug_set_lines(g, 9);
    bf_debug_fill_row(g, 0, BF_PIECE_TE);
    for (x = 0; x < 9; x++) bf_debug_set_cell(g, x, 1, BF_PIECE_BARRE);
    bf_debug_resolve(g);
    bf_view(g, &v);
    CHECK(v.score == 40);
    CHECK(v.level == 1);
    CHECK(bf_board(g, 9, 0) == 0);
    CHECK(bf_debug_count_cells(g) == 9);
    CHECK(v.speech_who == BF_CHAR_HUGO || v.speech_who == BF_CHAR_SAM || v.speech_who == BF_CHAR_OWEN || v.speech_who == BF_CHAR_HELENE);
    bf_game_destroy(g);

    g = bf_game_create(9);
    bf_debug_begin_play(g);
    bf_debug_set_level(g, 0);
    bf_debug_set_lines(g, 0);
    bf_debug_fill_row(g, 0, BF_PIECE_ESSE);
    bf_debug_fill_row(g, 1, BF_PIECE_ESSE);
    bf_debug_resolve(g);
    bf_view(g, &v);
    CHECK(v.score == 100);
    CHECK(bf_debug_count_cells(g) == 0);
    bf_game_destroy(g);

    for (i = 0; i <= 9; i++) {
        g = bf_game_create(20 + (uint32_t)i);
        bf_debug_set_start_level(g, i);
        bf_debug_begin_play(g);
        bf_view(g, &v);
        CHECK(v.level == i);
        bf_debug_set_lines(g, bf_first_level_lines(i) - 1);
        bf_debug_fill_row(g, 0, BF_PIECE_ZEDE);
        bf_debug_resolve(g);
        bf_view(g, &v);
        CHECK(v.level == i + 1);
        bf_game_destroy(g);
    }
    {
        float e0[3], e1[3], t[3], u[3], fov;
        g = bf_game_create(1);
        bf_debug_set_shake(g, 0);
        bf_camera_look(g, e0, t, u, &fov);
        bf_debug_set_shake(g, 1);
        bf_camera_look(g, e1, t, u, &fov);
        CHECK(e0[2] > 10);
        CHECK(fabsf(e0[0] - e1[0]) > 0.01f || fabsf(e0[1] - e1[1]) > 0.01f);
        bf_audio_render(g, 22050, 4096);
        {
            float buf[8192];
            int s, loud = 0;
            CHECK(bf_audio_read(g, buf, 4096) == 4096);
            for (s = 0; s < 8192; s++) {
                CHECK(buf[s] <= 1.0f && buf[s] >= -1.0f);
                if (fabsf(buf[s]) > 0.005f) loud = 1;
            }
            CHECK(loud == 1);
        }
        bf_game_destroy(g);
    }

    /* Rotation horaire et anti-horaire, avec décalage au mur (wall kick). */
    g = bf_game_create(42);
    bf_debug_begin_play(g);
    bf_debug_set_level(g, 0);
    bf_debug_force_active(g, BF_PIECE_TE, 0, 4, 10);
    bf_debug_frames(g, 1, 0);
    bf_debug_frames(g, 1, BF_KEY_ROT_CW);
    bf_view(g, &v);
    CHECK(v.active_rot == 1);
    bf_debug_frames(g, 1, 0);
    bf_debug_frames(g, 1, BF_KEY_ROT_CCW);
    bf_view(g, &v);
    CHECK(v.active_rot == 0);
    bf_debug_force_active(g, BF_PIECE_BARRE, 1, 0, 10);
    bf_debug_frames(g, 1, 0);
    bf_debug_frames(g, 1, BF_KEY_ROT_CW);
    bf_view(g, &v);
    CHECK(v.active_rot == 2);
    bf_active_cells(g, xs, ys);
    for (i = 0; i < 4; i++) CHECK(xs[i] >= 0 && xs[i] < 10 && ys[i] >= 0 && ys[i] < 20);
    {
        int maxx = -1;
        for (i = 0; i < 4; i++) if (xs[i] > maxx) maxx = xs[i];
        CHECK(maxx >= 1); /* kick : la barre horizontale n'est pas sortie à gauche */
    }
    bf_game_destroy(g);

    /* Descente rapide style NES (Espace / BF_KEY_HARD) : 1/2 G constant,
       pas de verrou instantané, +1 point par case compté au verrou. */
    g = bf_game_create(43);
    bf_debug_begin_play(g);
    bf_debug_set_level(g, 0);
    bf_debug_force_active(g, BF_PIECE_CARRE, 0, 3, 12);
    bf_debug_frames(g, 1, 0);
    bf_view(g, &v);
    {
        int y0 = v.active_y;
        int score0 = v.score;
        int last_y, steps = 0, f;
        bf_debug_frames(g, 2, BF_KEY_HARD);
        bf_view(g, &v);
        CHECK(v.active_on == 1);
        CHECK(v.active_y == y0 - 1);
        CHECK(v.score == score0); /* points uniquement au verrou */
        last_y = v.active_y;
        /* Une case toutes les 2 images, jamais de téléportation, jusqu'au verrou (ARE). */
        for (f = 0; f < 80 && v.active_on; f++) {
            bf_debug_frames(g, 1, BF_KEY_HARD);
            bf_view(g, &v);
            if (v.active_on && v.active_y != last_y) {
                CHECK(v.active_y == last_y - 1);
                last_y = v.active_y;
                steps++;
            }
        }
        CHECK(v.active_on == 0);
        CHECK(steps >= 1);
        CHECK(v.score >= score0 + steps + 1);
        CHECK(bf_debug_count_cells(g) >= 4);
        CHECK(v.next0 >= 1 && v.next0 <= 7);
    }
    bf_game_destroy(g);

    /* Triple et quadruple, barème classique 300 / 1200 au niveau 0. */
    g = bf_game_create(44);
    bf_debug_begin_play(g);
    bf_debug_set_level(g, 0);
    bf_debug_set_lines(g, 0);
    bf_debug_fill_row(g, 0, BF_PIECE_TE);
    bf_debug_fill_row(g, 1, BF_PIECE_TE);
    bf_debug_fill_row(g, 2, BF_PIECE_TE);
    bf_debug_resolve(g);
    bf_view(g, &v);
    CHECK(v.score == 300);
    CHECK(bf_debug_count_cells(g) == 0);
    bf_game_destroy(g);

    g = bf_game_create(45);
    bf_debug_begin_play(g);
    bf_debug_set_level(g, 0);
    bf_debug_set_lines(g, 0);
    bf_debug_fill_row(g, 0, BF_PIECE_BARRE);
    bf_debug_fill_row(g, 1, BF_PIECE_BARRE);
    bf_debug_fill_row(g, 2, BF_PIECE_BARRE);
    bf_debug_fill_row(g, 3, BF_PIECE_BARRE);
    bf_debug_resolve(g);
    bf_view(g, &v);
    CHECK(v.score == 1200);
    CHECK(v.lines >= 4);
    CHECK(bf_debug_count_cells(g) == 0);
    bf_game_destroy(g);

    /* Pause / reprise. */
    g = bf_game_create(46);
    bf_debug_begin_play(g);
    bf_game_tick(g, 0, 16);
    bf_game_tick(g, BF_KEY_PAUSE, 40);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_PAUSE);
    bf_game_tick(g, 0, 16);
    bf_game_tick(g, BF_KEY_PAUSE, 40);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_PLAY);
    bf_game_destroy(g);

    /* Fin de partie : le puits bloque l'apparition. */
    g = bf_game_create(47);
    bf_debug_begin_play(g);
    for (y = 0; y < 20; y++) {
        for (x = 1; x < 10; x++) bf_debug_set_cell(g, x, y, BF_PIECE_TE);
    }
    bf_debug_force_active(g, BF_PIECE_CARRE, 0, 4, 8);
    bf_debug_frames(g, 1, 0);
    /* Descente rapide NES jusqu'au verrou, puis ARE + apparition bloquée. */
    bf_debug_frames(g, 50, BF_KEY_HARD);
    bf_debug_frames(g, 80, 0);
    bf_view(g, &v);
    CHECK(v.phase == BF_PHASE_OVER);
    bf_game_destroy(g);

    (void)y;
}

static void test_fuzz(void) {
    int game;
    for (game = 0; game < 25; game++) {
        BfGame *g = bf_game_create(1000u + (uint32_t)game * 17u);
        uint32_t rng = 1000u + (uint32_t)game * 99u;
        int t;
        bf_game_tick(g, BF_KEY_OK, 16);
        bf_game_tick(g, 0, 16);
        bf_game_tick(g, BF_KEY_BACK, 16);
        for (t = 0; t < 250; t++) {
            rng = rng * 1664525u + 1013904223u;
            bf_game_tick(g, rng & 0x7FFu, 16);
            if (bf_debug_check(g) != 0) {
                fprintf(stderr, "invariant %d partie %d tick %d\n", bf_debug_check(g), game, t);
                CHECK(0);
                break;
            }
        }
        bf_game_destroy(g);
    }
}

static void test_title_art(void) {
    static BfArtRect a[BF_TITLE_ART_MAX + 8], b[BF_TITLE_ART_MAX + 8];
    static const float times[] = {0.0f, 0.4f, 1.7f, 3.0f, 7.25f, 13.6f, 77.7f, 1000.0f};
    int ti, i;
    for (ti = 0; ti < (int)(sizeof(times) / sizeof(times[0])); ti++) {
        int n = bf_title_art(times[ti], a, BF_TITLE_ART_MAX);
        int n2 = bf_title_art(times[ti], b, BF_TITLE_ART_MAX);
        int accent = 0, gray = 0, blue = 0, green = 0, bad = 0;
        CHECK(n > 500);
        CHECK(n <= BF_TITLE_ART_MAX);
        CHECK(n == n2);
        CHECK(memcmp(a, b, sizeof(BfArtRect) * (size_t)n) == 0); /* même t, même dessin */
        for (i = 0; i < n; i++) {
            const BfArtRect *r = &a[i];
            if (!(r->w > 0.0f && r->h > 0.0f && r->a > 0.0f && r->a <= 1.0f)) bad++;
            if (!(r->r >= 0.0f && r->r <= 1.0f && r->g >= 0.0f && r->g <= 1.0f && r->b >= 0.0f && r->b <= 1.0f)) bad++;
            if (r->x < -20.0f || r->y < -70.0f || r->x + r->w > BF_TITLE_ART_W + 20.0f || r->y + r->h > BF_TITLE_ART_H + 20.0f) bad++;
            if (r->tint == BF_ART_TINT_ACCENT) accent++;
            if (r->tint == BF_ART_TINT_NONE && r->a < 0.9f && r->r > 0.45f && r->r == r->g && r->b >= r->r) gray++;
            if (r->b > 0.85f && r->r < 0.40f) blue++; /* bleu, cyan ou turquoise */
            if (r->g > 0.75f && r->r < 0.65f && r->b < 0.45f) green++; /* vert S ou vert pomme */
        }
        CHECK(bad == 0);
        CHECK(accent == 0);  /* « BLOC » et la boucane restent blancs, sans teinte d'accent */
        CHECK(gray > 300);   /* bouffées de boucane blanc translucide */
        if (times[ti] > 2.5f && times[ti] < 13.0f) {
            CHECK(blue > 5); /* blocs bleus et verts du 3D, posés */
            CHECK(green > 5);
        }
    }
    /* animation basée sur le temps : deux instants différents donnent deux dessins différents */
    {
        int n1 = bf_title_art(3.0f, a, BF_TITLE_ART_MAX);
        int n2 = bf_title_art(3.25f, b, BF_TITLE_ART_MAX);
        CHECK(n1 != n2 || memcmp(a, b, sizeof(BfArtRect) * (size_t)n1) != 0);
    }
    /* la limite est respectée, rien n'est écrit au-delà */
    memset(a, 0x5A, sizeof(a));
    CHECK(bf_title_art(2.0f, a, 10) == 10);
    {
        const unsigned char *p = (const unsigned char *)&a[10];
        int clean = 1;
        for (i = 0; i < (int)sizeof(BfArtRect); i++)
            if (p[i] != 0x5A) clean = 0;
        CHECK(clean);
    }
    CHECK(bf_title_art(1.0f, NULL, 50) == 0);
    CHECK(bf_title_art(1.0f, a, 0) == 0);
    /* Le titre officiel s'écrit Fugère, avec l'accent grave. */
    CHECK(contains(bf_ui(BF_UI_TITLE), "Bloc Fugère 3D"));
}

static void test_portraits(void) {
    static uint32_t px[BF_PORTRAIT_W * BF_FIGURE_H];
    static BfArtQuad q[BF_VOXEL_QUADS_MAX];
    BfFaceMood m;
    int who, i, n, n2, bad = 0;
    for (who = BF_CHAR_HUGO; who <= BF_CHAR_HELENE; who++) {
        int filled = 0;
        bf_face_mood_make(who, BF_FACE_TALK, 1.3f, 0.48f, &m);
        CHECK(bf_portrait_pixels(&m, 0, px, BF_PORTRAIT_H) == BF_PORTRAIT_H);
        for (i = 0; i < BF_PORTRAIT_W * BF_PORTRAIT_H; i++) filled += px[i] != 0;
        CHECK(filled > 150);
        CHECK(bf_portrait_pixels(&m, 1, px, BF_FIGURE_H) == BF_FIGURE_H);
        n = bf_voxel_figure(&m, 1, 100, 100, 3, 0.4f, 0.2f, 1, q, BF_VOXEL_QUADS_MAX);
        CHECK(n > 300 && n < BF_VOXEL_QUADS_MAX);
    }
    /* Hugo : mullet brun, iris bleu-gris, plus de casque ni blond dore. Sam reste blond pale. */
    {
        static uint32_t a[BF_PORTRAIT_W * BF_PORTRAIT_H], b[BF_PORTRAIT_W * BF_PORTRAIT_H];
        uint32_t iris, hair, found_hair = 0, found_iris = 0;
        int i;
        bf_face_mood_make(BF_CHAR_HUGO, BF_FACE_IDLE, 0.5f, 0.48f, &m);
        bf_portrait_pixels(&m, 0, a, BF_PORTRAIT_H);
        bf_face_mood_make(BF_CHAR_SAM, BF_FACE_IDLE, 0.5f, 0.48f, &m);
        bf_portrait_pixels(&m, 0, b, BF_PORTRAIT_H);
        CHECK(b[9 * BF_PORTRAIT_W + 5] == 0xFFF2E2A8u);                   /* Sam blond pâle */
        for (i = 0; i < BF_PORTRAIT_W * BF_PORTRAIT_H; i++) {
            if (a[i] == 0xFFD9A02Au || a[i] == 0xFFE6C84Au) found_hair = 2; /* ancien blond / casque */
            if (a[i] == 0xFF6B3D1Eu || a[i] == 0xFF8A5428u || a[i] == 0xFF3E2210u) found_hair = 1;
            if (a[i] == 0xFF8AA6B4u) found_iris = 1;
        }
        CHECK(found_hair == 1);
        CHECK(found_iris == 1);
        (void)iris; (void)hair;
        /* Bio Hugo et Sam remplies. Hugo s'appelle « Hugo Poudy » partout, y compris le libellé court. */
        {
            const BfCharBio *bio = bf_char_bio(BF_CHAR_HUGO);
            CHECK(bio != 0);
            CHECK(contains(bio->full_name, "Hugo Poudy"));
            CHECK(!contains(bio->full_name, "Fugère"));
            CHECK(contains(bio->name_big, "POUDY"));
            CHECK(bio->title == 0 || bio->title[0] == 0);
            CHECK(bio->line_n == 4);
            CHECK(contains(bio->lines[0], "Vanier") && contains(bio->lines[0], "jumeau"));
            CHECK(contains(bio->lines[1], "informaticien"));
            CHECK(contains(bio->lines[2], "Laurie") && contains(bio->lines[2], "portrait"));
            CHECK(contains(bio->lines[3], "casque"));
            CHECK(!contains(bio->lines[0], "Kata") && !contains(bio->lines[1], "mullet"));
            CHECK(strcmp(bf_character_name(BF_CHAR_HUGO), "Hugo Poudy") == 0);
            CHECK(strcmp(bf_character_short_name(BF_CHAR_HUGO), "Hugo Poudy") == 0);
            CHECK(contains(bf_speech_line(BF_CHAR_HUGO, BF_SPEECH_INTRO, 0), "Hugo Poudy"));
            CHECK(contains(bf_speech_line(BF_CHAR_HUGO, BF_SPEECH_INTRO, 0), "Vanier"));
            CHECK(contains(bf_speech_line(BF_CHAR_HUGO, BF_SPEECH_INTRO, 2), "portrait"));
            CHECK(!contains(bf_speech_line(BF_CHAR_HUGO, BF_SPEECH_INTRO, 2), "le Port"));
            CHECK(!contains(bf_speech_line(BF_CHAR_HUGO, BF_SPEECH_INTRO, 0), "Poudy Fugère"));
            bio = bf_char_bio(BF_CHAR_SAM);
            CHECK(bio != 0);
            CHECK(strcmp(bio->full_name, "Sam le Toucan Fugère, alias Julien") == 0);
            CHECK(strcmp(bio->name_big, "Sam le Toucan Fugère, alias Julien") == 0);
            CHECK(bio->title == 0 || bio->title[0] == 0);
            CHECK(bio->line_n == 3);
            CHECK(contains(bio->lines[0], "Vanier") && contains(bio->lines[1], "gaz") && contains(bio->lines[2], "toucan"));
            CHECK(!contains(bio->lines[0], "pompiste") && !contains(bio->lines[1], "vélos") && !contains(bio->lines[2], "garage"));
            CHECK(strcmp(bf_character_name(BF_CHAR_SAM), "Sam le Toucan Fugère, alias Julien") == 0);
            CHECK(strcmp(bf_character_name(BF_CHAR_MAXIME), "Maxime Fugère") == 0);
            CHECK(strcmp(bf_char_bio(BF_CHAR_MAXIME)->full_name, "Maxime Fugère") == 0);
            CHECK(bf_char_bio(BF_CHAR_MAXIME)->line_n == 3);
            CHECK(contains(bf_char_bio(BF_CHAR_MAXIME)->lines[0], "Honda Prelude"));
            CHECK(strcmp(bf_character_name(BF_CHAR_HELENE), "Hélène Latra") == 0);
            CHECK(strcmp(bf_char_bio(BF_CHAR_HELENE)->full_name, "Hélène Latra") == 0);
            CHECK(bf_char_bio(BF_CHAR_HELENE)->line_n == 4);
            CHECK(contains(bf_char_bio(BF_CHAR_HELENE)->lines[0], "Sous-ministre"));
            CHECK(contains(bf_char_bio(BF_CHAR_HELENE)->lines[1], "tourtière"));
            CHECK(bf_char_bio(BF_CHAR_OWEN)->title[0] == 0);
            CHECK(bf_char_bio(BF_CHAR_OWEN)->line_n == 4);
            CHECK(contains(bf_char_bio(BF_CHAR_OWEN)->lines[0], "père"));
            CHECK(!contains(bf_char_bio(BF_CHAR_OWEN)->lines[0], "trente") && !contains(bf_char_bio(BF_CHAR_OWEN)->lines[0], "plus tard"));
            CHECK(bf_char_bio(BF_CHAR_FILOU)->line_n == 2);
            CHECK(contains(bf_char_bio(BF_CHAR_FILOU)->lines[0], "Fox terrier"));
            CHECK(strcmp(bf_character_short_name(BF_CHAR_SAM), "Sam") == 0);
            CHECK(contains(bf_speech_line(BF_CHAR_SAM, BF_SPEECH_INTRO, 0), "alias Julien"));
            CHECK(contains(bf_speech_line(BF_CHAR_SAM, BF_SPEECH_INTRO, 0), "Hugo Poudy"));
        }
    }
    n = bf_menu_heads(2.0f, 0, 0, 600, 380, 0, 0, 0, q, BF_VOXEL_QUADS_MAX);
    n2 = bf_menu_heads(2.0f, 0, 0, 600, 380, 0, 0, 0, q, BF_VOXEL_QUADS_MAX);
    CHECK(n > 1000 && n == n2);
    n = bf_menu_fall(5.0f, 1024, 666, 1, 80.0f, q, BF_VOXEL_QUADS_MAX);
    CHECK(n > 500);
    for (i = 0; i < n; i++) {
        if (q[i].r < 0 || q[i].r > 1 || q[i].g < 0 || q[i].g > 1 || q[i].b < 0 || q[i].b > 1) bad++;
        if (q[i].a < 0 || q[i].a > 1) bad++;
    }
    CHECK(bad == 0);
    bf_face_mood_make(BF_CHAR_OWEN, BF_FACE_TALK, 3.0f, 0.48f, &m);
    CHECK(bf_speaker_head(&m, 1.0f, -1.0f, 0, 0, 200, 300, q, BF_VOXEL_QUADS_MAX) > 300);
    CHECK(bf_speaker_head(&m, 5.0f, 1.0f, 0, 0, 200, 300, q, BF_VOXEL_QUADS_MAX) == 0);
    CHECK(bf_ui_glow(0.1f) >= 0 && bf_ui_glow(0.1f) <= 1 && bf_ui_glow(0.1f) != bf_ui_glow(0.6f));
}


static void test_scores_and_layout(void) {
    BfScores s;
    BfGame *g;
    BfPlayChrome pc;
    char path[256];
    const char *tmp = "/tmp/bf-scores-test.txt";
    snprintf(path, sizeof(path), "%s", tmp);
    remove(path);

    bf_scores_clear(&s);
    CHECK(bf_scores_add(&s, 0) == 0);
    CHECK(bf_scores_add(&s, 120) == 1);
    CHECK(bf_scores_add(&s, 50) == 1);
    CHECK(bf_scores_add(&s, 200) == 1);
    CHECK(bf_scores_add(&s, 120) == 1);
    CHECK(s.n == 3);
    CHECK(s.entries[0] == 200 && s.entries[1] == 120 && s.entries[2] == 50);
    CHECK(s.best == 200);
    CHECK(bf_scores_save(path, &s) == 1);
    bf_scores_clear(&s);
    CHECK(bf_scores_load(path, &s) == 1);
    CHECK(s.best == 200 && s.n == 3 && s.entries[0] == 200);
    remove(path);

    g = bf_game_create(1);
    bf_game_apply_scores(g, &s);
    {
        BfView v;
        bf_view(g, &v);
        CHECK(v.best == 200);
    }
    bf_game_set_speech_audio_ms(g, 4321);
    {
        BfOptions o;
        bf_game_read_options(g, &o);
        o.voice_on = 1;
        o.volume = 10;
        bf_game_apply_options(g, &o);
        CHECK(fabsf(bf_voice_gain(g) - 1.0f) < 1e-4f);
        o.volume = 4;
        bf_game_apply_options(g, &o);
        CHECK(fabsf(bf_voice_gain(g) - 0.62f) < 1e-3f);
        o.voice_on = 0;
        bf_game_apply_options(g, &o);
        CHECK(bf_voice_gain(g) == 0.0f);
        o.voice_on = 1;
        o.volume = 10;
        bf_game_apply_options(g, &o);
        bf_game_set_voice_busy(g, 1);
        CHECK(fabsf(bf_music_file_gain(g) - 0.22f) < 1e-3f);
        bf_game_set_voice_busy(g, 0);
    }
    bf_game_destroy(g);

    bf_play_chrome(1280, 800, &pc);
    CHECK(pc.style.w > 1 && pc.pause.w > 1);
    CHECK(pc.style.x + pc.style.w < pc.field.x);
    CHECK(pc.pause.x > pc.field.x + pc.field.w - 1.0f);
    CHECK(pc.keys.h > 10 && pc.keys.y > pc.style.y + pc.style.h);
    CHECK(pc.right.w <= 142.0f * pc.u + 0.5f);
    CHECK(pc.right.y + pc.right.h < 800.0f - 12.0f * pc.u - 8.0f);
    CHECK(pc.right.y + pc.right.h > pc.next.y + pc.next.h + 50.0f * pc.u);
    CHECK(pc.field.y <= 12.0f * pc.u + 1.0f);
    CHECK(pc.field.y + pc.field.h >= 800.0f - 12.0f * pc.u - 1.0f);
    CHECK(pc.field.h > 800.0f * 0.85f);

    {
        BfIntroChrome ic;
        BfPauseChrome zc;
        BfOverChrome oc;
        bf_intro_chrome(1280, 800, &ic);
        CHECK(ic.style.x > 0 && ic.pause.x > ic.style.x);
        CHECK(ic.skip.x + ic.skip.w < 1280.0f);
        CHECK(ic.bar.y > 400.0f);
        bf_pause_chrome(1280, 800, &zc);
        CHECK(fabsf((zc.card.x + zc.card.w * 0.5f) - 640.0f) < 2.0f);
        CHECK(zc.resume.w > 100 && zc.style.y > zc.menu.y);
        CHECK(zc.top_style.w > 1 && zc.top_pause.w > 1);
        CHECK(zc.top_style.x < zc.top_pause.x);
        bf_over_chrome(1280, 800, &oc);
        CHECK(fabsf(oc.replay.y - oc.menu.y) < 0.5f);
        CHECK(fabsf(oc.replay.h - oc.menu.h) < 0.5f);
        CHECK(oc.replay.x < oc.menu.x);
        CHECK(oc.replay.w > 10 && fabsf(oc.replay.w - oc.menu.w) < 0.5f);
        CHECK(oc.quit.w > 40 && oc.quit.y > oc.replay.y);
        CHECK(zc.quit.w > 40 && zc.quit.y >= zc.options.y + zc.options.h - 1.0f);
        CHECK(ic.quit.w > 40 && ic.quit.x + ic.quit.w <= ic.skip.x + 0.1f);
    }
    /* Quitter le jeu : présent dans chaque menu, clic et Q. */
    {
        BfGame *qg = bf_game_create(7);
        BfHit hits[64];
        int n, i, found;
        BfOptions opt;
        bf_options_default(&opt);
        bf_game_apply_options(qg, &opt);
        /* titre */
        n = bf_ui_hits(qg, 1280, 800, hits, 64);
        found = 0;
        for (i = 0; i < n; i++) if (hits[i].id == BF_HIT_QUIT && hits[i].w > 20 && hits[i].h > 10) found = 1;
        CHECK(found);
        bf_game_click(qg, BF_HIT_QUIT);
        CHECK(bf_game_wants_quit(qg) == 1);
        bf_game_clear_quit(qg);
        CHECK(bf_game_wants_quit(qg) == 0);
        bf_game_tick(qg, BF_KEY_QUITMENU, 16);
        CHECK(bf_game_wants_quit(qg) == 1);
        bf_game_clear_quit(qg);
        /* options */
        bf_game_click(qg, BF_HIT_OPTIONS);
        n = bf_ui_hits(qg, 1280, 800, hits, 64);
        found = 0;
        for (i = 0; i < n; i++) if (hits[i].id == BF_HIT_QUIT) found = 1;
        CHECK(found);
        bf_game_click(qg, BF_HIT_CLOSE);
        /* pause / over / intro via start */
        bf_game_click(qg, BF_HIT_START);
        {
            BfView v; bf_view(qg, &v);
            if (v.phase == BF_PHASE_INTRO) {
                n = bf_ui_hits(qg, 1280, 800, hits, 64);
                found = 0;
                for (i = 0; i < n; i++) if (hits[i].id == BF_HIT_QUIT) found = 1;
                CHECK(found);
            }
        }
        bf_game_destroy(qg);
    }
    /* Tremblement 1.4×, ondulation, bulle : même t = même résultat (pas de dt doublé). */
    {
        float ox1, oy1, ox2, oy2, ox3, oy3, ox4, oy4;
        float hx = 200.0f, hy = 120.0f;
        bf_ui_brick_offset(hx, hy, -20000.0f, -20000.0f, 1.00f, &ox1, &oy1);
        bf_ui_brick_offset(hx, hy, -20000.0f, -20000.0f, 1.00f, &ox2, &oy2);
        CHECK(fabsf(ox1 - ox2) < 0.001f && fabsf(oy1 - oy2) < 0.001f);
        bf_ui_brick_offset(hx, hy, -20000.0f, -20000.0f, 1.40f, &ox3, &oy3);
        CHECK(fabsf(ox3 - ox1) > 0.2f || fabsf(oy3 - oy1) > 0.2f);
        /* Souris proche : la bulle pousse en plus du tremblement. */
        bf_ui_brick_offset(hx, hy, hx + 8.0f, hy, 1.70f, &ox1, &oy1);
        bf_ui_brick_offset(hx, hy, hx + 8.0f, hy, 1.90f, &ox2, &oy2);
        bf_ui_brick_offset(hx, hy, -20000.0f, -20000.0f, 1.90f, &ox3, &oy3);
        /* Après un pas, l'offset avec souris s'écarte du repos plus que sans souris. */
        (void)ox4; (void)oy4;
        CHECK(fabsf(ox2 - hx) + fabsf(oy2 - hy) > 0.5f);
    }
    /* Menu STYLE ouvert : des milliers de briques vivent en même temps.
       Aucune de celles sous le curseur ne doit être réinitialisée (scintillement). */
    {
        enum { N = 4000, FR = 45 };
        float ox, oy, min_d, max_d, cx, cy;
        int i, f, near_n;
        bf_ui_brick_repel_mode(1);
        cx = 20000.0f + 40.0f * 18.0f;
        cy = 20000.0f + 25.0f * 18.0f;
        min_d = 1.0e9f;
        max_d = 0.0f;
        near_n = 0;
        for (f = 0; f < FR; f++) {
            float t = 300.0f + (float)f * 0.016f;
            for (i = 0; i < N; i++) {
                float hx = 20000.0f + (float)(i % 80) * 18.0f;
                float hy = 20000.0f + (float)(i / 80) * 18.0f;
                float dist;
                bf_ui_brick_offset(hx, hy, cx, cy, t, &ox, &oy);
                if (f != FR - 1) continue;
                dist = sqrtf((hx - cx) * (hx - cx) + (hy - cy) * (hy - cy));
                /* Sous le curseur la poussée n'a pas de direction : on ne mesure
                   que les briques proches, là où la bulle doit vraiment déplacer. */
                if (dist > 8.0f && dist < 40.0f) {
                    float d = fabsf(ox - hx) + fabsf(oy - hy);
                    if (d < min_d) min_d = d;
                    if (d > max_d) max_d = d;
                    near_n++;
                }
            }
        }
        CHECK(near_n >= 8);
        CHECK(max_d > 25.0f);
        /* Une brique réinitialisée ne s'est écartée que d'un pas (~1 px + tremblement). */
        CHECK(min_d > 18.0f);
        bf_ui_brick_repel_mode(0);
    }
    CHECK(pc.next.x > pc.right.x + 8.0f);
    CHECK(pc.next.x + pc.next.w < pc.right.x + pc.right.w - 8.0f);
    CHECK(pc.next.y > pc.right.y + 80.0f);
}

static int rect_live(BfRect a) { return a.w > 1.0f && a.h > 1.0f; }

static int rect_overlap(BfRect a, BfRect b) {
    if (!rect_live(a) || !rect_live(b)) return 0;
    return a.x < b.x + b.w - 0.75f && b.x < a.x + a.w - 0.75f
        && a.y < b.y + b.h - 0.75f && b.y < a.y + a.h - 0.75f;
}

static int rect_onscreen(BfRect a, float W, float H) {
    if (!rect_live(a)) return 1;
    return a.x >= -0.75f && a.y >= -0.75f && a.x + a.w <= W + 0.75f && a.y + a.h <= H + 0.75f;
}

static int rect_inside(BfRect a, BfRect card) {
    if (!rect_live(a)) return 1;
    return a.x >= card.x - 0.75f && a.y >= card.y - 0.75f
        && a.x + a.w <= card.x + card.w + 0.75f
        && a.y + a.h <= card.y + card.h + 0.75f;
}

static int phase_of(const BfGame *g) {
    BfView v;
    bf_view(g, &v);
    return v.phase;
}

static int dead_hit(int id) {
    return id == BF_HIT_VOL_UP || id == BF_HIT_STYLE_PREV || id == BF_HIT_STYLE_NEXT || id == BF_HIT_FULL;
}

static void test_menu_correctifs(void) {
    static const float res[][2] = {
        {800, 500}, {1024, 640}, {1280, 800}, {1440, 900}, {1920, 1080}, {2880, 1800}
    };
    int ri;
    BfGame *g;
    CHECK(BF_DD_VISIBLE == 8);
    CHECK(BF_DD_COUNT == 25);
    CHECK(BF_DD_COUNT == BF_MUSIC_STYLE_COUNT);

    g = bf_game_create(21);
    for (ri = 0; ri < 6; ri++) {
        float W = res[ri][0], H = res[ri][1];
        BfTitleChrome tc;
        BfOptionsChrome oc;
        BfPauseChrome zc;
        BfIntroChrome ic;
        BfPlayChrome pc;
        BfDropChrome dc;
        BfRect anchor, box[32];
        BfHit hits[96];
        int n, i, j, bad_over, bad_off, nb;
        char tag[64];
        bf_title_chrome(W, H, &tc);
        bf_options_chrome(W, H, &oc);
        bf_pause_chrome(W, H, &zc);
        bf_intro_chrome(W, H, &ic);
        bf_play_chrome(W, H, &pc);
        CHECK(fabsf(tc.u - bf_ui_unit(W, H)) < 0.001f);
        CHECK(fabsf(oc.u - bf_ui_unit(W, H)) < 0.001f);
        CHECK(oc.style_n == BF_DD_COUNT);
        CHECK(rect_inside(tc.quit, tc.card));
        CHECK(rect_inside(oc.close, oc.card));
        CHECK(rect_inside(oc.quit, oc.card));
        CHECK(rect_onscreen(tc.card, W, H));
        CHECK(rect_onscreen(oc.card, W, H));
        CHECK(rect_onscreen(oc.close, W, H));
        CHECK(rect_onscreen(oc.quit, W, H));
        CHECK(tc.play.w + 0.05f >= tc.drop.w);
        CHECK(tc.play.w + 0.05f >= tc.options.w);
        CHECK(tc.play.w + 0.05f >= tc.quit.w);
        CHECK(tc.play.w > tc.music.w + 1.0f);
        CHECK(tc.play.w > tc.voice.w + 1.0f);
        CHECK(tc.play.w > tc.level[0].w + 1.0f);
        nb = 0;
        box[nb++] = tc.drop;
        box[nb++] = tc.play;
        box[nb++] = tc.options;
        box[nb++] = tc.music;
        box[nb++] = tc.voice;
        box[nb++] = tc.quit;
        for (i = 0; i < 10; i++) box[nb++] = tc.level[i];
        for (i = 0; i < 6; i++) box[nb++] = tc.char_cell[i];
        bad_over = 0;
        bad_off = 0;
        for (i = 0; i < nb; i++) {
            if (!rect_onscreen(box[i], W, H) || !rect_inside(box[i], tc.card)) {
                fprintf(stderr, "  titre %.0fx%.0f rect %d hors carte/ecran (%.1f,%.1f %.1fx%.1f) carte (%.1f,%.1f %.1fx%.1f)\n",
                        W, H, i, box[i].x, box[i].y, box[i].w, box[i].h,
                        tc.card.x, tc.card.y, tc.card.w, tc.card.h);
                bad_off++;
            }
            for (j = i + 1; j < nb; j++) if (rect_overlap(box[i], box[j])) {
                fprintf(stderr, "  titre %.0fx%.0f chevauche %d et %d\n", W, H, i, j);
                bad_over++;
            }
        }
        CHECK(bad_off == 0);
        CHECK(bad_over == 0);
        n = bf_ui_hits(g, W, H, hits, 96);
        CHECK(n > 8);
        bad_over = 0;
        bad_off = 0;
        for (i = 0; i < n; i++) {
            BfRect hr;
            hr.x = hits[i].x; hr.y = hits[i].y; hr.w = hits[i].w; hr.h = hits[i].h;
            if (dead_hit(hits[i].id)) bad_off++;
            if (!rect_onscreen(hr, W, H)) {
                fprintf(stderr, "  hit %.0fx%.0f id %d hors ecran\n", W, H, hits[i].id);
                bad_off++;
            }
            for (j = i + 1; j < n; j++) {
                BfRect oth;
                oth.x = hits[j].x; oth.y = hits[j].y; oth.w = hits[j].w; oth.h = hits[j].h;
                if (rect_overlap(hr, oth)) {
                    fprintf(stderr, "  hits %.0fx%.0f %d et %d se chevauchent\n", W, H, hits[i].id, hits[j].id);
                    bad_over++;
                }
            }
        }
        CHECK(bad_off == 0);
        CHECK(bad_over == 0);
        bf_dropdown_anchor(BF_PHASE_TITLE, W, H, &anchor);
        CHECK(fabsf(anchor.x - tc.drop.x) < 0.05f && fabsf(anchor.y - tc.drop.y) < 0.05f);
        CHECK(fabsf(anchor.w - tc.drop.w) < 0.05f && fabsf(anchor.h - tc.drop.h) < 0.05f);
        bf_dropdown_anchor(BF_PHASE_PAUSE, W, H, &anchor);
        CHECK(fabsf(anchor.x - zc.style.x) < 0.05f && fabsf(anchor.y - zc.style.y) < 0.05f);
        CHECK(fabsf(anchor.w - zc.style.w) < 0.05f && fabsf(anchor.h - zc.style.h) < 0.05f);
        bf_dropdown_anchor(BF_PHASE_INTRO, W, H, &anchor);
        CHECK(fabsf(anchor.x - ic.style.x) < 0.05f && fabsf(anchor.y - ic.style.y) < 0.05f);
        bf_dropdown_anchor(BF_PHASE_PLAY, W, H, &anchor);
        CHECK(fabsf(anchor.x - pc.style.x) < 0.05f && fabsf(anchor.y - pc.style.y) < 0.05f);
        CHECK(fabsf(anchor.w - pc.style.w) < 0.05f && fabsf(anchor.h - pc.style.h) < 0.05f);
        bf_dropdown_chrome(W, H, &anchor, 0, &dc);
        CHECK(dc.visible == BF_DD_VISIBLE);
        CHECK(dc.count == BF_DD_COUNT);
        CHECK(rect_onscreen(dc.box, W, H));
        snprintf(tag, sizeof(tag), "%.0fx%.0f", W, H);
        (void)tag;
    }

    /* Échap (BACK / CLOSE) ferme Options sans les rouvrir au tick suivant. */
    bf_game_click(g, BF_HIT_OPTIONS);
    CHECK(phase_of(g) == BF_PHASE_TITLE);
    {
        BfView v;
        bf_view(g, &v);
        CHECK(v.options_open == 1);
    }
    bf_game_tick(g, BF_KEY_BACK, 16);
    {
        BfView v;
        bf_view(g, &v);
        CHECK(v.options_open == 0);
        CHECK(v.phase == BF_PHASE_TITLE);
    }
    bf_game_tick(g, 0, 16);
    {
        BfView v;
        bf_view(g, &v);
        CHECK(v.options_open == 0);
    }
    bf_game_click(g, BF_HIT_OPTIONS);
    bf_game_click(g, BF_HIT_CLOSE);
    bf_game_tick(g, 0, 16);
    {
        BfView v;
        bf_view(g, &v);
        CHECK(v.options_open == 0);
        CHECK(v.phase == BF_PHASE_TITLE);
    }

    /* Espace et Entrée arrivent tous deux en BF_KEY_OK : même effet. */
    {
        BfGame *a = bf_game_create(22);
        BfGame *b = bf_game_create(22);
        BfGame *q = bf_game_create(23);
        bf_game_tick(a, BF_KEY_OK, 16);
        bf_game_tick(b, BF_KEY_OK, 16);
        CHECK(phase_of(a) == phase_of(b));
        CHECK(phase_of(a) == BF_PHASE_INTRO);
        bf_game_set_focus(q, BF_HIT_QUIT);
        bf_game_tick(q, BF_KEY_OK, 16);
        CHECK(bf_game_wants_quit(q) == 1);
        CHECK(phase_of(q) == BF_PHASE_TITLE);
        bf_game_destroy(a);
        bf_game_destroy(b);
        bf_game_destroy(q);
    }

    /* Liste STYLE : touches, constantes, clic extérieur sans lancer la partie. */
    bf_game_click(g, BF_HIT_STYLE_MENU);
    {
        BfView v;
        int sel, i, id, guard, back;
        bf_view(g, &v);
        CHECK(v.style_dd_open == 1);
        CHECK(v.phase == BF_PHASE_TITLE);
        sel = v.style_dd_sel;
        bf_game_tick(g, 0, 16);
        bf_game_tick(g, BF_KEY_SOFT, 16);
        bf_view(g, &v);
        CHECK(v.style_dd_open == 1);
        CHECK(v.style_dd_sel == sel + 1);
        bf_game_tick(g, 0, 16);
        bf_game_tick(g, BF_KEY_UP, 16);
        bf_view(g, &v);
        CHECK(v.style_dd_sel == sel);
        bf_game_tick(g, 0, 16);
        bf_game_tick(g, BF_KEY_OK, 16);
        bf_view(g, &v);
        CHECK(v.style_dd_open == 0);
        CHECK(v.phase == BF_PHASE_TITLE);
        bf_game_click(g, BF_HIT_STYLE_MENU);
        for (i = 0; i < 40; i++) bf_game_click(g, BF_HIT_DROP_DOWN);
        bf_view(g, &v);
        CHECK(v.style_dd_scroll == BF_DD_COUNT - BF_DD_VISIBLE);
        CHECK(bf_game_dropdown_outside_click(g) == 1);
        bf_view(g, &v);
        CHECK(v.style_dd_open == 0);
        CHECK(v.phase == BF_PHASE_TITLE);
        CHECK(bf_game_wants_quit(g) == 0);
        CHECK(bf_game_dropdown_outside_click(g) == 0);
        bf_game_click(g, BF_HIT_STYLE_MENU);
        id = bf_game_focus_step(g, 1280, 800, 1);
        CHECK(id == BF_HIT_STYLE_MENU || id == BF_HIT_DROP_UP || id == BF_HIT_DROP_DOWN
              || (id >= BF_HIT_STYLE_ITEM0 && id < BF_HIT_STYLE_ITEM0 + BF_DD_COUNT));
        bf_game_dropdown_outside_click(g);
        bf_game_set_focus(g, 0);
        id = bf_game_focus_step(g, 1280, 800, 1);
        CHECK(id != 0);
        back = 0;
        guard = 0;
        while (guard++ < 80) {
            int n = bf_game_focus_step(g, 1280, 800, 1);
            if (n == id) { back = 1; break; }
        }
        CHECK(back == 1);
    }
    bf_game_destroy(g);

    /* Phases : les hits morts ne réapparaissent pas. */
    g = bf_game_create(24);
    {
        BfHit hits[96];
        int n, i, phase;
        n = bf_ui_hits(g, 1280, 800, hits, 96);
        for (i = 0; i < n; i++) CHECK(!dead_hit(hits[i].id));
        bf_game_click(g, BF_HIT_OPTIONS);
        n = bf_ui_hits(g, 1280, 800, hits, 96);
        for (i = 0; i < n; i++) CHECK(!dead_hit(hits[i].id));
        bf_game_click(g, BF_HIT_CLOSE);
        bf_game_click(g, BF_HIT_START);
        CHECK(phase_of(g) == BF_PHASE_INTRO);
        n = bf_ui_hits(g, 1280, 800, hits, 96);
        for (i = 0; i < n; i++) CHECK(!dead_hit(hits[i].id));
        bf_game_click(g, BF_HIT_SKIP);
        phase = phase_of(g);
        CHECK(phase == BF_PHASE_PLAY);
        n = bf_ui_hits(g, 1280, 800, hits, 96);
        for (i = 0; i < n; i++) CHECK(!dead_hit(hits[i].id));
        bf_game_click(g, BF_HIT_PAUSE);
        CHECK(phase_of(g) == BF_PHASE_PAUSE);
        n = bf_ui_hits(g, 1280, 800, hits, 96);
        for (i = 0; i < n; i++) CHECK(!dead_hit(hits[i].id));
    }
    bf_game_destroy(g);

    /* 9 000 briques : zéro éjection tant qu'on reste sous 8192, compteur exact au-delà. */
    {
        float ox, oy;
        int used, ev, used2, ev2, i;
        bf_ui_brick_offset(-4000.0f, -4000.0f, -20000.0f, -20000.0f, 6000.0f, &ox, &oy);
        bf_ui_brick_stats(&used, &ev);
        CHECK(ev == 0);
        CHECK(used >= 1 && used < 8192);
        for (i = 0; i < 200; i++)
            bf_ui_brick_offset(5000.0f + (float)i * 3.0f, 80.0f, -20000.0f, -20000.0f, 6000.0f, &ox, &oy);
        bf_ui_brick_stats(&used2, &ev2);
        CHECK(ev2 == ev);
        CHECK(used2 == used + 200);
        CHECK(used2 < 8192);
        bf_ui_brick_offset(-5000.0f, -5000.0f, -20000.0f, -20000.0f, 7000.0f, &ox, &oy);
        bf_ui_brick_stats(&used, &ev);
        CHECK(ev == 0);
        for (i = 0; i < 9000; i++)
            bf_ui_brick_offset(80000.0f + (float)i * 3.0f, 120.0f, -20000.0f, -20000.0f, 7001.0f, &ox, &oy);
        bf_ui_brick_stats(&used2, &ev2);
        CHECK(used2 == 8192);
        CHECK(ev2 - ev == 9000 - 8192);
    }
}

static void test_utf8_bounds(void) {
    const char *p;
    char trunc2[2];
    char trunc3[3];
    trunc2[0] = (char)0xC3; /* é tronqué */
    trunc2[1] = 0;
    p = trunc2;
    CHECK(bf_utf8_next(&p) == 0xFFFD);
    CHECK(*p == 0);
    trunc3[0] = (char)0xE2;
    trunc3[1] = (char)0x82; /* euro tronqué */
    trunc3[2] = 0;
    p = trunc3;
    CHECK(bf_utf8_next(&p) == 0xFFFD);
    CHECK(*p == 0);
    p = "é";
    CHECK(bf_utf8_next(&p) == 0xE9);
    CHECK(*p == 0);
}

static void test_options_io(void) {
    BfOptions o, r;
    BfScores s, t;
    FILE *f;
    const char *opt = "/tmp/bf-options-test.txt";
    const char *sc = "/tmp/bf-scores-badline.txt";
    remove(opt);
    remove(sc);
    bf_options_default(&o);
    o.music_on = 0;
    o.style = 7;
    o.voice_on = 0;
    o.volume = 3;
    o.fullscreen = 1;
    o.selected_character = BF_CHAR_SAM;
    CHECK(bf_options_save(opt, &o) == 1);
    CHECK(bf_options_load(opt, &r) == 1);
    CHECK(r.music_on == 0 && r.style == 7 && r.voice_on == 0);
    CHECK(r.volume == 3 && r.fullscreen == 1);
    CHECK(r.selected_character == BF_CHAR_SAM);
    /* Une ligne cassée ne doit plus faire perdre les clés suivantes. */
    f = fopen(opt, "w");
    CHECK(f != 0);
    if (f) {
        fputs("music 1\nstyle oops\nvoice 0\nvolume 9\nfull 0\ncharacter 2\n", f);
        fclose(f);
    }
    CHECK(bf_options_load(opt, &r) == 1);
    CHECK(r.music_on == 1);
    CHECK(r.voice_on == 0);
    CHECK(r.volume == 9);
    CHECK(r.fullscreen == 0);
    remove(opt);

    f = fopen(sc, "w");
    CHECK(f != 0);
    if (f) {
        fputs("best 50\nscore xx\nscore 80\n", f);
        fclose(f);
    }
    CHECK(bf_scores_load(sc, &s) == 1);
    CHECK(s.best >= 80);
    CHECK(s.n >= 1 && s.entries[0] == 80);
    CHECK(bf_scores_save(sc, &s) == 1);
    CHECK(bf_scores_load(sc, &t) == 1);
    CHECK(t.best == s.best && t.n == s.n);
    remove(sc);
}

static void test_title_slogan_layout(void) {
    static const float res[][2] = {
        {800, 500}, {1024, 640}, {1280, 800}, {1440, 900}, {1920, 1080}, {1280, 720}, {640, 400}
    };
    int ri;
    for (ri = 0; ri < 7; ri++) {
        float W = res[ri][0], H = res[ri][1];
        BfTitleChrome tc;
        float u, lineH;
        bf_title_chrome(W, H, &tc);
        u = tc.u;
        CHECK(u > 0.5f);
        CHECK(tc.title.w > 40.0f * u);
        CHECK(tc.title.h > 28.0f * u);
        /* Slogan entièrement sous le titre, 3 lignes distinctes, au-dessus de la carte. */
        CHECK(tc.slogan0_y >= tc.title.y + tc.title.h + 4.0f * u);
        CHECK(tc.slogan1_y >= tc.slogan0_y + 20.0f * u);
        CHECK(tc.slogan2_y >= tc.slogan1_y + 20.0f * u);
        lineH = 26.0f * u;
        CHECK(tc.slogan2_y + lineH <= tc.card.y + 1.0f);
        CHECK(tc.card.y + tc.card.h <= H + 0.75f);
        CHECK(tc.card.y >= tc.title.y + tc.title.h);
        CHECK(tc.quit.y + tc.quit.h <= tc.card.y + tc.card.h + 0.75f);
        CHECK(rect_inside(tc.quit, tc.card));
        CHECK(rect_onscreen(tc.card, W, H));
        CHECK(rect_onscreen(tc.title, W, H));
    }
    /* bf_title_chrome(NULL) ne doit pas planter. */
    bf_title_chrome(1280, 800, 0);
}

static int g_look_quads;
static void look_count(void *ctx, float x, float y, float w, float h,
                       float r, float g, float b, float a) {
    (void)ctx; (void)x; (void)y; (void)w; (void)h;
    (void)r; (void)g; (void)b; (void)a;
    g_look_quads++;
}

static void test_hud_look(void) {
    BfGame *g = bf_game_create(7);
    BfView v;
    BfUiPalette pal;
    BfMenuBox boxes[BF_MENU_APARTMENT_MAX];
    BfMenuBox huge[1024];
    char buf[96];
    int n, step, peak = 0, lost = 0;
    CHECK(strcmp(bf_ui_start_level_label(), "NIVEAU DE DÉPART") == 0);
    CHECK(strcmp(bf_ui(BF_UI_MODE_HINT), "Gauche et droite : niveau de départ") == 0);
    CHECK(bf_ui(BF_UI_MODE_HINT)[0] == 'G');
    CHECK(bf_pixel_has_accent(0xC9)); /* É */
    CHECK(bf_pixel_has_accent(0xE9)); /* é */
    CHECK(!bf_pixel_has_accent('A'));
    CHECK(bf_pixel_width("JOUER", 2.0f) > 20.0f);
    CHECK(bf_pixel_scale(17.0f, 1.0f) > 2.4f && bf_pixel_scale(17.0f, 1.0f) < 2.5f);
    g_look_quads = 0;
    bf_pixel_draw("NIVEAU DE DÉPART", 0, 0, 2.0f, 0, 0, 1, 1, 1, look_count, NULL);
    CHECK(g_look_quads > 20);
    bf_ui_cycle_palette(0, &pal);
    CHECK(pal.accent[1] > 0.9f && pal.accent[0] < 0.5f); /* vert Mac */
    g_look_quads = 0;
    bf_brick_frame_draw(300, 276, 680, 512, 11.0f, &pal, look_count, NULL);
    CHECK(g_look_quads > 80);
    g_look_quads = 0;
    bf_title_art_draw(1.0f, 348, 12, 583, 168, pal.accent[0], pal.accent[1], pal.accent[2],
                      look_count, NULL);
    CHECK(g_look_quads > 10);
    /* 1000 s : le tampon de rendu doit contenir chaque boîte générée. */
    bf_menu_apartment_overflow_reset();
    for (step = 0; step <= 10000; step++) {
        float t = (float)step * 0.1f;
        int full = bf_menu_apartments(t, 1280, 800, huge, 1024);
        n = bf_menu_apartments(t, 1280, 800, boxes, BF_MENU_APARTMENT_MAX);
        if (full > peak) peak = full;
        if (full >= 1024 || n != full) lost++;
    }
    CHECK(peak > 256);
    CHECK(peak <= BF_MENU_APARTMENT_MAX);
    CHECK(lost == 0);
    CHECK(bf_menu_apartment_overflow() == 0);
    /* 10000 s, trois phases : le pic reste sous 512, compteur à 0. */
    {
        static const float phase[3] = {0.0f, 0.37f, 0.81f};
        int p, peak_long = 0;
        bf_menu_apartment_overflow_reset();
        for (p = 0; p < 3; p++) {
            for (step = 0; step <= 40000; step++) {
                float t = phase[p] + (float)step * 0.25f;
                n = bf_menu_apartments(t, 1280, 800, boxes, BF_MENU_APARTMENT_MAX);
                if (n > peak_long) peak_long = n;
            }
        }
        CHECK(peak_long > 256);
        CHECK(peak_long < 512);
        CHECK(bf_menu_apartment_overflow() == 0);
    }
    CHECK(g != NULL);
    if (g) {
        bf_music_catalog_clear();
        bf_view(g, &v);
        CHECK(bf_music_file_index(g) == -1);
        bf_title_style_label(g, &v, buf, (int)sizeof(buf));
        CHECK(contains(buf, "STYLE :"));
        CHECK(contains(buf, "Aléatoire") || contains(buf, bf_music_style_name(v.music_playing < 0 ? 0 : v.music_playing)));
        CHECK(contains(buf, "--"));
        CHECK(!contains(buf, "Korobeiniki"));
        bf_game_destroy(g);
    }
    fill_catalog_all();
    g = bf_game_create(7);
    CHECK(g != NULL);
    if (g) {
        int idx;
        bf_music_ensure_loop(g);
        bf_view(g, &v);
        idx = bf_music_file_index(g);
        CHECK(idx >= 0);
        bf_title_style_label(g, &v, buf, (int)sizeof(buf));
        CHECK(contains(buf, "STYLE :"));
        CHECK(contains(buf, "Korobeiniki") || contains(buf, "Fée Dragée"));
        CHECK(!contains(buf, "--"));
        bf_game_destroy(g);
    }
    bf_music_catalog_clear();
}

int main(void) {
    test_strings();
    test_mesh_math_fly();
    test_music();
    test_menu_music_shuffle();
    test_music_files();
    test_music_v3_loader();
    test_characters();
    test_rules();
    test_fuzz();
    test_title_art();
    test_portraits();
    test_scores_and_layout();
    test_menu_correctifs();
    test_utf8_bounds();
    test_options_io();
    test_title_slogan_layout();
    test_hud_look();
    printf("%d checks ok, %d echecs\n", oks, fails);
    return fails ? 1 : 0;
}
