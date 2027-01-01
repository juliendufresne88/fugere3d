/*
 * Bloc Fugère 3D — cœur portable.
 * Même règles, mêmes textes, même musique, mêmes maillages pour
 * la version macOS (Swift + Metal) et la version Windows (D3D11 + CUDA).
 *
 * bf_game_tick et bf_audio_render : même fil.
 * bf_audio_read : peut être appelé depuis le fil audio.
 * Les chaînes renvoyées sont des littéraux stables (jamais NULL).
 */
#ifndef BLOCFUGEUR_H
#define BLOCFUGEUR_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define BF_COLS 10
#define BF_ROWS 22
#define BF_VISIBLE 20
#define BF_CELL 1.05f

enum {
    BF_PHASE_TITLE = 0,
    BF_PHASE_INTRO = 1,
    BF_PHASE_PLAY = 2,
    BF_PHASE_PAUSE = 3,
    BF_PHASE_OVER = 4
};

enum {
    BF_MODE_CLASSIQUE = 0,
    BF_MODE_MORPHOMANIE = 1,
    BF_MODE_TEMPETE = 2,
    BF_MODE_COUNT = 3
};

enum {
    BF_PIECE_NONE = 0,
    BF_PIECE_BARRE = 1,
    BF_PIECE_CARRE = 2,
    BF_PIECE_TE = 3,
    BF_PIECE_CROCHET_G = 4,
    BF_PIECE_CROCHET_D = 5,
    BF_PIECE_ESSE = 6,
    BF_PIECE_ZEDE = 7
};

enum {
    BF_POWER_NONE = 0,
    BF_POWER_BOMBE = 1,
    BF_POWER_ARC = 2,
    BF_POWER_PERCEUSE = 3,
    BF_POWER_SECOUSSE = 4
};

enum {
    BF_CHAR_NONE = 0,
    BF_CHAR_HUGO = 1,
    BF_CHAR_MAXIME = 2,
    BF_CHAR_SAM = 3,
    BF_CHAR_FILOU = 4,
    BF_CHAR_OWEN = 5,
    BF_CHAR_HELENE = 6
};

enum {
    BF_POSE_INTRO = 0,
    BF_POSE_TALK = 1,
    BF_POSE_FLY = 2
};

enum {
    BF_SPEECH_NONE = 0,
    BF_SPEECH_INTRO = 1,
    BF_SPEECH_QUIP = 2,
    BF_SPEECH_OVER = 3
};

enum {
    BF_EVT_LOCK = 1,
    BF_EVT_CLEAR = 2,
    BF_EVT_CASCADE = 3,
    BF_EVT_MORPH = 4,
    BF_EVT_POWER = 5,
    BF_EVT_LEVEL = 6,
    BF_EVT_GAMEOVER = 7,
    BF_EVT_HARDDROP = 8,
    BF_EVT_HOLD = 9
};

enum {
    BF_WAVE_SINE = 0,
    BF_WAVE_SQUARE = 1,
    BF_WAVE_SAW = 2,
    BF_WAVE_TRI = 3,
    BF_WAVE_NOISE = 4,
    BF_WAVE_KICK = 5
};

enum {
    BF_KEY_LEFT = 1u << 0,
    BF_KEY_RIGHT = 1u << 1,
    BF_KEY_SOFT = 1u << 2,
    BF_KEY_ROT_CW = 1u << 3,
    BF_KEY_ROT_CCW = 1u << 4,
    BF_KEY_HARD = 1u << 5,
    BF_KEY_HOLD = 1u << 6,
    BF_KEY_PAUSE = 1u << 7,
    BF_KEY_BACK = 1u << 8,
    BF_KEY_OK = 1u << 9,
    BF_KEY_QUITMENU = 1u << 10,
    BF_KEY_UP = 1u << 11
};

enum {
    BF_UI_TITLE = 0,
    BF_UI_TAGLINE,
    BF_UI_START,
    BF_UI_MODE_HINT,
    BF_UI_SKIP_HINT,
    BF_UI_PAUSE,
    BF_UI_RESUME,
    BF_UI_QUITMENU,
    BF_UI_OVER,
    BF_UI_SCORE,
    BF_UI_BEST,
    BF_UI_LEVEL,
    BF_UI_LINES,
    BF_UI_NEXT,
    BF_UI_HOLD,
    BF_UI_CTRL1,
    BF_UI_CTRL2,
    BF_UI_MORPH,
    BF_UI_CHAIN,
    BF_UI_COUNT
};

/*
 * Swift n'importe pas un simple « typedef struct BfGame BfGame » (type incomplet).
 * Le client Swift ne voit qu'un pointeur : la définition courte suffit.
 * Les .c qui touchent les champs définissent BF_GAME_FULL avant cet en-tête
 * (voir internal.h) et complètent la structure ensuite.
 */
#if defined(BF_GAME_FULL)
typedef struct BfGame BfGame;
#else
typedef struct BfGame {
    unsigned _opaque;
} BfGame;
#endif

typedef struct BfView {
    int phase;
    int mode;
    int score;
    int best;
    int level;
    int lines;
    int combo;
    int hold;
    int hold_locked;
    int next0, next1, next2;
    int start_level;
    int speech_face;
    float speech_rate;
    int active_piece;
    int active_rot;
    int active_x;
    int active_y;
    int active_power;
    int active_on;
    int ghost_y;
    float shake, flash, hue;
    float time_sec;
    int speech_who;
    int speech_kind;
    int speech_index;
    uint32_t speech_serial;
    float speech_life;
    int intro_character;
    int intro_line;
    float intro_zoom;
    float intro_spin;
    int pose;
    float pose_t;
    float banner_morph;
    float banner_chain;
    int banner_power;
    float banner_power_t;
    const char *speech_text;
    /* Options lues par l'interface. Les bannières ci-dessus restent à 0 :
       il n'y a plus de morphose, de chaîne ni de pouvoir. */
    int music_on;
    int voice_on;
    int music_style;   /* 0..23 styles v3, 24 = aléatoire */
    int music_playing; /* style 0..23 réellement entendu (aperçu compris) */
    int volume;        /* 0..10 */
    int fullscreen;
    int hover_id;
    int focus_id; /* bouton visé par Tab, 0 = aucun */
    int voice_busy; /* 1 = la synthèse vocale parle encore */
    int options_open;
    int style_dd_open;
    int style_dd_sel;     /* 0..24 */
    int style_dd_scroll;
    int selected_character; /* BF_CHAR_HUGO..HELENE */
} BfView;

typedef struct BfVert {
    float x, y, z;
    float nx, ny, nz;
} BfVert;

typedef struct BfPart {
    float x, y, z;
    float sx, sy, sz;
    float r, g, b;
} BfPart;

typedef struct BfTone {
    float freq;
    float gain;
    float dur;
    int wave;
    int pan; /* -1 gauche, 0 centre, 1 droite */
} BfTone;

typedef struct BfFly {
    float x, y, z;
    float vx, vy, vz;
    float age;
    float spin;
    int piece;
} BfFly;

typedef struct BfParticle {
    float x, y, z;
    float vx, vy, vz;
    float life, maxlife;
    float r, g, b, size;
} BfParticle;

BfGame *bf_game_create(uint32_t seed);
void bf_game_destroy(BfGame *g);

/* keys = masque maintenu (pas un évènement). dt_ms plafonné à 5000. */
void bf_game_tick(BfGame *g, uint32_t keys, int dt_ms);
void bf_view(const BfGame *g, BfView *out);

int bf_poll_event(BfGame *g);
int bf_event_type(const BfGame *g);
int bf_event_a(const BfGame *g);
int bf_event_b(const BfGame *g);
int bf_event_c(const BfGame *g);
int bf_event_cell_count(const BfGame *g);
void bf_event_cell(const BfGame *g, int index, int *col, int *row, int *piece);

int bf_board(const BfGame *g, int x, int y);
int bf_active_cells(const BfGame *g, int *xs, int *ys);
int bf_ghost_cells(const BfGame *g, int *xs, int *ys);
int bf_piece_cells(int piece, int rot, int *xs, int *ys);

void bf_piece_rgb(int piece, int power, float rgb[3]);
void bf_cell_origin(int col, int row, float *x, float *y, float *z);

const char *bf_ui(int id);
const char *bf_mode_name(int mode);
const char *bf_mode_blurb(int mode);
const char *bf_piece_name(int piece);
const char *bf_power_name(int power);
const char *bf_character_name(int who);
const char *bf_character_role(int who);

/* Fiche bio (menu d'intro / sélection). Données par personnage ; pour l'instant Hugo est rempli. */
#define BF_BIO_LINES 4
typedef struct BfCharBio {
    const char *full_name; /* « Hugo Poudy » */
    const char *name_big;  /* « POUDY », grand et blanc */
    const char *title;     /* bandeau rouge optionnel ; chaîne vide = pas de bandeau */
    const char *lines[BF_BIO_LINES];
    int line_n;
} BfCharBio;
const BfCharBio *bf_char_bio(int who);
const char *bf_speech_line(int who, int kind, int index);
int bf_intro_lines(int who);
int bf_quip_count(int who);

int bf_script_count(void);
const char *bf_script_line(int index);

uint32_t bf_utf8_next(const char **ps);
int bf_glyph_rows(uint32_t cp, uint8_t rows[8]); /* bit 0 = gauche, rangée 0 = haut */
int bf_font_codepoint_count(void);
uint32_t bf_font_codepoint_at(int index);
int bf_font_index(uint32_t cp);

/* --- Grand titre graphique de l'écran titre (partagé Windows / macOS) --- */
/* Le dessin est une liste de rectangles pleins (quads), de l'arrière vers l'avant,
 * dans un canevas de BF_TITLE_ART_W x BF_TITLE_ART_H unités (x vers la droite, y vers le bas).
 * Chaque moteur met le canevas à l'échelle dans sa boîte de titre et dessine les rectangles
 * avec ses quads d'interface existants. Couleurs sRGB 0..1, a = opacité. */
#define BF_TITLE_ART_REF_W 256.0f /* largeur d'origine : le « 3D » et le PAF gardent leur taille à l'écran */
#define BF_TITLE_ART_W 500.0f
#define BF_TITLE_ART_H 144.0f
/* Pic mesuré ~9412 rectangles (explosion + boucane + tétrominos). 4096 coupait
   « Fugère », la fumée et les blocs qui tournent, sur Mac, Windows et Linux. */
#define BF_TITLE_ART_MAX 16384
enum { BF_ART_TINT_NONE = 0, BF_ART_TINT_ACCENT = 1 };
typedef struct BfArtRect {
    float x, y, w, h;
    float r, g, b, a;
    int tint; /* BF_ART_TINT_ACCENT : remplacer r,g,b par la couleur d'accent du moteur */
} BfArtRect;
/* t = temps en secondes (animation basée sur le temps). Retourne le nombre de rectangles écrits (<= cap). */
int bf_title_art(float t, BfArtRect *out, int cap);
void bf_title_art_size(float *w, float *h); /* BF_TITLE_ART_W, BF_TITLE_ART_H (pratique pour Swift) */
/* Rectangles du logo titre refusés faute de place (cumul depuis reset). */
int bf_title_art_perdus(void);
void bf_title_art_perdus_reset(void);
#include "portraits_api.h" /* portraits pixel art partagés et voxels 3D (menu, orateur) */

int bf_character_parts(int who, int pose, float anim, float local_t, int expression, BfPart *out, int cap);
const char *bf_character_short_name(int who);
int bf_char_slot_who(int slot);
int bf_char_who_slot(int who);
int bf_clamp_character(int who);
typedef struct BfCharEffect {
    int who;
    const char *id;
    int reserved; /* aucun modificateur de jeu pour l'instant */
} BfCharEffect;
const BfCharEffect *bf_char_effect(int who);
int bf_face_count(int who);
int bf_gravity_frames(int level);
int bf_line_score(int lines, int level);
int bf_first_level_lines(int start_level);
int bf_nes_apply(int roll8, int reroll7, int previous);
int bf_nes_pick(uint32_t *rng, int previous);
int bf_pick_no_repeat(uint32_t *rng, int count, int last);

enum {
    BF_HIT_NONE = 0,
    BF_HIT_LEVEL0 = 1,
    BF_HIT_START = 20,
    BF_HIT_STYLE_PREV = 21,
    BF_HIT_STYLE_NEXT = 22,
    BF_HIT_MUSIC = 23,
    BF_HIT_VOICE = 24,
    BF_HIT_VOL_DN = 25,
    BF_HIT_VOL_UP = 26,
    BF_HIT_FULL = 27,
    BF_HIT_RESUME = 28,
    BF_HIT_MENU = 29,
    BF_HIT_REPLAY = 30,
    BF_HIT_PAUSE = 31,
    BF_HIT_SKIP = 32,
    BF_HIT_OPTIONS = 33,
    BF_HIT_CLOSE = 34,
    BF_HIT_STYLE_MENU = 35,
    BF_HIT_DROP_UP = 36,
    BF_HIT_DROP_DOWN = 37,
    BF_HIT_QUIT = 38,
    BF_HIT_STYLE_ITEM0 = 40, /* 40..64 : 24 styles + Aléatoire */
    BF_HIT_CHAR0 = 66        /* 66..71 : Hugo, Maxime, Sam, Milou, Owen, Hélène */
};

typedef struct BfHit {
    int id;
    float x, y, w, h;
} BfHit;

typedef struct BfOptions {
    int music_on;
    int style;
    int voice_on;
    int volume;
    int fullscreen;
    int selected_character; /* BF_CHAR_HUGO..HELENE */
} BfOptions;

int bf_ui_hits(const BfGame *g, float w, float h, BfHit *out, int cap);
void bf_game_click(BfGame *g, int id);
/* Ferme le menu STYLE si un clic tombe hors de la liste. Ne lance pas la partie
   et n'active aucun bouton dessous. 1 si la liste était ouverte. */
int bf_game_dropdown_outside_click(BfGame *g);
#define BF_QUIT_LABEL "Quitter le jeu"
int bf_game_wants_quit(const BfGame *g);
void bf_game_request_quit(BfGame *g);
void bf_game_clear_quit(BfGame *g);
void bf_game_hover(BfGame *g, int id);
int bf_game_hover_id(const BfGame *g);
void bf_game_set_focus(BfGame *g, int id);
int bf_game_focus_id(const BfGame *g);
int bf_ui_focus_step(const BfHit *hits, int n, int cur, int dir);
/* Tab : avance le focus du cœur (bf_ui_focus_step) sur les hits visibles.
   Menu STYLE ouvert : ignore les boutons masqués dessous. */
int bf_game_focus_step(BfGame *g, float w, float h, int dir);
void bf_palette(int level, int piece, float rgb[3]);
int bf_piece_stat(const BfGame *g, int piece);
#define BF_MUSIC_STYLE_FILE_COUNT 24
#define BF_MUSIC_STYLE_RANDOM 24
#define BF_MUSIC_STYLE_COUNT 25
#define BF_MUSIC_TUNE_COUNT 2
#define BF_MUSIC_VARIANT_COUNT 2
#define BF_MUSIC_MAX_LOOPS 96
typedef int (*bf_music_exists_fn)(const char *relpath, void *ctx);

int bf_music_style_count(void);
int bf_music_file_style_count(void);
const char *bf_music_style_name(int style);
const char *bf_music_style_slug(int style);
const char *bf_music_tune_folder(int tune);
const char *bf_music_legacy_name(int nn);
int bf_music_base_bpm(int style);
int bf_music_loop_id(int style, int tune, int variant);
int bf_music_loop_style(int loop_id);
int bf_music_loop_tune(int loop_id);
int bf_music_loop_variant(int loop_id);
int bf_music_v3_relpath(int loop_id, char *out, int cap);
int bf_music_v4_relpath(int loop_id, char *out, int cap);
int bf_music_legacy_relpath(int nn, char *out, int cap);
int bf_music_loop_relpath(int loop_id, char *out, int cap);
void bf_music_catalog_clear(void);
void bf_music_catalog_add(int loop_id);
void bf_music_catalog_add_legacy(int nn);
void bf_music_catalog_clear_v4(void);
void bf_music_catalog_add_v4(int loop_id);
int bf_music_catalog_count(void);
int bf_music_catalog_is_v3(void);
int bf_music_v4_count(void);
int bf_music_v4_present(int loop_id);
int bf_music_loop_present(int loop_id);
int bf_music_style_has_file(int style);
int bf_music_collect_loops(int style, int *ids, int cap);
int bf_music_collect_v4(int *ids, int cap);
int bf_music_scan(bf_music_exists_fn exists, void *ctx);
#define BF_MUSIC_BANK_V3 3
#define BF_MUSIC_BANK_V4 4
int bf_music_file_bank(const BfGame *g);
void bf_music_ensure_loop(BfGame *g);

void bf_options_default(BfOptions *o);
int bf_options_load(const char *path, BfOptions *o);
int bf_options_save(const char *path, const BfOptions *o);
void bf_game_apply_options(BfGame *g, const BfOptions *o);
void bf_game_read_options(const BfGame *g, BfOptions *o);
int bf_stack_high(const BfGame *g);

int bf_music_tones(int level, int mode, int step, int calm, BfTone *out, int cap);
int bf_stinger_tones(int who, int variant, BfTone *out, int cap);

void bf_audio_render(BfGame *g, int sample_rate, int frames);
int bf_audio_read(BfGame *g, float *interleaved_stereo, int frames);
int bf_audio_queued(BfGame *g);

/* Musique en fichiers : lot v3 (music/<tune>/NN-style-vN.{flac,m4a,mp3},
   24 styles x v1/v2 x Korobeiniki/Fée Dragée). Si le lot v3 est absent, repli
   sur l'ancien plat music/NN-*.{flac,m4a,mp3} (styles 1..13).
   Lot v4 optionnel, mêmes noms, dans music-v4/<tune>/... Réservé aux menus
   (titre et écran de fin) : parcours de TOUTES les boucles v4 présentes, ordre au hasard
   (chaque piste une fois par tour, puis nouveau mélange), chacune jouée une fois en entier, puis crossfade de
   BF_MUSIC_CROSSFADE_DEFAULT_SEC (3 s) vers la suivante. La musique en
   partie (et l'aperçu d'un style) reste sur le catalogue v3, inchangé.
   bf_music_file_index : identifiant de boucle 0..95, ou -1 = puce procédurale
   (fichier manquant). bf_music_file_bank dit si l'hôte doit lire music/ (3)
   ou music-v4/ (4). bf_music_notify_track_ended avance à la suivante.
   bf_music_ensure_loop choisit une boucle valide dès que le catalogue est rempli. */
void bf_game_set_external_music(BfGame *g, int on);
int bf_music_file_index(const BfGame *g);
float bf_music_file_rate(const BfGame *g);
float bf_music_file_gain(const BfGame *g);
int bf_music_file_loop(const BfGame *g);
void bf_music_notify_track_ended(BfGame *g);

/* Crossfade entre deux boucles. Toute transition (fin de fichier, passage
   menu -> partie, changement de style dans les options) utilise
   BF_MUSIC_CROSSFADE_DEFAULT_SEC (3 s). Le menu déroulant de style doit
   appeler :
     bf_music_request_style(g, style, BF_MUSIC_CROSSFADE_DROPDOWN_SEC);
   soit 1 s. style : 0..23, ou BF_MUSIC_STYLE_RANDOM (24). Une durée <= 0
   revient à 3 s. Met à jour le style des options. */
#define BF_MUSIC_CROSSFADE_DEFAULT_SEC 3.0f
#define BF_MUSIC_CROSSFADE_DROPDOWN_SEC 1.0f
void bf_music_request_style(BfGame *g, int style, float crossfade_seconds);
float bf_music_crossfade_seconds(const BfGame *g);
int bf_music_play_serial(const BfGame *g);
float bf_music_take_crossfade_seconds(BfGame *g);
/* Enveloppe à puissance constante : incoming=0 sortant (1->0), 1 entrant (0->1). */
float bf_music_crossfade_gain(float t_sec, float duration_sec, int incoming);

/* Voix : l'hôte signale le début/fin de la synthèse (bouche + synchro intro). */
void bf_game_set_voice_busy(BfGame *g, int busy);
int bf_game_voice_busy(const BfGame *g);

/* Durée réelle du clip vocal (ms), pour caler le texte d'intro sur la voix. */
void bf_game_set_speech_audio_ms(BfGame *g, int ms);
/* Volume des voix 0..1, plus fort que volume/10, 0 si voix coupée. */
float bf_voice_gain(const BfGame *g);

/* Meilleurs scores : fichier à part (scores.txt), chargé au lancement. */
#define BF_SCORES_MAX 10
typedef struct BfScores {
    int n;
    int entries[BF_SCORES_MAX];
    int best;
} BfScores;
void bf_scores_clear(BfScores *s);
int bf_scores_load(const char *path, BfScores *s);
int bf_scores_save(const char *path, const BfScores *s);
int bf_scores_add(BfScores *s, int score);
void bf_game_apply_scores(BfGame *g, const BfScores *s);
void bf_game_read_best(const BfGame *g, BfScores *s);

typedef struct BfRect {
    float x, y, w, h;
} BfRect;

typedef struct BfTitleChrome {
    float u;
    BfRect title, card, drop, play, options, grid, music, voice;
    BfRect level[10];
    BfRect char_cell[6];
    BfRect char_head[6];
    BfRect char_name[6];
    float slogan0_y, slogan1_y, slogan2_y, hint_y, style_y, level_lbl_y, toggle_y;
    BfRect quit;
} BfTitleChrome;

/* Liste STYLE : 8 lignes visibles, 25 entrées (24 styles + Aléatoire). */
#define BF_DD_VISIBLE 8
#define BF_DD_COUNT 25

typedef struct BfOptionsChrome {
    float u, title_y, vol_lbl_y, style_lbl_y;
    BfRect card, volume, voice, music, close;
    BfRect style[BF_DD_COUNT];
    int style_n;
    BfRect quit;
} BfOptionsChrome;

typedef struct BfDropChrome {
    BfRect box, up, down;
    BfRect items[BF_DD_VISIBLE];
    int first, visible, count;
} BfDropChrome;

float bf_ui_unit(float W, float H);
void bf_title_chrome(float W, float H, BfTitleChrome *o);
void bf_options_chrome(float W, float H, BfOptionsChrome *o);
void bf_dropdown_chrome(float W, float H, const BfRect *anchor, int scroll, BfDropChrome *o);
/* Ancre unique du menu STYLE (titre, pause, intro, partie). */
void bf_dropdown_anchor(int phase, float W, float H, BfRect *out);
void bf_play_style_button(float W, float H, BfRect *out);

/* Mise en page de partie (Mac et PC identiques) : colonnes, puits, aperçu. */
typedef struct BfPlayChrome {
    float u;
    BfRect left, right, field, next, pause, style, speaker, speech, keys;
} BfPlayChrome;
void bf_play_chrome(float W, float H, BfPlayChrome *o);

typedef struct BfIntroChrome {
    float u;
    BfRect style, pause, skip, bar, quit;
} BfIntroChrome;
void bf_intro_chrome(float W, float H, BfIntroChrome *o);

typedef struct BfPauseChrome {
    float u;
    BfRect card, resume, menu, music, voice, style, options, top_style, top_pause, quit;
} BfPauseChrome;
void bf_pause_chrome(float W, float H, BfPauseChrome *o);

typedef struct BfOverChrome {
    float u;
    BfRect card, replay, menu, top_style, top_pause, quit;
    BfRect narration, face, badge, line; /* passage Hélène, entre TOP et REJOUER */
} BfOverChrome;
void bf_over_chrome(float W, float H, BfOverChrome *o);
const char *bf_over_narration(void);
const char *bf_over_helene_line(void);
float bf_frame_pad(float thick, float u);

/* Projection dont le NDC -1..1 tombe dans un rectangle UI (origine haut-gauche). */
void bf_mat4_perspective_rect(float m[16], float fov_deg, float znear, float zfar,
                              float fb_w, float fb_h,
                              float rect_x, float rect_y, float rect_w, float rect_h);

/* Caméra cadrée pour que tout le puits tienne dans field, centré, jouable. */
void bf_camera_playfield(const BfGame *g, float W, float H, const BfRect *field,
                         float eye[3], float target[3], float up[3], float *fov_deg,
                         float proj[16]);


/* Matrices colonne-majeur. Perspective : NDC z dans [0, 1] (Metal et D3D). */
void bf_mat4_perspective(float m[16], float fov_deg, float aspect, float znear, float zfar);
void bf_mat4_look_at(float m[16], const float eye[3], const float target[3], const float up[3]);
void bf_mat4_mul(float out[16], const float a[16], const float b[16]);
void bf_mat4_trs(float m[16], float tx, float ty, float tz,
                 float rot_x, float rot_y, float rot_z,
                 float sx, float sy, float sz);
void bf_camera_look(const BfGame *g, float eye[3], float target[3], float up[3], float *fov_deg);

/* NULL : renvoie le nombre de sommets requis. Triangles CCW, cube centré, demi-taille 0.5. */
int bf_mesh_rounded_cube(BfVert *out, int cap);

void bf_fly_init(BfFly *f, int col, int row, int piece, int salt);
int bf_fly_step(BfFly *f, float dt); /* 1 = éclater en particules */

int bf_particle_burst(BfParticle *ps, int cap, float x, float y, float z,
                      float r, float g, float b, int salt, int add);
void bf_particle_integrate(BfParticle *ps, int cap, float dt);

const char *bf_build_id(void);

/* Crochets de test. Les clients n'ont pas à s'en servir. */
void bf_debug_set_cell(BfGame *g, int x, int y, int piece);
void bf_debug_fill_row(BfGame *g, int y, int piece);
void bf_debug_resolve(BfGame *g);
void bf_debug_begin_play(BfGame *g);
void bf_debug_force_active(BfGame *g, int piece, int rot, int x, int y);
void bf_debug_set_power(BfGame *g, int power);
void bf_debug_set_mode(BfGame *g, int mode);
void bf_debug_set_level(BfGame *g, int level);
void bf_debug_set_lines(BfGame *g, int lines);
void bf_debug_set_start_level(BfGame *g, int level);
void bf_debug_frames(BfGame *g, int frames, uint32_t keys);
void bf_debug_set_shake(BfGame *g, float shake);
int bf_debug_check(const BfGame *g);
int bf_debug_count_cells(const BfGame *g);

#ifdef __cplusplus
}
#endif

#endif

/* Tetris Gilligan (mode caché) — exposé au client Swift via le module CBlocFugeur */
#include "gilligan.h"
/* Chantier créatif: commentateur, succès, easter egg joual, slogans. */
#include "bf_creatif.h"
/* Mode Chantier et thème Porte-Crayons Jaunes — module autonome. */
#include "chantier.h"
/* Copie des sauvegardes d'un ancien dossier de nom vers le dossier actuel. */
#include "bf_save_migrate.h"
