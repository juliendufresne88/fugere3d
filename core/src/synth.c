#include "internal.h"

#include <math.h>
#include <string.h>

static float clampf(float v, float a, float b) {
    if (v < a) return a;
    if (v > b) return b;
    return v;
}

static void push_note_d(BfGame *g, const BfTone *t, uint32_t seed, float delay) {
    int i, slot = -1;
    for (i = 0; i < 24; i++) {
        if (!g->notes[i].on) {
            slot = i;
            break;
        }
    }
    if (slot < 0) slot = 0;
    g->notes[slot].freq = t->freq;
    g->notes[slot].gain = t->gain;
    g->notes[slot].dur = t->dur > 0.02f ? t->dur : 0.02f;
    g->notes[slot].age = (delay > 0.0f) ? -delay : 0.0f;
    g->notes[slot].wave = t->wave;
    g->notes[slot].pan = t->pan;
    g->notes[slot].on = 1;
    g->notes[slot].phase = 0;
    g->notes[slot].ns = seed ? seed : 1u;
}

static void push_note(BfGame *g, const BfTone *t, uint32_t seed) { push_note_d(g, t, seed, 0.0f); }

static void schedule(BfGame *g, int step, int calm, int style) {
    BfTone tones[8];
    int n = bf_music_tones(g->level < 0 ? 0 : g->level, style, step, calm, tones, 8);
    int i;
    for (i = 0; i < n; i++) push_note(g, &tones[i], (uint32_t)(step + 1) * 131u + (uint32_t)i * 17u);
}

static float noise_sample(BfNote *note) {
    uint32_t x = note->ns;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    if (!x) x = 0xA341316Cu;
    note->ns = x;
    return ((int)((x >> 8) & 255) / 127.5f) - 1.0f;
}

static float wave_sample(BfNote *note, float dt) {
    float s;
    float freq = note->freq;
    const float pi2 = 6.2831853f;
    if (note->wave == BF_WAVE_KICK) {
        freq = note->freq * (1.0f - note->age * 6.0f);
        if (freq < 42.0f) freq = 42.0f;
    }
    if (note->wave != BF_WAVE_NOISE) note->phase += (double)pi2 * (double)freq * (double)dt;
    if (note->wave == BF_WAVE_NOISE) return noise_sample(note);
    if (note->wave == BF_WAVE_KICK) {
        s = sinf((float)note->phase);
        if (note->age < 0.02f) s += noise_sample(note) * (1.0f - note->age / 0.02f);
        return s;
    }
    {
        float ph = fmodf((float)note->phase, pi2);
        if (ph < 0) ph += pi2;
        if (note->wave == BF_WAVE_SQUARE) return (ph < 3.1415926f) ? 1.0f : -1.0f;
        if (note->wave == BF_WAVE_SAW) {
            float saw = ph / 3.1415926f - 1.0f;
            return tanhf(saw * 2.4f);
        }
        if (note->wave == BF_WAVE_TRI) {
            if (ph < 3.1415926f) return ph / 3.1415926f * 2.0f - 1.0f;
            return 1.0f - (ph - 3.1415926f) / 3.1415926f * 2.0f;
        }
        return sinf((float)note->phase);
    }
}

static void mix_frame(BfGame *g, float dt, float *L, float *R) {
    int i;
    float l = 0, r = 0;
    for (i = 0; i < 24; i++) {
        BfNote *note = &g->notes[i];
        float env, rel, s, gl, gr;
        if (!note->on) continue;
        note->age += dt;
        if (note->age < 0) continue;
        if (note->age >= note->dur) {
            note->on = 0;
            continue;
        }
        env = 1.0f;
        if (note->age < 0.008f) env = note->age / 0.008f;
        rel = note->dur - note->age;
        if (rel < 0.03f) env *= rel / 0.03f;
        s = wave_sample(note, dt) * env * note->gain;
        gl = s;
        gr = s;
        if (note->pan < 0) gr *= 0.65f;
        else if (note->pan > 0) gl *= 0.65f;
        l += gl;
        r += gr;
    }
    *L = tanhf(l * 0.55f);
    *R = tanhf(r * 0.55f);
}

int bf_music_in_menu(const BfGame *g) {
    if (!g) return 0;
    return (g->phase == BF_PHASE_TITLE || g->phase == BF_PHASE_PAUSE || g->phase == BF_PHASE_OVER) ? 1 : 0;
}

/* Titre et écran de fin : playlist v4 de TOUTES les boucles seulement
   si le style est Aléatoire (sac mélangé). Un style précis choisi dans
   le menu STYLE est joué tout de suite, y compris au titre. Pause /
   intro / partie : musique v3 inchangée. Un aperçu (hover) sort aussi
   de la playlist pour la boucle v3 de ce style. */
static int menu_v4_playlist(const BfGame *g) {
    if (!g) return 0;
    if (bf_music_v4_count() <= 0) return 0;
    if (g->preview_style >= 0 && g->preview_style < BF_MUSIC_STYLE_FILE_COUNT) return 0;
    if (g->opt_style >= 0 && g->opt_style < BF_MUSIC_STYLE_FILE_COUNT) return 0;
    return (g->phase == BF_PHASE_TITLE || g->phase == BF_PHASE_OVER) ? 1 : 0;
}

static void shuffle_v4(BfGame *g, int last) {
    int ids[BF_MUSIC_MAX_LOOPS], n, i, j, tmp;
    n = bf_music_collect_v4(ids, BF_MUSIC_MAX_LOOPS);
    g->music_v4_n = 0;
    g->music_v4_i = 0;
    if (n <= 0) return;
    for (i = n - 1; i > 0; i--) {
        j = (int)(bf_rng(g) % (uint32_t)(i + 1));
        tmp = ids[i];
        ids[i] = ids[j];
        ids[j] = tmp;
    }
    if (n > 1 && ids[0] == last) {
        tmp = ids[0];
        ids[0] = ids[1];
        ids[1] = tmp;
    }
    for (i = 0; i < n; i++) g->music_v4_order[i] = ids[i];
    g->music_v4_n = n;
}

static int next_v4(BfGame *g, int last) {
    if (!g) return -1;
    if (g->music_v4_i >= g->music_v4_n) shuffle_v4(g, last);
    if (g->music_v4_n <= 0) return -1;
    return g->music_v4_order[g->music_v4_i++];
}

int bf_music_file_bank(const BfGame *g) {
    if (!g) return BF_MUSIC_BANK_V3;
    return (g->music_bank == BF_MUSIC_BANK_V4) ? BF_MUSIC_BANK_V4 : BF_MUSIC_BANK_V3;
}

static int pool_style(const BfGame *g) {
    if (!g) return -1;
    if (g->preview_style >= 0 && g->preview_style < BF_MUSIC_STYLE_FILE_COUNT) return g->preview_style;
    /* Style précis : on le garde aussi en pause / au titre, pas seulement en partie. */
    if (g->opt_style >= 0 && g->opt_style < BF_MUSIC_STYLE_FILE_COUNT) return g->opt_style;
    if (bf_music_in_menu(g)) return -1;
    if (g->resolved_style >= 0 && g->resolved_style < BF_MUSIC_STYLE_FILE_COUNT) return g->resolved_style;
    return 0;
}

static int pick_loop(BfGame *g, int style, int last) {
    int ids[BF_MUSIC_MAX_LOOPS], n, last_i = -1, i, p;
    n = bf_music_collect_loops(style, ids, BF_MUSIC_MAX_LOOPS);
    if (n <= 0) return -1;
    if (n == 1) return ids[0];
    for (i = 0; i < n; i++)
        if (ids[i] == last) last_i = i;
    p = bf_pick_no_repeat(&g->rng, n, last_i);
    if (p < 0 || p >= n) p = 0;
    return ids[p];
}

void bf_music_ensure_loop(BfGame *g) {
    int style, cur;
    if (!g) return;
    style = pool_style(g);
    cur = g->menu_style;
    if (menu_v4_playlist(g)) {
        if (g->music_bank == BF_MUSIC_BANK_V4 && cur >= 0 && bf_music_v4_present(cur))
            return;
        g->menu_prev_style = cur;
        g->menu_style = next_v4(g, g->music_v4_pos);
        g->music_v4_pos = g->menu_style;
        g->music_bank = BF_MUSIC_BANK_V4;
        g->menu_puce_steps = 0;
        g->music_play_serial++;
        if (g->music_xfade_sec <= 0.0f)
            g->music_xfade_sec = BF_MUSIC_CROSSFADE_DEFAULT_SEC;
        return;
    }
    if (g->music_bank == BF_MUSIC_BANK_V3 && cur >= 0 && bf_music_loop_present(cur)) {
        if (style < 0 || bf_music_loop_style(cur) == style) return;
    }
    g->menu_prev_style = cur;
    g->menu_style = pick_loop(g, style, g->menu_prev_style);
    g->music_bank = BF_MUSIC_BANK_V3;
    g->menu_puce_steps = 0;
    g->music_play_serial++;
    if (g->music_xfade_sec <= 0.0f)
        g->music_xfade_sec = BF_MUSIC_CROSSFADE_DEFAULT_SEC;
}

static void menu_advance(BfGame *g) {
    int last = g->menu_style;
    g->menu_prev_style = last;
    if (menu_v4_playlist(g)) {
        g->menu_style = next_v4(g, last);
        g->music_v4_pos = g->menu_style;
        g->music_bank = BF_MUSIC_BANK_V4;
    } else {
        g->menu_style = pick_loop(g, pool_style(g), last);
        g->music_bank = BF_MUSIC_BANK_V3;
    }
    g->menu_puce_steps = 0;
    g->music_play_serial++;
    g->music_xfade_sec = BF_MUSIC_CROSSFADE_DEFAULT_SEC;
}

static int style_now(const BfGame *g) {
    int st;
    if (!g) return 0;
    if (g->menu_style >= 0 && bf_music_loop_present(g->menu_style)) {
        st = bf_music_loop_style(g->menu_style);
        if (st >= 0) return st;
    }
    return 0; /* fichier manquant : puce procédurale */
}

void bf_music_notify_track_ended(BfGame *g) {
    if (!g) return;
    menu_advance(g);
}

float bf_music_crossfade_gain(float t_sec, float duration_sec, int incoming) {
    float x, ang;
    if (duration_sec < 1.0e-4f) return incoming ? 1.0f : 0.0f;
    if (t_sec < 0.0f) t_sec = 0.0f;
    if (t_sec > duration_sec) t_sec = duration_sec;
    x = t_sec / duration_sec;
    ang = x * 1.5707963267948966f; /* pi/2, puissance constante */
    return incoming ? sinf(ang) : cosf(ang);
}

float bf_music_crossfade_seconds(const BfGame *g) {
    if (!g || g->music_xfade_sec <= 0.0f) return BF_MUSIC_CROSSFADE_DEFAULT_SEC;
    return g->music_xfade_sec;
}

int bf_music_play_serial(const BfGame *g) {
    return g ? g->music_play_serial : 0;
}

float bf_music_take_crossfade_seconds(BfGame *g) {
    float s = bf_music_crossfade_seconds(g);
    if (g) g->music_xfade_sec = BF_MUSIC_CROSSFADE_DEFAULT_SEC;
    return s;
}

void bf_music_request_style(BfGame *g, int style, float crossfade_seconds) {
    int pool, last;
    if (!g) return;
    if (style < 0 || style > BF_MUSIC_STYLE_RANDOM) style = BF_MUSIC_STYLE_RANDOM;
    g->opt_style = style;
    if (style >= BF_MUSIC_STYLE_RANDOM)
        g->resolved_style = (int)(bf_rng(g) % (uint32_t)BF_MUSIC_STYLE_FILE_COUNT);
    else
        g->resolved_style = style;
    g->preview_style = -1;
    if (crossfade_seconds <= 0.0f) crossfade_seconds = BF_MUSIC_CROSSFADE_DEFAULT_SEC;
    g->music_xfade_sec = crossfade_seconds;
    /* Sur le titre / l'écran de fin, la playlist v4 continue : on mémorise
       seulement le style pour la prochaine partie. */
    if (menu_v4_playlist(g)) return;
    pool = (style >= BF_MUSIC_STYLE_RANDOM) ? g->resolved_style : style;
    last = g->menu_style;
    g->menu_prev_style = last;
    g->menu_style = pick_loop(g, pool, last);
    g->music_bank = BF_MUSIC_BANK_V3;
    g->menu_puce_steps = 0;
    g->music_play_serial++;
}

int bf_music_file_loop(const BfGame *g) {
    int ids[BF_MUSIC_MAX_LOOPS];
    if (!g) return 1;
    if (menu_v4_playlist(g)) return (bf_music_v4_count() <= 1) ? 1 : 0;
    if (bf_music_collect_loops(pool_style(g), ids, BF_MUSIC_MAX_LOOPS) <= 1) return 1;
    return 0;
}

static int loop_ready(const BfGame *g, int id) {
    if (!g || id < 0) return 0;
    if (g->music_bank == BF_MUSIC_BANK_V4) return bf_music_v4_present(id);
    return bf_music_loop_present(id);
}

static int file_music_now(const BfGame *g) {
    return g && g->ext_music && loop_ready(g, g->menu_style);
}

int bf_music_file_index(const BfGame *g) {
    if (!g) return -1;
    if (loop_ready(g, g->menu_style)) return g->menu_style;
    return -1;
}

void bf_ui_tick_sound(BfGame *g) {
    BfTone t;
    if (!g || !bf_music_in_menu(g)) return;
    if (g->opt_volume <= 0) return;
    /* Deux tocs doux (sinus + triangle grave), 36 ms, 80 ms d'écart, enveloppe du mixeur. */
    t.pan = 0;
    t.wave = BF_WAVE_SINE;
    t.freq = 820.0f;
    t.gain = 0.38f;
    t.dur = 0.036f;
    push_note_d(g, &t, 0x71C1u, 0.0f);
    t.wave = BF_WAVE_TRI;
    t.freq = 210.0f;
    t.gain = 0.11f;
    t.dur = 0.028f;
    push_note_d(g, &t, 0x71C2u, 0.0f);
    t.wave = BF_WAVE_SINE;
    t.freq = 660.0f;
    t.gain = 0.34f;
    t.dur = 0.036f;
    push_note_d(g, &t, 0x71C3u, 0.080f);
    t.wave = BF_WAVE_TRI;
    t.freq = 180.0f;
    t.gain = 0.10f;
    t.dur = 0.028f;
    push_note_d(g, &t, 0x71C4u, 0.080f);
}

static double tempo_factor(const BfGame *g) {
    double lift;
    if (g->phase != BF_PHASE_PLAY) return 0.85;
    lift = 1.0 + 0.02 * (double)(g->level < 0 ? 0 : g->level);
    if (lift > 1.40) lift = 1.40;
    if (bf_stack_high(g)) lift *= 1.32;
    return lift;
}

void bf_game_set_external_music(BfGame *g, int on) {
    if (g) g->ext_music = on ? 1 : 0;
}

float bf_music_file_rate(const BfGame *g) {
    if (!g) return 1.0f;
    return (float)tempo_factor(g);
}

float bf_music_file_gain(const BfGame *g) {
    float vol;
    if (!g || !g->opt_music) return 0.0f;
    vol = (float)g->opt_volume / 10.0f;
    if (g->speech_ms > 0 || g->voice_busy) vol *= 0.22f;
    return clampf(vol, 0.0f, 1.0f);
}

void bf_audio_render(BfGame *g, int sample_rate, int frames) {
    uint32_t wr, rd, used;
    int space, n, i, calm;
    double bpm, step_sec, dt;
    if (!g || frames <= 0) return;
    bf_music_ensure_loop(g);
    if (sample_rate < 8000) sample_rate = 8000;
    if (g->speech_serial != g->audio_serial_seen) {
        if (g->speech_who != 0) {
            BfTone tones[8];
            int tn = bf_stinger_tones(g->speech_who, g->speech_index, tones, 8);
            int k;
            for (k = 0; k < tn; k++)
                push_note(g, &tones[k], (uint32_t)g->speech_who * 1000u + (uint32_t)g->speech_index * 17u + (uint32_t)k);
        }
        g->audio_serial_seen = g->speech_serial;
    }
    wr = atomic_load_explicit(&g->audio_wr, memory_order_relaxed);
    rd = atomic_load_explicit(&g->audio_rd, memory_order_acquire);
    used = wr - rd;
    space = (int)(BF_RING_FRAMES - used);
    n = frames;
    if (n > space) n = space;
    if (n <= 0) return;
    calm = (g->phase != BF_PHASE_PLAY);
    bpm = (double)bf_music_base_bpm(style_now(g)) * tempo_factor(g);
    step_sec = 60.0 / bpm / 4.0;
    dt = 1.0 / (double)sample_rate;
    if (!g->music_started && g->opt_music) {
        if (!file_music_now(g)) schedule(g, 0, calm, style_now(g));
        g->music_step = 1;
        g->music_started = 1;
        g->step_into = 0;
    }
    for (i = 0; i < n; i++) {
        float L, R, vol;
        uint32_t idx;
        if (g->opt_music) {
            g->step_into += dt;
            while (g->step_into >= step_sec) {
                g->step_into -= step_sec;
                if (!file_music_now(g)) {
                    schedule(g, g->music_step, calm, style_now(g));
                }
                g->music_step++;
            }
        }
        mix_frame(g, (float)dt, &L, &R);
        vol = ((float)g->opt_volume / 10.0f);
        if (g->speech_ms > 0) vol *= 0.28f;
        L *= vol;
        R *= vol;
        idx = (wr + (uint32_t)i) & BF_RING_MASK;
        g->ring[idx * 2u] = clampf(L, -1.0f, 1.0f);
        g->ring[idx * 2u + 1u] = clampf(R, -1.0f, 1.0f);
    }
    atomic_store_explicit(&g->audio_wr, wr + (uint32_t)n, memory_order_release);
}

int bf_audio_read(BfGame *g, float *interleaved_stereo, int frames) {
    uint32_t wr, rd, have;
    int n, i;
    if (!g || !interleaved_stereo || frames <= 0) return 0;
    wr = atomic_load_explicit(&g->audio_wr, memory_order_acquire);
    rd = atomic_load_explicit(&g->audio_rd, memory_order_relaxed);
    have = wr - rd;
    n = frames;
    if ((uint32_t)n > have) n = (int)have;
    for (i = 0; i < n; i++) {
        uint32_t idx = (rd + (uint32_t)i) & BF_RING_MASK;
        interleaved_stereo[i * 2] = g->ring[idx * 2u];
        interleaved_stereo[i * 2 + 1] = g->ring[idx * 2u + 1u];
    }
    for (i = n; i < frames; i++) {
        interleaved_stereo[i * 2] = 0;
        interleaved_stereo[i * 2 + 1] = 0;
    }
    atomic_store_explicit(&g->audio_rd, rd + (uint32_t)n, memory_order_release);
    return frames;
}

int bf_audio_queued(BfGame *g) {
    uint32_t wr, rd;
    if (!g) return 0;
    wr = atomic_load_explicit(&g->audio_wr, memory_order_acquire);
    rd = atomic_load_explicit(&g->audio_rd, memory_order_acquire);
    return (int)(wr - rd);
}
