/* Client Windows. Le cœur est blocfugeur.dll, chargé à côté de l'exe BlocFugere3D.
   Boucle : fenêtre, souris, clavier, tick du cœur, rendu D3D11. */
#include "blocfugeur.h"
#include "bf_save_migrate.h"
#include "bf_fs_utf8.h"
#include "save_path_win.h"
#include "platform.h"
#include "audio_win.h"
#include "pad_win.h"
#include "font_win.h"
#include "music_file_win.h"
#include "voice_win.h"
#include "creatif_win.h"
#include "speech_qc_win.h"
#include "secret_win.h"
#include "intro_win.h"
#include "sfx_win.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <windowsx.h>
#include <shlobj.h>
#include <knownfolders.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static BfGame *g_game;
static BfWinRenderer *g_ren;
static BfView g_view;
static int g_down[256];
static int g_phase;
static int g_mouse_x, g_mouse_y;
static int g_click_id;
static int g_tab_pulse;
static int g_tab_dir;
static int g_applied_full = -1;
static int g_saved_over;
static uint32_t g_prev_keys;
static HWND g_hwnd;
static BfOptions g_saved_opt;
/* Chemins de sauvegarde alloués : pas de plafond à 1023 octets. */
static char *g_opt_path;
static char *g_score_path;
static char *g_save_dir;

static void enable_dpi(void) {
    HMODULE user32 = GetModuleHandleW(L"user32.dll");
    typedef BOOL(WINAPI * BfDpiCtxFn)(DPI_AWARENESS_CONTEXT);
    BfDpiCtxFn set_ctx;
    if (user32) {
        set_ctx = (BfDpiCtxFn)(void *)GetProcAddress(user32, "SetProcessDpiAwarenessContext");
        if (set_ctx && set_ctx(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)) return;
    }
    SetProcessDPIAware();
}

static char *known_folder_utf8_alloc(const KNOWNFOLDERID *id, const wchar_t *env_name) {
    wchar_t *wide = NULL;
    wchar_t *env_buf = NULL;
    DWORD n, cap = 512;
    char *out = NULL;
    if (SUCCEEDED(SHGetKnownFolderPath(id, 0, NULL, &wide)) && wide && wide[0]) {
        out = bf_win_wide_to_utf8_alloc(wide);
        CoTaskMemFree(wide);
        return out;
    }
    if (wide) CoTaskMemFree(wide);
    for (;;) {
        env_buf = (wchar_t *)malloc((size_t)cap * sizeof(wchar_t));
        if (!env_buf) return NULL;
        n = GetEnvironmentVariableW(env_name, env_buf, cap);
        if (n == 0) {
            free(env_buf);
            return NULL;
        }
        if (n < cap) break;
        free(env_buf);
        if (cap >= 32768) return NULL;
        cap *= 2;
    }
    out = bf_win_wide_to_utf8_alloc(env_buf);
    free(env_buf);
    return out;
}

static int migrate_old_dir(const char *root, const char *leaf, const char *dest) {
    char *old = bf_win_path_join_alloc(root, leaf);
    int rc;
    if (!old) {
        fprintf(stderr, "sauvegarde: chemin de migration trop long ou mémoire insuffisante\n");
        return 1;
    }
    rc = bf_save_migrate_dir(old, dest);
    free(old);
    return rc;
}

static int wide_from_utf8(const char *utf8, wchar_t *out, int cap) {
    return bf_win_utf8_to_wide(utf8, out, cap);
}

static char *save_dir_alloc(void) {
    char *app = known_folder_utf8_alloc(&FOLDERID_RoamingAppData, L"APPDATA");
    char *local = known_folder_utf8_alloc(&FOLDERID_LocalAppData, L"LOCALAPPDATA");
    char *out = NULL;
    char *flag = NULL;
    wchar_t wout[BF_FS_UTF8_PATH], wflag[BF_FS_UTF8_PATH];
    int mig = 0;
    if (app)
        out = bf_win_path_join_alloc(app, "BlocFugere3D");
    else {
        out = (char *)malloc(2);
        if (out) {
            out[0] = '.';
            out[1] = 0;
        }
    }
    if (!out) {
        fprintf(stderr, "sauvegarde: dossier de profil illisible\n");
        free(app);
        free(local);
        return NULL;
    }
    flag = bf_win_path_join_alloc(out, "blocfugere-migre");
    if (flag && wide_from_utf8(flag, wflag, BF_FS_UTF8_PATH)
        && GetFileAttributesW(wflag) != INVALID_FILE_ATTRIBUTES) {
        /* Déjà migré : on ne relance pas la copie. */
    } else {
        if (app) {
            if (migrate_old_dir(app, "BlocFugeur3D", out) != 0) mig = 1;
            if (migrate_old_dir(app, "Bloc-Fugeur3D", out) != 0) mig = 1;
            if (migrate_old_dir(app, "Bloc-Fugeur3D-complet", out) != 0) mig = 1;
            if (migrate_old_dir(app, "CrackheadProductions\\BlocFugeur3D", out) != 0) mig = 1;
        }
        if (local) {
            if (migrate_old_dir(local, "BlocFugeur3D", out) != 0) mig = 1;
            if (migrate_old_dir(local, "Bloc-Fugeur3D", out) != 0) mig = 1;
        }
        if (mig == 0 && flag && wide_from_utf8(out, wout, BF_FS_UTF8_PATH)) {
            HANDLE h;
            CreateDirectoryW(wout, NULL);
            if (wide_from_utf8(flag, wflag, BF_FS_UTF8_PATH)) {
                h = CreateFileW(wflag, GENERIC_WRITE, 0, NULL, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, NULL);
                if (h != INVALID_HANDLE_VALUE) CloseHandle(h);
            }
        }
    }
    if (wide_from_utf8(out, wout, BF_FS_UTF8_PATH))
        CreateDirectoryW(wout, NULL);
    free(flag);
    free(app);
    free(local);
    return out;
}

static void persist_load(void) {
    BfOptions o;
    BfScores s;
    free(g_save_dir);
    free(g_opt_path);
    free(g_score_path);
    g_save_dir = save_dir_alloc();
    g_opt_path = g_save_dir ? bf_win_path_join_alloc(g_save_dir, "options.txt") : NULL;
    g_score_path = g_save_dir ? bf_win_path_join_alloc(g_save_dir, "scores.txt") : NULL;
    if (!g_opt_path || !g_score_path) {
        fprintf(stderr, "sauvegarde: chemins options/scores indisponibles, pas de repli tronqué\n");
        bf_options_default(&o);
        bf_game_apply_options(g_game, &o);
        g_saved_opt = o;
        return;
    }
    bf_options_default(&o);
    bf_options_load(g_opt_path, &o);
    bf_game_apply_options(g_game, &o);
    g_saved_opt = o;
    bf_scores_clear(&s);
    bf_scores_load(g_score_path, &s);
    bf_game_apply_scores(g_game, &s);
}

static void persist_save(void) {
    BfOptions o;
    BfScores s;
    if (!g_game) return;
    bf_game_read_options(g_game, &o);
    if (!g_opt_path || !g_score_path) return;
    bf_options_save(g_opt_path, &o);
    g_saved_opt = o;
    bf_scores_clear(&s);
    bf_game_read_best(g_game, &s);
    bf_scores_save(g_score_path, &s);
}

static void persist_if_options_changed(void) {
    BfOptions o;
    if (!g_game) return;
    bf_game_read_options(g_game, &o);
    if (o.music_on != g_saved_opt.music_on || o.style != g_saved_opt.style ||
        o.voice_on != g_saved_opt.voice_on || o.volume != g_saved_opt.volume ||
        o.fullscreen != g_saved_opt.fullscreen ||
        o.selected_character != g_saved_opt.selected_character)
        persist_save();
}

static void toggle_music(void) {
    if (!g_game) return;
    bf_game_click(g_game, BF_HIT_MUSIC);
    persist_save();
}

static uint32_t key_mask(void) {
    uint32_t m = 0;
    BfWinPadOut pad;
    uint32_t now_ms;
    int focused;
    if (g_down[VK_LEFT] || g_down['A']) m |= BF_KEY_LEFT;
    if (g_down[VK_RIGHT] || g_down['D']) m |= BF_KEY_RIGHT;
    if (g_down[VK_DOWN] || g_down['S']) m |= BF_KEY_SOFT;
    /* Haut / W / X : rotation horaire en partie, BF_KEY_UP au menu. */
    if (g_down['X'] || g_down[VK_UP] || g_down['W']) m |= BF_KEY_ROT_CW;
    if (g_down['Z']) m |= BF_KEY_ROT_CCW;
    if (g_down[VK_UP] || g_down['W']) m |= BF_KEY_UP;
    if (g_down[VK_SPACE]) {
        if (g_phase == BF_PHASE_PLAY) m |= BF_KEY_HARD;
        else m |= BF_KEY_OK;
    }
    if (g_down[VK_RETURN]) m |= BF_KEY_OK;
    if (g_down[VK_ESCAPE]) m |= BF_KEY_BACK;
    if (g_down['P']) m |= BF_KEY_PAUSE;
    if (g_down['Q']) m |= BF_KEY_QUITMENU;
    now_ms = GetTickCount();
    focused = (g_hwnd && GetForegroundWindow() == g_hwnd) ? 1 : 0;
    memset(&pad, 0, sizeof(pad));
    bf_win_pad_poll(g_game, focused, now_ms, &pad);
    m |= pad.keys;
    if (pad.music_toggle) toggle_music();
    return m;
}

static int hit_at(float x, float y) {
    BfHit hits[96];
    int n, i;
    float W, H;
    if (!g_game || !g_ren) return BF_HIT_NONE;
    W = (float)bf_win_renderer_width(g_ren);
    H = (float)bf_win_renderer_height(g_ren);
    n = bf_ui_hits(g_game, W, H, hits, 96);
    for (i = n - 1; i >= 0; i--) {
        if (x >= hits[i].x && y >= hits[i].y &&
            x < hits[i].x + hits[i].w && y < hits[i].y + hits[i].h)
            return hits[i].id;
    }
    return BF_HIT_NONE;
}

static void apply_fullscreen_if_needed(void) {
    int want;
    if (!g_game || !g_ren) return;
    bf_view(g_game, &g_view);
    want = g_view.fullscreen ? 1 : 0;
    if (want == g_applied_full) return;
    bf_win_renderer_set_fullscreen(g_ren, want);
    g_applied_full = want;
}

static void drain_events(void) {
    int type;
    if (!g_game) return;
    while (bf_poll_event(g_game) != 0) {
        type = bf_event_type(g_game);
        bf_win_creatif_event(g_game, type);
        bf_win_sfx_event(g_game, type, bf_event_a(g_game), bf_event_b(g_game));
        if (g_ren) bf_win_renderer_event(g_ren, g_game);
    }
}

static LRESULT CALLBACK bf_wndproc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
    case WM_CLOSE:
        persist_save();
        DestroyWindow(hwnd);
        return 0;
    case WM_DESTROY:
        PostQuitMessage(0);
        return 0;
    case WM_SIZE:
        if (g_ren && wp != SIZE_MINIMIZED) {
            int w = LOWORD(lp), h = HIWORD(lp);
            bf_win_renderer_resize(g_ren, w, h);
        }
        return 0;
    case WM_DPICHANGED: {
        RECT *nr = (RECT *)lp;
        if (nr)
            SetWindowPos(hwnd, NULL, nr->left, nr->top, nr->right - nr->left, nr->bottom - nr->top,
                         SWP_NOZORDER | SWP_NOACTIVATE);
        return 0;
    }
    case WM_MOUSEMOVE:
        g_mouse_x = GET_X_LPARAM(lp);
        g_mouse_y = GET_Y_LPARAM(lp);
        return 0;
    case WM_LBUTTONDOWN:
        g_mouse_x = GET_X_LPARAM(lp);
        g_mouse_y = GET_Y_LPARAM(lp);
        if (bf_win_intro_active()) {
            bf_win_intro_skip();
            memset(g_down, 0, sizeof(g_down));
            return 0;
        }
        g_click_id = hit_at((float)g_mouse_x, (float)g_mouse_y);
        if (g_click_id != BF_HIT_VOICE && g_click_id != BF_HIT_MUSIC)
            bf_win_secret_other();
        if (g_click_id == BF_HIT_NONE && g_game)
            bf_game_dropdown_outside_click(g_game);
        SetCapture(hwnd);
        return 0;
    case WM_LBUTTONUP:
        ReleaseCapture();
        return 0;
    case WM_CHAR: {
        unsigned ch = (unsigned)wp;
        if ((ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z'))
            bf_win_creatif_letter((int)ch, (double)GetTickCount());
        return 0;
    }
    case WM_KILLFOCUS:
        memset(g_down, 0, sizeof(g_down));
        return 0;
    case WM_KEYDOWN:
    case WM_SYSKEYDOWN: {
        unsigned vk = (unsigned)wp;
        if (vk < 256) g_down[vk] = 1;
        if (bf_win_intro_active() && !(lp & (1 << 30))) {
            bf_win_intro_skip();
            memset(g_down, 0, sizeof(g_down));
            return 0;
        }
        if (!(lp & (1 << 30))) bf_win_secret_other();
        if (vk == VK_TAB && !(lp & (1 << 30))) {
            g_tab_pulse = 1;
            g_tab_dir = (GetKeyState(VK_SHIFT) & 0x8000) ? -1 : 1;
        }
        if ((vk == VK_F11 || (vk == VK_RETURN && (GetKeyState(VK_MENU) & 0x8000))) && g_game &&
            !(lp & (1 << 30))) {
            BfOptions o;
            bf_game_read_options(g_game, &o);
            o.fullscreen = o.fullscreen ? 0 : 1;
            bf_game_apply_options(g_game, &o);
            persist_save();
        }
        if ((vk == 'M') && !(lp & (1 << 30))) {
            bf_win_secret_other();
            toggle_music();
        }
        return 0;
    }
    case WM_KEYUP:
    case WM_SYSKEYUP: {
        unsigned vk = (unsigned)wp;
        if (vk < 256) g_down[vk] = 0;
        return 0;
    }
    case WM_ERASEBKGND:
        return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps;
        BeginPaint(hwnd, &ps);
        EndPaint(hwnd, &ps);
        return 0;
    }
    default:
        break;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

int WINAPI wWinMain(HINSTANCE inst, HINSTANCE prev, PWSTR cmd, int show) {
    WNDCLASSW wc;
    HWND hwnd;
    LARGE_INTEGER freq, now, t0;
    uint32_t seed;
    int quit_posted = 0;
    (void)prev;
    (void)cmd;

    enable_dpi();

    memset(&wc, 0, sizeof(wc));
    wc.lpfnWndProc = bf_wndproc;
    wc.hInstance = inst;
    wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    wc.hbrBackground = (HBRUSH)GetStockObject(BLACK_BRUSH);
    wc.lpszClassName = L"BlocFugere3DWindow";
    if (!RegisterClassW(&wc) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return 1;

    hwnd = CreateWindowExW(0, L"BlocFugere3DWindow", L"Bloc Fugère 3D", WS_OVERLAPPEDWINDOW,
                            CW_USEDEFAULT, CW_USEDEFAULT, 1280, 800,
                            NULL, NULL, inst, NULL);
    if (!hwnd) return 1;
    g_hwnd = hwnd;
    ShowWindow(hwnd, show ? show : SW_SHOW);
    UpdateWindow(hwnd);

    if (!bf_win_renderer_create(hwnd, &g_ren)) {
        MessageBoxW(hwnd, L"Direct3D 11 indisponible.", L"Bloc Fugère 3D", MB_ICONERROR);
        DestroyWindow(hwnd);
        return 1;
    }
    if (bf_win_font_init())
        bf_win_renderer_set_font(g_ren, bf_win_font_atlas_rgba(),
                                 bf_win_font_atlas_w(), bf_win_font_atlas_h());

    QueryPerformanceFrequency(&freq);
    QueryPerformanceCounter(&t0);
    seed = (uint32_t)t0.QuadPart;
    if (seed == 0) seed = 1;
    g_game = bf_game_create(seed);
    if (!g_game) {
        bf_win_renderer_destroy(g_ren);
        DestroyWindow(hwnd);
        return 1;
    }
    persist_load();
    bf_win_creatif_start(g_save_dir ? g_save_dir : ".");
    bf_win_secret_reset();
    memset(g_down, 0, sizeof(g_down));
    bf_win_pad_start();
    bf_win_audio_start(g_game);
    /* Catalogue toujours scanné. XAudio2 n'est ouvert que s'il y a une sortie. */
    bf_win_file_music_start(g_game);
    bf_win_voice_start();
    now = t0;
    g_phase = BF_PHASE_TITLE;
    bf_win_intro_start();

    for (;;) {
        MSG msg;
        LARGE_INTEGER t1;
        double dt_ms;
        int dt, hover;
        uint32_t keys;
        float dt_sec, intro_dt;
        while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
            if (msg.message == WM_QUIT) {
                quit_posted = 1;
                break;
            }
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        if (quit_posted) break;

        QueryPerformanceCounter(&t1);
        dt_ms = (double)(t1.QuadPart - now.QuadPart) * 1000.0 / (double)freq.QuadPart;
        now = t1;
        if (dt_ms < 0.0) dt_ms = 0.0;
        /* Le générique suit le temps réel : un plafond de 50 ms le ralentirait. */
        intro_dt = (float)dt_ms / 1000.0f;
        if (intro_dt > 0.10f) intro_dt = 0.10f;
        if (dt_ms > 50.0) dt_ms = 50.0;
        dt = (int)dt_ms;
        if (dt < 1) dt = 1;
        dt_sec = (float)dt_ms / 1000.0f;

        hover = hit_at((float)g_mouse_x, (float)g_mouse_y);
        bf_game_hover(g_game, hover);
        if (g_click_id != BF_HIT_NONE) {
            /* L'état voix/musique est lu avant la bascule, comme sur Mac. */
            int secret = bf_win_secret_click(g_game, g_click_id, (double)GetTickCount());
            bf_win_sfx_menu(g_click_id);
            bf_game_click(g_game, g_click_id);
            if (secret) bf_win_secret_restore(g_game, g_click_id);
            g_click_id = BF_HIT_NONE;
        }
        if (g_tab_pulse) {
            bf_game_focus_step(g_game, (float)bf_win_renderer_width(g_ren),
                               (float)bf_win_renderer_height(g_ren), g_tab_dir);
            g_tab_pulse = 0;
        }

        if (bf_win_intro_active()) {
            bf_win_intro_tick(intro_dt);
            bf_view(g_game, &g_view);
            bf_win_renderer_frame(g_ren, g_game, &g_view, dt_sec);
            continue;
        }

        keys = key_mask();
        bf_game_tick(g_game, keys, dt);
        bf_win_speech_qc_tick(g_game);
        drain_events();
        bf_view(g_game, &g_view);
        bf_win_sfx_phase(g_view.phase);
        bf_win_sfx_keys(g_view.phase, keys, g_prev_keys);
        g_prev_keys = keys;
        /* Même fil que le tick : le cœur exige bf_audio_render ici. */
        bf_win_audio_pump(g_game);
        bf_win_file_music_pump(g_game, dt_sec);
        bf_win_speech_qc_tick(g_game);
        bf_win_voice_pump(g_game);
        bf_win_secret_tick(dt_sec);
        if (bf_game_wants_quit(g_game)) {
            persist_save();
            DestroyWindow(hwnd);
            continue;
        }
        bf_view(g_game, &g_view);
        g_phase = g_view.phase;
        bf_win_creatif_tick(g_game, dt_sec, g_phase);
        apply_fullscreen_if_needed();
        persist_if_options_changed();
        if (g_view.phase == BF_PHASE_OVER) {
            if (!g_saved_over) {
                persist_save();
                g_saved_over = 1;
            }
        } else {
            g_saved_over = 0;
        }
        bf_win_renderer_frame(g_ren, g_game, &g_view, dt_sec);
    }

    persist_save();
    bf_win_creatif_stop();
    bf_win_voice_stop();
    bf_win_file_music_stop();
    bf_win_audio_stop();
    bf_win_pad_stop();
    bf_win_font_shutdown();
    bf_game_destroy(g_game);
    g_game = NULL;
    bf_win_renderer_destroy(g_ren);
    g_ren = NULL;
    g_hwnd = NULL;
    return 0;
}
