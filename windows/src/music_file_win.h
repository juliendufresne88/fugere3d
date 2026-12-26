#ifndef BF_WIN_MUSIC_FILE_H
#define BF_WIN_MUSIC_FILE_H

#include "blocfugeur.h"

/* Scanne music/ et music-v4/ à côté de l'exe, remplit le catalogue du cœur. */
int bf_win_file_music_start(BfGame *game);
void bf_win_file_music_pump(BfGame *game, float dt_sec);
void bf_win_file_music_stop(void);
int bf_win_file_music_active(void);
int bf_win_file_music_catalog(void);

#endif
