/* Secret Windows, calqué sur le Mac sans le modifier.
   Mac : 5 clics souris sur VOIX lancent Pong 3D embarqué (fenêtre 0,8 s).
   Mac : 6 appuis sur MUSIQUE lancent Tetris Gilligan (délai 1,5 s).
   La consigne Windows demande 5 clics sur VOIX ou MUSIQUE.
   Le client Windows n'embarque ni Pong 3D ni l'interface Gilligan :
   le secret est reconnu, le jeu intégré n'est pas lancé. */
#include "secret_win.h"
#include "paths_win.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdio.h>
#include <string.h>

#define BF_SECRET_CLICKS 5
#define BF_SECRET_GAP_MS 800.0

static int g_hit;
static int g_count;
static double g_last;
static int g_voice_before;
static int g_music_before;
static float g_msg_vie;
static char g_msg[220];

static int file_here(const char *rel) {
    char dir[BF_WIN_PATH], path[BF_WIN_PATH];
    bf_win_exe_dir(dir, (int)sizeof(dir));
    if (!bf_win_join(path, (int)sizeof(path), dir, rel)) return 0;
    return bf_win_file_exists(path);
}

int bf_win_secret_pong_present(void) {
    return file_here("Pong3D\\Pong3D.exe") || file_here("Pong3D.exe");
}

int bf_win_secret_gilligan_present(void) {
    /* Pas d'interface Gilligan Windows dans ce client, même si le cœur C existe. */
    return 0;
}

void bf_win_secret_reset(void) {
    g_hit = 0;
    g_count = 0;
    g_last = -10000.0;
    g_msg_vie = 0;
    g_msg[0] = 0;
}

void bf_win_secret_other(void) {
    g_count = 0;
    g_hit = 0;
}

void bf_win_secret_tick(float dt_sec) {
    if (g_msg_vie > 0.0f) {
        g_msg_vie -= dt_sec;
        if (g_msg_vie < 0.0f) {
            g_msg_vie = 0.0f;
            g_msg[0] = 0;
        }
    }
}

const char *bf_win_secret_message(void) { return g_msg; }

static void restore_toggle(BfGame *game, int hit, int before) {
    BfView v;
    if (!game) return;
    memset(&v, 0, sizeof(v));
    bf_view(game, &v);
    if (hit == BF_HIT_VOICE && ((v.voice_on ? 1 : 0) != before))
        bf_game_click(game, BF_HIT_VOICE);
    if (hit == BF_HIT_MUSIC && ((v.music_on ? 1 : 0) != before))
        bf_game_click(game, BF_HIT_MUSIC);
}

int bf_win_secret_click(BfGame *game, int hit_id, double now_ms) {
    BfView v;
    if (!game) return 0;
    if (hit_id != BF_HIT_VOICE && hit_id != BF_HIT_MUSIC) {
        bf_win_secret_other();
        return 0;
    }
    memset(&v, 0, sizeof(v));
    bf_view(game, &v);
    if (g_count > 0 && (hit_id != g_hit || now_ms - g_last > BF_SECRET_GAP_MS))
        g_count = 0;
    if (g_count == 0) {
        g_hit = hit_id;
        g_voice_before = v.voice_on ? 1 : 0;
        g_music_before = v.music_on ? 1 : 0;
    }
    g_count++;
    g_last = now_ms;
    if (g_count < BF_SECRET_CLICKS) return 0;

    g_count = 0;

    if (hit_id == BF_HIT_VOICE) {
        if (bf_win_secret_pong_present()) {
            snprintf(g_msg, sizeof(g_msg), "Pong 3D detecte, lancement non branche dans ce client.");
        } else {
            snprintf(g_msg, sizeof(g_msg),
                     "Secret VOIX reconnu. Pong 3D n'est pas dans le client Windows.");
        }
    } else {
        if (bf_win_secret_gilligan_present()) {
            snprintf(g_msg, sizeof(g_msg), "Gilligan detecte.");
        } else {
            snprintf(g_msg, sizeof(g_msg),
                     "Secret MUSIQUE reconnu. Tetris Gilligan n'est pas jouable sous Windows.");
        }
    }
    g_msg_vie = 4.5f;
    return 1;
}

void bf_win_secret_restore(BfGame *game, int hit_id) {
    (void)hit_id;
    restore_toggle(game, BF_HIT_VOICE, g_voice_before);
    restore_toggle(game, BF_HIT_MUSIC, g_music_before);
}
