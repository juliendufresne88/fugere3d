/*
 * Migration des sauvegardes après un changement de nom de dossier.
 * Copie, n'écrase jamais un fichier déjà présent à destination,
 * et ne supprime jamais la source. La racine et ses parents sont
 * résolus en suivant les liens. Un lien interne vers un fichier
 * ordinaire est copié par son contenu. Un lien cassé, un lien de
 * dossier ou une jonction interne fait échouer la migration.
 */
#ifndef BF_SAVE_MIGRATE_H
#define BF_SAVE_MIGRATE_H

#ifdef __cplusplus
extern "C" {
#endif

/* Copie old_path vers new_path seulement si la destination manque.
 * Les chemins Windows sont en UTF-8.
 * 0 = copié, déjà présent, ou source absente. Toute autre valeur = échec. */
int bf_save_migrate_file(const char *old_path, const char *new_path);

/* Copie récursive du contenu de old_dir vers new_dir.
 * Crée new_dir au besoin. N'écrase aucun fichier déjà présent.
 * 0 = rien à faire ou tout copié. Toute autre valeur = au moins une copie a échoué. */
int bf_save_migrate_dir(const char *old_dir, const char *new_dir);

#ifdef __cplusplus
}
#endif

#endif
