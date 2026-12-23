/* Manette XInput, chargée dynamiquement. Jouable sans xinput1_4.dll au chargement. */
#include "pad_win.h"

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <xinput.h>

#include <string.h>

#define BF_PAD_DEAD_ON 12000
#define BF_PAD_DEAD_OFF 8000
#define BF_PAD_REPEAT_DELAY_MS 350
#define BF_PAD_REPEAT_MS 120

typedef DWORD(WINAPI *BfXInputGetStateFn)(DWORD, XINPUT_STATE *);

static HMODULE g_dll;
static BfXInputGetStateFn g_get_state;
static int g_stick_x;
static int g_stick_y;
static int g_rep_dir; /* 1 left, 2 right, 4 up, 8 down, 0 none */
static uint32_t g_rep_since;
static int g_rep_started;
static int g_y_prev;

static int latch_axis(SHORT v, int *slot) {
    if (*slot == 0) {
        if (v >= BF_PAD_DEAD_ON) *slot = 1;
        else if (v <= -BF_PAD_DEAD_ON) *slot = -1;
    } else if (*slot > 0) {
        if (v <= -BF_PAD_DEAD_ON) *slot = -1;
        else if (v < BF_PAD_DEAD_OFF) *slot = 0;
    } else {
        if (v >= BF_PAD_DEAD_ON) *slot = 1;
        else if (v > -BF_PAD_DEAD_OFF) *slot = 0;
    }
    return *slot;
}

static HMODULE load_xinput(void) {
    static const wchar_t *names[] = {L"xinput1_4.dll", L"xinput1_3.dll", L"xinput9_1_0.dll"};
    int i;
    HMODULE m;
    for (i = 0; i < 3; i++) {
        m = LoadLibraryW(names[i]);
        if (m) return m;
    }
    return NULL;
}

int bf_win_pad_start(void) {
    bf_win_pad_stop();
    g_dll = load_xinput();
    if (!g_dll) return 0;
    g_get_state = (BfXInputGetStateFn)(void *)GetProcAddress(g_dll, "XInputGetState");
    if (!g_get_state) {
        bf_win_pad_stop();
        return 0;
    }
    return 1;
}

void bf_win_pad_stop(void) {
    if (g_dll) {
        FreeLibrary(g_dll);
        g_dll = NULL;
    }
    g_get_state = NULL;
    g_stick_x = 0;
    g_stick_y = 0;
    g_rep_dir = 0;
    g_rep_since = 0;
    g_rep_started = 0;
    g_y_prev = 0;
}

static int first_pad(XINPUT_STATE *st) {
    DWORD i;
    if (!g_get_state || !st) return 0;
    for (i = 0; i < XUSER_MAX_COUNT; i++) {
        memset(st, 0, sizeof(*st));
        if (g_get_state(i, st) == ERROR_SUCCESS) return 1;
    }
    return 0;
}

static int menu_dir_code(int left, int right, int up, int down) {
    if (left && !right) return 1;
    if (right && !left) return 2;
    if (up && !down) return 4;
    if (down && !up) return 8;
    return 0;
}

static uint32_t dir_bits(int code, int play) {
    uint32_t m = 0;
    if (code == 1) m |= BF_KEY_LEFT;
    if (code == 2) m |= BF_KEY_RIGHT;
    if (code == 4) m |= play ? BF_KEY_HARD : BF_KEY_UP;
    if (code == 8) m |= BF_KEY_SOFT;
    return m;
}

static uint32_t menu_repeat(int code, uint32_t now_ms) {
    if (code == 0) {
        g_rep_dir = 0;
        g_rep_started = 0;
        return 0;
    }
    if (code != g_rep_dir) {
        g_rep_dir = code;
        g_rep_since = now_ms;
        g_rep_started = 0;
        return dir_bits(code, 0);
    }
    if (!g_rep_started) {
        if (now_ms - g_rep_since >= (uint32_t)BF_PAD_REPEAT_DELAY_MS) {
            g_rep_started = 1;
            g_rep_since = now_ms;
            return dir_bits(code, 0);
        }
        return 0;
    }
    if (now_ms - g_rep_since >= (uint32_t)BF_PAD_REPEAT_MS) {
        g_rep_since = now_ms;
        return dir_bits(code, 0);
    }
    return 0;
}

void bf_win_pad_poll(BfGame *game, int focused, uint32_t now_ms, BfWinPadOut *out) {
    XINPUT_STATE st;
    BfView v;
    const XINPUT_GAMEPAD *p;
    int play, left, right, up, down, sx, sy, code, y;
    uint32_t m = 0;

    if (!out) return;
    out->keys = 0;
    out->music_toggle = 0;
    if (!focused || !game || !g_get_state) {
        g_y_prev = 0;
        g_rep_dir = 0;
        return;
    }
    if (!first_pad(&st)) {
        g_y_prev = 0;
        g_rep_dir = 0;
        g_stick_x = 0;
        g_stick_y = 0;
        return;
    }

    memset(&v, 0, sizeof(v));
    bf_view(game, &v);
    play = (v.phase == BF_PHASE_PLAY) ? 1 : 0;
    p = &st.Gamepad;

    sx = latch_axis(p->sThumbLX, &g_stick_x);
    sy = latch_axis(p->sThumbLY, &g_stick_y);
    left = (p->wButtons & XINPUT_GAMEPAD_DPAD_LEFT) || sx < 0;
    right = (p->wButtons & XINPUT_GAMEPAD_DPAD_RIGHT) || sx > 0;
    up = (p->wButtons & XINPUT_GAMEPAD_DPAD_UP) || sy > 0;
    down = (p->wButtons & XINPUT_GAMEPAD_DPAD_DOWN) || sy < 0;
    if ((p->wButtons & XINPUT_GAMEPAD_DPAD_LEFT) || (p->wButtons & XINPUT_GAMEPAD_DPAD_RIGHT) ||
        (p->wButtons & XINPUT_GAMEPAD_DPAD_UP) || (p->wButtons & XINPUT_GAMEPAD_DPAD_DOWN)) {
        /* D-pad prioritaire sur le stick, comme sur Mac. */
        left = (p->wButtons & XINPUT_GAMEPAD_DPAD_LEFT) ? 1 : 0;
        right = (p->wButtons & XINPUT_GAMEPAD_DPAD_RIGHT) ? 1 : 0;
        up = (p->wButtons & XINPUT_GAMEPAD_DPAD_UP) ? 1 : 0;
        down = (p->wButtons & XINPUT_GAMEPAD_DPAD_DOWN) ? 1 : 0;
    } else if (left + right + up + down > 1) {
        /* Stick : une seule direction, l'axe le plus engagé. */
        int lx = (int)p->sThumbLX;
        int ly = (int)p->sThumbLY;
        int ax = lx < 0 ? -lx : lx;
        int ay = ly < 0 ? -ly : ly;
        if (ax >= ay) {
            up = 0;
            down = 0;
        } else {
            left = 0;
            right = 0;
        }
    }

    if (play) {
        if (left && !right) m |= BF_KEY_LEFT;
        if (right && !left) m |= BF_KEY_RIGHT;
        if (down) m |= BF_KEY_SOFT;
        if (up) m |= BF_KEY_HARD;
        if (p->wButtons & XINPUT_GAMEPAD_A) m |= BF_KEY_ROT_CW;
        if (p->wButtons & XINPUT_GAMEPAD_B) m |= BF_KEY_ROT_CCW;
        if ((p->wButtons & XINPUT_GAMEPAD_X) || (p->wButtons & XINPUT_GAMEPAD_LEFT_SHOULDER))
            m |= BF_KEY_HOLD;
        if ((p->wButtons & XINPUT_GAMEPAD_RIGHT_SHOULDER) ||
            p->bRightTrigger > XINPUT_GAMEPAD_TRIGGER_THRESHOLD)
            m |= BF_KEY_HARD;
        g_rep_dir = 0;
    } else {
        code = menu_dir_code(left, right, up, down);
        m |= menu_repeat(code, now_ms);
        if (p->wButtons & XINPUT_GAMEPAD_A) m |= BF_KEY_OK;
        if (p->wButtons & XINPUT_GAMEPAD_B) m |= BF_KEY_BACK;
    }

    if (p->wButtons & XINPUT_GAMEPAD_START) m |= BF_KEY_PAUSE;
    if (p->wButtons & XINPUT_GAMEPAD_BACK) {
        if (v.phase == BF_PHASE_PAUSE) m |= BF_KEY_QUITMENU;
        else m |= BF_KEY_BACK;
    }

    y = (p->wButtons & XINPUT_GAMEPAD_Y) ? 1 : 0;
    if (y && !g_y_prev) out->music_toggle = 1;
    g_y_prev = y;
    out->keys = m;
}
