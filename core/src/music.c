#include "blocfugeur.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

static int push(BfTone *out, int cap, int n, float freq, float gain, float dur, int wave, int pan) {
    if (n >= cap || !out) return n;
    out[n].freq = freq;
    out[n].gain = gain;
    out[n].dur = dur;
    out[n].wave = wave;
    out[n].pan = pan;
    return n + 1;
}

/* Mélodie folklorique Korobeiniki, transcription propre en la mineur. */
static const int kMelody[48] = {
    76, 76, 77, 79, 79, 77, 76, 74, 72, 72, 74, 76, 76, 74, 74, 74,
    76, 76, 77, 79, 79, 77, 76, 74, 72, 72, 74, 76, 74, 72, 72, 72,
    74, 74, 76, 72, 74, 76, 77, 76, 72, 74, 76, 74, 72, 71, 69, 69};
static const float kRoots[8] = {110.00f, 110.00f, 146.83f, 164.81f, 110.00f, 130.81f, 164.81f, 110.00f};

static float midi_hz(int n) { return 440.0f * powf(2.0f, ((float)n - 69.0f) / 12.0f); }

static const char *kStyleNames[BF_MUSIC_STYLE_COUNT] = {
    "Puce",        "Guitare",     "Hip-hop",      "Country",     "Bluegrass",
    "Disco",       "Funk",        "Punk",         "Classique",   "Hillbilly",
    "Rockabilly",  "Disco-funk",  "Grunge",       "Folklore",    "Trance",
    "Lo-fi",       "Rap",         "Metal",        "Black metal", "Speed metal",
    "R'n'B",       "Blues",       "Jazz",         "Trip-hop",    "Aleatoire"};

static const char *kStyleSlugs[BF_MUSIC_STYLE_FILE_COUNT] = {
    "puce",        "guitare",     "hip-hop",      "country",     "bluegrass",
    "disco",       "funk",        "punk",         "classique",   "hillbilly",
    "rockabilly",  "disco-funk",  "grunge",       "folklore",    "trance",
    "lo-fi",       "rap",         "metal",        "black-metal", "speed-metal",
    "rnb",         "blues",       "jazz",         "trip-hop"};

static const char *kTuneFolders[BF_MUSIC_TUNE_COUNT] = {"korobeiniki", "fee-dragee"};

/* Ancien lot plat 01..13 (styles Guitare..Folklore), si le lot v3 est absent. */
static const char *kLegacyNames[13] = {
    "01-guitare-electrique", "02-hip-hop", "03-country", "04-bluegrass", "05-disco",
    "06-funk", "07-punk", "08-classique", "09-hillbilly", "10-rockabilly",
    "11-disco-dance-funk", "12-grunge", "13-folklore"};

/* BPM de repli (puce procédurale). 0..13 conservés, 14..23 pris sur le lot v3. */
static const int kBpm[BF_MUSIC_STYLE_FILE_COUNT] = {
    138, 126, 92, 112, 168, 120, 108, 176, 84, 118, 148, 122, 96, 88,
    140, 80, 140, 140, 180, 200, 90, 90, 160, 88};

static unsigned char g_loop_ok[BF_MUSIC_MAX_LOOPS];
static int g_loop_n;
static int g_catalog_v3;
static unsigned char g_v4_ok[BF_MUSIC_MAX_LOOPS];
static int g_v4_n;

int bf_music_style_count(void) { return BF_MUSIC_STYLE_COUNT; }
int bf_music_file_style_count(void) { return BF_MUSIC_STYLE_FILE_COUNT; }

const char *bf_music_style_name(int style) {
    if (style < 0 || style >= BF_MUSIC_STYLE_COUNT) return kStyleNames[0];
    return kStyleNames[style];
}

const char *bf_music_style_slug(int style) {
    if (style < 0 || style >= BF_MUSIC_STYLE_FILE_COUNT) return kStyleSlugs[0];
    return kStyleSlugs[style];
}

const char *bf_music_tune_folder(int tune) {
    if (tune < 0 || tune >= BF_MUSIC_TUNE_COUNT) return kTuneFolders[0];
    return kTuneFolders[tune];
}

const char *bf_music_legacy_name(int nn) {
    if (nn < 1 || nn > 13) return kLegacyNames[0];
    return kLegacyNames[nn - 1];
}

int bf_music_base_bpm(int style) {
    if (style < 0 || style >= BF_MUSIC_STYLE_FILE_COUNT) return kBpm[0];
    return kBpm[style];
}

int bf_music_loop_id(int style, int tune, int variant) {
    if (style < 0 || style >= BF_MUSIC_STYLE_FILE_COUNT) return -1;
    if (tune < 0 || tune >= BF_MUSIC_TUNE_COUNT) return -1;
    if (variant < 0 || variant >= BF_MUSIC_VARIANT_COUNT) return -1;
    return style * 4 + tune * 2 + variant;
}

int bf_music_loop_style(int loop_id) {
    if (loop_id < 0 || loop_id >= BF_MUSIC_MAX_LOOPS) return -1;
    return loop_id / 4;
}

int bf_music_loop_tune(int loop_id) {
    if (loop_id < 0 || loop_id >= BF_MUSIC_MAX_LOOPS) return -1;
    return (loop_id / 2) % 2;
}

int bf_music_loop_variant(int loop_id) {
    if (loop_id < 0 || loop_id >= BF_MUSIC_MAX_LOOPS) return -1;
    return loop_id % 2;
}

int bf_music_v3_relpath(int loop_id, char *out, int cap) {
    int st, tune, var;
    if (!out || cap <= 0) return 0;
    out[0] = 0;
    if (loop_id < 0 || loop_id >= BF_MUSIC_MAX_LOOPS) return 0;
    st = loop_id / 4;
    tune = (loop_id / 2) % 2;
    var = loop_id % 2;
    return snprintf(out, (size_t)cap, "%s/%02d-%s-v%d", kTuneFolders[tune], st + 1, kStyleSlugs[st], var + 1) > 0;
}

int bf_music_v4_relpath(int loop_id, char *out, int cap) {
    /* Mêmes noms que v3 ; l'hôte les résout sous music-v4/. */
    return bf_music_v3_relpath(loop_id, out, cap);
}

int bf_music_legacy_relpath(int nn, char *out, int cap) {
    if (!out || cap <= 0) return 0;
    out[0] = 0;
    if (nn < 1 || nn > 13) return 0;
    return snprintf(out, (size_t)cap, "%s", kLegacyNames[nn - 1]) > 0;
}

int bf_music_loop_relpath(int loop_id, char *out, int cap) {
    if (g_catalog_v3 || g_loop_n == 0) return bf_music_v3_relpath(loop_id, out, cap);
    /* Catalogue héritage : une boucle par style 1..13, id = style*4. */
    if (loop_id < 0 || (loop_id % 4) != 0) return bf_music_v3_relpath(loop_id, out, cap);
    return bf_music_legacy_relpath(loop_id / 4, out, cap);
}

void bf_music_catalog_clear(void) {
    memset(g_loop_ok, 0, sizeof(g_loop_ok));
    g_loop_n = 0;
    g_catalog_v3 = 0;
}

void bf_music_catalog_add(int loop_id) {
    if (loop_id < 0 || loop_id >= BF_MUSIC_MAX_LOOPS) return;
    if (!g_loop_ok[loop_id]) {
        g_loop_ok[loop_id] = 1;
        g_loop_n++;
        g_catalog_v3 = 1;
    }
}

void bf_music_catalog_add_legacy(int nn) {
    int id;
    if (nn < 1 || nn > 13) return;
    if (g_catalog_v3) return;
    id = nn * 4;
    if (!g_loop_ok[id]) {
        g_loop_ok[id] = 1;
        g_loop_n++;
    }
}

int bf_music_catalog_count(void) { return g_loop_n; }
int bf_music_catalog_is_v3(void) { return g_catalog_v3 ? 1 : 0; }

void bf_music_catalog_clear_v4(void) {
    memset(g_v4_ok, 0, sizeof(g_v4_ok));
    g_v4_n = 0;
}

void bf_music_catalog_add_v4(int loop_id) {
    if (loop_id < 0 || loop_id >= BF_MUSIC_MAX_LOOPS) return;
    if (!g_v4_ok[loop_id]) {
        g_v4_ok[loop_id] = 1;
        g_v4_n++;
    }
}

int bf_music_v4_count(void) { return g_v4_n; }

int bf_music_v4_present(int loop_id) {
    if (loop_id < 0 || loop_id >= BF_MUSIC_MAX_LOOPS) return 0;
    return g_v4_ok[loop_id] ? 1 : 0;
}

int bf_music_collect_v4(int *ids, int cap) {
    int n = 0, i;
    if (!ids || cap <= 0) return 0;
    for (i = 0; i < BF_MUSIC_MAX_LOOPS; i++) {
        if (!g_v4_ok[i]) continue;
        if (n < cap) ids[n++] = i;
    }
    return n;
}

int bf_music_loop_present(int loop_id) {
    if (loop_id < 0 || loop_id >= BF_MUSIC_MAX_LOOPS) return 0;
    return g_loop_ok[loop_id] ? 1 : 0;
}

int bf_music_style_has_file(int style) {
    int t, v;
    if (style < 0 || style >= BF_MUSIC_STYLE_FILE_COUNT) return 0;
    for (t = 0; t < BF_MUSIC_TUNE_COUNT; t++)
        for (v = 0; v < BF_MUSIC_VARIANT_COUNT; v++)
            if (g_loop_ok[style * 4 + t * 2 + v]) return 1;
    return 0;
}

int bf_music_collect_loops(int style, int *ids, int cap) {
    int n = 0, i;
    if (!ids || cap <= 0) return 0;
    for (i = 0; i < BF_MUSIC_MAX_LOOPS; i++) {
        if (!g_loop_ok[i]) continue;
        if (style >= 0 && (i / 4) != style) continue;
        if (n < cap) ids[n++] = i;
    }
    return n;
}

static const char *kExts[3] = {"flac", "m4a", "mp3"};

int bf_music_scan(bf_music_exists_fn exists, void *ctx) {
    int n = 0, st, t, v, e, id;
    char base[128], full[144];
    if (!exists) return 0;
    bf_music_catalog_clear();
    for (st = 0; st < BF_MUSIC_STYLE_FILE_COUNT; st++) {
        for (t = 0; t < BF_MUSIC_TUNE_COUNT; t++) {
            for (v = 0; v < BF_MUSIC_VARIANT_COUNT; v++) {
                id = st * 4 + t * 2 + v;
                if (!bf_music_v3_relpath(id, base, (int)sizeof(base))) continue;
                for (e = 0; e < 3; e++) {
                    snprintf(full, sizeof(full), "%s.%s", base, kExts[e]);
                    if (exists(full, ctx)) {
                        bf_music_catalog_add(id);
                        n++;
                        break;
                    }
                }
            }
        }
    }
    if (n) return n;
    for (st = 1; st <= 13; st++) {
        if (!bf_music_legacy_relpath(st, base, (int)sizeof(base))) continue;
        for (e = 0; e < 3; e++) {
            snprintf(full, sizeof(full), "%s.%s", base, kExts[e]);
            if (exists(full, ctx)) {
                bf_music_catalog_add_legacy(st);
                n++;
                break;
            }
        }
    }
    return n;
}

int bf_music_tones(int level, int mode, int step, int calm, BfTone *out, int cap) {
    int n = 0, s, note, style = mode, beat, off;
    float lead, bass, g;
    (void)level;
    if (style < 0 || style >= 14) style = 0;
    if (step < 0) step = 0;
    s = step & 15;
    beat = (s % 4) == 0;
    off = (s % 4) == 2;
    note = kMelody[(step / 4) % 48];
    lead = midi_hz(note);
    bass = kRoots[(step / 16) & 7];
    g = calm ? 0.55f : 1.0f;

    switch (style) {
    case 1: /* guitare : lead saturé, quintes, basse en noires */
        if (beat) n = push(out, cap, n, lead, 0.30f * g, 0.18f, BF_WAVE_SAW, 1);
        if (off) n = push(out, cap, n, lead * 1.5f, 0.12f * g, 0.08f, BF_WAVE_SAW, 1);
        if (beat) n = push(out, cap, n, bass, 0.36f * g, 0.16f, BF_WAVE_SAW, 0);
        break;
    case 2: /* hip-hop : boom-bap, basse syncopée, lead rare */
        if (s == 0 || s == 8) n = push(out, cap, n, lead, 0.22f * g, 0.22f, BF_WAVE_TRI, 1);
        if (s == 0 || s == 6 || s == 10) n = push(out, cap, n, bass * 0.5f, 0.46f * g, 0.20f, BF_WAVE_SINE, 0);
        break;
    case 3: /* country : basse sur 1 et 3, lead en croches légères */
        if (beat) n = push(out, cap, n, lead, 0.22f * g, 0.14f, BF_WAVE_TRI, 1);
        if (s == 0 || s == 8) n = push(out, cap, n, bass, 0.34f * g, 0.18f, BF_WAVE_TRI, -1);
        break;
    case 4: /* bluegrass : banjo en doubles-croches, basse boom-chick */
        if ((s % 2) == 0) n = push(out, cap, n, lead * (s & 2 ? 2.0f : 1.0f), 0.16f * g, 0.05f, BF_WAVE_SQUARE, 1);
        if (s == 0 || s == 8) n = push(out, cap, n, bass, 0.32f * g, 0.10f, BF_WAVE_TRI, 0);
        break;
    case 5: /* disco : four-on-the-floor, basse à l'octave */
        if (beat) n = push(out, cap, n, lead, 0.20f * g, 0.12f, BF_WAVE_SQUARE, 1);
        if (beat) n = push(out, cap, n, bass * 0.5f, 0.48f * g, 0.16f, BF_WAVE_SINE, 0);
        break;
    case 6: /* funk : basse syncopée, accords courts */
        if (s == 0 || s == 7 || s == 11) n = push(out, cap, n, lead, 0.18f * g, 0.06f, BF_WAVE_SQUARE, 1);
        if (s == 0 || s == 3 || s == 6 || s == 10) n = push(out, cap, n, bass, 0.42f * g, 0.10f, BF_WAVE_SAW, -1);
        break;
    case 7: /* punk : lead carré fort, basse collée au temps */
        if (beat || off) n = push(out, cap, n, lead, 0.34f * g, 0.08f, BF_WAVE_SQUARE, 1);
        if (beat) n = push(out, cap, n, bass, 0.40f * g, 0.08f, BF_WAVE_SAW, 0);
        break;
    case 8: /* classique : cordes sinus, tierce, pas de batterie */
        if (beat) n = push(out, cap, n, lead, 0.20f * g, 0.40f, BF_WAVE_SINE, 1);
        if (s == 0) n = push(out, cap, n, bass * 0.5f, 0.22f * g, 0.70f, BF_WAVE_SINE, 0);
        if (s == 0) n = push(out, cap, n, lead * 0.7937f, 0.12f * g, 0.50f, BF_WAVE_SINE, -1);
        return n;
    case 9: /* hillbilly : fiddle en croches, basse deux temps */
        if (beat || off) n = push(out, cap, n, lead, 0.20f * g, 0.10f, BF_WAVE_SAW, 1);
        if (s == 0 || s == 8) n = push(out, cap, n, bass, 0.30f * g, 0.16f, BF_WAVE_TRI, 0);
        break;
    case 10: /* rockabilly : slap sur 2 et 4, lead en noires */
        if (beat) n = push(out, cap, n, lead, 0.24f * g, 0.12f, BF_WAVE_SQUARE, 1);
        if (s == 0 || s == 8) n = push(out, cap, n, bass, 0.40f * g, 0.06f, BF_WAVE_TRI, 0);
        if (s == 4 || s == 12) n = push(out, cap, n, bass * 2.0f, 0.18f * g, 0.05f, BF_WAVE_SQUARE, -1);
        break;
    case 11: /* disco-funk : octave + poussée syncopée, charleston */
        if (beat) n = push(out, cap, n, lead, 0.18f * g, 0.10f, BF_WAVE_SQUARE, 1);
        if (s == 2 || s == 10) n = push(out, cap, n, lead * 1.2599f, 0.12f * g, 0.06f, BF_WAVE_SAW, 1);
        if (beat || s == 6 || s == 14) n = push(out, cap, n, bass * 0.5f, 0.40f * g, 0.12f, BF_WAVE_SINE, 0);
        break;
    case 12: /* grunge : lead saturé tenu, basse sourde */
        if (beat) n = push(out, cap, n, lead * 0.5f, 0.32f * g, 0.28f, BF_WAVE_SAW, 1);
        if (s == 0 || s == 8) n = push(out, cap, n, bass * 0.5f, 0.36f * g, 0.22f, BF_WAVE_SAW, 0);
        if (!calm && beat) n = push(out, cap, n, 90.0f, 0.08f * g, 0.05f, BF_WAVE_NOISE, 1);
        break;
    case 13: /* folklore : bourdon, lead et quinte, sans batterie */
        if (beat) n = push(out, cap, n, lead, 0.22f * g, 0.36f, BF_WAVE_TRI, 1);
        if (s == 0) n = push(out, cap, n, bass * 0.5f, 0.20f * g, 0.80f, BF_WAVE_SINE, -1);
        if (s == 8) n = push(out, cap, n, bass * 0.75f, 0.12f * g, 0.40f, BF_WAVE_SINE, 0);
        return n;
    default: /* 0 puce, et tout style fichier manquant : carrés, basse triangle */
        if (beat) n = push(out, cap, n, lead, 0.26f * g, 0.16f, BF_WAVE_SQUARE, 1);
        if (beat) n = push(out, cap, n, bass, 0.40f * g, 0.18f, BF_WAVE_TRI, 0);
        break;
    }

    if (calm) return n;
    if (style == 2) {
        if (s == 0 || s == 10) n = push(out, cap, n, 68.0f, 0.62f, 0.18f, BF_WAVE_KICK, 0);
        if (s == 4 || s == 12) n = push(out, cap, n, 180.0f, 0.34f, 0.10f, BF_WAVE_NOISE, 1);
    } else if (style == 5 || style == 11) {
        if (beat) n = push(out, cap, n, 140.0f, 0.40f, 0.08f, BF_WAVE_KICK, 0);
        if (off) n = push(out, cap, n, 240.0f, 0.16f, 0.04f, BF_WAVE_NOISE, 1);
    } else if (style == 4) {
        if (s == 0 || s == 8) n = push(out, cap, n, 160.0f, 0.28f, 0.05f, BF_WAVE_KICK, 0);
    } else if (style == 6) {
        if (s == 0 || s == 10) n = push(out, cap, n, 120.0f, 0.48f, 0.08f, BF_WAVE_KICK, 0);
        if (s == 4) n = push(out, cap, n, 200.0f, 0.30f, 0.08f, BF_WAVE_NOISE, 1);
    } else if (style == 7) {
        if (beat) n = push(out, cap, n, 150.0f, 0.70f, 0.06f, BF_WAVE_KICK, 0);
        if (off) n = push(out, cap, n, 220.0f, 0.40f, 0.05f, BF_WAVE_NOISE, 0);
    } else if (style == 3 || style == 9) {
        if (s == 0) n = push(out, cap, n, 130.0f, 0.36f, 0.10f, BF_WAVE_KICK, 0);
        if (s == 4 || s == 12) n = push(out, cap, n, 190.0f, 0.22f, 0.08f, BF_WAVE_NOISE, 1);
    } else if (style == 10) {
        if (s == 0 || s == 8) n = push(out, cap, n, 150.0f, 0.40f, 0.07f, BF_WAVE_KICK, 0);
        if (s == 4 || s == 12) n = push(out, cap, n, 210.0f, 0.26f, 0.06f, BF_WAVE_NOISE, 1);
    } else if (style == 12) {
        if (s == 0 || s == 8) n = push(out, cap, n, 90.0f, 0.55f, 0.16f, BF_WAVE_KICK, 0);
        if (s == 4 || s == 12) n = push(out, cap, n, 160.0f, 0.30f, 0.12f, BF_WAVE_NOISE, 0);
    } else if (style == 1 || style == 0) {
        if ((s % 8) == 0) n = push(out, cap, n, 150.0f, 0.50f, 0.10f, BF_WAVE_KICK, 0);
        if ((s % 8) == 4) n = push(out, cap, n, 200.0f, 0.28f, 0.08f, BF_WAVE_NOISE, 0);
    }
    return n;
}

int bf_stinger_tones(int who, int variant, BfTone *out, int cap) {
    float k;
    int n = 0;
    if (variant < 0) variant = 0;
    k = 1.0f + (float)(variant % 4) * 0.03f;
    switch (who) {
    case BF_CHAR_HUGO:
        n = push(out, cap, n, 110.0f * k, 0.40f, 0.22f, BF_WAVE_SINE, 0);
        n = push(out, cap, n, 138.0f * k, 0.28f, 0.20f, BF_WAVE_TRI, -1);
        n = push(out, cap, n, 98.0f * k, 0.30f, 0.28f, BF_WAVE_SINE, 0);
        break;
    case BF_CHAR_MAXIME:
        n = push(out, cap, n, 80.0f * k, 0.42f, 0.12f, BF_WAVE_SAW, 0);
        n = push(out, cap, n, 120.0f * k, 0.46f, 0.12f, BF_WAVE_SAW, 0);
        n = push(out, cap, n, 170.0f * k, 0.48f, 0.14f, BF_WAVE_SAW, 1);
        n = push(out, cap, n, 230.0f * k, 0.36f, 0.16f, BF_WAVE_SAW, 1);
        n = push(out, cap, n, 900.0f, 0.50f, 0.22f, BF_WAVE_NOISE, 0);
        break;
    case BF_CHAR_SAM:
        n = push(out, cap, n, 880.0f * k, 0.34f, 0.10f, BF_WAVE_SQUARE, -1);
        n = push(out, cap, n, 1180.0f * k, 0.30f, 0.10f, BF_WAVE_SQUARE, -1);
        n = push(out, cap, n, 760.0f * k, 0.28f, 0.16f, BF_WAVE_SQUARE, -1);
        break;
    case BF_CHAR_FILOU:
        n = push(out, cap, n, 520.0f * k, 0.34f, 0.18f, BF_WAVE_SINE, 0);
        n = push(out, cap, n, 360.0f * k, 0.36f, 0.20f, BF_WAVE_SINE, 0);
        n = push(out, cap, n, 240.0f * k, 0.30f, 0.28f, BF_WAVE_TRI, 1);
        n = push(out, cap, n, 600.0f, 0.46f, 0.34f, BF_WAVE_NOISE, 0);
        break;
    case BF_CHAR_OWEN:
        n = push(out, cap, n, 196.0f * k, 0.30f, 0.70f, BF_WAVE_SINE, 0);
        n = push(out, cap, n, 247.0f * k, 0.26f, 0.70f, BF_WAVE_SINE, -1);
        n = push(out, cap, n, 294.0f * k, 0.24f, 0.70f, BF_WAVE_SINE, 1);
        break;
    case BF_CHAR_HELENE:
        n = push(out, cap, n, 220.0f * k, 0.28f, 0.64f, BF_WAVE_SINE, 0);
        n = push(out, cap, n, 277.0f * k, 0.22f, 0.64f, BF_WAVE_SINE, 1);
        n = push(out, cap, n, 330.0f * k, 0.20f, 0.64f, BF_WAVE_SINE, -1);
        break;
    default:
        break;
    }
    return n;
}
