#ifndef BF_LINUX_RENDERER_H
#define BF_LINUX_RENDERER_H

#include "blocfugeur.h"

typedef struct BfLinuxRenderer BfLinuxRenderer;

int bf_linux_renderer_create(BfLinuxRenderer **out, int width, int height);
void bf_linux_renderer_destroy(BfLinuxRenderer *r);
int bf_linux_renderer_resize(BfLinuxRenderer *r, int width, int height);
int bf_linux_renderer_width(const BfLinuxRenderer *r);
int bf_linux_renderer_height(const BfLinuxRenderer *r);
void bf_linux_renderer_set_fx(BfLinuxRenderer *r, void *fx);
void bf_linux_renderer_frame(BfLinuxRenderer *r, BfGame *g, const BfView *view, float dt_sec);
void bf_linux_renderer_event(BfLinuxRenderer *r, BfGame *g);
int bf_linux_renderer_set_font(BfLinuxRenderer *r, const unsigned char *rgba, int w, int h);
int bf_linux_renderer_screenshot(BfLinuxRenderer *r, const char *path);

/* Dessin 3D partagé par les jeux secrets intégrés. */
void bf_linux_draw_begin(BfLinuxRenderer *r, float cr, float cg, float cb);
void bf_linux_draw_cube(BfLinuxRenderer *r, const float world[16],
                        float cr, float cg, float cb, float a, int unlit, int ghost);
void bf_linux_draw_set_camera(BfLinuxRenderer *r, const float viewProj[16],
                              const float eye[3], float flash);
void bf_linux_draw_hud_quads(BfLinuxRenderer *r, const void *verts, int nverts);
void bf_linux_draw_bind_cubes(BfLinuxRenderer *r);
void bf_linux_draw_end(BfLinuxRenderer *r);

#endif
