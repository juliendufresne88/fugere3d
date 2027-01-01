/*
 * Accès fichiers de profil. Les chemins sont en UTF-8.
 * Windows : conversion UTF-16 puis API W. POSIX : fopen / rename / remove / mkdir / stat / access.
 */
#ifndef BF_FS_UTF8_H
#define BF_FS_UTF8_H

#include <stdio.h>

#ifdef __cplusplus
extern "C" {
#endif

FILE *bf_fopen_utf8(const char *path, const char *mode);
int bf_rename_utf8(const char *from, const char *to);
int bf_remove_utf8(const char *path);
int bf_mkdir_utf8(const char *path);
int bf_stat_utf8(const char *path);
int bf_access_utf8(const char *path);

#ifdef __cplusplus
}
#endif

#endif
