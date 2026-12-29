#ifndef BF_WIN_PLATFORM_H
#define BF_WIN_PLATFORM_H

#include "blocfugeur.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

typedef struct BfWinRenderer BfWinRenderer;

/* Crée le périphérique D3D11, la swap chain et les shaders HLSL (D3DCompile). */
int bf_win_renderer_create(HWND hwnd, BfWinRenderer **out);
void bf_win_renderer_destroy(BfWinRenderer *r);

/* WM_SIZE : relâche RTV/DSV, ResizeBuffers, recrée les vues. 1 = ok. */
int bf_win_renderer_resize(BfWinRenderer *r, int width, int height);

int bf_win_renderer_width(const BfWinRenderer *r);
int bf_win_renderer_height(const BfWinRenderer *r);

/* Consomme bf_poll_event : effets visuels + SFX. À appeler avant le mix audio. */
void bf_win_renderer_drain_events(BfWinRenderer *r, BfGame *g);

/* Avance les effets (vols de blocs, particules) puis dessine scène + HUD. */
void bf_win_renderer_frame(BfWinRenderer *r, BfGame *g, const BfView *view, float dt_sec);

/* Évènement déjà lu par le client (CLEAR → vols de blocs). */
void bf_win_renderer_event(BfWinRenderer *r, BfGame *g);

/* Atlas RGBA de Liberation Sans, ou NULL si la police bitmap reste active. */
int bf_win_renderer_set_font(BfWinRenderer *r, const unsigned char *rgba, int w, int h);

/* Plein écran exclusif DXGI, ou retour fenêtré. */
int bf_win_renderer_set_fullscreen(BfWinRenderer *r, int on);

/* Capture PPM du framebuffer (tests / Wine). */
int bf_win_renderer_screenshot(BfWinRenderer *r, const char *path);
void bf_win_renderer_request_shot(BfWinRenderer *r, const char *path);

#endif
