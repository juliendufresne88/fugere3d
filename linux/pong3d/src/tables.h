/* Drapeaux d'arène sur le plateau de Pong 3D, port de SectionTables.swift. */
#ifndef PG_LINUX_TABLES_H
#define PG_LINUX_TABLES_H

#include "pong3d.h"

typedef struct PgLinuxFlagBox {
    float x, y, z, sx, sy, sz, rot;
    float rgb[3];
} PgLinuxFlagBox;

/* Recolore les boîtes 0 à 13 : fond du drapeau, lignes, bandes et rails. */
void pg_linux_recolor_table(int arena, PgSceneBox *boxes, int n);

/* Formes du drapeau, dans l'épaisseur du plateau. Renvoie le nombre écrit. */
int pg_linux_flag_boxes(int arena, float court_w, float court_l, PgLinuxFlagBox *out, int cap);

#endif
