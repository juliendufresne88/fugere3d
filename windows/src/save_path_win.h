#ifndef BF_SAVE_PATH_WIN_H
#define BF_SAVE_PATH_WIN_H

#include <wchar.h>

/* UTF-8 alloué, taille exacte. NULL si conversion impossible. */
char *bf_win_wide_to_utf8_alloc(const wchar_t *wide);

/* dir\\leaf alloué. NULL si l'un des deux manque. Jamais de troncature. */
char *bf_win_path_join_alloc(const char *dir, const char *leaf);

#endif
