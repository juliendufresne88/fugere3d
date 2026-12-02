#ifndef BLOCFUGEUR_INTERNAL_H
#define BLOCFUGEUR_INTERNAL_H

#define BF_GAME_FULL 1
#include "blocfugeur.h"

#include <stdatomic.h>
#include <stdint.h>

#define BF_EV_CAP 24
#define BF_CELL_CAP 80
#define BF_SPEECH_Q 8
#define BF_RING_FRAMES 8192u
#define BF_RING_MASK (BF_RING_FRAMES - 1u)

typedef struct BfEvent {
    int type;
    int a, b, c;
    int cell_count;
    int cx[BF_CELL_CAP];
    int cy[BF_CELL_CAP];
    int cp[BF_CELL_CAP];
} BfEvent;

typedef struct BfSpeechItem {
    int who;
    int kind;
    int index;
} BfSpeechItem;

typedef struct BfNote {
    float freq, gain, dur, age;
    int wave;
    int pan;
    int on;
    uint32_t ns;
    double phase;
} BfNote;

struct BfGame {
    uint32_t rng;
    int phase;
    int mode;
    int score;
    int best;
    int level;
    int lines;
    int lines_to_next;
    uint8_t board[BF_ROWS][BF_COLS];

    int active_on;
    int active_piece;
    int active_rot;
    int active_x;
    int active_y;
    int active_power;
    int morphs_left;
    int morph_rows;
    int morph_target;

    int start_level;
    int prev_id;
    int next_id;
    int has_prev;

    uint32_t keys_prev;
    int das_dir;
    int das_count;
    int drop_count;
    int soft_rows;
    int fast_drop; /* 1 : descente rapide NES lancée (Espace), jusqu'au verrou */
    int are_left;
    int clear_left;
    int64_t frame_acc;
    int last_line[8];
    int last_face[8];

    float shake, flash, hue;
    double time_sec;
    int combo;

    int intro_i;
    int intro_who;
    int intro_line;
    int intro_line_ms;
    int intro_char_ms;

    int speech_who;
    int speech_kind;
    int speech_index;
    int speech_ms;
    uint32_t speech_serial;
    int quip_n[8];
    BfSpeechItem sq[BF_SPEECH_Q];
    int sq_h;
    int sq_n;

    int speech_face;
    float speech_rate;
    int opt_music;
    int opt_style;
    int opt_voice;
    int opt_volume;
    int opt_full;
    int opt_character; /* BF_CHAR_HUGO..HELENE, choix sauvé, sans effet de jeu */
    int preview_style;
    int hover_id;
    int ui_focus;
    int resolved_style;
    int spawned[8];

    BfEvent ev[BF_EV_CAP];
    int ev_h;
    int ev_n;
    int cur_valid;
    BfEvent cur;

    int music_started;
    int music_step;
    double step_into;
    uint32_t audio_serial_seen;
    BfNote notes[24];
    int ext_music; /* 1 : l'hôte joue un fichier du catalogue, pas de notes de musique */
    int menu_style;      /* identifiant de boucle 0..95, ou -1 */
    int menu_prev_style;
    int menu_puce_steps;
    int music_play_serial; /* s'incrémente à chaque nouvelle prise */
    float music_xfade_sec; /* durée du prochain crossfade, en secondes */
    int music_bank;        /* BF_MUSIC_BANK_V3 ou BF_MUSIC_BANK_V4 */
    int music_v4_pos;      /* dernière boucle v4 jouée, ou -1 */
    int music_v4_order[BF_MUSIC_MAX_LOOPS]; /* playlist mélangée */
    int music_v4_n;
    int music_v4_i;

    int voice_busy;
    int voice_started;
    int speech_audio_ms;
    char speech_vis[192];
    int options_open;
    int style_dd_open;
    int style_dd_sel;
    int style_dd_scroll;
    int wants_quit;

    float ring[BF_RING_FRAMES * 2u];
    _Alignas(8) atomic_uint audio_wr;
    _Alignas(8) atomic_uint audio_rd;
};

uint32_t bf_rng(BfGame *g);
int bf_music_in_menu(const BfGame *g);
void bf_ui_tick_sound(BfGame *g);

#endif
