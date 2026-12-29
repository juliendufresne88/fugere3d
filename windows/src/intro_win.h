#ifndef BF_WIN_INTRO_H
#define BF_WIN_INTRO_H

/* Générique de glace aligné sur Mac / Linux : 3,0 + 4,4 + 5,2 s. */
void bf_win_intro_start(void);
void bf_win_intro_skip(void);
void bf_win_intro_tick(float dt);
int bf_win_intro_active(void);
float bf_win_intro_time(void);
float bf_win_intro_flash(void);
void bf_win_intro_camera(float eye[3], float target[3], float *fov);

int bf_win_intro_shard_count(void);
int bf_win_intro_shard(int i, float *x, float *y, float *z,
                       float *rx, float *ry, float *rz,
                       float *sx, float *sy, float *sz,
                       float rgb[3], float *fade);

#endif
