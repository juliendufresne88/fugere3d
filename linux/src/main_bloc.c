/* Client Linux de Bloc Fugère 3D. Krackhead Productions.
   Les jeux Pong 3D, Nibbles 3D et Tetris Gilligan restent secrets :
   cinq clics sur VOIX ou MUSIQUE ouvrent la salle secrète. */
#include "arcade.h"
#include "audio_linux.h"
#include "font_linux.h"
#include "fx_linux.h"
#include "gl_linux.h"
#include "paths_linux.h"
#include "renderer_gl.h"
#include "secret.h"
#include "sfx_linux.h"
#include "voice_linux.h"

#include "blocfugeur.h"
#include "hud.h"

#include <SDL.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int hit_at(BfGame *g, BfLinuxRenderer *r, float x, float y) {
    BfHit hits[96];
    int n, i;
    float W, H;
    if (!g || !r) return BF_HIT_NONE;
    W = (float)bf_linux_renderer_width(r);
    H = (float)bf_linux_renderer_height(r);
    n = bf_ui_hits(g, W, H, hits, 96);
    for (i = n - 1; i >= 0; i--) {
        if (x >= hits[i].x && y >= hits[i].y &&
            x < hits[i].x + hits[i].w && y < hits[i].y + hits[i].h)
            return hits[i].id;
    }
    return BF_HIT_NONE;
}

static void persist_load(BfGame *g, const char *opt_path, const char *score_path) {
    BfOptions o;
    BfScores s;
    bf_options_default(&o);
    bf_options_load(opt_path, &o);
    bf_game_apply_options(g, &o);
    bf_scores_clear(&s);
    bf_scores_load(score_path, &s);
    bf_game_apply_scores(g, &s);
}

static void persist_save(BfGame *g, const char *opt_path, const char *score_path) {
    BfOptions o;
    BfScores s;
    bf_game_read_options(g, &o);
    bf_options_save(opt_path, &o);
    bf_scores_clear(&s);
    bf_game_read_best(g, &s);
    bf_scores_save(score_path, &s);
}

int main(int argc, char **argv) {
    SDL_Window *win;
    SDL_GLContext ctx;
    BfLinuxRenderer *ren = NULL;
    BfGame *game;
    BfArcade *arcade;
    BfLinuxSecret secret;
    BfJoualSecret joual;
    BfView view;
    int running = 1, w = 1280, h = 800;
    int click_id = BF_HIT_NONE, click_x = 0, click_y = 0, clicked = 0;
    int mx = 0, my = 0;
    Uint64 prev;
    char save_dir[1024], opt_path[1100], score_path[1100];
    int shot = 0, frames = 0, max_frames = 0;
    const char *shot_path = NULL;
    int i;
    int secret_fired = 0;
    int skip_intro = 0;
    int intro_shot = 0;
    uint32_t prev_keys = 0;
    BfLinuxFx *fx;

    for (i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--shot") && i + 1 < argc) {
            shot = 1;
            shot_path = argv[++i];
        } else if (!strcmp(argv[i], "--frames") && i + 1 < argc) {
            max_frames = atoi(argv[++i]);
        } else if (!strcmp(argv[i], "--skip-intro")) {
            skip_intro = 1;
        } else if (!strcmp(argv[i], "--intro")) {
            intro_shot = 1;
        }
    }

    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO | SDL_INIT_GAMECONTROLLER | SDL_INIT_TIMER) != 0) {
        fprintf(stderr, "SDL : %s\n", SDL_GetError());
        return 1;
    }
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, 3);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, 3);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK, SDL_GL_CONTEXT_PROFILE_CORE);
    SDL_GL_SetAttribute(SDL_GL_DOUBLEBUFFER, 1);
    SDL_GL_SetAttribute(SDL_GL_DEPTH_SIZE, 24);
    win = SDL_CreateWindow("Bloc Fugère 3D", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, w, h,
                           SDL_WINDOW_OPENGL | SDL_WINDOW_RESIZABLE | SDL_WINDOW_ALLOW_HIGHDPI);
    if (!win) {
        fprintf(stderr, "fenêtre : %s\n", SDL_GetError());
        return 1;
    }
    ctx = SDL_GL_CreateContext(win);
    if (!ctx || !bf_gl_load()) {
        fprintf(stderr, "OpenGL 3.3 indisponible.\n");
        return 1;
    }
    SDL_GL_SetSwapInterval(shot ? 0 : 1);
    SDL_GL_GetDrawableSize(win, &w, &h);
    if (!bf_linux_renderer_create(&ren, w, h)) {
        fprintf(stderr, "rendu OpenGL impossible.\n");
        return 1;
    }
    if (bf_linux_font_init())
        bf_linux_renderer_set_font(ren, bf_linux_font_atlas_rgba(),
                                   bf_linux_font_atlas_w(), bf_linux_font_atlas_h());
    fx = bf_fx_create();
    bf_linux_renderer_set_fx(ren, fx);
    if (!skip_intro && (!shot || intro_shot)) bf_fx_intro_start(fx);

    game = bf_game_create((uint32_t)SDL_GetTicks() | 1u);
    if (!game) return 1;
    bf_linux_save_dir(save_dir, (int)sizeof(save_dir));
    bf_linux_join(opt_path, (int)sizeof(opt_path), save_dir, "options.txt");
    bf_linux_join(score_path, (int)sizeof(score_path), save_dir, "scores.txt");
    persist_load(game, opt_path, score_path);
    bf_linux_audio_start();
    bf_linux_voice_start();
    bf_linux_sfx_start();
    if (bf_fx_intro_active(fx))
        bf_linux_sfx_play("commun/intro_cinematique_impact");
    arcade = bf_arcade_create();
    bf_secret_reset(&secret);
    bf_joual_reset(&joual);
    prev = SDL_GetPerformanceCounter();

    while (running) {
        SDL_Event e;
        unsigned keys = 0;
        Uint64 now = SDL_GetPerformanceCounter();
        float dt = (float)((now - prev) / (double)SDL_GetPerformanceFrequency());
        const Uint8 *ks;
        double tsec = now / (double)SDL_GetPerformanceFrequency();
        int hover;
        prev = now;
        if (dt < 0) dt = 0;
        if (dt > 0.05f) dt = 0.05f;
        bf_linux_hud_toast_tick(dt);
        clicked = 0;
        secret_fired = 0;
        while (SDL_PollEvent(&e)) {
            if (e.type == SDL_QUIT) running = 0;
            if (e.type == SDL_WINDOWEVENT &&
                (e.window.event == SDL_WINDOWEVENT_SIZE_CHANGED ||
                 e.window.event == SDL_WINDOWEVENT_RESIZED)) {
                SDL_GL_GetDrawableSize(win, &w, &h);
                bf_linux_renderer_resize(ren, w, h);
            }
            if (e.type == SDL_MOUSEBUTTONDOWN && e.button.button == SDL_BUTTON_LEFT) {
                clicked = 1;
                click_x = e.button.x;
                click_y = e.button.y;
                click_id = hit_at(game, ren, (float)click_x, (float)click_y);
            }
            if (e.type == SDL_KEYDOWN && e.key.keysym.scancode == SDL_SCANCODE_F11) {
                Uint32 flags = SDL_GetWindowFlags(win);
                SDL_SetWindowFullscreen(win, (flags & SDL_WINDOW_FULLSCREEN_DESKTOP) ? 0 : SDL_WINDOW_FULLSCREEN_DESKTOP);
            }
            if (e.type == SDL_KEYDOWN && e.key.keysym.scancode != SDL_SCANCODE_F11)
                bf_secret_break(&secret);
            if (e.type == SDL_KEYDOWN && !e.key.repeat && !bf_fx_intro_active(fx) &&
                bf_arcade_mode(arcade) == BF_ARCADE_NONE) {
                SDL_Keycode k = e.key.keysym.sym;
                if (k >= SDLK_a && k <= SDLK_z) {
                    int hit = bf_joual_feed(&joual, (int)k, (double)SDL_GetTicks());
                    if (hit == 2) {
                        const char *surprise = bf_joual_surprise(&joual);
                        if (surprise && surprise[0])
                            bf_linux_hud_toast(surprise, 3.2f);
                    } else if (hit == 1) {
                        bf_linux_hud_toast(bf_joual_annonce(bf_joual_actif(&joual)), 3.2f);
                    }
                }
            }
            if (bf_fx_intro_active(fx) &&
                (e.type == SDL_KEYDOWN || e.type == SDL_MOUSEBUTTONDOWN))
                bf_fx_intro_skip(fx);
        }
        SDL_GetMouseState(&mx, &my);
        ks = SDL_GetKeyboardState(NULL);
        if (ks[SDL_SCANCODE_LEFT] || ks[SDL_SCANCODE_A]) keys |= BF_KEY_LEFT;
        if (ks[SDL_SCANCODE_RIGHT] || ks[SDL_SCANCODE_D]) keys |= BF_KEY_RIGHT;
        if (ks[SDL_SCANCODE_DOWN] || ks[SDL_SCANCODE_S]) keys |= BF_KEY_SOFT;
        if (ks[SDL_SCANCODE_UP] || ks[SDL_SCANCODE_W] || ks[SDL_SCANCODE_X]) keys |= BF_KEY_ROT_CW;
        if (ks[SDL_SCANCODE_Z]) keys |= BF_KEY_ROT_CCW;
        if (ks[SDL_SCANCODE_UP] || ks[SDL_SCANCODE_W]) keys |= BF_KEY_UP;
        if (ks[SDL_SCANCODE_SPACE]) {
            bf_view(game, &view);
            if (view.phase == BF_PHASE_PLAY) keys |= BF_KEY_HARD;
            else keys |= BF_KEY_OK;
        }
        if (ks[SDL_SCANCODE_RETURN]) keys |= BF_KEY_OK;
        if (ks[SDL_SCANCODE_ESCAPE]) keys |= BF_KEY_BACK;
        if (ks[SDL_SCANCODE_P]) keys |= BF_KEY_PAUSE;
        if (ks[SDL_SCANCODE_Q]) keys |= BF_KEY_QUITMENU;

        if (bf_fx_intro_active(fx)) {
            bf_fx_intro_tick(fx, dt);
            bf_linux_audio_pump_bf(game, 1);
            bf_linux_sfx_pump(1.0f, 0);
            bf_linux_voice_silence();
            bf_view(game, &view);
            bf_linux_renderer_frame(ren, game, &view, dt);
        } else if (bf_arcade_mode(arcade) != BF_ARCADE_NONE) {
            if (!bf_arcade_tick(arcade, keys, click_x, click_y, clicked, mx, my, dt, w, h)) {
                /* retour au jeu hôte */
            }
            bf_linux_audio_pump_bf(game, 1);
            bf_linux_voice_silence();
            bf_arcade_audio(arcade, 0);
            bf_arcade_draw(arcade, ren);
        } else {
            hover = hit_at(game, ren, (float)mx, (float)my);
            bf_game_hover(game, hover);
            if (clicked) {
                BfOptions o;
                bf_linux_sfx_menu(click_id);
                bf_game_read_options(game, &o);
                if (click_id == BF_HIT_VOICE || click_id == BF_HIT_MUSIC) {
                    secret_fired = bf_secret_click(&secret, click_id, tsec, o.voice_on, o.music_on);
                    bf_game_click(game, click_id);
                    if (secret_fired) {
                        o.voice_on = secret.voice_before;
                        o.music_on = secret.music_before;
                        bf_game_apply_options(game, &o);
                        bf_arcade_open_menu(arcade);
                    }
                } else {
                    if (click_id != BF_HIT_NONE) bf_game_click(game, click_id);
                    else bf_game_dropdown_outside_click(game);
                    bf_secret_break(&secret);
                }
            }
            bf_game_tick(game, keys, (int)(dt * 1000.0f) < 1 ? 1 : (int)(dt * 1000.0f));
            while (bf_poll_event(game)) {
                bf_linux_sfx_event(game, bf_event_type(game), bf_event_a(game), bf_event_b(game));
                bf_linux_renderer_event(ren, game);
            }
            bf_view(game, &view);
            bf_linux_sfx_phase(view.phase);
            bf_linux_sfx_keys(view.phase, keys, prev_keys);
            prev_keys = keys;
            bf_linux_audio_pump_bf(game, view.phase == BF_PHASE_PAUSE);
            bf_linux_sfx_pump(view.volume > 0 ? (float)view.volume / 10.0f : 0.0f,
                              view.volume <= 0);
            bf_linux_voice_pump(game);
            if (bf_game_wants_quit(game)) running = 0;
            bf_linux_renderer_frame(ren, game, &view, dt);
        }

        frames++;
        if (shot && shot_path && (max_frames <= 0 || frames >= max_frames)) {
            bf_linux_renderer_screenshot(ren, shot_path);
            running = 0;
        }
        if (max_frames > 0 && frames >= max_frames && !shot) running = 0;
        SDL_GL_SwapWindow(win);
    }

    persist_save(game, opt_path, score_path);
    bf_fx_destroy(fx);
    bf_arcade_destroy(arcade);
    bf_linux_sfx_stop();
    bf_linux_voice_stop();
    bf_linux_audio_stop();
    bf_linux_font_shutdown();
    bf_game_destroy(game);
    bf_linux_renderer_destroy(ren);
    SDL_GL_DeleteContext(ctx);
    SDL_DestroyWindow(win);
    SDL_Quit();
    return 0;
}
