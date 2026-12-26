#ifndef BF_LINUX_FX_H
#define BF_LINUX_FX_H

#include "renderer_gl.h"

typedef struct BfLinuxFx BfLinuxFx;

BfLinuxFx *bf_fx_create(void);
void bf_fx_destroy(BfLinuxFx *fx);

/* Intro glace Mac : carton Krackhead Productions, puis titre en blocs de glace. */
void bf_fx_intro_start(BfLinuxFx *fx);
void bf_fx_intro_skip(BfLinuxFx *fx);
void bf_fx_intro_tick(BfLinuxFx *fx, float dt);
int bf_fx_intro_active(const BfLinuxFx *fx);
void bf_fx_intro_draw(BfLinuxFx *fx, BfLinuxRenderer *r);

/* Globe texturé, titre 3D Windows, fumée et feu. */
void bf_fx_draw_globe(BfLinuxFx *fx, BfLinuxRenderer *r, float time_sec, int width, int height);
void bf_fx_draw_title_3d(BfLinuxFx *fx, BfLinuxRenderer *r, const BfView *view);
void bf_fx_draw_vfx(BfLinuxFx *fx, BfLinuxRenderer *r, const BfView *view, float dt);

#endif
