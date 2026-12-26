/* Pont C vers NVIDIA PhysX pour la balle de Pong 3D. */
#ifndef PG_PHYSX_H
#define PG_PHYSX_H

#ifdef __cplusplus
extern "C" {
#endif

/* 1 si la scène PhysX est prête. Journalise « PhysX actif » au premier appel. */
int pg_physx_ready(void);

/* Intègre la balle : gravité, rebond amorti, spin et effet Magnus.
 * Renvoie 1 si un mur, le sol ou le plafond a été touché. */
int pg_physx_step(float pos[3], float vel[3], float spin[2], float radius,
                  float court_w, float court_h, float dt);

#ifdef __cplusplus
}
#endif

#endif
