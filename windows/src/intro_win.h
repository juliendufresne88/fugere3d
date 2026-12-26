#ifndef BF_WIN_INTRO_H
#define BF_WIN_INTRO_H

/* Générique de lancement, même minutage que Mac et Linux :
   3,0 s de carton, 4,4 s de chute, 5,2 s de rotation sur l'axe X. */
void bf_win_intro_start(void);
void bf_win_intro_skip(void);
void bf_win_intro_tick(float dt_sec);
int bf_win_intro_active(void);
float bf_win_intro_time(void);

int bf_win_intro_shard_count(void);
/* 1 si l'éclat est visible. Couleur déjà fondue. */
int bf_win_intro_shard(int i, float *x, float *y, float *z,
                       float *rx, float *ry, float *rz,
                       float *sx, float *sy, float *sz,
                       float *cr, float *cg, float *cb, float *a);

#endif
