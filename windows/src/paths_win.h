#ifndef BF_WIN_PATHS_H
#define BF_WIN_PATHS_H

/* Tampon UTF-8 assez large pour un dossier d'exe accentué ou un chemin long. */
#define BF_WIN_PATH 4096

/* Dossier de BlocFugere3D.exe, sans slash final. Chemin UTF-8. */
int bf_win_exe_dir(char *out, int cap);

/* Concatène a\\b dans out. 1 = ok. */
int bf_win_join(char *out, int cap, const char *a, const char *b);

int bf_win_file_exists(const char *path);

#endif
