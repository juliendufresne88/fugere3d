/*
 * Accès fichiers de profil. Les chemins sont en UTF-8.
 * Windows : conversion UTF-16 puis API W. POSIX : fopen / rename.
 * Sous Windows natif, un chemin long reçoit le préfixe \\?\.
 */
#ifndef BF_FS_UTF8_H
#define BF_FS_UTF8_H

#include <stdio.h>

#ifdef _WIN32
#include <wchar.h>
#endif

#ifdef __cplusplus
extern "C" {
#endif

/* Capacité conseillée pour un chemin UTF-8 Windows, préfixe long compris. */
#define BF_FS_UTF8_PATH 4096

FILE *bf_fopen_utf8(const char *path, const char *mode);
int bf_rename_utf8(const char *from, const char *to);

#ifdef _WIN32
/* UTF-8 vers UTF-16. 1 = ok. Les chemins absolus perdent « . » et « .. »
 * sans remonter au-delà de la racine du lecteur ni du partage UNC.
 * Sous Windows natif, préfixe \\?\ si le chemin dépasse MAX_PATH.
 * Wine n'ajoute pas ce préfixe. */
int bf_win_utf8_to_wide(const char *utf8, wchar_t *out, int cap);
#endif

#ifdef __cplusplus
}
#endif

#endif
