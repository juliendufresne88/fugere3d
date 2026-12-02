/* Tetris Gilligan — mode caché de Bloc-Fugeur 3D (Crackheads Productions).
   Cœur C11 autonome : détecteur du code secret (6 × musique) et moteur NES de l'île. */
#ifndef TETRIS_GILLIGAN_H
#define TETRIS_GILLIGAN_H

#ifdef __cplusplus
extern "C" {
#endif

/* ---------- Code secret : 6 appuis consécutifs sur MUSIQUE ---------- */
#define TG_SECRET_PRESSES 6
#define TG_SECRET_GAP_MS 1500.0   /* délai max entre deux appuis */

enum { TG_SRC_NONE = 0, TG_SRC_KEY = 1, TG_SRC_MOUSE = 2 };

typedef struct TgSecret {
    int count;       /* appuis consécutifs comptés */
    int source;      /* TG_SRC_KEY ou TG_SRC_MOUSE (la série ne mélange pas) */
    double last_ms;  /* horodatage du dernier appui */
    int triggered;   /* nombre total de déclenchements */
} TgSecret;

void tg_secret_reset(TgSecret *s);
/* Un appui sur le bouton/touche musique. Renvoie 1 au 6e appui consécutif (et remet à zéro). */
int tg_secret_music(TgSecret *s, int source, double now_ms);
/* Toute autre entrée (autre touche, autre clic) casse la série. */
void tg_secret_other(TgSecret *s);

/* ---------- Moteur de jeu de l'île (règles NES type A) ---------- */
#define TG_W 10
#define TG_H 22          /* 20 rangées visibles + 2 cachées au-dessus */
#define TG_VISIBLE 20
#define TG_JELLO 8       /* identifiant de case Jell-O */
#define TG_SCORE_CAP 999999

enum {
    TG_K_LEFT = 1, TG_K_RIGHT = 2, TG_K_SOFT = 4,
    TG_K_CW = 8, TG_K_CCW = 16, TG_K_FAST = 32
};

enum { TG_EV_NONE = 0, TG_EV_LOCK = 1, TG_EV_CLEAR = 2, TG_EV_LEVEL = 4, TG_EV_JELLO = 8, TG_EV_OVER = 16 };

typedef struct TgGame {
    unsigned char board[TG_H][TG_W]; /* y = 0 plancher ; 0 vide, 1..7 pièce, 8 Jell-O */
    int piece, rot, px, py, jello;   /* pièce active (piece 0 = aucune, pendant l'ARE) */
    int next, next_jello;
    int start_level, level, lines, score;
    int grav_ctr, das_ctr, soft_rows, fast, are;
    int over;
    unsigned rng;
    unsigned prev_keys;
    int spawns, since_jello;
    int jello_locked, jello_filled_total, last_jello_fill;
    int last_clear, clear_flash, events;
    int stats[9];
    double acc_ms;
} TgGame;

void tg_init(TgGame *g, unsigned seed, int start_level);
/* Une image NTSC (60,0988 Hz). keys = masque TG_K_* maintenu. */
void tg_frame(TgGame *g, unsigned keys);
/* Convertit dt en images (max 6 par appel). Renvoie le nombre d'images jouées. */
int tg_tick(TgGame *g, unsigned keys, double dt_ms);
int tg_cell(const TgGame *g, int x, int y);
/* Cases de la pièce active : out[8] = x0,y0,...,x3,y3. Renvoie 4, ou 0 sans pièce. */
int tg_active_cells(const TgGame *g, int *out);
int tg_piece_cells(int piece, int rot, int px, int py, int *out);
int tg_ghost_y(const TgGame *g);
int tg_score_for(int lines, int level);
/* Courbe de chute de l'île : NES lissée (aucun saut brutal, ex. niveau 7→8 : 13→8 images sur NES). */
int tg_gravity_frames(int level);
/* Remplit de Jell-O les trous (cases vides sous la surface) des colonnes x0..x1. Renvoie le nombre de cases. */
int tg_fill_holes(TgGame *g, int x0, int x1);
int tg_take_events(TgGame *g);
const char *tg_piece_name(int piece);

/* Aides de test */
void tg_debug_set_cell(TgGame *g, int x, int y, int v);
void tg_debug_set_active(TgGame *g, int piece, int rot, int x, int y, int jello);
void tg_debug_drop_lock(TgGame *g); /* descend la pièce active jusqu'au sol et la verrouille */

#ifdef __cplusplus
}
#endif
#endif
