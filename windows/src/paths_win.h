#ifndef BF_WIN_PATHS_H
#define BF_WIN_PATHS_H

#include <stddef.h>

/* Tampon UTF-8 assez large pour un dossier d'exe accentué ou un chemin long. */
#define BF_WIN_PATH 4096

/* Dossier de BlocFugere3D.exe, sans slash final. Chemin UTF-8. */
int bf_win_exe_dir(char *out, int cap);

/* Concatène a\\b dans out. 1 = ok. */
int bf_win_join(char *out, int cap, const char *a, const char *b);

int bf_win_file_exists(const char *path);

/* PlaySoundW : limite historique de 256 caractères, sans troncature.
 * 1 = chemin utilisable (direct ou court) dans out.
 * 2 = trop long, lire le WAV en mémoire.
 * 0 = échec. */
#define BF_WIN_PLAYSOUND_MAX 256
int bf_win_playsound_resolve(const char *utf8, wchar_t *out, int cap);
int bf_win_play_wav_utf8(const char *utf8, int async);
void bf_win_play_wav_stop(void);

#endif
