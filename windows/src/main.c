/* Client Windows. Le cœur est blocfugeur.dll, chargé à côté de l'exe.
   Boucle minimale : fenêtre, tick du cœur, texte d'intro depuis BfView. */
#include "blocfugeur.h"
#include "platform.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <string.h>

static BfGame *g_game;
static BfView g_paint;
static int g_paint_ready;

static uint32_t key_mask(const int down[256]) {
    uint32_t m = 0;
    if (down[VK_LEFT] || down['A']) m |= BF_KEY_LEFT;
    if (down[VK_RIGHT] || down['D']) m |= BF_KEY_RIGHT;
    if (down[VK_DOWN] || down['S']) m |= BF_KEY_SOFT;
    if (down[VK_UP] || down['W'] || down['X']) m |= BF_KEY_ROT_CW | BF_KEY_UP;
    if (down['Z']) m |= BF_KEY_ROT_CCW;
    if (down[VK_SPACE]) m |= BF_KEY_HARD | BF_KEY_OK;
    if (down[VK_RETURN]) m |= BF_KEY_OK;
    if (down[VK_ESCAPE]) m |= BF_KEY_BACK;
    if (down['P']) m |= BF_KEY_PAUSE;
    if (down['Q']) m |= BF_KEY_QUITMENU;
    return m;
}

static void paint_intro(HWND hwnd) {
    PAINTSTRUCT ps;
    HDC dc;
    RECT rc, title, hint_rc;
    HFONT title_font = NULL;
    HFONT hint_font = NULL;
    HGDIOBJ old = NULL;
    const char *line;
    const char *hint;
    wchar_t wline[512];
    wchar_t whint[256];
    int title_px;
    int n;

    dc = BeginPaint(hwnd, &ps);
    GetClientRect(hwnd, &rc);
    FillRect(dc, &rc, (HBRUSH)GetStockObject(BLACK_BRUSH));
    if (g_paint_ready && g_paint.phase == BF_PHASE_INTRO) {
        line = g_paint.speech_text ? g_paint.speech_text : "";
        hint = bf_ui(BF_UI_SKIP_HINT);
        title_px = g_paint.intro_line <= 0 ? 36 : 28;
        title_font = CreateFontW(-title_px, 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE,
                                  DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
                                  CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");
        SetBkMode(dc, TRANSPARENT);
        SetTextColor(dc, RGB(230, 232, 236));
        old = GetCurrentObject(dc, OBJ_FONT);
        if (title_font) SelectObject(dc, title_font);
        title = rc;
        title.top = rc.top + (rc.bottom - rc.top) * 2 / 5;
        title.bottom = title.top + title_px + 24;
        n = MultiByteToWideChar(CP_UTF8, 0, line, -1, wline, 512);
        if (n > 0)
            DrawTextW(dc, wline, -1, &title, DT_CENTER | DT_SINGLELINE | DT_VCENTER | DT_NOPREFIX);
        if (g_paint.time_sec > 0.55f && hint && hint[0]) {
            hint_font = CreateFontW(-18, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
                                     DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
                                     CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");
            if (hint_font) SelectObject(dc, hint_font);
            SetTextColor(dc, RGB(198, 208, 230));
            hint_rc = rc;
            hint_rc.top = rc.bottom - 72;
            hint_rc.bottom = rc.bottom - 28;
            n = MultiByteToWideChar(CP_UTF8, 0, hint, -1, whint, 256);
            if (n > 0)
                DrawTextW(dc, whint, -1, &hint_rc, DT_CENTER | DT_SINGLELINE | DT_VCENTER | DT_NOPREFIX);
        }
        if (old) SelectObject(dc, old);
        if (title_font) DeleteObject(title_font);
        if (hint_font) DeleteObject(hint_font);
    }
    EndPaint(hwnd, &ps);
}

static LRESULT CALLBACK bf_wndproc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
    case WM_CLOSE:
        DestroyWindow(hwnd);
        return 0;
    case WM_DESTROY:
        PostQuitMessage(0);
        return 0;
    case WM_ERASEBKGND: {
        RECT rc;
        GetClientRect(hwnd, &rc);
        FillRect((HDC)wp, &rc, (HBRUSH)GetStockObject(BLACK_BRUSH));
        return 1;
    }
    case WM_PAINT:
        paint_intro(hwnd);
        return 0;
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
    int down[256];
    int quit_posted = 0;
    (void)prev;
    (void)cmd;
    (void)bf_win_renderer_stub;

    memset(&wc, 0, sizeof(wc));
    wc.lpfnWndProc = bf_wndproc;
    wc.hInstance = inst;
    wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    wc.hbrBackground = (HBRUSH)GetStockObject(BLACK_BRUSH);
    wc.lpszClassName = L"BlocFugeur3DWindow";
    if (!RegisterClassW(&wc) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return 1;

    hwnd = CreateWindowExW(0, L"BlocFugeur3DWindow", L"Bloc Fugeur 3D", WS_OVERLAPPEDWINDOW,
                            CW_USEDEFAULT, CW_USEDEFAULT, 1280, 720,
                            NULL, NULL, inst, NULL);
    if (!hwnd) return 1;
    ShowWindow(hwnd, show ? show : SW_SHOW);
    UpdateWindow(hwnd);

    QueryPerformanceFrequency(&freq);
    QueryPerformanceCounter(&t0);
    seed = (uint32_t)t0.QuadPart;
    if (seed == 0) seed = 1;
    g_game = bf_game_create(seed);
    if (!g_game) {
        DestroyWindow(hwnd);
        return 1;
    }

    memset(down, 0, sizeof(down));
    now = t0;
    for (;;) {
        MSG msg;
        LARGE_INTEGER t1;
        double dt_ms;
        int dt;
        uint32_t keys;
        while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
            if (msg.message == WM_QUIT) {
                quit_posted = 1;
                break;
            }
            if (msg.message == WM_KEYDOWN || msg.message == WM_SYSKEYDOWN) {
                unsigned vk = (unsigned)msg.wParam;
                if (vk < 256) down[vk] = 1;
            } else if (msg.message == WM_KEYUP || msg.message == WM_SYSKEYUP) {
                unsigned vk = (unsigned)msg.wParam;
                if (vk < 256) down[vk] = 0;
            }
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        if (quit_posted) break;

        QueryPerformanceCounter(&t1);
        dt_ms = (double)(t1.QuadPart - now.QuadPart) * 1000.0 / (double)freq.QuadPart;
        now = t1;
        if (dt_ms < 0.0) dt_ms = 0.0;
        if (dt_ms > 50.0) dt_ms = 50.0;
        dt = (int)dt_ms;
        if (dt < 1) dt = 1;

        keys = key_mask(down);
        bf_game_tick(g_game, keys, dt);
        if (bf_game_wants_quit(g_game)) {
            DestroyWindow(hwnd);
            continue;
        }
        bf_view(g_game, &g_paint);
        g_paint_ready = 1;
        InvalidateRect(hwnd, NULL, FALSE);
        Sleep(1);
    }

    bf_game_destroy(g_game);
    g_game = NULL;
    return 0;
}
